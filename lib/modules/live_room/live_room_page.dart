import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/app_exit.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/data/live_room_repository.dart';
import 'package:simple_live_app/modules/live_room/display/live_display_platform.dart';
import 'package:simple_live_app/modules/live_room/display/live_mini_window_platform.dart';
import 'package:simple_live_app/modules/live_room/display/live_screen_awake_platform.dart';
import 'package:simple_live_app/modules/live_room/gestures/live_gesture_platform.dart';
import 'package:simple_live_app/modules/live_room/background_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/widgets/chat_list.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_switch_panel.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_control_row.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_auto_exit_dialog.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_auto_exit_sheet.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_header.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_info_view.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_settings_tab.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_video_area.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_mini_view.dart';
import 'package:simple_live_app/services/background_playback_platform.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';
import 'package:simple_live_core/simple_live_core.dart';

enum LiveRoomDisplayMode { inline, windowFullscreen, systemFullscreen }

class LiveRoomPage extends StatefulWidget {
  final Site site;
  final LiveRoomItem room;

  /// 是否记录观看历史和观看次数。
  /// 测试中关闭，避免模拟异步环境里挂起 Hive 写入。
  final bool trackVisit;

  /// 测试可注入固定数据源和播放器，避免真实网络与原生解码器。
  final LiveRoomRepository? repository;
  final LiveRoomRepository Function(Site site)? repositoryFactory;
  final LivePlaybackController? playback;
  final bool autoLoad;
  final LiveDisplayPlatform? displayPlatform;
  final LiveGesturePlatform? gesturePlatform;
  final LiveScreenAwakePlatform? screenAwakePlatform;
  final BackgroundPlaybackPlatform? backgroundPlaybackPlatform;
  final LiveMiniWindowPlatform? miniWindowPlatform;

  /// 测试可注入退出行为，避免真正结束进程。
  final Future<void> Function()? exitApp;

  const LiveRoomPage({
    required this.site,
    required this.room,
    this.trackVisit = true,
    this.repository,
    this.repositoryFactory,
    this.playback,
    this.autoLoad = true,
    this.displayPlatform,
    this.gesturePlatform,
    this.screenAwakePlatform,
    this.backgroundPlaybackPlatform,
    this.miniWindowPlatform,
    this.exitApp,
    super.key,
  });

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage> {
  late final LiveRoomRepository _repository;
  late final LivePlaybackController _playback;
  late final LiveRoomViewModel _viewModel;
  late final BackgroundPlaybackController _backgroundPlayback;
  late final LiveDisplayPlatform _displayPlatform;
  late final LiveGesturePlatform _gesturePlatform;
  late final LiveScreenAwakePlatform _screenAwakePlatform;
  late final bool _ownsPlayback;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SiteLiveRoomRepository(widget.site);
    _displayPlatform = widget.displayPlatform ?? SystemLiveDisplayPlatform();
    _gesturePlatform = widget.gesturePlatform ?? SystemLiveGesturePlatform();
    _screenAwakePlatform =
        widget.screenAwakePlatform ?? SystemLiveScreenAwakePlatform();
    _ownsPlayback = widget.playback == null;
    _playback =
        widget.playback ??
        LivePlaybackController(
          site: widget.site,
          roomId: widget.room.roomId,
          repository: _repository,
        );
    _viewModel = LiveRoomViewModel(
      site: widget.site,
      room: widget.room,
      playback: _playback,
      repository: _repository,
      repositoryFactory: widget.repositoryFactory,
      trackVisit: widget.trackVisit,
      autoLoad: widget.autoLoad,
      onAutoExitExpired: _handleAutoExitExpired,
    );
    _backgroundPlayback = BackgroundPlaybackController(
      playback: _playback,
      viewModel: _viewModel,
      settings: LiveRoomSettingsStore.instance,
      platform:
          widget.backgroundPlaybackPlatform ??
          SystemBackgroundPlaybackPlatform(),
      onNotificationPermissionDenied: _handleNotificationPermissionDenied,
    );
  }

