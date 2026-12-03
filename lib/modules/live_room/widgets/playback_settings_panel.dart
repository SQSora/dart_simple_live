import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';

const _scaleLabels = ["适应", "拉伸", "铺满", "16:9", "4:3"];

Future<void> showPlaybackSettingsPanel(BuildContext context) {
  return showAppBottomPanel<void>(
    context: context,
    builder: (panelContext) {
      final store = panelContext.watch<LiveRoomSettingsStore>();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _PanelTitle("画面尺寸"),
          for (var index = 0; index < _scaleLabels.length; index++)
            PanelOptionTile(
              title: _scaleLabels[index],
              selected: store.scaleMode == index,
              onTap: () {
                store.setScaleMode(index);
                Navigator.of(panelContext).pop();
              },
            ),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}

class _PanelTitle extends StatelessWidget {
  final String title;

  const _PanelTitle(this.title);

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
