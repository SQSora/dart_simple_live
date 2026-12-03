import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/widgets/quality_line_panel.dart';

class LiveControlRow extends StatelessWidget {
  final VoidCallback onShowInfo;

  const LiveControlRow({required this.onShowInfo, super.key});

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<LiveRoomViewModel>();
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 4),
          const Icon(
            Icons.local_fire_department,
            size: 20,
            color: Colors.orange,
          ),
          const SizedBox(width: 2),
          Text(
            Utils.onlineToString(viewModel.online),
            style: const TextStyle(fontSize: 14),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 0,
              children: [
                _ControlButton(
                  icon: Icons.info_outline,
                  label: "信息",
                  onPressed: onShowInfo,
                ),
                _ControlButton(
                  icon: Icons.high_quality,
                  label: viewModel.quality,
                  onPressed: () => showQualityPanel(context, viewModel),
                ),
                _ControlButton(
                  icon: Icons.alt_route,
                  label: viewModel.line,
                  onPressed: () => showLinePanel(context, viewModel),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const _ControlButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: colorScheme.primary,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        textStyle: const TextStyle(fontSize: 14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [Icon(icon, size: 18), Text(label)],
      ),
    );
  }
}
