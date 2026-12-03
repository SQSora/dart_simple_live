import 'package:flutter/foundation.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';

/// 播放器手势涉及的系统亮度与系统音量。
///
/// 页面只依赖这个接口，widget 测试可以注入假实现，不直接调用原生插件。
abstract interface class LiveGesturePlatform {
  /// 亮度和音量滑动只在移动端启用，桌面端不挂载对应手势。
  bool get supportsVolumeBrightness;

  Future<double> getBrightness();

  Future<void> setBrightness(double value);

  Future<void> resetBrightness();

  Future<double> getVolume();

  Future<void> setVolume(double value);
}

class SystemLiveGesturePlatform implements LiveGesturePlatform {
  SystemLiveGesturePlatform() {
    VolumeController.instance.showSystemUI = false;
  }

  @override
  bool get supportsVolumeBrightness =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<double> getBrightness() => ScreenBrightness.instance.application;

  @override
  Future<void> setBrightness(double value) {
    return ScreenBrightness.instance.setApplicationScreenBrightness(
      value.clamp(0.0, 1.0),
    );
  }

  @override
  Future<void> resetBrightness() {
    return ScreenBrightness.instance.resetApplicationScreenBrightness();
  }

  @override
  Future<double> getVolume() => VolumeController.instance.getVolume();

  @override
  Future<void> setVolume(double value) {
    return VolumeController.instance.setVolume(value.clamp(0.0, 1.0));
  }
}
