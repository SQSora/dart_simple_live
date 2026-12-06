import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';

/// 直播画面上的弹幕层。
///
/// [scale] 用于小窗等尺寸明显更小的画面：字号和持续时间不变，只缩放字号，
/// 让弹幕相对画面保持相近的密度。
class DanmakuOverlay extends StatefulWidget {
  final LiveRoomViewModel viewModel;
  final double scale;

  const DanmakuOverlay({required this.viewModel, this.scale = 1.0, super.key});

  @override
  State<DanmakuOverlay> createState() => _DanmakuOverlayState();
}

class _DanmakuOverlayState extends State<DanmakuOverlay> {
  DanmakuController? _controller;

  void _handleCreated(DanmakuController controller) {
    _controller = controller;
    widget.viewModel.initDanmakuController(controller);
  }

  @override
  void dispose() {
    widget.viewModel.detachDanmakuController(_controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = widget.viewModel;
    final scale = widget.scale.clamp(0.35, 1.0);
    return DanmakuScreen(
      createdController: _handleCreated,
      option: DanmakuOption(
        fontSize: viewModel.danmakuFontSize * scale,
        area: viewModel.danmakuArea,
        duration: viewModel.danmakuDuration,
        opacity: viewModel.danmakuOpacity,
        fontWeight: (viewModel.danmakuFontWeight - 1).clamp(0, 8),
      ),
    );
  }
}
