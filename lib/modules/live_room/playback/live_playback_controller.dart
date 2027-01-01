import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/data/live_room_repository.dart';
import 'package:simple_live_app/modules/live_room/playback/local_flv_proxy.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_core/simple_live_core.dart';

typedef FlvProxyFactory =
    LocalFlvProxy Function({
      required FlvUpstreamTarget initialTarget,
      required FlvTargetResolver resolveNextTarget,
      FlvTargetSwitchedCallback? onTargetSwitched,
    });

class _SilentRenewalSnapshot {
  const _SilentRenewalSnapshot({
    required this.detail,
    required this.qualities,
    required this.currentQuality,
    required this.lines,
    required this.currentLine,
    required this.headers,
  });

  final LiveRoomDetail detail;
  final List<LivePlayQuality> qualities;
  final int currentQuality;
  final List<String> lines;
  final int currentLine;
  final Map<String, String> headers;
}

/// 直播间播放状态与 media_kit 播放器生命周期。
///
/// 页面只读取这里的高层状态；真正的清晰度、线路、重试和地址续期都在
/// 这个控制器里完成，避免异步请求的旧结果覆盖新房间或新线路。
class LivePlaybackController extends ChangeNotifier {
  LivePlaybackController({
    required this.site,
    required String roomId,
    required this.repository,
    bool createPlayer = true,
    Player? player,
    LiveRoomSettingsStore? settingsStore,
    @visibleForTesting this._openMediaOverride,
    @visibleForTesting this._flvProxyFactory,
  }) : _settingsStore = settingsStore ?? LiveRoomSettingsStore.instance,
       _player = player ?? (createPlayer ? Player() : null) {
    _roomId = roomId;
    if (_player != null) {
      _videoController = VideoController(
        _player,
        configuration: _buildVideoConfiguration(),
      );
      _bindPlayer(_player);
    }
  }

  Site site;
  LiveRoomRepository repository;

  VideoControllerConfiguration _buildVideoConfiguration() {
    return buildVideoConfiguration(
      isAndroid: Platform.isAndroid,
      compatibilityMode: _settingsStore.compatibilityMode,
      hardwareDecode: _settingsStore.hardwareDecode,
    );
  }

  @visibleForTesting
  static VideoControllerConfiguration buildVideoConfiguration({
    required bool isAndroid,
    required bool compatibilityMode,
    required bool hardwareDecode,
  }) {
    if (isAndroid && compatibilityMode) {
      return const VideoControllerConfiguration(
        vo: 'mediacodec_embed',
        hwdec: 'mediacodec',
      );
    }
    return VideoControllerConfiguration(
      enableHardwareAcceleration: hardwareDecode,
      androidAttachSurfaceAfterVideoParameters: false,
    );
  }

  final LiveRoomSettingsStore _settingsStore;
  final Player? _player;
  final Future<void> Function(String url, Map<String, String> headers)?
  _openMediaOverride;
  final FlvProxyFactory? _flvProxyFactory;
  LocalFlvProxy? _flvProxy;
  VideoController? _videoController;
  LiveRoomDetail? _detail;

  late String _roomId;
  List<LivePlayQuality> _qualities = const [];
  List<String> _lines = const [];
  int _currentQuality = 0;
  int _currentLine = 0;
  Map<String, String> _headers = const {};

  bool _loading = false;
  bool _playing = false;
  bool _buffering = false;
  bool _notLive = false;
  bool _opening = false;
  bool _handlingFailure = false;
  bool _disposed = false;
  String? _error;
  bool _isVertical = false;

  int _generation = 0;
  int _retryCount = 0;
  int _recoveryCount = 0;
  DateTime? _urlIssuedAt;
  Duration? _startPosition;
  Timer? _refreshTimer;
  Future<void> _playerTask = Future<void>.value();

  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<bool>? _bufferingSubscription;
  StreamSubscription<String>? _errorSubscription;
  StreamSubscription<bool>? _completedSubscription;
  StreamSubscription<int?>? _widthSubscription;
  StreamSubscription<int?>? _heightSubscription;

  LiveRoomDetail? get detail => _detail;
  String get roomId => _roomId;
  Player? get player => _player;
  VideoController? get videoController => _videoController;

