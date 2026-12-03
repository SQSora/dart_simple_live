import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(() async {
    await initTestHive();
  });

  tearDownAll(() async {
    await closeTestHive();
  });

  setUp(() async {
    await clearTestData();
  });

  testWidgets('resuming the app resumes the danmaku controller', (
    tester,
  ) async {
    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site: site);
    final playback = LivePlaybackController(
      site: site,
      roomId: "test_room",
      repository: repository,
      createPlayer: false,
    );
    final viewModel = LiveRoomViewModel(
      site: site,
      room: LiveRoomItem(
        roomId: "test_room",
        title: "测试直播间",
        cover: "",
        userName: "测试主播",
      ),
      playback: playback,
      repository: repository,
      autoLoad: false,
    );
    addTearDown(() {
      viewModel.dispose();
      playback.dispose();
    });

    var resumeCount = 0;
    viewModel.initDanmakuController(
      DanmakuController(
        onAddDanmaku: (_) {},
        onUpdateOption: (_) {},
        onPause: () {},
        onResume: () => resumeCount++,
        onClear: () {},
      ),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    expect(resumeCount, 1);
  });

  testWidgets('detaching the danmaku screen stops option updates', (
    tester,
  ) async {
    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site: site);
    final playback = LivePlaybackController(
      site: site,
      roomId: "test_room",
      repository: repository,
      createPlayer: false,
    );
    final viewModel = LiveRoomViewModel(
      site: site,
      room: LiveRoomItem(
        roomId: "test_room",
        title: "测试直播间",
        cover: "",
        userName: "测试主播",
      ),
      playback: playback,
      repository: repository,
      autoLoad: false,
      trackVisit: false,
      settingsStore: DanmakuSettingsStore(),
    );
    addTearDown(() {
      viewModel.dispose();
      playback.dispose();
    });

    var updates = 0;
    final controller = DanmakuController(
      onAddDanmaku: (_) {},
      onUpdateOption: (_) => updates++,
      onPause: () {},
      onResume: () {},
      onClear: () {},
    );
    viewModel.initDanmakuController(controller);

    viewModel.setDanmakuFontSize(18);
    expect(updates, 1);

    viewModel.detachDanmakuController(controller);
    viewModel.setDanmakuFontSize(20);
    expect(updates, 1);
  });

  testWidgets('live duration falls back when the platform has no show time', (
    tester,
  ) async {
    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site: site);
    final playback = LivePlaybackController(
      site: site,
      roomId: "test_room",
      repository: repository,
      createPlayer: false,
    );
    final viewModel = LiveRoomViewModel(
      site: site,
      room: LiveRoomItem(
        roomId: "test_room",
        title: "测试直播间",
        cover: "",
        userName: "测试主播",
      ),
      playback: playback,
      repository: repository,
      autoLoad: false,
      trackVisit: false,
      settingsStore: DanmakuSettingsStore(),
    );
    addTearDown(() {
      viewModel.dispose();
      playback.dispose();
    });

    await viewModel.load();

    expect(viewModel.liveDuration, "直播中");
  });
}
