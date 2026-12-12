import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:hive_ce/hive.dart';

/// 直播间播放器、清晰度、聊天区和关键词屏蔽配置。
class LiveRoomSettingsStore extends ChangeNotifier {
  LiveRoomSettingsStore._();

  static final LiveRoomSettingsStore instance = LiveRoomSettingsStore._();

  static const String hardwareDecodeKey = "LiveRoomHardwareDecode";
  static const String compatibilityModeKey = "LiveRoomCompatibilityMode";
  static const String backgroundPlaybackKey = "LiveRoomBackgroundPlayback";
  static const String pipOnBackgroundKey = "LiveRoomPipOnBackground";
  static const String pipShowDanmakuKey = "LiveRoomPipShowDanmaku";
  static const String forceHttpsKey = "LiveRoomForceHttps";
  static const String scaleModeKey = "LiveRoomScaleMode";
  static const String autoFullScreenKey = "LiveRoomAutoFullScreen";
  static const String qualityLevelKey = "LiveRoomQualityLevel";
  static const String qualityLevelCellularKey = "LiveRoomQualityLevelCellular";
  static const String chatTextSizeKey = "LiveRoomChatTextSize";
  static const String chatTextGapKey = "LiveRoomChatTextGap";
  static const String chatBubbleStyleKey = "LiveRoomChatBubbleStyle";
  static const String shieldKeywordsKey = "LiveRoomShieldKeywords";

  /// 直播间横屏右侧栏宽度，由页面在拖动分隔条时写入。
  static const String sidePanelWidthKey = "LiveRoomSidePanelWidth";

  Box? _box;

  bool _hardwareDecode = true;
  bool _compatibilityMode = false;
  bool _backgroundPlayback = true;
  bool _pipOnBackground = false;
  bool _pipShowDanmaku = true;
  bool _forceHttps = false;
  int _scaleMode = 0;
  bool _autoFullScreen = false;
  int _qualityLevel = 1;
  int _qualityLevelCellular = 1;
  double _chatTextSize = 14;
  double _chatTextGap = 4;
  bool _chatBubbleStyle = true;
  List<String> _shieldKeywords = const [];
  List<Pattern> _shieldRules = const [];

  bool get hardwareDecode => _hardwareDecode;
  bool get compatibilityMode => _compatibilityMode;
  bool get backgroundPlayback => _backgroundPlayback;
  bool get pipOnBackground => _pipOnBackground;
  bool get pipShowDanmaku => _pipShowDanmaku;
  bool get forceHttps => _forceHttps;
  int get scaleMode => _scaleMode;
  bool get autoFullScreen => _autoFullScreen;
  int get qualityLevel => _qualityLevel;
  int get qualityLevelCellular => _qualityLevelCellular;
  double get chatTextSize => _chatTextSize;
  double get chatTextGap => _chatTextGap;
  bool get chatBubbleStyle => _chatBubbleStyle;
  List<String> get shieldKeywords => List.unmodifiable(_shieldKeywords);

  BoxFit get videoFit {
    return switch (_scaleMode) {
      1 => BoxFit.fill,
      2 => BoxFit.cover,
      _ => BoxFit.contain,
    };
  }

  double? get videoAspectRatio {
    return switch (_scaleMode) {
      3 => 16 / 9,
      4 => 4 / 3,
      _ => null,
    };
  }

  Future<void> init(Box box) async {
    _box = box;
    _hardwareDecode = _readBool(hardwareDecodeKey, true);
    _compatibilityMode = _readBool(compatibilityModeKey, false);
    _backgroundPlayback = _readBool(backgroundPlaybackKey, true);
    _pipOnBackground = _readBool(pipOnBackgroundKey, false);
    _pipShowDanmaku = _readBool(pipShowDanmakuKey, true);
    _forceHttps = _readBool(forceHttpsKey, false);
    _scaleMode = _readInt(scaleModeKey, 0).clamp(0, 4);
    _autoFullScreen = _readBool(autoFullScreenKey, false);
    _qualityLevel = _readInt(qualityLevelKey, 1).clamp(0, 2);
    _qualityLevelCellular = _readInt(qualityLevelCellularKey, 1).clamp(0, 2);
    _chatTextSize = _readDouble(chatTextSizeKey, 14).clamp(8, 36).toDouble();
    _chatTextGap = _readDouble(chatTextGapKey, 4).clamp(0, 12).toDouble();
    _chatBubbleStyle = _readBool(chatBubbleStyleKey, true);
    _shieldKeywords = _readStringList(shieldKeywordsKey);
    _rebuildShieldRules();
    notifyListeners();
  }

