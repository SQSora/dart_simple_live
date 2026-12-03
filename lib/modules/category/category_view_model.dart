import 'package:flutter/foundation.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_core/simple_live_core.dart';

class CategoryViewModel extends ChangeNotifier {
  CategoryViewModel(this.site);

  final Site site;
  final List<LiveCategory> categories = [];

  bool loading = false;
  String? error;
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

  Future<void> load() async {
    if (loading) {
      return;
    }
    loading = true;
    error = null;
    _notify();

    try {
      final result = await site.liveSite.getCategores();
      if (_disposed) {
        return;
      }
      categories
        ..clear()
        ..addAll(result);
    } catch (e) {
      error = RoomListViewModel.formatError(e);
    } finally {
      loading = false;
      _notify();
    }
  }
}
