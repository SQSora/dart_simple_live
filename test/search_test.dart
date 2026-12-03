import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/search/live_search_page.dart';
import 'package:simple_live_app/modules/search/search_view_model.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

class _FakeSearchLiveSite extends LiveSite {
  _FakeSearchLiveSite({
    this.roomsByPage = const {},
    this.anchorsByPage = const {},
  });

  final Map<int, List<LiveRoomItem>> roomsByPage;
  final Map<int, List<LiveAnchorItem>> anchorsByPage;
  String? roomKeyword;
  String? anchorKeyword;

  @override
  Future<LiveSearchRoomResult> searchRooms(
    String keyword, {
    int page = 1,
  }) async {
    roomKeyword = keyword;
    return LiveSearchRoomResult(
      hasMore: roomsByPage.containsKey(page + 1),
      items: roomsByPage[page] ?? const [],
    );
  }

  @override
  Future<LiveSearchAnchorResult> searchAnchors(
    String keyword, {
    int page = 1,
  }) async {
    anchorKeyword = keyword;
    return LiveSearchAnchorResult(
      hasMore: anchorsByPage.containsKey(page + 1),
      items: anchorsByPage[page] ?? const [],
    );
  }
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

  LiveRoomItem room(String id, String title) {
    return LiveRoomItem(roomId: id, title: title, cover: "", userName: "主播$id");
  }

  test('room search view model paginates results', () async {
    final liveSite = _FakeSearchLiveSite(
      roomsByPage: {
        1: [room("1", "第一页直播间")],
        2: [room("2", "第二页直播间")],
      },
    );
    final site = Site(id: "fake", name: "测试站", liveSite: liveSite);
    final viewModel = SearchRoomListViewModel(site, "测试关键词");
    addTearDown(viewModel.dispose);

    await viewModel.refresh();
    expect(viewModel.items.length, 1);
    expect(viewModel.hasMore, isTrue);
    expect(liveSite.roomKeyword, "测试关键词");

    await viewModel.loadMore();
    expect(viewModel.items.length, 2);
    expect(viewModel.hasMore, isFalse);
  });

  test('anchor search view model paginates results', () async {
    final liveSite = _FakeSearchLiveSite(
      anchorsByPage: {
        1: [
          LiveAnchorItem(
            roomId: "1",
            avatar: "",
            userName: "第一页主播",
            liveStatus: true,
          ),
        ],
        2: [
          LiveAnchorItem(
            roomId: "2",
            avatar: "",
            userName: "第二页主播",
            liveStatus: false,
          ),
        ],
      },
    );
    final site = Site(id: "fake", name: "测试站", liveSite: liveSite);
    final viewModel = SearchAnchorListViewModel(site, "测试关键词");
    addTearDown(viewModel.dispose);

    await viewModel.refresh();
    expect(viewModel.items.length, 1);
    expect(viewModel.hasMore, isTrue);
    expect(liveSite.anchorKeyword, "测试关键词");

    await viewModel.loadMore();
    expect(viewModel.items.length, 2);
    expect(viewModel.hasMore, isFalse);
  });

  testWidgets('search page switches between rooms and anchors', (tester) async {
    final liveSite = _FakeSearchLiveSite(
      roomsByPage: {
        1: [room("1", "搜索到的直播间")],
      },
      anchorsByPage: {
        1: [
          LiveAnchorItem(
            roomId: "2",
            avatar: "",
            userName: "搜索到的主播",
            liveStatus: true,
          ),
        ],
      },
    );
    final site = Site(id: "fake", name: "测试站", liveSite: liveSite);

    await tester.pumpWidget(testApp(LiveSearchPage(sites: [site])));
    await tester.pump();

    expect(find.text("搜索测试站的直播间和主播"), findsOneWidget);

    await tester.enterText(find.byType(TextField), "直播");
    await tester.tap(find.byTooltip("搜索"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text("搜索到的直播间"), findsOneWidget);

    await tester.tap(find.text("主播"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text("搜索到的主播"), findsOneWidget);
    expect(find.text("直播中"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search page switches platform tabs', (tester) async {
    final first = _FakeSearchLiveSite(
      roomsByPage: {
        1: [room("1", "平台一结果")],
      },
    );
    final second = _FakeSearchLiveSite(
      roomsByPage: {
        1: [room("2", "平台二结果")],
      },
    );
    final sites = [
      Site(id: "one", name: "平台一", liveSite: first),
      Site(id: "two", name: "平台二", liveSite: second),
    ];

    await tester.pumpWidget(testApp(LiveSearchPage(sites: sites)));
    await tester.pump();

    await tester.enterText(find.byType(TextField), "关键词");
    await tester.tap(find.byTooltip("搜索"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text("平台一结果"), findsOneWidget);

    await tester.tap(find.text("平台二"));
    await tester.pumpAndSettle();

    expect(find.text("平台二结果"), findsOneWidget);
  });

  testWidgets('search page shows empty result message', (tester) async {
    final liveSite = _FakeSearchLiveSite();
    final site = Site(id: "fake", name: "测试站", liveSite: liveSite);

    await tester.pumpWidget(testApp(LiveSearchPage(sites: [site])));
    await tester.pump();

    await tester.enterText(find.byType(TextField), "没有结果");
    await tester.tap(find.byTooltip("搜索"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text("没有找到相关直播间"), findsOneWidget);

    await tester.tap(find.text("主播"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text("没有找到相关主播"), findsOneWidget);
  });
}
