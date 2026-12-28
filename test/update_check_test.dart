import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/mine/mine_page.dart';
import 'package:simple_live_app/services/app_update_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/update_settings_store.dart';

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

  test('version comparison handles GitHub tag prefixes and build numbers', () {
    expect(AppUpdateService.normalizeVersion("v26.12.13"), "26.12.13");
    expect(AppUpdateService.normalizeVersion("26.12.12+261212"), "26.12.12");
    expect(
      AppUpdateService.isVersionNewer("26.12.13", "26.12.12+261212"),
      isTrue,
    );
    expect(
      AppUpdateService.isVersionNewer("v26.12.12", "26.12.12+261212"),
      isFalse,
    );
    expect(
      AppUpdateService.isVersionNewer("v26.11.30", "26.12.12+261212"),
      isFalse,
    );
  });

  test('checkForUpdate reads latest GitHub release', () async {
    AppUpdateService.instance.configureForTesting(
      version: "26.12.21+261221",
      fetcher: () async => {
        "tag_name": "v26.12.22",
        "name": "Simple Live 26.12.22",
        "html_url":
            "https://github.com/SQSora/dart_simple_live/releases/tag/v26.12.22",
        "body": "修复若干问题",
      },
    );

    final result = await AppUpdateService.instance.checkForUpdate();

    expect(result.hasUpdate, isTrue);
    expect(result.latestVersion, "26.12.22");
    expect(result.currentVersion, "26.12.21");
    expect(
      result.releaseUrl,
      "https://github.com/SQSora/dart_simple_live/releases/tag/v26.12.22",
    );
    expect(result.releaseNotes, "修复若干问题");
  });

  test('update auto check setting persists', () async {
    final store = UpdateSettingsStore.instance;
    expect(store.autoCheck, isTrue);

    store.setAutoCheck(false);
    await DBService.instance.settingsBox.flush();
    await store.init(DBService.instance.settingsBox);

    expect(store.autoCheck, isFalse);
    expect(
      DBService.instance.settingsBox.get(UpdateSettingsStore.autoCheckKey),
      isFalse,
    );
  });

  testWidgets('mine page shows version and prompts newer release', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    AppUpdateService.instance.configureForTesting(
      version: "26.12.21+261221",
      fetcher: () async => {
        "tag_name": "v26.12.22",
        "name": "Simple Live 26.12.22",
        "html_url":
            "https://github.com/SQSora/dart_simple_live/releases/tag/v26.12.22",
        "body": "修复若干问题",
      },
    );

    await tester.pumpWidget(testApp(const MinePage()));
    await tester.pumpAndSettle();
    expect(find.text("版本 26.12.21"), findsOneWidget);

    await tester.tap(find.text("检查更新"));
    await tester.pumpAndSettle();

    expect(find.text("发现新版本 26.12.22"), findsOneWidget);
    expect(find.text("当前版本：26.12.21"), findsOneWidget);
    expect(find.text("前往 GitHub"), findsOneWidget);

    await tester.tap(find.text("稍后"));
    await tester.pumpAndSettle();
    expect(find.text("发现新版本 26.12.22"), findsNothing);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key("auto_update_switch")));
      await DBService.instance.settingsBox.flush();
    });
    await tester.pump();
    expect(UpdateSettingsStore.instance.autoCheck, isFalse);
    expect(find.text("发现新版本 26.12.22"), findsNothing);
  });

  testWidgets('manual update check reports latest version', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    AppUpdateService.instance.configureForTesting(
      version: "26.12.21+261221",
      fetcher: () async => {
        "tag_name": "v26.12.21",
        "html_url":
            "https://github.com/SQSora/dart_simple_live/releases/tag/v26.12.21",
      },
    );

    await tester.pumpWidget(testApp(const MinePage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text("检查更新"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text("已是最新版本"), findsOneWidget);
  });

  testWidgets('checking state keeps the trailing switch in place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final pending = Completer<Map<String, dynamic>>();
    AppUpdateService.instance.configureForTesting(
      version: "26.12.21+261221",
      fetcher: () => pending.future,
    );

    await tester.pumpWidget(testApp(const MinePage()));
    await tester.pumpAndSettle();

    final switchFinder = find.byKey(const Key("auto_update_switch"));
    final before = tester.getRect(switchFinder);

    await tester.tap(find.text("检查更新"));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.getRect(switchFinder), before);

    pending.complete({
      "tag_name": "v26.12.21",
      "html_url":
          "https://github.com/SQSora/dart_simple_live/releases/tag/v26.12.21",
    });
    await tester.pumpAndSettle();
  });
}
