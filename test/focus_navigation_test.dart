import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/home_tabs.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/category/category_section.dart';
import 'package:simple_live_app/modules/follow/follow_filter_bar.dart';
import 'package:simple_live_app/modules/follow/follow_page.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';
import 'package:simple_live_app/modules/mine/parse/link_parse_page.dart';
import 'package:simple_live_app/modules/mine/settings/live_room_settings_page.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/widgets/room_card.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

class _FakeCategoryLiveSite extends LiveSite {
  _FakeCategoryLiveSite(this.categories);

  final List<LiveCategory> categories;

  @override
  Future<List<LiveCategory>> getCategores() async => categories;
}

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

  testWidgets("tab shows the global focus ring", (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key("app_focus_ring")), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    expect(FocusManager.instance.primaryFocus, isNotNull);
    expect(find.byKey(const Key("app_focus_ring")), findsOneWidget);
    final ringRect = tester.getRect(find.byKey(const Key("app_focus_ring")));
    expect(ringRect.width, greaterThan(0));
    expect(ringRect.height, greaterThan(0));
  });

  testWidgets("tab traversal reaches the bottom navigation bar", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    var reachedNavigation = false;
    for (var i = 0; i < 40; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focus = FocusManager.instance.primaryFocus;
      if (focus?.context?.findAncestorWidgetOfExactType<NavigationBar>() !=
          null) {
        reachedNavigation = true;
        break;
      }
    }

    expect(reachedNavigation, isTrue);
  });

  testWidgets("category page reaches bottom navigation with arrow keys", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final originalSite = Sites.allSites["bilibili"]!;
    addTearDown(() {
      Sites.allSites["bilibili"] = originalSite;
    });
    Sites.allSites["bilibili"] = Site(
      id: originalSite.id,
      name: originalSite.name,
      shortName: originalSite.shortName,
      liveSite: _FakeCategoryLiveSite(
        List.generate(
          5,
          (section) => LiveCategory(
            id: "cat_$section",
            name: "分类$section",
            children: List.generate(
              18,
              (index) => LiveSubCategory(
                id: "${section}_$index",
                name: "子分类$section-$index",
                parentId: "cat_$section",
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final categoryIndex = HomeSettingsStore.instance.tabOrder.indexOf(
      HomeTab.category,
    );
    bar.onDestinationSelected!(categoryIndex);
    await tester.pumpAndSettle();

    expect(find.text("分类0"), findsOneWidget);

    var focusedContent = false;
    for (var i = 0; i < 24; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focus = FocusManager.instance.primaryFocus;
      if (focus?.context?.findAncestorWidgetOfExactType<CategorySection>() !=
          null) {
        focusedContent = true;
        break;
      }
    }
    expect(focusedContent, isTrue);

    var reachedNavigation = false;
    for (var i = 0; i < 240; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      final focus = FocusManager.instance.primaryFocus;
      if (focus?.context?.findAncestorWidgetOfExactType<NavigationBar>() !=
          null) {
        reachedNavigation = true;
        break;
      }
    }
    expect(reachedNavigation, isTrue);
  });

  testWidgets("focus ring follows the card corner radius", (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 100,
              child: Card(
                child: InkWell(onTap: () {}, child: const SizedBox.expand()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    final ring = tester.widget<DecoratedBox>(
      find.byKey(const Key("app_focus_ring")),
    );
    final decoration = ring.decoration as BoxDecoration;
    final borderRadius = decoration.borderRadius! as BorderRadius;
    expect(borderRadius.topLeft.x, 12);
  });

  testWidgets("rail focus ring wraps the indicator", (tester) async {
    tester.view.physicalSize = const Size(1200, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();

    final indicator = find
        .descendant(
          of: find.byType(NavigationRail),
          matching: find.byType(NavigationIndicator),
        )
        .first;
    final indicatorRect = tester.getRect(indicator);
    final ringRect = tester.getRect(find.byKey(const Key("app_focus_ring")));
    expect(ringRect, indicatorRect.inflate(2));

    final ring = tester.widget<DecoratedBox>(
      find.byKey(const Key("app_focus_ring")),
    );
    final decoration = ring.decoration as BoxDecoration;
    expect(
      decoration.borderRadius,
      BorderRadius.circular(indicatorRect.height / 2),
    );
  });

  testWidgets("menu key focuses the bottom navigation bar", (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();

    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    expect(focus!.context, isNotNull);
    expect(
      focus.context!.findAncestorWidgetOfExactType<NavigationBar>(),
      isNotNull,
    );
    expect(find.byKey(const Key("app_focus_ring")), findsOneWidget);

    final ring = tester.widget<DecoratedBox>(
      find.byKey(const Key("app_focus_ring")),
    );
    final decoration = ring.decoration as BoxDecoration;
    expect(decoration.borderRadius, BorderRadius.zero);
  });

  testWidgets("app switch key focuses the bottom navigation bar", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(
      LogicalKeyboardKey.appSwitch,
      physicalKey: PhysicalKeyboardKey.contextMenu,
    );
    await tester.pumpAndSettle();

    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    expect(focus!.context, isNotNull);
    expect(
      focus.context!.findAncestorWidgetOfExactType<NavigationBar>(),
      isNotNull,
    );
  });

  testWidgets("pointer input hides the focus ring", (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key("app_focus_ring")), findsOneWidget);

    await tester.tapAt(const Offset(12, 12));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key("app_focus_ring")), findsNothing);
  });

  testWidgets("focus ring hides while the user scrolls", (tester) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const LiveRoomSettingsPage()));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key("app_focus_ring")), findsOneWidget);

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.pointerScroll(20);
    await tester.pump();
    expect(find.byKey(const Key("app_focus_ring")), findsNothing);

    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byKey(const Key("app_focus_ring")), findsOneWidget);
  });

  testWidgets("focus traversal scrolls offscreen items into view", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const LiveRoomSettingsPage()));
    await tester.pumpAndSettle();

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    expect(position.pixels, lessThan(position.maxScrollExtent));
    final focus = FocusManager.instance.primaryFocus!;
    final box = focus.context!.findRenderObject()! as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(600));
  });

  testWidgets("home body reserves space for the bottom navigation", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(FollowPage));
    expect(MediaQuery.paddingOf(context).bottom, greaterThanOrEqualTo(64));
  });

  testWidgets("focused follow card is revealed below the filter bar", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      for (var i = 0; i < 6; i++) {
        await DBService.instance.addFollow(
          FollowUser(
            id: "${Sites.supportSites.first.id}_focus$i",
            roomId: "focus$i",
            siteId: Sites.supportSites.first.id,
            userName: "focus user $i",
            face: "",
            addTime: DateTime(2026, 1, i + 1),
            roomTitle: "focus room $i",
          ),
        );
      }
      FollowService.instance.load();
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pumpAndSettle();

    final grid = find.byType(GridView);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: grid, matching: find.byType(Scrollable)),
        )
        .position;
    position.jumpTo(150);
    await tester.pumpAndSettle();

    var focusedCard = false;
    for (var i = 0; i < 20; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final context = FocusManager.instance.primaryFocus?.context;
      if (context?.findAncestorWidgetOfExactType<RoomCard>() != null) {
        focusedCard = true;
        break;
      }
    }
    expect(focusedCard, isTrue);

    final focus = FocusManager.instance.primaryFocus!;
    final box = focus.context!.findRenderObject()! as RenderBox;
    final cardRect = box.localToGlobal(Offset.zero) & box.size;
    final filterBarRect = tester.getRect(find.byType(FollowFilterBar));
    expect(cardRect.top, greaterThanOrEqualTo(filterBarRect.bottom - 1));
    expect(cardRect.bottom, lessThanOrEqualTo(800));
  });

  testWidgets("tab leaves the link input and enter focuses the action", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const LinkParsePage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus!.context!
          .findAncestorWidgetOfExactType<EditableText>(),
      isNotNull,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final afterTab = FocusManager.instance.primaryFocus!;
    expect(
      afterTab.context!.findAncestorWidgetOfExactType<EditableText>(),
      isNull,
    );
    expect(
      afterTab.context!.findAncestorWidgetOfExactType<ElevatedButton>(),
      isNotNull,
    );

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final openRoomButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, "进入直播间"),
    );
    expect(FocusManager.instance.primaryFocus, same(openRoomButton.focusNode));

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, same(openRoomButton.focusNode));

    final directButtonX = tester
        .getTopLeft(find.widgetWithText(ElevatedButton, "获取直链"))
        .dx;
    final openRoomButtonX = tester
        .getTopLeft(find.widgetWithText(ElevatedButton, "进入直播间"))
        .dx;
    expect(directButtonX, lessThan(openRoomButtonX));
  });

  testWidgets("link input arrow up returns to the back button", (tester) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LinkParsePage(),
                      ),
                    );
                  },
                  child: const Text("打开链接解析"),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(LinkParsePage), findsOneWidget);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();

    final focus = FocusManager.instance.primaryFocus!;
    expect(
      focus.context!.findAncestorWidgetOfExactType<BackButton>(),
      isNotNull,
    );
  });

  testWidgets("pushed page focuses the back button and escape pops it", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text("子页面")),
                          body: const Center(child: Text("子页面内容")),
                        ),
                      ),
                    );
                  },
                  child: const Text("打开子页面"),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text("子页面内容"), findsOneWidget);

    final focus = FocusManager.instance.primaryFocus!;
    expect(
      focus.context!.findAncestorWidgetOfExactType<BackButton>(),
      isNotNull,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text("子页面内容"), findsNothing);
    expect(find.text("打开子页面"), findsOneWidget);

    // 鼠标打开时不应该自动抢焦点到返回按钮。
    await tester.tap(find.text("打开子页面"));
    await tester.pumpAndSettle();
    expect(find.text("子页面内容"), findsOneWidget);
    final mouseFocus = FocusManager.instance.primaryFocus!;
    expect(
      mouseFocus.context!.findAncestorWidgetOfExactType<BackButton>(),
      isNull,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text("子页面内容"), findsNothing);
    expect(find.text("打开子页面"), findsOneWidget);
  });

  testWidgets("hidden indexed pages are not focusable", (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const IndexedPage()));
    await tester.pumpAndSettle();

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final settingsIndex = HomeSettingsStore.instance.tabOrder.indexOf(
      HomeTab.mine,
    );
    bar.onDestinationSelected!(settingsIndex);
    await tester.pumpAndSettle();

    final hiddenNodes = FocusManager.instance.rootScope.traversalDescendants
        .where((node) {
          final context = node.context;
          return context != null &&
              context.findAncestorWidgetOfExactType<FollowPage>() != null;
        });
    expect(hiddenNodes, isEmpty);
  });
}
