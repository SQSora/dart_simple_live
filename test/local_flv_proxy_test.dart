import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/playback/flv_parser.dart';
import 'package:simple_live_app/modules/live_room/playback/local_flv_proxy.dart';

import 'flv_parser_test.dart' show buildFlvHeader, buildFlvTag;

/// 模拟斗鱼源站：每条连接共享同一时钟与帧序列，播一段时间后强制断开。
class _MockFlvCdnServer {
  _MockFlvCdnServer({
    required this.totalFrames,
    this.frameInterval = const Duration(milliseconds: 25),
    this.gopFrames = 6,
    this.maxFramesPerConnection = 18,
    this.redirectFirstRequest = false,
  });

  final int totalFrames;
  final Duration frameInterval;
  final int gopFrames;
  final int maxFramesPerConnection;
  final bool redirectFirstRequest;

  HttpServer? _server;
  final List<Map<String, String>> observedHeaders = [];
  int connectionCount = 0;
  int get activeConnections => _activeConnections;
  int _activeConnections = 0;
  int _lastIssuedFrame = 0;
  final List<HttpResponse> _openResponses = [];

  int get port => _server!.port;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((request) {
      unawaited(_handle(request));
    });
  }

  Future<void> _handle(HttpRequest request) async {
    final headers = <String, String>{};
    request.headers.forEach((name, values) {
      headers[name] = values.join(', ');
    });
    observedHeaders.add(headers);

    if (redirectFirstRequest && request.uri.path == '/redirect.flv') {
      request.response.statusCode = HttpStatus.found;
      request.response.headers.set(
        HttpHeaders.locationHeader,
        'http://127.0.0.1:$port/stream.flv',
      );
      await request.response.close();
      return;
    }

    connectionCount += 1;
    _activeConnections += 1;
    final response = request.response;
    _openResponses.add(response);
    response.statusCode = HttpStatus.ok;
    response.headers.set(HttpHeaders.contentTypeHeader, 'video/x-flv');
    response.bufferOutput = false;

    final startFrame = connectionCount == 1
        ? 0
        : ((_lastIssuedFrame ~/ gopFrames) * gopFrames);
    var frame = startFrame;
    var sent = 0;

    response.add(buildFlvHeader());
    response.add(
      buildFlvTag(type: 18, timestamp: 0, payload: [0x02, 0x00, 0x01]),
    );
    response.add(
      buildFlvTag(type: 8, timestamp: 100, payload: [0xAF, 0x00, 0x11, 0x90]),
    );
    response.add(
      buildFlvTag(
        type: 9,
        timestamp: 100,
        payload: [0x17, 0x00, 0x00, 0x00, 0x00, 0x01],
      ),
    );

    final timer = Timer.periodic(frameInterval, (t) async {
      if (sent >= maxFramesPerConnection || frame >= totalFrames) {
        t.cancel();
        _openResponses.remove(response);
        _activeConnections -= 1;
        await response.close().catchError((_) {});
        return;
      }

      final ts = 10000 + frame * 33;
      final isKey = frame % gopFrames == 0;
      final videoPayload = [
        isKey ? 0x17 : 0x27,
        0x01,
        0x00,
        0x00,
        0x00,
        (frame >> 8) & 0xFF,
        frame & 0xFF,
      ];
      final audioPayload = [0xAF, 0x01, (frame >> 8) & 0xFF, frame & 0xFF];

      try {
        response.add(
          buildFlvTag(type: 9, timestamp: ts, payload: videoPayload),
        );
        response.add(
          buildFlvTag(type: 8, timestamp: ts + 10, payload: audioPayload),
        );
      } catch (_) {
        t.cancel();
        _openResponses.remove(response);
        _activeConnections -= 1;
        return;
      }

      if (frame > _lastIssuedFrame) {
        _lastIssuedFrame = frame;
      }
      frame += 1;
      sent += 1;
    });

    unawaited(
      response.done.then(
        (_) {
          if (timer.isActive) {
            timer.cancel();
            _openResponses.remove(response);
            _activeConnections -= 1;
          }
        },
        onError: (_) {
          if (timer.isActive) {
            timer.cancel();
            _openResponses.remove(response);
            _activeConnections -= 1;
          }
        },
      ),
    );
  }

  Future<void> close() async {
    for (final r in List<HttpResponse>.from(_openResponses)) {
      await r.close().catchError((_) {});
    }
    _openResponses.clear();
    await _server?.close(force: true);
  }
}

