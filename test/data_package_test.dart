import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/home_tabs.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/services/app_config_package.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/data_package_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(() async {
    await initTestHive();
  });

  setUp(() async {
    await clearTestData();
  });

  tearDownAll(() async {
    await closeTestHive();
  });

  test("follow export is compatible and does not include histories", () async {
    final follow = FollowUser(
      id: "bilibili_1",
      roomId: "1",
      siteId: "bilibili",
      userName: "主播",
      face: "face",
      addTime: DateTime(2026, 1, 1),
      tag: "游戏",
    );
    final tag = FollowUserTag(id: "tag_1", tag: "游戏", userId: ["bilibili_1"]);
    final history = History(
      id: "bilibili_1",
      roomId: "1",
      siteId: "bilibili",
      userName: "主播",
      face: "face",
      updateTime: DateTime(2026, 1, 2),
    );
    await DBService.instance.addFollow(follow);
    await DBService.instance.updateFollowTag(tag);
    await DBService.instance.addOrUpdateHistory(history);

    final package = AppDataPackage.fromLocal();
    expect(package.follows.length, 1);
    expect(package.tags.length, 1);
    expect(package.histories.length, 1);

    final exportText = package.encodeFollows();
    expect(jsonDecode(exportText), isA<List>());
    expect(exportText, isNot(contains("histories")));

    final decoded = AppDataPackage.decodeFollows(exportText);
    expect(decoded.single.userName, "主播");

    final result = await AppDataPackage(follows: decoded).apply(overlay: true);
    expect(result.follows, 1);
    expect(result.tags, 1);
    expect(result.histories, 0);
    expect(DBService.instance.followBox.length, 1);
    expect(DBService.instance.tagBox.length, 1);
    expect(DBService.instance.getFollowTag("游戏")!.userId, ["bilibili_1"]);
    expect(DBService.instance.historyBox.length, 1);
  });

  test("legacy export writes 全部 for untagged follow", () {
    final package = AppDataPackage(
      follows: [
        FollowUser(
          id: "bilibili_3",
          roomId: "3",
          siteId: "bilibili",
          userName: "无标签主播",
          face: "face",
          addTime: DateTime(2026, 4, 1),
        ),
      ],
    );
    final data =
        jsonDecode(package.encodeFollows()).single as Map<String, dynamic>;
    expect(data["tag"], "全部");
  });

  test("imports the legacy follow list and rebuilds its tags", () async {
    final legacy = jsonEncode([
      {
        "id": "bilibili_2",
        "roomId": "2",
        "siteId": "bilibili",
        "userName": "旧版主播",
        "face": "face",
        "addTime": DateTime(2026, 3, 1).toString(),
        "tag": "游戏",
        "watchCount": 2,
      },
    ]);

    final package = AppDataPackage(
      follows: AppDataPackage.decodeFollows(legacy),
    );
    expect(package.follows.single.userName, "旧版主播");
    expect(package.tags, isEmpty);
    expect(package.histories, isEmpty);

    final result = await package.apply(overlay: false);
    expect(result.follows, 1);
    expect(result.tags, 1);
    final tag = DBService.instance.getFollowTag("游戏");
    expect(tag, isNotNull);
    expect(tag!.userId, contains("bilibili_2"));
    expect(DBService.instance.getHistory("bilibili_2"), isNull);
  });

  test("merge keeps newer local history", () async {
    final local = History(
      id: "bilibili_1",
      roomId: "1",
      siteId: "bilibili",
      userName: "本地",
      face: "",
      updateTime: DateTime(2026, 2, 1),
    );
    await DBService.instance.addOrUpdateHistory(local);

    final incoming = History(
      id: "bilibili_1",
      roomId: "1",
      siteId: "bilibili",
      userName: "旧数据",
      face: "",
      updateTime: DateTime(2026, 1, 1),
    );
    final result = await AppDataPackage(
      histories: [incoming],
    ).apply(overlay: false);

    expect(result.histories, 0);
    expect(DBService.instance.getHistory("bilibili_1")!.userName, "本地");
  });

  test("complete backup includes and restores config", () async {
    ThemeSettingsStore.instance.setSeedColor(const Color(0xFF123456));
    ThemeSettingsStore.instance.setThemeMode(ThemeMode.dark);
    LiveRoomSettingsStore.instance.setChatBubbleStyle(false);
    HomeSettingsStore.instance.reorderTabs(0, 3);
    await DBService.instance.settingsBox.flush();

    final package = AppDataPackage.fromLocal(
      selection: const DataSelection(histories: false, config: true),
    );
    final text = package.encodeBackup();
    final data = jsonDecode(text) as Map<String, dynamic>;
    expect(data["format"], AppDataPackage.backupFormat);
    expect(data["config"], isA<Map>());

    final decoded = AppDataPackage.decodeBackup(text);
    expect(
      decoded.config[ThemeSettingsStore.themeModeKey],
      ThemeMode.dark.index,
    );
    expect(decoded.config[LiveRoomSettingsStore.chatBubbleStyleKey], isFalse);

    await ThemeSettingsStore.instance.reset();
    await LiveRoomSettingsStore.instance.reset();
    await HomeSettingsStore.instance.reset();
    await AppConfigPackage.apply(decoded.config);

    expect(ThemeSettingsStore.instance.themeMode, ThemeMode.dark);
    expect(ThemeSettingsStore.instance.seedColor, const Color(0xFF123456));
    expect(LiveRoomSettingsStore.instance.chatBubbleStyle, isFalse);
    expect(HomeSettingsStore.instance.tabOrder.first, isNot(HomeTab.follow));
  });

  test("complete backup includes tags", () async {
    await DBService.instance.updateFollowTag(
      FollowUserTag(id: "tag_backup", tag: "游戏", userId: ["bilibili_1"]),
    );

    final package = AppDataPackage.fromLocal(
      selection: const DataSelection(histories: false, config: true),
    );
    final text = package.encodeBackup();
    final data = jsonDecode(text) as Map<String, dynamic>;
    expect(data["tags"], isA<List>());

    final decoded = AppDataPackage.decodeBackup(text);
    expect(decoded.tags.single.tag, "游戏");
    expect(decoded.tags.single.userId, ["bilibili_1"]);
  });

  test("merge combines same-name tags with different ids", () async {
    await DBService.instance.updateFollowTag(
      FollowUserTag(id: "local_tag", tag: "游戏", userId: ["bilibili_1"]),
    );

    final result = await AppDataPackage(
      tags: [
        FollowUserTag(
          id: "remote_tag",
          tag: " 游戏 ",
          userId: ["bilibili_1", "bilibili_2"],
        ),
      ],
    ).apply(overlay: false);

    expect(result.tags, 1);
    expect(DBService.instance.tagBox.length, 1);
    final tag = DBService.instance.getFollowTag("游戏")!;
    expect(tag.id, "local_tag");
    expect(tag.userId, containsAll(["bilibili_1", "bilibili_2"]));
  });

  test("merge keeps different tags when the ids collide", () async {
    await DBService.instance.updateFollowTag(
      FollowUserTag(id: "collision", tag: "音乐", userId: ["bilibili_1"]),
    );

    await AppDataPackage(
      tags: [
        FollowUserTag(id: "collision", tag: "游戏", userId: ["bilibili_2"]),
      ],
    ).apply(overlay: false);

    expect(DBService.instance.tagBox.length, 2);
    expect(DBService.instance.getFollowTag("音乐")!.userId, ["bilibili_1"]);
    expect(DBService.instance.getFollowTag("游戏")!.userId, ["bilibili_2"]);
  });

  test("rejects malformed or unsupported backups", () {
    expect(
      () =>
          AppDataPackage.decodeBackup('{"format":"another_app","follows":[]}'),
      throwsFormatException,
    );
    expect(
      () => AppDataPackage.decodeBackup(
        '{"format":"simple_live_backup","version":99,"follows":[]}',
      ),
      throwsFormatException,
    );
    expect(
      () => AppDataPackage.decodeBackup('{"follows":[{"id":1}]}'),
      throwsFormatException,
    );
  });

  test("complete backup can include account cookies", () async {
    await BilibiliAccountService.instance.init(
      DBService.instance.settingsBox,
      refresh: false,
    );
    await DouyinAccountService.instance.init(DBService.instance.settingsBox);
    await BilibiliAccountService.instance.setCookie("SESSDATA=test");
    await DouyinAccountService.instance.setCookie("douyin-cookie-test");

    final package = AppDataPackage.fromLocal(
      selection: const DataSelection(histories: false, account: true),
    );
    final text = package.encodeBackup();
    final data = jsonDecode(text) as Map<String, dynamic>;
    final account = data["account"] as Map<String, dynamic>;
    expect(account["bilibili"], "SESSDATA=test");
    expect(account["douyin"], "douyin-cookie-test");

    final decoded = AppDataPackage.decodeBackup(text);
    expect(decoded.bilibiliCookie, "SESSDATA=test");
    expect(decoded.douyinCookie, "douyin-cookie-test");
  });
}
