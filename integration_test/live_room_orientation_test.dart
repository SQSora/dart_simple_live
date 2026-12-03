import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/display/live_display_platform.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_video_area.dart';

import 'support/app_harness.dart';

class _HorizontalPlayback extends LivePlaybackController {
  _HorizontalPlayback({
    required super.site,
    required super.roomId,
    required super.repository,
  }) : super(createPlayer: false);

  @override
  bool get isVertical => false;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initIntegrationApp();
  });

  tearDownAll(() async {
    await closeIntegrationApp();
  });

  setUp(() async {
    await resetIntegrationData();
  });

  tearDown(() async {
    await resetIntegrationData();
  });

  Future<void> doubleTapVideo(WidgetTester tester) async {
    final center = tester.getCenter(find.byType(LiveVideoArea));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<Size> waitForOrientation(
    WidgetTester tester, {
    required bool landscape,
  }) async {
    final view = tester.binding.platformDispatcher.views.first;
    final deadline = DateTime.now().add(const Duration(seconds: 8));
    while (DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 200));
      final size = view.physicalSize;
      if ((size.width > size.height) == landscape) {
        return size;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return view.physicalSize;
  }

  testWidgets('double tap follows landscape stream orientation', (
    tester,
  ) async {
    if (!Platform.isAndroid) {
      return;
    }

    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site);
    final playback = _HorizontalPlayback(
      site: site,
      roomId: "test_room",
      repository: repository,
    );
    addTearDown(playback.dispose);

    await pumpApp(tester);
    await pushFakeLiveRoom(
      tester,
      playback: playback,
      displayPlatform: SystemLiveDisplayPlatform(),
    );
    await tester.pump(const Duration(seconds: 1));

    await doubleTapVideo(tester);
    final landscape = await waitForOrientation(tester, landscape: true);
    expect(landscape.width, greaterThan(landscape.height));

    await doubleTapVideo(tester);
    final portrait = await waitForOrientation(tester, landscape: false);
    expect(portrait.height, greaterThan(portrait.width));
  });

  testWidgets('vertical stream stays in portrait fullscreen', (tester) async {
    if (!Platform.isAndroid) {
      return;
    }

    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site);
    final playback = StaticPlaybackStub(
      site: site,
      roomId: "test_room",
      repository: repository,
    );
    addTearDown(playback.dispose);

    await pumpApp(tester);
    await pushFakeLiveRoom(
      tester,
      playback: playback,
      displayPlatform: SystemLiveDisplayPlatform(),
    );
    await tester.pump(const Duration(seconds: 1));

    await doubleTapVideo(tester);
    final size = await waitForOrientation(tester, landscape: false);
    expect(size.height, greaterThan(size.width));

    await doubleTapVideo(tester);
  });
}
