import 'dart:async';
import 'dart:convert';

import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/services/app_config_package.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';

enum DataImportMode { merge, overwrite }

class DataSelection {
  final bool follows;
  final bool tags;
  final bool histories;
  final bool bilibiliAccount;
  final bool config;
  final bool account;

  const DataSelection({
    this.follows = true,
    this.tags = true,
    this.histories = true,
    this.bilibiliAccount = false,
    this.config = false,
    this.account = false,
  });
}

class DataApplyResult {
  final int follows;
  final int tags;
  final int histories;
  final bool bilibiliAccount;
  final bool douyinAccount;
  final bool config;
  final String? configError;

  const DataApplyResult({
    required this.follows,
    required this.tags,
    required this.histories,
    this.bilibiliAccount = false,
    this.douyinAccount = false,
    this.config = false,
    this.configError,
  });
}

/// 关注、标签、观看记录、配置和账号的同步/备份数据包。
/// 文件导出默认兼容原版关注列表数组；包含配置或 Cookie 时使用完整备份格式。
class AppDataPackage {
  static const String backupFormat = "simple_live_backup";
  static const int backupVersion = 1;

  final List<FollowUser> follows;
  final List<FollowUserTag> tags;
  final List<History> histories;
  final String bilibiliCookie;
  final String douyinCookie;
  final Map<String, dynamic> config;

  const AppDataPackage({
    this.follows = const [],
    this.tags = const [],
    this.histories = const [],
    this.bilibiliCookie = "",
    this.douyinCookie = "",
    this.config = const {},
  });

  factory AppDataPackage.fromLocal({
    DataSelection selection = const DataSelection(),
  }) {
    final includeBilibili = selection.bilibiliAccount || selection.account;
    return AppDataPackage(
      follows: selection.follows
          ? DBService.instance.getFollowList()
          : const [],
      tags: selection.tags ? DBService.instance.getFollowTagList() : const [],
      histories: selection.histories
          ? DBService.instance.getHistories()
          : const [],
      bilibiliCookie: includeBilibili
          ? BilibiliAccountService.instance.cookie
          : "",
      douyinCookie: selection.account
          ? DouyinAccountService.instance.cookie
          : "",
      config: selection.config
          ? AppConfigPackage.fromLocal().toJson()
          : const {},
    );
  }

  /// 原版 Simple Live 的导出格式：顶层是关注列表数组。
  /// 原版没有“无标签”的概念，空标签需要写回“全部”。
  String encodeFollows() {
    return json.encode(
      follows.map((item) {
        final data = item.toJson();
        if ((data["tag"] as String?)?.isEmpty ?? true) {
          data["tag"] = "全部";
        }
        return data;
      }).toList(),
    );
  }

  /// 完整备份格式：关注列表 + 可选配置 + 可选登录 Cookie。
  String encodeBackup() {
    final data = <String, dynamic>{
      "format": backupFormat,
      "version": backupVersion,
      "exportedAt": DateTime.now().toIso8601String(),
      "follows": follows.map((item) => item.toJson()).toList(),
    };
    if (tags.isNotEmpty) {
      data["tags"] = tags.map((item) => item.toJson()).toList();
    }
    if (config.isNotEmpty) {
      data["config"] = config;
    }
    if (bilibiliCookie.isNotEmpty || douyinCookie.isNotEmpty) {
      data["account"] = {
        if (bilibiliCookie.isNotEmpty) "bilibili": bilibiliCookie,
        if (douyinCookie.isNotEmpty) "douyin": douyinCookie,
      };
    }
    return json.encode(data);
  }

  static List<FollowUser> decodeFollows(String text) {
    final decoded = json.decode(text);
    if (decoded is! List) {
      throw const FormatException("备份文件格式不正确");
    }
    return _decodeFollowList(decoded);
  }

