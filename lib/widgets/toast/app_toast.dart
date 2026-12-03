import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 全局轻提示，使用 root Overlay，能覆盖底部面板、对话框和路由切换。
class AppToast {
  AppToast._();

  static OverlayEntry? _currentEntry;

  /// 在屏幕底部居中显示一条轻提示。
  ///
  /// [bottom] 默认避开底部导航栏和直播间控制栏；[overMedia] 用于视频画面上
  /// 的深色气泡。
  static void show(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 2),
    double? bottom,
    bool overMedia = false,
  }) {
    final normalized = message.trim();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (normalized.isEmpty || overlay == null) {
      return;
    }

    dismiss();
    final mediaQuery = MediaQuery.of(context);
    final resolvedBottom =
        bottom ??
        mediaQuery.viewPadding.bottom + mediaQuery.viewInsets.bottom + 80;
    final horizontalPadding =
        math.max(mediaQuery.padding.left, mediaQuery.padding.right) + 16;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) {
        return Positioned(
          left: 0,
          right: 0,
          bottom: resolvedBottom,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: _AppToastView(
              message: normalized,
              duration: duration,
              overMedia: overMedia,
              onDismissed: () {
                if (_currentEntry == entry) {
                  _currentEntry = null;
                }
                if (entry.mounted) {
                  try {
                    entry.remove();
                  } catch (_) {
                    // Overlay 已随页面销毁时无需再移除。
                  }
                }
              },
            ),
          ),
        );
      },
    );
    _currentEntry = entry;
    overlay.insert(entry);
  }

  static void dismiss() {
    final entry = _currentEntry;
    _currentEntry = null;
    if (entry != null && entry.mounted) {
      try {
        entry.remove();
      } catch (_) {
        // Overlay 已随页面销毁时无需再移除。
      }
    }
  }
}

class _AppToastView extends StatefulWidget {
  final String message;
  final Duration duration;
  final bool overMedia;
  final VoidCallback onDismissed;

  const _AppToastView({
    required this.message,
    required this.duration,
    required this.overMedia,
    required this.onDismissed,
  });

  @override
  State<_AppToastView> createState() => _AppToastViewState();
}

class _AppToastViewState extends State<_AppToastView>
    with SingleTickerProviderStateMixin {
  static const Duration _fadeIn = Duration(milliseconds: 180);
  static const Duration _fadeOut = Duration(milliseconds: 220);

  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    final total = _fadeIn + widget.duration + _fadeOut;
    _controller = AnimationController(vsync: this, duration: total);
    _opacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0),
        weight: _fadeIn.inMilliseconds.toDouble(),
      ),
      TweenSequenceItem(
        tween: ConstantTween(1.0),
        weight: widget.duration.inMilliseconds.toDouble(),
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0),
        weight: _fadeOut.inMilliseconds.toDouble(),
      ),
    ]).animate(_controller);
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onDismissed();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final background = widget.overMedia
        ? Colors.black.withValues(alpha: 0.82)
        : colorScheme.inverseSurface;
    final foreground = widget.overMedia
        ? Colors.white
        : colorScheme.onInverseSurface;

    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        child: FadeTransition(
          opacity: _opacity,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Material(
                color: background,
                elevation: 4,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  child: Text(
                    widget.message,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: foreground, fontSize: 14),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
