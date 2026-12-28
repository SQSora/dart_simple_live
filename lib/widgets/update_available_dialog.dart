import 'package:flutter/material.dart';
import 'package:simple_live_app/services/app_update_service.dart';
import 'package:url_launcher/url_launcher.dart';

/// 展示发现的新版本并允许前往 GitHub Release 页面。
Future<void> showUpdateAvailableDialog(
  BuildContext context,
  AppUpdateInfo info,
) async {
  final shouldOpen = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final notes = info.releaseNotes.trim();
      return AlertDialog(
        title: Text("发现新版本 ${info.latestVersion}"),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "当前版本：${AppUpdateService.normalizeVersion(info.currentVersion)}",
                ),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    notes,
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text("稍后"),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text("前往 GitHub"),
          ),
        ],
      );
    },
  );
  if (shouldOpen == true) {
    try {
      await launchUrl(
        Uri.parse(info.releaseUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // 外部浏览器不可用时不影响已经完成的检查结果展示。
    }
  }
}
