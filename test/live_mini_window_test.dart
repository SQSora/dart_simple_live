import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/display/live_mini_window_platform.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

class _MiniTestPlayback extends LivePlaybackController {
  _MiniTestPlayback({
    required super.site,
    required super.roomId,
    required super.repository,
  }) : super(createPlayer: false);

  bool _playing = true;

  @override
  bool get playing => _playing;

  @override
  bool get notLive => false;

  @override
  String? get error => null;

  @override
  bool get hasVideo => true;

  @override
  bool get isVertical => false;

  void setPlaying(bool value) {
    if (_playing == value) {
      return;
    }
    _playing = value;
    notifyListeners();
  }

  @override
  void togglePlay() {
    setPlaying(!_playing);
  }
}

void main() {
  final site = Sites.allSites["bilibili"]!;
  final room = LiveRoomItem(
    roomId: "mini_room",
    title: "小窗测试",
    cover: "",
    userName: "测试主播",
  );

  setUpAll(() async {
    await initTestHive();
  });

  setUp(() async {
    await clearTestData();
  });

  tearDownAll(() async {
    await closeTestHive();
  });

  Widget buildPage({
    required FakeLiveMiniWindowPlatform platform,
    required _MiniTestPlayback playback,
    required FakeBackgroundPlaybackPlatform background,
    FakeLiveRoomRepository? repository,
    FakeLiveDisplayPlatform? displayPlatform,
    FakeLiveScreenAwakePlatform? screenAwakePlatform,
  }) {
    final fakeRepository = repository ?? FakeLiveRoomRepository(site: site);
    return testApp(
      LiveRoomPage(
        site: site,
        room: room,
        trackVisit: false,
        repository: fakeRepository,
        playback: playback,
        displayPlatform: displayPlatform ?? FakeLiveDisplayPlatform(),
        gesturePlatform: FakeLiveGesturePlatform(),
        screenAwakePlatform:
            screenAwakePlatform ?? FakeLiveScreenAwakePlatform(),
        backgroundPlaybackPlatform: background,
        miniWindowPlatform: platform,
      ),
    );
  }

  _MiniTestPlayback createPlayback(FakeLiveRoomRepository repository) {
    return _MiniTestPlayback(
      site: site,
      roomId: room.roomId,
      repository: repository,
    );
  }

  testWidgets("arms auto enter only when the setting is enabled", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(platform.autoEnterEnabled, isFalse);

    await tester.runAsync(() async {
      LiveRoomSettingsStore.instance.setPipOnBackground(true);
    });
    await tester.pump();

    expect(platform.autoEnterEnabled, isTrue);
    expect(platform.aspectRatio, closeTo(16 / 9, 0.001));

    await tester.runAsync(() async {
      LiveRoomSettingsStore.instance.setPipOnBackground(false);
    });
    await tester.pump();

    expect(platform.autoEnterEnabled, isFalse);
  });

  testWidgets("active mini window shows video only", (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text("聊天"), findsOneWidget);

    platform.emitActive(true);
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key("live_mini_page")), findsOneWidget);
    expect(find.byKey(const Key("live_mini_view")), findsOneWidget);
    expect(find.text("聊天"), findsNothing);
    expect(find.text("设置"), findsNothing);

    platform.emitActive(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const Key("live_mini_page")), findsNothing);
    expect(find.text("聊天"), findsOneWidget);
    // 平台通道事件晚于生命周期回调时（已回到 resumed）不能再判定成关闭小窗。
    expect(playback.playing, isTrue);
  });

  testWidgets("control bar starts the mini window manually", (tester) async {
    // 竖屏内嵌底栏不显示小窗按钮，横屏才显示。
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(
      find.byIcon(Icons.picture_in_picture_alt_outlined),
    );
    await tester.pump();

    expect(platform.enterCount, 1);
  });

  testWidgets("mini button shows in portrait, danmaku switch needs landscape", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    // 竖屏内嵌：小窗按钮始终显示，弹幕开关只在横屏 / 全屏出现。
    expect(find.byIcon(Icons.picture_in_picture_alt_outlined), findsOneWidget);
    expect(find.byIcon(Icons.subtitles_outlined), findsNothing);

    // 横屏内嵌：弹幕开关也出现。
    tester.view.physicalSize = const Size(900, 400);
    await tester.pump();

    expect(find.byIcon(Icons.picture_in_picture_alt_outlined), findsOneWidget);
    expect(find.byIcon(Icons.subtitles_outlined), findsOneWidget);
  });

  testWidgets("auto enter stays armed in system fullscreen and returns", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    final display = FakeLiveDisplayPlatform();
    final screenAwake = FakeLiveScreenAwakePlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
        displayPlatform: display,
        screenAwakePlatform: screenAwake,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.runAsync(() async {
      LiveRoomSettingsStore.instance.setPipOnBackground(true);
    });
    await tester.pump();
    expect(platform.autoEnterEnabled, isTrue);

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 系统全屏下仍然保持自动进入小窗。
    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    expect(platform.autoEnterEnabled, isTrue);
    expect(screenAwake.enabled, isTrue);

    platform.emitActive(true);
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key("live_mini_view")), findsOneWidget);
    // 小窗期间不再持有屏幕常亮。
    expect(screenAwake.enabled, isFalse);

    platform.emitActive(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 展开回应用后回到原来的全屏布局，并重新落一次全屏状态。
    expect(find.byKey(const Key("live_mini_view")), findsNothing);
    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    expect(display.enterSystemFullscreenCount, greaterThanOrEqualTo(2));
    expect(platform.autoEnterEnabled, isTrue);
  });

  testWidgets("leaving the room disarms auto enter", (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.runAsync(() async {
      LiveRoomSettingsStore.instance.setPipOnBackground(true);
    });
    await tester.pump();
    expect(platform.autoEnterEnabled, isTrue);

    // 退出直播间后不能在其它页面切后台时继续进入画中画。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(platform.autoEnterEnabled, isFalse);
  });

  testWidgets("window fullscreen keeps the mini button available", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform(
      mode: LiveMiniWindowMode.desktopWindow,
    );
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fit_screen_outlined));
    await tester.pump();

    expect(find.byIcon(Icons.fit_screen_rounded), findsOneWidget);
    expect(find.byIcon(Icons.picture_in_picture_alt_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.picture_in_picture_alt_outlined));
    await tester.pump();

    expect(platform.enterCount, 1);
  });

  testWidgets("system fullscreen keeps the mini button available", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    expect(find.byIcon(Icons.picture_in_picture_alt_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.picture_in_picture_alt_outlined));
    await tester.pump();

    expect(platform.enterCount, 1);
  });

  testWidgets("desktop mini window from window fullscreen returns to the room", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform(
      mode: LiveMiniWindowMode.desktopWindow,
    );
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    // 窗口全屏下点小窗：进入前先退回直播间布局。
    await tester.tap(find.byIcon(Icons.fit_screen_outlined));
    await tester.pump();
    expect(find.byIcon(Icons.fit_screen_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.picture_in_picture_alt_outlined));
    await tester.pump();
    await tester.pump();

    expect(platform.enterCount, 1);
    expect(find.byKey(const Key("live_mini_page")), findsOneWidget);

    // 关闭小窗后从任务栏恢复：回到直播间页面而不是窗口全屏。
    await _hoverMiniWindow(tester);
    await tester.tap(find.byTooltip("关闭"));
    await tester.pump();
    platform.completeClose();
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key("live_mini_page")), findsNothing);
    expect(find.widgetWithText(Tab, "聊天"), findsOneWidget);
    expect(find.byIcon(Icons.fit_screen_rounded), findsNothing);
  });

  testWidgets("desktop mini window exits system fullscreen first", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform(
      mode: LiveMiniWindowMode.desktopWindow,
    );
    final display = FakeLiveDisplayPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
        displayPlatform: display,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);

    await tester.tap(find.byIcon(Icons.picture_in_picture_alt_outlined));
    await tester.pump();
    await tester.pump();

    // 进入小窗前先退出系统全屏，避免在全屏窗口上改尺寸。
    expect(display.exitSystemFullscreenCount, 1);
    expect(find.byKey(const Key("live_mini_page")), findsOneWidget);

    await _hoverMiniWindow(tester);
    await tester.tap(find.byTooltip("关闭"));
    await tester.pump();
    platform.completeClose();
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key("live_mini_page")), findsNothing);
    expect(find.widgetWithText(Tab, "聊天"), findsOneWidget);
    expect(find.byIcon(Icons.fullscreen_exit), findsNothing);
  });

  testWidgets("closing the mini window in background stops playback", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    platform.emitActive(true);
    await tester.pump();
    await tester.pump();
    expect(playback.playing, isTrue);

    // 进入画中画只到 inactive；关闭小窗后系统才走到 hidden / paused。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();

    platform.emitActive(false);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(playback.playing, isFalse);
  });

  testWidgets("expanding the mini window keeps playback running", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform();
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    platform.emitActive(true);
    await tester.pump();
    await tester.pump();

    // 进入画中画后先是 inactive，展开回应用会收到 resumed。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    platform.emitActive(false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(playback.playing, isTrue);

    // 展开判定已消费，之后真正退到后台不能再被当成“关闭小窗”。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(playback.playing, isTrue);
  });

  testWidgets("desktop close keeps the mini layout until the window restores", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform(
      mode: LiveMiniWindowMode.desktopWindow,
    );
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    platform.emitActive(true);
    await tester.pump();
    await tester.pump();

    await _hoverMiniWindow(tester);
    await tester.tap(find.byTooltip("关闭"));
    await tester.pump();
    await tester.pump();

    expect(platform.closeCount, 1);
    expect(platform.exitCount, 0);
    expect(playback.playing, isFalse);
    // 窗口最小化期间仍保持小窗布局，避免内嵌页面在最小化尺寸下重建。
    expect(find.byKey(const Key("live_mini_page")), findsOneWidget);

    platform.completeClose();
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key("live_mini_page")), findsNothing);
  });

  testWidgets("desktop toolbar reloads the live room", (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform(
      mode: LiveMiniWindowMode.desktopWindow,
    );
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    platform.emitActive(true);
    await tester.pump();
    await tester.pump();

    final before = repository.detailRequests;
    await _hoverMiniWindow(tester);
    await tester.tap(find.byTooltip("重新加载"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repository.detailRequests, greaterThan(before));
  });

  testWidgets("desktop toolbar play button toggles playback", (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLiveRoomRepository(site: site);
    final playback = createPlayback(repository);
    final platform = FakeLiveMiniWindowPlatform(
      mode: LiveMiniWindowMode.desktopWindow,
    );
    final background = FakeBackgroundPlaybackPlatform();
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      buildPage(
        platform: platform,
        playback: playback,
        background: background,
        repository: repository,
      ),
    );
    await tester.pump();
    await tester.pump();

    platform.emitActive(true);
    await tester.pump();
    await tester.pump();

    await _hoverMiniWindow(tester);
    expect(find.byTooltip("暂停"), findsOneWidget);

    await tester.tap(find.byTooltip("暂停"));
    await tester.pump();

    expect(playback.playing, isFalse);
    expect(find.byTooltip("播放"), findsOneWidget);
  });
}

Future<void> _hoverMiniWindow(WidgetTester tester) async {
  final center = tester.getCenter(find.byKey(const Key("live_mini_view")));
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: center + const Offset(-40, -40));
  addTearDown(mouse.removePointer);
  await mouse.moveTo(center);
  await tester.pump();
}