  List<LivePlayQuality> get qualities => _qualities;
  List<String> get lines => _lines;
  int get currentQuality => _currentQuality;
  int get currentLine => _currentLine;
  String get qualityLabel =>
      _qualities.isEmpty ? "画质" : _qualities[_currentQuality].quality;
  String get lineLabel => _lines.isEmpty ? "线路" : "线路${_currentLine + 1}";
  String? get currentUrl {
    if (_lines.isEmpty) {
      return null;
    }
    final url = _lines[_currentLine.clamp(0, _lines.length - 1)];
    return _settingsStore.forceHttps
        ? url.replaceAll("http://", "https://")
        : url;
  }

  bool get loading => _loading;
  bool get playing => _playing;
  bool get buffering => _buffering;
  bool get notLive => _notLive;
  bool get isVertical => _isVertical;
  String? get error => _error;
  bool get hasVideo => _videoController != null;

  @visibleForTesting
  Uri? get seamlessProxyUrl => _flvProxy?.streamUri;

  @visibleForTesting
  bool get isUsingSeamlessProxy => _flvProxy != null;

  @visibleForTesting
  static bool shouldUseSeamlessFlvProxy({
    required Site site,
    required String url,
    required bool isRecord,
    required Duration? startPosition,
  }) {
    if (site.id != Constant.kDouyu || isRecord || startPosition != null) {
      return false;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.path.toLowerCase().endsWith('.flv')) {
      return false;
    }
    return FlvUpstreamTarget.parseExpireSeconds(url) > 0;
  }

  String _applyForceHttps(String url) {
    return _settingsStore.forceHttps
        ? url.replaceAll("http://", "https://")
        : url;
  }

  Future<void> _closeFlvProxy() async {
    final proxy = _flvProxy;
    _flvProxy = null;
    if (proxy != null) {
      await proxy.close();
    }
  }

  Future<void> _queuePlayer(Future<void> Function() action) {
    final next = _playerTask.catchError((_) {}).then((_) => action());
    _playerTask = next.catchError((_) {});
    return next;
  }

  void _stopPlayer() {
    final player = _player;
    if (player == null) {
      return;
    }
    unawaited(_queuePlayer(() => player.stop()).catchError((_) {}));
  }

  /// 复用同一个播放器切换到另一个直播间。
  void switchRoom({
    required Site site,
    required String roomId,
    required LiveRoomRepository repository,
  }) {
    if (_disposed) {
      return;
    }
    _generation += 1;
    this.site = site;
    this.repository = repository;
    _roomId = roomId;
    _detail = null;
    _qualities = const [];
    _lines = const [];
    _headers = const {};
    _startPosition = null;
    _currentQuality = 0;
    _currentLine = 0;
    _loading = false;
    _playing = false;
    _buffering = false;
    _notLive = false;
    _error = null;
    _isVertical = false;
    _retryCount = 0;
    _recoveryCount = 0;
    _opening = false;
    _handlingFailure = false;
    _cancelRefreshTimer();
    unawaited(_closeFlvProxy());
    _stopPlayer();
    _notify();
  }

  /// 加载房间详情对应的清晰度和播放地址。
  Future<void> attach(LiveRoomDetail detail) async {
    if (_disposed) {
      return;
    }
    final generation = ++_generation;
    _detail = detail;
    _roomId = detail.roomId;
    _notLive = !(detail.status || detail.isRecord);
    _error = null;
    _qualities = const [];
    _lines = const [];
    _currentQuality = 0;
    _currentLine = 0;
    _retryCount = 0;
    _recoveryCount = 0;
    _isVertical = false;
    _opening = false;
    _cancelRefreshTimer();
    unawaited(_closeFlvProxy());

    if (_notLive) {
      _loading = false;
      _playing = false;
      _buffering = false;
      _stopPlayer();
      _notify();
      return;
    }

    await _loadStream(generation);
  }

  /// 重新拉取房间信息、清晰度和地址，用于刷新按钮、斗鱼地址过期和失败恢复。
  Future<void> refresh() async {
    if (_disposed) {
      return;
    }
    _recoveryCount = 0;
    await _refreshDetail();
  }

  Future<void> _recover() async {
    if (_disposed) {
      return;
    }
    await _refreshDetail();
  }

  Future<void> _refreshDetail() async {
    final generation = ++_generation;
    _opening = false;
    _loading = true;
    _error = null;
    _notify();

    try {
      final detail = await repository.getRoomDetail(_roomId);
      if (!_isCurrent(generation)) {
        return;
      }
      _detail = detail;
      _roomId = detail.roomId;
      _notLive = !(detail.status || detail.isRecord);
      if (_notLive) {
        _loading = false;
        _playing = false;
        _buffering = false;
        _lines = const [];
        _cancelRefreshTimer();
        unawaited(_closeFlvProxy());
        _stopPlayer();
        _notify();
        return;
      }
      await _loadStream(generation, keepSelection: true);
    } catch (e) {
      if (!_isCurrent(generation)) {
        return;
      }
      _loading = false;
      _error = _describeError(e);
      _notify();
    }
  }