  void _handleNotificationPermissionDenied() {
    if (!mounted) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(
        showDialog<void>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text("需要通知权限"),
              content: const Text("后台继续播放需要常驻媒体通知，请允许 Simple Live 发送通知。"),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text("取消"),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    unawaited(_backgroundPlayback.openNotificationSettings());
                  },
                  child: const Text("去设置"),
                ),
              ],
            );
          },
        ),
      );
    });
  }

  Future<void> _handleAutoExitExpired() async {
    if (!mounted) {
      return;
    }
    final resumePlayback = await _backgroundPlayback.pauseForAutoExit();
    if (!mounted) {
      return;
    }
    final action = await showDialog<LiveRoomAutoExitAction>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const LiveRoomAutoExitDialog(),
    );
    if (!mounted) {
      return;
    }
    switch (action) {
      case LiveRoomAutoExitAction.exitApp:
        await _exitAppGracefully();
        break;
      case LiveRoomAutoExitAction.closeOnce:
        _viewModel.closeAutoExitForCurrentRoom();
        await _backgroundPlayback.resumeAfterAutoExit(resumePlayback);
        if (!mounted) {
          return;
        }
        // 定时关闭弹窗可能出现在全屏播放中，这条提示会压在画面上。
        AppToast.show(context, "本次直播间的定时关闭已停止", overMedia: true);
        break;
      case LiveRoomAutoExitAction.delay:
        _viewModel.beginDelay();
        await _backgroundPlayback.resumeAfterAutoExit(resumePlayback);
        if (!mounted) {
          return;
        }
        await showLiveRoomAutoExitSheet(context, _viewModel);
        break;
      case null:
        // 弹窗被外部移除时同样按默认行为退出，避免卡在 00:00:00。
        await _exitAppGracefully();
        break;
    }
  }

  Future<void> _exitAppGracefully() async {
    await _backgroundPlayback.pauseForAutoExit();
    try {
      final player = _playback.player;
      if (player != null) {
        await player.pause().timeout(const Duration(seconds: 1));
      }
    } catch (_) {
      // 播放器已经销毁或暂停超时时直接继续退出。
    }
    try {
      await _screenAwakePlatform.disable().timeout(const Duration(seconds: 1));
    } catch (_) {
      // 常亮关闭失败或超时不影响退出。
    }
    await (widget.exitApp ?? exitApplication)();
  }

  @override
  void dispose() {
    _backgroundPlayback.dispose();
    _viewModel.dispose();
    if (_ownsPlayback) {
      _playback.dispose();
    }
    if (_gesturePlatform.supportsVolumeBrightness) {
      unawaited(_resetGestureBrightness());
    }
    super.dispose();
  }

  Future<void> _resetGestureBrightness() async {
    try {
      await _gesturePlatform.resetBrightness();
    } catch (_) {
      // 页面已经退出，亮度恢复失败时不再打扰用户。
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<LiveRoomViewModel>.value(value: _viewModel),
        ChangeNotifierProvider<LivePlaybackController>.value(value: _playback),
      ],
      child: _LiveRoomPageBody(
        displayPlatform: _displayPlatform,
        gesturePlatform: _gesturePlatform,
        screenAwakePlatform: _screenAwakePlatform,
        backgroundPlayback: _backgroundPlayback,
        miniWindowPlatform: widget.miniWindowPlatform,
      ),
    );
  }
}

class _LiveRoomPageBody extends StatefulWidget {
  final LiveDisplayPlatform displayPlatform;
  final LiveGesturePlatform gesturePlatform;
  final LiveScreenAwakePlatform screenAwakePlatform;
  final BackgroundPlaybackController backgroundPlayback;
  final LiveMiniWindowPlatform? miniWindowPlatform;

  const _LiveRoomPageBody({
    required this.displayPlatform,
    required this.gesturePlatform,
    required this.screenAwakePlatform,
    required this.backgroundPlayback,
    this.miniWindowPlatform,
  });

  @override
  State<_LiveRoomPageBody> createState() => _LiveRoomPageBodyState();
}

