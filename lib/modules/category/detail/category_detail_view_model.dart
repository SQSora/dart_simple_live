import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_core/simple_live_core.dart';

class CategoryDetailViewModel extends RoomListViewModel {
  CategoryDetailViewModel(super.site, this.category);

  final LiveSubCategory category;

  @override
  Future<LiveCategoryResult> fetch(int page) {
    return site.liveSite.getCategoryRooms(category, page: page);
  }
}
