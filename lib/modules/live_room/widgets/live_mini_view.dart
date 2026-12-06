import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/widgets/danmaku_overlay.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';

/// 小窗播放的画面：只保留视频和可选弹幕。
///
/// Android 的系统画中画由系统绘制控制条；桌面端通过 [onRestore] / [onClose]
/// 提供悬浮工具条（鼠标进入窗口才显示），并在空白处拖动窗口。
class LiveMiniView extends StatefulWidget {
  final bool showDanmaku;
  final double danmakuScale;
  final VoidCallback? onReload;
  final VoidCallback? onRestore;
  final VoidCallback? onClose;
  final Future<void> Function()? onDragStart;

  const LiveMiniView({
    required this.showDanmaku,
    this.danmakuScale = 1.0,
    this.onReload,
    this.onRestore,
    this.onClose,
    this.onDragStart,
    super.key,
  });

  @override
  State<LiveMiniView> createState() => _LiveMiniViewState();
}

class _LiveMiniViewState extends State<LiveMiniView> {
  bool _hovering = false;

  bool get _showToolbar =>
      widget.onReload != null ||
      widget.onRestore != null ||
      widget.onClose != null;

  void _setHovering(bool value) {
    if (_hovering == value) {
      return;
    }
    setState(() {
      _hovering = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<LiveRoomViewModel>();
    final playback = context.watch<LivePlaybackController>();
    final settings = context.watch<LiveRoomSettingsStore>();
    final videoController = playback.videoController;
    final showVideo = videoController != null && playback.lines.isNotEmpty;
    final scale = widget.danmakuScale.clamp(0.35, 1.0);

    return MouseRegion(
      onEnter: (_) => _setHovering(true),
      onExit: (_) => _setHovering(false),
      child: ColoredBox(
        key: const Key("live_mini_view"),
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showVideo)
              Video(
                controller: videoController,
                fit: BoxFit.contain,
                aspectRatio: settings.videoAspectRatio,
                pauseUponEnteringBackgroundMode: false,
                resumeUponEnteringForegroundMode: false,
                controls: (_) => const SizedBox.shrink(),
                wakelock: false,
              ),
            if (widget.showDanmaku && showVideo)
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(
                    top: viewModel.danmakuTopMargin * scale,
                    bottom: viewModel.danmakuBottomMargin * scale,
                  ),
                  child: DanmakuOverlay(viewModel: viewModel, scale: scale),
                ),
              ),
            if (widget.onDragStart != null)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: playback.togglePlay,
                  onPanStart: (_) => widget.onDragStart!(),
                ),
              ),
            if (_showToolbar)
              Positioned(
                top: 8,
                right: 8,
                child: IgnorePointer(
                  ignoring: !_hovering,
                  child: AnimatedOpacity(
                    opacity: _hovering ? 1 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: _buildToolbar(playback),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(LivePlaybackController playback) {
    final buttons = <Widget>[
      _MiniToolbarButton(
        icon: playback.playing ? Icons.pause : Icons.play_arrow,
        tooltip: playback.playing ? "暂停" : "播放",
        onPressed: playback.togglePlay,
      ),
      if (widget.onReload != null)
        _MiniToolbarButton(
          icon: Icons.refresh,
          tooltip: "重新加载",
          onPressed: widget.onReload!,
        ),
      if (widget.onRestore != null)
        _MiniToolbarButton(
          icon: Icons.open_in_full,
          tooltip: "放大",
          onPressed: widget.onRestore!,
        ),
      if (widget.onClose != null)
        _MiniToolbarButton(
          icon: Icons.close,
          tooltip: "关闭",
          onPressed: widget.onClose!,
        ),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < buttons.length; index++) ...[
          if (index > 0) const SizedBox(width: 10),
          buttons[index],
        ],
      ],
    );
  }
}

class _MiniToolbarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _MiniToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.black54,
        minimumSize: const Size(30, 30),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
      icon: Icon(icon, size: 17),
    );
  }
}
