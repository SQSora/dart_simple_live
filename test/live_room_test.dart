import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/live_room/display/live_display_platform.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/models/chat_message.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/widgets/chat_list.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_control_row.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_header.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_video_area.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/widgets/cached_avatar.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

class _MutablePlaybackController extends LivePlaybackController {
  _MutablePlaybackController({
    required super.site,
    required super.roomId,
    required super.repository,
  }) : super(createPlayer: false);

  bool _vertical = false;

  @override
  bool get isVertical => _vertical;

  void setVertical(bool value) {
    if (_vertical == value) {
      return;
    }
    _vertical = value;
    notifyListeners();
  }
}

class _PlayingPlaybackController extends LivePlaybackController {
  _PlayingPlaybackController({
    required super.site,
    required super.roomId,
    required super.repository,
  }) : super(createPlayer: false);

  bool _playing = true;

  @override
  bool get playing => _playing;

  @override
  bool get hasVideo => true;

  @override
  bool get buffering => false;

  @override
  bool get notLive => false;

  @override
  String? get error => null;

  void setPlaying(bool value) {
    if (_playing == value) {
      return;
    }
    _playing = value;
    notifyListeners();
  }
}

class _LoadingPlaybackController extends LivePlaybackController {
  _LoadingPlaybackController({
    required super.site,
    required super.roomId,
    required super.repository,
  }) : super(createPlayer: false);

  @override
  bool get loading => true;
}

class _ChatDanmaku extends LiveDanmaku {
  void emitChat(String content) {
    onMessage?.call(
      LiveMessage(
        type: LiveMessageType.chat,
        userName: "观众",
        message: content,
        color: LiveMessageColor.white,
      ),
    );
  }

  void emitOnline(int online) {
    onMessage?.call(
      LiveMessage(
        type: LiveMessageType.online,
        data: online,
        userName: "",
        message: "",
        color: LiveMessageColor.white,
      ),
    );
  }
}

class _ChatRepository extends FakeLiveRoomRepository {
  _ChatRepository({required super.site})
    : super(
        detail: LiveRoomDetail(
          roomId: "test_room",
          title: "测试直播间",
          cover: "",
          userName: "测试主播",
          userAvatar: "",
          online: 12345,
          status: true,
          url: "https://live.bilibili.com/test_room",
          danmakuData: const <String, dynamic>{},
        ),
      );

  final _ChatDanmaku danmaku = _ChatDanmaku();

  @override
  LiveDanmaku createDanmaku() => danmaku;
}