  Future<void> _loadStream(int generation, {bool keepSelection = false}) async {
    final detail = _detail;
    if (detail == null) {
      return;
    }

    _opening = false;
    _loading = true;
    _error = null;
    _notify();

    try {
      final qualities = await repository.getPlayQualities(detail);
      if (!_isCurrent(generation)) {
        return;
      }
      if (qualities.isEmpty) {
        throw StateError("无法读取播放清晰度");
      }

      final previousQuality = _currentQuality;
      _qualities = List.unmodifiable(qualities);
      var preferredQuality = previousQuality.clamp(0, _qualities.length - 1);
      if (!keepSelection) {
        final level = await _settingsStore.effectiveQualityLevel();
        if (!_isCurrent(generation)) {
          return;
        }
        preferredQuality = LiveRoomSettingsStore.qualityIndexForLength(
          _qualities.length,
          level,
        );
      }
      _currentQuality = preferredQuality;

      final playUrl = await repository.getPlayUrls(
        detail,
        _qualities[_currentQuality],
      );
      if (!_isCurrent(generation)) {
        return;
      }
      if (playUrl.urls.isEmpty) {
        throw StateError("无法读取播放地址");
      }

      final appliedQuality = _appliedQualityIndex(playUrl.appliedQualityData);
      if (appliedQuality != null) {
        _currentQuality = appliedQuality;
      }
      _lines = List.unmodifiable(playUrl.urls);
      _headers = _buildHeaders(playUrl.headers);
      _startPosition = playUrl.startPosition;
      _currentLine = _currentLine.clamp(0, _lines.length - 1);
      _urlIssuedAt = DateTime.now();
      _retryCount = 0;
      await _openCurrent(generation);
    } catch (e) {
      if (!_isCurrent(generation)) {
        return;
      }
      _loading = false;
      _error = _describeError(e);
      _notify();
    }
  }

  Future<void> _openCurrent(int generation) async {
    if (_lines.isEmpty) {
      _loading = false;
      _playing = false;
      _buffering = false;
      _error = "播放地址为空";
      _notify();
      return;
    }

    _cancelRefreshTimer();
    await _closeFlvProxy();
    if (!_isCurrent(generation)) {
      return;
    }

    final lineIndex = _currentLine.clamp(0, _lines.length - 1);
    final url = _applyForceHttps(_lines[lineIndex]);
    final fallbackUrls = <String>[
      for (var i = 0; i < _lines.length; i++)
        if (i != lineIndex) _applyForceHttps(_lines[i]),
    ];

    _opening = true;
    _buffering = true;
    _notify();

    var usingSeamlessProxy = false;
    try {
      final player = _player;
      final openMediaOverride = _openMediaOverride;
      if (player != null || openMediaOverride != null) {
        var openUrl = url;
        var openHeaders = _headers;

        final useProxy = shouldUseSeamlessFlvProxy(
          site: site,
          url: url,
          isRecord: _detail?.isRecord ?? false,
          startPosition: _startPosition,
        );
        if (useProxy) {
          final expireSeconds = FlvUpstreamTarget.parseExpireSeconds(url);
          final initialTarget = FlvUpstreamTarget(
            url: url,
            headers: _headers,
            expireSeconds: expireSeconds,
            fallbackUrls: fallbackUrls,
          );
          final factory = _flvProxyFactory;
          final proxy = factory != null
              ? factory(
                  initialTarget: initialTarget,
                  resolveNextTarget: () => _resolveSilentRenewal(generation),
                  onTargetSwitched: (target) =>
                      _onSilentTargetSwitched(generation, target),
                )
              : LocalFlvProxy(
                  initialTarget: initialTarget,
                  resolveNextTarget: () => _resolveSilentRenewal(generation),
                  onTargetSwitched: (target) =>
                      _onSilentTargetSwitched(generation, target),
                );
          try {
            final proxyUri = await proxy.start();
            if (!_isCurrent(generation)) {
              await proxy.close();
              return;
            }
            _flvProxy = proxy;
            openUrl = proxyUri.toString();
            openHeaders = const {};
            usingSeamlessProxy = true;
          } catch (_) {
            await proxy.close();
          }
        }

        if (openMediaOverride != null) {
          await openMediaOverride(openUrl, openHeaders);
        } else if (player != null) {
          await _queuePlayer(() async {
            if (!_isCurrent(generation)) {
              return;
            }
            await player.open(
              Media(openUrl, httpHeaders: openHeaders),
              play: true,
            );
            if (!_isCurrent(generation)) {
              return;
            }
            final startPosition = _startPosition;
            if (startPosition != null && startPosition > Duration.zero) {
              await _seekToPosition(player, startPosition, generation);
            }
          });
        }
      }
      if (!_isCurrent(generation)) {
        return;
      }
      _playing = true;
      _loading = false;
      _error = null;
      _urlIssuedAt = DateTime.now();
      if (!usingSeamlessProxy) {
        _scheduleRefresh();
      }
    } catch (e) {
      if (usingSeamlessProxy) {
        await _closeFlvProxy();
      }
      if (_isCurrent(generation)) {
        _error = _describeError(e);
        _loading = false;
        _playing = false;
      }
    } finally {
      if (_isCurrent(generation)) {
        _opening = false;
        _buffering = false;
        _notify();
      }
    }
  }

