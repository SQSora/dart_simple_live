import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_core/simple_live_core.dart';

class HistoryService extends ChangeNotifier {
  HistoryService._();

  static final HistoryService instance = HistoryService._();

  static const int maxItems = 1000;

  final List<History> _list = [];
  bool _loaded = false;

  List<History> get list {
    _ensureLoaded();
    return List.unmodifiable(_list);
  }

  void reload() {
    _list
      ..clear()
      ..addAll(DBService.instance.getHistories());
    _loaded = true;
    _trimOverflow();
    notifyListeners();
  }

  Future<void> record({
    required Site site,
    required LiveRoomItem room,
    String? face,
  }) async {
    _ensureLoaded();
    final id = "${site.id}_${room.roomId}";
    final item = History(
      id: id,
      roomId: room.roomId,
      siteId: site.id,
      userName: room.userName,
      face: face ?? room.cover,
      cover: room.cover,
      updateTime: DateTime.now(),
    );

    _list.removeWhere((history) => history.id == id);
    _list.insert(0, item);
    _trimOverflow();
    notifyListeners();

    await DBService.instance.addOrUpdateHistory(item);
  }

  Future<void> remove(String id) async {
    _ensureLoaded();
    _list.removeWhere((item) => item.id == id);
    notifyListeners();

    await DBService.instance.deleteHistory(id);
  }

  /// 平台把一次性房间号换成稳定房间号时，历史记录跟随迁移。
  Future<void> migrateRoomId({
    required Site site,
    required String oldRoomId,
    required String newRoomId,
    required String userName,
    required String face,
    String cover = "",
  }) async {
    if (oldRoomId == newRoomId) {
      return;
    }
    _ensureLoaded();
    final oldId = "${site.id}_$oldRoomId";
    final newId = "${site.id}_$newRoomId";
    History? existing;
    History? duplicate;
    for (final item in _list) {
      if (item.id == oldId) {
        existing = item;
      } else if (item.id == newId) {
        duplicate = item;
      }
    }
    if (existing == null) {
      return;
    }

    // 新旧房间号同时存在时只删除旧记录，避免在列表中产生两个相同 id。
    // 当前这次进入直播间随后会由 record() 用最新资料更新时间。
    _list.removeWhere((item) => item.id == oldId);
    if (duplicate != null) {
      notifyListeners();
      await DBService.instance.deleteHistory(oldId);
      return;
    }

    existing
      ..id = newId
      ..roomId = newRoomId
      ..userName = userName
      ..face = face
      ..cover = cover.isNotEmpty ? cover : existing.cover
      ..updateTime = DateTime.now();
    _list.insert(0, existing);
    notifyListeners();
    await DBService.instance.deleteHistory(oldId);
    await DBService.instance.addOrUpdateHistory(existing);
  }

  Future<void> clear() async {
    _list.clear();
    _loaded = true;
    notifyListeners();

    await DBService.instance.clearHistory();
  }

  void _ensureLoaded() {
    if (_loaded) {
      return;
    }
    _list.addAll(DBService.instance.getHistories());
    _loaded = true;
    _trimOverflow();
  }

  void _trimOverflow() {
    while (_list.length > maxItems) {
      final removed = _list.removeLast();
      unawaited(DBService.instance.deleteHistory(removed.id));
    }
  }
}
