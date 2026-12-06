import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

/// 小窗的承载方式。
enum LiveMiniWindowMode {
  /// 系统画中画：Android 把 Activity 缩成悬浮窗。
  systemPip,

  /// 桌面置顶迷你窗口：缩小应用窗口并保持置顶。
  desktopWindow,
}

/// 当前平台是否支持桌面置顶迷你窗口。
bool get isDesktopMiniWindowTarget {
  return defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.macOS;
}

/// 当前平台是否支持 Android 系统画中画。
bool get isSystemPipTarget => defaultTargetPlatform == TargetPlatform.android;

/// 是否提供小窗播放能力（iOS 暂不支持）。
bool get supportsLiveMiniWindow =>
    isDesktopMiniWindowTarget || isSystemPipTarget;

/// 小窗播放的平台能力。
///
/// 页面只关心进入 / 退出小窗与播放状态同步，具体形态由平台实现决定：
/// Android 走系统画中画，桌面缩成置顶迷你窗口。
abstract interface class LiveMiniWindowPlatform {
  LiveMiniWindowMode get mode;

  Future<bool> isSupported();

  /// 进入小窗的状态变化（true 表示小窗已显示）。
  Stream<bool> get activeChanges;

  /// 预置“切到后台自动进入小窗”。桌面端只保留手动按钮，传入后忽略。
  Future<void> setAutoEnter({
    required bool enabled,
    required double aspectRatio,
    Rect? sourceRect,
  });

  Future<void> enter({required double aspectRatio, Rect? sourceRect});

  Future<void> exit();

  /// 关闭小窗（桌面端）：最小化并保持小窗布局，等窗口从任务栏恢复时
  /// 再还原窗口尺寸并切回内嵌布局。
  Future<void> close();

  /// 拖动小窗（仅桌面端有实际效果）。
  Future<void> startDragging();

  void dispose();
}

/// 根据当前平台创建小窗实现。
LiveMiniWindowPlatform createLiveMiniWindowPlatform() {
  if (isSystemPipTarget) {
    return SystemLiveMiniWindowPlatform();
  }
  if (isDesktopMiniWindowTarget) {
    return DesktopMiniWindowPlatform();
  }
  return const UnsupportedLiveMiniWindowPlatform();
}

/// Android 系统画中画：通过 `simple_live/mini_window` 通道驱动 MainActivity。
class SystemLiveMiniWindowPlatform implements LiveMiniWindowPlatform {
  static const MethodChannel _channel = MethodChannel(
    "simple_live/mini_window",
  );

  final StreamController<bool> _active = StreamController.broadcast();

  SystemLiveMiniWindowPlatform() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == "activeChanged") {
        final active = call.arguments;
        if (active is bool) {
          _active.add(active);
        }
      }
      return null;
    });
  }

  @override
  LiveMiniWindowMode get mode => LiveMiniWindowMode.systemPip;

  @override
  Stream<bool> get activeChanges => _active.stream;

  @override
  Future<bool> isSupported() async {
    try {
      return await _channel.invokeMethod<bool>("isSupported") ?? false;
    } catch (error) {
      debugPrint("MiniWindow isSupported failed: $error");
      return false;
    }
  }

  @override
  Future<void> setAutoEnter({
    required bool enabled,
    required double aspectRatio,
    Rect? sourceRect,
  }) async {
    try {
      await _channel.invokeMethod<void>("setAutoEnter", {
        "enabled": enabled,
        ..._ratioParams(aspectRatio),
        "sourceRect": _rectToMap(sourceRect),
      });
    } catch (error) {
      debugPrint("MiniWindow setAutoEnter failed: $error");
    }
  }

  @override
  Future<void> enter({required double aspectRatio, Rect? sourceRect}) async {
    try {
      await _channel.invokeMethod<bool>("enter", {
        ..._ratioParams(aspectRatio),
        "sourceRect": _rectToMap(sourceRect),
      });
    } catch (error) {
      debugPrint("MiniWindow enter failed: $error");
    }
  }

  @override
  Future<void> exit() async {
    // Android 无法主动结束系统画中画，只能通知 Dart 侧恢复内嵌布局；
    // 用户关闭小窗后系统会回到后台。
    _active.add(false);
  }

  @override
  Future<void> close() => exit();

  @override
  Future<void> startDragging() async {}

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    _active.close();
  }

  Map<String, double>? _rectToMap(Rect? rect) {
    if (rect == null) {
      return null;
    }
    return {
      "left": rect.left,
      "top": rect.top,
      "right": rect.right,
      "bottom": rect.bottom,
    };
  }

  Map<String, int> _ratioParams(double aspectRatio) {
    return aspectRatio >= 1
        ? {"aspectRatioX": 16, "aspectRatioY": 9}
        : {"aspectRatioX": 9, "aspectRatioY": 16};
  }
}

