import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/main.dart';
import 'package:simple_live_app/modules/follow/follow_filter_bar.dart';
import 'package:simple_live_app/modules/follow/follow_page.dart';
import 'package:simple_live_app/modules/mine/settings/appearance_settings_page.dart';
import 'package:simple_live_app/services/db_service.dart';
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

  test("theme settings persist color and mode", () async {
    final store = ThemeSettingsStore.instance;
    expect(store.seedColor.toARGB32(), AppColors.seed.toARGB32());
    expect(store.themeMode, ThemeMode.system);
    expect(store.frostedBars, isTrue);

    store.setSeedColor(const Color(0xFFE53935));
    store.setThemeMode(ThemeMode.dark);
    store.setFrostedBars(false);
    await DBService.instance.settingsBox.flush();

    await store.init(DBService.instance.settingsBox);
    expect(store.seedColor.toARGB32(), const Color(0xFFE53935).toARGB32());
    expect(store.themeMode, ThemeMode.dark);
    expect(store.frostedBars, isFalse);
  });

  testWidgets("theme settings page exposes the frosted bar switch", (
    tester,
  ) async {
    await tester.pumpWidget(testApp(const AppearanceSettingsPage()));
    await tester.pump();

    expect(find.text("界面效果"), findsOneWidget);
    expect(find.text("磨砂效果"), findsOneWidget);
    expect(find.text("AppBar 和底部导航栏使用背景模糊；关闭后改为实色背景"), findsNothing);
  });

  test("light and dark surfaces stay neutral across seeds", () {
    final lightRed = AppStyle.lightTheme(Colors.red);
    final lightGreen = AppStyle.lightTheme(Colors.green);
    expect(
      lightRed.scaffoldBackgroundColor,
      lightGreen.scaffoldBackgroundColor,
    );
    expect(lightRed.colorScheme.surface, lightGreen.colorScheme.surface);
    expect(lightRed.colorScheme.primary.toARGB32(), Colors.red.toARGB32());
    expect(lightGreen.colorScheme.primary.toARGB32(), Colors.green.toARGB32());
    expect(
      lightRed.colorScheme.primaryContainer.toARGB32(),
      Colors.red.toARGB32(),
    );

    final darkRed = AppStyle.darkTheme(Colors.red);
    final darkGreen = AppStyle.darkTheme(Colors.green);
    expect(darkRed.scaffoldBackgroundColor, darkGreen.scaffoldBackgroundColor);
    expect(darkRed.colorScheme.surface, darkGreen.colorScheme.surface);
    expect(darkRed.colorScheme.primary.toARGB32(), Colors.red.toARGB32());
    expect(darkGreen.colorScheme.primary.toARGB32(), Colors.green.toARGB32());
  });

  testWidgets("follow filter uses the selected theme color", (tester) async {
    const red = Color(0xFFE53935);
    await tester.runAsync(() async {
      ThemeSettingsStore.instance.setSeedColor(red);
      await DBService.instance.settingsBox.flush();
    });

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: FollowFilterBar(
            filters: const ["全部", "直播中"],
            selected: "全部",
            expanded: false,
            onSelected: (_) {},
            onToggleExpanded: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chip = find.byKey(const Key("follow_filter_全部"));
    final material = tester.widget<Material>(
      find.descendant(of: chip, matching: find.byType(Material)).first,
    );
    expect(material.color, red);

    final toggle = tester.widget<IconButton>(
      find.byKey(const Key("follow_filter_toggle")),
    );
    expect(toggle.color, red);
  });

  testWidgets("follow sort menu icons use the theme color", (tester) async {
    const red = Color(0xFFE53935);
    await tester.runAsync(() async {
      ThemeSettingsStore.instance.setSeedColor(red);
      await DBService.instance.settingsBox.flush();
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip("筛选与设置"));
    await tester.pumpAndSettle();

    for (final icon in [
      Icons.check_circle,
      Icons.radio_button_unchecked,
      Icons.sell_outlined,
      Icons.settings_outlined,
    ]) {
      final widgets = tester.widgetList<Icon>(find.byIcon(icon));
      expect(widgets, isNotEmpty);
      for (final widget in widgets) {
        expect(widget.color, red);
      }
    }
  });

  testWidgets("my app follows the saved theme mode", (tester) async {
    await tester.runAsync(() async {
      ThemeSettingsStore.instance.setThemeMode(ThemeMode.dark);
      await DBService.instance.settingsBox.flush();
    });

    await tester.pumpWidget(const MyApp());
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });
}
