import 'package:hive_ce/hive.dart';

class DanmakuSettingsStore {
  DanmakuSettingsStore();

  static final DanmakuSettingsStore instance = DanmakuSettingsStore();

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
    enabled = _readBool("DanmuEnable", true);
    area = _readDouble("DanmuArea", 0.8).clamp(0.1, 1.0).toDouble();
    opacity = _readDouble("DanmuOpacity", 1.0).clamp(0.1, 1.0).toDouble();
    fontSize = _readDouble("DanmuSize", 16).clamp(8.0, 48.0).toDouble();
    fontWeight = _readInt("DanmuFontWeight", 4).clamp(1, 9).toInt();
    duration = _readInt("DanmuSpeed", 10).clamp(4, 20).toInt();
    topMargin = _readInt("DanmuTopMargin", 0).clamp(0, 48).toInt();
    bottomMargin = _readInt("DanmuBottomMargin", 0).clamp(0, 48).toInt();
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
    _box?.put("DanmuEnable", value);
  }

  void setArea(double value) {
    area = value;
    _box?.put("DanmuArea", value);
  }

  void setOpacity(double value) {
    opacity = value;
    _box?.put("DanmuOpacity", value);
  }

  void setFontSize(double value) {
    fontSize = value;
    _box?.put("DanmuSize", value);
  }

  void setFontWeight(int value) {
    fontWeight = value;
    _box?.put("DanmuFontWeight", value);
  }

  void setDuration(int value) {
    duration = value;
    _box?.put("DanmuSpeed", value.toDouble());
  }

  void setTopMargin(int value) {
    topMargin = value;
    _box?.put("DanmuTopMargin", value.toDouble());
  }

  void setBottomMargin(int value) {
    bottomMargin = value;
    _box?.put("DanmuBottomMargin", value.toDouble());
  }
}
