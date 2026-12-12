import 'dart:io';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:simple_live_app/app/home_tabs.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/hot/hot_page.dart';
import 'package:simple_live_app/modules/live_room/display/live_display_platform.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/services/lan_sync_service.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/widgets/settings/live_settings_tiles.dart';
import 'package:simple_live_core/simple_live_core.dart';
import 'package:window_manager/window_manager.dart';

import 'support/app_harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(initIntegrationApp);

  setUp(() async {
    await resetIntegrationData();
  });

  tearDownAll(closeIntegrationApp);

  testWidgets('theme mode and seed color apply immediately and persist', (
    tester,
  ) async {
    final box = DBService.instance.settingsBox;
    final store = ThemeSettingsStore.instance;

    await pumpApp(tester);
    await openMineTab(tester);

    await tester.tap(find.text("深色"));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text("深色模式"))).brightness,
      Brightness.dark,
    );
    await box.flush();
    expect(box.get(ThemeSettingsStore.themeModeKey), ThemeMode.dark.index);

    await tester.tap(find.text("浅色"));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text("深色模式"))).brightness,
      Brightness.light,
    );
    await box.flush();
    expect(box.get(ThemeSettingsStore.themeModeKey), ThemeMode.light.index);

    await tester.tap(find.text("跟随系统"));
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.system);
    await box.flush();
    expect(box.get(ThemeSettingsStore.themeModeKey), ThemeMode.system.index);

    await tester.tap(find.text("浅色"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("主题设置"));
    await tester.pumpAndSettle();

    await tester.tap(find.text("自定义颜色"));
    await tester.pumpAndSettle();
    expect(find.text("自定义主题色"), findsOneWidget);
    final previousSeed = store.seedColor.toARGB32();
    final valueSlider = find.byType(Slider).at(2);
    await tester.ensureVisible(valueSlider);
    await tester.drag(valueSlider, const Offset(-120, 0));
    await tester.pump();
    await tester.tap(find.text("使用此颜色"));
    await tester.pumpAndSettle();
    expect(store.seedColor.toARGB32(), isNot(previousSeed));
    expect(
      Theme.of(tester.element(find.text("主题色"))).colorScheme.primary.toARGB32(),
      store.seedColor.toARGB32(),
    );

    const green = Color(0xFF2ECC71);
    await tester.tap(find.byKey(Key("theme_color_${green.toARGB32()}")));
    await tester.pumpAndSettle();

    expect(store.seedColor.toARGB32(), green.toARGB32());
    await box.flush();
    expect(box.get(ThemeSettingsStore.seedColorKey), green.toARGB32());
    expect(
      Theme.of(tester.element(find.text("主题色"))).colorScheme.primary.toARGB32(),
      green.toARGB32(),
    );

    await ThemeSettingsStore.instance.init(box);
    await pumpApp(tester);
    await openMineTab(tester);

    expect(
      Theme.of(
        tester.element(find.text("深色模式")),
      ).colorScheme.primary.toARGB32(),
      green.toARGB32(),
    );
    final segmented = tester.widget<SegmentedButton<ThemeMode>>(
      find.byType(SegmentedButton<ThemeMode>),
    );
    expect(segmented.selected, {ThemeMode.light});

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('bottom tab order reorders, persists and becomes the start tab', (
    tester,
  ) async {
    final store = HomeSettingsStore.instance;
    final box = DBService.instance.settingsBox;

    await pumpApp(tester);
    await openMineTab(tester);
    await tester.tap(find.text("主题设置"));
    await tester.pumpAndSettle();

    final before = store.tabOrder.map((tab) => tab.name).toList();
    await dragTileDown(tester, const ValueKey("tab_follow"));
    final reordered = store.tabOrder.map((tab) => tab.name).toList();
    expect(reordered, isNot(before));
    expect(reordered.first, isNot(HomeTab.follow.name));

    await box.flush();
    await HomeSettingsStore.instance.init(box);
    expect(store.tabOrder.map((tab) => tab.name).toList(), reordered);

    await popCurrentRoute(tester);
    expect(
      navigationLabels(tester),
      store.tabOrder.map((tab) => tab.title).toList(),
    );

    await pumpApp(tester);
    expect(
      navigationLabels(tester),
      store.tabOrder.map((tab) => tab.title).toList(),
    );
    if (store.tabOrder.first == HomeTab.hot) {
      expect(find.byType(HotPage), findsOneWidget);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('platform order reorders, persists and applies to hot tabs', (
    tester,
  ) async {
    final store = HomeSettingsStore.instance;
    final box = DBService.instance.settingsBox;

    await pumpApp(tester);
    await openMineTab(tester);
    await tester.tap(find.text("主题设置"));
    await tester.pumpAndSettle();

    final firstBefore = store.platformOrder.first;
    await dragTileDown(tester, ValueKey("site_$firstBefore"), distance: 110);
    expect(store.platformOrder.first, isNot(firstBefore));

    await box.flush();
    final persisted = store.platformOrder.first;
    await HomeSettingsStore.instance.init(box);
    expect(store.platformOrder.first, persisted);

    await popCurrentRoute(tester);
    await tester.tap(find.text("热门").first);
    await tester.pump(const Duration(milliseconds: 500));

    final tabs = tester.widgetList<Tab>(find.byType(Tab)).toList();
    expect(tabs, isNotEmpty);
    expect(tabs.first.text, Sites.allSites[persisted]!.name);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('live room settings change and reach the real player widget', (
    tester,
  ) async {
    final store = LiveRoomSettingsStore.instance;
    final box = DBService.instance.settingsBox;

    await pumpApp(tester);
    await openMinePage(tester, "直播间设置");

    expect(store.hardwareDecode, isTrue);
    await toggleSwitch(tester, "硬件解码");
    expect(store.hardwareDecode, isFalse);

    if (Platform.isAndroid) {
      await toggleSwitch(tester, "兼容模式");
      expect(store.compatibilityMode, isTrue);
      final hardwareTile = tester.widget<LiveSettingsSwitchTile>(
        find.widgetWithText(
          LiveSettingsSwitchTile,
          "硬件解码",
          skipOffstage: false,
        ),
      );
      expect(hardwareTile.onChanged, isNull);
      await toggleSwitch(tester, "兼容模式");
      expect(store.compatibilityMode, isFalse);
    } else {
      expect(find.text("兼容模式"), findsNothing);
    }

    await toggleSwitch(tester, "后台继续播放");
    await toggleSwitch(tester, "使用 HTTPS 链接");
    await toggleSwitch(tester, "进入直播间自动全屏");
    expect(store.backgroundPlayback, isFalse);
    expect(store.forceHttps, isTrue);
    expect(store.autoFullScreen, isTrue);

    final httpsSite = Sites.allSites["bilibili"]!;
    final httpRepository = FakeLiveRoomRepository(
      httpsSite,
      playUrl: LivePlayUrl(urls: const ["http://example.com/live.flv"]),
    );
    final httpsController = LivePlaybackController(
      site: httpsSite,
      roomId: "https_room",
      repository: httpRepository,
      createPlayer: false,
    );
    await httpsController.attach(httpRepository.detail);
    expect(httpsController.currentUrl, "https://example.com/live.flv");
    httpsController.dispose();

    await scrollTo(tester, find.text("画面尺寸"));
    await tester.tap(find.text("画面尺寸"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("16:9"));
    await tester.pumpAndSettle();
    expect(store.scaleMode, 3);

    await scrollTo(tester, find.text("默认清晰度"));
    await tester.tap(find.text("默认清晰度"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("最高"));
    await tester.pumpAndSettle();
    expect(store.qualityLevel, 2);

    await scrollTo(tester, find.text("数据网络清晰度"));
    await tester.tap(find.text("数据网络清晰度"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("最低"));
    await tester.pumpAndSettle();
    expect(store.qualityLevelCellular, 0);

    final qualitySite = Sites.allSites["bilibili"]!;
    final qualityRepository = FakeLiveRoomRepository(qualitySite);
    for (final (level, expectedIndex) in [(0, 2), (1, 1), (2, 0)]) {
      store.setQualityLevel(level);
      store.setQualityLevelCellular(level);
      final qualityController = LivePlaybackController(
        site: qualitySite,
        roomId: "quality_room",
        repository: qualityRepository,
        createPlayer: false,
      );
      await qualityController.attach(qualityRepository.detail);
      expect(
        qualityController.currentQuality,
        expectedIndex,
        reason: "quality level $level",
      );
      qualityController.dispose();
    }
    store.setQualityLevel(2);
    store.setQualityLevelCellular(0);

    await tapStepper(tester, "文字大小", Icons.add, times: 2);
    await tapStepper(tester, "上下间隔", Icons.add);
    await toggleSwitch(tester, "气泡样式");
    expect(store.chatTextSize, 16);
    expect(store.chatTextGap, 5);
    expect(store.chatBubbleStyle, isFalse);

    await box.flush();
    expect(box.get(LiveRoomSettingsStore.hardwareDecodeKey), isFalse);
    expect(store.compatibilityMode, isFalse);
    if (Platform.isAndroid) {
      expect(box.get(LiveRoomSettingsStore.compatibilityModeKey), isFalse);
    }
    expect(box.get(LiveRoomSettingsStore.backgroundPlaybackKey), isFalse);
    expect(box.get(LiveRoomSettingsStore.forceHttpsKey), isTrue);
    expect(box.get(LiveRoomSettingsStore.scaleModeKey), 3);
    expect(box.get(LiveRoomSettingsStore.autoFullScreenKey), isTrue);
    expect(box.get(LiveRoomSettingsStore.qualityLevelKey), 2);
    expect(box.get(LiveRoomSettingsStore.qualityLevelCellularKey), 0);
    expect(box.get(LiveRoomSettingsStore.chatTextSizeKey), 16);
    expect(box.get(LiveRoomSettingsStore.chatTextGapKey), 5);
    expect(box.get(LiveRoomSettingsStore.chatBubbleStyleKey), isFalse);

    await LiveRoomSettingsStore.instance.init(box);
    expect(store.scaleMode, 3);
    expect(store.qualityLevel, 2);
    expect(store.chatTextSize, 16);

    // Linux 无头环境没有可用的 media_kit 视频输出，创建真实
    // VideoController 会让测试进程退出；视频组件属性由 Windows/Android 覆盖。
    if (!Platform.isLinux) {
      final site = Sites.allSites["bilibili"]!;
      final repository = FakeLiveRoomRepository(site);
      final stub = VideoPlaybackStub(
        site: site,
        roomId: "test_room",
        repository: repository,
      );
      await pushFakeLiveRoom(tester, playback: stub);

      final video = tester.widget<Video>(find.byType(Video));
      expect(video.fit, BoxFit.contain);
      expect(video.aspectRatio, 16 / 9);
      expect(video.pauseUponEnteringBackgroundMode, isTrue);
      expect(video.resumeUponEnteringForegroundMode, isTrue);
      expect(find.byType(DanmakuScreen), findsOneWidget);

      const scaleCases = <(int, BoxFit, double?)>[
        (0, BoxFit.contain, null),
        (1, BoxFit.fill, null),
        (2, BoxFit.cover, null),
        (3, BoxFit.contain, 16 / 9),
        (4, BoxFit.contain, 4 / 3),
      ];
      for (final (mode, fit, aspectRatio) in scaleCases) {
        store.setScaleMode(mode);
        await tester.pump();
        final scaledVideo = tester.widget<Video>(find.byType(Video));
        expect(scaledVideo.fit, fit, reason: "scale mode $mode fit");
        expect(
          scaledVideo.aspectRatio,
          aspectRatio,
          reason: "scale mode $mode aspect ratio",
        );
      }

      await popCurrentRoute(tester);
      await stub.disposeStub();
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('danmaku settings persist and reach the danmaku overlay', (
    tester,
  ) async {
    final store = DanmakuSettingsStore.instance;
    final box = DBService.instance.settingsBox;

    await pumpApp(tester);
    await openMinePage(tester, "弹幕设置");

    await toggleSwitch(tester, "默认开关");
    expect(store.enabled, isFalse);

    await tapStepper(tester, "显示区域", Icons.add);
    await tapStepper(tester, "不透明度", Icons.remove);
    await tapStepper(tester, "字体大小", Icons.add);
    await tapStepper(tester, "字体粗细", Icons.add);
    await tapStepper(tester, "滚动速度", Icons.remove);
    await tapStepper(tester, "顶部边距", Icons.add);
    await tapStepper(tester, "底部边距", Icons.add);

    expect(store.area, closeTo(0.9, 0.001));
    expect(store.opacity, closeTo(0.9, 0.001));
    expect(store.fontSize, 17);
    expect(store.fontWeight, 5);
    expect(store.duration, 9);
    expect(store.topMargin, 4);
    expect(store.bottomMargin, 4);

    await box.flush();
    expect(box.get("DanmuEnable"), isFalse);
    expect(box.get("DanmuArea"), closeTo(0.9, 0.001));
    expect(box.get("DanmuOpacity"), closeTo(0.9, 0.001));
    expect(box.get("DanmuSize"), 17);
    expect(box.get("DanmuFontWeight"), 5);
    expect(box.get("DanmuSpeed"), 9);
    expect(box.get("DanmuTopMargin"), 4);
    expect(box.get("DanmuBottomMargin"), 4);

    await DanmakuSettingsStore.instance.init(box);
    expect(store.fontSize, 17);
    expect(store.topMargin, 4);

    await toggleSwitch(tester, "默认开关");
    expect(store.enabled, isTrue);

    // Linux 无头环境跳过真实 VideoController，覆盖由 Windows/Android 提供。
    if (!Platform.isLinux) {
      final site = Sites.allSites["bilibili"]!;
      final repository = FakeLiveRoomRepository(site);
      final stub = VideoPlaybackStub(
        site: site,
        roomId: "test_room",
        repository: repository,
      );
      await pushFakeLiveRoom(tester, playback: stub);

      final screen = tester.widget<DanmakuScreen>(find.byType(DanmakuScreen));
      expect(screen.option.fontSize, 17);
      expect(screen.option.area, closeTo(0.9, 0.001));
      expect(screen.option.opacity, closeTo(0.9, 0.001));
      expect(screen.option.duration, 9);
      expect(screen.option.fontWeight, 4);

      final padding = tester.widget<Padding>(
        find
            .ancestor(
              of: find.byType(DanmakuScreen),
              matching: find.byType(Padding),
            )
            .first,
      );
      final insets = padding.padding as EdgeInsets;
      expect(insets.top, 4);
      expect(insets.bottom, 4);

      await popCurrentRoute(tester);
      await stub.disposeStub();
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('shield keywords can be added, applied, persisted and removed', (
    tester,
  ) async {
    final store = LiveRoomSettingsStore.instance;
    final box = DBService.instance.settingsBox;

    await pumpApp(tester);
    await openMinePage(tester, "弹幕设置");
    await tester.tap(find.text("关键词屏蔽"));
    await tester.pumpAndSettle();
    expect(find.text("关键词屏蔽"), findsWidgets);

    final field = find.byType(TextField).first;
    await tester.enterText(field, "剧透");
    await tester.tap(find.text("添加"));
    await tester.pumpAndSettle();

    expect(store.shieldKeywords, contains("剧透"));
    expect(store.shouldShield("这是剧透内容"), isTrue);
    expect(find.widgetWithText(InputChip, "剧透"), findsOneWidget);

    await tester.enterText(field, r"/\d+/");
    await tester.tap(find.text("添加"));
    await tester.pumpAndSettle();
    expect(store.shouldShield("123"), isTrue);
    expect(store.shieldKeywords.length, 2);

    await tester.enterText(field, "/[/");
    await tester.tap(find.text("添加"));
    await tester.pump();
    expect(find.text("正则表达式格式不正确"), findsOneWidget);
    expect(store.shieldKeywords.length, 2);

    await box.flush();
    expect(
      box.get(LiveRoomSettingsStore.shieldKeywordsKey),
      containsAll(["剧透", r"/\d+/"]),
    );

    final chip = find.widgetWithText(InputChip, "剧透");
    await tester.tap(
      find.descendant(of: chip, matching: find.byIcon(Icons.clear)),
    );
    await tester.pumpAndSettle();
    expect(store.shouldShield("这是剧透内容"), isFalse);
    expect(store.shouldShield("456"), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('auto exit settings drive the live room countdown', (
    tester,
  ) async {
    final store = AutoExitSettingsStore.instance;
    final box = DBService.instance.settingsBox;

    await pumpApp(tester);
    await openMinePage(tester, "定时关闭");

    await toggleSwitch(tester, "启用定时关闭");
    expect(store.enabled, isTrue);

    await tester.tap(find.text("自动关闭时间"));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), "00");
    await tester.enterText(fields.at(1), "01");
    await tester.pump();
    await tester.tap(find.text("确定"));
    await tester.pumpAndSettle();

    expect(store.durationMinutes, 1);
    await box.flush();
    expect(box.get(AutoExitSettingsStore.durationKey), 1);

    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site);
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
        title: "集成测试直播间",
        cover: "",
        userName: "测试主播",
      ),
      playback: playback,
      repository: repository,
      autoLoad: false,
    );

    expect(viewModel.autoExitEnabled, isTrue);
    expect(viewModel.autoExitGlobal, isTrue);
    expect(viewModel.autoExitRemainingNotifier.value, 60);

    await tester.pump(const Duration(seconds: 2));
    expect(viewModel.autoExitRemainingNotifier.value, lessThan(60));

    viewModel.dispose();
    playback.dispose();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('follow settings change concurrency and sorting and persist', (
    tester,
  ) async {
    final service = FollowService.instance;
    final box = DBService.instance.settingsBox;

    await pumpApp(tester);
    await openMinePage(tester, "关注设置");

    final now = DateTime.now();
    await DBService.instance.addFollow(
      FollowUser(
        id: "bilibili_9001",
        roomId: "9001",
        siteId: "bilibili",
        userName: "高频主播",
        face: "",
        addTime: now.subtract(const Duration(days: 2)),
        watchCount: 100,
      ),
    );
    await DBService.instance.addFollow(
      FollowUser(
        id: "bilibili_9002",
        roomId: "9002",
        siteId: "bilibili",
        userName: "新关注主播",
        face: "",
        addTime: now.subtract(const Duration(days: 1)),
        watchCount: 1,
      ),
    );
    service.load();
    await tester.pump();
    expect(service.list.first.userName, "高频主播");

    final automatic = service.effectiveStatusConcurrency;
    expect(service.autoStatusConcurrency, isTrue);
    await toggleSwitch(tester, "自动并发");
    expect(service.autoStatusConcurrency, isFalse);
    expect(service.statusConcurrencySetting, automatic);
    await box.flush();
    expect(box.get(FollowService.statusConcurrencyKey), automatic);

    final manual = automatic >= FollowService.maxStatusConcurrency
        ? automatic - 1
        : automatic + 1;
    await tapStepper(
      tester,
      "并发数",
      manual < automatic ? Icons.remove : Icons.add,
    );
    expect(service.statusConcurrencySetting, manual);

    final followTimeRow = find.ancestor(
      of: find.text("关注时间"),
      matching: find.byType(ListTile),
    );
    await scrollTo(tester, followTimeRow);
    await tester.tap(find.text("关注时间"));
    await tester.pumpAndSettle();

    expect(service.sortMode, FollowSortMode.followTime);
    expect(service.list.first.userName, "新关注主播");
    expect(
      find.descendant(
        of: followTimeRow,
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );

    await scrollTo(tester, find.text("观看次数"));
    await tester.tap(find.text("观看次数"));
    await tester.pumpAndSettle();
    expect(service.sortMode, FollowSortMode.watchCount);
    expect(service.list.first.userName, "高频主播");

    await scrollTo(tester, find.text("关注时间"));
    await tester.tap(find.text("关注时间"));
    await tester.pumpAndSettle();
    expect(service.sortMode, FollowSortMode.followTime);
    expect(service.list.first.userName, "新关注主播");

    await box.flush();
    expect(box.get(FollowService.sortModeKey), FollowSortMode.followTime.index);
    expect(box.get(FollowService.statusConcurrencyKey), manual);

    FollowService.instance.load();
    expect(service.sortMode, FollowSortMode.followTime);
    expect(service.statusConcurrencySetting, manual);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('data management page opens export options', (tester) async {
    await pumpApp(tester);
    await openMinePage(tester, "数据管理与同步");

    expect(find.text("导出数据"), findsOneWidget);
    expect(find.text("导入数据"), findsOneWidget);
    expect(find.text("局域网同步"), findsWidgets);

    await tester.tap(find.text("导出数据"));
    await tester.pumpAndSettle();

    expect(find.text("同时导出配置"), findsOneWidget);
    expect(find.text("导出 Cookie"), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(2));

    await tester.tap(find.text("同时导出配置"));
    await tester.pump();
    final switches = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .toList();
    expect(switches.first.value, isFalse);

    await tester.tap(find.text("取消"));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('LAN sync service starts with the page and stops on exit', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMinePage(tester, "数据管理与同步");
    await tester.tap(find.widgetWithText(ListTile, "局域网同步"));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(
      LanSyncService.instance.running,
      isTrue,
      reason: LanSyncService.instance.error ?? "同步服务未启动",
    );
    expect(find.text("本机同步服务已启动"), findsOneWidget);

    await popCurrentRoute(tester);
    await tester.pump(const Duration(milliseconds: 800));
    expect(LanSyncService.instance.running, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('auto fullscreen enters real platform fullscreen', (
    tester,
  ) async {
    final box = DBService.instance.settingsBox;
    final site = Sites.allSites["bilibili"]!;
    final repository = FakeLiveRoomRepository(site);
    final playback = StaticPlaybackStub(
      site: site,
      roomId: "test_room",
      repository: repository,
    );
    addTearDown(playback.dispose);

    if (Platform.isWindows) {
      addTearDown(() async {
        await windowManager.setFullScreen(false);
      });

      LiveRoomSettingsStore.instance.setAutoFullScreen(true);
      await box.flush();
      await pumpApp(tester);
      await pushFakeLiveRoom(
        tester,
        playback: playback,
        displayPlatform: SystemLiveDisplayPlatform(),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(await windowManager.isFullScreen(), isTrue);

      await windowManager.setFullScreen(false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(await windowManager.isFullScreen(), isFalse);

      await popCurrentRoute(tester);
    } else if (Platform.isAndroid) {
      final view = tester.binding.platformDispatcher.views.first;
      await pumpApp(tester);
      final topBefore = view.viewPadding.top;
      expect(topBefore, greaterThan(0));

      LiveRoomSettingsStore.instance.setAutoFullScreen(true);
      await box.flush();
      await pushFakeLiveRoom(
        tester,
        playback: playback,
        displayPlatform: SystemLiveDisplayPlatform(),
      );
      await tester.pump(const Duration(seconds: 2));

      expect(view.viewPadding.top, 0);

      await popCurrentRoute(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(view.viewPadding.top, topBefore);
    } else {
      return;
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('window fullscreen back button exits window fullscreen', (
    tester,
  ) async {
    if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) {
      return;
    }
    await pumpApp(tester);
    await pushFakeLiveRoom(tester, displayPlatform: FakeLiveDisplayPlatform());
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byIcon(Icons.fit_screen_outlined));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key("exit_window_fullscreen")), findsOneWidget);
    expect(find.widgetWithText(Tab, "聊天"), findsNothing);

    await tester.tap(find.byKey(const Key("exit_window_fullscreen")));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key("exit_window_fullscreen")), findsNothing);
    expect(find.widgetWithText(Tab, "聊天"), findsOneWidget);

    await popCurrentRoute(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
