import 'package:hive_ce/hive.dart';

class DanmakuSettingsStore {
  DanmakuSettingsStore();

  static final DanmakuSettingsStore instance = DanmakuSettingsStore();

  static const String enabledKey = "DanmuEnable";
  static const String areaKey = "DanmuArea";
  static const String opacityKey = "DanmuOpacity";
  static const String fontSizeKey = "DanmuSize";
  static const String fontWeightKey = "DanmuFontWeight";
  static const String durationKey = "DanmuSpeed";
  static const String topMarginKey = "DanmuTopMargin";
  static const String bottomMarginKey = "DanmuBottomMargin";

  Box? _box;

  bool enabled = true;
  double area = 0.8;
  double opacity = 1.0;
  double fontSize = 16;
  int fontWeight = 4;
  int duration = 10;
  int topMargin = 0;
  int bottomMargin = 0;

  Future<void> init(Box box) async {
    _box = box;
    enabled = _readBool(enabledKey, true);
    area = _readDouble(areaKey, 0.8).clamp(0.1, 1.0).toDouble();
    opacity = _readDouble(opacityKey, 1.0).clamp(0.1, 1.0).toDouble();
    fontSize = _readDouble(fontSizeKey, 16).clamp(8.0, 48.0).toDouble();
    fontWeight = _readInt(fontWeightKey, 4).clamp(1, 9).toInt();
    duration = _readInt(durationKey, 10).clamp(4, 20).toInt();
    topMargin = _readInt(topMarginKey, 0).clamp(0, 48).toInt();
    bottomMargin = _readInt(bottomMarginKey, 0).clamp(0, 48).toInt();
  }

  bool _readBool(String key, bool fallback) {
    final value = _box?.get(key);
    return value is bool ? value : fallback;
  }

  double _readDouble(String key, double fallback) {
    final value = _box?.get(key);
    return value is num ? value.toDouble() : fallback;
  }

  int _readInt(String key, int fallback) {
    final value = _box?.get(key);
    return value is num ? value.toInt() : fallback;
  }

  void setEnabled(bool value) {
    enabled = value;
    _box?.put(enabledKey, value);
  }

  void setArea(double value) {
    area = value;
    _box?.put(areaKey, value);
  }

  void setOpacity(double value) {
    opacity = value;
    _box?.put(opacityKey, value);
  }

  void setFontSize(double value) {
    fontSize = value;
    _box?.put(fontSizeKey, value);
  }

  void setFontWeight(int value) {
    fontWeight = value;
    _box?.put(fontWeightKey, value);
  }

  void setDuration(int value) {
    duration = value;
    _box?.put(durationKey, value.toDouble());
  }

  void setTopMargin(int value) {
    topMargin = value;
    _box?.put(topMarginKey, value.toDouble());
  }

  void setBottomMargin(int value) {
    bottomMargin = value;
    _box?.put(bottomMarginKey, value.toDouble());
  }
}
