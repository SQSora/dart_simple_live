import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/bilibili_qr_login_page.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/bilibili_web_login_page.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

enum _BilibiliLoginMethod { web, qr, cookie }

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, this.autoRefresh = true});

  final bool autoRefresh;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  @override
  void initState() {
    super.initState();
    if (widget.autoRefresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        final service = context.read<BilibiliAccountService>();
        if (service.logined) {
          unawaited(service.refreshUserInfo());
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bilibili = context.watch<BilibiliAccountService>();
    final douyin = context.watch<DouyinAccountService>();

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("账号管理")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text(
                "哔哩哔哩账号需要登录才能观看高清晰度的直播。",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              title: const Text("哔哩哔哩"),
              subtitle: Text(_bilibiliSubtitle(bilibili)),
              trailing: bilibili.logined
                  ? const Icon(Icons.logout)
                  : const Icon(Icons.chevron_right),
              onTap: _onBilibiliTap,
            ),
            if (bilibili.refreshing)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: LinearProgressIndicator(),
              ),
            if (bilibili.lastError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  bilibili.lastError!,
                  style: TextStyle(fontSize: 12, color: colorScheme.error),
                ),
              ),
            _divider(context),
            const ListTile(
              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: Text("斗鱼直播"),
              subtitle: Text("无需登录"),
              trailing: Icon(Icons.chevron_right),
              enabled: false,
            ),
            _divider(context),
            const ListTile(
              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: Text("虎牙直播"),
              subtitle: Text("无需登录"),
              trailing: Icon(Icons.chevron_right),
              enabled: false,
            ),
            _divider(context),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              title: const Text("抖音直播"),
              subtitle: Text(
                douyin.hasCookie
                    ? "已自定义（${douyin.cookie.length} 字符）"
                    : "使用默认 ttwid",
              ),
              trailing: douyin.hasCookie
                  ? const Icon(Icons.delete_outline)
                  : const Icon(Icons.chevron_right),
              onTap: _onDouyinTap,
            ),
          ],
        ),
      ),
    );
  }

  String _bilibiliSubtitle(BilibiliAccountService service) {
    if (!service.logined) {
      return "未登录";
    }
    return service.userName.isEmpty ? "已登录" : service.userName;
  }

  Future<void> _onBilibiliTap() async {
    final service = context.read<BilibiliAccountService>();
    if (service.logined) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text("退出登录"),
            content: const Text("确定要退出哔哩哔哩账号吗？"),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text("取消"),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text("退出"),
              ),
            ],
          );
        },
      );
      if (confirm != true || !mounted) {
        return;
      }
      await service.logout();
      _showMessage("已退出哔哩哔哩账号");
      return;
    }

    final method = await _chooseBilibiliLoginMethod();
    if (method == null || !mounted) {
      return;
    }
    switch (method) {
      case _BilibiliLoginMethod.web:
        await _loginWithWebView();
        break;
      case _BilibiliLoginMethod.qr:
        await _loginWithQrCode();
        break;
      case _BilibiliLoginMethod.cookie:
        await _loginWithCookie();
        break;
    }
  }

  Future<_BilibiliLoginMethod?> _chooseBilibiliLoginMethod() {
    final supportsWebLogin = Platform.isAndroid || Platform.isIOS;
    return showAppBottomPanel<_BilibiliLoginMethod>(
      context: context,
      builder: (panelContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "登录哔哩哔哩",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (supportsWebLogin)
              PanelOptionTile(
                icon: Icons.account_circle_outlined,
                title: "Web 登录",
                subtitle: "填写用户名密码登录",
                onTap: () {
                  Navigator.of(panelContext).pop(_BilibiliLoginMethod.web);
                },
              ),
            PanelOptionTile(
              icon: Icons.qr_code,
              title: "扫码登录",
              subtitle: "使用哔哩哔哩 APP 扫描二维码登录",
              onTap: () {
                Navigator.of(panelContext).pop(_BilibiliLoginMethod.qr);
              },
            ),
            PanelOptionTile(
              icon: Icons.edit_outlined,
              title: "Cookie 登录",
              subtitle: "手动输入 Cookie 登录",
              onTap: () {
                Navigator.of(panelContext).pop(_BilibiliLoginMethod.cookie);
              },
            ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }

  Future<void> _loginWithWebView() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const BilibiliWebLoginPage()),
    );
    if (result == true && mounted) {
      _showMessage("哔哩哔哩登录成功");
    }
  }

  Future<void> _loginWithQrCode() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const BilibiliQrLoginPage()),
    );
    if (result == true && mounted) {
      _showMessage("哔哩哔哩登录成功");
    }
  }

  Future<void> _loginWithCookie() async {
    var input = "";
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Cookie 登录"),
          content: TextField(
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            onChanged: (value) => input = value,
            decoration: const InputDecoration(
              hintText: "请粘贴哔哩哔哩 Cookie",
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("取消"),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(input),
              child: const Text("登录"),
            ),
          ],
        );
      },
    );
    if (!mounted || value == null || value.trim().isEmpty) {
      return;
    }

    final service = context.read<BilibiliAccountService>();
    await service.setCookie(value);
    await service.refreshUserInfo();
    if (!mounted) {
      return;
    }
    if (service.logined) {
      _showMessage("哔哩哔哩登录成功");
    } else {
      _showMessage(service.lastError ?? "Cookie 登录失败");
    }
  }

  Future<void> _onDouyinTap() async {
    final service = context.read<DouyinAccountService>();
    if (service.hasCookie) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text("清除配置"),
            content: const Text("确定要清除自定义 ttwid 吗？"),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text("取消"),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text("清除"),
              ),
            ],
          );
        },
      );
      if (confirm != true || !mounted) {
        return;
      }
      await service.clearCookie();
      _showMessage("已清除自定义 ttwid，将使用默认 ttwid");
      return;
    }

    final saved = service.cookie;
    final initial = saved.startsWith("ttwid=") ? saved.substring(6) : saved;
    var text = initial;
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("配置抖音 ttwid"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "默认已内置有效的 ttwid，可观看所有画质。"
                  "如有需要可自定义配置。",
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: initial,
                  minLines: 2,
                  maxLines: 4,
                  onChanged: (value) => text = value,
                  decoration: const InputDecoration(
                    hintText: "请粘贴 ttwid 值或完整 Cookie",
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("取消"),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(text),
              child: const Text("保存"),
            ),
          ],
        );
      },
    );
    if (!mounted || value == null) {
      return;
    }

    final input = value.trim();
    if (input.isEmpty) {
      await service.clearCookie();
      _showMessage("已恢复默认 ttwid");
      return;
    }
    final cookie = input.contains("=") ? input : "ttwid=$input";
    await service.setCookie(cookie);
    _showMessage("ttwid 已保存");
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
