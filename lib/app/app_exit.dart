import 'dart:io';

import 'package:flutter/services.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:window_manager/window_manager.dart';

/// 退出应用：先暂停写入并落盘，再按平台走正常的关闭流程。
///
/// 不要直接调用 `exit(0)`，否则 Hive 未落盘的关注 / 历史 / 设置写入以及
/// 播放器资源都可能来不及清理。
Future<void> exitApplication() async {
  try {
    await DBService.instance.flush();
  } catch (_) {
    // 落盘失败时仍然继续退出，避免卡在直播间。
  }

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    try {
      await windowManager.close();
    } catch (_) {
      try {
        await windowManager.destroy();
      } catch (_) {
        exit(0);
      }
    }
    return;
  }

  if (Platform.isAndroid) {
    await SystemNavigator.pop();
    return;
  }

  // iOS 上 SystemNavigator.pop 是空操作；本项目以未签名 IPA 分发，
  // 这里在落盘之后结束进程。
  exit(0);
}
