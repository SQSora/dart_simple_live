import 'package:flutter/material.dart';
import 'package:simple_live_app/services/data_package_service.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';

Future<DataImportMode?> showImportModePanel(
  BuildContext context,
  AppDataPackage package,
) {
  return showAppBottomPanel<DataImportMode>(
    context: context,
    builder: (_) => ImportModeSheet(package: package),
  );
}

class ImportModeSheet extends StatelessWidget {
  final AppDataPackage package;

  const ImportModeSheet({required this.package, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasExtras =
        package.config.isNotEmpty ||
        package.bilibiliCookie.isNotEmpty ||
        package.douyinCookie.isNotEmpty;
    final hasFollowData = package.follows.isNotEmpty || package.tags.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("导入方式", style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            _summary(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          _ImportOptionTile(
            icon: Icons.merge_type,
            title: "合并关注和标签",
            subtitle: "保留本机数据，相同的直播间和标签以备份为准",
            onTap: () {
              Navigator.of(context).pop(DataImportMode.merge);
            },
          ),
          const SizedBox(height: 8),
          _ImportOptionTile(
            icon: Icons.restart_alt,
            title: "覆盖关注和标签",
            subtitle: hasFollowData
                ? "先清空本机关注和标签，再导入备份"
                : "备份中没有关注或标签，不会清空本机数据",
            iconColor: hasFollowData ? colorScheme.error : null,
            onTap: () {
              Navigator.of(context).pop(DataImportMode.overwrite);
            },
          ),
          if (hasExtras) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    "备份中的配置和登录 Cookie 会覆盖当前设备设置。",
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
            },
            child: const Text("取消"),
          ),
        ],
      ),
    );
  }

  String _summary() {
    final parts = <String>[
      "关注 ${package.follows.length}",
      "标签 ${package.tags.length}",
    ];
    if (package.config.isNotEmpty) {
      parts.add("配置");
    }
    final accounts = <String>[
      if (package.bilibiliCookie.isNotEmpty) "哔哩哔哩账号",
      if (package.douyinCookie.isNotEmpty) "抖音账号",
    ];
    if (accounts.isNotEmpty) {
      parts.add(accounts.join("、"));
    }
    return "备份包含：${parts.join("、")}";
  }
}

class _ImportOptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color? iconColor;
  final VoidCallback? onTap;

  const _ImportOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.iconColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final tint = enabled
        ? (iconColor ?? colorScheme.primary)
        : colorScheme.outline;
    return Material(
      color: colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: tint, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: enabled ? null : colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colorScheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}
