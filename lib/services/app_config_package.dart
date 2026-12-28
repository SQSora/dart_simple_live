import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/services/update_settings_store.dart';

/// 可随备份导入导出的设备配置白名单。
class AppConfigPackage {
  static const List<String> keys = [
    ThemeSettingsStore.seedColorKey,
    ThemeSettingsStore.themeModeKey,
    ThemeSettingsStore.frostedBarsKey,
    HomeSettingsStore.tabOrderKey,
    HomeSettingsStore.platformOrderKey,
    DanmakuSettingsStore.enabledKey,
    DanmakuSettingsStore.areaKey,
    DanmakuSettingsStore.opacityKey,
    DanmakuSettingsStore.fontSizeKey,
    DanmakuSettingsStore.fontWeightKey,
    DanmakuSettingsStore.durationKey,
    DanmakuSettingsStore.topMarginKey,
    DanmakuSettingsStore.bottomMarginKey,
    AutoExitSettingsStore.enabledKey,
    AutoExitSettingsStore.durationKey,
    AutoExitSettingsStore.roomDurationKey,
    LiveRoomSettingsStore.hardwareDecodeKey,
    LiveRoomSettingsStore.compatibilityModeKey,
    LiveRoomSettingsStore.backgroundPlaybackKey,
    LiveRoomSettingsStore.pipOnBackgroundKey,
    LiveRoomSettingsStore.pipShowDanmakuKey,
    LiveRoomSettingsStore.forceHttpsKey,
    LiveRoomSettingsStore.scaleModeKey,
    LiveRoomSettingsStore.autoFullScreenKey,
    LiveRoomSettingsStore.qualityLevelKey,
    LiveRoomSettingsStore.qualityLevelCellularKey,
    LiveRoomSettingsStore.chatTextSizeKey,
    LiveRoomSettingsStore.chatTextGapKey,
    LiveRoomSettingsStore.chatBubbleStyleKey,
    LiveRoomSettingsStore.shieldKeywordsKey,
    LiveRoomSettingsStore.sidePanelWidthKey,
    FollowService.sortModeKey,
    FollowService.statusConcurrencyKey,
    FollowService.showReplayKey,
    FollowService.recordWatchCountKey,
    UpdateSettingsStore.autoCheckKey,
  ];

  AppConfigPackage._(this.values);

  final Map<String, dynamic> values;

  bool get isEmpty => values.isEmpty;

  factory AppConfigPackage.fromLocal() {
    final box = DBService.instance.settingsBox;
    final values = <String, dynamic>{};
    for (final key in keys) {
      if (box.containsKey(key)) {
        final value = box.get(key);
        if (_isSupported(value)) {
          values[key] = value;
        }
      }
    }
    return AppConfigPackage._(values);
  }

  factory AppConfigPackage.fromJson(Map<String, dynamic> json) {
    final values = <String, dynamic>{};
    for (final entry in json.entries) {
      if (keys.contains(entry.key) && _isSupported(entry.value)) {
        values[entry.key] = entry.value;
      }
    }
    return AppConfigPackage._(values);
  }

  Map<String, dynamic> toJson() => Map<String, dynamic>.from(values);

  static Future<void> apply(Map<String, dynamic> config) async {
    final package = AppConfigPackage.fromJson(config);
    if (package.values.isEmpty) {
      return;
    }
    final box = DBService.instance.settingsBox;
    for (final entry in package.values.entries) {
      await box.put(entry.key, entry.value);
    }

    await ThemeSettingsStore.instance.init(box);
    await HomeSettingsStore.instance.init(box);
    await AutoExitSettingsStore.instance.init(box);
    await LiveRoomSettingsStore.instance.init(box);
    await DanmakuSettingsStore.instance.init(box);
    await UpdateSettingsStore.instance.init(box);
    FollowService.instance.load();
  }

  static bool _isSupported(Object? value) {
    return value is bool ||
        value is num ||
        value is String ||
        value is List ||
        value is Map;
  }
}
