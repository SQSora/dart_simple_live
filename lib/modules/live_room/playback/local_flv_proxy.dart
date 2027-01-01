import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:simple_live_app/modules/live_room/playback/flv_parser.dart';
import 'package:simple_live_app/modules/live_room/playback/flv_stream_stitcher.dart';

/// 单个上游 FLV 播放目标。
class FlvUpstreamTarget {
  const FlvUpstreamTarget({
    required this.url,
    required this.headers,
    required this.expireSeconds,
    this.fallbackUrls = const [],
    this.metadata,
  });

  final String url;
  final Map<String, String> headers;
  final int expireSeconds;
  final List<String> fallbackUrls;
  final Object? metadata;

  /// 按顺序返回去重后的主地址与备选线路地址。
  List<String> get candidateUrls {
    final seen = <String>{};
    final result = <String>[];
    for (final candidate in [url, ...fallbackUrls]) {
      if (candidate.isNotEmpty && seen.add(candidate)) {
        result.add(candidate);
      }
    }
    return result;
  }

  /// 从 URL 查询参数解析 `expire`（秒）。
  static int parseExpireSeconds(String url) {
    return int.tryParse(Uri.tryParse(url)?.queryParameters['expire'] ?? '') ??
        0;
  }
}

typedef FlvTargetResolver = Future<FlvUpstreamTarget?> Function();
typedef FlvTargetSwitchedCallback = void Function(FlvUpstreamTarget target);

/// 纯 Dart 本地 HTTP FLV 无缝拼接代理。
///
/// 播放器始终只 `open` 一次 `127.0.0.1` 的代理地址；代理在旧流过期前
/// 静默获取新流地址并在 FLV Tag 级完成关键帧无感切换，全程不打断播放器管线。
class LocalFlvProxy {
  LocalFlvProxy({
    required this._initialTarget,
    required this._resolveNextTarget,
    this._onTargetSwitched,
    @visibleForTesting this._refreshIntervalOverride,
    this._connectTimeout = const Duration(seconds: 10),
    this._handoverTimeout = const Duration(seconds: 15),
    this._retryDelay = const Duration(seconds: 5),
    this._maxHandoverRetries = 3,
  });

  static const int _maxRedirects = 5;
  static const Duration _awaitingPrimaryCloseTimeout = Duration(seconds: 5);

  final FlvUpstreamTarget _initialTarget;
  final FlvTargetResolver _resolveNextTarget;
  final FlvTargetSwitchedCallback? _onTargetSwitched;
  final Duration? _refreshIntervalOverride;
  final Duration _connectTimeout;
  final Duration _handoverTimeout;
  final Duration _retryDelay;
  final int _maxHandoverRetries;

  HttpServer? _server;
  HttpClient? _client;
  String? _path;
  Uri? _streamUri;
  _ProxySession? _activeSession;
  bool _closed = false;
  int _handoverCount = 0;

  Uri? get streamUri => _streamUri;
  bool get isClosed => _closed;
  int get handoverCount => _handoverCount;

  /// 启动本地回环监听并返回供播放器打开的 URL。
  Future<Uri> start() async {
    if (_closed) {
      throw StateError('LocalFlvProxy is already closed');
    }
    if (_streamUri != null) {
      return _streamUri!;
    }

    final random = Random.secure();
    final tokenBytes = List<int>.generate(12, (_) => random.nextInt(256));
    final token = tokenBytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    _path = '/live_$token.flv';

    final client = HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = _connectTimeout
      ..findProxy = (uri) => _isLoopbackHost(uri.host)
          ? 'DIRECT'
          : HttpClient.findProxyFromEnvironment(uri);
    _client = client;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    _streamUri = Uri.parse('http://127.0.0.1:${server.port}$_path');

    server.listen(_handleRequest, onError: (_) {}, cancelOnError: false);

    return _streamUri!;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    if (_closed || request.uri.path != _path) {
      response.statusCode = HttpStatus.notFound;
      await response.close().catchError((_) {});
      return;
    }

    if (request.method == 'HEAD') {
      response.statusCode = HttpStatus.ok;
      response.headers.set(HttpHeaders.contentTypeHeader, 'video/x-flv');
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      await response.close().catchError((_) {});
      return;
    }

    if (request.method != 'GET') {
      response.statusCode = HttpStatus.methodNotAllowed;
      await response.close().catchError((_) {});
      return;
    }

    final previousSession = _activeSession;
    _activeSession = null;
    if (previousSession != null) {
      await previousSession.close();
    }

    if (_closed) {
      response.statusCode = HttpStatus.serviceUnavailable;
      await response.close().catchError((_) {});
      return;
    }

    final opened = await _openCandidateUpstream(_initialTarget);
    if (opened == null || _closed) {
      if (opened != null) {
        await opened.cancel();
      }
      response.statusCode = HttpStatus.badGateway;
      await response.close().catchError((_) {});
      return;
    }

    response.statusCode = HttpStatus.ok;
    response.headers.set(HttpHeaders.contentTypeHeader, 'video/x-flv');
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    response.bufferOutput = false;

    final session = _ProxySession(
      proxy: this,
      response: response,
      initialTarget: _initialTarget,
      initialUpstream: opened,
    );
    _activeSession = session;
    session.start();
  }

