import 'dart:async';

import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';

Future<void> showQualityPanel(
  BuildContext context,
  LiveRoomViewModel viewModel,
) {
  return showAppBottomPanel<void>(
    context: context,
    builder: (panelContext) {
      final labels = viewModel.qualityLabels;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _PanelTitle("选择画质"),
          for (var index = 0; index < labels.length; index++)
            PanelOptionTile(
              title: labels[index],
              selected: index == viewModel.currentQuality,
              onTap: () {
                Navigator.of(panelContext).pop();
                unawaited(viewModel.selectQuality(index));
              },
            ),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}

Future<void> showLinePanel(BuildContext context, LiveRoomViewModel viewModel) {
  return showAppBottomPanel<void>(
    context: context,
    builder: (panelContext) {
      final lines = viewModel.lines;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _PanelTitle("选择线路"),
          for (var index = 0; index < lines.length; index++)
            PanelOptionTile(
              title: lines[index],
              selected: index == viewModel.currentLine,
              onTap: () {
                Navigator.of(panelContext).pop();
                unawaited(viewModel.selectLine(index));
              },
            ),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      ),
    );
  }
}
