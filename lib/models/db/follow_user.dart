import 'package:hive_ce/hive.dart';

part 'follow_user.g.dart';

@HiveType(typeId: 1)
class FollowUser {
  FollowUser({
    required this.id,
    required this.roomId,
    required this.siteId,
    required this.userName,
    required this.face,
    this.cover = "",
    this.roomTitle = "",
    this.online = 0,
    required this.addTime,
    this.tag = "",
    this.watchCount = 0,
  });

  /// id = siteId_roomId
  @HiveField(0)
  String id;

  @HiveField(1)
  String roomId;

  @HiveField(2)
  String siteId;

  @HiveField(3)
  String userName;

  @HiveField(4)
  String face;

  @HiveField(5)
  DateTime addTime;

  /// 原版备份格式的单个标签，多标签关系以 `FollowUserTag` 为准。
  /// 空字符串和旧数据里的“全部”都表示没有标签。
  @HiveField(6, defaultValue: "全部")
  String tag;

  @HiveField(7, defaultValue: 0)
  int watchCount;

  /// 直播间封面，用于关注卡片。
  @HiveField(8, defaultValue: "")
  String cover;

  /// 最近一次拉取到的直播间标题。
  @HiveField(10, defaultValue: "")
  String roomTitle;

  /// 最近一次刷新到的在线人气。
  @HiveField(9, defaultValue: 0)
  int online;

  /// 直播状态，仅运行时使用，不写入 Hive。
  /// 0 = 未知，1 = 未开播，2 = 直播中，3 = 轮播。
  int liveStatus = 0;

  /// 开播时间戳，仅运行时使用。
  String? liveStartTime;

  bool updateProfile({
    String? userName,
    String? face,
    String? cover,
    String? roomTitle,
    int? online,
  }) {
    var changed = false;
    var newName = userName?.trim() ?? "";
    var newFace = face?.trim() ?? "";
    var newCover = cover?.trim() ?? "";
    var newTitle = roomTitle?.trim() ?? "";
    if (newName.isNotEmpty && this.userName != newName) {
      this.userName = newName;
      changed = true;
    }
    if (newFace.isNotEmpty && this.face != newFace) {
      this.face = newFace;
      changed = true;
    }
    if (newCover.isNotEmpty && this.cover != newCover) {
      this.cover = newCover;
      changed = true;
    }
    if (newTitle.isNotEmpty && this.roomTitle != newTitle) {
      this.roomTitle = newTitle;
      changed = true;
    }
    if (online != null && this.online != online) {
      this.online = online;
      changed = true;
    }
    return changed;
  }

  factory FollowUser.fromJson(Map<String, dynamic> json) => FollowUser(
    id: json['id'],
    roomId: json['roomId'],
    siteId: json['siteId'],
    userName: json['userName'],
    face: json['face'],
    cover: json['cover'] ?? "",
    roomTitle: json['roomTitle'] ?? "",
    online: (json['online'] as num?)?.toInt() ?? 0,
    addTime: DateTime.parse(json['addTime']),
    tag: json["tag"] ?? "",
    watchCount: (json["watchCount"] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'roomId': roomId,
    'siteId': siteId,
    'userName': userName,
    'face': face,
    'cover': cover,
    'roomTitle': roomTitle,
    'online': online,
    'addTime': addTime.toString(),
    'tag': tag,
    'watchCount': watchCount,
  };
}
