import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/mine/settings/lan_sync_page.dart';
import 'package:simple_live_app/modules/mine/settings/widgets/import_mode_sheet.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/data_package_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

class DataManagementPage extends StatefulWidget {
  const DataManagementPage({super.key});

  @override
  State<DataManagementPage> createState() => _DataManagementPageState();
}

class _DataManagementPageState extends State<DataManagementPage> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("数据管理")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const _SectionHeader("本地数据"),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              leading: Icon(
                Icons.upload_file_outlined,
                color: colorScheme.primary,
              ),
              title: const Text("导出数据"),
              subtitle: const Text("关注列表，可选配置和登录 Cookie"),
              trailing: const Icon(Icons.chevron_right),
              onTap: _loading ? null : _exportData,
            ),
            _divider(context),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              leading: Icon(
                Icons.download_outlined,
                color: colorScheme.primary,
              ),
              title: const Text("导入数据"),
              subtitle: const Text("支持原版关注列表和完整备份"),
              trailing: const Icon(Icons.chevron_right),
              onTap: _loading ? null : _importData,
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: LinearProgressIndicator(),
              ),
            _divider(context),
            const _SectionHeader("局域网同步"),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              leading: Icon(Icons.devices_outlined, color: colorScheme.primary),
              title: const Text("局域网同步"),
              subtitle: const Text("同一 Wi-Fi 下同步，双方需保持页面打开"),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const LanSyncPage()));
              },
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Text(
                "导出时可选择是否包含配置和登录 Cookie；"
                "局域网同步可以同步关注、标签、观看记录、配置和哔哩哔哩账号。"
                "Cookie 会以明文写入备份文件，请妥善保管。",
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportData() async {
    if (_loading) {
      return;
    }
    final options = await _showExportOptions();
    if (options == null || !mounted) {
      return;
    }
    setState(() {
      _loading = true;
    });
    try {
      final package = AppDataPackage.fromLocal(
        selection: DataSelection(
          histories: false,
          config: options.config,
          account: options.cookies,
        ),
      );
      final withConfig = options.config || options.cookies;
      final text = withConfig
          ? package.encodeBackup()
          : package.encodeFollows();
      final bytes = Uint8List.fromList(utf8.encode(text));
      final prefix = withConfig ? "SimpleLive_Backup" : "SimpleLive";
      final fileName =
          "${prefix}_${DateTime.now().millisecondsSinceEpoch ~/ 1000}.json";
      final path = await FilePicker.platform.saveFile(
        dialogTitle: withConfig ? "导出完整备份" : "导出关注列表",
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ["json"],
        bytes: bytes,
      );
      if (path == null) {
        return;
      }
      try {
        final file = File(path);
        if (!await file.exists() || await file.length() == 0) {
          await file.writeAsBytes(bytes, flush: true);
        }
      } catch (_) {
        // 移动端可能返回 content URI，插件已经完成写入。
      }
      _showMessage(withConfig ? "已导出完整备份" : "已导出关注列表");
    } catch (e) {
      _showMessage("导出失败：$e");
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<_ExportOptions?> _showExportOptions() {
    var exportConfig = true;
    final hasCookies =
        BilibiliAccountService.instance.cookie.isNotEmpty ||
        DouyinAccountService.instance.cookie.isNotEmpty;
    var exportCookies = false;

    return showDialog<_ExportOptions>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text("导出数据"),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: exportConfig,
                    onChanged: (value) {
                      setDialogState(() {
                        exportConfig = value;
                      });
                    },
                    title: const Text("同时导出配置"),
                    subtitle: const Text(
                      "包含主题、主页、弹幕、定时关闭和直播间设置；"
                      "完整备份格式，原版 Simple Live 无法直接导入",
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: exportCookies && hasCookies,
                    onChanged: hasCookies
                        ? (value) {
                            setDialogState(() {
                              exportCookies = value;
                            });
                          }
                        : null,
                    title: const Text("导出 Cookie"),
                    subtitle: Text(
                      hasCookies
                          ? "包含哔哩哔哩和抖音登录 Cookie；文件可还原登录状态，请不要在公共设备使用"
                          : "本机没有可导出的 Cookie",
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text("取消"),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(
                      _ExportOptions(
                        config: exportConfig,
                        cookies: exportCookies && hasCookies,
                      ),
                    );
                  },
                  child: const Text("导出"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _importData() async {
    if (_loading) {
      return;
    }
    setState(() {
      _loading = true;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: "选择关注列表备份",
        type: FileType.custom,
        allowedExtensions: ["json"],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        return;
      }
      final picked = result.files.single;
      Uint8List? bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        bytes = await File(picked.path!).readAsBytes();
      }
      if (bytes == null) {
        _showMessage("无法读取备份文件");
        return;
      }

      final package = AppDataPackage.decodeBackup(utf8.decode(bytes));
      if (!mounted) {
        return;
      }
      final mode = await showImportModePanel(context, package);
      if (mode == null || !mounted) {
        return;
      }

      final applied = await package.apply(
        overlay: mode == DataImportMode.overwrite,
      );
      if (applied.follows > 0) {
        unawaited(FollowService.instance.refreshStatuses());
      }
      final extras = <String>[
        if (applied.config) "配置",
        if (applied.bilibiliAccount) "哔哩哔哩账号",
        if (applied.douyinAccount) "抖音账号",
      ];
      _showMessage(
        "导入完成：关注 ${applied.follows}，标签 ${applied.tags}"
        "${extras.isEmpty ? "" : "，已导入${extras.join("、")}"}",
      );
    } on FormatException {
      _showMessage("备份文件格式不正确");
    } catch (e) {
      _showMessage("导入失败：$e");
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    AppToast.show(context, message);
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

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _ExportOptions {
  final bool config;
  final bool cookies;

  const _ExportOptions({required this.config, required this.cookies});
}
