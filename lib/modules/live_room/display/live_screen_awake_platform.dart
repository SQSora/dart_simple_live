import 'package:wakelock_plus/wakelock_plus.dart';

/// 直播间屏幕常亮的平台行为。
///
/// 前台播放（内嵌、窗口全屏或系统全屏）且真正播放时启用；
/// 测试可以注入假实现，避免调用原生插件。
abstract interface class LiveScreenAwakePlatform {
  Future<void> enable();

  Future<void> disable();
}

class SystemLiveScreenAwakePlatform implements LiveScreenAwakePlatform {
  @override
  Future<void> enable() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {
      // 无前台 Activity、桌面 portal 不可用或测试环境缺插件时忽略。
    }
  }

  @override
  Future<void> disable() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {
      // 释放失败不影响退出流程。
    }
  }
}