  Future<FlvUpstreamTarget?> _resolveSilentRenewal(int generation) async {
    if (!_isCurrent(generation)) {
      return null;
    }
    final detail = await repository.getRoomDetail(_roomId);
    if (!_isCurrent(generation)) {
      return null;
    }
    if (!(detail.status || detail.isRecord)) {
      _detail = detail;
      _roomId = detail.roomId;
      _notLive = true;
      _loading = false;
      _playing = false;
      _buffering = false;
      _lines = const [];
      _cancelRefreshTimer();
      unawaited(_closeFlvProxy());
      _stopPlayer();
      _notify();
      return null;
    }

    final qualities = await repository.getPlayQualities(detail);
    if (!_isCurrent(generation)) {
      return null;
    }
    if (qualities.isEmpty) {
      throw StateError("无法读取播放清晰度");
    }

    final currentQualityName =
        _qualities.isNotEmpty &&
            _currentQuality >= 0 &&
            _currentQuality < _qualities.length
        ? _qualities[_currentQuality].quality
        : null;
    var matchedIndex = currentQualityName == null
        ? -1
        : qualities.indexWhere((q) => q.quality == currentQualityName);
    if (matchedIndex < 0) {
      matchedIndex = _currentQuality.clamp(0, qualities.length - 1);
    }

    final playUrl = await repository.getPlayUrls(
      detail,
      qualities[matchedIndex],
    );
    if (!_isCurrent(generation)) {
      return null;
    }
    if (playUrl.urls.isEmpty) {
      throw StateError("无法读取播放地址");
    }

    final appliedIndex =
        _appliedQualityIndexIn(qualities, playUrl.appliedQualityData) ??
        matchedIndex;
    final lines = List<String>.unmodifiable(playUrl.urls);
    final headers = _buildHeaders(playUrl.headers);
    final lineIndex = _currentLine.clamp(0, lines.length - 1);
    final selectedUrl = _applyForceHttps(lines[lineIndex]);
    final fallbackUrls = <String>[
      for (var i = 0; i < lines.length; i++)
        if (i != lineIndex) _applyForceHttps(lines[i]),
    ];

    return FlvUpstreamTarget(
      url: selectedUrl,
      headers: headers,
      expireSeconds: FlvUpstreamTarget.parseExpireSeconds(selectedUrl),
      fallbackUrls: fallbackUrls,
      metadata: _SilentRenewalSnapshot(
        detail: detail,
        qualities: List<LivePlayQuality>.unmodifiable(qualities),
        currentQuality: appliedIndex,
        lines: lines,
        currentLine: lineIndex,
        headers: headers,
      ),
    );
  }

  void _onSilentTargetSwitched(int generation, FlvUpstreamTarget target) {
    if (!_isCurrent(generation)) {
      return;
    }
    final snapshot = target.metadata;
    if (snapshot is _SilentRenewalSnapshot) {
      _detail = snapshot.detail;
      _roomId = snapshot.detail.roomId;
      _qualities = snapshot.qualities;
      _currentQuality = snapshot.currentQuality;
      _lines = snapshot.lines;
      _currentLine = snapshot.currentLine;
      _headers = snapshot.headers;
    }
    _urlIssuedAt = DateTime.now();
    _retryCount = 0;
    _notify();
  }