class _LiveRoomPageBodyState extends State<_LiveRoomPageBody>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const double _defaultSidePanelWidth = 300;
  static const double _minSidePanelWidth = 240;
  static const double _maxSidePanelWidth = 480;

  late final TabController _tabController;
  late final LivePlaybackController _playback;
  late final LiveScreenAwakePlatform _screenAwakePlatform;
  late final LiveRoomViewModel _viewModel;
  late final LiveRoomSettingsStore _liveSettings;
  late final LiveMiniWindowPlatform _miniWindowPlatform;
  final GlobalKey _videoContentKey = GlobalKey();
  StreamSubscription<bool>? _miniActiveSubscription;
  bool _miniActive = false;
  bool _miniSupported = false;
  bool _miniAutoEnter = false;

  /// 已退出系统画中画，等待下一次生命周期事件判断是展开还是关闭。
  bool _miniExitPending = false;
  String? _miniSignature;
  double _sidePanelWidth = _defaultSidePanelWidth;
  LiveRoomDisplayMode _displayMode = LiveRoomDisplayMode.inline;
  LiveRoomDisplayMode _modeBeforeSystemFullscreen = LiveRoomDisplayMode.inline;
  LiveFullscreenOrientation? _fullscreenOrientation;
  bool _appResumed = true;
  bool _screenAwakeEnabled = false;

  bool get _isExpanded => _displayMode != LiveRoomDisplayMode.inline;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _screenAwakePlatform = widget.screenAwakePlatform;
    _playback = context.read<LivePlaybackController>();
    _viewModel = context.read<LiveRoomViewModel>();
    _liveSettings = context.read<LiveRoomSettingsStore>();
    _playback.addListener(_handlePlaybackChanged);
    _playback.addListener(_syncScreenAwake);
    _playback.addListener(_syncMiniWindow);
    _viewModel.addListener(_syncMiniWindow);
    _liveSettings.addListener(_syncMiniWindow);
    _miniWindowPlatform =
        widget.miniWindowPlatform ?? createLiveMiniWindowPlatform();
    _miniActiveSubscription = _miniWindowPlatform.activeChanges.listen(
      _handleMiniActiveChanged,
    );
    unawaited(_initMiniWindowSupport());
    WidgetsBinding.instance.addObserver(this);
    final stored = DBService.instance.settingsBox.get(
      LiveRoomSettingsStore.sidePanelWidthKey,
    );
    if (stored is num) {
      _sidePanelWidth = stored.toDouble().clamp(
        _minSidePanelWidth,
        _maxSidePanelWidth,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (_liveSettings.autoFullScreen) {
        unawaited(_enterSystemFullscreen());
      }
      _syncMiniWindow();
    });
  }

  Future<void> _initMiniWindowSupport() async {
    final supported = await _miniWindowPlatform.isSupported();
    if (!mounted) {
      return;
    }
    if (_miniSupported != supported) {
      setState(() {
        _miniSupported = supported;
      });
    }
    _syncMiniWindow();
  }

  double get _miniAspectRatio => _playback.isVertical ? 9 / 16 : 16 / 9;

  Rect? _videoSourceRect() {
    final videoContext = _videoContentKey.currentContext;
    if (videoContext == null) {
      return null;
    }
    final renderObject = videoContext.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return null;
    }
    final offset = renderObject.localToGlobal(Offset.zero);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return Rect.fromLTWH(
      offset.dx * ratio,
      offset.dy * ratio,
      renderObject.size.width * ratio,
      renderObject.size.height * ratio,
    );
  }

  void _syncMiniWindow() {
    if (!mounted || !_miniSupported) {
      return;
    }
    // 内嵌、窗口全屏、系统全屏都可以自动进入小窗；展开回来后继续保持原布局。
    final enabled =
        !_miniActive &&
        _liveSettings.pipOnBackground &&
        _playback.hasVideo &&
        !_playback.notLive &&
        _playback.error == null;
    final aspectRatio = _miniAspectRatio;
    // 全屏时内嵌视频的 GlobalKey 已经卸载，不要再用手上残留的矩形做过渡提示。
    final sourceRect = enabled && _displayMode == LiveRoomDisplayMode.inline
        ? _videoSourceRect()
        : null;
    final signature = "$enabled|$aspectRatio|$sourceRect";
    if (signature != _miniSignature) {
      _miniSignature = signature;
      _miniAutoEnter = enabled;
      unawaited(
        _miniWindowPlatform.setAutoEnter(
          enabled: enabled,
          aspectRatio: aspectRatio,
          sourceRect: sourceRect,
        ),
      );
    }
  }

  Future<void> _enterMiniWindow() async {
    if (!_miniSupported || _miniActive || !_playback.hasVideo) {
      return;
    }
    if (_miniWindowPlatform.mode == LiveMiniWindowMode.desktopWindow) {
      // 桌面端小窗结束后统一回到直播间页面：进入前先退出窗口 / 系统全屏布局，
      // 避免在全屏窗口上改尺寸和标题栏，还原后布局对不上。
      await _leaveFullscreenForMiniWindow();
    }
    await _miniWindowPlatform.enter(
      aspectRatio: _miniAspectRatio,
      sourceRect: _videoSourceRect(),
    );
  }

  Future<void> _leaveFullscreenForMiniWindow() async {
    if (_displayMode == LiveRoomDisplayMode.systemFullscreen) {
      await _exitSystemFullscreen();
    }
    if (_displayMode == LiveRoomDisplayMode.windowFullscreen) {
      _exitWindowFullscreen();
    }
  }

  Future<void> _exitMiniWindow({required bool stopPlayback}) async {
    if (stopPlayback) {
      if (_playback.playing) {
        _playback.togglePlay();
      }
      await widget.backgroundPlayback.pauseForAutoExit();
    }
    await _miniWindowPlatform.exit();
  }

  Future<void> _closeMiniWindow() async {
    if (_playback.playing) {
      _playback.togglePlay();
    }
    await widget.backgroundPlayback.pauseForAutoExit();
    // 最小化后保持小窗布局，等窗口恢复时再还原尺寸，避免恢复后仍是小窗尺寸。
    await _miniWindowPlatform.close();
  }

  void _handleMiniActiveChanged(bool active) {
    if (!mounted) {
      return;
    }
    if (active == _miniActive) {
      return;
    }
    setState(() {
      _miniActive = active;
    });
    _syncScreenAwake();
    if (active) {
      _miniExitPending = false;
      _viewModel.resumeDanmakuIfEnabled();
      return;
    }
    _syncMiniWindow();
    if (_miniWindowPlatform.mode != LiveMiniWindowMode.systemPip) {
      return;
    }
    // 系统画中画退出后可能是“展开回应用”，也可能是“关闭小窗”：
    // 进入画中画只触发 onPause（Flutter 为 inactive），展开会跟着 onResume，
    // 关闭则走到 onStop（hidden / paused）。这里交给下一次生命周期事件判定，
    // 不再靠固定延时猜测。
    // 平台通道事件比生命周期回调晚到时，展开已经回到 resumed，直接判定展开。
    if (_appResumed ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _miniExitPending = false;
      _restoreFullscreenAfterMiniWindow();
      return;
    }
    _miniExitPending = true;
  }

  /// 从画中画展开回应用后，系统可能已经重置方向与沉浸式全屏；
  /// 这里按当前布局重新落一次，保证回到原来的全屏状态。
  void _restoreFullscreenAfterMiniWindow() {
    if (!_appResumed ||
        _miniActive ||
        _displayMode != LiveRoomDisplayMode.systemFullscreen) {
      return;
    }
    final orientation = _currentFullscreenOrientation;
    _fullscreenOrientation = orientation;
    unawaited(
      widget.displayPlatform.enterSystemFullscreen(orientation: orientation),
    );
  }

  Future<void> _stopForMiniClose() async {
    if (_playback.playing) {
      _playback.togglePlay();
    }
    await widget.backgroundPlayback.pauseForAutoExit();
  }

  double get _miniDanmakuScale {
    final width = MediaQuery.sizeOf(context).width;
    return (width / 400).clamp(0.35, 1.0);
  }

  void _saveSidePanelWidth() {
    unawaited(
      DBService.instance.settingsBox.put(
        LiveRoomSettingsStore.sidePanelWidthKey,
        _sidePanelWidth,
      ),
    );
  }

  LiveFullscreenOrientation get _currentFullscreenOrientation =>
      _playback.isVertical
      ? LiveFullscreenOrientation.sensorPortrait
      : LiveFullscreenOrientation.sensorLandscape;

  void _handlePlaybackChanged() {
    if (_displayMode != LiveRoomDisplayMode.systemFullscreen) {
      return;
    }
    final orientation = _currentFullscreenOrientation;
    if (_fullscreenOrientation == orientation) {
      return;
    }
    _fullscreenOrientation = orientation;
    unawaited(_applyFullscreenOrientation(orientation));
  }

  bool get _shouldKeepScreenAwake {
    if (!_appResumed || _miniActive) {
      return false;
    }
    return _playback.hasVideo &&
        (_playback.playing || _playback.buffering) &&
        !_playback.notLive &&
        _playback.error == null;
  }

  void _syncScreenAwake() {
    final enable = _shouldKeepScreenAwake;
    if (_screenAwakeEnabled == enable) {
      return;
    }
    _screenAwakeEnabled = enable;
    unawaited(
      enable ? _screenAwakePlatform.enable() : _screenAwakePlatform.disable(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (_appResumed) {
      // 展开回应用：画中画结束后回到前台，继续播放。
      _miniExitPending = false;
      if (!_miniActive) {
        _restoreFullscreenAfterMiniWindow();
      }
    } else if (_miniExitPending &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden)) {
      // 关闭小窗：画中画结束后进了后台，停止播放与常驻通知。
      _miniExitPending = false;
      unawaited(_stopForMiniClose());
    }
    _syncScreenAwake();
    _syncMiniWindow();
  }

  Future<void> _applyFullscreenOrientation(
    LiveFullscreenOrientation orientation,
  ) async {
    try {
      await widget.displayPlatform.setFullscreenOrientation(orientation);
    } catch (_) {
      // 方向更新失败时保留当前方向；退出全屏仍会恢复系统方向。
    }
  }

  void _resizeSidePanel(double deltaDx, double maxWidth) {
    final next = (_sidePanelWidth - deltaDx)
        .clamp(_minSidePanelWidth, maxWidth)
        .toDouble();
    if (next == _sidePanelWidth) {
      return;
    }
    setState(() {
      _sidePanelWidth = next;
    });
  }

  void _resetSidePanelWidth() {
    setState(() {
      _sidePanelWidth = _defaultSidePanelWidth;
    });
    _saveSidePanelWidth();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _miniExitPending = false;
    _playback.removeListener(_handlePlaybackChanged);
    _playback.removeListener(_syncScreenAwake);
    _playback.removeListener(_syncMiniWindow);
    _viewModel.removeListener(_syncMiniWindow);
    _liveSettings.removeListener(_syncMiniWindow);
    unawaited(_miniActiveSubscription?.cancel());
    _miniActiveSubscription = null;
    // 离开直播间时取消自动进入小窗，否则之后在其它页面切后台也会被拉进画中画。
    unawaited(
      _miniWindowPlatform.setAutoEnter(
        enabled: false,
        aspectRatio: _miniAspectRatio,
        sourceRect: null,
      ),
    );
    _miniWindowPlatform.dispose();
    unawaited(_screenAwakePlatform.disable());
    if (_displayMode == LiveRoomDisplayMode.systemFullscreen) {
      unawaited(widget.displayPlatform.exitSystemFullscreen());
    }
    _tabController.dispose();
    super.dispose();
  }

  void _enterWindowFullscreen() {
    if (!mounted ||
        _displayMode != LiveRoomDisplayMode.inline ||
        !widget.displayPlatform.supportsWindowFullscreen) {
      return;
    }
    setState(() {
      _displayMode = LiveRoomDisplayMode.windowFullscreen;
    });
    _syncScreenAwake();
    _syncMiniWindow();
  }

  void _exitWindowFullscreen() {
    if (!mounted || _displayMode != LiveRoomDisplayMode.windowFullscreen) {
      return;
    }
    setState(() {
      _displayMode = LiveRoomDisplayMode.inline;
    });
    _syncScreenAwake();
    _syncMiniWindow();
    _syncMiniWindowAfterLayout();
  }

  /// 布局切换后下一帧再同步一次，让小窗过渡提示取到新布局的视频位置。
  void _syncMiniWindowAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncMiniWindow();
      }
    });
  }

  Future<void> _enterSystemFullscreen() async {
    if (!mounted || _displayMode == LiveRoomDisplayMode.systemFullscreen) {
      return;
    }
    final previous = _displayMode;
    final orientation = _currentFullscreenOrientation;
    _modeBeforeSystemFullscreen = previous;
    _fullscreenOrientation = orientation;
    setState(() {
      _displayMode = LiveRoomDisplayMode.systemFullscreen;
    });
    _syncScreenAwake();
    _syncMiniWindow();
    try {
      await widget.displayPlatform.enterSystemFullscreen(
        orientation: orientation,
      );
    } catch (_) {
      if (!mounted || _displayMode != LiveRoomDisplayMode.systemFullscreen) {
        return;
      }
      _fullscreenOrientation = null;
      setState(() {
        _displayMode = previous;
      });
      _syncScreenAwake();
      _syncMiniWindow();
    }
  }

  Future<void> _exitSystemFullscreen() async {
    if (!mounted || _displayMode != LiveRoomDisplayMode.systemFullscreen) {
      return;
    }
    final previous = _modeBeforeSystemFullscreen;
    _fullscreenOrientation = null;
    setState(() {
      _displayMode = previous;
    });
    _syncScreenAwake();
    _syncMiniWindow();
    _syncMiniWindowAfterLayout();
    try {
      await widget.displayPlatform.exitSystemFullscreen();
    } catch (_) {
      // 页面状态已经恢复；系统 UI 恢复失败时保留当前可用布局。
    }
  }

  void _toggleWindowFullscreen() {
    if (_displayMode == LiveRoomDisplayMode.windowFullscreen) {
      _exitWindowFullscreen();
    } else {
      _enterWindowFullscreen();
    }
  }

  void _toggleSystemFullscreen() {
    if (_displayMode == LiveRoomDisplayMode.systemFullscreen) {
      unawaited(_exitSystemFullscreen());
    } else {
      unawaited(_enterSystemFullscreen());
    }
  }

  Widget _buildExpanded() {
    final isSystemFullscreen =
        _displayMode == LiveRoomDisplayMode.systemFullscreen;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
        if (isSystemFullscreen) {
          unawaited(_exitSystemFullscreen());
        } else {
          _exitWindowFullscreen();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LiveVideoArea(
          isWindowFullscreen: !isSystemFullscreen,
          isSystemFullscreen: isSystemFullscreen,
          gesturePlatform: widget.gesturePlatform,
          supportsWindowFullscreen:
              widget.displayPlatform.supportsWindowFullscreen,
          supportsMiniWindow: _miniSupported,
          miniWindowArmed: _miniAutoEnter,
          onEnterMiniWindow: _enterMiniWindow,
          onToggleWindowFullscreen: _toggleWindowFullscreen,
          onToggleFullscreen: _toggleSystemFullscreen,
          onExitFullscreen: _exitSystemFullscreen,
          onExitWindowFullscreen: _exitWindowFullscreen,
        ),
      ),
    );
  }

  Widget _buildMini() {
    final viewModel = context.watch<LiveRoomViewModel>();
    final settings = context.watch<LiveRoomSettingsStore>();
    final isDesktop =
        _miniWindowPlatform.mode == LiveMiniWindowMode.desktopWindow;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || !isDesktop) {
          return;
        }
        unawaited(_exitMiniWindow(stopPlayback: false));
      },
      child: Scaffold(
        key: const Key("live_mini_page"),
        backgroundColor: Colors.black,
        body: LiveMiniView(
          showDanmaku: settings.pipShowDanmaku && viewModel.danmakuEnabled,
          danmakuScale: _miniDanmakuScale,
          onRestore: isDesktop
              ? () => unawaited(_exitMiniWindow(stopPlayback: false))
              : null,
          onReload: isDesktop ? () => unawaited(viewModel.refresh()) : null,
          onClose: isDesktop ? () => unawaited(_closeMiniWindow()) : null,
          onDragStart: isDesktop ? _miniWindowPlatform.startDragging : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.read<LiveRoomViewModel>();
    if (_miniActive) {
      return _buildMini();
    }
    if (_isExpanded) {
      return _buildExpanded();
    }

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: SafeArea(
              bottom: true,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide =
                      constraints.maxWidth >= 900 ||
                      (constraints.maxWidth >= 700 &&
                          constraints.maxWidth > constraints.maxHeight);
                  final maxSidePanelWidth = (constraints.maxWidth - 420)
                      .clamp(_minSidePanelWidth, _maxSidePanelWidth)
                      .toDouble();
                  final sidePanelWidth = _sidePanelWidth
                      .clamp(_minSidePanelWidth, maxSidePanelWidth)
                      .toDouble();
                  void onShowInfo() {
                    showLiveRoomInfoPanel(context, viewModel);
                  }

                  return Column(
                    children: [
                      LiveRoomHeader(
                        showLiveStats: isWide,
                        onShowInfo: onShowInfo,
                      ),
                      Expanded(
                        child: isWide
                            ? Row(
                                key: const Key("live_room_wide_layout"),
                                children: [
                                  Expanded(
                                    child: LiveVideoArea(
                                      showQualityLine: true,
                                      supportsMiniWindow: _miniSupported,
                                      miniWindowArmed: _miniAutoEnter,
                                      contentKey: _videoContentKey,
                                      onEnterMiniWindow: _enterMiniWindow,
                                      gesturePlatform: widget.gesturePlatform,
                                      supportsWindowFullscreen: widget
                                          .displayPlatform
                                          .supportsWindowFullscreen,
                                      onToggleWindowFullscreen:
                                          _enterWindowFullscreen,
                                      onToggleFullscreen:
                                          _toggleSystemFullscreen,
                                    ),
                                  ),
                                  _SidePanelResizeHandle(
                                    onDragDelta: (deltaDx) => _resizeSidePanel(
                                      deltaDx,
                                      maxSidePanelWidth,
                                    ),
                                    onDragFinish: _saveSidePanelWidth,
                                    onReset: _resetSidePanelWidth,
                                  ),
                                  SizedBox(
                                    key: const Key("live_room_side_panel"),
                                    width: sidePanelWidth,
                                    child: _LiveRoomTabs(
                                      controller: _tabController,
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                key: const Key("live_room_narrow_layout"),
                                children: [
                                  AspectRatio(
                                    aspectRatio: 16 / 9,
                                    child: LiveVideoArea(
                                      supportsMiniWindow: _miniSupported,
                                      miniWindowArmed: _miniAutoEnter,
                                      contentKey: _videoContentKey,
                                      onEnterMiniWindow: _enterMiniWindow,
                                      gesturePlatform: widget.gesturePlatform,
                                      supportsWindowFullscreen: widget
                                          .displayPlatform
                                          .supportsWindowFullscreen,
                                      onToggleWindowFullscreen:
                                          _enterWindowFullscreen,
                                      onToggleFullscreen:
                                          _toggleSystemFullscreen,
                                    ),
                                  ),
                                  LiveControlRow(onShowInfo: onShowInfo),
                                  Expanded(
                                    child: _LiveRoomTabs(
                                      controller: _tabController,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: MediaQuery.paddingOf(context).top,
            child: ColoredBox(
              key: const Key("live_room_status_bar_background"),
              color: Theme.of(context).colorScheme.surface,
            ),
          ),
        ],
      ),
    );
  }
}

class _SidePanelResizeHandle extends StatefulWidget {
  final ValueChanged<double> onDragDelta;
  final VoidCallback onDragFinish;
  final VoidCallback onReset;

  const _SidePanelResizeHandle({
    required this.onDragDelta,
    required this.onDragFinish,
    required this.onReset,
  });

  @override
  State<_SidePanelResizeHandle> createState() => _SidePanelResizeHandleState();
}

class _SidePanelResizeHandleState extends State<_SidePanelResizeHandle> {
  bool _hovered = false;
  bool _dragging = false;

  bool get _showIndicator => _hovered || _dragging;

  void _setHovered(bool value) {
    if (!mounted || _hovered == value) {
      return;
    }
    setState(() {
      _hovered = value;
    });
  }

  void _setDragging(bool value) {
    if (!mounted || _dragging == value) {
      return;
    }
    setState(() {
      _dragging = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: Tooltip(
        message: "拖动调整右侧宽度，双击恢复默认",
        child: GestureDetector(
          key: const Key("live_room_side_resize_handle"),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _setDragging(true),
          onHorizontalDragUpdate: (details) =>
              widget.onDragDelta(details.delta.dx),
          onHorizontalDragEnd: (_) {
            _setDragging(false);
            widget.onDragFinish();
          },
          onHorizontalDragCancel: () {
            _setDragging(false);
            widget.onDragFinish();
          },
          onDoubleTap: widget.onReset,
          child: Container(
            width: 8,
            color: Colors.transparent,
            alignment: Alignment.center,
            child: AnimatedOpacity(
              opacity: _showIndicator ? 1 : 0,
              duration: const Duration(milliseconds: 120),
              child: Container(
                width: 1,
                height: 36,
                color: colorScheme.outlineVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveRoomTabs extends StatelessWidget {
  final TabController controller;

  const _LiveRoomTabs({required this.controller});

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<LiveRoomViewModel>();
    return Column(
      children: [
        TabBar(
          controller: controller,
          indicatorSize: TabBarIndicatorSize.tab,
          labelPadding: EdgeInsets.zero,
          indicatorWeight: 1,
          tabs: const [
            Tab(text: "聊天"),
            Tab(text: "切换"),
            Tab(text: "设置"),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: controller,
            children: [
              const ChatList(),
              LiveRoomSwitchPanel(viewModel: viewModel, closeOnSelect: false),
              const LiveRoomSettingsTab(),
            ],
          ),
        ),
      ],
    );
  }
}
