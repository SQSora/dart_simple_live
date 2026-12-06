import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/live_room/auto_exit_time.dart';
import 'package:simple_live_app/modules/live_room/display/live_mini_window_platform.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/widgets/chat_settings_view.dart';
import 'package:simple_live_app/modules/live_room/widgets/danmaku_settings_view.dart';
import 'package:simple_live_app/modules/live_room/widgets/danmaku_shield_view.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_auto_exit_sheet.dart';
import 'package:simple_live_app/modules/live_room/widgets/playback_settings_panel.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/widgets/settings/live_settings_tiles.dart';

class LiveRoomSettingsTab extends StatelessWidget {
  const LiveRoomSettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<LiveRoomViewModel>();
    final settings = context.watch<LiveRoomSettingsStore>();
    final colorScheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        _AutoExitSettingsTile(viewModel: viewModel),
        const LiveSettingsDivider(),
        _CollapsibleDanmakuSettings(viewModel: viewModel),
        Divider(
          height: 1,
          indent: 16,
          endIndent: 16,
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        if (supportsLiveMiniWindow) ...[
          const LiveSettingsSectionHeader("小窗播放"),
          if (isSystemPipTarget) ...[
            LiveSettingsSwitchTile(
              title: "切到后台打开小窗",
              subtitle: "按 Home 或切到其他应用时缩小为悬浮窗，继续看画面",
              value: settings.pipOnBackground,
              onChanged: settings.setPipOnBackground,
            ),
            const LiveSettingsDivider(),
          ],
          LiveSettingsSwitchTile(
            title: "小窗显示弹幕",
            subtitle: "小窗画面中继续显示弹幕，字号自动缩小",
            value: settings.pipShowDanmaku,
            onChanged: settings.setPipShowDanmaku,
          ),
          if (isDesktopMiniWindowTarget) const LiveSettingsDivider(),
        ],
        const LiveSettingsSectionHeader("聊天区"),
        const ChatSettingsView(),
        const LiveSettingsSectionHeader("更多设置"),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 2,
          ),
          leading: const Icon(Icons.block_outlined),
          title: const Text("关键词屏蔽"),
          subtitle: const Text("支持普通关键词和 /正则/"),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showDanmakuShieldSheet(context),
        ),
        const LiveSettingsDivider(),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 2,
          ),
          leading: const Icon(Icons.aspect_ratio),
          title: const Text("画面尺寸"),
          subtitle: Text(_scaleLabel(settings.scaleMode)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showPlaybackSettingsPanel(context),
        ),
      ],
    );
  }

  String _scaleLabel(int value) {
    return switch (value) {
      1 => "拉伸",
      2 => "铺满",
      3 => "16:9",
      4 => "4:3",
      _ => "适应",
    };
  }
}

class _AutoExitSettingsTile extends StatelessWidget {
  final LiveRoomViewModel viewModel;

  const _AutoExitSettingsTile({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: viewModel.autoExitRemainingNotifier,
      builder: (context, remaining, _) {
        final enabled = viewModel.autoExitEnabled;
        final String subtitle;
        if (!enabled) {
          subtitle = viewModel.autoExitGlobal ? "本次直播间已关闭" : "未开启";
        } else if (viewModel.autoExitGlobal) {
          subtitle = "全局设置 · ${formatAutoExitCountdown(remaining)} 后自动关闭";
        } else {
          subtitle = "${formatAutoExitCountdown(remaining)} 后自动关闭";
        }
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 2,
          ),
          leading: const Icon(Icons.timer_outlined),
          title: const Text("定时关闭"),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showLiveRoomAutoExitSheet(context, viewModel),
        );
      },
    );
  }
}

class _CollapsibleDanmakuSettings extends StatelessWidget {
  final LiveRoomViewModel viewModel;

  const _CollapsibleDanmakuSettings({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final expanded = viewModel.danmakuSettingsExpanded;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 2,
          ),
          leading: const Icon(Icons.subtitles_outlined),
          title: const Text("弹幕设置"),
          trailing: AnimatedRotation(
            turns: expanded ? 0.5 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: const Icon(Icons.expand_more),
          ),
          onTap: viewModel.toggleDanmakuSettingsExpanded,
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: expanded
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                    DanmakuSettingsView(target: viewModel),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
