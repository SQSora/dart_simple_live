import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

/// 定时关闭的全局设置和直播间默认时长。
class AutoExitSettingsStore extends ChangeNotifier {
  AutoExitSettingsStore._();

  static final AutoExitSettingsStore instance = AutoExitSettingsStore._();

  static const String enabledKey = "AutoExitEnable";
  static const String durationKey = "AutoExitDuration";
  static const String roomDurationKey = "RoomAutoExitDuration";
  static const int defaultMinutes = 60;

  /// 时间选择器只能表达 00:00～23:59，配置/同步值必须限制在这个范围内。
  static const int maxMinutes = 24 * 60 - 1;

  Box? _box;
  bool _enabled = false;
  int _durationMinutes = defaultMinutes;
  int _roomDurationMinutes = defaultMinutes;

  bool get enabled => _enabled;
  int get durationMinutes => _durationMinutes;
  int get roomDurationMinutes => _roomDurationMinutes;

  Future<void> init(Box box) async {
    _box = box;
    final enabled = box.get(enabledKey);
    _enabled = enabled is bool ? enabled : false;
    _durationMinutes = _readMinutes(durationKey);
    _roomDurationMinutes = _readMinutes(roomDurationKey);
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    await _box?.put(enabledKey, value);
    notifyListeners();
  }

  Future<void> setDurationMinutes(int value) async {
    if (value <= 0) {
      return;
    }
    _durationMinutes = value.clamp(1, maxMinutes).toInt();
    await _box?.put(durationKey, _durationMinutes);
    notifyListeners();
  }

  Future<void> setRoomDurationMinutes(int value) async {
    if (value <= 0) {
      return;
    }
    _roomDurationMinutes = value.clamp(1, maxMinutes).toInt();
    await _box?.put(roomDurationKey, _roomDurationMinutes);
    notifyListeners();
  }

  Future<void> reset() async {
    _enabled = false;
    _durationMinutes = defaultMinutes;
    _roomDurationMinutes = defaultMinutes;
    await _box?.delete(enabledKey);
    await _box?.delete(durationKey);
    await _box?.delete(roomDurationKey);
    notifyListeners();
  }

  int _readMinutes(String key) {
    final value = _box?.get(key);
    final minutes = value is num ? value.toInt() : defaultMinutes;
    if (minutes <= 0) {
      return defaultMinutes;
    }
    return minutes.clamp(1, maxMinutes).toInt();
  }
}
