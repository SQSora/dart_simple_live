import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/app_input_mode.dart';
import 'package:simple_live_app/app/app_route_focus_observer.dart';
import 'package:simple_live_app/app/app_shortcuts.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/navigation.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/data/live_room_repository.dart';
import 'package:simple_live_app/modules/live_room/display/live_display_platform.dart';
import 'package:simple_live_app/modules/live_room/display/live_mini_window_platform.dart';
import 'package:simple_live_app/modules/live_room/display/live_screen_awake_platform.dart';
import 'package:simple_live_app/modules/live_room/gestures/live_gesture_platform.dart';
import 'package:simple_live_app/services/app_update_service.dart';
import 'package:simple_live_app/services/background_playback_platform.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/services/update_settings_store.dart';
import 'package:simple_live_app/widgets/app_focus_indicator.dart';
import 'package:simple_live_core/simple_live_core.dart';

Future<void> initTestHive() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  AppInputModeTracker.instance.init();
  final dir = await Directory.systemTemp.createTemp("simple_live_hive_test");
  Hive.init(dir.path);
  await DBService.instance.init();
  await DanmakuSettingsStore.instance.init(DBService.instance.settingsBox);
  await HomeSettingsStore.instance.init(DBService.instance.settingsBox);
  await ThemeSettingsStore.instance.init(DBService.instance.settingsBox);
  await AutoExitSettingsStore.instance.init(DBService.instance.settingsBox);
  await LiveRoomSettingsStore.instance.init(DBService.instance.settingsBox);
  await UpdateSettingsStore.instance.init(DBService.instance.settingsBox);
  AppUpdateService.instance.configureForTesting(version: "26.12.21+261221");
  await BilibiliAccountService.instance.init(
    DBService.instance.settingsBox,
    refresh: false,
  );
  await DouyinAccountService.instance.init(DBService.instance.settingsBox);
  FollowService.instance.load();
}

Future<void> clearTestData() async {
  AppInputModeTracker.instance
    ..reset()
    ..rebind();
  await DBService.instance.followBox.clear();
  await DBService.instance.tagBox.clear();
  await DBService.instance.historyBox.clear();
  await DBService.instance.settingsBox.clear();
  await FollowService.instance.setSortMode(FollowSortMode.watchCount);
  await FollowService.instance.setStatusConcurrency(
    FollowService.autoConcurrencyValue,
  );
  FollowService.instance.load();
  HistoryService.instance.reload();
  await DanmakuSettingsStore.instance.init(DBService.instance.settingsBox);
  await HomeSettingsStore.instance.reset();
  await ThemeSettingsStore.instance.reset();
  await AutoExitSettingsStore.instance.reset();
  await LiveRoomSettingsStore.instance.reset();
  await UpdateSettingsStore.instance.reset();
  AppUpdateService.instance.configureForTesting(version: "26.12.21+261221");
  await BilibiliAccountService.instance.init(
    DBService.instance.settingsBox,
    refresh: false,
  );
  await DouyinAccountService.instance.init(DBService.instance.settingsBox);
}

Widget testApp(Widget home) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: FollowService.instance),
      ChangeNotifierProvider.value(value: HistoryService.instance),
      ChangeNotifierProvider.value(value: HomeSettingsStore.instance),
      ChangeNotifierProvider.value(value: ThemeSettingsStore.instance),
      ChangeNotifierProvider.value(value: AutoExitSettingsStore.instance),
      ChangeNotifierProvider.value(value: LiveRoomSettingsStore.instance),
      ChangeNotifierProvider.value(value: UpdateSettingsStore.instance),
      ChangeNotifierProvider.value(value: BilibiliAccountService.instance),
      ChangeNotifierProvider.value(value: DouyinAccountService.instance),
    ],
    child: Consumer<ThemeSettingsStore>(
      builder: (context, themeSettings, _) {
        return MaterialApp(
          navigatorKey: appNavigatorKey,
          navigatorObservers: [AppRouteFocusObserver()],
          theme: AppStyle.lightTheme(themeSettings.seedColor),
          darkTheme: AppStyle.darkTheme(themeSettings.seedColor),
          themeMode: themeSettings.themeMode,
          builder: (context, child) {
            return AppShortcuts(
              child: AppFocusIndicator(child: child ?? const SizedBox.shrink()),
            );
          },
          home: home,
        );
      },
    ),
  );
}