  Future<void> reset() async {
    _hardwareDecode = true;
    _compatibilityMode = false;
    _backgroundPlayback = true;
    _pipOnBackground = false;
    _pipShowDanmaku = true;
    _forceHttps = false;
    _scaleMode = 0;
    _autoFullScreen = false;
    _qualityLevel = 1;
    _qualityLevelCellular = 1;
    _chatTextSize = 14;
    _chatTextGap = 4;
    _chatBubbleStyle = true;
    _shieldKeywords = const [];
    _shieldRules = const [];
    await _deleteAll();
    notifyListeners();
  }

  void setHardwareDecode(bool value) {
    if (_hardwareDecode == value) {
      return;
    }
    _hardwareDecode = value;
    _put(hardwareDecodeKey, value);
    notifyListeners();
  }

  void setCompatibilityMode(bool value) {
    if (_compatibilityMode == value) {
      return;
    }
    _compatibilityMode = value;
    _put(compatibilityModeKey, value);
    notifyListeners();
  }

  void setBackgroundPlayback(bool value) {
    if (_backgroundPlayback == value) {
      return;
    }
    _backgroundPlayback = value;
    _put(backgroundPlaybackKey, value);
    notifyListeners();
  }

  void setPipOnBackground(bool value) {
    if (_pipOnBackground == value) {
      return;
    }
    _pipOnBackground = value;
    _put(pipOnBackgroundKey, value);
    notifyListeners();
  }

  void setPipShowDanmaku(bool value) {
    if (_pipShowDanmaku == value) {
      return;
    }
    _pipShowDanmaku = value;
    _put(pipShowDanmakuKey, value);
    notifyListeners();
  }

  void setForceHttps(bool value) {
    if (_forceHttps == value) {
      return;
    }
    _forceHttps = value;
    _put(forceHttpsKey, value);
    notifyListeners();
  }

  void setScaleMode(int value) {
    final next = value.clamp(0, 4);
    if (_scaleMode == next) {
      return;
    }
    _scaleMode = next;
    _put(scaleModeKey, next);
    notifyListeners();
  }

  void setAutoFullScreen(bool value) {
    if (_autoFullScreen == value) {
      return;
    }
    _autoFullScreen = value;
    _put(autoFullScreenKey, value);
    notifyListeners();
  }

  void setQualityLevel(int value) {
    final next = value.clamp(0, 2);
    if (_qualityLevel == next) {
      return;
    }
    _qualityLevel = next;
    _put(qualityLevelKey, next);
    notifyListeners();
  }

  void setQualityLevelCellular(int value) {
    final next = value.clamp(0, 2);
    if (_qualityLevelCellular == next) {
      return;
    }
    _qualityLevelCellular = next;
    _put(qualityLevelCellularKey, next);
    notifyListeners();
  }

  void setChatTextSize(double value) {
    final next = value.clamp(8, 36).toDouble();
    if (_chatTextSize == next) {
      return;
    }
    _chatTextSize = next;
    _put(chatTextSizeKey, next);
    notifyListeners();
  }

  void setChatTextGap(double value) {
    final next = value.clamp(0, 12).toDouble();
    if (_chatTextGap == next) {
      return;
    }
    _chatTextGap = next;
    _put(chatTextGapKey, next);
    notifyListeners();
  }

  void setChatBubbleStyle(bool value) {
    if (_chatBubbleStyle == value) {
      return;
    }
    _chatBubbleStyle = value;
    _put(chatBubbleStyleKey, value);
    notifyListeners();
  }

