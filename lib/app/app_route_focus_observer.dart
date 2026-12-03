import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:simple_live_app/app/app_input_mode.dart';

/// 进入子页面后把焦点放到第一个可聚焦项（通常是 AppBar 返回按钮）。
class AppRouteFocusObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (previousRoute == null || route is! PageRoute) {
      return;
    }
    if (!AppInputModeTracker.instance.isKeyboard) {
      return;
    }

    void focusFirst() {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!route.isCurrent) {
          return;
        }

        // 页面自己有 autofocus 输入框时，不抢它的焦点。
        final primaryFocus = FocusManager.instance.primaryFocus;
        final primaryContext = primaryFocus?.context;
        if (primaryFocus != null &&
            primaryFocus is! FocusScopeNode &&
            primaryContext != null &&
            ModalRoute.of(primaryContext) == route) {
          return;
        }

        final nodes = FocusManager.instance.rootScope.traversalDescendants
            .where((node) {
              if (node is FocusScopeNode) {
                return false;
              }
              final context = node.context;
              return context != null && ModalRoute.of(context) == route;
            })
            .toList();
        if (nodes.isNotEmpty) {
          nodes.first.requestFocus();
        }
      });
    }

    final animation = route.animation;
    if (animation == null || animation.isCompleted) {
      focusFirst();
      return;
    }
    void listener(AnimationStatus status) {
      if (status == AnimationStatus.completed) {
        animation.removeStatusListener(listener);
        focusFirst();
      }
    }

    animation.addStatusListener(listener);
  }
}
