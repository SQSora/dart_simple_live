import 'package:flutter/material.dart';

/// 设置类页面的 ListView：自动为延伸到 AppBar 下方的身体补顶部内边距。
class FrostedListView extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;

  const FrostedListView({
    required this.children,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    return ListView(
      padding: padding.copyWith(
        top: padding.top + mediaQuery.padding.top,
        bottom: padding.bottom + mediaQuery.padding.bottom,
      ),
      children: children,
    );
  }
}
