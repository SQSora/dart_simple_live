import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/widgets/settings/live_settings_tiles.dart';

class ChatSettingsView extends StatelessWidget {
  const ChatSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<LiveRoomSettingsStore>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiveSettingsNumberTile(
          title: "文字大小",
          value: store.chatTextSize.round(),
          displayValue: "${store.chatTextSize.round()}",
          min: 8,
          max: 36,
          onChanged: (value) => store.setChatTextSize(value.toDouble()),
        ),
        const LiveSettingsDivider(),
        LiveSettingsNumberTile(
          title: "上下间隔",
          value: store.chatTextGap.round(),
          displayValue: "${store.chatTextGap.round()}",
          min: 0,
          max: 12,
          onChanged: (value) => store.setChatTextGap(value.toDouble()),
        ),
        const LiveSettingsDivider(),
        LiveSettingsSwitchTile(
          title: "气泡样式",
          value: store.chatBubbleStyle,
          onChanged: store.setChatBubbleStyle,
        ),
      ],
    );
  }
}