Future<void> closeTestHive() async {
  await Hive.close();
}

/// 固定返回测试直播间的数据源，避免 widget 测试触发真实网络。
class FakeLiveRoomRepository implements LiveRoomRepository {
  FakeLiveRoomRepository({
    required this.site,
    LiveRoomDetail? detail,
    List<LivePlayQuality>? qualities,
    LivePlayUrl? playUrl,
  }) : detail =
           detail ??
           LiveRoomDetail(
             roomId: "test_room",
             title: "测试直播间",
             cover: "",
             userName: "测试主播",
             userAvatar: "",
             online: 12345,
             status: true,
             url: "https://live.bilibili.com/test_room",
           ),
       qualities =
           qualities ??
           [
             LivePlayQuality(quality: "高清", data: 1),
             LivePlayQuality(quality: "原画", data: 2),
             LivePlayQuality(quality: "标清", data: 3),
           ],
       playUrl =
           playUrl ?? LivePlayUrl(urls: const ["https://example.com/test.flv"]);

  final Site site;
  LiveRoomDetail detail;
  List<LivePlayQuality> qualities;
  LivePlayUrl playUrl;
  LiveRoomDetail Function(String roomId)? resolveDetail;
  int detailRequests = 0;
  int qualityRequests = 0;
  int urlRequests = 0;

  @override
  Future<LiveRoomDetail> getRoomDetail(String roomId) async {
    detailRequests += 1;
    return resolveDetail?.call(roomId) ?? detail;
  }

  @override
  Future<List<LivePlayQuality>> getPlayQualities(LiveRoomDetail detail) async {
    qualityRequests += 1;
    return qualities;
  }

  @override
  Future<LivePlayUrl> getPlayUrls(
    LiveRoomDetail detail,
    LivePlayQuality quality,
  ) async {
    urlRequests += 1;
    return playUrl;
  }

  @override
  LiveDanmaku createDanmaku() => LiveDanmaku();
}

class FakeLiveDisplayPlatform implements LiveDisplayPlatform {
  FakeLiveDisplayPlatform({this.supportsWindowFullscreen = true});

  @override
  final bool supportsWindowFullscreen;

  int enterSystemFullscreenCount = 0;
  int exitSystemFullscreenCount = 0;
  int setFullscreenOrientationCount = 0;
  LiveFullscreenOrientation? lastOrientation;

  @override
  Future<void> enterSystemFullscreen({
    required LiveFullscreenOrientation orientation,
  }) async {
    enterSystemFullscreenCount += 1;
    lastOrientation = orientation;
  }

  @override
  Future<void> setFullscreenOrientation(
    LiveFullscreenOrientation orientation,
  ) async {
    setFullscreenOrientationCount += 1;
    lastOrientation = orientation;
  }

  @override
  Future<void> exitSystemFullscreen() async {
    exitSystemFullscreenCount += 1;
  }
}

class FakeLiveScreenAwakePlatform implements LiveScreenAwakePlatform {
  int enableCount = 0;
  int disableCount = 0;
  bool enabled = false;

  @override
  Future<void> enable() async {
    enableCount += 1;
    enabled = true;
  }

  @override
  Future<void> disable() async {
    disableCount += 1;
    enabled = false;
  }
}

class FakeLiveGesturePlatform implements LiveGesturePlatform {
  FakeLiveGesturePlatform({
    this.brightness = 0.5,
    this.volume = 0.5,
    this.supportsVolumeBrightness = true,
  });

