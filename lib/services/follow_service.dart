import 'dart:collection';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/services/avatar_cache_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_core/simple_live_core.dart';

enum FollowSortMode { watchCount, followTime, liveStartTime }

extension FollowSortModeText on FollowSortMode {
  String get label {
    return switch (this) {
      FollowSortMode.watchCount => "观看次数",
      FollowSortMode.followTime => "关注时间",
      FollowSortMode.liveStartTime => "开播时间",
    };
  }
}

class FollowService extends ChangeNotifier {
  FollowService._();

  static final FollowService instance = FollowService._();

  static const String sortModeKey = "FollowSortMode";
  static const String statusConcurrencyKey = "FollowStatusConcurrency";
  static const String showReplayKey = "FollowShowReplay";
  static const String recordWatchCountKey = "FollowRecordWatchCount";

  /// 关注筛选栏固定在前面的内置筛选项，不能作为自定义标签名。
  static const List<String> builtinTagNames = ["全部", "直播中", "轮播", "未开播"];

  static const int autoConcurrencyValue = 0;
  static const int maxStatusConcurrency = 20;

  final List<FollowUser> _list = [];
  final Set<String> _profileBackfillTried = {};
  bool updating = false;
  bool showReplay = true;
  bool recordWatchCount = true;
  FollowSortMode sortMode = FollowSortMode.watchCount;
  int statusConcurrencySetting = autoConcurrencyValue;

  bool get autoStatusConcurrency => statusConcurrencySetting == 0;

  int get effectiveStatusConcurrency {
    if (statusConcurrencySetting == 0) {
      return statusConcurrencyForProcessors(Platform.numberOfProcessors);
    }
    return statusConcurrencySetting.clamp(1, maxStatusConcurrency);
  }

  /// 关注列表，已按当前排序规则排列。
  List<FollowUser> get list => List.unmodifiable(_list);

  List<FollowUser> get liveList => _list
      .where((item) => item.liveStatus == 2 || item.liveStatus == 3)
      .toList();

  List<FollowUser> get notLiveList =>
      _list.where((item) => item.liveStatus == 1).toList();

  List<FollowUserTag> get tags {
    final list = DBService.instance.getFollowTagList();
    list.sort((a, b) => a.id.compareTo(b.id));
    return list;
  }

  /// 某个关注项当前所属的全部自定义标签名。
  Set<String> tagNamesOf(String id) {
    final result = <String>{};
    for (final tag in tags) {
      if (tag.userId.contains(id)) {
        result.add(tag.tag);
      }
    }
    return result;
  }

  /// 校验标签名，返回错误文案；通过时返回 null。
  String? validateTagName(String name, {String? ignoreId}) {
    final normalized = name.trim();
    if (normalized.isEmpty) {
      return "请输入标签名";
    }
    if (builtinTagNames.contains(normalized)) {
      return "「$normalized」是内置筛选项";
    }
    for (final tag in tags) {
      if (tag.id != ignoreId && tag.tag == normalized) {
        return "标签已存在";
      }
    }
    return null;
  }

  Future<FollowUserTag?> createTag(String name) async {
    if (validateTagName(name) != null) {
      return null;
    }
    final tag = await DBService.instance.addFollowTag(name.trim());
    notifyListeners();
    return tag;
  }

  Future<void> addTagToFollow(FollowUser item, FollowUserTag tag) async {
    final target = _findById(item.id);
    final targetTag = DBService.instance.getFollowTag(tag.tag);
    if (target == null || targetTag == null) {
      return;
    }
    if (targetTag.userId.contains(target.id)) {
      await _syncLegacyTag(target);
      return;
    }
    targetTag.userId.add(target.id);
    await DBService.instance.updateFollowTag(targetTag);
    await _syncLegacyTag(target);
    notifyListeners();
  }

  Future<void> removeTagFromFollow(FollowUser item, FollowUserTag tag) async {
    final target = _findById(item.id);
    final targetTag = DBService.instance.getFollowTag(tag.tag);
    if (target == null || targetTag == null) {
      return;
    }
    if (!targetTag.userId.remove(target.id)) {
      return;
    }
    await DBService.instance.updateFollowTag(targetTag);
    await _syncLegacyTag(target);
    notifyListeners();
  }

  Future<void> toggleTagForFollow(FollowUser item, FollowUserTag tag) async {
    final targetTag = DBService.instance.getFollowTag(tag.tag);
    if (targetTag != null && targetTag.userId.contains(item.id)) {
      await removeTagFromFollow(item, tag);
    } else {
      await addTagToFollow(item, tag);
    }
  }

