import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_video_area.dart';

import 'support/app_harness.dart';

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

  testWidgets('fullscreen controls stay in the device safe area', (
    tester,
  ) async {
    await pumpApp(tester);
    await pushFakeLiveRoom(
      tester,
      displayPlatform: FakeLiveDisplayPlatform(supportsWindowFullscreen: false),
    );

    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final videoContext = tester.element(find.byType(LiveVideoArea));
    final mediaQuery = MediaQuery.of(videoContext);
    final safe = EdgeInsets.fromLTRB(
      math.max(mediaQuery.padding.left, mediaQuery.viewPadding.left),
      math.max(mediaQuery.padding.top, mediaQuery.viewPadding.top),
      math.max(mediaQuery.padding.right, mediaQuery.viewPadding.right),
      mediaQuery.padding.bottom,
    );
    final size = MediaQuery.sizeOf(videoContext);
    debugPrint("NOTCH size=$size safe=$safe");

    final back = tester.getRect(find.byIcon(Icons.arrow_back));
    final playFinder = find.byIcon(Icons.pause).evaluate().isNotEmpty
        ? find.byIcon(Icons.pause)
        : find.byIcon(Icons.play_arrow);
    final play = tester.getRect(playFinder);
    final exit = tester.getRect(find.byIcon(Icons.fullscreen_exit));

    expect(back.left, greaterThanOrEqualTo(safe.left));
    expect(back.top, greaterThanOrEqualTo(safe.top));
    expect(play.left, greaterThanOrEqualTo(safe.left));
    expect(play.bottom, lessThanOrEqualTo(size.height - safe.bottom));
    expect(exit.right, lessThanOrEqualTo(size.width - safe.right));
    expect(tester.takeException(), isNull);
  });
}