  /// 添加关键词或 `/正则/`。格式错误时不写入并返回 false。
  bool addShieldKeyword(String keyword) {
    final value = keyword.trim();
    if (value.isEmpty || _shieldKeywords.contains(value)) {
      return false;
    }
    if (_isRegex(value) && !_isValidRegex(value)) {
      return false;
    }
    _shieldKeywords = [..._shieldKeywords, value];
    _rebuildShieldRules();
    _put(shieldKeywordsKey, _shieldKeywords);
    notifyListeners();
    return true;
  }

  void removeShieldKeyword(String keyword) {
    if (!_shieldKeywords.contains(keyword)) {
      return;
    }
    _shieldKeywords = _shieldKeywords
        .where((item) => item != keyword)
        .toList(growable: false);
    _rebuildShieldRules();
    _put(shieldKeywordsKey, _shieldKeywords);
    notifyListeners();
  }

  void clearShieldKeywords() {
    if (_shieldKeywords.isEmpty) {
      return;
    }
    _shieldKeywords = const [];
    _shieldRules = const [];
    _put(shieldKeywordsKey, _shieldKeywords);
    notifyListeners();
  }

  bool shouldShield(String text) {
    for (final rule in _shieldRules) {
      if (text.contains(rule)) {
        return true;
      }
    }
    return false;
  }

  /// 当前网络对应的默认清晰度等级：0 最低，1 中等，2 最高。
  Future<int> effectiveQualityLevel() async {
    if (!(Platform.isAndroid || Platform.isIOS)) {
      return _qualityLevel;
    }
    try {
      final results = await Connectivity().checkConnectivity();
      final hasWifi =
          results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
      final hasMobile = results.contains(ConnectivityResult.mobile);
      if (hasMobile && !hasWifi) {
        return _qualityLevelCellular;
      }
    } catch (_) {
      // 插件不可用时按默认清晰度处理。
    }
    return _qualityLevel;
  }

  /// 把清晰度等级换算成清晰度列表下标；列表按高到低排列。
  static int qualityIndexForLength(int length, int level) {
    if (length <= 1) {
      return 0;
    }
    return switch (level) {
      0 => length - 1,
      2 => 0,
      _ => (length / 2).floor(),
    };
  }

  bool _readBool(String key, bool fallback) {
    final value = _box?.get(key);
    return value is bool ? value : fallback;
  }

  int _readInt(String key, int fallback) {
    final value = _box?.get(key);
    return value is num ? value.toInt() : fallback;
  }

  double _readDouble(String key, double fallback) {
    final value = _box?.get(key);
    return value is num ? value.toDouble() : fallback;
  }

  List<String> _readStringList(String key) {
    final value = _box?.get(key);
    if (value is List) {
      return value
          .map((item) => item.toString())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  void _rebuildShieldRules() {
    final rules = <Pattern>[];
    for (final keyword in _shieldKeywords) {
      if (_isRegex(keyword)) {
        try {
          rules.add(RegExp(keyword.substring(1, keyword.length - 1)));
        } catch (_) {
          // 历史配置里的非法正则直接跳过。
        }
      } else {
        rules.add(keyword);
      }
    }
    _shieldRules = rules;
  }

  bool _isRegex(String value) {
    return value.length > 2 && value.startsWith("/") && value.endsWith("/");
  }

  bool _isValidRegex(String value) {
    try {
      RegExp(value.substring(1, value.length - 1));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _put(String key, Object value) {
    unawaited(_box?.put(key, value));
  }

  Future<void> _deleteAll() async {
    final box = _box;
    if (box == null) {
      return;
    }
    await box.delete(hardwareDecodeKey);
    await box.delete(compatibilityModeKey);
    await box.delete(backgroundPlaybackKey);
    await box.delete(pipOnBackgroundKey);
    await box.delete(pipShowDanmakuKey);
    await box.delete(forceHttpsKey);
    await box.delete(scaleModeKey);
    await box.delete(autoFullScreenKey);
    await box.delete(qualityLevelKey);
    await box.delete(qualityLevelCellularKey);
    await box.delete(chatTextSizeKey);
    await box.delete(chatTextGapKey);
    await box.delete(chatBubbleStyleKey);
    await box.delete(shieldKeywordsKey);
  }
}
