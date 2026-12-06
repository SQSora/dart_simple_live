import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/live_room/display/live_display_platform.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/live_room/models/chat_message.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/widgets/chat_list.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_control_row.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_room_header.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_video_area.dart';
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
      expect(content, const Rect.fromLTRB(44, 44, 856, 579));
      expect(tester.takeException(), isNull);
    },
  );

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

  testWidgets('fullscreen keeps screen awake only while playing', (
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
    expect(awake.enabled, isFalse);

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
    expect(awake.enabled, isFalse);
  });

  testWidgets('system fullscreen keeps screen awake and releases on exit', (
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
}