  @override
  final bool supportsVolumeBrightness;

  double brightness;
  double volume;
  int brightnessSetCount = 0;
  int volumeSetCount = 0;
  int resetBrightnessCount = 0;

  @override
  Future<double> getBrightness() async => brightness;

  @override
  Future<void> setBrightness(double value) async {
    brightness = value;
    brightnessSetCount += 1;
  }

  @override
  Future<void> resetBrightness() async {
    resetBrightnessCount += 1;
  }

  @override
  Future<double> getVolume() async => volume;

  @override
  Future<void> setVolume(double value) async {
    volume = value;
    volumeSetCount += 1;
  }
}

class FakeBackgroundPlaybackPlatform implements BackgroundPlaybackPlatform {
  final StreamController<String> _commands = StreamController.broadcast();

  bool notificationGranted = true;
  int startCount = 0;
  int updateCount = 0;
  int stopCount = 0;
  int openSettingsCount = 0;
  String? lastTitle;
  String? lastSubtitle;
  bool? lastPlaying;

  @override
  Stream<String> get commands => _commands.stream;

  @override
  Future<bool> requestNotificationPermission() async => notificationGranted;

  @override
  Future<bool> isNotificationPermissionGranted() async => notificationGranted;

  @override
  Future<void> openNotificationSettings() async {
    openSettingsCount += 1;
  }

  @override
  Future<void> start({
    required String title,
    required String subtitle,
    required bool isPlaying,
  }) async {
    startCount += 1;
    lastTitle = title;
    lastSubtitle = subtitle;
    lastPlaying = isPlaying;
  }

  @override
  Future<void> update({
    required String title,
    required String subtitle,
    required bool isPlaying,
  }) async {
    updateCount += 1;
    lastTitle = title;
    lastSubtitle = subtitle;
    lastPlaying = isPlaying;
  }

  @override
  Future<void> stop() async {
    stopCount += 1;
  }

  void emitCommand(String command) {
    _commands.add(command);
  }

  @override
  void dispose() {
    _commands.close();
  }
}

class FakeLiveMiniWindowPlatform implements LiveMiniWindowPlatform {
  FakeLiveMiniWindowPlatform({
    this.supported = true,
    this.mode = LiveMiniWindowMode.systemPip,
  });

  final bool supported;
  @override
  final LiveMiniWindowMode mode;
  final StreamController<bool> _active = StreamController.broadcast();

  int enterCount = 0;
  int exitCount = 0;
  int closeCount = 0;
  bool closePending = false;
  bool? autoEnterEnabled;
  double? aspectRatio;
  Rect? sourceRect;
  bool disposed = false;

  @override
  Stream<bool> get activeChanges => _active.stream;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<void> setAutoEnter({
    required bool enabled,
    required double aspectRatio,
    Rect? sourceRect,
  }) async {
    autoEnterEnabled = enabled;
    this.aspectRatio = aspectRatio;
    this.sourceRect = sourceRect;
  }

  @override
  Future<void> enter({required double aspectRatio, Rect? sourceRect}) async {
    enterCount += 1;
    this.aspectRatio = aspectRatio;
    this.sourceRect = sourceRect;
    if (!_active.isClosed) {
      _active.add(true);
    }
  }

  @override
  Future<void> exit() async {
    exitCount += 1;
    if (!_active.isClosed) {
      _active.add(false);
    }
  }

  @override
  Future<void> close() async {
    closeCount += 1;
    closePending = true;
  }

  /// 模拟窗口从任务栏恢复：延迟关闭完成，页面退出小窗布局。
  void completeClose() {
    if (!closePending) {
      return;
    }
    closePending = false;
    _active.add(false);
  }

  @override
  Future<void> startDragging() async {}

  void emitActive(bool active) {
    _active.add(active);
  }

  @override
  void dispose() {
    disposed = true;
    _active.close();
  }
}
