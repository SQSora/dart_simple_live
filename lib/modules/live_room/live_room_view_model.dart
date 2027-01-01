import 'dart:async';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/widgets.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/live_room/data/live_room_repository.dart';
import 'package:simple_live_app/modules/live_room/live_room_urls.dart';
import 'package:simple_live_app/modules/live_room/models/chat_message.dart';
import 'package:simple_live_app/modules/live_room/models/danmaku_settings_target.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_core/simple_live_core.dart';

class LiveRoomViewModel extends ChangeNotifier
    with WidgetsBindingObserver
    implements DanmakuSettingsTarget {
  LiveRoomViewModel({
    required Site site,
    required LiveRoomItem room,
    required this.playback,
    required this.repository,
    this.trackVisit = true,
    bool autoLoad = true,
    this.repositoryFactory,
    DanmakuSettingsStore? settingsStore,
    AutoExitSettingsStore? autoExitStore,
    LiveRoomSettingsStore? liveSettingsStore,
    this.onAutoExitExpired,
  }) : _site = site,
       _room = room,
       _settingsStore = settingsStore ?? DanmakuSettingsStore.instance,
       _autoExitStore = autoExitStore ?? AutoExitSettingsStore.instance,
       _liveSettingsStore =
           liveSettingsStore ?? LiveRoomSettingsStore.instance {
    WidgetsBinding.instance.addObserver(this);
    followed = FollowService.instance.isFollowed(site.id, room.roomId);
    _loadSettings();
    _initAutoExit();
    playback.addListener(_onPlaybackChanged);
    if (autoLoad) {
      unawaited(load());
    }
  }

  /// 当前站点，切换关注主播时会变化。
  Site _site;
  Site get site => _site;

  LiveRoomItem _room;
  LiveRoomItem get room => _room;

  LiveRoomDetail? _detail;
  LiveRoomDetail? get detail => _detail;

  final LivePlaybackController playback;
  LiveRoomRepository repository;
  final LiveRoomRepository Function(Site site)? repositoryFactory;

  final bool trackVisit;
  final DanmakuSettingsStore _settingsStore;
  final AutoExitSettingsStore _autoExitStore;
  final LiveRoomSettingsStore _liveSettingsStore;
  final VoidCallback? onAutoExitExpired;

  bool autoExitEnabled = false;
  bool autoExitGlobal = false;
  bool delayAutoExit = false;
  int autoExitMinutes = AutoExitSettingsStore.defaultMinutes;
  final ValueNotifier<int> autoExitRemainingNotifier = ValueNotifier(0);
  Timer? _autoExitTimer;
  bool _autoExitExpired = false;

  bool get autoExitGlobalLocked =>
      autoExitGlobal && !delayAutoExit && autoExitEnabled;
  int get autoExitRemaining => autoExitRemainingNotifier.value;

  bool followed = false;
  bool loading = false;
  String? error;
  bool isRefreshing = false;

  @override
  bool danmakuEnabled = true;

  /// 直播间“设置”Tab 里弹幕配置的展开状态，随当前直播间保持。
  bool danmakuSettingsExpanded = false;

  @override
  double danmakuArea = 0.8;

  @override
  double danmakuFontSize = 16;

  @override
  double danmakuOpacity = 1.0;

  @override
  int danmakuFontWeight = 4;

  @override
  int danmakuDuration = 10;

  @override
  int danmakuTopMargin = 0;

  @override
  int danmakuBottomMargin = 0;

  final List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => List.unmodifiable(_messages);

  /// 聊天列表是否跟在新消息（底部）。
  ///
  /// 用户上滑看历史时为 false：此时不裁剪头部消息，避免阅读位置被顶走；
  /// 回到列表底部后再一次性裁回上限。
  bool _chatPinned = true;

  LiveDanmaku? _liveDanmaku;
  DanmakuController? _danmakuController;
  int _online = 0;
  int _loadGeneration = 0;
  bool _disposed = false;
  String? _lastCountedFollowId;
  final ValueNotifier<String> liveDurationNotifier = ValueNotifier("00:00:00");

  /// 聊天消息单独通知，避免每条弹幕都重建整个直播间页面。
  final ValueNotifier<int> chatRevision = ValueNotifier(0);
  Timer? _durationTimer;

  /// 跟底时保留的聊天条数。
  static const int chatMessageLimit = 200;

  /// 用户看历史时允许的聊天条数；达到上限后一次裁掉 [chatTrimChunk] 条，
  /// 避免每条新消息都把阅读位置顶走一条。
  static const int chatMessageLimitUnpinned = 2000;

  /// 看历史时一次裁掉的条数。
  static const int chatTrimChunk = 500;

  /// 聊天列表是否停在底部，由 `ChatList` 上报。
  void setChatPinned(bool pinned) {
    if (_disposed || _chatPinned == pinned) {
      return;
    }
    _chatPinned = pinned;
    if (pinned) {
      _trimChat();
    }
  }

  void _trimChat() {
    if (_messages.length <= chatMessageLimit) {
      return;
    }
    _messages.removeRange(0, _messages.length - chatMessageLimit);
    _bumpChat();
  }

  void _appendMessage(ChatMessage message) {
    if (_chatPinned) {
      if (_messages.length >= chatMessageLimit) {
        _messages.removeAt(0);
      }
    } else if (_messages.length >= chatMessageLimitUnpinned) {
      _messages.removeRange(0, chatTrimChunk);
    }
    _messages.add(message);
    _bumpChat();
  }

  String get liveDuration => liveDurationNotifier.value;

  String get title => _detail?.title ?? _room.title;
  String get userName => _detail?.userName ?? _room.userName;
  String get userAvatar {
    final detailAvatar = _detail?.userAvatar ?? "";
    return detailAvatar.isNotEmpty ? detailAvatar : _room.userAvatar;
  }

  String get cover => _detail?.cover ?? _room.cover;
  int get online => _online > 0 ? _online : (_detail?.online ?? _room.online);
  String get liveUrl => _detail?.url ?? buildLiveRoomUrl(_site, _room.roomId);
  String get introduction => _detail?.introduction ?? "";
  String get notice => _detail?.notice ?? "";
  String get categoryName => _detail?.categoryName ?? "";
  String get playUrl => playback.currentUrl ?? "";
  bool get playing => playback.playing;
  bool get notLive => playback.notLive;
  bool get isReplay => _detail?.isRecord ?? false;
  bool get playbackLoading => playback.loading;
  bool get buffering => playback.buffering;
  String? get playbackError => playback.error;

  List<LivePlayQuality> get qualities => playback.qualities;
  List<String> get qualityLabels =>
      playback.qualities.map((item) => item.quality).toList();
  String get quality => playback.qualityLabel;

  List<String> get lines =>
      List.generate(playback.lines.length, (index) => "线路${index + 1}");
  String get line => playback.lineLabel;

  int get currentQuality => playback.currentQuality;
  int get currentLine => playback.currentLine;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _bumpChat() {
    if (!_disposed) {
      chatRevision.value += 1;
    }
  }

  void _loadSettings() {
    danmakuEnabled = _settingsStore.enabled;
    danmakuArea = _settingsStore.area;
    danmakuFontSize = _settingsStore.fontSize;
    danmakuOpacity = _settingsStore.opacity;
    danmakuFontWeight = _settingsStore.fontWeight;
    danmakuDuration = _settingsStore.duration;
    danmakuTopMargin = _settingsStore.topMargin;
    danmakuBottomMargin = _settingsStore.bottomMargin;
  }

  void _initAutoExit() {
    if (_autoExitStore.enabled) {
      autoExitGlobal = true;
      autoExitEnabled = true;
      autoExitMinutes = _autoExitStore.durationMinutes;
      _startAutoExit();
    } else {
      autoExitGlobal = false;
      autoExitEnabled = false;
      autoExitMinutes = _autoExitStore.roomDurationMinutes;
    }
  }

  void setAutoExitEnabled(bool value) {
    if (autoExitGlobalLocked) {
      return;
    }
    if (autoExitEnabled == value) {
      return;
    }
    autoExitEnabled = value;
    if (value) {
      _startAutoExit();
    } else {
      delayAutoExit = false;
      _stopAutoExit();
    }
    _notify();
  }

  Future<void> setAutoExitMinutes(int minutes) async {
    if (minutes <= 0) {
      return;
    }
    minutes = minutes.clamp(1, AutoExitSettingsStore.maxMinutes).toInt();
    autoExitMinutes = minutes;
    await _autoExitStore.setRoomDurationMinutes(minutes);
    if (_disposed) {
      return;
    }
    if (autoExitEnabled) {
      _startAutoExit();
    }
    _notify();
  }

  void beginDelay() {
    delayAutoExit = true;
    autoExitEnabled = true;
    _startAutoExit();
    _notify();
  }

  void closeAutoExitForCurrentRoom() {
    autoExitEnabled = false;
    delayAutoExit = false;
    _stopAutoExit();
    _notify();
  }

  void _startAutoExit() {
    _autoExitTimer?.cancel();
    _autoExitTimer = null;
    _autoExitExpired = false;
    if (_disposed) {
      return;
    }
    if (!autoExitEnabled) {
      autoExitRemainingNotifier.value = 0;
      return;
    }

    autoExitRemainingNotifier.value = autoExitMinutes * 60;
    _autoExitTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = autoExitRemainingNotifier.value - 1;
      if (remaining <= 0) {
        autoExitRemainingNotifier.value = 0;
        _autoExitTimer?.cancel();
        _autoExitTimer = null;
        if (_autoExitExpired) {
          return;
        }
        _autoExitExpired = true;
        onAutoExitExpired?.call();
        return;
      }
      autoExitRemainingNotifier.value = remaining;
    });
  }

  void _stopAutoExit() {
    _autoExitTimer?.cancel();
    _autoExitTimer = null;
    _autoExitExpired = false;
    autoExitRemainingNotifier.value = 0;
  }

  Future<void> load() async {
    final generation = ++_loadGeneration;
    loading = true;
    error = null;
    _durationTimer?.cancel();
    _durationTimer = null;
    _notify();

    try {
      final detail = await repository.getRoomDetail(_room.roomId);
      if (!_isCurrent(generation)) {
        return;
      }

      if (detail.roomId != _room.roomId) {
        await _migrateRoomId(detail);
        if (!_isCurrent(generation)) {
          return;
        }
      }

      _detail = detail;
      _room = LiveRoomItem(
        roomId: detail.roomId,
        title: detail.title,
        cover: detail.cover,
        userName: detail.userName,
        userAvatar: detail.userAvatar,
        online: detail.online,
      );
      _online = detail.online;
      followed = FollowService.instance.isFollowed(_site.id, _room.roomId);
      if (followed) {
        final id = "${_site.id}_${_room.roomId}";
        await FollowService.instance.syncProfile(
          id: id,
          userName: detail.userName,
          face: detail.userAvatar,
        );
        FollowService.instance.updateLiveStatus(
          id: id,
          liveStatus: detail.status ? 2 : (detail.isRecord ? 3 : 1),
          liveStartTime: detail.status ? detail.showTime : null,
        );
      }
      loading = false;
      _notify();

      if (!_isCurrent(generation)) {
        return;
      }
      _recordVisit();
      _startDanmaku(detail);
      _startDurationTimer(detail);
      unawaited(playback.attach(detail));
    } catch (e) {
      if (!_isCurrent(generation)) {
        return;
      }
      loading = false;
      error = _describeError(e);
      liveDurationNotifier.value = "00:00:00";
      _notify();
    }
  }

  Future<void> refresh() async {
    if (isRefreshing) {
      return;
    }
    isRefreshing = true;
    _notify();
    await load();
    isRefreshing = false;
    _notify();
  }

  Future<void> _migrateRoomId(LiveRoomDetail detail) async {
    final oldRoomId = _room.roomId;
    final newRoomId = detail.roomId;
    await FollowService.instance.migrateRoomId(
      site: _site,
      oldRoomId: oldRoomId,
      newRoomId: newRoomId,
      userName: detail.userName,
      face: detail.userAvatar,
      cover: detail.cover,
      roomTitle: detail.title,
    );
    await HistoryService.instance.migrateRoomId(
      site: _site,
      oldRoomId: oldRoomId,
      newRoomId: newRoomId,
      userName: detail.userName,
      face: detail.userAvatar,
      cover: detail.cover,
    );
    _room = LiveRoomItem(
      roomId: newRoomId,
      title: detail.title,
      cover: detail.cover,
      userName: detail.userName,
      userAvatar: detail.userAvatar,
      online: detail.online,
    );
  }

  void _recordVisit() {
    if (!trackVisit) {
      return;
    }

    final currentSite = _site;
    final currentRoom = _room;
    final currentAvatar = userAvatar;
    final isFollowed = followed;
    final id = "${currentSite.id}_${currentRoom.roomId}";
    final shouldCount =
        isFollowed &&
        FollowService.instance.recordWatchCount &&
        _lastCountedFollowId != id;
    if (shouldCount) {
      _lastCountedFollowId = id;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        HistoryService.instance.record(
          site: currentSite,
          room: currentRoom,
          face: currentAvatar.isNotEmpty ? currentAvatar : currentRoom.cover,
        ),
      );
      if (shouldCount) {
        unawaited(FollowService.instance.incrementWatchCount(id));
      }
    });
  }

  void _startDanmaku(LiveRoomDetail detail) {
    _stopDanmaku();
    final args = detail.danmakuData;
    if (args == null) {
      return;
    }

    final danmaku = repository.createDanmaku();
    _liveDanmaku = danmaku;
    danmaku.onMessage = _onDanmakuMessage;
    danmaku.onReady = () => _addSystemMessage("弹幕服务器连接正常");
    danmaku.onClose = (message) => _addSystemMessage(message);
    unawaited(danmaku.start(args));
  }

  void _stopDanmaku() {
    final danmaku = _liveDanmaku;
    _liveDanmaku = null;
    if (!_disposed) {
      _danmakuController?.clear();
    }
    if (danmaku != null) {
      unawaited(danmaku.stop());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // canvas_danmaku 只在 paused 时暂停，不会在 resumed 时恢复。
    if (state == AppLifecycleState.resumed) {
      _danmakuController?.resume();
    }
  }

  void _onDanmakuMessage(LiveMessage message) {
    if (_disposed) {
      return;
    }
    switch (message.type) {
      case LiveMessageType.chat:
        if (_liveSettingsStore.shouldShield(message.message)) {
          return;
        }
        final color = Color.fromARGB(
          255,
          message.color.r,
          message.color.g,
          message.color.b,
        );
        _appendMessage(
          ChatMessage(
            userName: message.userName,
            content: message.message,
            color: color,
          ),
        );
        if (danmakuEnabled) {
          _danmakuController?.addDanmaku(
            DanmakuContentItem(message.message, color: color),
          );
        }
        break;
      case LiveMessageType.online:
        final online = int.tryParse(message.data.toString());
        // B 站等平台的心跳人气值会固定回 1，保留接口或上一次有效热度。
        if (online != null && online > 1) {
          _online = online;
          _notify();
        }
        break;
      case LiveMessageType.superChat:
      case LiveMessageType.gift:
        break;
    }
  }

  void _addSystemMessage(String message) {
    if (_disposed || message.trim().isEmpty) {
      return;
    }
    _appendMessage(
      ChatMessage(userName: "系统", content: message, isSystem: true),
    );
  }

  void initDanmakuController(DanmakuController controller) {
    _danmakuController = controller;
  }

  /// DanmakuScreen 卸载时解除引用，避免对已销毁的 controller 调用 updateOption。
  void detachDanmakuController(DanmakuController? controller) {
    if (_danmakuController == controller) {
      _danmakuController = null;
    }
  }

  DanmakuOption get _danmakuOption => DanmakuOption(
    fontSize: danmakuFontSize,
    area: danmakuArea,
    duration: danmakuDuration,
    opacity: danmakuOpacity,
    fontWeight: (danmakuFontWeight - 1).clamp(0, 8),
  );

  void _updateDanmakuOption() {
    _danmakuController?.updateOption(_danmakuOption);
  }

  Future<bool> toggleFollow() async {
    final id = "${_site.id}_${_room.roomId}";
    try {
      if (followed) {
        await FollowService.instance.unfollow(id);
        followed = false;
      } else {
        final detail = _detail;
        await FollowService.instance.follow(
          site: _site,
          room: _room,
          face: userAvatar.isNotEmpty ? userAvatar : cover,
          liveStatus: detail == null
              ? 0
              : detail.status
              ? 2
              : detail.isRecord
              ? 3
              : 1,
          liveStartTime: detail != null && detail.status
              ? detail.showTime
              : null,
        );
        followed = true;
      }
      _notify();
      return true;
    } catch (_) {
      return false;
    }
  }

  void togglePlaying() {
    playback.togglePlay();
  }

  void toggleDanmakuSettingsExpanded() {
    danmakuSettingsExpanded = !danmakuSettingsExpanded;
    _notify();
  }

  /// 小窗或后台恢复时，canvas_danmaku 需要显式恢复滚动。
  void resumeDanmakuIfEnabled() {
    if (danmakuEnabled) {
      _danmakuController?.resume();
    }
  }

  @override
  void toggleDanmaku() {
    danmakuEnabled = !danmakuEnabled;
    _settingsStore.setEnabled(danmakuEnabled);
    if (danmakuEnabled) {
      _danmakuController?.resume();
    } else {
      // 保留控制器：DanmakuScreen 卸载/重建前仍可能收到消息。
      _danmakuController?.clear();
    }
    _notify();
  }

  Future<void> selectQuality(int index) async {
    await playback.selectQuality(index);
    _notify();
  }

  Future<void> selectLine(int index) async {
    await playback.selectLine(index);
    _notify();
  }

  Future<void> retryPlayback() async {
    await playback.retry();
    _notify();
  }

  @override
  void setDanmakuFontSize(double value) {
    danmakuFontSize = value;
    _settingsStore.setFontSize(value);
    _updateDanmakuOption();
    _notify();
  }

  @override
  void setDanmakuArea(double value) {
    danmakuArea = value;
    _settingsStore.setArea(value);
    _updateDanmakuOption();
    _notify();
  }

  @override
  void setDanmakuOpacity(double value) {
    danmakuOpacity = value;
    _settingsStore.setOpacity(value);
    _updateDanmakuOption();
    _notify();
  }

  @override
  void setDanmakuFontWeight(int value) {
    danmakuFontWeight = value;
    _settingsStore.setFontWeight(value);
    _updateDanmakuOption();
    _notify();
  }

  @override
  void setDanmakuDuration(int value) {
    danmakuDuration = value;
    _settingsStore.setDuration(value);
    _updateDanmakuOption();
    _notify();
  }

  @override
  void setDanmakuTopMargin(int value) {
    danmakuTopMargin = value;
    _settingsStore.setTopMargin(value);
    _notify();
  }

  @override
  void setDanmakuBottomMargin(int value) {
    danmakuBottomMargin = value;
    _settingsStore.setBottomMargin(value);
    _notify();
  }

  /// 在直播间内切换到关注列表中的主播。
  Future<void> switchToUser(FollowUser user) {
    return switchToRoom(
      siteId: user.siteId,
      roomId: user.roomId,
      userName: user.userName,
      face: user.face,
    );
  }

  /// 在直播间内原地切换到另一个房间，供关注列表和播放历史共用。
  Future<void> switchToRoom({
    required String siteId,
    required String roomId,
    required String userName,
    String face = "",
  }) async {
    final targetSite = Sites.allSites[siteId];
    if (targetSite == null) {
      return;
    }
    if (_site.id == targetSite.id && _room.roomId == roomId) {
      return;
    }

    _loadGeneration += 1;
    _stopDanmaku();
    _durationTimer?.cancel();
    _durationTimer = null;
    _messages.clear();
    _chatPinned = true;
    _bumpChat();
    _detail = null;
    _online = 0;
    liveDurationNotifier.value = "00:00:00";
    error = null;
    loading = true;
    final previousSiteId = _site.id;
    _site = targetSite;
    _room = LiveRoomItem(
      roomId: roomId,
      title: userName,
      cover: face,
      userName: userName,
      userAvatar: face,
    );
    followed = FollowService.instance.isFollowed(_site.id, _room.roomId);
    if (previousSiteId != _site.id) {
      repository =
          repositoryFactory?.call(_site) ?? SiteLiveRoomRepository(_site);
    }
    playback.switchRoom(site: _site, roomId: roomId, repository: repository);
    _notify();
    await load();
  }

  void _startDurationTimer(LiveRoomDetail detail) {
    _durationTimer?.cancel();
    _durationTimer = null;
    if (detail.isRecord) {
      liveDurationNotifier.value = "轮播";
      return;
    }
    if (!detail.status) {
      liveDurationNotifier.value = "00:00:00";
      return;
    }
    final showTime = int.tryParse(detail.showTime ?? "");
    if (showTime == null || showTime <= 0) {
      liveDurationNotifier.value = "直播中";
      return;
    }

    void update() {
      if (_disposed) {
        return;
      }
      final rawSeconds =
          DateTime.now().millisecondsSinceEpoch ~/ 1000 - showTime;
      final seconds = rawSeconds < 0 ? 0 : rawSeconds;
      final hours = seconds ~/ 3600;
      final minutes = (seconds % 3600) ~/ 60;
      final rest = seconds % 60;
      liveDurationNotifier.value =
          "${hours.toString().padLeft(2, '0')}:"
          "${minutes.toString().padLeft(2, '0')}:"
          "${rest.toString().padLeft(2, '0')}";
    }

    update();
    _durationTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => update(),
    );
  }

  bool _isCurrent(int generation) =>
      !_disposed && generation == _loadGeneration;

  void _onPlaybackChanged() {
    _notify();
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
    return text.isEmpty ? "操作失败，请稍后重试" : text;
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _loadGeneration += 1;
    _durationTimer?.cancel();
    _autoExitTimer?.cancel();
    autoExitRemainingNotifier.dispose();
    liveDurationNotifier.dispose();
    chatRevision.dispose();
    playback.removeListener(_onPlaybackChanged);
    _stopDanmaku();
    super.dispose();
  }
}
