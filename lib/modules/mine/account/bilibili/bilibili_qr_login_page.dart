import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/bilibili_qr_login_view_model.dart';
import 'package:simple_live_app/services/bilibili_account_api.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';

class BilibiliQrLoginPage extends StatefulWidget {
  const BilibiliQrLoginPage({
    super.key,
    this.api,
    this.accountService,
    this.onLoggedIn,
    this.autoPoll = true,
  });

  final BilibiliAccountApi? api;
  final BilibiliAccountService? accountService;
  final VoidCallback? onLoggedIn;
  final bool autoPoll;

  @override
  State<BilibiliQrLoginPage> createState() => _BilibiliQrLoginPageState();
}

class _BilibiliQrLoginPageState extends State<BilibiliQrLoginPage> {
  late final BilibiliQrLoginViewModel _viewModel;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _viewModel = BilibiliQrLoginViewModel(
      api: widget.api,
      accountService: widget.accountService,
      autoPoll: widget.autoPoll,
    )..addListener(_handleStatus);
    _viewModel.load();
  }

  void _handleStatus() {
    if (_finished || _viewModel.status != BilibiliQrLoginStatus.success) {
      return;
    }
    _finished = true;
    widget.onLoggedIn?.call();
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _viewModel
      ..removeListener(_handleStatus)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: FrostedAppBar(appBar: AppBar(title: const Text("哔哩哔哩账号登录"))),
      body: AppSafeBody(
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (context, _) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildContent(context),
                    const SizedBox(height: 24),
                    const Text(
                      "请使用哔哩哔哩手机客户端扫描二维码登录",
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    switch (_viewModel.status) {
      case BilibiliQrLoginStatus.loading:
        return const CircularProgressIndicator();
      case BilibiliQrLoginStatus.success:
        return const CircularProgressIndicator();
      case BilibiliQrLoginStatus.expired:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.qr_code_2, size: 48, color: colorScheme.outline),
            const SizedBox(height: 12),
            const Text("二维码已失效"),
            TextButton(onPressed: _viewModel.load, child: const Text("刷新二维码")),
          ],
        );
      case BilibiliQrLoginStatus.failed:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: colorScheme.error),
            const SizedBox(height: 12),
            Text(
              _viewModel.error?.isNotEmpty == true
                  ? _viewModel.error!
                  : "二维码加载失败",
              textAlign: TextAlign.center,
            ),
            TextButton(onPressed: _viewModel.load, child: const Text("重试")),
          ],
        );
      case BilibiliQrLoginStatus.unscanned:
      case BilibiliQrLoginStatus.scanned:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: QrImageView(
                data: _viewModel.qrUrl,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
            if (_viewModel.status == BilibiliQrLoginStatus.scanned) ...[
              const SizedBox(height: 16),
              Text(
                "已扫描，请在手机上确认登录",
                style: TextStyle(color: colorScheme.primary),
              ),
            ],
          ],
        );
    }
  }
}
