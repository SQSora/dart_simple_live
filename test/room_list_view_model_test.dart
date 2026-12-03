import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_core/simple_live_core.dart';

class _PagedRoomListViewModel extends RoomListViewModel {
  _PagedRoomListViewModel(super.site);

  bool fail = false;
  int calls = 0;

  @override
  Future<LiveCategoryResult> fetch(int page) async {
    calls += 1;
    if (fail) {
      throw Exception("network down");
    }
    final items = List.generate(
      2,
      (index) => LiveRoomItem(
        roomId: "${page}_$index",
        title: "page $page $index",
        cover: "",
        userName: "anchor",
      ),
    );
    return LiveCategoryResult(hasMore: page < 3, items: items);
  }
}

void main() {
  test('failed refresh keeps the previous pagination state', () async {
    final viewModel = _PagedRoomListViewModel(Sites.allSites["bilibili"]!);
    addTearDown(viewModel.dispose);

    await viewModel.refresh();
    await viewModel.loadMore();
    expect(viewModel.items.length, 4);
    expect(viewModel.hasMore, isTrue);

    viewModel.fail = true;
    await viewModel.refresh();
    expect(viewModel.error, isNotNull);
    expect(viewModel.items.length, 4);

    viewModel.fail = false;
    await viewModel.loadMore();
    expect(viewModel.items.map((item) => item.roomId).toList(), [
      "1_0",
      "1_1",
      "2_0",
      "2_1",
      "3_0",
      "3_1",
    ]);
    expect(
      viewModel.items.map((item) => item.roomId).toSet().length,
      viewModel.items.length,
    );
  });

  test(
    'retry after an empty failed refresh starts from the first page',
    () async {
      final viewModel = _PagedRoomListViewModel(Sites.allSites["bilibili"]!);
      addTearDown(viewModel.dispose);

      viewModel.fail = true;
      await viewModel.refresh();
      expect(viewModel.error, isNotNull);
      expect(viewModel.items, isEmpty);

      viewModel.fail = false;
      await viewModel.refresh();
      expect(viewModel.error, isNull);
      expect(viewModel.items.map((item) => item.roomId), ["1_0", "1_1"]);
    },
  );
}
