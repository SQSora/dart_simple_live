import 'package:flutter/foundation.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_core/simple_live_core.dart';

enum LiveSearchMode { room, anchor }

class SearchRoomListViewModel extends RoomListViewModel {
  SearchRoomListViewModel(super.site, this.keyword);

  final String keyword;

  @override
  Future<LiveCategoryResult> fetch(int page) async {
    final result = await site.liveSite.searchRooms(keyword, page: page);
    return LiveCategoryResult(hasMore: result.hasMore, items: result.items);
  }
}

/// 搜索主播结果的分页状态。
///
/// 主播结果没有封面卡片，单独维护分页可以避免把 `RoomListViewModel`
/// 改造成泛型而影响热门和分区列表。
class SearchAnchorListViewModel extends ChangeNotifier {
  SearchAnchorListViewModel(this.site, this.keyword);

  final Site site;
  final String keyword;
  final List<LiveAnchorItem> items = [];

  int _page = 1;
  bool loading = false;
  bool loadingMore = false;
  bool hasMore = true;
  String? error;
  String? loadMoreError;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    if (loading) {
      return;
    }
    loading = true;
    error = null;
    loadMoreError = null;
    _page = 1;
    hasMore = true;
    _notify();

    try {
      final result = await site.liveSite.searchAnchors(keyword, page: _page);
      if (_disposed) {
        return;
      }
      items
        ..clear()
        ..addAll(result.items);
      hasMore = result.hasMore;
      _page++;
    } catch (e) {
      error = RoomListViewModel.formatError(e);
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<void> loadMore() async {
    if (loading || loadingMore || !hasMore) {
      return;
    }
    loadingMore = true;
    loadMoreError = null;
    _notify();

    try {
      final result = await site.liveSite.searchAnchors(keyword, page: _page);
      if (_disposed) {
        return;
      }
      items.addAll(result.items);
      hasMore = result.hasMore;
      _page++;
    } catch (e) {
      loadMoreError = RoomListViewModel.formatError(e);
    } finally {
      loadingMore = false;
      _notify();
    }
  }
}
