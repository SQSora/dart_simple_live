import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/live_room/gestures/live_gesture_platform.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/widgets/danmaku_overlay.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_switch_panel.dart';
import 'package:simple_live_app/modules/live_room/widgets/quality_line_panel.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

/// 计算直播时长文本的占位宽度。
///
/// 数字按 0–9 中最宽字形占位，保证相同字符数下数字变化不改变宽度；
/// 字符数增加时槽位自然变宽，允许右侧按钮随位数增长而移动。
@visibleForTesting
double liveDurationSlotWidth({
  required String value,
  required double Function(String text) measure,
}) {
  if (!value.contains(RegExp(r"\d"))) {
    return measure(value);
  }
  var widestDigit = "0";
  var widestWidth = -1.0;
  for (var code = 0x30; code <= 0x39; code++) {
    final digit = String.fromCharCode(code);
    final width = measure(digit);
    if (width > widestWidth) {
      widestWidth = width;
      widestDigit = digit;
    }
  }
  return measure(value.replaceAll(RegExp(r"\d"), widestDigit));
}

/// 弹幕层的内边距：竖屏全屏时避开系统/挖孔区域，并叠加用户设置的边距。
@visibleForTesting
EdgeInsets liveDanmakuPadding({
  required bool expanded,
  required Orientation orientation,
  required EdgeInsets safeInsets,
  required double topMargin,
  required double bottomMargin,
}) {
  final safe = expanded && orientation == Orientation.portrait
      ? safeInsets
      : EdgeInsets.zero;
  return EdgeInsets.fromLTRB(
    safe.left,
    safe.top + topMargin,
    safe.right,
    safe.bottom + bottomMargin,
  );
}

