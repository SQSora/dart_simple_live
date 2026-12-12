import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/main.dart';
import 'package:simple_live_app/modules/live_room/data/live_room_repository.dart';
import 'package:simple_live_app/modules/live_room/display/live_display_platform.dart';
import 'package:simple_live_app/modules/live_room/gestures/live_gesture_platform.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/services/lan_sync_service.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_core/simple_live_core.dart';
import 'package:window_manager/window_manager.dart';

Future<void> initIntegrationApp() async {
  MediaKit.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();
  }

  final dir = await Directory.systemTemp.createTemp('simple_live_it_');
  Hive.init(dir.path);
  await DBService.instance.init();
  await _initStores();
  FollowService.instance.load();
}

Future<void> resetIntegrationData() async {
  try {
    await LanSyncService.instance.stop();
  } catch (_) {
    // 上一个用例异常退出时，确保同步端口已释放。
  }
  try {
    await SystemLiveDisplayPlatform().exitSystemFullscreen();
  } catch (_) {
    // 上一个用例异常退出时，确保系统全屏和方向已恢复。
  }
  await DBService.instance.followBox.clear();
  await DBService.instance.tagBox.clear();
  await DBService.instance.historyBox.clear();
  await DBService.instance.settingsBox.clear();
  await _initStores();
  FollowService.instance.load();
  HistoryService.instance.reload();
}

Future<void> _initStores() async {
  final box = DBService.instance.settingsBox;
  await DanmakuSettingsStore.instance.init(box);
  await HomeSettingsStore.instance.init(box);
  await ThemeSettingsStore.instance.init(box);
  await AutoExitSettingsStore.instance.init(box);
  await LiveRoomSettingsStore.instance.init(box);
  await BilibiliAccountService.instance.init(box, refresh: false);
  await DouyinAccountService.instance.init(box);
}

Future<void> closeIntegrationApp() async {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    try {
      await windowManager.setFullScreen(false);
    } catch (_) {
      // 测试窗口可能已经销毁。
    }
  }
  await Hive.close();
}