  Future<_UpstreamStream?> _openCandidateUpstream(
    FlvUpstreamTarget target,
  ) async {
    for (final candidateUrl in target.candidateUrls) {
      if (_closed) {
        return null;
      }
      final stream = await _openUpstreamUrl(candidateUrl, target.headers);
      if (stream != null) {
        return stream;
      }
    }
    return null;
  }

  Future<_UpstreamStream?> _openUpstreamUrl(
    String rawUrl,
    Map<String, String> headers,
  ) async {
    final client = _client;
    if (client == null || _closed) {
      return null;
    }

    final initialUri = Uri.tryParse(rawUrl);
    if (initialUri == null || !initialUri.hasScheme) {
      return null;
    }
    var currentUri = initialUri;

    for (var hops = 0; hops <= _maxRedirects; hops++) {
      if (_closed) {
        return null;
      }
      HttpClientRequest? request;
      HttpClientResponse? response;
      try {
        request = await client.getUrl(currentUri).timeout(_connectTimeout);
        request.followRedirects = false;
        headers.forEach((key, value) {
          final lower = key.toLowerCase();
          if (lower == HttpHeaders.hostHeader ||
              lower == HttpHeaders.acceptEncodingHeader) {
            return;
          }
          request!.headers.set(key, value);
        });
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');

        response = await request.close().timeout(_connectTimeout);
        final status = response.statusCode;

        if (status == HttpStatus.movedPermanently ||
            status == HttpStatus.found ||
            status == HttpStatus.seeOther ||
            status == HttpStatus.temporaryRedirect ||
            status == HttpStatus.permanentRedirect) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await _discardResponse(response);
          if (location == null || location.isEmpty || hops == _maxRedirects) {
            return null;
          }
          currentUri = currentUri.resolve(location);
          continue;
        }

        if (status < 200 || status >= 300) {
          await _discardResponse(response);
          return null;
        }

        return _UpstreamStream(
          response: response,
          resolvedUrl: currentUri.toString(),
          parser: FlvStreamParser(),
        );
      } catch (_) {
        if (response != null) {
          await _discardResponse(response);
        } else {
          request?.abort();
        }
        return null;
      }
    }

    return null;
  }

  Future<void> _discardResponse(HttpClientResponse response) async {
    try {
      final sub = response.listen((_) {}, onError: (_) {});
      await sub.cancel();
    } catch (_) {}
  }

  Duration? _refreshDelayFor(int expireSeconds) {
    final override = _refreshIntervalOverride;
    if (override != null) {
      return override;
    }
    if (expireSeconds <= 0) {
      return null;
    }
    final lead = (expireSeconds ~/ 4).clamp(15, 60).toInt();
    final waitSeconds = (expireSeconds - lead).clamp(3, expireSeconds).toInt();
    return Duration(seconds: waitSeconds);
  }

  static bool _isLoopbackHost(String host) {
    final normalized = host.toLowerCase();
    return normalized == '127.0.0.1' ||
        normalized == 'localhost' ||
        normalized == '::1';
  }

  /// 幂等释放代理监听端口、活跃会话与全部后台连接。
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;

    final session = _activeSession;
    _activeSession = null;
    if (session != null) {
      await session.close();
    }

    final client = _client;
    _client = null;
    client?.close(force: true);

    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
  }
}

class _UpstreamStream {
  _UpstreamStream({
    required this.response,
    required this.resolvedUrl,
    required this.parser,
  });

  final HttpClientResponse response;
  final String resolvedUrl;
  final FlvStreamParser parser;
  StreamSubscription<List<int>>? subscription;
  bool _cancelled = false;

