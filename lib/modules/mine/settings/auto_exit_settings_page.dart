import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/live_room/auto_exit_time.dart';
import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';

class AutoExitSettingsPage extends StatelessWidget {
  const AutoExitSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AutoExitSettingsStore>();
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("定时关闭设置")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            SwitchListTile(
              title: const Text("启用定时关闭"),
              subtitle: const Text("从进入直播间开始倒计时"),
              value: store.enabled,
              onChanged: (value) {
                store.setEnabled(value);
              },
            ),
            if (store.enabled)
              ListTile(
                title: const Text("自动关闭时间"),
                subtitle: Text(
                  "${formatAutoExitMinutes(store.durationMinutes)}，从进入直播间开始倒计时",
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickDuration(context, store),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                "倒计时从进入直播间开始；退出直播间会停止计时。",
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDuration(
    BuildContext context,
    AutoExitSettingsStore store,
  ) async {
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: store.durationMinutes ~/ 60,
        minute: store.durationMinutes % 60,
      ),
      initialEntryMode: TimePickerEntryMode.inputOnly,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (value == null || (value.hour == 0 && value.minute == 0)) {
      return;
    }
    await store.setDurationMinutes(value.hour * 60 + value.minute);
  }
}
