import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/bilibili_qr_login_page.dart';
import 'package:simple_live_app/services/bilibili_account_api.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

class BilibiliWebLoginPage extends StatefulWidget {
  const BilibiliWebLoginPage({super.key, this.accountService, this.qrApi});

  final BilibiliAccountService? accountService;
  final BilibiliAccountApi? qrApi;

  @override
  State<BilibiliWebLoginPage> createState() => _BilibiliWebLoginPageState();
}

class _BilibiliWebLoginPageState extends State<BilibiliWebLoginPage> {
  static const String _loginUrl = "https://passport.bilibili.com/login";
  static const String _mobileUserAgent =
      "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
      "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 "
      "Mobile/15E148 Safari/604.1 Edg/118.0.0.0";

  late final BilibiliAccountService _accountService;
  bool _finishing = false;
  bool _loginPageLoaded = false;

  @override
  void initState() {
    super.initState();
    _accountService = widget.accountService ?? BilibiliAccountService.instance;
  }

  Future<void> _openQrLogin() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BilibiliQrLoginPage(
          api: widget.qrApi,
          accountService: _accountService,
        ),
      ),
    );
    if (result == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<bool> _finishLogin() async {
    if (_finishing) {
      return false;
    }
    _finishing = true;
    if (mounted) {
      setState(() {});
    }

    try {
      final cookieManager = CookieManager.instance();
      final values = <String, String>{};
      for (final url in const [
        "https://www.bilibili.com",
        "https://m.bilibili.com",
        "https://passport.bilibili.com",
        "https://account.bilibili.com",
      ]) {
        final cookies = await cookieManager.getCookies(url: WebUri(url));
        for (final cookie in cookies) {
          values[cookie.name] = cookie.value;
        }
      }
      final cookie = values.entries
          .map((item) => "${item.key}=${item.value}")
          .join("; ");
      if (cookie.isEmpty) {
        _showMessage("未获取到登录信息，请重试");
        return false;
      }

      await _accountService.setCookie(cookie);
      await _accountService.refreshUserInfo();
      if (!mounted) {
        return false;
      }
      if (!_accountService.logined) {
        _showMessage(_accountService.lastError ?? "登录失败，请重试");
        return false;
      }
      Navigator.of(context).pop(true);
      return true;
    } catch (e) {
      _showMessage("登录失败：$e");
      return false;
    } finally {
      _finishing = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    AppToast.show(context, message);
  }

  bool _isBilibiliHost(Uri? uri) {
    final host = uri?.host ?? "";
    if (host.isEmpty || host == "passport.bilibili.com") {
      return false;
    }
    return host == "bilibili.com" || host.endsWith(".bilibili.com");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: FrostedAppBar(
        appBar: AppBar(
          title: const Text("哔哩哔哩账号登录"),
          actions: [
            TextButton.icon(
              onPressed: _openQrLogin,
              icon: const Icon(Icons.qr_code),
              label: const Text("二维码登录"),
            ),
          ],
        ),
      ),
      body: AppSafeBody(
        child: Stack(
          children: [
            InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(_loginUrl)),
              initialSettings: InAppWebViewSettings(
                userAgent: _mobileUserAgent,
                useShouldOverrideUrlLoading: true,
                javaScriptEnabled: true,
                mediaPlaybackRequiresUserGesture: false,
              ),
              shouldOverrideUrlLoading: (controller, action) async {
                if (!action.isForMainFrame) {
                  return NavigationActionPolicy.ALLOW;
                }
                final uri = action.request.url;
                if (_loginPageLoaded && _isBilibiliHost(uri)) {
                  final success = await _finishLogin();
                  return success
                      ? NavigationActionPolicy.CANCEL
                      : NavigationActionPolicy.ALLOW;
                }
                return NavigationActionPolicy.ALLOW;
              },
              onLoadStart: (controller, uri) {
                if (uri?.host == "passport.bilibili.com") {
                  _loginPageLoaded = true;
                }
              },
              onLoadStop: (controller, uri) async {
                if (uri?.host == "passport.bilibili.com") {
                  _loginPageLoaded = true;
                  return;
                }
                if (_loginPageLoaded && _isBilibiliHost(uri)) {
                  await _finishLogin();
                }
              },
              onReceivedError: (controller, request, error) {
                if (request.isForMainFrame == true) {
                  _showMessage("网页加载失败：${error.description}");
                }
              },
            ),
            if (_finishing)
              const Positioned.fill(
                child: AbsorbPointer(
                  child: ColoredBox(
                    color: Colors.black26,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