  Future<void> cancel() async {
    if (_cancelled) {
      return;
    }
    _cancelled = true;
    final sub = subscription;
    subscription = null;
    if (sub != null) {
      try {
        await sub.cancel();
      } catch (_) {}
    } else {
      try {
        final tempSub = response.listen((_) {}, onError: (_) {});
        await tempSub.cancel();
      } catch (_) {}
    }
  }
}

class _ProxySession {
  _ProxySession({
    required this._proxy,
    required this._response,
    required FlvUpstreamTarget initialTarget,
    required _UpstreamStream initialUpstream,
  }) : _currentTarget = initialTarget,
       _primary = initialUpstream;

  final LocalFlvProxy _proxy;
  final HttpResponse _response;
  final FlvStreamStitcher _stitcher = FlvStreamStitcher();

  FlvUpstreamTarget _currentTarget;
  FlvUpstreamTarget? _secondaryTarget;
  _UpstreamStream? _primary;
  _UpstreamStream? _secondary;

  Timer? _refreshTimer;
  Timer? _handoverTimer;
  Timer? _retryTimer;

  bool _closed = false;
  bool _handingOver = false;
  bool _awaitingSecondaryAfterPrimaryClose = false;
  int _handoverRetries = 0;

  void start() {
    unawaited(_response.done.then((_) => close(), onError: (_) => close()));

    final primary = _primary;
    if (primary == null) {
      unawaited(close());
      return;
    }
    _attachUpstream(primary);
    _scheduleNextRefresh(_currentTarget.expireSeconds);
  }

  void _attachUpstream(_UpstreamStream stream) {
    stream.subscription = stream.response.listen(
      (chunk) => _onChunk(stream, chunk),
      onError: (_) => _onUpstreamEnded(stream),
      onDone: () => _onUpstreamEnded(stream),
      cancelOnError: true,
    );
  }

  void _onChunk(_UpstreamStream stream, List<int> chunk) {
    if (_closed || chunk.isEmpty) {
      return;
    }
    final isPrimary = identical(stream, _primary);
    final isSecondary = identical(stream, _secondary);
    if (!isPrimary && !isSecondary) {
      return;
    }

    final hadHeader = stream.parser.headerBytes != null;
    final List<FlvTag> tags;
    try {
      tags = stream.parser.addChunk(chunk);
    } on FormatException {
      _onUpstreamEnded(stream);
      return;
    }

    if (!hadHeader &&
        stream.parser.headerBytes != null &&
        identical(stream, _primary)) {
      final headerResult = _stitcher.onPrimaryHeader(
        stream.parser.headerBytes!,
      );
      _emit(headerResult.chunksToEmit);
    }

    for (final tag in tags) {
      if (_closed) {
        return;
      }
      if (identical(stream, _primary)) {
        final result = _stitcher.onPrimaryTag(tag);
        _emit(result.chunksToEmit);
        if (result.promotedSecondary) {
          _promoteSecondaryToPrimary(closeOldPrimary: true);
          return;
        }
        if (result.closePrimary) {
          _closePrimaryWaitForSecondary();
          return;
        }
      } else if (identical(stream, _secondary)) {
        final result = _stitcher.onSecondaryTag(tag);
        _emit(result.chunksToEmit);
        if (result.abortSecondary) {
          _abortSecondary(allowRetry: true);
          return;
        }
        if (result.promotedSecondary) {
          _promoteSecondaryToPrimary(closeOldPrimary: result.closePrimary);
          // 同一分片中后续 tag 将因 identical(stream, _primary) 自动走主路径
          continue;
        }
      } else {
        return;
      }
    }
  }

  void _onUpstreamEnded(_UpstreamStream stream) {
    if (_closed) {
      return;
    }

    if (identical(stream, _primary)) {
      unawaited(stream.cancel());
      _primary = null;

      final eofResult = _stitcher.onPrimaryEof();
      _emit(eofResult.chunksToEmit);
      if (eofResult.promotedSecondary) {
        _promoteSecondaryToPrimary(closeOldPrimary: false);
        return;
      }

      if (_handingOver && _secondary != null) {
        _awaitingSecondaryAfterPrimaryClose = true;
        _armHandoverTimeout(LocalFlvProxy._awaitingPrimaryCloseTimeout);
        return;
      }

      unawaited(close());
      return;
    }

    if (identical(stream, _secondary)) {
      unawaited(stream.cancel());
      if (_awaitingSecondaryAfterPrimaryClose) {
        _secondary = null;
        _secondaryTarget = null;
        unawaited(close());
        return;
      }
      _abortSecondary(allowRetry: true);
    }
  }

