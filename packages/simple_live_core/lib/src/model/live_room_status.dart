/// 直播间当前状态。
///
/// [replay] 表示平台正在轮播/回放内容，和未开播区分开。
enum LiveRoomStatus {
  live,
  replay,
  offline,
  unknown,
}
