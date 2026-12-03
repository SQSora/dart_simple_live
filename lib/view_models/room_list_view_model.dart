import 'package:flutter/foundation.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_core/simple_live_core.dart';

/// 直播间列表的公共状态：刷新、分页、加载更多与错误处理。
abstract class RoomListViewModel extends ChangeNotifier {
  RoomListViewModel(this.site);

  final Site site;
  final List<LiveRoomItem> items = [];

  int _page = 1;
  int _generation = 0;
  bool loading = false;
  bool loadingMore = false;
  bool hasMore = true;
  String? error;
  String? loadMoreError;
  bool _disposed = false;

  @protected
  Future<LiveCategoryResult> fetch(int page);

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
    final generation = ++_generation;
    loading = true;
    error = null;
    loadMoreError = null;
    _notify();

    try {
      // 先请求第一页，成功后才替换旧列表。刷新失败时保留原列表、
      // 页码和 hasMore，避免后续 loadMore 又从第一页开始追加重复数据。
      final result = await fetch(1);
      if (_disposed || generation != _generation) {
        return;
      }
      items
        ..clear()
        ..addAll(result.items);
      hasMore = result.hasMore;
      _page = 2;
    } catch (e) {
      if (_disposed || generation != _generation) {
        return;
      }
      error = formatError(e);
    } finally {
      if (generation == _generation) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    if (loading || loadingMore || !hasMore) {
      return;
    }
    final generation = _generation;
    final page = _page;
    loadingMore = true;
    loadMoreError = null;
    _notify();

    try {
      final result = await fetch(page);
      if (_disposed || generation != _generation) {
        return;
      }
      items.addAll(result.items);
      hasMore = result.hasMore;
      _page = page + 1;
    } catch (e) {
      if (_disposed || generation != _generation) {
        return;
      }
      loadMoreError = formatError(e);
    } finally {
      loadingMore = false;
      _notify();
    }
  }

  static String formatError(Object error) {
    if (error is CoreError) {
      final message = error.message.trim();
      if (message == "发送GET请求失败" ||
          message == "发送POST请求失败" ||
          message == "发送HEAD请求失败" ||
          message == "网络GET请求失败" ||
          message == "网络POST请求失败") {
        return "网络请求失败，请检查网络后重试";
      }
      if (message.isNotEmpty) {
        return message;
      }
      if (error.statusCode != 0) {
        return error.statusCodeToString(error.statusCode);
      }
      return "网络请求失败，请稍后重试";
    }
    if (error is FormatException) {
      return "接口数据解析失败，请稍后重试";
    }
    if (error is NoSuchMethodError ||
        error is TypeError ||
        error is RangeError ||
        error is StateError ||
        error is ArgumentError) {
      return "接口返回数据异常，请稍后重试";
    }

    var text = error.toString().trim();
    text = text.replaceFirst(RegExp(r'^Exception:\s*'), '');
    text = text.replaceFirst(RegExp(r'^Error:\s*'), '');
    if (text.contains("\n")) {
      text = text.split("\n").first.trim();
    }
    if (text.contains("Null check operator used on a null value") ||
        text.contains("Instance of ")) {
      return "接口返回数据异常，请稍后重试";
    }
    if (text.isEmpty) {
      return "操作失败，请稍后重试";
    }
    return text;
  }
}
