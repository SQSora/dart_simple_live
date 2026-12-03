import 'dart:convert';

class LiveRoomItem {
  /// 房间ID
  final String roomId;

  /// 标题
  final String title;

  /// 封面
  final String cover;

  /// 用户名
  final String userName;

  /// 主播头像
  final String userAvatar;

  /// 人气/在线人数
  final int online;

  /// 是否正在轮播/回放。
  final bool isReplay;

  LiveRoomItem({
    required this.roomId,
    required this.title,
    required this.cover,
    required this.userName,
    this.userAvatar = "",
    this.online = 0,
    this.isReplay = false,
  });

  @override
  String toString() {
    return json.encode({
      "roomId": roomId,
      "title": title,
      "cover": cover,
      "userName": userName,
      "userAvatar": userAvatar,
      "online": online,
      "isReplay": isReplay,
    });
  }
}
