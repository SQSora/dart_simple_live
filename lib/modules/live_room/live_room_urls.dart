import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';

String buildLiveRoomUrl(Site site, String roomId) {
  switch (site.id) {
    case Constant.kBiliBili:
      return "https://live.bilibili.com/$roomId";
    case Constant.kDouyu:
      return "https://www.douyu.com/$roomId";
    case Constant.kHuya:
      return "https://www.huya.com/$roomId";
    case Constant.kDouyin:
      return "https://live.douyin.com/$roomId";
    default:
      return roomId;
  }
}
