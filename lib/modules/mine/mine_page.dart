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
import 'package:simple_live_app/services/app_update_service.dart';
import 'package:simple_live_app/services/update_settings_store.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';
import 'package:simple_live_app/widgets/update_available_dialog.dart';

class MinePage extends StatefulWidget {
  const MinePage({super.key});

  @override
  State<MinePage> createState() => _MinePageState();
}

class _MinePageState extends State<MinePage> {
  String _version = "";
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final version = await AppUpdateService.instance.loadVersion();
      if (!mounted) {
        return;
      }
      setState(() {
        _version = AppUpdateService.normalizeVersion(version);
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _version = "未知";
      });
    }
  }

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) {
      return;
    }
    setState(() {
      _checkingUpdate = true;
    });
    try {
      final result = await AppUpdateService.instance.checkForUpdate();
      if (!mounted) {
        return;
      }
      setState(() {
        _checkingUpdate = false;
      });
      if (result.hasUpdate) {
        await showUpdateAvailableDialog(context, result);
      } else {
        AppToast.show(context, "已是最新版本");
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _checkingUpdate = false;
        });
        AppToast.show(context, "检查更新失败，请检查网络");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateSettings = context.watch<UpdateSettingsStore>();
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
                _divider(context),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 2,
                  ),
                  leading: Icon(
                    Icons.rocket_launch_rounded,
                    color: colorScheme.primary,
                  ),
                  title: const Text("检查更新"),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: "自动检查更新",
                        child: Switch(
                          key: const Key("auto_update_switch"),
                          value: updateSettings.autoCheck,
                          onChanged: updateSettings.setAutoCheck,
                        ),
                      ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Center(
                          child: _checkingUpdate
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colorScheme.primary,
                                  ),
                                )
                              : const Icon(Icons.chevron_right),
                        ),
                      ),
                    ],
                  ),
                  onTap: _checkingUpdate ? null : _checkForUpdates,
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    _version.isEmpty ? "版本 读取中..." : "版本 $_version",
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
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
