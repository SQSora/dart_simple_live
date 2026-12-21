import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_video_area.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'support/app_harness.dart';

/// 真实拉流冒烟测试，需要网络和可用的哔哩哔哩直播间。
///
/// fvm flutter test integration_test/live_stream_smoke_test.dart -d emulator-5554
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(initIntegrationApp);
  setUp(() async {
    await resetIntegrationData();
  });
  tearDownAll(closeIntegrationApp);

  testWidgets('bilibili room 6 reaches playing state', (tester) async {
    await pumpApp(tester);
    LiveRoomSettingsStore.instance.setBackgroundPlayback(false);
    final site = Sites.allSites["bilibili"]!;
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator.push(
      MaterialPageRoute(
        builder: (_) => LiveRoomPage(
          site: site,
          room: LiveRoomItem(
            roomId: "6",
            title: "哔哩哔哩直播",
            cover: "",
            userName: "",
          ),
          trackVisit: false,
          gesturePlatform: FakeLiveGesturePlatform(),
        ),
      ),
    );
    await tester.pump();

    LivePlaybackController? playback;
    for (var attempt = 0; attempt < 80; attempt++) {
      await tester.pump(const Duration(milliseconds: 500));
      final area = find.byType(LiveVideoArea, skipOffstage: false);
      if (area.evaluate().isEmpty) {
        continue;
      }
      playback ??= Provider.of<LivePlaybackController>(
        tester.element(area.first),
        listen: false,
      );
      if (playback.playing || playback.error != null) {
        break;
      }
    }

    expect(playback, isNotNull);
    debugPrint(
      "REAL_STREAM lines=${playback!.lines.length} "
      "quality=${playback.qualityLabel} "
      "playing=${playback.playing} "
      "loading=${playback.loading} "
      "error=${playback.error}",
    );
    expect(playback.videoController, isNotNull);
    expect(playback.lines, isNotEmpty);
    expect(playback.error, isNull);
    expect(playback.playing, isTrue);

    final player = playback.player!;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 1));
    expect(player.state.playing, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(player.state.playing, isTrue);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
