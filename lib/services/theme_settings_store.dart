import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/app/app_style.dart';

/// 主题色和显示模式的持久化配置。
class ThemeSettingsStore extends ChangeNotifier {
  ThemeSettingsStore._();

  static final ThemeSettingsStore instance = ThemeSettingsStore._();

  static const String seedColorKey = "AppThemeColor";
  static const String themeModeKey = "AppThemeMode";
  static const String frostedBarsKey = "FrostedBars";

  static const List<Color> presets = [
    Color(0xFF3498DB),
    Color(0xFF00BCD4),
    Color(0xFF2ECC71),
    Color(0xFF9C27B0),
    Color(0xFFE91E63),
    Color(0xFFF39C12),
    Color(0xFFE53935),
    Color(0xFF3F51B5),
  ];

  Box? _box;
  Color _seedColor = AppColors.seed;
  ThemeMode _themeMode = ThemeMode.system;
  bool _frostedBars = true;

  Color get seedColor => _seedColor;
  ThemeMode get themeMode => _themeMode;
  bool get frostedBars => _frostedBars;

  Future<void> init(Box box) async {
    _box = box;
    final colorValue = _box?.get(seedColorKey);
    _seedColor = colorValue is num ? Color(colorValue.toInt()) : AppColors.seed;
    final modeValue = _box?.get(themeModeKey);
    _themeMode = modeValue is num
        ? ThemeMode.values[modeValue.toInt().clamp(0, 2)]
        : ThemeMode.system;
    final frostedValue = _box?.get(frostedBarsKey);
    _frostedBars = frostedValue is bool ? frostedValue : true;
    notifyListeners();
  }

  void setSeedColor(Color color) {
    if (_seedColor.toARGB32() == color.toARGB32()) {
      return;
    }
    _seedColor = color;
    _box?.put(seedColorKey, color.toARGB32());
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) {
      return;
    }
    _themeMode = mode;
    _box?.put(themeModeKey, mode.index);
    notifyListeners();
  }

  void setFrostedBars(bool value) {
    if (_frostedBars == value) {
      return;
    }
    _frostedBars = value;
    _box?.put(frostedBarsKey, value);
    notifyListeners();
  }

  Future<void> reset() async {
    _seedColor = AppColors.seed;
    _themeMode = ThemeMode.system;
    _frostedBars = true;
    await _box?.delete(seedColorKey);
    await _box?.delete(themeModeKey);
    await _box?.delete(frostedBarsKey);
    notifyListeners();
  }
}
