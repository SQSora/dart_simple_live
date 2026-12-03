import 'package:flutter/widgets.dart';

/// 全局导航 key，供全局快捷键在不依赖当前页面 context 的情况下返回。
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: "app-navigator",
);