  void _closePrimaryWaitForSecondary() {
    final oldPrimary = _primary;
    _primary = null;
    if (oldPrimary != null) {
      unawaited(oldPrimary.cancel());
    }
    _awaitingSecondaryAfterPrimaryClose = true;
    _armHandoverTimeout(LocalFlvProxy._awaitingPrimaryCloseTimeout);
  }

  void _promoteSecondaryToPrimary({required bool closeOldPrimary}) {
    _handoverTimer?.cancel();
    _handoverTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;

    final oldPrimary = _primary;
    final nextPrimary = _secondary;
    final nextTarget = _secondaryTarget;
    _secondary = null;
    _secondaryTarget = null;
    _primary = nextPrimary;
    _handingOver = false;
    _awaitingSecondaryAfterPrimaryClose = false;
    _handoverRetries = 0;

    if (closeOldPrimary && oldPrimary != null) {
      unawaited(oldPrimary.cancel());
    }

    if (nextTarget != null) {
      _currentTarget = nextTarget;
      _proxy._handoverCount += 1;
      _proxy._onTargetSwitched?.call(nextTarget);
    }

    _scheduleNextRefresh(_currentTarget.expireSeconds);
  }

  void _abortSecondary({required bool allowRetry}) {
    _handoverTimer?.cancel();
    _handoverTimer = null;

    final oldSecondary = _secondary;
    _secondary = null;
    _secondaryTarget = null;
    _handingOver = false;
    if (oldSecondary != null) {
      unawaited(oldSecondary.cancel());
    }

    if (_awaitingSecondaryAfterPrimaryClose) {
      unawaited(close());
      return;
    }

    _stitcher.cancelHandover();
    if (allowRetry) {
      _scheduleRetry();
    }
  }

  void _scheduleNextRefresh(int expireSeconds) {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    if (_closed) {
      return;
    }
    final delay = _proxy._refreshDelayFor(expireSeconds);
    if (delay == null) {
      return;
    }
    _refreshTimer = Timer(delay, () {
      unawaited(_startHandover());
    });
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_closed || _handoverRetries >= _proxy._maxHandoverRetries) {
      return;
    }
    _handoverRetries += 1;
    _retryTimer = Timer(_proxy._retryDelay, () {
      unawaited(_startHandover());
    });
  }

  void _armHandoverTimeout(Duration duration) {
    _handoverTimer?.cancel();
    _handoverTimer = Timer(duration, () {
      if (_closed) {
        return;
      }
      if (_awaitingSecondaryAfterPrimaryClose) {
        unawaited(close());
      } else {
        _abortSecondary(allowRetry: true);
      }
    });
  }

  Future<void> _startHandover() async {
    if (_closed || _handingOver) {
      return;
    }
    _handingOver = true;

    FlvUpstreamTarget? nextTarget;
    try {
      nextTarget = await _proxy._resolveNextTarget();
    } catch (_) {
      if (_closed) {
        return;
      }
      _handingOver = false;
      _scheduleRetry();
      return;
    }

    if (_closed) {
      return;
    }
    if (nextTarget == null) {
      _handingOver = false;
      return;
    }

    final opened = await _proxy._openCandidateUpstream(nextTarget);
    if (_closed) {
      if (opened != null) {
        await opened.cancel();
      }
      return;
    }
    if (opened == null) {
      _handingOver = false;
      _scheduleRetry();
      return;
    }

    _secondary = opened;
    _secondaryTarget = nextTarget;
    _stitcher.beginHandover();
    _armHandoverTimeout(_proxy._handoverTimeout);
    _attachUpstream(opened);
  }

  void _emit(List<Uint8List> chunks) {
    if (_closed || chunks.isEmpty) {
      return;
    }
    try {
      for (final chunk in chunks) {
        if (chunk.isNotEmpty) {
          _response.add(chunk);
        }
      }
    } catch (_) {
      unawaited(close());
    }
  }

  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;

    _refreshTimer?.cancel();
    _refreshTimer = null;
    _handoverTimer?.cancel();
    _handoverTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;

    final primary = _primary;
    _primary = null;
    final secondary = _secondary;
    _secondary = null;
    _secondaryTarget = null;

    if (identical(_proxy._activeSession, this)) {
      _proxy._activeSession = null;
    }

    if (primary != null) {
      await primary.cancel();
    }
    if (secondary != null) {
      await secondary.cancel();
    }

    try {
      await _response.close();
    } catch (_) {}
  }
}