  Future<void> clearFollowTags(FollowUser item) async {
    final target = _findById(item.id);
    if (target == null) {
      return;
    }
    var changed = false;
    for (final tag in tags) {
      if (tag.userId.remove(target.id)) {
        await DBService.instance.updateFollowTag(tag);
        changed = true;
      }
    }
    if (!changed) {
      return;
    }
    await _syncLegacyTag(target);
    notifyListeners();
  }

  Future<bool> renameTag(FollowUserTag tag, String name) async {
    final normalized = name.trim();
    if (validateTagName(normalized, ignoreId: tag.id) != null) {
      return false;
    }
    final target = DBService.instance.getFollowTag(tag.tag);
    if (target == null || target.tag == normalized) {
      return target != null;
    }
    target.tag = normalized;
    await DBService.instance.updateFollowTag(target);
    for (final id in target.userId) {
      final follow = _findById(id);
      if (follow != null) {
        await _syncLegacyTag(follow);
      }
    }
    notifyListeners();
    return true;
  }

  Future<void> deleteTag(FollowUserTag tag) async {
    final target = DBService.instance.getFollowTag(tag.tag);
    if (target == null) {
      return;
    }
    final memberIds = List<String>.from(target.userId);
    await DBService.instance.deleteFollowTag(target.id);
    for (final id in memberIds) {
      final item = _findById(id);
      if (item != null) {
        await _syncLegacyTag(item);
      }
    }
    notifyListeners();
  }

  /// 兼容字段只保存第一个自定义标签；没有标签时留空。
  Future<void> _syncLegacyTag(FollowUser item) async {
    var next = "";
    for (final tag in tags) {
      if (tag.userId.contains(item.id)) {
        next = tag.tag;
        break;
      }
    }
    if (item.tag == next) {
      return;
    }
    item.tag = next;
    await DBService.instance.addFollow(item);
  }

  void load() {
    _loadSettings();
    _list
      ..clear()
      ..addAll(DBService.instance.getFollowList());
    _sort();
    notifyListeners();
  }

  void _loadSettings() {
    final box = DBService.instance.settingsBox;
    final modeValue = box.get(sortModeKey);
    sortMode = modeValue is num
        ? FollowSortMode.values[modeValue
              .toInt()
              .clamp(0, FollowSortMode.values.length - 1)
              .toInt()]
        : FollowSortMode.watchCount;

    final concurrency = box.get(statusConcurrencyKey);
    statusConcurrencySetting = concurrency is num
        ? concurrency.toInt().clamp(0, maxStatusConcurrency).toInt()
        : autoConcurrencyValue;

    final replay = box.get(showReplayKey);
    showReplay = replay is bool ? replay : true;

    final record = box.get(recordWatchCountKey);
    recordWatchCount = record is bool ? record : true;
  }

  bool isFollowed(String siteId, String roomId) {
    return DBService.instance.getFollowExist("${siteId}_$roomId");
  }

  Future<void> follow({
    required Site site,
    required LiveRoomItem room,
    String? face,
    int liveStatus = 0,
    String? liveStartTime,
  }) async {
    final id = "${site.id}_${room.roomId}";
    final existing = _findById(id);
    final record = FollowUser(
      id: id,
      roomId: room.roomId,
      siteId: site.id,
      userName: room.userName,
      face: face ?? room.cover,
      cover: room.cover,
      roomTitle: room.title,
      online: room.online,
      addTime: existing?.addTime ?? DateTime.now(),
      tag: existing?.tag ?? "",
      watchCount: existing?.watchCount ?? 0,
    );
    record.liveStatus = existing?.liveStatus ?? liveStatus;
    record.liveStartTime = existing?.liveStartTime ?? liveStartTime;

    await DBService.instance.addFollow(record);
    load();
  }

  Future<void> unfollow(String id) async {
    await DBService.instance.deleteFollow(id);
    await _removeTagMembership(id);
    load();
  }

  /// 用直播间的最新资料同步关注记录，空值不会覆盖已有资料。
  Future<bool> syncProfile({
    required String id,
    String? userName,
    String? face,
    String? cover,
    String? roomTitle,
    int? online,
  }) async {
    final target = _findById(id);
    if (target == null) {
      return false;
    }
    final changed = target.updateProfile(
      userName: userName,
      face: face,
      cover: cover,
      roomTitle: roomTitle,
      online: online,
    );
    if (!changed) {
      return false;
    }
    await DBService.instance.addFollow(target);
    notifyListeners();
    return true;
  }

  /// 更新直播状态。状态只存在于内存，不写入 Hive。
  void updateLiveStatus({
    required String id,
    required int liveStatus,
    String? liveStartTime,
  }) {
    final target = _findById(id);
    if (target == null ||
        (target.liveStatus == liveStatus &&
            target.liveStartTime == liveStartTime)) {
      return;
    }
    target.liveStatus = liveStatus;
    target.liveStartTime = liveStartTime;
    _sort();
    notifyListeners();
  }