  Future<void> _seekToPosition(
    Player player,
    Duration position,
    int generation,
  ) async {
    // 轮播视频刚打开时还没拿到时长，立即 seek 可能被忽略。
    for (var i = 0; i < 30; i++) {
      if (!_isCurrent(generation) || player.state.duration > Duration.zero) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!_isCurrent(generation)) {
      return;
    }
    await player.seek(position);
  }

  Future<void> selectQuality(int index) async {
    if (_disposed ||
        _qualities.isEmpty ||
        index < 0 ||
        index >= _qualities.length) {
      return;
    }
    if (index == _currentQuality) {
      return;
    }

    final detail = _detail;
    if (detail == null) {
      return;
    }

    final previousQuality = _currentQuality;
    final previousLines = _lines;
    final previousHeaders = _headers;
    final previousLine = _currentLine;
    final generation = ++_generation;
    _opening = false;
    _loading = true;
    _error = null;
    _recoveryCount = 0;
    _notify();

    try {
      final playUrl = await repository.getPlayUrls(detail, _qualities[index]);
      if (!_isCurrent(generation)) {
        return;
      }
      if (playUrl.urls.isEmpty) {
        throw StateError("无法读取播放地址");
      }

      _currentQuality =
          _appliedQualityIndex(playUrl.appliedQualityData) ?? index;
      _lines = List.unmodifiable(playUrl.urls);
      _headers = _buildHeaders(playUrl.headers);
      _startPosition = playUrl.startPosition;
      _currentLine = 0;
      _retryCount = 0;
      await _openCurrent(generation);
    } catch (e) {
      if (!_isCurrent(generation)) {
        return;
      }
      _currentQuality = previousQuality;
      _lines = previousLines;
      _headers = previousHeaders;
      _currentLine = previousLine;
      _loading = false;
      _error = _describeError(e);
      _notify();
    }
  }

  Future<void> selectLine(int index) async {
    if (_disposed || _lines.isEmpty || index < 0 || index >= _lines.length) {
      return;
    }
    if (index == _currentLine) {
      return;
    }

    _currentLine = index;
    _retryCount = 0;
    _recoveryCount = 0;
    final generation = ++_generation;
    await _openCurrent(generation);
  }

  void togglePlay() {
    if (_disposed) {
      return;
    }
    final player = _player;
    if (player == null) {
      _playing = !_playing;
      _notify();
      return;
    }
    if (player.state.playing) {
      unawaited(player.pause());
    } else {
      unawaited(player.play());
    }
  }

  Future<void> retry() async {
    if (_detail == null) {
      return;
    }
    await refresh();
  }

  void _bindPlayer(Player player) {
    _playingSubscription = player.stream.playing.listen((value) {
      if (_playing == value) {
        return;
      }
      _playing = value;
      _notify();
    });

    _bufferingSubscription = player.stream.buffering.listen((value) {
      if (_buffering == value) {
        return;
      }
      _buffering = value;
      _notify();
    });

    _errorSubscription = player.stream.error.listen((message) {
      if (_disposed || _opening || message.contains('no sound.')) {
        return;
      }
      unawaited(_handlePlaybackFailure(message));
    });

    _completedSubscription = player.stream.completed.listen((value) {
      if (!value || _disposed || _opening) {
        return;
      }
      unawaited(_handleCompleted());
    });

    _widthSubscription = player.stream.width.listen(
      (_) => _updateOrientation(),
    );
    _heightSubscription = player.stream.height.listen(
      (_) => _updateOrientation(),
    );
  }

  void _updateOrientation() {
    final player = _player;
    if (player == null) {
      return;
    }
    final width = player.state.width ?? 16;
    final height = player.state.height ?? 9;
    final vertical = height > width;
    if (_isVertical == vertical) {
      return;
    }
    _isVertical = vertical;
    _notify();
  }

  Future<void> _handleCompleted() async {
    if (_disposed || _handlingFailure || _detail == null) {
      return;
    }
    if (_detail!.isRecord) {
      _handlingFailure = true;
      try {
        await _recover();
      } finally {
        _handlingFailure = false;
        if (!_disposed) {
          _notify();
        }
      }
      return;
    }
    await _handlePlaybackFailure("直播流已结束");
  }

