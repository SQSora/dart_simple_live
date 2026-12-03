import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 磨砂条：半透明渐变、细边界和可选的背景模糊。
///
/// [top] 为 true 时用于顶栏，高光在上、透明感向下增强；
/// 为 false 时用于底栏，透明感向上增强。
/// [blur] 大于 0 时会对背后的实际内容做实时模糊。
class FrostedBar extends StatelessWidget {
  final Widget child;
  final bool top;
  final bool showShadow;
  final bool showBorder;
  final bool enabled;
  final bool flat;
  final double blur;

  const FrostedBar({
    required this.child,
    this.top = false,
    this.showShadow = false,
    this.showBorder = true,
    this.enabled = true,
    this.flat = false,
    this.blur = 0,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    if (!enabled) {
      return ColoredBox(color: colorScheme.surface, child: child);
    }
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.7 : 0.55,
    );
    final topColor = colorScheme.surface.withValues(alpha: 0.95);
    final bottomColor = colorScheme.surfaceContainerHigh.withValues(
      alpha: 0.72,
    );
    final decoration = BoxDecoration(
      color: flat ? colorScheme.surface.withValues(alpha: 0.88) : null,
      gradient: flat
          ? null
          : LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: top ? [topColor, bottomColor] : [bottomColor, topColor],
            ),
      border: showBorder
          ? Border(
              bottom: top ? BorderSide(color: borderColor) : BorderSide.none,
              top: top ? BorderSide.none : BorderSide(color: borderColor),
            )
          : null,
    );

    Widget content = DecoratedBox(decoration: decoration, child: child);
    if (blur > 0) {
      content = ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: content,
        ),
      );
    }
    if (showShadow) {
      return DecoratedBox(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: content,
      );
    }
    return content;
  }
}
