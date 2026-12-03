import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:simple_live_app/modules/live_room/models/chat_message.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

Future<void> showMessageActionPanel(BuildContext context, ChatMessage message) {
  return showAppBottomPanel<void>(
    context: context,
    builder: (panelContext) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              "${message.userName}：${message.content}",
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.copy),
            title: const Text("复制"),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: message.content));
              if (panelContext.mounted) {
                Navigator.of(panelContext).pop();
              }
              if (context.mounted) {
                AppToast.show(context, "已复制");
              }
            },
          ),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}