  /// 平台可能把进入时的房间号换成稳定房间号，
  /// 迁移关注记录时保留原关注时间、标签和观看次数。
  Future<void> migrateRoomId({
    required Site site,
    required String oldRoomId,
    required String newRoomId,
    required String userName,
    required String face,
    String cover = "",
    String roomTitle = "",
  }) async {
    if (oldRoomId == newRoomId) {
      return;
    }

    final oldId = "${site.id}_$oldRoomId";
    final newId = "${site.id}_$newRoomId";
    FollowUser? existing;
    FollowUser? newRecord;
    for (final item in DBService.instance.getFollowList()) {
      if (item.id == oldId) {
        existing = item;
      } else if (item.id == newId) {
        newRecord = item;
      }
    }
    if (existing == null) {
      return;
    }

    if (newRecord != null) {
      // 新旧房间号同时存在时保留新记录，并把旧记录的关注时间和观看次数
      // 合并过去，避免关注页出现同一主播的两条记录。
      var changed = false;
      if (existing.watchCount > newRecord.watchCount) {
        newRecord.watchCount = existing.watchCount;
        changed = true;
      }
      if (existing.addTime.isBefore(newRecord.addTime)) {
        newRecord.addTime = existing.addTime;
        changed = true;
      }
      if (newRecord.tag.isEmpty && existing.tag.isNotEmpty) {
        newRecord.tag = existing.tag;
        changed = true;
      }
      if (changed) {
        await DBService.instance.addFollow(newRecord);
      }
      await DBService.instance.deleteFollow(oldId);
      await _migrateTagMembership(oldId, newId);
      load();
      return;
    }

    await DBService.instance.deleteFollow(oldId);
    await DBService.instance.addFollow(
      FollowUser(
        id: newId,
        roomId: newRoomId,
        siteId: site.id,
        userName: userName,
        face: face,
        cover: cover.isNotEmpty ? cover : existing.cover,
        roomTitle: roomTitle.isNotEmpty ? roomTitle : existing.roomTitle,
        online: existing.online,
        addTime: existing.addTime,
        tag: existing.tag,
        watchCount: existing.watchCount,
      ),
    );
    await _migrateTagMembership(oldId, newId);
    load();
  }

  /// 个人观看次数 +1，并刷新排序。
  Future<void> incrementWatchCount(String id) async {
    if (!recordWatchCount) {
      return;
    }
    final target = _findById(id);
    if (target == null) {
      return;
    }

    target.watchCount += 1;
    await DBService.instance.addFollow(target);
    load();
  }

  Future<void> setSortMode(FollowSortMode value) async {
    if (sortMode == value) {
      return;
    }
    sortMode = value;
    _sort();
    notifyListeners();
    final box = DBService.instance.settingsBox;
    await box.put(sortModeKey, value.index);
  }

  Future<void> setStatusConcurrency(int value) async {
    final next = value == 0 ? 0 : value.clamp(1, maxStatusConcurrency).toInt();
    if (statusConcurrencySetting == next) {
      return;
    }
    statusConcurrencySetting = next;
    notifyListeners();
    await DBService.instance.settingsBox.put(statusConcurrencyKey, next);
  }

  Future<void> setShowReplay(bool value) async {
    if (showReplay == value) {
      return;
    }
    showReplay = value;
    notifyListeners();
    await DBService.instance.settingsBox.put(showReplayKey, value);
  }

  Future<void> setRecordWatchCount(bool value) async {
    if (recordWatchCount == value) {
      return;
    }
    recordWatchCount = value;
    notifyListeners();
    await DBService.instance.settingsBox.put(recordWatchCountKey, value);
  }

  /// 并发刷新所有关注主播的直播状态。
  ///
  /// 只有正在直播的主播才继续拉取房间详情，用于同步昵称和头像。
  Future<void> refreshStatuses() async {
    if (updating) {
      return;
    }
    load();
    if (_list.isEmpty) {
      return;
    }

    updating = true;
    notifyListeners();

    try {
      final queue = Queue<FollowUser>.from(_interleaveByPlatform(_list));
      final workerCount = min(effectiveStatusConcurrency, queue.length);
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          await _updateStatus(queue.removeFirst());
        }
      }