Future<void> pumpApp(WidgetTester tester) async {
  // appNavigatorKey 是全局 GlobalKey：同一帧替换根组件时，Flutter 会把旧 Navigator
  // 连同路由栈一起 reparent 到新树，"重启"其实没有重启（页面状态和压栈页面都还在）。
  // 先卸载一帧让 key 释放，再挂载新应用，这样才等价于冷启动。
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pumpWidget(MyApp(key: UniqueKey()));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> openMineTab(WidgetTester tester) async {
  // 只在导航栏里找「设置」：MinePage 的 AppBar 标题也叫「设置」，
  // 命中 AppBar 时点击不会切 Tab，会静默失败。
  final entry = find.descendant(
    of: find.byWidgetPredicate((widget) {
      return widget is NavigationBar || widget is NavigationRail;
    }),
    matching: find.text("设置"),
  );
  expect(entry, findsOneWidget);
  await tester.tap(entry);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  expect(find.text("深色模式"), findsOneWidget);
}

Future<void> openMinePage(WidgetTester tester, String title) async {
  await openMineTab(tester);
  final entry = find.text(title);
  await scrollTo(tester, entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  final scrollable = find.byType(Scrollable).hitTestable().first;
  if (finder.hitTestable().evaluate().isEmpty) {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(finder, 160, scrollable: scrollable);
    }
    final element = finder.evaluate().first;
    // 设置页列表延伸到 AppBar 下方；ensureVisible 默认贴顶会让点击落到 AppBar。
    // 这里不能 await 带动画的 ensureVisible 再 pump，动画帧永远等不到。
    await Scrollable.ensureVisible(element, alignment: 0.25);
  }
  await tester.pumpAndSettle();
}

Future<void> popCurrentRoute(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  await tester.pumpAndSettle();
}

Future<void> toggleSwitch(WidgetTester tester, String title) async {
  final titleFinder = find.text(title);
  await scrollTo(tester, titleFinder);
  await tester.tap(titleFinder);
  await tester.pump();
}

Future<void> tapStepper(
  WidgetTester tester,
  String title,
  IconData icon, {
  int times = 1,
}) async {
  final row = find.ancestor(
    of: find.text(title),
    matching: find.byType(ListTile),
  );
  await scrollTo(tester, row);
  final button = find.descendant(of: row, matching: find.byIcon(icon));
  for (var i = 0; i < times; i++) {
    await tester.tap(button);
    await tester.pump();
  }
}

Future<void> dragTileDown(
  WidgetTester tester,
  Key tileKey, {
  double distance = 140,
}) async {
  final handle = find.descendant(
    of: find.byKey(tileKey),
    matching: find.byIcon(Icons.drag_handle),
  );
  await scrollTo(tester, handle);
  final gesture = await tester.startGesture(tester.getCenter(handle));
  await tester.pump(const Duration(milliseconds: 80));
  await gesture.moveBy(Offset(0, distance));
  await tester.pump(const Duration(milliseconds: 150));
  await gesture.up();
  await tester.pumpAndSettle();
}

List<String> navigationLabels(WidgetTester tester) {
  final barFinder = find.byType(NavigationBar);
  if (barFinder.evaluate().isNotEmpty) {
    final bar = tester.widget<NavigationBar>(barFinder);
    return bar.destinations
        .cast<NavigationDestination>()
        .map((item) => item.label)
        .toList();
  }
  final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
  return rail.destinations
      .cast<NavigationRailDestination>()
      .map((item) => (item.label as Text).data!)
      .toList();
}

Future<LivePlaybackController> pushFakeLiveRoom(
  WidgetTester tester, {
  LivePlaybackController? playback,
  LiveDisplayPlatform? displayPlatform,
  bool autoLoad = false,
}) async {
  final site = Sites.allSites["bilibili"]!;
  final repository = FakeLiveRoomRepository(site);
  final controller =
      playback ??
      LivePlaybackController(
        site: site,
        roomId: "test_room",
        repository: repository,
        createPlayer: false,
      );
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.push(
      MaterialPageRoute(
        builder: (_) => LiveRoomPage(
          site: site,
          room: LiveRoomItem(
            roomId: "test_room",
            title: "集成测试直播间",
            cover: "",
            userName: "测试主播",
            online: 12345,
          ),
          trackVisit: false,
          repository: repository,
          playback: controller,
          autoLoad: autoLoad,
          displayPlatform: displayPlatform ?? FakeLiveDisplayPlatform(),
          gesturePlatform: FakeLiveGesturePlatform(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return controller;
}

class FakeLiveRoomRepository implements LiveRoomRepository {
  FakeLiveRoomRepository(this.site, {LivePlayUrl? playUrl})
    : playUrl =
          playUrl ?? LivePlayUrl(urls: const ["https://example.com/test.flv"]);

  final Site site;
  final LivePlayUrl playUrl;
  int detailRequests = 0;

  final LiveRoomDetail detail = LiveRoomDetail(
    roomId: "test_room",
    title: "集成测试直播间",
    cover: "",
    userName: "测试主播",
    userAvatar: "",
    online: 12345,
    status: true,
    url: "https://live.bilibili.com/test_room",
  );

  @override
  Future<LiveRoomDetail> getRoomDetail(String roomId) async {
    detailRequests += 1;
    return detail;
  }

  @override
  Future<List<LivePlayQuality>> getPlayQualities(LiveRoomDetail detail) async {
    return [
      LivePlayQuality(quality: "高清", data: 1),
      LivePlayQuality(quality: "原画", data: 2),
      LivePlayQuality(quality: "标清", data: 3),
    ];
  }

  @override
  Future<LivePlayUrl> getPlayUrls(
    LiveRoomDetail detail,
    LivePlayQuality quality,
  ) async {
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

class FakeLiveGesturePlatform implements LiveGesturePlatform {
  @override
  bool get supportsVolumeBrightness => false;

  @override
  Future<double> getBrightness() async => 0.5;

  @override
  Future<double> getVolume() async => 0.5;

  @override
  Future<void> resetBrightness() async {}

  @override
  Future<void> setBrightness(double value) async {}

  @override
  Future<void> setVolume(double value) async {}
}

/// 用真实 VideoController 驱动播放器组件，但不打开网络地址。
class VideoPlaybackStub extends LivePlaybackController {
  VideoPlaybackStub({
    required super.site,
    required super.roomId,
    required super.repository,
  }) : super(createPlayer: false) {
    _stubPlayer = Player();
    _stubController = VideoController(_stubPlayer);
  }

  late final Player _stubPlayer;
  late final VideoController _stubController;

  @override
  VideoController get videoController => _stubController;

  @override
  List<String> get lines => const ["https://example.com/test.flv"];

  @override
  bool get loading => false;

  @override
  bool get playing => false;

  @override
  bool get buffering => false;

  @override
  bool get notLive => false;

  @override
  String? get error => null;

  @override
  String get qualityLabel => "原画";

  @override
  String get lineLabel => "线路1";

  Future<void> disposeStub() async {
    await _stubPlayer.dispose();
    dispose();
  }
}

/// 不创建播放器的横屏占位实现，用于只验证全屏行为的场景。
class StaticPlaybackStub extends LivePlaybackController {
  StaticPlaybackStub({
    required super.site,
    required super.roomId,
    required super.repository,
  }) : super(createPlayer: false);

  @override
  bool get isVertical => true;
}
