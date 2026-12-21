import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 全局键盘 / 遥控器焦点框。
///
/// 监听当前焦点节点，在顶层绘制一个圆角描边，避免每个可点击组件各自实现
/// 一套焦点样式。鼠标、触摸操作时不显示，只有键盘或遥控器操作时才出现。
class AppFocusIndicator extends StatefulWidget {
  const AppFocusIndicator({required this.child, super.key});

  final Widget child;

  @override
  State<AppFocusIndicator> createState() => _AppFocusIndicatorState();
}

class _AppFocusIndicatorState extends State<AppFocusIndicator>
    with WidgetsBindingObserver {
  final ValueNotifier<_FocusRing?> _ring = ValueNotifier<_FocusRing?>(null);
  bool _updateScheduled = false;
  bool _revealingFocus = false;
  Timer? _scrollHideTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_handleFocusChange);
    FocusManager.instance.addHighlightModeListener(_handleHighlightModeChange);
    _scheduleUpdate();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_handleFocusChange);
    FocusManager.instance.removeHighlightModeListener(
      _handleHighlightModeChange,
    );
    WidgetsBinding.instance.removeObserver(this);
    _scrollHideTimer?.cancel();
    _ring.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    _scrollHideTimer?.cancel();
    _scheduleUpdate();
    final node = FocusManager.instance.primaryFocus;
    if (node != null && node is! FocusScopeNode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !node.hasPrimaryFocus) {
          return;
        }
        _revealFocusNode(node);
      });
    }
  }

  void _handleHighlightModeChange(FocusHighlightMode mode) {
    _scrollHideTimer?.cancel();
    _scheduleUpdate();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (_revealingFocus) {
      _scheduleUpdate();
      return false;
    }
    // 滚动时焦点框跟着列表移动会显得像在乱跑，先隐藏，停止滚动后再显示。
    _scrollHideTimer?.cancel();
    if (_ring.value != null) {
      _ring.value = null;
    }
    _scrollHideTimer = Timer(const Duration(milliseconds: 120), () {
      if (mounted) {
        _updateRing();
      }
    });
    return false;
  }

  @override
  void didChangeMetrics() {
    _scheduleUpdate();
  }

  void _scheduleUpdate() {
    if (_updateScheduled) {
      return;
    }
    _updateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateScheduled = false;
      if (!mounted) {
        return;
      }
      _updateRing();
    });
  }

  void _updateRing() {
    final manager = FocusManager.instance;
    final node = manager.primaryFocus;

    // FocusScope 通常覆盖整个页面，不能把整页框起来。
    if (node == null || node is FocusScopeNode) {
      _ring.value = null;
      return;
    }

    // 鼠标、触摸操作时不显示焦点框。
    if (manager.highlightMode == FocusHighlightMode.touch) {
      _ring.value = null;
      return;
    }

    final nodeContext = node.context;
    if (nodeContext == null) {
      _ring.value = null;
      return;
    }

    // 输入框自身有光标和输入状态，不额外画框。
    if (nodeContext.findAncestorWidgetOfExactType<EditableText>() != null) {
      _ring.value = null;
      return;
    }

    final renderObject = nodeContext.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      _ring.value = null;
      return;
    }

    final topLeft = renderObject.localToGlobal(Offset.zero);
    final bottomRight = renderObject.localToGlobal(
      renderObject.size.bottomRight(Offset.zero),
    );
    final rect = Rect.fromPoints(topLeft, bottomRight);
    if (rect.isEmpty) {
      _ring.value = null;
      return;
    }

    final screen = MediaQuery.sizeOf(context);
    if (screen.width <= 0 || screen.height <= 0) {
      _ring.value = null;
      return;
    }

    // 整页大小的节点（例如路由自身的 Focus）不画框。
    if (rect.width >= screen.width * 0.92 &&
        rect.height >= screen.height * 0.92) {
      _ring.value = null;
      return;
    }

    // 焦点项被 AppBar / 筛选栏 / 底栏挡住一部分时，不画一个半截的框。
    if (!_isFocusVisible(nodeContext)) {
      _ring.value = null;
      return;
    }

    final isNavigationBarDestination =
        nodeContext.findAncestorWidgetOfExactType<NavigationBar>() != null;
    final isNavigationRailDestination =
        nodeContext.findAncestorWidgetOfExactType<NavigationRail>() != null;

    Rect ringRect;
    BorderRadius borderRadius;

    if (isNavigationRailDestination) {
      // 侧栏的选中指示器贴在 item 顶部，直接框整个 item 会切到胶囊指示器。
      // 侧栏改为围着指示器画框，仍然跟随它自己的圆角。
      final indicatorRect = _findNavigationIndicatorRect(nodeContext);
      if (indicatorRect == null) {
        _ring.value = null;
        return;
      }
      ringRect = indicatorRect.inflate(2);
      borderRadius = BorderRadius.circular(indicatorRect.height / 2);
    } else {
      final inset = isNavigationBarDestination ? 6.0 : 1.5;
      ringRect = rect.deflate(inset);
      borderRadius = _resolveBorderRadius(nodeContext, rect.size);
    }

    if (ringRect.width <= 0 || ringRect.height <= 0) {
      _ring.value = null;
      return;
    }

    _ring.value = _FocusRing(rect: ringRect, borderRadius: borderRadius);
  }

  Rect? _findNavigationIndicatorRect(BuildContext context) {
    Rect? result;
    void visit(Element element) {
      if (result != null) {
        return;
      }
      if (element.widget is NavigationIndicator) {
        final renderObject = element.findRenderObject();
        if (renderObject is RenderBox &&
            renderObject.attached &&
            renderObject.hasSize) {
          final topLeft = renderObject.localToGlobal(Offset.zero);
          final bottomRight = renderObject.localToGlobal(
            renderObject.size.bottomRight(Offset.zero),
          );
          result = Rect.fromPoints(topLeft, bottomRight);
        }
        return;
      }
      element.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    return result;
  }

  /// 尽量沿用被聚焦控件自己的圆角；找不到时按直角处理，避免给方形控件
  /// 套一个不相称的圆角框。
  BorderRadius _resolveBorderRadius(BuildContext context, Size size) {
    if (_findAncestorContext<NavigationBar>(context) != null ||
        _findAncestorContext<NavigationRail>(context) != null) {
      return BorderRadius.zero;
    }

    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;

    final inkWellContext = _findAncestorContext<InkWell>(context);
    if (inkWellContext != null) {
      final inkWell = inkWellContext.widget as InkWell;
      final radius =
          inkWell.borderRadius?.resolve(direction) ??
          _borderRadiusFromShape(inkWell.customBorder, size, direction);
      if (radius != null) {
        return radius;
      }
    }

    final materialContext = _findAncestorContext<Material>(context);
    if (materialContext != null && _hasSameSize(materialContext, size)) {
      final material = materialContext.widget as Material;
      final radius =
          material.borderRadius?.resolve(direction) ??
          _borderRadiusFromShape(material.shape, size, direction);
      if (radius != null) {
        return radius;
      }
    }

    final cardContext = _findAncestorContext<Card>(context);
    if (cardContext != null && _hasSameSize(cardContext, size)) {
      final card = cardContext.widget as Card;
      final radius = _borderRadiusFromShape(
        card.shape ?? Theme.of(context).cardTheme.shape,
        size,
        direction,
      );
      if (radius != null) {
        return radius;
      }
    }

    return BorderRadius.zero;
  }

  BorderRadius? _borderRadiusFromShape(
    ShapeBorder? shape,
    Size size,
    TextDirection direction,
  ) {
    if (shape is RoundedRectangleBorder) {
      return shape.borderRadius.resolve(direction);
    }
    if (shape is StadiumBorder || shape is CircleBorder) {
      return BorderRadius.circular(size.shortestSide / 2);
    }
    return null;
  }

  BuildContext? _findAncestorContext<T extends Widget>(BuildContext context) {
    BuildContext? result;
    context.visitAncestorElements((element) {
      if (element.widget is T) {
        result = element;
        return false;
      }
      return true;
    });
    return result;
  }

  bool _hasSameSize(BuildContext context, Size size) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return false;
    }
    return (renderObject.size.width - size.width).abs() <= 4 &&
        (renderObject.size.height - size.height).abs() <= 4;
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _handleScrollNotification,
          child: widget.child,
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder<_FocusRing?>(
              valueListenable: _ring,
              builder: (context, ring, child) {
                if (ring == null) {
                  return const SizedBox.shrink();
                }
                return Stack(
                  children: [
                    Positioned(
                      left: ring.rect.left,
                      top: ring.rect.top,
                      width: ring.rect.width,
                      height: ring.rect.height,
                      child: DecoratedBox(
                        key: const Key("app_focus_ring"),
                        decoration: BoxDecoration(
                          border: Border.all(color: color, width: 2),
                          borderRadius: ring.borderRadius,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  void _revealFocusNode(FocusNode node) {
    final context = node.context;
    if (context == null || !context.mounted) {
      return;
    }
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) {
      return;
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return;
    }
    final viewport = RenderAbstractViewport.maybeOf(renderObject);
    if (viewport == null) {
      return;
    }
    final position = scrollable.position;
    if (!position.hasPixels || !position.hasViewportDimension) {
      return;
    }
    if (!_isVertical(position)) {
      return;
    }

    final start = viewport.getOffsetToReveal(renderObject, 0.0).offset;
    final padding = _focusScrollPadding(context);

    // getOffsetToReveal 会扣除固定在顶部的 sliver，适合判断顶部遮挡；
    // 底部则直接取当前布局中的真实位置，避免底部导航栏遮挡最后一行。
    final itemTop = start - position.pixels;
    final actualTop = _offsetInViewport(renderObject, viewport)?.dy;
    final itemBottom = actualTop == null
        ? position.viewportDimension +
              (viewport.getOffsetToReveal(renderObject, 1.0).offset -
                  position.pixels)
        : actualTop + renderObject.size.height;
    double? target;
    if (itemTop < padding.top) {
      target = start - padding.top;
    } else if (itemBottom > position.viewportDimension - padding.bottom) {
      target = position.pixels + itemBottom -
          (position.viewportDimension - padding.bottom);
    }
    if (target == null || !target.isFinite) {
      return;
    }

    _revealingFocus = true;
    position.jumpTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
    _revealingFocus = false;
  }

  Offset? _offsetInViewport(
    RenderBox renderObject,
    RenderAbstractViewport viewport,
  ) {
    if (viewport is! RenderBox) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero, ancestor: viewport);
  }

  bool _isFocusVisible(BuildContext context) {
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) {
      return true;
    }
    final position = scrollable.position;
    if (!position.hasPixels || !position.hasViewportDimension) {
      return true;
    }
    if (!_isVertical(position)) {
      return true;
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return true;
    }
    final viewport = RenderAbstractViewport.maybeOf(renderObject);
    if (viewport == null) {
      return true;
    }

    final start = viewport.getOffsetToReveal(renderObject, 0.0).offset;
    final padding = _focusScrollPadding(context);
    final itemTop = start - position.pixels;
    final actualTop = _offsetInViewport(renderObject, viewport)?.dy;
    final itemBottom = actualTop == null
        ? position.viewportDimension +
              (viewport.getOffsetToReveal(renderObject, 1.0).offset -
                  position.pixels)
        : actualTop + renderObject.size.height;
    return itemTop >= padding.top - 0.5 &&
        itemBottom <= position.viewportDimension - padding.bottom + 0.5;
  }

  bool _isVertical(ScrollPosition position) {
    return position.axisDirection == AxisDirection.down ||
        position.axisDirection == AxisDirection.up;
  }

  EdgeInsets _focusScrollPadding(BuildContext context) {
    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final boxScrollView = context
        .findAncestorWidgetOfExactType<BoxScrollView>();
    final scrollPadding = boxScrollView?.padding?.resolve(direction);
    if (scrollPadding != null) {
      return scrollPadding;
    }
    final mediaQuery = MediaQuery.maybeOf(context);
    return EdgeInsets.only(
      top: mediaQuery?.padding.top ?? 0,
      bottom: mediaQuery?.padding.bottom ?? 0,
    );
  }
}

class _FocusRing {
  const _FocusRing({required this.rect, required this.borderRadius});

  final Rect rect;
  final BorderRadius borderRadius;

  @override
  bool operator ==(Object other) {
    return other is _FocusRing &&
        other.rect == rect &&
        other.borderRadius == borderRadius;
  }

  @override
  int get hashCode => Object.hash(rect, borderRadius);
}
