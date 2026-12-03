import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_core/simple_live_core.dart';

/// 直播间数据访问接口。
///
/// 把 [LiveSite] 的直接调用收拢到这里，页面和播放器只依赖该接口，
/// 测试可以注入固定数据而不触发网络请求。
abstract class LiveRoomRepository {
  Future<LiveRoomDetail> getRoomDetail(String roomId);

  Future<List<LivePlayQuality>> getPlayQualities(LiveRoomDetail detail);

  Future<LivePlayUrl> getPlayUrls(
    LiveRoomDetail detail,
    LivePlayQuality quality,
  );

  LiveDanmaku createDanmaku();
}

class SiteLiveRoomRepository implements LiveRoomRepository {
  SiteLiveRoomRepository(this.site);

  final Site site;

  @override
  Future<LiveRoomDetail> getRoomDetail(String roomId) {
    return site.liveSite.getRoomDetail(roomId: roomId);
  }

  @override
  Future<List<LivePlayQuality>> getPlayQualities(LiveRoomDetail detail) {
    return site.liveSite.getPlayQualites(detail: detail);
  }

  @override
  Future<LivePlayUrl> getPlayUrls(
    LiveRoomDetail detail,
    LivePlayQuality quality,
  ) {
    return site.liveSite.getPlayUrls(detail: detail, quality: quality);
  }

  @override
  LiveDanmaku createDanmaku() {
    return site.liveSite.getDanmaku();
  }
}
