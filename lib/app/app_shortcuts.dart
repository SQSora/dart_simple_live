import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:simple_live_app/app/navigation.dart';

/// 全局键盘快捷键。
///
/// 这里显式覆盖 Tab / Shift+Tab，避免输入框的
/// DefaultTextEditingShortcuts 把 Tab 吞掉；Escape 统一返回上一页。
class AppShortcuts extends StatelessWidget {
  const AppShortcuts({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.tab): NextFocusIntent(),
        SingleActivator(LogicalKeyboardKey.tab, shift: true):
            PreviousFocusIntent(),
        SingleActivator(LogicalKeyboardKey.escape): _PopRouteIntent(),
      },
      child: Actions(
        actions: {
          _PopRouteIntent: CallbackAction<_PopRouteIntent>(
            onInvoke: (_) {
              final navigator = appNavigatorKey.currentState;
              if (navigator != null && navigator.canPop()) {
                navigator.maybePop();
              }
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }
}

class _PopRouteIntent extends Intent {
  const _PopRouteIntent();
}
