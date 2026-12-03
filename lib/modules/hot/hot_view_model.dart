import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_core/simple_live_core.dart';

class HotViewModel extends RoomListViewModel {
  HotViewModel(super.site);

  @override
  Future<LiveCategoryResult> fetch(int page) {
    return site.liveSite.getRecommendRooms(page: page);
  }
}