/// 桌面置顶迷你窗口：缩小的窗口保持置顶，只展示视频与可选弹幕。
class DesktopMiniWindowPlatform
    with WindowListener
    implements LiveMiniWindowPlatform {
  static const Size _landscapeSize = Size(480, 270);
  static const Size _portraitSize = Size(270, 480);

  DesktopMiniWindowPlatform() {
    windowManager.addListener(this);
  }

  final StreamController<bool> _active = StreamController.broadcast();

  bool _entered = false;
  bool _entering = false;
  bool _closePending = false;
  Size? _savedSize;
  Offset? _savedPosition;
  bool? _savedAlwaysOnTop;
  bool? _savedResizable;
  bool _savedMaximized = false;

  @override
  LiveMiniWindowMode get mode => LiveMiniWindowMode.desktopWindow;

  @override
  Stream<bool> get activeChanges => _active.stream;

  @override
  Future<bool> isSupported() async => isDesktopMiniWindowTarget;

  @override
  Future<void> setAutoEnter({
    required bool enabled,
    required double aspectRatio,
    Rect? sourceRect,
  }) async {
    // 桌面端按需求只保留手动小窗。
  }

  @override
  Future<void> enter({required double aspectRatio, Rect? sourceRect}) async {
    // _entering 防止重复进入：连点小窗按钮时第二次会把已经缩小的窗口
    // 当成“原始尺寸”保存下来，退出小窗后就恢复不回去了。
    if (_entered || _entering || _closePending) {
      return;
    }
    _entering = true;
    try {
      // 退出小窗后统一回到直播间页面：如果此刻窗口还在系统全屏，
      // 先退出再保存尺寸，否则存下的是全屏尺寸，还原时窗口大小会异常。
      if (await _safeRead(windowManager.isFullScreen) ?? false) {
        await _safe(() => windowManager.setFullScreen(false));
      }
      _savedSize = await _safeRead(windowManager.getSize);
      _savedPosition = await _safeRead(windowManager.getPosition);
      _savedAlwaysOnTop = await _safeRead(windowManager.isAlwaysOnTop);
      _savedResizable = await _safeRead(windowManager.isResizable);
      _savedMaximized =
          await _safeRead(windowManager.isMaximized) ?? false;
      if (_savedMaximized) {
        await _safe(() => windowManager.unmaximize());
      }

      final size = aspectRatio < 1 ? _portraitSize : _landscapeSize;
      await _safe(
        () => windowManager.setTitleBarStyle(
          TitleBarStyle.hidden,
          windowButtonVisibility: false,
        ),
      );
      await _safe(() => windowManager.setResizable(false));
      await _safe(() => windowManager.setAlwaysOnTop(true));
      await _safe(() => windowManager.setSize(size));
      // 窗口缩到屏幕左上角附近，避免缩在屏幕外。
      await _safe(() => windowManager.setPosition(const Offset(120, 120)));

      _entered = true;
      _emitActive(true);
    } finally {
      _entering = false;
    }
  }

  @override
  Future<void> exit() async {
    if (!_entered) {
      return;
    }
    _closePending = false;
    _entered = false;
    await _restoreWindow();
    _emitActive(false);
  }

  @override
  Future<void> close() async {
    if (!_entered || _closePending) {
      return;
    }
    _closePending = true;
    // 最小化期间不能改窗口尺寸：Windows 不会更新 WINDOWPLACEMENT 的恢复位置，
    // 从任务栏恢复后会回到小窗尺寸。等 onWindowRestore 再还原。
    await _safe(() => windowManager.minimize());
  }

  @override
  void onWindowRestore() {
    if (!_closePending) {
      return;
    }
    _closePending = false;
    _entered = false;
    unawaited(_finishDeferredClose());
  }

  Future<void> _finishDeferredClose() async {
    await _restoreWindow();
    _emitActive(false);
  }

  Future<void> _restoreWindow() async {
    final size = _savedSize;
    final position = _savedPosition;
    final alwaysOnTop = _savedAlwaysOnTop;
    final resizable = _savedResizable;
    if (resizable != null) {
      await _safe(() => windowManager.setResizable(resizable));
    }
    if (size != null) {
      await _safe(() => windowManager.setSize(size));
    }
    if (position != null) {
      await _safe(() => windowManager.setPosition(position));
    }
    await _safe(
      () => windowManager.setTitleBarStyle(
        TitleBarStyle.normal,
        windowButtonVisibility: true,
      ),
    );
    if (alwaysOnTop != null) {
      await _safe(() => windowManager.setAlwaysOnTop(alwaysOnTop));
    }
    if (_savedMaximized) {
      await _safe(() => windowManager.maximize());
    }
    _savedMaximized = false;
    _savedSize = null;
    _savedPosition = null;
    _savedAlwaysOnTop = null;
    _savedResizable = null;
  }

  void _emitActive(bool value) {
    if (!_active.isClosed) {
      _active.add(value);
    }
  }

  @override
  Future<void> startDragging() async {
    await _safe(() => windowManager.startDragging());
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _closePending = false;
    _entering = false;
    if (_entered) {
      _entered = false;
      unawaited(_restoreWindow());
    }
    _active.close();
  }

  Future<void> _safe(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      debugPrint("MiniWindow window action failed: $error");
    }
  }

  /// 读取窗口状态失败时返回 null，调用方按“没有保存值”处理。
  Future<T?> _safeRead<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      debugPrint("MiniWindow window read failed: $error");
      return null;
    }
  }
}

/// 不支持小窗的平台（iOS、Web 等）。
class UnsupportedLiveMiniWindowPlatform implements LiveMiniWindowPlatform {
  const UnsupportedLiveMiniWindowPlatform();

  @override
  LiveMiniWindowMode get mode => LiveMiniWindowMode.systemPip;

  @override
  Stream<bool> get activeChanges => const Stream.empty();

  @override
  Future<bool> isSupported() async => false;

  @override
  Future<void> setAutoEnter({
    required bool enabled,
    required double aspectRatio,
    Rect? sourceRect,
  }) async {}

  @override
  Future<void> enter({required double aspectRatio, Rect? sourceRect}) async {}

  @override
  Future<void> exit() async {}

  @override
  Future<void> close() async {}

  @override
  Future<void> startDragging() async {}

  @override
  void dispose() {}
}
