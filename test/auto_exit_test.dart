import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/mine/settings/auto_exit_settings_page.dart';
import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(() async {
    await initTestHive();
  });

  setUp(() async {
    await clearTestData();
  });

  tearDownAll(() async {
    await closeTestHive();
  });

  test("auto exit settings persist", () async {
    final store = AutoExitSettingsStore.instance;
    await store.init(DBService.instance.settingsBox);
    expect(store.enabled, isFalse);
    expect(store.durationMinutes, AutoExitSettingsStore.defaultMinutes);
    expect(store.roomDurationMinutes, AutoExitSettingsStore.defaultMinutes);

    await store.setEnabled(true);
    await store.setDurationMinutes(90);
    await store.setRoomDurationMinutes(30);
    await store.init(DBService.instance.settingsBox);
    expect(store.enabled, isTrue);
    expect(store.durationMinutes, 90);
    expect(store.roomDurationMinutes, 30);

    await store.reset();
    expect(store.enabled, isFalse);
    expect(store.durationMinutes, AutoExitSettingsStore.defaultMinutes);
  });

  test("auto exit durations are clamped to the time picker range", () async {
    final box = DBService.instance.settingsBox;
    await box.put(AutoExitSettingsStore.durationKey, 99999);
    await box.put(AutoExitSettingsStore.roomDurationKey, -5);
    final store = AutoExitSettingsStore.instance;
    await store.init(box);

    expect(store.durationMinutes, AutoExitSettingsStore.maxMinutes);
    expect(store.roomDurationMinutes, AutoExitSettingsStore.defaultMinutes);

    await store.setDurationMinutes(99999);
    expect(store.durationMinutes, AutoExitSettingsStore.maxMinutes);
    await store.setRoomDurationMinutes(99999);
    expect(store.roomDurationMinutes, AutoExitSettingsStore.maxMinutes);
  });

  testWidgets("auto exit settings page shows duration when enabled", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await AutoExitSettingsStore.instance.setEnabled(true);
      await AutoExitSettingsStore.instance.setDurationMinutes(90);
      await DBService.instance.settingsBox.flush();
    });
    await tester.pumpWidget(testApp(const AutoExitSettingsPage()));
    await tester.pump();

    expect(find.text("启用定时关闭"), findsOneWidget);
    expect(find.textContaining("1小时30分钟"), findsOneWidget);
  });

  testWidgets("global auto exit starts a countdown and expires", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await AutoExitSettingsStore.instance.setEnabled(true);
      await AutoExitSettingsStore.instance.setDurationMinutes(1);
      await DBService.instance.settingsBox.flush();
    });

    var expired = false;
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
      autoExitStore: AutoExitSettingsStore.instance,
      onAutoExitExpired: () {
        expired = true;
      },
    );

    expect(viewModel.autoExitEnabled, isTrue);
    expect(viewModel.autoExitRemainingNotifier.value, 60);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 59));
    expect(expired, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(expired, isTrue);

    viewModel.dispose();
    playback.dispose();
  });

  testWidgets("close once stops only the current room countdown", (
    tester,
  ) async {
    var expired = false;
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
      autoExitStore: AutoExitSettingsStore.instance,
      onAutoExitExpired: () {
        expired = true;
      },
    );

    await tester.runAsync(() async {
      await viewModel.setAutoExitMinutes(1);
    });
    viewModel.setAutoExitEnabled(true);
    expect(viewModel.autoExitEnabled, isTrue);

    viewModel.closeAutoExitForCurrentRoom();
    expect(viewModel.autoExitEnabled, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 61));
    expect(expired, isFalse);

    viewModel.dispose();
    playback.dispose();
  });

  testWidgets("expired auto exit dialog can close only the current countdown", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await AutoExitSettingsStore.instance.setEnabled(true);
      await AutoExitSettingsStore.instance.setDurationMinutes(1);
      await DBService.instance.settingsBox.flush();
    });

    var exited = false;
    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site: site);
    final playback = LivePlaybackController(
      site: site,
      roomId: "test_room",
      repository: repository,
      createPlayer: false,
    );
    await tester.pumpWidget(
      testApp(
        LiveRoomPage(
          site: site,
          room: LiveRoomItem(
            roomId: "test_room",
            title: "测试直播间",
            cover: "",
            userName: "测试主播",
          ),
          repository: repository,
          playback: playback,
          trackVisit: false,
          autoLoad: false,
          screenAwakePlatform: FakeLiveScreenAwakePlatform(),
          exitApp: () async {
            exited = true;
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text("关闭一次"), findsOneWidget);
    expect(find.text("退出"), findsOneWidget);
    expect(find.text("延迟"), findsOneWidget);
    expect(find.textContaining("后将自动退出"), findsOneWidget);

    await tester.tap(find.text("关闭一次"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("本次直播间的定时关闭已停止"), findsOneWidget);
    expect(exited, isFalse);
    await tester.pump(const Duration(seconds: 3));

    await tester.pumpWidget(const SizedBox.shrink());
    playback.dispose();
  });

  testWidgets("expired auto exit dialog exits when user does nothing", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await AutoExitSettingsStore.instance.setEnabled(true);
      await AutoExitSettingsStore.instance.setDurationMinutes(1);
      await DBService.instance.settingsBox.flush();
    });

    var exited = false;
    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site: site);
    final playback = LivePlaybackController(
      site: site,
      roomId: "test_room",
      repository: repository,
      createPlayer: false,
    );
    await tester.pumpWidget(
      testApp(
        LiveRoomPage(
          site: site,
          room: LiveRoomItem(
            roomId: "test_room",
            title: "测试直播间",
            cover: "",
            userName: "测试主播",
          ),
          repository: repository,
          playback: playback,
          trackVisit: false,
          autoLoad: false,
          screenAwakePlatform: FakeLiveScreenAwakePlatform(),
          exitApp: () async {
            exited = true;
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining("秒后将自动退出"), findsOneWidget);
    await tester.pump(const Duration(seconds: 29));
    expect(exited, isFalse);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(exited, isTrue);
    expect(find.text("关闭一次"), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    playback.dispose();
  });

  testWidgets("expired auto exit dialog exits through the exit button", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await AutoExitSettingsStore.instance.setEnabled(true);
      await AutoExitSettingsStore.instance.setDurationMinutes(1);
      await DBService.instance.settingsBox.flush();
    });

    var exited = false;
    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site: site);
    final playback = LivePlaybackController(
      site: site,
      roomId: "test_room",
      repository: repository,
      createPlayer: false,
    );
    await tester.pumpWidget(
      testApp(
        LiveRoomPage(
          site: site,
          room: LiveRoomItem(
            roomId: "test_room",
            title: "测试直播间",
            cover: "",
            userName: "测试主播",
          ),
          repository: repository,
          playback: playback,
          trackVisit: false,
          autoLoad: false,
          screenAwakePlatform: FakeLiveScreenAwakePlatform(),
          exitApp: () async {
            exited = true;
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text("退出"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(exited, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    playback.dispose();
  });
}
