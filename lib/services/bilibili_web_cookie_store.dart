import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// 清理 WebView 中保存的 B 站登录 Cookie。
///
/// WebView 登录与账号服务使用两套 Cookie 存储；退出账号时要一起清理，
/// 否则下次打开登录页可能被旧 Cookie 自动登录。
class BilibiliWebCookieStore {
  static Future<void> clear() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    try {
      await CookieManager.instance().deleteAllCookies();
    } catch (_) {
      // WebView 尚未初始化时清理失败不影响账号退出。
    }
  }
}