void main() {
  test(
    'proxy stitches multiple short-lived connections with 302 and preserved headers',
    () async {
      final cdn = _MockFlvCdnServer(
        totalFrames: 42,
        frameInterval: const Duration(milliseconds: 25),
        gopFrames: 5,
        maxFramesPerConnection: 20,
        redirectFirstRequest: true,
      );
      await cdn.start();
      addTearDown(cdn.close);

      var resolveCount = 0;
      final switchedTargets = <String>[];
      final proxy = LocalFlvProxy(
        initialTarget: FlvUpstreamTarget(
          url: 'http://127.0.0.1:${cdn.port}/redirect.flv?expire=300&v=0',
          headers: const {
            'referer': 'https://www.douyu.com/9999',
            'user-agent': 'SimpleLiveTest/1.0',
          },
          expireSeconds: 300,
        ),
        resolveNextTarget: () async {
          resolveCount += 1;
          return FlvUpstreamTarget(
            url:
                'http://127.0.0.1:${cdn.port}/stream.flv?expire=300&v=$resolveCount',
            headers: const {
              'referer': 'https://www.douyu.com/9999',
              'user-agent': 'SimpleLiveTest/1.0',
            },
            expireSeconds: 300,
          );
        },
        onTargetSwitched: (target) => switchedTargets.add(target.url),
        refreshIntervalOverride: const Duration(milliseconds: 220),
        handoverTimeout: const Duration(seconds: 3),
        retryDelay: const Duration(milliseconds: 100),
      );
      final uri = await proxy.start();
      addTearDown(proxy.close);

      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => client.close(force: true));

      final req = await client.getUrl(uri);
      final resp = await req.close();
      expect(resp.statusCode, HttpStatus.ok);
      expect(resp.headers.contentType?.mimeType, 'video/x-flv');

      final received = BytesBuilder();
      await for (final chunk in resp) {
        received.add(chunk);
      }

      final bytes = received.toBytes();
      final parser = FlvStreamParser();
      final tags = parser.addChunk(bytes);

      expect(parser.headerBytes, equals(buildFlvHeader()));
      expect(proxy.handoverCount, greaterThanOrEqualTo(2));
      expect(switchedTargets.length, proxy.handoverCount);

      // 302 重定向和后续请求都必须保留 referer 和 user-agent
      expect(cdn.observedHeaders.length, greaterThanOrEqualTo(3));
      for (final h in cdn.observedHeaders) {
        expect(h['referer'], 'https://www.douyu.com/9999');
        expect(h['user-agent'], 'SimpleLiveTest/1.0');
      }

      // 0 丢帧、0 重复帧，所有视频帧连续递增
      final videoIds = tags
          .where((t) => t.isVideo && t.isMediaData)
          .map((t) => (t.payload[5] << 8) | t.payload[6])
          .toList();
      expect(videoIds, List<int>.generate(42, (i) => i));

      // 时间戳严格单调递增
      final videoTs = tags
          .where((t) => t.isVideo && t.isMediaData)
          .map((t) => t.timestamp)
          .toList();
      for (var i = 1; i < videoTs.length; i++) {
        expect(flvTimestampDelta(videoTs[i], videoTs[i - 1]), greaterThan(0));
      }

      // 音频帧也应完整连续无重复
      final audioIds = tags
          .where((t) => t.isAudio && t.isMediaData)
          .map((t) => (t.payload[2] << 8) | t.payload[3])
          .toList();
      expect(audioIds, List<int>.generate(42, (i) => i));
    },
  );

  test(
    'proxy retries transient resolver failure without dropping stream',
    () async {
      final cdn = _MockFlvCdnServer(
        totalFrames: 30,
        frameInterval: const Duration(milliseconds: 25),
        gopFrames: 5,
        maxFramesPerConnection: 24,
      );
      await cdn.start();
      addTearDown(cdn.close);

      var attempts = 0;
      final proxy = LocalFlvProxy(
        initialTarget: FlvUpstreamTarget(
          url: 'http://127.0.0.1:${cdn.port}/stream.flv?expire=300&v=0',
          headers: const {'referer': 'https://www.douyu.com/1'},
          expireSeconds: 300,
        ),
        resolveNextTarget: () async {
          attempts += 1;
          if (attempts == 1) {
            throw StateError('transient API error');
          }
          return FlvUpstreamTarget(
            url: 'http://127.0.0.1:${cdn.port}/stream.flv?expire=300&v=1',
            headers: const {'referer': 'https://www.douyu.com/1'},
            expireSeconds: 300,
          );
        },
        refreshIntervalOverride: const Duration(milliseconds: 120),
        retryDelay: const Duration(milliseconds: 80),
        maxHandoverRetries: 3,
      );
      final uri = await proxy.start();
      addTearDown(proxy.close);

      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => client.close(force: true));

      final resp = await (await client.getUrl(uri)).close();
      final bytes = await resp.fold<List<int>>([], (acc, c) => acc..addAll(c));
      final tags = FlvStreamParser().addChunk(bytes);
      final videoIds = tags
          .where((t) => t.isVideo && t.isMediaData)
          .map((t) => (t.payload[5] << 8) | t.payload[6])
          .toList();

      expect(attempts, greaterThanOrEqualTo(2));
      expect(proxy.handoverCount, greaterThanOrEqualTo(1));
      expect(videoIds, List<int>.generate(30, (i) => i));
    },
  );

  test('closing client disconnects upstream cleanly', () async {
    final cdn = _MockFlvCdnServer(
      totalFrames: 1000,
      frameInterval: const Duration(milliseconds: 20),
      maxFramesPerConnection: 1000,
    );
    await cdn.start();
    addTearDown(cdn.close);

    final proxy = LocalFlvProxy(
      initialTarget: FlvUpstreamTarget(
        url: 'http://127.0.0.1:${cdn.port}/stream.flv?expire=300',
        headers: const {},
        expireSeconds: 300,
      ),
      resolveNextTarget: () async => null,
    );
    final uri = await proxy.start();
    addTearDown(proxy.close);

    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    addTearDown(() => client.close(force: true));

    final resp = await (await client.getUrl(uri)).close();
    final sub = resp.listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(cdn.activeConnections, 1);

    await sub.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(cdn.activeConnections, 0);
  });
}