double _measureLiveDurationText(
  String text,
  TextStyle style,
  TextScaler textScaler,
  TextDirection direction,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: direction,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

class LiveVideoArea extends StatefulWidget {
  final bool isWindowFullscreen;
  final bool isSystemFullscreen;
  final bool supportsWindowFullscreen;
  final bool showQualityLine;
  final bool supportsMiniWindow;
  final bool miniWindowArmed;
  final Key? contentKey;
  final LiveGesturePlatform? gesturePlatform;
  final VoidCallback? onToggleWindowFullscreen;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onExitFullscreen;
  final VoidCallback? onExitWindowFullscreen;
  final VoidCallback? onEnterMiniWindow;

  const LiveVideoArea({
    this.isWindowFullscreen = false,
    this.isSystemFullscreen = false,
    this.supportsWindowFullscreen = false,
    this.showQualityLine = false,
    this.supportsMiniWindow = false,
    this.miniWindowArmed = false,
    this.contentKey,
    this.gesturePlatform,
    this.onToggleWindowFullscreen,
    this.onToggleFullscreen,
    this.onExitFullscreen,
    this.onExitWindowFullscreen,
    this.onEnterMiniWindow,
    super.key,
  });

  @override
  State<LiveVideoArea> createState() => _LiveVideoAreaState();
}

class _LiveVideoAreaState extends State<LiveVideoArea> {
  bool _controlsVisible = true;
  Timer? _hideControlsTimer;
  late final LiveGesturePlatform _gesturePlatform;

  bool _gestureActive = false;
  bool _gestureIsBrightness = false;
  double _gestureStartY = 0;
  double _gestureSpan = 1;
  double _gestureStartValue = 0.5;
  double _gestureValue = 0.5;
  String? _gestureTip;
  bool _useFallbackBrightness = false;
  double _brightnessDim = 0;
  double? _cachedBrightness;
  double? _cachedVolume;

  bool get _isExpanded =>
      widget.isWindowFullscreen || widget.isSystemFullscreen;

  bool get _gestureEnabled => _gesturePlatform.supportsVolumeBrightness;

  /// 全屏时需要避开的系统/挖孔区域。
  ///
  /// 顶部栏、底部栏始终使用；竖屏全屏时弹幕层也会叠加这组安全区，
  /// 横屏全屏的弹幕层仍保持 full-bleed。
  EdgeInsets _overlayInsets(BuildContext context) {
    if (!_isExpanded) {
      return EdgeInsets.zero;
    }
    final mediaQuery = MediaQuery.of(context);
    return EdgeInsets.fromLTRB(
      math.max(mediaQuery.padding.left, mediaQuery.viewPadding.left),
      math.max(mediaQuery.padding.top, mediaQuery.viewPadding.top),
      math.max(mediaQuery.padding.right, mediaQuery.viewPadding.right),
      math.max(mediaQuery.padding.bottom, mediaQuery.viewPadding.bottom),
    );
  }

  /// 全屏时视频画面需要避开的系统/挖孔区域。
  ///
  /// 取左右、上下两侧的较大值后对称收缩：挖孔通常只在屏幕一侧，按真实
  /// 内边距收缩会把画面挤到另一侧，看起来没有居中。对称收缩既能让画面
  /// 落在屏幕正中，也不会被挖孔或系统栏遮挡。
  EdgeInsets _videoInsets(BuildContext context) {
    final insets = _overlayInsets(context);
    return EdgeInsets.symmetric(
      horizontal: math.max(insets.left, insets.right),
      vertical: math.max(insets.top, insets.bottom),
    );
  }

  /// 视频底色可能是纯黑或实时画面，主题色过暗时提亮，保证加载圈可见。
  Color _videoLoadingColor(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final hsl = HSLColor.fromColor(primary);
    return hsl.lightness >= 0.5 ? primary : hsl.withLightness(0.6).toColor();
  }

  @override
  void initState() {
    super.initState();
    _gesturePlatform = widget.gesturePlatform ?? SystemLiveGesturePlatform();
    if (_gestureEnabled) {
      unawaited(_loadGestureValues());
    }
    _restartHideControlsTimer();
  }

  Future<void> _loadGestureValues() async {
    if (!_gestureEnabled) {
      return;
    }
    try {
      _cachedBrightness = await _gesturePlatform.getBrightness();
    } catch (_) {
      // 亮度插件不可用时，首次手势会退回应用内遮罩。
    }
    try {
      _cachedVolume = await _gesturePlatform.getVolume();
    } catch (_) {
      // 音量读取失败时保留默认起始值。
    }
  }

  @override
  void didUpdateWidget(covariant LiveVideoArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isWindowFullscreen != oldWidget.isWindowFullscreen ||
        widget.isSystemFullscreen != oldWidget.isSystemFullscreen) {
      _showControls();
    }
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    super.dispose();
  }

  void _restartHideControlsTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() {
          _controlsVisible = false;
        });
      }
    });
  }

  void _showControls() {
    if (!mounted) {
      return;
    }
    if (!_controlsVisible) {
      setState(() {
        _controlsVisible = true;
      });
    }
    _restartHideControlsTimer();
  }

  void _hideControls() {
    _hideControlsTimer?.cancel();
    if (_controlsVisible) {
      setState(() {
        _controlsVisible = false;
      });
    }
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideControls();
    } else {
      _showControls();
    }
  }

  void _toggleWindowFullscreen() {
    _showControls();
    widget.onToggleWindowFullscreen?.call();
  }

  void _toggleSystemFullscreen() {
    _showControls();
    if (widget.isSystemFullscreen) {
      widget.onExitFullscreen?.call();
    } else {
      widget.onToggleFullscreen?.call();
    }
  }

  void _handleDoubleTap() {
    if (widget.isSystemFullscreen) {
      widget.onExitFullscreen?.call();
      return;
    }
    if (widget.supportsWindowFullscreen) {
      widget.onToggleWindowFullscreen?.call();
      return;
    }
    widget.onToggleFullscreen?.call();
  }

  void _exitSystemFullscreen() {
    _showControls();
    widget.onExitFullscreen?.call();
  }

  void _exitWindowFullscreen() {
    _showControls();
    widget.onExitWindowFullscreen?.call();
  }

  void _startGesture(DragStartDetails details) {
    if (!_gestureEnabled) {
      return;
    }
    final size = context.size;
    if (size == null || size.height <= 0 || size.width <= 0) {
      return;
    }
    final local = details.localPosition;
    if (local.dy < size.height * 0.2 || local.dy > size.height * 0.8) {
      return;
    }

    final isBrightness = local.dx < size.width * 0.5;
    _gestureIsBrightness = isBrightness;
    _gestureStartY = details.globalPosition.dy;
    _gestureSpan = size.height * 0.5;
    if (_gestureSpan < 1) {
      _gestureSpan = 1;
    }

    final value = isBrightness
        ? (_cachedBrightness ?? (1 - _brightnessDim / 0.8))
        : (_cachedVolume ?? 0.5);
    _gestureActive = true;
    _gestureStartValue = value.clamp(0.0, 1.0);
    _gestureValue = _gestureStartValue;
    setState(() {
      _gestureTip = _gestureText(_gestureStartValue);
    });
  }

  void _updateGesture(DragUpdateDetails details) {
    if (!_gestureActive) {
      return;
    }
    final delta = details.globalPosition.dy - _gestureStartY;
    final raw = (_gestureStartValue - delta / _gestureSpan).clamp(0.0, 1.0);
    final value = _gestureIsBrightness
        ? (raw * 100).round() / 100
        : ((raw * 100) / 5).round() * 5 / 100;
    if ((value - _gestureValue).abs() < 0.0001) {
      return;
    }
    _gestureValue = value;
    if (_gestureIsBrightness) {
      unawaited(_applyBrightness(value));
    } else {
      unawaited(_applyVolume(value));
    }
    setState(() {
      _gestureTip = _gestureText(value);
    });
  }

  void _endGesture(DragEndDetails details) {
    _gestureActive = false;
    if (_gestureTip != null) {
      setState(() {
        _gestureTip = null;
      });
    }
  }

  void _cancelGesture() {
    _gestureActive = false;
    if (_gestureTip != null) {
      setState(() {
        _gestureTip = null;
      });
    }
  }

  Future<void> _applyBrightness(double value) async {
    _cachedBrightness = value;
    if (_useFallbackBrightness) {
      if (mounted) {
        setState(() {
          _brightnessDim = (1 - value) * 0.8;
        });
      }
      return;
    }
    try {
      await _gesturePlatform.setBrightness(value);
    } catch (_) {
      _useFallbackBrightness = true;
      if (mounted) {
        setState(() {
          _brightnessDim = (1 - value) * 0.8;
        });
      }
    }
  }

  Future<void> _applyVolume(double value) async {
    _cachedVolume = value;
    try {
      await _gesturePlatform.setVolume(value);
    } catch (_) {
      // 插件不可用时保持当前音量，不阻塞手势。
    }
  }

  String _gestureText(double value) {
    final label = _gestureIsBrightness ? "亮度" : "音量";
    return "$label ${(value * 100).round()}%";
  }

  Future<void> _openRoomSwitchPanel(
    BuildContext context,
    LiveRoomViewModel viewModel,
  ) async {
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      unawaited(HapticFeedback.selectionClick());
    }
    await showLiveRoomSwitchPanel(context, viewModel);
    if (mounted) {
      _showControls();
    }
  }

  Future<void> _refresh(
    BuildContext context,
    LiveRoomViewModel viewModel,
  ) async {
    if (viewModel.isRefreshing) {
      return;
    }
    _showControls();
    await viewModel.refresh();
    if (!mounted || !context.mounted) {
      return;
    }
    _showControls();
    final error = viewModel.error;
    AppToast.show(context, error ?? "已刷新", overMedia: true);
  }

  Future<void> _openQualityPanel(
    BuildContext context,
    LiveRoomViewModel viewModel,
  ) async {
    _showControls();
    await showQualityPanel(context, viewModel);
    if (mounted) {
      _showControls();
    }
  }

  Future<void> _openLinePanel(
    BuildContext context,
    LiveRoomViewModel viewModel,
  ) async {
    _showControls();
    await showLinePanel(context, viewModel);
    if (mounted) {
      _showControls();
    }
  }

  /// 弹幕开关只出现在底栏图标上，切换后用轻提示给出反馈。
  void _toggleDanmaku(BuildContext context, LiveRoomViewModel viewModel) {
    viewModel.toggleDanmaku();
    AppToast.show(
      context,
      viewModel.danmakuEnabled ? "弹幕已开启" : "弹幕已关闭",
      overMedia: true,
    );
  }

  /// 底栏图标按钮的统一占位。
  ///
  /// 主题的 `materialTapTargetSize` 在 Android 上是 `padded`（可点区域会补到
  /// 48dp），桌面端是 `shrinkWrap`，如果沿用默认值，同样 `spacing: 6` 下
  /// 图标的可见间距会差出一倍多。这里显式钉死尺寸和可点区域，两端保持一致。
  static const double _controlButtonSize = 32;

  Widget _controlButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    double size = 22,
    AlignmentGeometry? alignment,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: () {
        _showControls();
        onPressed();
      },
      padding: EdgeInsets.zero,
      alignment: alignment,
      constraints: const BoxConstraints(
        minWidth: _controlButtonSize,
        minHeight: _controlButtonSize,
      ),
      visualDensity: VisualDensity.standard,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(icon, color: Colors.white, size: size),
    );
  }

  Widget _textButton({required String label, required VoidCallback onPressed}) {
    return TextButton(
      onPressed: () {
        _showControls();
        onPressed();
      },
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        padding: EdgeInsets.symmetric(
          horizontal: widget.supportsWindowFullscreen ? 3 : 8,
        ),
        minimumSize: const Size(0, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        textStyle: const TextStyle(fontSize: 14),
      ),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }

  Widget _buildTopBar(LiveRoomViewModel viewModel, EdgeInsets safeInsets) {
    if (!widget.isSystemFullscreen) {
      return Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Container(
          padding: EdgeInsets.fromLTRB(
            widget.isWindowFullscreen
                ? 4 + safeInsets.left
                : 12 + safeInsets.left,
            8 + safeInsets.top,
            60 + safeInsets.right,
            18,
          ),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black54, Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              if (widget.isWindowFullscreen)
                IconButton(
                  key: const Key("exit_window_fullscreen"),
                  tooltip: "退出全屏",
                  onPressed: _exitWindowFullscreen,
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
              Expanded(
                child: Text(
                  viewModel.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          4 + safeInsets.left,
          4 + safeInsets.top,
          12 + safeInsets.right,
          18,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black54, Colors.transparent],
          ),
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: "退出全屏",
              onPressed: _exitSystemFullscreen,
              icon: const Icon(Icons.arrow_back, color: Colors.white),
            ),
            Expanded(
              child: Text(
                viewModel.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    LiveRoomViewModel viewModel,
    EdgeInsets safeInsets,
  ) {
    final showExtraControls =
        _isExpanded ||
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          14 + safeInsets.left,
          10,
          14 + safeInsets.right,
          8 + safeInsets.bottom,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Colors.black87, Colors.transparent],
          ),
        ),
        child: Row(
          spacing: 6,
          children: [
            _controlButton(
              icon: viewModel.playing ? Icons.pause : Icons.play_arrow,
              tooltip: viewModel.playing ? "暂停" : "播放",
              size: 24,
              onPressed: viewModel.togglePlaying,
            ),
            _controlButton(
              icon: Icons.refresh,
              tooltip: "刷新",
              onPressed: () => _refresh(context, viewModel),
            ),
            // 弹幕开关只在横屏或全屏时显示，竖屏内嵌播放区底栏不挤进额外按钮。
            if (showExtraControls)
              _controlButton(
                icon: viewModel.danmakuEnabled
                    ? Icons.subtitles_outlined
                    : Icons.subtitles_off_outlined,
                tooltip: "弹幕",
                size: 24,
                onPressed: () => _toggleDanmaku(context, viewModel),
              ),
            ValueListenableBuilder<String>(
              valueListenable: viewModel.liveDurationNotifier,
              builder: (context, value, _) {
                const style = TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontFeatures: [FontFeature.tabularFigures()],
                );
                final textScaler = MediaQuery.textScalerOf(context);
                final direction = Directionality.of(context);
                final width = liveDurationSlotWidth(
                  value: value,
                  measure: (text) =>
                      _measureLiveDurationText(text, style, textScaler, direction),
                );
                return SizedBox(
                  width: width,
                  height: 24,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      style: style,
                    ),
                  ),
                );
              },
            ),
            Expanded(
              child: Row(
                spacing: 6,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (_isExpanded || widget.showQualityLine) ...[
                    Flexible(
                      child: _textButton(
                        label: viewModel.quality,
                        onPressed: () => _openQualityPanel(context, viewModel),
                      ),
                    ),
                    Flexible(
                      child: _textButton(
                        label: viewModel.line,
                        onPressed: () => _openLinePanel(context, viewModel),
                      ),
                    ),
                  ],
                  // 小窗按钮不限制方向：竖屏、横屏、全屏都提供手动小窗入口。
                  if (widget.supportsMiniWindow)
                    _controlButton(
                      icon: Icons.picture_in_picture_alt_outlined,
                      tooltip: "小窗播放",
                      size: 20,
                      onPressed: () => widget.onEnterMiniWindow?.call(),
                    ),
                  if (!_isExpanded && widget.supportsWindowFullscreen)
                    _controlButton(
                      icon: Icons.fit_screen_outlined,
                      tooltip: "窗口全屏",
                      size: 22,
                      onPressed: _toggleWindowFullscreen,
                    ),
                  if (widget.isWindowFullscreen)
                    _controlButton(
                      icon: Icons.fit_screen_rounded,
                      tooltip: "退出窗口全屏",
                      size: 20,
                      onPressed: _toggleWindowFullscreen,
                    ),
                  if (widget.isSystemFullscreen)
                    _controlButton(
                      icon: Icons.fullscreen_exit,
                      tooltip: "退出全屏",
                      size: 24,
                      onPressed: _exitSystemFullscreen,
                    ),
                  if (!widget.isSystemFullscreen)
                    _controlButton(
                      icon: Icons.fullscreen,
                      tooltip: "进入全屏",
                      size: 24,
                      onPressed: _toggleSystemFullscreen,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<LiveRoomViewModel>();
    final playback = context.watch<LivePlaybackController>();
    final settings = context.watch<LiveRoomSettingsStore>();
    final videoController = playback.videoController;
    final showVideo = videoController != null && playback.lines.isNotEmpty;
    final safeInsets = _overlayInsets(context);
    final videoInsets = _videoInsets(context);
    final danmakuPadding = liveDanmakuPadding(
      expanded: _isExpanded,
      orientation: MediaQuery.orientationOf(context),
      safeInsets: safeInsets,
      topMargin: viewModel.danmakuTopMargin.toDouble(),
      bottomMargin: viewModel.danmakuBottomMargin.toDouble(),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: Colors.black,
          child: Padding(
            padding: videoInsets,
            child: SizedBox.expand(
              key: widget.contentKey ?? const Key("live_video_content_bounds"),
              child: !showVideo
                  ? const SizedBox.shrink()
                  : Video(
                      controller: videoController,
                      fit: settings.videoFit,
                      aspectRatio: settings.videoAspectRatio,
                      alignment: Alignment.center,
                      pauseUponEnteringBackgroundMode:
                          !(settings.backgroundPlayback ||
                              widget.miniWindowArmed),
                      resumeUponEnteringForegroundMode:
                          !(settings.backgroundPlayback ||
                              widget.miniWindowArmed),
                      controls: (_) => const SizedBox.shrink(),
                      wakelock: false,
                    ),
            ),
          ),
        ),
        if (viewModel.danmakuEnabled && showVideo)
          Positioned.fill(
            child: Padding(
              padding: danmakuPadding,
              child: DanmakuOverlay(viewModel: viewModel),
            ),
          ),
        if (_brightnessDim > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: Colors.black.withValues(
                  alpha: _brightnessDim.clamp(0.0, 0.8),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            onDoubleTap: _handleDoubleTap,
            onLongPress: () => _openRoomSwitchPanel(context, viewModel),
            onVerticalDragStart: _gestureEnabled ? _startGesture : null,
            onVerticalDragUpdate: _gestureEnabled ? _updateGesture : null,
            onVerticalDragEnd: _gestureEnabled ? _endGesture : null,
            onVerticalDragCancel: _gestureEnabled ? _cancelGesture : null,
          ),
        ),
        if (_controlsVisible) _buildTopBar(viewModel, safeInsets),
        if (viewModel.notLive)
          const IgnorePointer(
            child: Center(
              child: Text(
                "未开播",
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
          )
        else if (viewModel.playbackError != null)
          _PlaybackMessage(
            message: viewModel.playbackError!,
            onRetry: viewModel.retryPlayback,
          )
        else if (viewModel.error != null)
          _PlaybackMessage(
            message: viewModel.error!,
            onRetry: viewModel.refresh,
          )
        else if (playback.loading ||
            playback.buffering ||
            (viewModel.loading && !showVideo))
          IgnorePointer(
            child: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: _videoLoadingColor(context),
                ),
              ),
            ),
          ),
        if (_gestureTip != null)
          IgnorePointer(
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade900.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _gestureTip!,
                  style: const TextStyle(color: Colors.white, fontSize: 18),
                ),
              ),
            ),
          ),
        if (_controlsVisible) _buildBottomBar(context, viewModel, safeInsets),
      ],
    );
  }
}

class _PlaybackMessage extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;

  const _PlaybackMessage({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: onRetry,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white54),
              ),
              child: const Text("重试"),
            ),
          ],
        ),
      ),
    );
  }
}
