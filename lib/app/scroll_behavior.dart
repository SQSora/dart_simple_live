import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// 桌面端默认不允许鼠标拖动滚动，开启后下拉刷新在桌面也能触发。
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}
