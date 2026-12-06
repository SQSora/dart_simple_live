import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/models/chat_message.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/widgets/chat_list.dart';
import 'package:simple_live_app/modules/mine/mine_page.dart';
import 'package:simple_live_app/modules/mine/settings/live_room_settings_page.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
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

  test("live room settings persist and reset", () async {
    final store = LiveRoomSettingsStore.instance;
    expect(store.chatBubbleStyle, isTrue);
    store.setHardwareDecode(false);
    store.setCompatibilityMode(true);
    store.setBackgroundPlayback(false);
    store.setPipOnBackground(true);
    store.setPipShowDanmaku(false);
    store.setForceHttps(true);
    store.setScaleMode(3);
    store.setAutoFullScreen(true);
    store.setQualityLevel(2);
    store.setQualityLevelCellular(0);
    store.setChatTextSize(20);
    store.setChatTextGap(8);
    store.setChatBubbleStyle(false);
    store.addShieldKeyword("剧透");
    store.addShieldKeyword(r"/\d+/");
    await DBService.instance.settingsBox.flush();

    await store.init(DBService.instance.settingsBox);
    expect(store.hardwareDecode, isFalse);
    expect(store.compatibilityMode, isTrue);
    expect(store.backgroundPlayback, isFalse);
    expect(store.pipOnBackground, isTrue);
    expect(store.pipShowDanmaku, isFalse);
    expect(store.forceHttps, isTrue);
    expect(store.scaleMode, 3);
    expect(store.autoFullScreen, isTrue);
    expect(store.qualityLevel, 2);
    expect(store.qualityLevelCellular, 0);
    expect(store.chatTextSize, 20);
    expect(store.chatTextGap, 8);
    expect(store.chatBubbleStyle, isFalse);
    expect(store.shieldKeywords, ["剧透", r"/\d+/"]);

    await store.reset();
    expect(store.hardwareDecode, isTrue);
    expect(store.compatibilityMode, isFalse);
    expect(store.backgroundPlayback, isTrue);
    expect(store.pipOnBackground, isFalse);
    expect(store.pipShowDanmaku, isTrue);
    expect(store.scaleMode, 0);
    expect(store.qualityLevel, 1);
    expect(store.chatTextSize, 14);
    expect(store.chatBubbleStyle, isTrue);
    expect(store.shieldKeywords, isEmpty);
  });

  test("shield keywords support plain text and regex", () {
    final store = LiveRoomSettingsStore.instance;

    expect(store.addShieldKeyword("广告"), isTrue);
    expect(store.addShieldKeyword(r"/\d+/"), isTrue);
    expect(store.shouldShield("这是广告"), isTrue);
    expect(store.shouldShield("123"), isTrue);
    expect(store.shouldShield("正常消息"), isFalse);
    expect(store.addShieldKeyword("/[/"), isFalse);

    store.removeShieldKeyword("广告");
    expect(store.shouldShield("这是广告"), isFalse);
    expect(store.shouldShield("456"), isTrue);

    store.clearShieldKeywords();
    expect(store.shouldShield("456"), isFalse);
  });

  test("quality level maps to a quality index", () {
    expect(LiveRoomSettingsStore.qualityIndexForLength(3, 2), 0);
    expect(LiveRoomSettingsStore.qualityIndexForLength(3, 1), 1);
    expect(LiveRoomSettingsStore.qualityIndexForLength(3, 0), 2);
    expect(LiveRoomSettingsStore.qualityIndexForLength(1, 0), 0);
  });

  test("scale mode maps to video fit and aspect ratio", () {
    final store = LiveRoomSettingsStore.instance;

    store.setScaleMode(0);
    expect(store.videoFit, BoxFit.contain);
    expect(store.videoAspectRatio, isNull);

    store.setScaleMode(1);
    expect(store.videoFit, BoxFit.fill);

    store.setScaleMode(2);
    expect(store.videoFit, BoxFit.cover);

    store.setScaleMode(3);
    expect(store.videoFit, BoxFit.contain);
    expect(store.videoAspectRatio, 16 / 9);

    store.setScaleMode(4);
    expect(store.videoAspectRatio, 4 / 3);
  });

  test("video configuration uses compatibility mode on Android", () {
    final compatibility = LivePlaybackController.buildVideoConfiguration(
      isAndroid: true,
      compatibilityMode: true,
      hardwareDecode: true,
    );
    expect(compatibility.vo, "mediacodec_embed");
    expect(compatibility.hwdec, "mediacodec");

    final normal = LivePlaybackController.buildVideoConfiguration(
      isAndroid: true,
      compatibilityMode: false,
      hardwareDecode: false,
    );
    expect(normal.enableHardwareAcceleration, isFalse);
    expect(normal.vo, isNull);
  });

  test("force https rewrites the current play url", () async {
    final site = Sites.supportSites.first;
    final repository = FakeLiveRoomRepository(
      site: site,
      playUrl: LivePlayUrl(urls: const ["http://example.com/test.flv"]),
    );
    final controller = LivePlaybackController(
      site: site,
      roomId: "https_room",
      repository: repository,
      createPlayer: false,
    );
    addTearDown(controller.dispose);

    LiveRoomSettingsStore.instance.setForceHttps(true);
    await controller.attach(repository.detail);

    expect(controller.currentUrl, "https://example.com/test.flv");
  });

  test("default quality uses the middle quality", () async {
    final site = Sites.supportSites.first;
    final repository = FakeLiveRoomRepository(site: site);
    final controller = LivePlaybackController(
      site: site,
      roomId: "quality_room",
      repository: repository,
      createPlayer: false,
    );
    addTearDown(controller.dispose);

    await controller.attach(repository.detail);

    expect(controller.currentQuality, 1);
  });

  testWidgets("chat bubble uses configured text size", (tester) async {
    const message = ChatMessage(userName: "主播", content: "测试消息");
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ChatBubble(
            message: message,
            fontSize: 20,
            gap: 10,
            bubbleStyle: false,
          ),
        ),
      ),
    );
    await tester.pump();

    final texts = tester.widgetList<RichText>(find.byType(RichText));
    bool hasFontSize(InlineSpan span) {
      if (span.style?.fontSize == 20) {
        return true;
      }
      if (span is TextSpan) {
        return span.children?.any(hasFontSize) ?? false;
      }
      return false;
    }

    expect(texts.any((item) => hasFontSize(item.text)), isTrue);
  });

  testWidgets("mine page opens live room settings", (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(testApp(const MinePage()));
    await tester.pump();

    await tester.tap(find.text("直播间设置"));
    await tester.pumpAndSettle();

    expect(find.text("硬件解码"), findsOneWidget);
    expect(find.text("默认清晰度"), findsOneWidget);
  });

  testWidgets("live room settings page shows player, quality and chat", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(testApp(const LiveRoomSettingsPage()));
    await tester.pump();

    expect(find.text("播放器"), findsOneWidget);
    expect(find.text("硬件解码"), findsOneWidget);
    expect(find.text("后台继续播放"), findsOneWidget);
    expect(find.text("小窗播放"), findsOneWidget);
    expect(find.text("切到后台使用小窗播放"), findsOneWidget);
    expect(find.text("小窗显示弹幕"), findsOneWidget);
    expect(find.text("使用 HTTPS 链接"), findsOneWidget);
    expect(find.text("画面尺寸"), findsOneWidget);
    expect(find.text("进入直播间自动全屏"), findsOneWidget);
    expect(find.text("默认清晰度"), findsOneWidget);
    expect(find.text("数据网络清晰度"), findsOneWidget);
    expect(find.text("聊天区"), findsOneWidget);
    expect(find.text("文字大小"), findsOneWidget);
    expect(find.text("气泡样式"), findsOneWidget);
    expect(find.text("兼容模式"), findsNothing);
  });
}
