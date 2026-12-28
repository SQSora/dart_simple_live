import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';
import 'package:simple_live_app/widgets/settings/live_settings_tiles.dart';

class FollowSettingsPage extends StatelessWidget {
  const FollowSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<FollowService>();
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("关注设置")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const LiveSettingsSectionHeader("显示"),
            LiveSettingsSwitchTile(
              title: "显示轮播直播间",
              subtitle: "关闭后在关注页和切台面板隐藏轮播状态的直播间",
              value: service.showReplay,
              onChanged: service.setShowReplay,
            ),
            const LiveSettingsSectionHeader("记录"),
            LiveSettingsSwitchTile(
              title: "记录观看次数",
              subtitle: "关闭后进入直播间不再累计关注主播的观看次数，已有次数保留",
              value: service.recordWatchCount,
              onChanged: service.setRecordWatchCount,
            ),
            const LiveSettingsSectionHeader("刷新"),
            LiveSettingsSwitchTile(
              title: "自动并发",
              subtitle: service.autoStatusConcurrency
                  ? "根据 CPU 核心数，当前 ${service.effectiveStatusConcurrency} 个"
                  : "手动设置并发数",
              value: service.autoStatusConcurrency,
              onChanged: (value) {
                service.setStatusConcurrency(
                  value
                      ? FollowService.autoConcurrencyValue
                      : service.effectiveStatusConcurrency,
                );
              },
            ),
            if (!service.autoStatusConcurrency) ...[
              const LiveSettingsDivider(),
              LiveSettingsNumberTile(
                title: "并发数",
                subtitle: "范围 1～20；数值越大刷新越快，请求也更密集",
                value: service.statusConcurrencySetting,
                displayValue: "${service.statusConcurrencySetting}",
                min: 1,
                max: FollowService.maxStatusConcurrency,
                onChanged: (value) => service.setStatusConcurrency(value),
              ),
            ],
            const LiveSettingsSectionHeader("排序方式"),
            for (
              var index = 0;
              index < FollowSortMode.values.length;
              index++
            ) ...[
              Builder(
                builder: (context) {
                  final mode = FollowSortMode.values[index];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    title: Text(mode.label),
                    subtitle: mode == FollowSortMode.liveStartTime
                        ? const Text("没有开播时间的排在后面，再按关注时间排序")
                        : null,
                    trailing: service.sortMode == mode
                        ? Icon(Icons.check_circle, color: colorScheme.primary)
                        : Icon(
                            Icons.radio_button_unchecked,
                            color: colorScheme.outline,
                          ),
                    onTap: () => service.setSortMode(mode),
                  );
                },
              ),
              if (index < FollowSortMode.values.length - 1)
                const LiveSettingsDivider(),
            ],
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Text(
                "直播中、轮播、未开播仍按状态优先分组，再按所选方式排序。",
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
