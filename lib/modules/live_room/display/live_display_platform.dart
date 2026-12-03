import 'dart:io';

import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

/// 系统全屏时允许的屏幕方向。
///
/// 只区分直播画面的横竖，具体朝向交给设备重力传感器；Android 使用
/// `SENSOR_*` 模式，因此系统关闭自动旋转后仍会跟随设备翻转。
enum LiveFullscreenOrientation { sensorLandscape, sensorPortrait }

/// 直播间显示模式涉及的平台行为。
///
/// 页面只关心“进入/退出系统全屏”，不直接依赖 window_manager 或
/// SystemChrome；测试可以注入假实现，避免调用原生插件。
abstract interface class LiveDisplayPlatform {
  /// 是否支持窗口全屏。目前仅桌面端支持。
  bool get supportsWindowFullscreen;

  /// 进入系统全屏，并按直播画面横竖约束方向。
  Future<void> enterSystemFullscreen({
    required LiveFullscreenOrientation orientation,
  });

  /// 全屏期间直播画面横竖发生变化时，更新方向约束。
  Future<void> setFullscreenOrientation(LiveFullscreenOrientation orientation);

  Future<void> exitSystemFullscreen();
}

class SystemLiveDisplayPlatform implements LiveDisplayPlatform {
  static const MethodChannel _orientationChannel = MethodChannel(
    "simple_live/display",
  );

  @override
  bool get supportsWindowFullscreen =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  @override
  Future<void> enterSystemFullscreen({
    required LiveFullscreenOrientation orientation,
  }) async {
    if (supportsWindowFullscreen) {
      await windowManager.setFullScreen(true);
      return;
    }
    if (_isMobile) {
      await _setOrientation(orientation);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  @override
  Future<void> setFullscreenOrientation(
    LiveFullscreenOrientation orientation,
  ) async {
    if (supportsWindowFullscreen || !_isMobile) {
      return;
    }
    await _setOrientation(orientation);
  }

  Future<void> _setOrientation(LiveFullscreenOrientation orientation) async {
    if (Platform.isAndroid) {
      final method = switch (orientation) {
        LiveFullscreenOrientation.sensorLandscape => "sensorLandscape",
        LiveFullscreenOrientation.sensorPortrait => "sensorPortrait",
      };
      await _orientationChannel.invokeMethod<void>(method);
      return;
    }

    // iOS 没有 Android SENSOR_* 的等价能力：这里只请求横屏或竖屏方向
    // 集合，是否翻转仍由系统旋转锁决定。后续接原生通道时再细化。
    await SystemChrome.setPreferredOrientations(switch (orientation) {
      LiveFullscreenOrientation.sensorLandscape => const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      LiveFullscreenOrientation.sensorPortrait => const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ],
    });
  }

  @override
  Future<void> exitSystemFullscreen() async {
    if (supportsWindowFullscreen) {
      await windowManager.setFullScreen(false);
      return;
    }
    if (_isMobile) {
      if (Platform.isAndroid) {
        await _orientationChannel.invokeMethod<void>("fullUser");
      } else {
        await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      }
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    }
  }
}
