import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_core/simple_live_core.dart';

class DouyinAccountService extends ChangeNotifier {
  DouyinAccountService();

  static final DouyinAccountService instance = DouyinAccountService();

  static const String cookieKey = "DouyinCookie";

  Box? _box;
  String cookie = "";

  bool get hasCookie => cookie.isNotEmpty;

  Future<void> init(Box box) async {
    _box = box;
    final value = box.get(cookieKey);
    cookie = value is String ? value : "";
    _applyToSite();
    notifyListeners();
  }

  Future<void> setCookie(String value) async {
    cookie = value.trim();
    await _box?.put(cookieKey, cookie);
    _applyToSite();
    notifyListeners();
  }

  Future<void> clearCookie() async {
    cookie = "";
    await _box?.delete(cookieKey);
    _applyToSite();
    notifyListeners();
  }

  void _applyToSite() {
    final site = Sites.allSites[Constant.kDouyin]?.liveSite;
    if (site is DouyinSite) {
      site.cookie = cookie;
    }
  }
}
