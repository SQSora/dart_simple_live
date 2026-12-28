import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

/// 检查更新相关的持久化配置。
class UpdateSettingsStore extends ChangeNotifier {
  UpdateSettingsStore._();

  static final UpdateSettingsStore instance = UpdateSettingsStore._();

  static const String autoCheckKey = "AppAutoCheckUpdate";

  Box? _box;
  bool _autoCheck = true;

  bool get autoCheck => _autoCheck;

  Future<void> init(Box box) async {
    _box = box;
    final value = box.get(autoCheckKey);
    _autoCheck = value is bool ? value : true;
    notifyListeners();
  }

  void setAutoCheck(bool value) {
    if (_autoCheck == value) {
      return;
    }
    _autoCheck = value;
    unawaited(_box?.put(autoCheckKey, value));
    notifyListeners();
  }

  Future<void> reset() async {
    _autoCheck = true;
    await _box?.delete(autoCheckKey);
    notifyListeners();
  }
}
