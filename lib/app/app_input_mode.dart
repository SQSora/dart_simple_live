import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum AppInputMode { pointer, keyboard }

/// 记录最近一次输入是键盘 / 遥控器还是鼠标 / 触摸。
class AppInputModeTracker {
  AppInputModeTracker._();

  static final AppInputModeTracker instance = AppInputModeTracker._();

  bool _initialized = false;
  GestureBinding? _pointerBinding;
  FocusManager? _focusManager;
  AppInputMode _mode = AppInputMode.pointer;

  AppInputMode get mode => _mode;
  bool get isKeyboard => _mode == AppInputMode.keyboard;

  void init() {
    if (_initialized) {
      return;
    }
    _initialized = true;
    rebind();
  }

  /// 测试中每轮可能会重建 GestureBinding / FocusManager，需要重新挂载监听。
  void rebind() {
    final binding = GestureBinding.instance;
    final manager = FocusManager.instance;
    if (!identical(_pointerBinding, binding)) {
      _pointerBinding = binding;
      binding.pointerRouter.addGlobalRoute(_handlePointer);
    }
    if (!identical(_focusManager, manager)) {
      _focusManager = manager;
      manager.addEarlyKeyEventHandler(_handleKey);
    }
  }

  void reset() {
    _mode = AppInputMode.pointer;
  }

  void _handlePointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerSignalEvent) {
      _mode = AppInputMode.pointer;
    }
  }

  KeyEventResult _handleKey(KeyEvent event) {
    if (event is KeyDownEvent) {
      _mode = AppInputMode.keyboard;
    }
    return KeyEventResult.ignored;
  }
}
