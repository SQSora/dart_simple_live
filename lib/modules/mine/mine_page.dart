import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/mine/account/account_page.dart';
import 'package:simple_live_app/modules/mine/history/history_page.dart';
import 'package:simple_live_app/modules/mine/parse/link_parse_page.dart';
import 'package:simple_live_app/modules/mine/settings/appearance_settings_page.dart';
import 'package:simple_live_app/modules/mine/settings/auto_exit_settings_page.dart';
import 'package:simple_live_app/modules/mine/settings/danmaku_settings_page.dart';
import 'package:simple_live_app/modules/mine/settings/data_management_page.dart';
import 'package:simple_live_app/modules/mine/settings/follow_settings_page.dart';
import 'package:simple_live_app/modules/mine/settings/live_room_settings_page.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';

class MinePage extends StatelessWidget {
  const MinePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeSettingsStore>();
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(blur: 14, appBar: AppBar(title: const Text("设置"))),
      body: Builder(
        builder: (bodyContext) {
          final mediaQuery = MediaQuery.of(bodyContext);
          return AppSafeBody(
            bottomSafe: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                0,
                mediaQuery.padding.top + 8,
                0,
                mediaQuery.padding.bottom + 8,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    "深色模式",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text("跟随系统"),
                      ),
                      ButtonSegment(value: ThemeMode.light, label: Text("浅色")),
                      ButtonSegment(value: ThemeMode.dark, label: Text("深色")),
                    ],
                    selected: {theme.themeMode},
                    onSelectionChanged: (selection) {
                      theme.setThemeMode(selection.first);
                    },
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: colorScheme.primary,
                      selectedForegroundColor: colorScheme.onPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _divider(context),
                _MineTile(
                  icon: Icons.history,
                  title: "观看记录",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const HistoryPage()),
                    );
                  },
                ),
                _divider(context),
                _MineTile(
                  icon: Icons.account_circle_outlined,
                  title: "账号管理",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AccountPage()),
                    );
                  },
                ),
                _divider(context),
                _MineTile(
                  icon: Icons.storage_outlined,
                  title: "数据管理与同步",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DataManagementPage(),
                      ),
                    );
                  },
                ),
                _divider(context),
                _MineTile(
                  icon: Icons.link,
                  title: "链接解析",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LinkParsePage()),
                    );
                  },
                ),
                _divider(context),
                _MineTile(
                  icon: Icons.palette_outlined,
                  title: "主题设置",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AppearanceSettingsPage(),
                      ),
                    );
                  },
                ),
                _divider(context),
                _MineTile(
                  icon: Icons.favorite_border,
                  title: "关注设置",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const FollowSettingsPage(),
                      ),
                    );
                  },
                ),
                _divider(context),
                _MineTile(
                  icon: Icons.play_circle_outline,
                  title: "直播间设置",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const LiveRoomSettingsPage(),
                      ),
                    );
                  },
                ),
                _divider(context),
                _MineTile(
                  icon: Icons.subtitles_outlined,
                  title: "弹幕设置",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DanmakuSettingsPage(),
                      ),
                    );
                  },
                ),
                _divider(context),
                _MineTile(
                  icon: Icons.timer_outlined,
                  title: "定时关闭",
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AutoExitSettingsPage(),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _divider(BuildContext context) {
    return Divider(
      height: 1,
      indent: 16,
      endIndent: 16,
      color: Theme.of(
        context,
      ).colorScheme.outlineVariant.withValues(alpha: 0.45),
    );
  }
}

class _MineTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _MineTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
