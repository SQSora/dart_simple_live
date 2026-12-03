import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/main.dart';
import 'package:simple_live_app/modules/category/category_section.dart';
import 'package:simple_live_app/modules/mine/mine_page.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_app/widgets/frosted_bar.dart';
import 'package:simple_live_app/widgets/live_room_card.dart';
import 'package:simple_live_app/widgets/room_grid.dart';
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

  test('onlineToString formats ten-thousands', () {
    expect(Utils.onlineToString(9999), "9999");
    expect(Utils.onlineToString(10000), "1.0万");
    expect(Utils.onlineToString(123456), "12.3万");
  });

  test('liveDuration formats live time', () {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    expect(Utils.liveDuration("${now - 10}"), "刚刚");
    expect(Utils.liveDuration("${now - 65}"), "1分钟");
    expect(Utils.liveDuration("${now - 3660}"), "1小时1分钟");
    expect(Utils.liveDuration(""), "");
  });

  test('formatError maps technical errors to friendly messages', () {
    expect(
      RoomListViewModel.formatError(CoreError("发送GET请求失败")),
      "网络请求失败，请检查网络后重试",
    );
    expect(
      RoomListViewModel.formatError(CoreError("", statusCode: 404)),
      "服务器找不到请求的资源(404)",
    );
    expect(
      RoomListViewModel.formatError(const FormatException("bad json")),
      "接口数据解析失败，请稍后重试",
    );
  });

  testWidgets('app starts on follow page', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text("关注"), findsWidgets);
    expect(find.text("还没有关注的主播"), findsOneWidget);
  });

  testWidgets('page body avoids side cutouts', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(left: 44, right: 44);
    tester.view.viewPadding = const FakeViewPadding(left: 44, right: 44);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const MinePage()));
    await tester.pump();

    final chevron = tester.getRect(find.byIcon(Icons.chevron_right).first);
    expect(chevron.right, lessThanOrEqualTo(900 - 44));
  });

  testWidgets('bottom navigation fills the system inset', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MyApp());
    await tester.pump();

    final navigationBar = tester.getRect(find.byType(NavigationBar));
    expect(navigationBar.bottom, 800);
    expect(navigationBar.height, greaterThan(80));

    final navigation = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(navigation.backgroundColor, Colors.transparent);
    expect(
      navigation.labelBehavior,
      NavigationDestinationLabelBehavior.alwaysHide,
    );
    expect(navigation.height, 64);
    expect(find.byType(FrostedBar), findsWidgets);

    final frostedBar = tester.widget<FrostedBar>(
      find
          .ancestor(
            of: find.byType(NavigationBar),
            matching: find.byType(FrostedBar),
          )
          .first,
    );
    expect(frostedBar.blur, greaterThan(0));
    expect(frostedBar.enabled, isTrue);
    final scaffold = tester.widget<Scaffold>(
      find
          .ancestor(
            of: find.byType(NavigationBar),
            matching: find.byType(Scaffold),
          )
          .first,
    );
    expect(scaffold.extendBody, isTrue);
  });

  testWidgets('frosted bars can be disabled', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      ThemeSettingsStore.instance.setFrostedBars(false);
      await DBService.instance.settingsBox.flush();
    });

    await tester.pumpWidget(const MyApp());
    await tester.pump();

    final frostedBar = tester.widget<FrostedBar>(
      find
          .ancestor(
            of: find.byType(NavigationBar),
            matching: find.byType(FrostedBar),
          )
          .first,
    );
    expect(frostedBar.enabled, isFalse);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  test('room list view model paginates', () async {
    final viewModel = _PagedRoomListViewModel(Sites.supportSites.first);
    addTearDown(viewModel.dispose);
    await viewModel.refresh();
    expect(viewModel.items.length, 2);
    expect(viewModel.hasMore, isTrue);

    await viewModel.loadMore();
    expect(viewModel.items.length, 4);
    expect(viewModel.hasMore, isFalse);
  });

  testWidgets('room grid renders live room cards', (tester) async {
    final viewModel = _FakeRoomListViewModel(Sites.supportSites.first);
    addTearDown(viewModel.dispose);
    await viewModel.refresh();

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<RoomListViewModel>.value(
          value: viewModel,
          child: Scaffold(body: RoomGrid(site: viewModel.site)),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(LiveRoomCard), findsNWidgets(2));

    final card = find.widgetWithText(LiveRoomCard, "测试直播间一");
    final avatar = find.descendant(
      of: card,
      matching: find.byKey(const Key("room_card_avatar")),
    );
    final title = find.descendant(of: card, matching: find.text("测试直播间一"));
    expect(tester.getCenter(avatar).dx, lessThan(tester.getTopLeft(title).dx));
    expect(find.byKey(const Key("room_card_status")), findsNothing);
    expect(
      tester.getSize(find.byType(LiveRoomCard).first).height,
      lessThanOrEqualTo(172),
    );
  });

  testWidgets('room card shows replay badge', (tester) async {
    final site = Sites.supportSites.first;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 240,
            height: 172,
            child: LiveRoomCard(
              site,
              LiveRoomItem(
                roomId: "replay",
                title: "轮播直播间",
                cover: "",
                userName: "轮播主播",
                isReplay: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key("room_card_status")), findsOneWidget);
    expect(find.text("轮播"), findsOneWidget);
  });

  testWidgets('category section renders and expands', (tester) async {
    final category = LiveCategory(
      id: "category_1",
      name: "游戏",
      children: List.generate(
        20,
        (index) => LiveSubCategory(
          id: "$index",
          name: "子分类$index",
          parentId: "category_1",
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: CategorySection(
                  site: Sites.supportSites.first,
                  category: category,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text("游戏"), findsOneWidget);
    expect(find.text("显示全部"), findsOneWidget);

    await tester.tap(find.text("显示全部"));
    await tester.pump();
    expect(find.text("显示全部"), findsNothing);
  });
}

class _FakeRoomListViewModel extends RoomListViewModel {
  _FakeRoomListViewModel(super.site);

  @override
  Future<LiveCategoryResult> fetch(int page) async {
    return LiveCategoryResult(
      hasMore: false,
      items: [
        LiveRoomItem(
          roomId: "1",
          title: "测试直播间一",
          cover: "",
          userName: "主播一",
          userAvatar: "https://example.com/avatar1.png",
          online: 12000,
        ),
        LiveRoomItem(
          roomId: "2",
          title: "测试直播间二",
          cover: "",
          userName: "主播二",
          userAvatar: "https://example.com/avatar2.png",
          online: 34000,
        ),
      ],
    );
  }
}

class _PagedRoomListViewModel extends RoomListViewModel {
  _PagedRoomListViewModel(super.site);

  @override
  Future<LiveCategoryResult> fetch(int page) async {
    if (page == 1) {
      return LiveCategoryResult(
        hasMore: true,
        items: [
          LiveRoomItem(roomId: "1", title: "第一页一", cover: "", userName: "主播一"),
          LiveRoomItem(roomId: "2", title: "第一页二", cover: "", userName: "主播二"),
        ],
      );
    }
    return LiveCategoryResult(
      hasMore: false,
      items: [
        LiveRoomItem(roomId: "3", title: "第二页一", cover: "", userName: "主播三"),
        LiveRoomItem(roomId: "4", title: "第二页二", cover: "", userName: "主播四"),
      ],
    );
  }
}
