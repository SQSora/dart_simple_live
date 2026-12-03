import 'package:flutter/foundation.dart';

/// 弹幕设置视图需要读写的一组配置。
abstract class DanmakuSettingsTarget implements Listenable {
  bool get danmakuEnabled;
  double get danmakuArea;
  double get danmakuOpacity;
  double get danmakuFontSize;
  int get danmakuFontWeight;
  int get danmakuDuration;
  int get danmakuTopMargin;
  int get danmakuBottomMargin;

  void toggleDanmaku();
  void setDanmakuArea(double value);
  void setDanmakuOpacity(double value);
  void setDanmakuFontSize(double value);
  void setDanmakuFontWeight(int value);
  void setDanmakuDuration(int value);
  void setDanmakuTopMargin(int value);
  void setDanmakuBottomMargin(int value);
}
