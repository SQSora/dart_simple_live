import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/mine/settings/widgets/import_mode_sheet.dart';
import 'package:simple_live_app/services/data_package_service.dart';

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

  testWidgets('import mode panel shows tappable merge and overwrite options', (
    tester,
  ) async {
    const package = AppDataPackage(
      config: {"theme": "test"},
      bilibiliCookie: "SESSDATA=test",
    );
    DataImportMode? result;

    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) {
            return Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showImportModePanel(context, package);
                  },
                  child: const Text("打开导入方式"),
                ),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text("打开导入方式"));
    await tester.pumpAndSettle();

    expect(find.text("导入方式"), findsOneWidget);
    expect(find.text("合并关注和标签"), findsOneWidget);
    expect(find.text("覆盖关注和标签"), findsOneWidget);
    expect(find.text("备份包含：关注 0、标签 0、配置、哔哩哔哩账号"), findsOneWidget);
    expect(find.text("备份中的配置和登录 Cookie 会覆盖当前设备设置。"), findsOneWidget);

    await tester.tap(find.text("合并关注和标签"));
    await tester.pumpAndSettle();
    expect(result, DataImportMode.merge);

    await tester.tap(find.text("打开导入方式"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("覆盖关注和标签"));
    await tester.pumpAndSettle();
    expect(result, DataImportMode.overwrite);
  });
}
