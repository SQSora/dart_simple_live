import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/live_room/display/live_mini_window_platform.dart';
import 'package:simple_live_app/modules/live_room/widgets/chat_settings_view.dart';
import 'package:simple_live_app/modules/live_room/widgets/playback_settings_panel.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';
import 'package:simple_live_app/widgets/settings/live_settings_tiles.dart';

const _scaleLabels = ["适应", "拉伸", "铺满", "16:9", "4:3"];
const _qualityLabels = ["最低", "中等", "最高"];

class LiveRoomSettingsPage extends StatelessWidget {
  const LiveRoomSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<LiveRoomSettingsStore>();
    final isAndroid = Platform.isAndroid;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("直播间设置")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            const LiveSettingsSectionHeader("播放器"),
            LiveSettingsSwitchTile(
              title: "硬件解码",
              subtitle: "播放失败可尝试关闭此选项",
              value: store.hardwareDecode,
              onChanged: isAndroid && store.compatibilityMode
                  ? null
                  : store.setHardwareDecode,
            ),
            if (isAndroid) ...[
              const LiveSettingsDivider(),
              LiveSettingsSwitchTile(
                title: "兼容模式",
                subtitle: "若播放黑屏或卡顿可尝试开启，开启后使用 MediaCodec 直接渲染",
                value: store.compatibilityMode,
                onChanged: store.setCompatibilityMode,
              ),
            ],
            const LiveSettingsDivider(),
            LiveSettingsSwitchTile(
              title: "后台继续播放",
              subtitle: "切到后台或锁屏时继续播放音频",
              value: store.backgroundPlayback,
              onChanged: store.setBackgroundPlayback,
            ),
            const LiveSettingsDivider(),
            LiveSettingsSwitchTile(
              title: "使用 HTTPS 链接",
              subtitle: "把播放地址中的 http 替换为 https",
              value: store.forceHttps,
              onChanged: store.setForceHttps,
            ),
            if (supportsLiveMiniWindow) ...[
              const LiveSettingsSectionHeader("小窗播放"),
              if (isSystemPipTarget) ...[
                LiveSettingsSwitchTile(
                  title: "切到后台打开小窗",
                  subtitle: "按 Home 或切到其他应用时缩小为悬浮窗，继续看画面",
                  value: store.pipOnBackground,
                  onChanged: store.setPipOnBackground,
                ),
                const LiveSettingsDivider(),
              ],
              LiveSettingsSwitchTile(
                title: "小窗显示弹幕",
                subtitle: "小窗画面中继续显示弹幕，字号自动缩小",
                value: store.pipShowDanmaku,
                onChanged: store.setPipShowDanmaku,
              ),
            ],
            const LiveSettingsDivider(),
            LiveSettingsChoiceTile(
              title: "画面尺寸",
              valueLabel: _scaleLabels[store.scaleMode],
              onTap: () => showPlaybackSettingsPanel(context),
            ),
            const LiveSettingsSectionHeader("直播间"),
            LiveSettingsSwitchTile(
              title: "进入直播间自动全屏",
              subtitle: "桌面端进入系统全屏，移动端进入沉浸式全屏",
              value: store.autoFullScreen,
              onChanged: store.setAutoFullScreen,
            ),
            const LiveSettingsSectionHeader("清晰度"),
            LiveSettingsChoiceTile(
              title: "默认清晰度",
              valueLabel: _qualityLabels[store.qualityLevel],
              onTap: () => _showQualityPanel(context, cellular: false),
            ),
            const LiveSettingsDivider(),
            LiveSettingsChoiceTile(
              title: "数据网络清晰度",
              subtitle: "使用移动网络时覆盖默认清晰度",
              valueLabel: _qualityLabels[store.qualityLevelCellular],
              onTap: () => _showQualityPanel(context, cellular: true),
            ),
            const LiveSettingsSectionHeader("聊天区"),
            const ChatSettingsView(),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Text(
                "硬件解码、兼容模式和清晰度修改后，下次进入直播间生效。",
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showQualityPanel(
    BuildContext context, {
    required bool cellular,
  }) {
    final store = context.read<LiveRoomSettingsStore>();
    return showAppBottomPanel<void>(
      context: context,
      builder: (panelContext) {
        final current = cellular
            ? store.qualityLevelCellular
            : store.qualityLevel;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  cellular ? "数据网络清晰度" : "默认清晰度",
                  style: Theme.of(panelContext).textTheme.titleSmall,
                ),
              ),
            ),
            for (var index = 0; index < _qualityLabels.length; index++)
              PanelOptionTile(
                title: _qualityLabels[index],
                selected: current == index,
                onTap: () {
                  if (cellular) {
                    store.setQualityLevelCellular(index);
                  } else {
                    store.setQualityLevel(index);
                  }
                  Navigator.of(panelContext).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }
}