void main() {
  final site = Sites.supportSites.first;
  final room = LiveRoomItem(
    roomId: "test_room",
    title: "测试直播间",
    cover: "",
    userName: "测试主播",
    online: 12345,
  );

  Widget buildLiveRoomPage({
    FakeLiveRoomRepository? repository,
    FakeLiveDisplayPlatform? displayPlatform,
    FakeLiveGesturePlatform? gesturePlatform,
    FakeLiveScreenAwakePlatform? screenAwakePlatform,
    LivePlaybackController? playback,
  }) {
    final fakeRepository = repository ?? FakeLiveRoomRepository(site: site);
    final playbackController =
        playback ??
        LivePlaybackController(
          site: site,
          roomId: room.roomId,
          repository: fakeRepository,
          createPlayer: false,
        );
    return testApp(
      LiveRoomPage(
        site: site,
        room: room,
        trackVisit: false,
        repository: fakeRepository,
        playback: playbackController,
        displayPlatform: displayPlatform ?? FakeLiveDisplayPlatform(),
        gesturePlatform: gesturePlatform ?? FakeLiveGesturePlatform(),
        screenAwakePlatform:
            screenAwakePlatform ?? FakeLiveScreenAwakePlatform(),
      ),
    );
  }

  setUpAll(() async {
    await initTestHive();
  });

  setUp(() async {
    await clearTestData();
  });

  tearDownAll(() async {
    await closeTestHive();
  });

  testWidgets('player controls hide after five seconds and reappear on tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    expect(find.text("测试直播间"), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    expect(find.text("测试直播间"), findsNothing);
    expect(find.byIcon(Icons.fullscreen), findsNothing);
    expect(find.byIcon(Icons.fit_screen_outlined), findsNothing);

    await tester.tap(find.byType(LiveVideoArea));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    expect(find.text("测试直播间"), findsOneWidget);
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    expect(find.byIcon(Icons.fit_screen_outlined), findsOneWidget);
  });

  testWidgets('preparing playback does not show the cover as poster', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(LiveVideoArea),
        matching: find.byType(NetImage),
      ),
      findsNothing,
    );
  });

  testWidgets('vertical gestures adjust brightness and volume', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final gesturePlatform = FakeLiveGesturePlatform();
    await tester.pumpWidget(
      buildLiveRoomPage(gesturePlatform: gesturePlatform),
    );
    await tester.pump();

    final area = tester.getRect(find.byType(LiveVideoArea));
    final leftGesture = await tester.startGesture(
      Offset(area.left + area.width * 0.25, area.top + area.height * 0.6),
    );
    await tester.pump();
    await leftGesture.moveBy(const Offset(0, -30));
    await tester.pump();
    await leftGesture.moveBy(const Offset(0, -30));
    await tester.pump();

    expect(find.textContaining("亮度"), findsOneWidget);
    expect(gesturePlatform.brightness, greaterThan(0.5));
    expect(gesturePlatform.brightnessSetCount, greaterThan(0));

    await leftGesture.up();
    await tester.pump();
    expect(find.textContaining("亮度"), findsNothing);

    final rightGesture = await tester.startGesture(
      Offset(area.left + area.width * 0.75, area.top + area.height * 0.6),
    );
    await tester.pump();
    await rightGesture.moveBy(const Offset(0, -30));
    await tester.pump();
    await rightGesture.moveBy(const Offset(0, -30));
    await tester.pump();

    expect(find.textContaining("音量"), findsOneWidget);
    expect(gesturePlatform.volume, greaterThan(0.5));
    expect(gesturePlatform.volumeSetCount, greaterThan(0));

    await rightGesture.up();
    await tester.pump();
    expect(find.textContaining("音量"), findsNothing);
    await tester.pump(const Duration(milliseconds: 50));

    await tester.pumpWidget(const SizedBox.shrink());
    expect(gesturePlatform.resetBrightnessCount, 1);
  });

  testWidgets('desktop does not enable brightness and volume gestures', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final gesturePlatform = FakeLiveGesturePlatform(
      supportsVolumeBrightness: false,
    );
    await tester.pumpWidget(
      buildLiveRoomPage(gesturePlatform: gesturePlatform),
    );
    await tester.pump();

    final area = tester.getRect(find.byType(LiveVideoArea));
    final leftGesture = await tester.startGesture(
      Offset(area.left + area.width * 0.25, area.top + area.height * 0.6),
    );
    await leftGesture.moveBy(const Offset(0, -60));
    await tester.pump();
    await leftGesture.moveBy(const Offset(0, -40));
    await tester.pump();
    await leftGesture.up();

    expect(find.textContaining("亮度"), findsNothing);
    expect(gesturePlatform.brightnessSetCount, 0);

    final rightGesture = await tester.startGesture(
      Offset(area.left + area.width * 0.75, area.top + area.height * 0.6),
    );
    await rightGesture.moveBy(const Offset(0, -60));
    await tester.pump();
    await rightGesture.moveBy(const Offset(0, -40));
    await tester.pump();
    await rightGesture.up();

    expect(find.textContaining("音量"), findsNothing);
    expect(gesturePlatform.volumeSetCount, 0);

    await tester.longPress(find.byType(LiveVideoArea));
    await tester.pumpAndSettle();
    expect(find.text("关注列表"), findsOneWidget);
    expect(find.text("播放历史"), findsOneWidget);
  });

  testWidgets('long press opens the room switch panel', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    await tester.longPress(find.byType(LiveVideoArea));
    await tester.pumpAndSettle();

    expect(find.text("关注列表"), findsOneWidget);
    expect(find.text("播放历史"), findsOneWidget);
    expect(find.text("暂无正在直播或轮播的关注主播"), findsOneWidget);
  });

  testWidgets('window fullscreen and system fullscreen use separate modes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final platform = FakeLiveDisplayPlatform();
    await tester.pumpWidget(buildLiveRoomPage(displayPlatform: platform));
    await tester.pump();

    expect(find.byIcon(Icons.fit_screen_outlined), findsOneWidget);
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);

    await tester.tap(find.byIcon(Icons.fit_screen_outlined));
    await tester.pump();

    expect(find.byIcon(Icons.fit_screen_rounded), findsOneWidget);
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    expect(find.widgetWithText(Tab, "聊天"), findsNothing);
    expect(platform.enterSystemFullscreenCount, 0);

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();

    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    expect(find.byIcon(Icons.fit_screen_rounded), findsNothing);
    expect(platform.enterSystemFullscreenCount, 1);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();

    expect(find.byIcon(Icons.fit_screen_rounded), findsOneWidget);
    expect(platform.exitSystemFullscreenCount, 1);

    await tester.tap(find.byIcon(Icons.fit_screen_rounded));
    await tester.pump();

    expect(find.widgetWithText(Tab, "聊天"), findsOneWidget);
    expect(find.byIcon(Icons.fit_screen_outlined), findsOneWidget);
  });

  testWidgets('window fullscreen back button leaves window fullscreen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final platform = FakeLiveDisplayPlatform();
    await tester.pumpWidget(buildLiveRoomPage(displayPlatform: platform));
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fit_screen_outlined));
    await tester.pump();

    // 窗口全屏顶栏和系统全屏一样带返回按钮。
    expect(find.byKey(const Key("exit_window_fullscreen")), findsOneWidget);
    expect(find.byIcon(Icons.fit_screen_rounded), findsOneWidget);
    expect(find.widgetWithText(Tab, "聊天"), findsNothing);

    await tester.tap(find.byKey(const Key("exit_window_fullscreen")));
    await tester.pump();

    expect(find.byKey(const Key("exit_window_fullscreen")), findsNothing);
    expect(find.byIcon(Icons.fit_screen_outlined), findsOneWidget);
    expect(find.widgetWithText(Tab, "聊天"), findsOneWidget);
    expect(platform.enterSystemFullscreenCount, 0);
    expect(platform.exitSystemFullscreenCount, 0);
  });

  testWidgets('mobile inline player only shows system fullscreen button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      buildLiveRoomPage(
        displayPlatform: FakeLiveDisplayPlatform(
          supportsWindowFullscreen: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.fit_screen_outlined), findsNothing);
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    // 弹幕开关只在横屏或全屏显示，竖屏内嵌播放区不出现。
    expect(find.byIcon(Icons.subtitles_outlined), findsNothing);
  });

  testWidgets('bottom bar icon boxes are identical on Android and desktop', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    Future<Size> refreshBoxOn(TargetPlatform platform) async {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(buildLiveRoomPage());
      await tester.pump();
      return tester.getSize(find.widgetWithIcon(IconButton, Icons.refresh));
    }

    final android = await refreshBoxOn(TargetPlatform.android);
    final desktop = await refreshBoxOn(TargetPlatform.windows);

    // 调试变量必须在测试体结束前复位，否则框架会断言失败。
    debugDefaultTargetPlatformOverride = null;
    await tester.pumpWidget(const SizedBox.shrink());

    // 主题的 materialTapTargetSize 在 Android 是 padded（48dp），桌面是
    // shrinkWrap；底栏显式钉死占位后两端应该完全一样。具体尺寸属于设计调整，
    // 这里只断言跨平台一致、按钮是正方形，并且不再是 Android 的 48dp 补白。
    expect(desktop, android);
    expect(android.width, android.height);
    expect(android.width, isNot(48));
  });

  testWidgets('fullscreen shows all controls and back exits fullscreen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();

    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.text("原画"), findsWidgets);
    expect(find.text("线路1"), findsOneWidget);
    expect(tester.takeException(), isNull);

    final areaRect = tester.getRect(find.byType(LiveVideoArea));
    final fullscreenRect = tester.getRect(find.byIcon(Icons.fullscreen_exit));
    final playFinder = find.byIcon(Icons.pause).evaluate().isNotEmpty
        ? find.byIcon(Icons.pause)
        : find.byIcon(Icons.play_arrow);
    final playRect = tester.getRect(playFinder);
    expect(
      playRect.left - areaRect.left,
      closeTo(areaRect.right - fullscreenRect.right, 0.1),
    );

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();

    expect(find.byIcon(Icons.fullscreen_exit), findsNothing);
    expect(find.widgetWithText(Tab, "聊天"), findsOneWidget);
  });

  testWidgets('fullscreen controls stay inside display cutout insets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(
      left: 44,
      top: 44,
      right: 44,
      bottom: 21,
    );
    tester.view.viewPadding = const FakeViewPadding(
      left: 44,
      top: 44,
      right: 44,
      bottom: 21,
    );
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildLiveRoomPage(
        displayPlatform: FakeLiveDisplayPlatform(
          supportsWindowFullscreen: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final back = tester.getRect(find.byIcon(Icons.arrow_back));
    final playFinder = find.byIcon(Icons.pause).evaluate().isNotEmpty
        ? find.byIcon(Icons.pause)
        : find.byIcon(Icons.play_arrow);
    final play = tester.getRect(playFinder);
    final exit = tester.getRect(find.byIcon(Icons.fullscreen_exit));

    expect(back.left, greaterThanOrEqualTo(44));
    expect(back.top, greaterThanOrEqualTo(44));
    expect(play.left, greaterThanOrEqualTo(44));
    expect(play.bottom, lessThanOrEqualTo(600 - 21));
    expect(exit.right, lessThanOrEqualTo(900 - 44));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'fullscreen video avoids cutout while danmaku area fills screen',
    (tester) async {
      tester.view.physicalSize = const Size(900, 600);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(
        left: 44,
        top: 44,
        right: 44,
        bottom: 21,
      );
      tester.view.viewPadding = const FakeViewPadding(
        left: 44,
        top: 44,
        right: 44,
        bottom: 21,
      );
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildLiveRoomPage(
          displayPlatform: FakeLiveDisplayPlatform(
            supportsWindowFullscreen: false,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.fullscreen));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final area = tester.getRect(find.byType(LiveVideoArea));
      final content = tester.getRect(
        find.byKey(const Key("live_video_content_bounds")),
      );

      expect(area, const Rect.fromLTRB(0, 0, 900, 600));
      // 左右、上下取较大值后对称收缩，避免画面被单侧内边距挤偏。
      expect(content, const Rect.fromLTRB(44, 44, 856, 556));
      expect(content.center, area.center);
      expect(tester.takeException(), isNull);
    },
  );

  test('portrait fullscreen danmaku avoids safe area and keeps margins', () {
    expect(
      liveDanmakuPadding(
        expanded: true,
        orientation: Orientation.portrait,
        safeInsets: const EdgeInsets.fromLTRB(4, 44, 6, 21),
        topMargin: 8,
        bottomMargin: 12,
      ),
      const EdgeInsets.fromLTRB(4, 52, 6, 33),
    );
    expect(
      liveDanmakuPadding(
        expanded: true,
        orientation: Orientation.landscape,
        safeInsets: const EdgeInsets.fromLTRB(60, 0, 0, 48),
        topMargin: 8,
        bottomMargin: 12,
      ),
      const EdgeInsets.fromLTRB(0, 8, 0, 12),
    );
    expect(
      liveDanmakuPadding(
        expanded: false,
        orientation: Orientation.portrait,
        safeInsets: const EdgeInsets.fromLTRB(0, 44, 0, 21),
        topMargin: 8,
        bottomMargin: 12,
      ),
      const EdgeInsets.fromLTRB(0, 8, 0, 12),
    );
  });

  testWidgets('fullscreen video stays centered with a single side cutout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    // 横屏时挖孔只在屏幕一侧，底部导航条也只在下方。
    tester.view.padding = const FakeViewPadding(left: 60, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(left: 60, bottom: 48);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildLiveRoomPage(
        displayPlatform: FakeLiveDisplayPlatform(
          supportsWindowFullscreen: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final area = tester.getRect(find.byType(LiveVideoArea));
    final content = tester.getRect(
      find.byKey(const Key("live_video_content_bounds")),
    );

    expect(area, const Rect.fromLTRB(0, 0, 900, 600));
    expect(content, const Rect.fromLTRB(60, 48, 840, 552));
    expect(content.center, area.center);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long quality label is not truncated in fullscreen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const longQuality = "超高清蓝光4M60帧HDR";
    await tester.pumpWidget(
      buildLiveRoomPage(
        repository: FakeLiveRoomRepository(
          site: site,
          qualities: [LivePlayQuality(quality: longQuality, data: 1)],
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();

    final paragraph = tester.renderObject<RenderParagraph>(
      find.text(longQuality),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto full screen enters system fullscreen', (tester) async {
    await tester.runAsync(() async {
      LiveRoomSettingsStore.instance.setAutoFullScreen(true);
      await DBService.instance.settingsBox.flush();
    });

    final display = FakeLiveDisplayPlatform();
    await tester.pumpWidget(buildLiveRoomPage(displayPlatform: display));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(display.enterSystemFullscreenCount, 1);
    expect(display.lastOrientation, LiveFullscreenOrientation.sensorLandscape);
  });

  testWidgets('inline and fullscreen keep screen awake while playing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final display = FakeLiveDisplayPlatform();
    final awake = FakeLiveScreenAwakePlatform();
    final repository = FakeLiveRoomRepository(site: site);
    final playback = _PlayingPlaybackController(
      site: site,
      roomId: room.roomId,
      repository: repository,
    );
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildLiveRoomPage(
        repository: repository,
        playback: playback,
        displayPlatform: display,
        screenAwakePlatform: awake,
      ),
    );
    await tester.pump();
    expect(awake.enabled, isTrue);
    expect(awake.enableCount, 1);

    await tester.tap(find.byIcon(Icons.fit_screen_outlined));
    await tester.pump();
    expect(awake.enabled, isTrue);
    expect(awake.enableCount, 1);

    playback.setPlaying(false);
    await tester.pump();
    expect(awake.enabled, isFalse);

    playback.setPlaying(true);
    await tester.pump();
    expect(awake.enabled, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(awake.enabled, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(awake.enabled, isTrue);

    await tester.tap(find.byIcon(Icons.fit_screen_rounded));
    await tester.pump();
    expect(awake.enabled, isTrue);
  });

  testWidgets('system fullscreen keeps screen awake after exit while playing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final display = FakeLiveDisplayPlatform(supportsWindowFullscreen: false);
    final awake = FakeLiveScreenAwakePlatform();
    final repository = FakeLiveRoomRepository(site: site);
    final playback = _PlayingPlaybackController(
      site: site,
      roomId: room.roomId,
      repository: repository,
    );
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildLiveRoomPage(
        repository: repository,
        playback: playback,
        displayPlatform: display,
        screenAwakePlatform: awake,
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    expect(awake.enabled, isTrue);

    await tester.tap(find.byIcon(Icons.fullscreen_exit));
    await tester.pump();
    expect(awake.enabled, isTrue);

    playback.setPlaying(false);
    await tester.pump();
    expect(awake.enabled, isFalse);
  });

  testWidgets('double tap toggles system fullscreen on mobile', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final display = FakeLiveDisplayPlatform(supportsWindowFullscreen: false);
    await tester.pumpWidget(buildLiveRoomPage(displayPlatform: display));
    await tester.pump();

    Future<void> doubleTap() async {
      final center = tester.getCenter(find.byType(LiveVideoArea));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
    }

    await doubleTap();
    expect(display.enterSystemFullscreenCount, 1);
    expect(display.lastOrientation, LiveFullscreenOrientation.sensorLandscape);

    await doubleTap();
    expect(display.exitSystemFullscreenCount, 1);
  });

  testWidgets('double tap toggles window fullscreen on desktop', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final display = FakeLiveDisplayPlatform();
    await tester.pumpWidget(buildLiveRoomPage(displayPlatform: display));
    await tester.pump();

    Future<void> doubleTap() async {
      final center = tester.getCenter(find.byType(LiveVideoArea));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.byIcon(Icons.fit_screen_outlined), findsOneWidget);
    await doubleTap();
    expect(find.byIcon(Icons.fit_screen_rounded), findsOneWidget);
    await doubleTap();
    expect(find.byIcon(Icons.fit_screen_outlined), findsOneWidget);
  });

  testWidgets('fullscreen orientation follows stream shape', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = _MutablePlaybackController(
      site: site,
      roomId: room.roomId,
      repository: repository,
    );
    addTearDown(playback.dispose);
    final display = FakeLiveDisplayPlatform(supportsWindowFullscreen: false);

    await tester.pumpWidget(
      buildLiveRoomPage(
        repository: repository,
        playback: playback,
        displayPlatform: display,
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    expect(display.lastOrientation, LiveFullscreenOrientation.sensorLandscape);

    playback.setVertical(true);
    await tester.pump();
    expect(display.lastOrientation, LiveFullscreenOrientation.sensorPortrait);
    expect(display.setFullscreenOrientationCount, 1);

    await tester.tap(find.byIcon(Icons.fullscreen_exit));
    await tester.pump();
    expect(display.exitSystemFullscreenCount, 1);
  });

  testWidgets('live room status bar uses the header surface color', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    final band = find.byKey(const Key("live_room_status_bar_background"));
    expect(band, findsOneWidget);
    final coloredBox = tester.widget<ColoredBox>(band);
    final context = tester.element(find.byType(LiveRoomPage));
    expect(coloredBox.color, Theme.of(context).colorScheme.surface);
    expect(tester.getSize(band).height, 24);
  });

  testWidgets('video loading spinner uses theme color', (tester) async {
    final repository = FakeLiveRoomRepository(site: site);
    final playback = _LoadingPlaybackController(
      site: site,
      roomId: room.roomId,
      repository: repository,
    );
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildLiveRoomPage(repository: repository, playback: playback),
    );
    await tester.pump();

    final spinner = find.descendant(
      of: find.byType(LiveVideoArea),
      matching: find.byType(CircularProgressIndicator),
    );
    expect(spinner, findsOneWidget);

    final context = tester.element(spinner);
    final primary = Theme.of(context).colorScheme.primary;
    final hsl = HSLColor.fromColor(primary);
    final expected = hsl.lightness >= 0.5
        ? primary
        : hsl.withLightness(0.6).toColor();
    expect(tester.widget<CircularProgressIndicator>(spinner).color, expected);
  });

  testWidgets('live room page renders narrow layout', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    expect(find.byKey(const Key("live_room_narrow_layout")), findsOneWidget);
    expect(find.widgetWithText(Tab, "聊天"), findsOneWidget);
    expect(find.widgetWithText(Tab, "切换"), findsOneWidget);
    expect(find.widgetWithText(Tab, "设置"), findsOneWidget);
    expect(find.text("测试主播"), findsOneWidget);
    expect(find.byType(LiveControlRow), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(LiveRoomHeader),
        matching: find.text("信息"),
      ),
      findsNothing,
    );
  });

  testWidgets('header uses the anchor avatar instead of the room cover', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const avatar = "https://example.com/avatar.png";
    await tester.pumpWidget(
      buildLiveRoomPage(
        repository: FakeLiveRoomRepository(
          site: site,
          detail: LiveRoomDetail(
            roomId: "test_room",
            title: "测试直播间",
            cover: "https://example.com/cover.png",
            userName: "测试主播",
            userAvatar: avatar,
            online: 12345,
            status: true,
            url: "https://live.bilibili.com/test_room",
          ),
        ),
      ),
    );
    await tester.pump();

    final headerAvatar = tester.widget<CachedAvatar>(
      find.descendant(
        of: find.byType(LiveRoomHeader),
        matching: find.byType(CachedAvatar),
      ),
    );
    expect(headerAvatar.url, avatar);
  });

  testWidgets('header shows platform short name and category', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      buildLiveRoomPage(
        repository: FakeLiveRoomRepository(
          site: site,
          detail: LiveRoomDetail(
            roomId: "test_room",
            title: "测试直播间",
            cover: "",
            userName: "测试主播",
            userAvatar: "",
            online: 12345,
            status: true,
            url: "https://live.bilibili.com/test_room",
            categoryName: "单机游戏",
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(LiveRoomHeader),
        matching: find.text("B站 · 单机游戏"),
      ),
      findsOneWidget,
    );
  });

  testWidgets('header keeps replay suffix after category', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      buildLiveRoomPage(
        repository: FakeLiveRoomRepository(
          site: site,
          detail: LiveRoomDetail(
            roomId: "test_room",
            title: "测试直播间",
            cover: "",
            userName: "测试主播",
            userAvatar: "",
            online: 12345,
            status: false,
            isRecord: true,
            url: "https://live.bilibili.com/test_room",
            categoryName: "单机游戏",
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(LiveRoomHeader),
        matching: find.text("B站 · 单机游戏 · 轮播"),
      ),
      findsOneWidget,
    );
  });

  testWidgets('live room page renders wide layout', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    expect(find.byKey(const Key("live_room_wide_layout")), findsOneWidget);
    expect(find.widgetWithText(Tab, "设置"), findsOneWidget);
    expect(find.byType(LiveControlRow), findsNothing);
    expect(
      find.descendant(
        of: find.byType(LiveRoomHeader),
        matching: find.text("信息"),
      ),
      findsOneWidget,
    );
    expect(find.text("1.2万"), findsOneWidget);
    expect(find.text("原画"), findsOneWidget);
    expect(find.text("线路1"), findsOneWidget);

    final panelFinder = find.byKey(const Key("live_room_side_panel"));
    final panelBefore = tester.widget<SizedBox>(panelFinder);
    expect(panelBefore.width, 300);

    final resizeHandle = find.byKey(const Key("live_room_side_resize_handle"));
    final handleContainer = tester.widget<Container>(
      find.descendant(of: resizeHandle, matching: find.byType(Container)).first,
    );
    expect(handleContainer.color, Colors.transparent);
    final handleIndicator = tester.widget<AnimatedOpacity>(
      find.descendant(of: resizeHandle, matching: find.byType(AnimatedOpacity)),
    );
    expect(handleIndicator.opacity, 0);

    final fireCenter = tester.getCenter(
      find.byIcon(Icons.local_fire_department),
    );
    final onlineCenter = tester.getCenter(find.text("1.2万"));
    final infoIconCenter = tester.getCenter(find.byIcon(Icons.info_outline));
    final infoTextCenter = tester.getCenter(find.text("信息"));
    expect((fireCenter.dy - onlineCenter.dy).abs(), lessThanOrEqualTo(1.0));
    expect(
      (infoIconCenter.dy - infoTextCenter.dy).abs(),
      lessThanOrEqualTo(1.0),
    );
    expect((fireCenter.dy - infoIconCenter.dy).abs(), lessThanOrEqualTo(1.0));
  });

  testWidgets('desktop resize handle shows its indicator on hover', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    try {
      await tester.pumpWidget(buildLiveRoomPage());
      await tester.pump();

      final resizeHandle = find.byKey(
        const Key("live_room_side_resize_handle"),
      );
      AnimatedOpacity indicator() => tester.widget<AnimatedOpacity>(
        find.descendant(
          of: resizeHandle,
          matching: find.byType(AnimatedOpacity),
        ),
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(1, 1));
      await mouse.moveTo(tester.getCenter(resizeHandle));
      await tester.pumpAndSettle();
      expect(indicator().opacity, 1);

      await mouse.moveTo(const Offset(1, 1));
      await tester.pumpAndSettle();
      expect(indicator().opacity, 0);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'resize handle stays visible while dragging outside and resets after unmount',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      try {
        await tester.pumpWidget(buildLiveRoomPage());
        await tester.pump();

        final resizeHandle = find.byKey(
          const Key("live_room_side_resize_handle"),
        );
        final panelFinder = find.byKey(const Key("live_room_side_panel"));
        AnimatedOpacity indicator() => tester.widget<AnimatedOpacity>(
          find.descendant(
            of: resizeHandle,
            matching: find.byType(AnimatedOpacity),
          ),
        );

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        final handleCenter = tester.getCenter(resizeHandle);
        await mouse.addPointer(location: handleCenter);
        await mouse.down(handleCenter);
        // DragStartBehavior.start 会在首个超过阈值的 move 触发 start，
        // 后续 move 才触发 onHorizontalDragUpdate。
        await mouse.moveBy(const Offset(-24, 0));
        await mouse.moveBy(const Offset(-56, 0));
        await tester.pumpAndSettle();
        expect(indicator().opacity, 1);
        expect(tester.widget<SizedBox>(panelFinder).width, greaterThan(300));

        await tester.runAsync(() async {
          await mouse.up();
          await DBService.instance.settingsBox.flush();
        });
        await mouse.moveTo(const Offset(1, 1));
        await tester.pumpAndSettle();
        expect(indicator().opacity, 0);

        final nextCenter = tester.getCenter(resizeHandle);
        await mouse.moveTo(nextCenter);
        await mouse.down(nextCenter);
        await mouse.moveBy(const Offset(-24, 0));
        await mouse.moveBy(const Offset(-16, 0));
        await tester.pump();
        expect(indicator().opacity, 1);

        tester.view.physicalSize = const Size(600, 900);
        await tester.pump();
        expect(resizeHandle, findsNothing);

        tester.view.physicalSize = const Size(1400, 900);
        await tester.pump();
        expect(indicator().opacity, 0);
        await tester.runAsync(() async {
          await mouse.up();
          await DBService.instance.settingsBox.flush();
        });
        await mouse.moveTo(const Offset(1, 1));
        await tester.pumpAndSettle();
        expect(indicator().opacity, 0);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'tablet wide layout resize handle shows indicator while dragging',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(960, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      try {
        await tester.pumpWidget(buildLiveRoomPage());
        await tester.pump();

        expect(find.byKey(const Key("live_room_wide_layout")), findsOneWidget);
        final resizeHandle = find.byKey(
          const Key("live_room_side_resize_handle"),
        );
        final panelFinder = find.byKey(const Key("live_room_side_panel"));
        AnimatedOpacity indicator() => tester.widget<AnimatedOpacity>(
          find.descendant(
            of: resizeHandle,
            matching: find.byType(AnimatedOpacity),
          ),
        );
        expect(resizeHandle, findsOneWidget);
        expect(indicator().opacity, 0);

        final touch = await tester.startGesture(
          tester.getCenter(resizeHandle),
          kind: PointerDeviceKind.touch,
        );
        await touch.moveBy(const Offset(-24, 0));
        await touch.moveBy(const Offset(-40, 0));
        await tester.pumpAndSettle();
        expect(indicator().opacity, 1);
        expect(tester.widget<SizedBox>(panelFinder).width, greaterThan(300));

        await tester.runAsync(() async {
          await touch.up();
          await DBService.instance.settingsBox.flush();
        });
        await tester.pumpAndSettle();
        expect(indicator().opacity, 0);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('chat bubble opens the shared message panel', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ChatBubble(
            message: ChatMessage(userName: "测试", content: "测试消息"),
          ),
        ),
      ),
    );

    final gesture = find.descendant(
      of: find.byType(ChatBubble),
      matching: find.byType(GestureDetector),
    );
    await tester.tap(gesture);
    await tester.pumpAndSettle();

    expect(find.byType(PanelHandle), findsOneWidget);
    expect(find.text("复制"), findsOneWidget);
  });

  testWidgets(
    'chat stops following after scrolling up and returns via button',
    (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repository = _ChatRepository(site: site);
      await tester.pumpWidget(buildLiveRoomPage(repository: repository));
      await tester.pump();
      await tester.pump();

      final chatList = find.byType(ChatList);
      expect(chatList, findsOneWidget);

      for (var index = 0; index < 40; index++) {
        repository.danmaku.emitChat("消息 $index");
      }
      await tester.pump();
      await tester.pump();

      final scrollable = find.descendant(
        of: chatList,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable).position;

      // 新消息默认跟到底部。
      expect(position.pixels, closeTo(position.maxScrollExtent, 0.1));
      expect(find.byKey(const Key("chat_back_to_latest")), findsNothing);

      // 上滑看历史后不再自动跟随。
      await tester.drag(
        find.descendant(of: chatList, matching: find.byType(ListView)),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key("chat_back_to_latest")), findsOneWidget);

      final readingOffset = position.pixels;
      expect(readingOffset, lessThan(position.maxScrollExtent));

      repository.danmaku.emitChat("新消息");
      await tester.pump();
      await tester.pump();

      expect(position.pixels, closeTo(readingOffset, 0.1));
      expect(find.byKey(const Key("chat_back_to_latest")), findsOneWidget);

      await tester.tap(find.byKey(const Key("chat_back_to_latest")));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();

      expect(find.byKey(const Key("chat_back_to_latest")), findsNothing);
      expect(position.pixels, closeTo(position.maxScrollExtent, 0.1));

      // 回到底部后恢复自动跟随。
      repository.danmaku.emitChat("继续跟随");
      await tester.pump();
      await tester.pump();
      expect(position.pixels, closeTo(position.maxScrollExtent, 0.1));
    },
  );

  testWidgets('wheel scrolling up stops following the chat', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = _ChatRepository(site: site);
    await tester.pumpWidget(buildLiveRoomPage(repository: repository));
    await tester.pump();
    await tester.pump();

    final chatList = find.byType(ChatList);
    for (var index = 0; index < 40; index++) {
      repository.danmaku.emitChat("消息 $index");
    }
    await tester.pump();
    await tester.pump();

    final scrollable = find.descendant(
      of: chatList,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.1));

    // 滚轮 / 触摸板上滑没有 dragDetails，同样要退出跟随。
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    pointer.hover(
      tester.getCenter(
        find.descendant(of: chatList, matching: find.byType(ListView)),
      ),
    );
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -300)));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key("chat_back_to_latest")), findsOneWidget);
    final readingOffset = position.pixels;
    expect(readingOffset, lessThan(position.maxScrollExtent));

    repository.danmaku.emitChat("新消息");
    await tester.pump();
    await tester.pump();
    expect(position.pixels, closeTo(readingOffset, 0.1));
  });

  testWidgets('chat keeps history while scrolling and trims at the bottom', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = _ChatRepository(site: site);
    await tester.pumpWidget(buildLiveRoomPage(repository: repository));
    await tester.pump();
    await tester.pump();

    final chatList = find.byType(ChatList);
    final viewModel = Provider.of<LiveRoomViewModel>(
      tester.element(chatList),
      listen: false,
    );

    for (var index = 0; index < 260; index++) {
      repository.danmaku.emitChat("消息 $index");
    }
    await tester.pump();
    await tester.pump();

    expect(viewModel.messages.length, LiveRoomViewModel.chatMessageLimit);
    expect(
      viewModel.messages.first.content,
      "消息 ${260 - LiveRoomViewModel.chatMessageLimit}",
    );

    await tester.drag(
      find.descendant(of: chatList, matching: find.byType(ListView)),
      const Offset(0, 300),
    );
    await tester.pump();

    for (var index = 0; index < 20; index++) {
      repository.danmaku.emitChat("历史 $index");
    }
    await tester.pump();
    await tester.pump();

    // 看历史时头部消息不会被裁掉，只做上限保护。
    expect(viewModel.messages.length, 220);
    expect(
      viewModel.messages.first.content,
      "消息 ${260 - LiveRoomViewModel.chatMessageLimit}",
    );

    await tester.tap(find.byKey(const Key("chat_back_to_latest")));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    // 回到列表底部后再裁回上限。
    expect(viewModel.messages.length, LiveRoomViewModel.chatMessageLimit);
  });

  testWidgets('danmaku online sentinel does not overwrite real popularity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = _ChatRepository(site: site);
    await tester.pumpWidget(buildLiveRoomPage(repository: repository));
    await tester.pump();
    await tester.pump();

    final viewModel = Provider.of<LiveRoomViewModel>(
      tester.element(find.byType(ChatList)),
      listen: false,
    );
    expect(viewModel.online, 12345);

    repository.danmaku.emitOnline(1);
    await tester.pump();

    expect(viewModel.online, 12345);
  });

  testWidgets('chat cap trims a chunk instead of every message', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = _ChatRepository(site: site);
    await tester.pumpWidget(buildLiveRoomPage(repository: repository));
    await tester.pump();
    await tester.pump();

    final chatList = find.byType(ChatList);
    final viewModel = Provider.of<LiveRoomViewModel>(
      tester.element(chatList),
      listen: false,
    );

    for (var index = 0; index < LiveRoomViewModel.chatMessageLimit; index++) {
      repository.danmaku.emitChat("消息 $index");
    }
    await tester.pump();
    await tester.pump();
    expect(viewModel.messages.length, LiveRoomViewModel.chatMessageLimit);

    // 上滑看历史后不会再自动跟底。
    await tester.drag(
      find.descendant(of: chatList, matching: find.byType(ListView)),
      const Offset(0, 300),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key("chat_back_to_latest")), findsOneWidget);

    for (
      var index = 0;
      index < LiveRoomViewModel.chatMessageLimitUnpinned;
      index++
    ) {
      repository.danmaku.emitChat("历史 $index");
    }
    await tester.pump();
    await tester.pump();

    // 超过上限后一次裁掉一批，而不是每条消息都砍一条。
    expect(
      viewModel.messages.length,
      inInclusiveRange(
        LiveRoomViewModel.chatMessageLimitUnpinned -
            LiveRoomViewModel.chatTrimChunk +
            1,
        LiveRoomViewModel.chatMessageLimitUnpinned,
      ),
    );
    expect(find.byKey(const Key("chat_back_to_latest")), findsOneWidget);
  });

  testWidgets('info control button opens the info panel', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    await tester.tap(find.widgetWithText(TextButton, "信息"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(PanelHandle), findsOneWidget);
    expect(find.text("直播间信息"), findsOneWidget);
    expect(find.text("房间号"), findsOneWidget);
    expect(find.text("弹幕设置"), findsNothing);
  });

  testWidgets('settings tab shows danmaku settings', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    await tester.tap(find.widgetWithText(Tab, "设置"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("弹幕设置"), findsOneWidget);
    expect(find.text("默认开关"), findsNothing);

    await tester.tap(find.text("弹幕设置"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text("默认开关"), findsOneWidget);
    expect(find.text("显示区域"), findsOneWidget);
    expect(find.text("滚动速度"), findsOneWidget);
  });

  testWidgets('fullscreen puts the danmaku switch left of the live time', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildLiveRoomPage(
        displayPlatform: FakeLiveDisplayPlatform(
          supportsWindowFullscreen: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 全屏复用同一个图标开关，位于直播时长左侧。
    final time = tester.getRect(find.text("直播中"));
    final toggle = find.byIcon(Icons.subtitles_outlined);
    expect(toggle, findsOneWidget);
    expect(tester.getRect(toggle).right, lessThanOrEqualTo(time.left));

    await tester.runAsync(() async {
      await tester.tap(toggle);
      await DBService.instance.settingsBox.flush();
    });
    await tester.pump();

    expect(find.byIcon(Icons.subtitles_off_outlined), findsOneWidget);
    expect(DanmakuSettingsStore.instance.enabled, isFalse);
    // 底栏图标切换弹幕后给轻提示。
    expect(find.text("弹幕已关闭"), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byIcon(Icons.subtitles_off_outlined));
      await DBService.instance.settingsBox.flush();
    });
    await tester.pump();

    expect(find.byIcon(Icons.subtitles_outlined), findsOneWidget);
    expect(DanmakuSettingsStore.instance.enabled, isTrue);
    expect(find.text("弹幕已开启"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live time changes do not shift the danmaku switch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildLiveRoomPage(
        displayPlatform: FakeLiveDisplayPlatform(
          supportsWindowFullscreen: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final viewModel = Provider.of<LiveRoomViewModel>(
      tester.element(find.byType(LiveVideoArea)),
      listen: false,
    );
    final toggle = find.byIcon(Icons.subtitles_outlined);
    expect(toggle, findsOneWidget);

    viewModel.liveDurationNotifier.value = "00:00:09";
    await tester.pump();
    final baselineLeft = tester.getRect(toggle).left;

    for (final value in [
      "00:00:10",
      "11:11:11",
      "88:88:88",
      "08:59:59",
      "09:59:59",
      "10:00:00",
      "99:59:59",
    ]) {
      viewModel.liveDurationNotifier.value = value;
      await tester.pump();
      expect(
        tester.getRect(toggle).left,
        closeTo(baselineLeft, 0.01),
        reason: "直播时长 $value 变化后弹幕开关不应位移",
      );
    }

    // 字符数增加允许变宽，只验证布局仍正常。
    viewModel.liveDurationNotifier.value = "100:00:00";
    await tester.pump();
    expect(tester.takeException(), isNull);

    viewModel.liveDurationNotifier.value = "直播中";
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('danmaku settings stay expanded for the current room', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    await tester.tap(find.widgetWithText(Tab, "设置"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text("弹幕设置"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("显示区域"), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, "聊天"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("显示区域"), findsNothing);

    await tester.tap(find.widgetWithText(Tab, "设置"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text("显示区域"), findsOneWidget);
  });

  testWidgets('quality panel opens from control row', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLiveRoomPage());
    await tester.pump();

    await tester.tap(find.text("原画"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("选择画质"), findsOneWidget);
    expect(find.text("标清"), findsOneWidget);
  });

  testWidgets('follow tab switches the current room', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await DBService.instance.addFollow(
        FollowUser(
          id: "${site.id}_followed_room",
          roomId: "followed_room",
          siteId: site.id,
          userName: "关注测试主播",
          face: "",
          addTime: DateTime.now(),
        ),
      );
      FollowService.instance.load();
      FollowService.instance.list.single.liveStatus = 2;
    });

    final repository = FakeLiveRoomRepository(site: site);
    repository.resolveDetail = (roomId) {
      if (roomId == "followed_room") {
        return LiveRoomDetail(
          roomId: "followed_room",
          title: "关注测试直播间",
          cover: "",
          userName: "关注测试主播",
          userAvatar: "",
          online: 1,
          status: true,
          url: "https://live.bilibili.com/followed_room",
        );
      }
      return repository.detail;
    };

    await tester.pumpWidget(buildLiveRoomPage(repository: repository));
    await tester.pump();

    await tester.tap(find.widgetWithText(Tab, "切换"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("关注列表"), findsOneWidget);
    expect(find.text("播放历史"), findsOneWidget);
    final panelTabBar = tester.widget<TabBar>(
      find.ancestor(of: find.text("关注列表"), matching: find.byType(TabBar)).first,
    );
    expect(panelTabBar.dividerHeight, 0);
    expect(panelTabBar.dividerColor, Colors.transparent);
    await tester.tap(find.text("关注测试主播").last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("测试主播"), findsNothing);
    expect(find.text("关注测试主播"), findsWidgets);
  });

  testWidgets('generic panel shows the shared drag handle', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () {
                  showAppBottomPanel<void>(
                    context: context,
                    builder: (_) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text("面板内容"),
                    ),
                  );
                },
                child: const Text("打开面板"),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text("打开面板"));
    await tester.pumpAndSettle();

    expect(find.byType(PanelHandle), findsOneWidget);
    expect(find.text("面板内容"), findsOneWidget);
  });

  testWidgets(
    'live duration renders without clipping at 1.2x bold across layouts',
    (tester) async {
      const samples = [
        "00:00:09",
        "11:11:11",
        "88:88:88",
        "99:59:59",
        "100:00:00",
        "直播中",
        "轮播",
      ];

      Widget buildScaledPage({
        required Size size,
        FakeLiveDisplayPlatform? displayPlatform,
        required Key pageKey,
      }) {
        final fakeRepository = FakeLiveRoomRepository(site: site);
        final playbackController = LivePlaybackController(
          site: site,
          roomId: room.roomId,
          repository: fakeRepository,
          createPlayer: false,
        );
        return testApp(
          MediaQuery(
            key: pageKey,
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.2),
              boldText: true,
            ),
            child: LiveRoomPage(
              site: site,
              room: room,
              trackVisit: false,
              repository: fakeRepository,
              playback: playbackController,
              displayPlatform: displayPlatform ?? FakeLiveDisplayPlatform(),
              gesturePlatform: FakeLiveGesturePlatform(),
              screenAwakePlatform: FakeLiveScreenAwakePlatform(),
            ),
          ),
        );
      }

      Future<void> verifySamples(String layoutName) async {
        final element = tester.element(find.byType(LiveVideoArea));
        expect(MediaQuery.boldTextOf(element), isTrue);
        expect(MediaQuery.textScalerOf(element).scale(16), closeTo(19.2, 0.01));
        final viewModel = Provider.of<LiveRoomViewModel>(
          element,
          listen: false,
        );
        double? eightDigitWidth;
        for (final sample in samples) {
          viewModel.liveDurationNotifier.value = sample;
          await tester.pump();
          final durationFinder = find.byType(LiveDurationText);
          expect(durationFinder, findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: durationFinder,
              matching: find.byType(RichText),
            ),
          );
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: "$layoutName 下 $sample 不应溢出单行",
          );
          expect(
            paragraph.size.width,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
            ),
            reason: "$layoutName 下 $sample 宽度不足导致裁切",
          );
          expect(
            paragraph.size.height,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicHeight(double.infinity) - 0.01,
            ),
            reason: "$layoutName 下 $sample 高度不足导致裁切",
          );
          if (sample.length == 8 && sample.contains(':')) {
            final width = tester.getSize(durationFinder).width;
            eightDigitWidth ??= width;
            expect(
              width,
              closeTo(eightDigitWidth, 0.01),
              reason: "$layoutName 下同位数时长 $sample 宽度应保持稳定",
            );
          }
          expect(
            tester.takeException(),
            isNull,
            reason: "$layoutName 下 $sample 不应产生布局异常",
          );
        }
      }

      addTearDown(tester.view.reset);

      // 1. 竖屏窄屏 (360x800) + 1.2x + boldText
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        buildScaledPage(
          size: const Size(360, 800),
          pageKey: const Key('scaled_portrait'),
        ),
      );
      await tester.pump();
      await verifySamples("竖屏窄屏");

      // 2. 宽屏桌面 (1200x800) + 1.2x + boldText
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        buildScaledPage(
          size: const Size(1200, 800),
          displayPlatform: FakeLiveDisplayPlatform(
            supportsWindowFullscreen: true,
          ),
          pageKey: const Key('scaled_wide'),
        ),
      );
      await tester.pump();
      await verifySamples("宽屏桌面");

      // 3. 全屏 (900x600) + 1.2x + boldText
      tester.view.physicalSize = const Size(900, 600);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        buildScaledPage(
          size: const Size(900, 600),
          displayPlatform: FakeLiveDisplayPlatform(
            supportsWindowFullscreen: false,
          ),
          pageKey: const Key('scaled_fullscreen'),
        ),
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.fullscreen));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await verifySamples("全屏");
    },
  );
}
