import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/db/follow_user.dart';

/// 关注主播的直播状态文案，直播中优先显示开播时长。
String followStatusText(FollowUser item) {
  if (item.liveStatus == 2) {
    final duration = Utils.liveDuration(item.liveStartTime);
    return duration.isEmpty ? "直播中" : duration;
  }
  if (item.liveStatus == 3) {
    return "轮播";
  }
  if (item.liveStatus == 1) {
    return "未开播";
  }
  if (item.liveStatus < 0) {
    return "刷新失败";
  }
  return "读取中";
}
