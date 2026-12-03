import 'package:flutter/material.dart';

/// 页面主体的安全区。
///
/// 顶部由 AppBar 处理；[bottomSafe] 默认开启，适用于没有底部导航栏的
/// 推入页面。位于 [IndexedPage] 底部导航之上的页面应关闭它，避免重复留白。
class AppSafeBody extends StatelessWidget {
  const AppSafeBody({required this.child, this.bottomSafe = true, super.key});

  final Widget child;
  final bool bottomSafe;

  @override
  Widget build(BuildContext context) {
    return SafeArea(top: false, bottom: bottomSafe, child: child);
  }
}
