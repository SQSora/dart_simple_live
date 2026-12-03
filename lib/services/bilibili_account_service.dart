import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/services/bilibili_account_api.dart';
import 'package:simple_live_app/services/bilibili_web_cookie_store.dart';
import 'package:simple_live_core/simple_live_core.dart';

class BilibiliAccountService extends ChangeNotifier {
  BilibiliAccountService({BilibiliAccountApi? api})
    : _api = api ?? BilibiliHttpAccountApi();

  static final BilibiliAccountService instance = BilibiliAccountService();

  static const String cookieKey = "BilibiliCookie";
  static const String userNameKey = "BilibiliUserName";
  static const String userIdKey = "BilibiliUserId";
  static const String loginTipKey = "BilibiliLoginTip";

  final BilibiliAccountApi _api;
  Box? _box;

  String cookie = "";
  String userName = "";
  int uid = 0;
  bool logined = false;
  bool loginTipEnabled = true;
  bool refreshing = false;
  bool _refreshQueued = false;
  String? lastError;

  Future<void> init(Box box, {bool refresh = true}) async {
    _box = box;
    cookie = _readString(cookieKey);
    userName = _readString(userNameKey);
    uid = _readInt(userIdKey);
    final tip = box.get(loginTipKey);
    loginTipEnabled = tip is bool ? tip : true;
    logined = cookie.isNotEmpty;
    refreshing = false;
    _refreshQueued = false;
    lastError = null;
    _applyToSite();
    notifyListeners();
    if (refresh && logined) {
      unawaited(refreshUserInfo());
    }
  }

  Future<void> setCookie(String value) async {
    final normalized = _normalizeCookie(value);
    cookie = normalized;
    uid = 0;
    userName = "";
    logined = normalized.isNotEmpty;
    lastError = null;
    await _box?.put(cookieKey, normalized);
    await _box?.delete(userIdKey);
    await _box?.delete(userNameKey);
    _applyToSite();
    notifyListeners();
  }

  Future<void> refreshUserInfo({BilibiliAccountApi? api}) async {
    if (cookie.isEmpty) {
      return;
    }
    if (refreshing) {
      _refreshQueued = true;
      return;
    }
    final currentCookie = cookie;
    refreshing = true;
    lastError = null;
    notifyListeners();
    try {
      final info = await (api ?? _api).fetchUserInfo(currentCookie);
      if (cookie != currentCookie) {
        return;
      }
      await applyUserInfo(info);
    } on BilibiliAccountException catch (e) {
      if (cookie != currentCookie) {
        return;
      }
      lastError = e.message;
      if (e.authFailed) {
        await logout(clearWebCookies: false);
        lastError = e.message;
      }
    } catch (e) {
      if (cookie != currentCookie) {
        return;
      }
      lastError = e.toString();
    } finally {
      refreshing = false;
      final shouldRefresh = _refreshQueued;
      _refreshQueued = false;
      notifyListeners();
      if (shouldRefresh && cookie.isNotEmpty) {
        unawaited(refreshUserInfo(api: api));
      }
    }
  }

  Future<void> applyUserInfo(BilibiliAccountInfo info) async {
    uid = info.uid;
    userName = info.name;
    logined = cookie.isNotEmpty;
    lastError = null;
    await _box?.put(userIdKey, uid);
    await _box?.put(userNameKey, userName);
    _applyToSite();
    notifyListeners();
  }

  Future<void> logout({bool clearWebCookies = true}) async {
    cookie = "";
    uid = 0;
    userName = "";
    logined = false;
    _refreshQueued = false;
    lastError = null;
    await _box?.delete(cookieKey);
    await _box?.delete(userIdKey);
    await _box?.delete(userNameKey);
    _applyToSite();
    notifyListeners();
    if (clearWebCookies) {
      await BilibiliWebCookieStore.clear();
    }
  }

  Future<void> setLoginTipEnabled(bool value) async {
    loginTipEnabled = value;
    await _box?.put(loginTipKey, value);
    notifyListeners();
  }

  void _applyToSite() {
    final site = Sites.allSites[Constant.kBiliBili]?.liveSite;
    if (site is BiliBiliSite) {
      site.cookie = cookie;
      site.userId = uid;
    }
  }

  String _readString(String key) {
    final value = _box?.get(key);
    return value is String ? value : "";
  }

  int _readInt(String key) {
    final value = _box?.get(key);
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? "") ?? 0;
  }

  String _normalizeCookie(String value) {
    var result = value.trim();
    if (result.toLowerCase().startsWith("cookie:")) {
      result = result.substring(7).trim();
    }
    return result;
  }
}