  Future<void> _handlePlaybackFailure(String message) async {
    if (_disposed ||
        _handlingFailure ||
        _lines.isEmpty ||
        _detail == null ||
        _notLive) {
      return;
    }
    _handlingFailure = true;
    final failureGeneration = _generation;
    try {
      if (_retryCount < 2) {
        _retryCount += 1;
        await Future<void>.delayed(Duration(milliseconds: 400 * _retryCount));
        if (_disposed || _generation != failureGeneration || _lines.isEmpty) {
          return;
        }
        await _openCurrent(++_generation);
        return;
      }

      if (_currentLine + 1 < _lines.length) {
        _currentLine += 1;
        _retryCount = 0;
        await _openCurrent(++_generation);
        return;
      }

      if (_recoveryCount >= 2) {
        _retryCount = 0;
        _loading = false;
        _playing = false;
        _buffering = false;
        _error = _describeError(message);
        return;
      }

      _recoveryCount += 1;
      _retryCount = 0;
      _loading = true;
      _error = null;
      _notify();
      await _recover();
      if (!_disposed && _error == null) {
        return;
      }
      _error = _describeError(message);
    } finally {
      _handlingFailure = false;
      if (!_disposed) {
        _notify();
      }
    }
  }

  void _scheduleRefresh() {
    _cancelRefreshTimer();
    if (site.id != Constant.kDouyu || _lines.isEmpty) {
      return;
    }

    final url = _lines[_currentLine.clamp(0, _lines.length - 1)];
    final expire = int.tryParse(
      Uri.tryParse(url)?.queryParameters["expire"] ?? "",
    );
    if (expire == null || expire <= 0) {
      return;
    }

    final issuedAt = _urlIssuedAt ?? DateTime.now();
    final lead = (expire ~/ 4).clamp(15, 75).toInt();
    var delay =
        Duration(seconds: expire - lead) - DateTime.now().difference(issuedAt);
    if (delay < const Duration(seconds: 3)) {
      delay = const Duration(seconds: 3);
    }
    _refreshTimer = Timer(delay, () {
      unawaited(_recover());
    });
  }

  void _cancelRefreshTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  int? _appliedQualityIndex(dynamic appliedQualityData) {
    return _appliedQualityIndexIn(_qualities, appliedQualityData);
  }

  int? _appliedQualityIndexIn(
    List<LivePlayQuality> qualities,
    dynamic appliedQualityData,
  ) {
    if (appliedQualityData == null || qualities.isEmpty) {
      return null;
    }
    final applied = appliedQualityData.toString();
    final index = qualities.indexWhere(
      (quality) => quality.data.toString() == applied,
    );
    return index < 0 ? null : index;
  }

  Map<String, String> _buildHeaders(Map<String, String>? extra) {
    final headers = <String, String>{...?extra};
    headers.putIfAbsent(
      "user-agent",
      () =>
          "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
          "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36 Edg/126.0.0.0",
    );

    switch (site.id) {
      case Constant.kBiliBili:
        headers.putIfAbsent("referer", () => "https://live.bilibili.com/");
        break;
      case Constant.kDouyu:
        headers.putIfAbsent("referer", () => "https://www.douyu.com/$_roomId");
        break;
      case Constant.kHuya:
        headers.putIfAbsent("referer", () => "https://www.huya.com/$_roomId");
        break;
      case Constant.kDouyin:
        headers.putIfAbsent(
          "referer",
          () => "https://live.douyin.com/$_roomId",
        );
        break;
    }

    return Map.unmodifiable(headers);
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  String _describeError(Object error) {
    if (error is CoreError) {
      if (error.message.trim().isNotEmpty) {
        return error.message.trim();
      }
      if (error.statusCode != 0) {
        return error.statusCodeToString(error.statusCode);
      }
    }
    var text = error.toString().trim();
    text = text.replaceFirst(RegExp(r'^Exception:\s*'), '');
    text = text.replaceFirst(RegExp(r'^Error:\s*'), '');
    text = text.replaceFirst(RegExp(r'^Bad state:\s*'), '');
    if (text.contains("\n")) {
      text = text.split("\n").first.trim();
    }
    return text.isEmpty ? "播放失败，请稍后重试" : text;
  }

  @override
  void dispose() {
    _disposed = true;
    _generation += 1;
    _cancelRefreshTimer();
    unawaited(_closeFlvProxy());
    unawaited(_playingSubscription?.cancel());
    unawaited(_bufferingSubscription?.cancel());
    unawaited(_errorSubscription?.cancel());
    unawaited(_completedSubscription?.cancel());
    unawaited(_widthSubscription?.cancel());
    unawaited(_heightSubscription?.cancel());
    final player = _player;
    if (player != null) {
      unawaited(_playerTask.catchError((_) {}).whenComplete(player.dispose));
    }
    super.dispose();
  }
}