      await Future.wait(List.generate(workerCount, (_) => worker()));
      _sort();
    } finally {
      updating = false;
      notifyListeners();
    }
  }

  /// 网络状态查询是 I/O 密集型，按 CPU 核数放大并发，限制在 4～20。
  @visibleForTesting
  static int statusConcurrencyForProcessors(int processors) {
    if (processors <= 0) {
      return 4;
    }
    return (processors * 2.5).round().clamp(4, 20).toInt();
  }

  /// 按平台交错排列，避免所有 worker 同时被单一平台拖住。
  List<FollowUser> _interleaveByPlatform(List<FollowUser> list) {
    final grouped = <String, Queue<FollowUser>>{};
    for (final item in list) {
      grouped.putIfAbsent(item.siteId, () => Queue<FollowUser>()).add(item);
    }
    final result = <FollowUser>[];
    while (grouped.values.any((queue) => queue.isNotEmpty)) {
      for (final queue in grouped.values) {
        if (queue.isNotEmpty) {
          result.add(queue.removeFirst());
        }
      }
    }
    return result;
  }

  Future<void> _updateStatus(FollowUser item) async {
    final site = Sites.allSites[item.siteId];
    if (site == null) {
      item.liveStatus = -1;
      item.liveStartTime = null;
      return;
    }

    LiveRoomStatus status;
    try {
      status = await site.liveSite.getLiveStatus(roomId: item.roomId);
    } catch (_) {
      item.liveStatus = -1;
      item.liveStartTime = null;
      return;
    }

    item.liveStatus = switch (status) {
      LiveRoomStatus.live => 2,
      LiveRoomStatus.replay => 3,
      LiveRoomStatus.offline => 1,
      LiveRoomStatus.unknown => -1,
    };

    final isLive = status == LiveRoomStatus.live;
    final isReplay = status == LiveRoomStatus.replay;
    // 导入的旧关注记录没有封面，未开播时也补拉一次详情；每个房间每次启动只补一次。
    final needsProfileBackfill =
        !isLive &&
        !isReplay &&
        (item.cover.isEmpty || item.face.isEmpty || item.roomTitle.isEmpty) &&
        !_profileBackfillTried.contains(item.id);

    if (!isLive && !isReplay && !needsProfileBackfill) {
      item.liveStartTime = null;
      if (status == LiveRoomStatus.offline && item.online != 0) {
        item.online = 0;
        await DBService.instance.addFollow(item);
      }
      return;
    }

    try {
      final detail = await site.liveSite.getRoomDetail(roomId: item.roomId);
      _profileBackfillTried.add(item.id);
      item.liveStartTime = isLive ? detail.showTime : null;
      var changed = false;
      if (status == LiveRoomStatus.offline && item.online != 0) {
        item.online = 0;
        changed = true;
      }
      if (item.updateProfile(
        userName: detail.userName,
        face: detail.userAvatar,
        cover: detail.cover,
        roomTitle: detail.title,
        online: isLive || isReplay ? detail.online : null,
      )) {
        changed = true;
      }
      if (changed) {
        await DBService.instance.addFollow(item);
      }
      AvatarCacheService.instance.precache(detail.userAvatar);
    } catch (_) {
      // 详情失败不影响已经拿到的直播或轮播状态。
      if (isLive) {
        item.liveStartTime = null;
      }
    }
  }

  FollowUser? _findById(String id) {
    for (final item in _list) {
      if (item.id == id) {
        return item;
      }
    }
    for (final item in DBService.instance.getFollowList()) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }

  Future<void> _removeTagMembership(String id) async {
    for (final tag in DBService.instance.getFollowTagList()) {
      if (tag.userId.remove(id)) {
        await DBService.instance.updateFollowTag(tag);
      }
    }
  }

  Future<void> _migrateTagMembership(String oldId, String newId) async {
    for (final tag in DBService.instance.getFollowTagList()) {
      if (!tag.userId.remove(oldId)) {
        continue;
      }
      if (!tag.userId.contains(newId)) {
        tag.userId.add(newId);
      }
      await DBService.instance.updateFollowTag(tag);
    }
  }

  void _sort() {
    _list.sort((a, b) {
      final status = _statusRank(
        b.liveStatus,
      ).compareTo(_statusRank(a.liveStatus));
      if (status != 0) {
        return status;
      }
      switch (sortMode) {
        case FollowSortMode.watchCount:
          final count = b.watchCount.compareTo(a.watchCount);
          if (count != 0) {
            return count;
          }
        case FollowSortMode.followTime:
          return b.addTime.compareTo(a.addTime);
        case FollowSortMode.liveStartTime:
          final start = _liveStartValue(b).compareTo(_liveStartValue(a));
          if (start != 0) {
            return start;
          }
      }
      return b.addTime.compareTo(a.addTime);
    });
  }

  int _liveStartValue(FollowUser item) {
    return int.tryParse(item.liveStartTime ?? "") ?? -1;
  }

  /// 直播中优先，轮播其次，未开播再次，未检测/检测失败最后。
  int _statusRank(int status) {
    return switch (status) {
      2 => 4,
      3 => 3,
      1 => 2,
      0 => 1,
      _ => 0,
    };
  }
}