  /// 同时兼容原版关注数组和新版完整备份对象。
  static AppDataPackage decodeBackup(String text) {
    final decoded = json.decode(text);
    if (decoded is List) {
      return AppDataPackage(follows: _decodeFollowList(decoded));
    }
    if (decoded is! Map) {
      throw const FormatException("备份文件格式不正确");
    }

    final data = Map<String, dynamic>.from(decoded);
    final format = data["format"];
    if (format != null && format != backupFormat) {
      throw const FormatException("备份文件格式不正确");
    }
    final version = data["version"];
    if (version is num && version.toInt() > backupVersion) {
      throw const FormatException("备份文件版本过高，请更新应用");
    }

    final followsValue = data["follows"];
    if (followsValue != null && followsValue is! List) {
      throw const FormatException("备份文件格式不正确");
    }
    final follows = followsValue is List
        ? _decodeFollowList(followsValue)
        : const <FollowUser>[];
    final tagsValue = data["tags"];
    if (tagsValue != null && tagsValue is! List) {
      throw const FormatException("备份文件格式不正确");
    }
    final tags = tagsValue is List
        ? _decodeTagList(tagsValue)
        : const <FollowUserTag>[];
    final configValue = data["config"];
    if (configValue != null && configValue is! Map) {
      throw const FormatException("备份文件格式不正确");
    }
    final config = configValue is Map
        ? Map<String, dynamic>.from(configValue)
        : const <String, dynamic>{};
    final accountValue = data["account"];
    if (accountValue != null && accountValue is! Map) {
      throw const FormatException("备份文件格式不正确");
    }
    final account = accountValue is Map
        ? Map<String, dynamic>.from(accountValue)
        : const <String, dynamic>{};

    return AppDataPackage(
      follows: follows,
      tags: tags,
      config: config,
      bilibiliCookie: account["bilibili"]?.toString().trim() ?? "",
      douyinCookie: account["douyin"]?.toString().trim() ?? "",
    );
  }

  static List<FollowUserTag> _decodeTagList(List<dynamic> list) {
    return list.map((item) {
      if (item is! Map) {
        throw const FormatException("备份文件格式不正确");
      }
      try {
        return FollowUserTag.fromJson(Map<String, dynamic>.from(item));
      } catch (_) {
        throw const FormatException("备份文件格式不正确");
      }
    }).toList();
  }

  static List<FollowUser> _decodeFollowList(List<dynamic> list) {
    return list.map((item) {
      if (item is! Map) {
        throw const FormatException("备份文件格式不正确");
      }
      try {
        return FollowUser.fromJson(Map<String, dynamic>.from(item));
      } catch (_) {
        throw const FormatException("备份文件格式不正确");
      }
    }).toList();
  }

  Future<DataApplyResult> apply({required bool overlay}) async {
    if (overlay) {
      // 只清理本次实际导入的数据，避免关注列表导入误删观看记录。
      if (follows.isNotEmpty) {
        await DBService.instance.followBox.clear();
        await DBService.instance.tagBox.clear();
      } else if (tags.isNotEmpty) {
        await DBService.instance.tagBox.clear();
      }
      if (histories.isNotEmpty) {
        await DBService.instance.historyBox.clear();
      }
    }

    for (final item in follows) {
      await DBService.instance.addFollow(item);
    }
    final tagIds = <String>{};
    for (final item in tags) {
      final merged = await DBService.instance.mergeFollowTag(item);
      tagIds.add(merged.id);
    }
    // 原版备份只保存关注列表，标签关系需要从关注项的 tag 字段重建。
    for (final item in follows) {
      if (item.tag.isEmpty || item.tag == "全部") {
        continue;
      }
      final tag = await DBService.instance.addFollowTag(item.tag);
      if (!tag.userId.contains(item.id)) {
        tag.userId.add(item.id);
        await DBService.instance.updateFollowTag(tag);
      }
      tagIds.add(tag.id);
    }

    var historyCount = 0;
    for (final item in histories) {
      final existing = DBService.instance.getHistory(item.id);
      if (!overlay &&
          existing != null &&
          existing.updateTime.isAfter(item.updateTime)) {
        continue;
      }
      await DBService.instance.addOrUpdateHistory(item);
      historyCount += 1;
    }

    FollowService.instance.load();
    HistoryService.instance.reload();

    var configApplied = false;
    if (config.isNotEmpty) {
      await AppConfigPackage.apply(config);
      configApplied = true;
    }

    var bilibiliApplied = false;
    if (bilibiliCookie.isNotEmpty) {
      await BilibiliAccountService.instance.setCookie(bilibiliCookie);
      unawaited(BilibiliAccountService.instance.refreshUserInfo());
      bilibiliApplied = true;
    }

    var douyinApplied = false;
    if (douyinCookie.isNotEmpty) {
      await DouyinAccountService.instance.setCookie(douyinCookie);
      douyinApplied = true;
    }

    return DataApplyResult(
      follows: follows.length,
      tags: tagIds.length,
      histories: historyCount,
      bilibiliAccount: bilibiliApplied,
      douyinAccount: douyinApplied,
      config: configApplied,
    );
  }
}
