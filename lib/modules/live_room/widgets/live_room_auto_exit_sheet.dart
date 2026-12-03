import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/live_room/auto_exit_time.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';

Future<void> showLiveRoomAutoExitSheet(
  BuildContext context,
  LiveRoomViewModel viewModel,
) {
  return showAppBottomPanel(
    context: context,
    builder: (sheetContext) {
      return ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final locked = viewModel.autoExitGlobalLocked;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    "定时关闭",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (locked)
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text("已启用全局定时关闭"),
                  subtitle: Text("请在“设置 → 定时关闭”中修改"),
                )
              else ...[
                SwitchListTile(
                  title: const Text("启用定时关闭"),
                  value: viewModel.autoExitEnabled,
                  onChanged: viewModel.setAutoExitEnabled,
                ),
                ListTile(
                  enabled: viewModel.autoExitEnabled,
                  title: Text(
                    "自动关闭时间："
                    "${formatAutoExitMinutes(viewModel.autoExitMinutes)}",
                  ),
                  subtitle: const Text("从进入直播间开始倒计时"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _pickDuration(sheetContext, viewModel),
                ),
              ],
              ValueListenableBuilder<int>(
                valueListenable: viewModel.autoExitRemainingNotifier,
                builder: (context, remaining, _) {
                  if (!viewModel.autoExitEnabled) {
                    return const SizedBox.shrink();
                  }
                  return ListTile(
                    leading: const Icon(Icons.timer_outlined),
                    title: Text(
                      "${formatAutoExitCountdown(remaining)} 后自动关闭",
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          );
        },
      );
    },
  );
}

Future<void> _pickDuration(
  BuildContext context,
  LiveRoomViewModel viewModel,
) async {
  final value = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(
      hour: viewModel.autoExitMinutes ~/ 60,
      minute: viewModel.autoExitMinutes % 60,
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
  await viewModel.setAutoExitMinutes(value.hour * 60 + value.minute);
}
