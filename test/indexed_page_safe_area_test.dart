import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';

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

  testWidgets("横屏时首页页面不再叠加左侧异形屏安全区", (tester) async {
    tester.view.physicalSize = const Size(900, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      testApp(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(900, 420),
            padding: EdgeInsets.only(left: 47, top: 24, bottom: 16),
          ),
          child: IndexedPage(),
        ),
      ),
    );
    await tester.pump();

    final contentMediaQuery = MediaQuery.of(
      tester.element(find.byType(IndexedStack)),
    );
    expect(contentMediaQuery.padding.left, 0);
    expect(contentMediaQuery.padding.top, 24);
    expect(contentMediaQuery.padding.bottom, 16);
  });

  testWidgets("竖屏时首页页面底部为底栏留出空间", (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      testApp(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(420, 900),
            padding: EdgeInsets.only(top: 24, bottom: 16),
          ),
          child: IndexedPage(),
        ),
      ),
    );
    await tester.pump();

    final contentMediaQuery = MediaQuery.of(
      tester.element(find.byType(IndexedStack)),
    );
    expect(contentMediaQuery.padding.left, 0);
    expect(contentMediaQuery.padding.bottom, 16 + 64);
  });
}
