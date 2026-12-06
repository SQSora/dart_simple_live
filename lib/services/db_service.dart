import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/models/db/history.dart';

class DBService {
  DBService._();

  static final DBService instance = DBService._();

  late Box<FollowUser> followBox;
  late Box<FollowUserTag> tagBox;
  late Box<History> historyBox;
  late Box settingsBox;

  Future<void> init() async {
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(FollowUserAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(HistoryAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(FollowUserTagAdapter());
    }

    followBox = await Hive.openBox<FollowUser>("FollowUser");
    tagBox = await Hive.openBox<FollowUserTag>("FollowUserTag");
    historyBox = await Hive.openBox<History>("History");
    settingsBox = await Hive.openBox("LocalStorage");
  }

  // 关注用户

  bool getFollowExist(String id) {
    return followBox.containsKey(id);
  }

  List<FollowUser> getFollowList() {
    return followBox.values.toList();
  }

  Future<void> addFollow(FollowUser follow) async {
    await followBox.put(follow.id, follow);
  }

  Future<void> deleteFollow(String id) async {
    await followBox.delete(id);
  }

  // 关注标签

  FollowUserTag? getFollowTag(String tag) {
    for (final item in tagBox.values) {
      if (item.tag == tag) {
        return item;
      }
    }
    return null;
  }

  bool getFollowTagExistByTag(String tag) {
    return tagBox.values.any((item) => item.tag == tag);
  }

  List<FollowUserTag> getFollowTagList() {
    return tagBox.values.toList();
  }

  Future<FollowUserTag> addFollowTag(String tag) async {
    final existing = getFollowTag(tag);
    if (existing != null) {
      return existing;
    }
    final base = DateTime.now().microsecondsSinceEpoch;
    var id = base.toString();
    var suffix = 0;
    // Windows 的时钟精度可能让连续两次创建落在同一微秒，需要避免覆盖。
    while (tagBox.containsKey(id)) {
      id = "${base}_${suffix++}";
    }
    final item = FollowUserTag(id: id, tag: tag, userId: []);
    await tagBox.put(item.id, item);
    return item;
  }

  /// 按标签名合并远端标签，避免不同设备创建的同名标签同时存在。
  ///
  /// - 本机已有同名标签：复用本机 id，合并 userId
  /// - 没有同名但 id 被占用：生成新 id，避免覆盖本机其他标签
  Future<FollowUserTag> mergeFollowTag(FollowUserTag incoming) async {
    final name = incoming.tag.trim();
    if (name.isEmpty) {
      throw const FormatException("标签名不能为空");
    }

    final existing = getFollowTag(name);
    if (existing != null) {
      var changed = false;
      for (final userId in incoming.userId) {
        if (!existing.userId.contains(userId)) {
          existing.userId.add(userId);
          changed = true;
        }
      }
      if (changed) {
        await updateFollowTag(existing);
      }
      return existing;
    }

    final merged = FollowUserTag(
      id: incoming.id,
      tag: name,
      userId: <String>[],
    );
    for (final userId in incoming.userId) {
      if (!merged.userId.contains(userId)) {
        merged.userId.add(userId);
      }
    }

    if (tagBox.containsKey(merged.id)) {
      // 极少数 id 冲突：保留本机原标签，给远端标签重新分配 id。
      final created = await addFollowTag(name);
      for (final userId in merged.userId) {
        if (!created.userId.contains(userId)) {
          created.userId.add(userId);
        }
      }
      await updateFollowTag(created);
      return created;
    }

    await updateFollowTag(merged);
    return merged;
  }

  Future<void> updateFollowTag(FollowUserTag followTag) async {
    await tagBox.put(followTag.id, followTag);
  }

  Future<void> deleteFollowTag(String id) async {
    await tagBox.delete(id);
  }

  // 播放历史

  History? getHistory(String id) {
    if (historyBox.containsKey(id)) {
      return historyBox.get(id);
    }
    return null;
  }

  List<History> getHistories() {
    final list = historyBox.values.toList();
    list.sort((a, b) => b.updateTime.compareTo(a.updateTime));
    return list;
  }

  Future<void> addOrUpdateHistory(History history) async {
    await historyBox.put(history.id, history);
  }

  Future<void> deleteHistory(String id) async {
    await historyBox.delete(id);
  }

  Future<void> clearHistory() async {
    await historyBox.clear();
  }

  /// 退出应用前等待所有 box 落盘，避免丢失最后一次写入。
  Future<void> flush() async {
    await Future.wait([
      followBox.flush(),
      tagBox.flush(),
      historyBox.flush(),
      settingsBox.flush(),
    ]);
  }
}
