import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/home_tabs.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';
import 'package:simple_live_app/modules/mine/mine_page.dart';
import 'package:simple_live_app/modules/mine/settings/appearance_settings_page.dart';
import 'package:simple_live_app/modules/mine/settings/data_management_page.dart';
import 'package:simple_live_app/modules/mine/settings/widgets/home_settings_view.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';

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

  test("home settings persist tab and platform order", () async {
    final store = HomeSettingsStore.instance;
    expect(store.tabOrder, HomeTab.values);
    expect(store.platformOrder, Sites.allSites.keys.toList());

    store.reorderTabs(0, 4);
    store.reorderPlatforms(0, 4);
    expect(store.tabOrder.last, HomeTab.follow);
    expect(store.platformOrder.last, "bilibili");

    await store.init(DBService.instance.settingsBox);
    expect(store.tabOrder.last, HomeTab.follow);
    expect(store.platformOrder.last, "bilibili");
  });

  test("home settings normalize stored values", () async {
    await DBService.instance.settingsBox.put(
      HomeSettingsStore.tabOrderKey,
      ["mine", "unknown", "mine"],
    );
    await DBService.instance.settingsBox.put(
      HomeSettingsStore.platformOrderKey,
      ["douyin", "unknown", "douyin"],
    );
    final store = HomeSettingsStore.instance;
    await store.init(DBService.instance.settingsBox);

    expect(store.tabOrder.first, HomeTab.mine);
    expect(store.tabOrder.toSet(), HomeTab.values.toSet());
    expect(store.tabOrder.length, HomeTab.values.length);
    expect(store.platformOrder.first, "douyin");
    expect(store.platformOrder.toSet(), Sites.allSites.keys.toSet());
    expect(store.platformOrder.length, Sites.allSites.length);
  });

  testWidgets("home settings keeps the dragged tile materialized", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      testApp(const Scaffold(body: HomeSettingsView())),
    );
    await tester.pump();

    final firstTab = HomeSettingsStore.instance.tabOrder.first;
    final handle = find.descendant(
      of: find.byKey(ValueKey("tab_${firstTab.name}")),
      matching: find.byIcon(Icons.drag_handle),
    );
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await gesture.moveBy(const Offset(0, 100));
    await tester.pump();

    expect(find.byKey(const Key("reorder_proxy")), findsOneWidget);
    final proxy = tester.widget<Material>(
      find.byKey(const Key("reorder_proxy")),
    );
    expect(proxy.elevation, greaterThan(0));
    expect(proxy.borderRadius, isNull);
    expect(tester.takeException(), isNull);

    await gesture.cancel();
    await tester.pumpAndSettle();
  });

  testWidgets("mine page opens tools and settings", (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(testApp(const MinePage()));
    await tester.pump();

    expect(find.text("深色模式"), findsNothing);
    expect(find.text("跟随系统"), findsNothing);

    await tester.tap(find.text("账号管理"));
    await tester.pumpAndSettle();
    expect(find.text("哔哩哔哩"), findsOneWidget);
    expect(find.text("抖音直播"), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text("链接解析"));
    await tester.pumpAndSettle();
    expect(find.text("进入直播间"), findsOneWidget);
    expect(find.text("获取直链"), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text("弹幕设置"));
    await tester.pumpAndSettle();
    expect(find.text("默认开关"), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text("主题设置"));
    await tester.pumpAndSettle();
    expect(find.text("底部导航"), findsOneWidget);
    expect(find.text("平台顺序"), findsOneWidget);
  });

  testWidgets("theme settings shows color and home layout", (tester) async {
    tester.view.physicalSize = const Size(420, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(testApp(const AppearanceSettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text("主题设置"), findsOneWidget);
    expect(find.text("深色模式"), findsOneWidget);
    expect(find.text("跟随系统"), findsOneWidget);
    expect(find.text("主题色"), findsOneWidget);
    expect(find.text("自定义颜色"), findsOneWidget);
    expect(find.text("底部导航"), findsOneWidget);
    expect(find.text("平台顺序"), findsOneWidget);
    expect(tester.getTopLeft(find.text("底部导航")).dx, 16);
    expect(tester.getTopLeft(find.text("平台顺序")).dx, 16);

    await tester.runAsync(() async {
      await tester.tap(find.text("深色"));
      await DBService.instance.settingsBox.flush();
    });
    await tester.pump();
    expect(ThemeSettingsStore.instance.themeMode, ThemeMode.dark);
  });

  testWidgets("data management shows import export and lan sync", (
    tester,
  ) async {
    await tester.pumpWidget(testApp(const DataManagementPage()));
    await tester.pump();

    expect(find.text("导出数据"), findsOneWidget);
    expect(find.text("导入数据"), findsOneWidget);
    expect(find.text("局域网同步"), findsWidgets);

    await tester.tap(find.text("导出数据"));
    await tester.pumpAndSettle();

    final switches = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .toList();
    expect(switches.length, 2);
    expect(switches[0].value, isTrue);
    expect(switches[1].value, isFalse);
    expect(find.text("同时导出配置"), findsOneWidget);
    expect(find.text("导出 Cookie"), findsOneWidget);

    await tester.tap(find.text("取消"));
    await tester.pumpAndSettle();
  });

  testWidgets("export dialog shows cookie note when logged in", (tester) async {
    await tester.runAsync(() async {
      await BilibiliAccountService.instance.setCookie("SESSDATA=test");
    });

    await tester.pumpWidget(testApp(const DataManagementPage()));
    await tester.pump();

    await tester.tap(find.text("导出数据"));
    await tester.pumpAndSettle();

    expect(
      find.text(
        "包含哔哩哔哩和抖音登录 Cookie；"
        "文件可还原登录状态，请不要在公共设备使用",
      ),
      findsOneWidget,
    );
    final switches = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .toList();
    expect(switches[1].value, isFalse);

    await tester.tap(find.text("取消"));
    await tester.pumpAndSettle();
  });

  testWidgets("indexed page uses the saved tab order", (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      HomeSettingsStore.instance.reorderTabs(3, 0);
      await DBService.instance.settingsBox.flush();
    });
    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final labels = bar.destinations
        .cast<NavigationDestination>()
        .map((item) => item.label)
        .toList();
    expect(labels, ["设置", "关注", "热门", "分区"]);
    expect(find.text("主题设置"), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
