import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:simple_live_app/services/bilibili_account_api.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';

enum BilibiliQrLoginStatus {
  loading,
  unscanned,
  scanned,
  expired,
  failed,
  success,
}

class BilibiliQrLoginViewModel extends ChangeNotifier {
  BilibiliQrLoginViewModel({
    BilibiliAccountApi? api,
    BilibiliAccountService? accountService,
    this.autoPoll = true,
  }) : _api = api ?? BilibiliHttpAccountApi(),
       _accountService = accountService ?? BilibiliAccountService.instance;

  final BilibiliAccountApi _api;
  final BilibiliAccountService _accountService;
  final bool autoPoll;

  BilibiliQrLoginStatus status = BilibiliQrLoginStatus.loading;
  String qrUrl = "";
  String? error;

  Timer? _timer;
  String _key = "";
  bool _polling = false;
  bool _disposed = false;

  Future<void> load() async {
    _timer?.cancel();
    _key = "";
    qrUrl = "";
    error = null;
    status = BilibiliQrLoginStatus.loading;
    notifyListeners();

    try {
      final qr = await _api.createQrCode();
      if (_disposed) {
        return;
      }
      qrUrl = qr.url;
      _key = qr.key;
      status = BilibiliQrLoginStatus.unscanned;
      notifyListeners();
      if (autoPoll) {
        _startPolling();
        unawaited(poll());
      }
    } catch (e) {
      if (_disposed) {
        return;
      }
      error = e.toString();
      status = BilibiliQrLoginStatus.failed;
      notifyListeners();
    }
  }

  Future<void> poll() async {
    if (_disposed || _polling || _key.isEmpty) {
      return;
    }
    _polling = true;
    try {
      final result = await _api.pollQrCode(_key);
      if (_disposed) {
        return;
      }
      switch (result.status) {
        case BilibiliQrPollStatus.success:
          _timer?.cancel();
          await _accountService.setCookie(result.cookie);
          await _accountService.refreshUserInfo(api: _api);
          if (_disposed) {
            return;
          }
          if (!_accountService.logined) {
            error = _accountService.lastError ?? "登录状态校验失败";
            status = BilibiliQrLoginStatus.failed;
            notifyListeners();
            break;
          }
          status = BilibiliQrLoginStatus.success;
          error = null;
          notifyListeners();
          break;
        case BilibiliQrPollStatus.unscanned:
          status = BilibiliQrLoginStatus.unscanned;
          notifyListeners();
          break;
        case BilibiliQrPollStatus.scanned:
          status = BilibiliQrLoginStatus.scanned;
          notifyListeners();
          break;
        case BilibiliQrPollStatus.expired:
          _timer?.cancel();
          status = BilibiliQrLoginStatus.expired;
          notifyListeners();
          break;
        case BilibiliQrPollStatus.failed:
          _timer?.cancel();
          error = result.message;
          status = BilibiliQrLoginStatus.failed;
          notifyListeners();
          break;
      }
    } catch (e) {
      if (!_disposed) {
        error = e.toString();
        notifyListeners();
      }
    } finally {
      _polling = false;
    }
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(poll());
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
