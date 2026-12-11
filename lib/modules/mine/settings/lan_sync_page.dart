import 'dart:async';

import 'package:flutter/material.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/data_package_service.dart';
import 'package:simple_live_app/services/lan_sync_service.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

class LanSyncPage extends StatefulWidget {
  const LanSyncPage({super.key});

  @override
  State<LanSyncPage> createState() => _LanSyncPageState();
}

class _LanSyncPageState extends State<LanSyncPage> {
  StreamSubscription<String>? _receiptSubscription;

  @override
  void initState() {
    super.initState();
    // 被同步的一方也要有反馈：服务把一次同步的多个接口合并成一条提示。
    _receiptSubscription = LanSyncService.instance.receipts.listen((message) {
      if (!mounted) {
        return;
      }
      AppToast.show(context, message);
    });
    unawaited(_start());
  }

  Future<void> _start() async {
    await LanSyncService.instance.start();
  }

  @override
  void dispose() {
    unawaited(_receiptSubscription?.cancel());
    _receiptSubscription = null;
    unawaited(LanSyncService.instance.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("局域网同步")),
      ),
      body: AppSafeBody(
        child: ListenableBuilder(
          listenable: LanSyncService.instance,
          builder: (context, _) {
            final service = LanSyncService.instance;
            return FrostedListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                _buildServiceTile(context, service),
                if (service.error != null) ...[
                  ListTile(
                    leading: Icon(
                      Icons.refresh,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: const Text("重试启动同步服务"),
                    onTap: _start,
                  ),
                ],
                const _SectionHeader("已发现设备"),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  title: Text(
                    "已发现 ${service.devices.length} 台设备",
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  trailing: IconButton(
                    tooltip: "刷新设备",
                    color: Theme.of(context).colorScheme.primary,
                    onPressed: service.refreshDevices,
                    icon: const Icon(Icons.refresh),
                  ),
                ),
                if (service.devices.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Text(
                      "暂未发现设备。请让两台设备都停留在本页面，并确保连接同一个 Wi-Fi。",
                      style: TextStyle(fontSize: 12),
                    ),
                  )
                else
                  for (final device in service.devices)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 2,
                      ),
                      leading: Icon(
                        _deviceIcon(device.type),
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(device.name),
                      subtitle: Text(
                        "${device.type.toUpperCase()} · "
                        "${device.address}:${device.port}",
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showSyncDialog(device),
                    ),
                _divider(context),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 2,
                  ),
                  leading: Icon(
                    Icons.keyboard_alt_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text("手动连接"),
                  subtitle: const Text("如果扫描不到设备，可以输入对方 IP"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _manualConnect,
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    "两台设备都需要保持本页面打开；退出页面会关闭同步服务，"
                    "正在同步时退出可能中断传输。对方退出后可点右上角刷新更新列表。"
                    "若仍发现不到设备，请允许 Windows 防火墙的专用网络访问，"
                    "或使用手动连接。",
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildServiceTile(BuildContext context, LanSyncService service) {
    final colorScheme = Theme.of(context).colorScheme;
    final running = service.running;
    final addresses = service.localAddresses
        .map((address) => "$address:${LanSyncService.httpPort}")
        .join(" / ");
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(
        running ? Icons.wifi_tethering : Icons.wifi_off,
        color: running ? colorScheme.primary : colorScheme.error,
      ),
      title: Text(running ? "本机同步服务已启动" : "同步服务未启动"),
      subtitle: Text(
        running
            ? "${addresses.isEmpty ? "未获取到局域网地址" : addresses}\n"
                  "配对码：${service.pairingCode}（同步配置/账号时使用）"
            : (service.error ?? "请点击重试"),
      ),
      trailing: running
          ? Icon(Icons.check_circle, color: colorScheme.primary)
          : null,
    );
  }

  Future<void> _manualConnect() async {
    final controller = TextEditingController();
    final input = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("手动连接"),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: "例如 192.168.1.10 或 192.168.1.10:23234",
            ),
            onSubmitted: (value) => Navigator.of(context).pop(value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text("取消"),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text),
              child: const Text("连接"),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || input == null || input.trim().isEmpty) {
      return;
    }

    var address = input.trim();
    var port = LanSyncService.httpPort;
    if (address.startsWith("http")) {
      final uri = Uri.tryParse(address);
      if (uri == null || uri.host.isEmpty) {
        _showMessage("地址格式不正确");
        return;
      }
      address = uri.host;
      if (uri.hasPort) {
        port = uri.port;
      }
    } else if (address.contains(":")) {
      final parts = address.split(":");
      address = parts.first;
      port = int.tryParse(parts.last) ?? port;
    }

    try {
      final device = await LanSyncService.instance.fetchDeviceInfo(
        address,
        port: port,
      );
      if (!mounted) {
        return;
      }
      await _showSyncDialog(device);
    } catch (e) {
      _showMessage("连接失败：$e");
    }
  }

  Future<void> _showSyncDialog(LanSyncDevice device) async {
    var follows = true;
    var tags = true;
    var histories = true;
    var config = false;
    final account = BilibiliAccountService.instance;
    final canSyncAccount = account.logined && account.cookie.isNotEmpty;
    var bilibiliAccount = false;
    var overlay = false;
    var syncing = false;
    var pairingCode = "";

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text("同步到 ${device.name}"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: follows,
                      onChanged: syncing
                          ? null
                          : (value) {
                              setDialogState(() {
                                follows = value ?? false;
                              });
                            },
                      title: const Text("关注列表"),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: tags,
                      onChanged: syncing
                          ? null
                          : (value) {
                              setDialogState(() {
                                tags = value ?? false;
                              });
                            },
                      title: const Text("关注标签"),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: histories,
                      onChanged: syncing
                          ? null
                          : (value) {
                              setDialogState(() {
                                histories = value ?? false;
                              });
                            },
                      title: const Text("观看记录"),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: config,
                      onChanged: syncing
                          ? null
                          : (value) {
                              setDialogState(() {
                                config = value ?? false;
                              });
                            },
                      title: const Text("配置"),
                      subtitle: const Text("主题、主页、弹幕、定时关闭和直播间设置；对方需支持完整备份"),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: bilibiliAccount,
                      onChanged: syncing || !canSyncAccount
                          ? null
                          : (value) {
                              setDialogState(() {
                                bilibiliAccount = value ?? false;
                              });
                            },
                      title: const Text("哔哩哔哩账号"),
                      subtitle: Text(
                        canSyncAccount ? "同步登录 Cookie" : "本机未登录哔哩哔哩",
                      ),
                    ),
                    if (bilibiliAccount)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          "Cookie 会发送给目标设备，请确认设备可信。",
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        onChanged: (value) => pairingCode = value,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        decoration: const InputDecoration(
                          labelText: "配对码",
                          hintText: "对方设备上显示的 4 位数字",
                          helperText: "同步配置或账号时需要",
                          border: OutlineInputBorder(),
                          counterText: "",
                        ),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: overlay,
                      onChanged: syncing
                          ? null
                          : (value) {
                              setDialogState(() {
                                overlay = value;
                              });
                            },
                      title: const Text("覆盖对方数据"),
                      subtitle: const Text("关闭时合并，保留更新时间较新的记录"),
                    ),
                    if (syncing)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: LinearProgressIndicator(),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: syncing
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text("取消"),
                ),
                FilledButton(
                  onPressed:
                      syncing ||
                          (!follows &&
                              !tags &&
                              !histories &&
                              !config &&
                              !bilibiliAccount)
                      ? null
                      : () async {
                          final inputCode = pairingCode.trim();
                          if ((config || bilibiliAccount) &&
                              inputCode.isEmpty) {
                            _showMessage("请输入对方设备上的配对码");
                            return;
                          }
                          setDialogState(() {
                            syncing = true;
                          });
                          final package = AppDataPackage.fromLocal(
                            selection: DataSelection(
                              follows: follows,
                              tags: tags,
                              histories: histories,
                              config: config,
                              bilibiliAccount: bilibiliAccount,
                            ),
                          );
                          try {
                            final result = await LanSyncService.instance
                                .sendData(
                                  device,
                                  package,
                                  overlay: overlay,
                                  pairingCode: inputCode,
                                );
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                            final accountText = result.bilibiliAccount
                                ? "，账号已同步"
                                : "";
                            final configText = result.config
                                ? "，配置已同步"
                                : (result.configError != null
                                      ? "；配置未同步，对方可能不支持完整备份"
                                      : "");
                            _showMessage(
                              "同步完成：关注 ${result.follows}，"
                              "标签 ${result.tags}，记录 ${result.histories}"
                              "$accountText$configText",
                            );
                          } catch (e) {
                            if (dialogContext.mounted) {
                              setDialogState(() {
                                syncing = false;
                              });
                            }
                            _showMessage("同步失败：$e");
                          }
                        },
                  child: const Text("开始同步"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    AppToast.show(context, message);
  }

  IconData _deviceIcon(String type) {
    switch (type.toLowerCase()) {
      case "windows":
        return Icons.desktop_windows_outlined;
      case "android":
        return Icons.phone_android_outlined;
      case "ios":
        return Icons.phone_iphone_outlined;
      case "macos":
        return Icons.laptop_mac_outlined;
      case "linux":
        return Icons.computer_outlined;
      default:
        return Icons.devices_outlined;
    }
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
