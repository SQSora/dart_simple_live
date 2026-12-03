import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/app/home_tabs.dart';
import 'package:simple_live_app/app/sites.dart';

/// 主页底栏和平台顺序的持久化配置。
class HomeSettingsStore extends ChangeNotifier {
  HomeSettingsStore._();

  static final HomeSettingsStore instance = HomeSettingsStore._();

  static const String tabOrderKey = "HomeTabOrder";
  static const String platformOrderKey = "PlatformOrder";

  Box? _box;
  List<HomeTab> _tabOrder = List.of(HomeTab.values);
  List<String> _platformOrder = Sites.allSites.keys.toList();

  List<HomeTab> get tabOrder => List.unmodifiable(_tabOrder);
  List<String> get platformOrder => List.unmodifiable(_platformOrder);

  Future<void> init(Box box) async {
    _box = box;
    _tabOrder = _normalizeTabs(_readStringList(tabOrderKey));
    _platformOrder = _normalizePlatforms(_readStringList(platformOrderKey));
    notifyListeners();
  }

  List<String> _readStringList(String key) {
    final value = _box?.get(key);
    if (value is List) {
      return value.map((item) => item.toString()).toList();
    }
    return [];
  }

  List<HomeTab> _normalizeTabs(List<String> names) {
    final result = <HomeTab>[];
    for (final name in names) {
      final tab = HomeTab.fromName(name);
      if (tab != null && !result.contains(tab)) {
        result.add(tab);
      }
    }
    for (final tab in HomeTab.values) {
      if (!result.contains(tab)) {
        result.add(tab);
      }
    }
    return result;
  }

  List<String> _normalizePlatforms(List<String> ids) {
    final result = <String>[];
    for (final id in ids) {
      if (Sites.allSites.containsKey(id) && !result.contains(id)) {
        result.add(id);
      }
    }
    for (final id in Sites.allSites.keys) {
      if (!result.contains(id)) {
        result.add(id);
      }
    }
    return result;
  }

  void reorderTabs(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _tabOrder.length) {
      return;
    }
    newIndex = newIndex.clamp(0, _tabOrder.length - 1);
    if (newIndex == oldIndex) {
      return;
    }
    final tab = _tabOrder.removeAt(oldIndex);
    _tabOrder.insert(newIndex, tab);
    _box?.put(tabOrderKey, _tabOrder.map((tab) => tab.name).toList());
    notifyListeners();
  }

  void reorderPlatforms(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _platformOrder.length) {
      return;
    }
    newIndex = newIndex.clamp(0, _platformOrder.length - 1);
    if (newIndex == oldIndex) {
      return;
    }
    final id = _platformOrder.removeAt(oldIndex);
    _platformOrder.insert(newIndex, id);
    _box?.put(platformOrderKey, _platformOrder);
    notifyListeners();
  }

  Future<void> reset() async {
    _tabOrder = List.of(HomeTab.values);
    _platformOrder = Sites.allSites.keys.toList();
    await _box?.delete(tabOrderKey);
    await _box?.delete(platformOrderKey);
    notifyListeners();
  }
}
