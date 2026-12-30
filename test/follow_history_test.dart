import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/follow_status.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/follow/follow_page.dart';
import 'package:simple_live_app/modules/follow/follow_filter_bar.dart';
import 'package:simple_live_app/modules/mine/history/history_page.dart';
import 'package:simple_live_app/modules/mine/mine_page.dart';
import 'package:simple_live_app/modules/mine/settings/follow_settings_page.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/widgets/follow_user_card.dart';
import 'package:simple_live_app/widgets/frosted_bar.dart';
import 'package:simple_live_app/widgets/history_card.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

class FakeStatusSite extends BiliBiliSite {
  FakeStatusSite({required this.status, required this.detail});

  final LiveRoomStatus status;
  final LiveRoomDetail detail;
  int statusCalls = 0;
  int detailCalls = 0;

  @override
  Future<LiveRoomStatus> getLiveStatus({required String roomId}) async {
    statusCalls += 1;
    return status;
  }

  @override
  Future<LiveRoomDetail> getRoomDetail({required String roomId}) async {
    detailCalls += 1;
    return detail;
  }
}

void main() {
  final site = Sites.allSites[Constant.kBiliBili]!;
  final room = LiveRoomItem(
    roomId: "room_1",
    title: "测试直播间",
    cover: "",
    userName: "测试主播",
  );

  setUpAll(() async {
    await initTestHive();
  });

  setUp(() async {
    await clearTestData();
  });

  tearDownAll(() async {
    await closeTestHive();
  });

  test("follow, watch count and unfollow persist", () async {
    final id = "${site.id}_${room.roomId}";

    await FollowService.instance.follow(site: site, room: room);

    expect(FollowService.instance.isFollowed(site.id, room.roomId), isTrue);
    expect(DBService.instance.followBox.length, 1);
    expect(FollowService.instance.list.single.userName, "测试主播");

    await FollowService.instance.incrementWatchCount(id);
    expect(FollowService.instance.list.single.watchCount, 1);
    expect(FollowService.instance.recordWatchCount, isTrue);

    await FollowService.instance.setRecordWatchCount(false);
    await DBService.instance.settingsBox.flush();
    await FollowService.instance.incrementWatchCount(id);
    expect(FollowService.instance.list.single.watchCount, 1);

    FollowService.instance.load();
    expect(FollowService.instance.recordWatchCount, isFalse);
    expect(
      DBService.instance.settingsBox.get(FollowService.recordWatchCountKey),
      isFalse,
    );

    await FollowService.instance.setRecordWatchCount(true);
    await FollowService.instance.incrementWatchCount(id);
    expect(FollowService.instance.list.single.watchCount, 2);

    await FollowService.instance.unfollow(id);
    expect(FollowService.instance.list, isEmpty);
    expect(DBService.instance.followBox.isEmpty, isTrue);
  });

  test(
    "follow stores live status and unfollow removes tag membership",
    () async {
      final id = "${site.id}_${room.roomId}";
      await FollowService.instance.follow(
        site: site,
        room: room,
        liveStatus: 2,
        liveStartTime: "1700000000",
      );
      final followed = FollowService.instance.list.single;
      expect(followed.liveStatus, 2);
      expect(followed.liveStartTime, "1700000000");

      final tag = await DBService.instance.addFollowTag("游戏");
      tag.userId.add(id);
      await DBService.instance.updateFollowTag(tag);

      await FollowService.instance.unfollow(id);
      expect(
        DBService.instance.getFollowTag("游戏")!.userId,
        isNot(contains(id)),
      );
    },
  );

  test("follow supports multiple tags and syncs legacy field", () async {
    final id = "${site.id}_${room.roomId}";
    await FollowService.instance.follow(site: site, room: room);
    final item = FollowService.instance.list.single;
    expect(item.tag, isEmpty);

    final gameTag = await FollowService.instance.createTag("游戏");
    final musicTag = await FollowService.instance.createTag("音乐");
    expect(gameTag, isNotNull);
    expect(musicTag, isNotNull);

    await FollowService.instance.addTagToFollow(item, gameTag!);
    await FollowService.instance.addTagToFollow(item, musicTag!);
    expect(FollowService.instance.tagNamesOf(id), {"游戏", "音乐"});
    expect(item.tag, "游戏");
    expect(DBService.instance.getFollowTag("游戏")!.userId, contains(id));

    await FollowService.instance.toggleTagForFollow(item, gameTag);
    expect(FollowService.instance.tagNamesOf(id), {"音乐"});
    expect(item.tag, "音乐");

    await FollowService.instance.deleteTag(musicTag);
    expect(FollowService.instance.tagNamesOf(id), isEmpty);
    expect(item.tag, isEmpty);
  });

  test("renaming a tag updates its members and legacy field", () async {
    final id = "${site.id}_${room.roomId}";
    await FollowService.instance.follow(site: site, room: room);
    final item = FollowService.instance.list.single;
    final tag = await FollowService.instance.createTag("游戏");
    await FollowService.instance.addTagToFollow(item, tag!);
    expect(item.tag, "游戏");

    final renamed = await FollowService.instance.renameTag(tag, "娱乐");
    expect(renamed, isTrue);
    expect(FollowService.instance.tagNamesOf(id), {"娱乐"});
    expect(item.tag, "娱乐");
    expect(DBService.instance.getFollowTag("娱乐"), isNotNull);
    expect(DBService.instance.getFollowTag("游戏"), isNull);
  });

  test("rapid tag creation keeps distinct ids", () async {
    for (var index = 0; index < 12; index++) {
      await DBService.instance.addFollowTag("标签$index");
    }
    expect(DBService.instance.tagBox.length, 12);
    expect(DBService.instance.tagBox.keys.toSet().length, 12);
  });

  test("tag name validation rejects builtin and duplicate names", () async {
    expect(FollowService.instance.validateTagName(""), "请输入标签名");
    expect(FollowService.instance.validateTagName("全部"), isNotNull);
    expect(FollowService.instance.validateTagName("轮播"), isNotNull);

    await FollowService.instance.createTag("游戏");
    expect(FollowService.instance.validateTagName("游戏"), "标签已存在");
    expect(FollowService.instance.validateTagName(" 游戏 "), "标签已存在");
  });

  test("show replay setting persists and defaults to true", () async {
    expect(FollowService.instance.showReplay, isTrue);
    await FollowService.instance.setShowReplay(false);
    expect(
      DBService.instance.settingsBox.get(FollowService.showReplayKey),
      isFalse,
    );

    FollowService.instance.load();
    expect(FollowService.instance.showReplay, isFalse);

    await FollowService.instance.setShowReplay(true);
    expect(FollowService.instance.showReplay, isTrue);
  });

  test("follow and history keep the room cover", () async {
    final roomWithAssets = LiveRoomItem(
      roomId: "assets_room",
      title: "封面直播间",
      cover: "cover.jpg",
      userName: "封面主播",
      userAvatar: "avatar.jpg",
      online: 12345,
    );

    await FollowService.instance.follow(
      site: site,
      room: roomWithAssets,
      face: "avatar.jpg",
    );
    final followed = FollowService.instance.list.single;
    expect(followed.face, "avatar.jpg");
    expect(followed.cover, "cover.jpg");
    expect(followed.roomTitle, "封面直播间");
    expect(followed.online, 12345);

    await HistoryService.instance.record(
      site: site,
      room: roomWithAssets,
      face: "avatar.jpg",
    );
    HistoryService.instance.reload();
    final history = HistoryService.instance.list.single;
    expect(history.face, "avatar.jpg");
    expect(history.cover, "cover.jpg");
  });

  test(
    "status refresh backfills cover and avatar for imported follow",
    () async {
      final fakeSite = FakeStatusSite(
        status: LiveRoomStatus.offline,
        detail: LiveRoomDetail(
          roomId: "backfill",
          title: "直播间",
          cover: "https://example.com/cover.jpg",
          userName: "新名字",
          userAvatar: "https://example.com/avatar.jpg",
          online: 0,
          status: false,
          url: "https://live.bilibili.com/backfill",
        ),
      );
      Sites.allSites["fakeBackfill"] = Site(
        id: "fakeBackfill",
        name: "测试站",
        liveSite: fakeSite,
      );
      addTearDown(() => Sites.allSites.remove("fakeBackfill"));

      await DBService.instance.addFollow(
        FollowUser(
          id: "fakeBackfill_backfill",
          roomId: "backfill",
          siteId: "fakeBackfill",
          userName: "旧名字",
          face: "avatar-old.jpg",
          addTime: DateTime(2026, 1, 1),
        ),
      );
      FollowService.instance.load();

      await FollowService.instance.refreshStatuses();
      await FollowService.instance.refreshStatuses();

      final item = DBService.instance.followBox.get("fakeBackfill_backfill")!;
      expect(fakeSite.statusCalls, 2);
      expect(fakeSite.detailCalls, 1);
      expect(item.cover, "https://example.com/cover.jpg");
      expect(item.face, "https://example.com/avatar.jpg");
      expect(item.userName, "新名字");
      expect(item.roomTitle, "直播间");
      expect(item.liveStatus, 1);
    },
  );

  test("status concurrency scales with CPU and is bounded", () {
    expect(FollowService.statusConcurrencyForProcessors(1), 4);
    expect(FollowService.statusConcurrencyForProcessors(4), 10);
    expect(FollowService.statusConcurrencyForProcessors(8), 20);
    expect(FollowService.statusConcurrencyForProcessors(32), 20);
  });

  test("follow status text shows live duration", () {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final user = FollowUser(
      id: "${site.id}_status",
      roomId: "status",
      siteId: site.id,
      userName: "状态主播",
      face: "",
      addTime: DateTime(2026, 1, 1),
    );
    user
      ..liveStatus = 2
      ..liveStartTime = "${now - 3660}";
    expect(followStatusText(user), "1小时1分钟");

    user.liveStatus = 1;
    expect(followStatusText(user), "未开播");

    user.liveStatus = 3;
    expect(followStatusText(user), "轮播");

    user.liveStatus = 0;
    expect(followStatusText(user), "读取中");

    user.liveStatus = -1;
    expect(followStatusText(user), "刷新失败");
  });

  testWidgets("follow card shows duration, popularity and right status", (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final user =
        FollowUser(
            id: "${site.id}_card",
            roomId: "card",
            siteId: site.id,
            userName: "卡片主播",
            face: "",
            roomTitle: "测试直播标题",
            online: 12000,
            addTime: DateTime(2026, 1, 1),
          )
          ..liveStatus = 2
          ..liveStartTime = "${now - 65}";

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              height: 172,
              child: FollowUserCard(item: user),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text("1分钟"), findsOneWidget);
    expect(find.text("1.2万"), findsOneWidget);
    expect(find.text("测试直播标题"), findsOneWidget);
    expect(find.text("卡片主播"), findsOneWidget);
    expect(find.text(site.shortName), findsOneWidget);
    expect(find.byKey(const Key("room_card_platform")), findsOneWidget);

    final cardRect = tester.getRect(find.byType(FollowUserCard));
    final statusRect = tester.getRect(
      find.byKey(const Key("room_card_status")),
    );
    expect(cardRect.right - statusRect.right, lessThanOrEqualTo(16));
  });

  test("sort modes and follow settings persist", () async {
    await DBService.instance.addFollow(
      FollowUser(
        id: "${site.id}_older",
        roomId: "older",
        siteId: site.id,
        userName: "较早关注",
        face: "",
        addTime: DateTime(2026, 1, 1),
        watchCount: 2,
      ),
    );
    await DBService.instance.addFollow(
      FollowUser(
        id: "${site.id}_newer",
        roomId: "newer",
        siteId: site.id,
        userName: "较晚关注",
        face: "",
        addTime: DateTime(2026, 2, 1),
        watchCount: 0,
      ),
    );
    FollowService.instance.load();

    // 默认按观看次数排序。
    expect(FollowService.instance.sortMode, FollowSortMode.watchCount);
    expect(FollowService.instance.list.first.userName, "较早关注");

    await FollowService.instance.setSortMode(FollowSortMode.followTime);
    expect(FollowService.instance.list.first.userName, "较晚关注");
    expect(
      DBService.instance.settingsBox.get(FollowService.sortModeKey),
      FollowSortMode.followTime.index,
    );

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final older = FollowService.instance.list.firstWhere(
      (item) => item.userName == "较早关注",
    );
    final newer = FollowService.instance.list.firstWhere(
      (item) => item.userName == "较晚关注",
    );
    older
      ..liveStatus = 2
      ..liveStartTime = "${now - 100}";
    newer
      ..liveStatus = 2
      ..liveStartTime = "${now - 10}";
    await FollowService.instance.setSortMode(FollowSortMode.liveStartTime);
    expect(FollowService.instance.list.first.userName, "较晚关注");

    await FollowService.instance.setStatusConcurrency(7);
    expect(FollowService.instance.statusConcurrencySetting, 7);
    expect(FollowService.instance.autoStatusConcurrency, isFalse);
    expect(
      DBService.instance.settingsBox.get(FollowService.statusConcurrencyKey),
      7,
    );

    await FollowService.instance.setStatusConcurrency(0);
    expect(FollowService.instance.autoStatusConcurrency, isTrue);
  });

  testWidgets("follow settings page shows concurrency and sort modes", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const FollowSettingsPage()));
    await tester.pump();

    expect(find.text("自动并发"), findsOneWidget);
    expect(find.text("显示轮播直播间"), findsOneWidget);
    expect(find.text("记录观看次数"), findsOneWidget);
    expect(find.text("排序方式"), findsOneWidget);
    expect(find.text("观看次数"), findsOneWidget);
    expect(find.text("关注时间"), findsOneWidget);
    expect(find.text("开播时间"), findsOneWidget);
    expect(find.text("直播中、轮播、未开播仍按状态优先分组，再按所选方式排序。"), findsOneWidget);
  });

  test("history upserts by site and room", () async {
    await HistoryService.instance.record(site: site, room: room);
    await HistoryService.instance.record(
      site: site,
      room: LiveRoomItem(
        roomId: room.roomId,
        title: "新标题",
        cover: "",
        userName: "新名字",
      ),
    );

    expect(HistoryService.instance.list.length, 1);
    expect(HistoryService.instance.list.single.userName, "新名字");

    await HistoryService.instance.remove("${site.id}_${room.roomId}");
    expect(HistoryService.instance.list, isEmpty);

    await HistoryService.instance.record(site: site, room: room);
    await HistoryService.instance.clear();
    expect(HistoryService.instance.list, isEmpty);
  });

  test(
    "history migration removes the old record when stable id exists",
    () async {
      final newId = "${site.id}_stable_room";
      final oldId = "${site.id}_temporary_room";
      await HistoryService.instance.record(
        site: site,
        room: LiveRoomItem(
          roomId: "stable_room",
          title: "稳定房间",
          cover: "",
          userName: "主播",
        ),
      );
      await HistoryService.instance.record(
        site: site,
        room: LiveRoomItem(
          roomId: "temporary_room",
          title: "临时房间",
          cover: "",
          userName: "主播",
        ),
      );
      expect(HistoryService.instance.list.map((item) => item.id), [
        oldId,
        newId,
      ]);

      await HistoryService.instance.migrateRoomId(
        site: site,
        oldRoomId: "temporary_room",
        newRoomId: "stable_room",
        userName: "主播",
        face: "",
      );

      expect(HistoryService.instance.list.map((item) => item.id), [newId]);
      expect(DBService.instance.historyBox.length, 1);
      expect(DBService.instance.getHistory(oldId), isNull);
    },
  );

  test(
    "follow migration merges the old record into an existing stable id",
    () async {
      final oldId = "${site.id}_temporary_follow";
      final newId = "${site.id}_stable_follow";
      await DBService.instance.addFollow(
        FollowUser(
          id: oldId,
          roomId: "temporary_follow",
          siteId: site.id,
          userName: "旧主播",
          face: "",
          addTime: DateTime(2026, 1, 1),
          watchCount: 8,
        ),
      );
      await DBService.instance.addFollow(
        FollowUser(
          id: newId,
          roomId: "stable_follow",
          siteId: site.id,
          userName: "新主播",
          face: "",
          addTime: DateTime(2026, 2, 1),
          watchCount: 2,
        ),
      );
      final tag = await DBService.instance.addFollowTag("测试");
      tag.userId.add(oldId);
      await DBService.instance.updateFollowTag(tag);
      FollowService.instance.load();

      await FollowService.instance.migrateRoomId(
        site: site,
        oldRoomId: "temporary_follow",
        newRoomId: "stable_follow",
        userName: "新主播",
        face: "",
      );

      expect(FollowService.instance.list.map((item) => item.id), [newId]);
      final record = DBService.instance.followBox.get(newId)!;
      expect(record.watchCount, 8);
      expect(record.addTime, DateTime(2026, 1, 1));
      expect(DBService.instance.followBox.get(oldId), isNull);
      expect(DBService.instance.getFollowTag("测试")!.userId, contains(newId));
      expect(
        DBService.instance.getFollowTag("测试")!.userId,
        isNot(contains(oldId)),
      );
    },
  );

  testWidgets("follow page uses a frosted app bar", (tester) async {
    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.backgroundColor, Colors.transparent);
    expect(find.byType(FrostedBar), findsOneWidget);
    expect(find.byType(BackdropFilter), findsWidgets);
  });

  testWidgets("follow page lets cards scroll behind the app bar", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DBService.instance.addFollow(
        FollowUser(
          id: "${site.id}_blur",
          roomId: "blur",
          siteId: site.id,
          userName: "模糊主播",
          face: "",
          addTime: DateTime(2026, 1, 1),
        ),
      );
      FollowService.instance.load();
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.extendBodyBehindAppBar, isTrue);
    expect(find.byType(BackdropFilter), findsWidgets);

    final appBarBottom = tester.getBottomLeft(find.byType(AppBar)).dy;
    final filterBarTop = tester.getTopLeft(find.byType(FollowFilterBar)).dy;
    final filterBarBottom = tester
        .getBottomLeft(find.byType(FollowFilterBar))
        .dy;
    final cardTop = tester.getTopLeft(find.byType(FollowUserCard)).dy;
    expect(filterBarTop, closeTo(appBarBottom, 0.5));
    expect(cardTop, greaterThan(filterBarBottom));
  });

  testWidgets("follow page shows empty state", (tester) async {
    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    expect(find.text("还没有关注的主播"), findsOneWidget);
  });

  testWidgets("follow page shows users and watch count when sorting", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DBService.instance.addFollow(
        FollowUser(
          id: "${site.id}_older",
          roomId: "older",
          siteId: site.id,
          userName: "较早关注",
          face: "",
          addTime: DateTime(2026, 1, 1),
          watchCount: 4,
        ),
      );
      await DBService.instance.addFollowTag("游戏");
      FollowService.instance.load();
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    expect(find.text("较早关注"), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(FollowUserCard), findsOneWidget);
    expect(find.byIcon(Icons.person_remove_outlined), findsNothing);
    expect(
      tester.getSize(find.byType(FollowUserCard)).width,
      lessThanOrEqualTo(240),
    );
    expect(find.textContaining("已看 4 次"), findsNothing);

    await tester.runAsync(() async {
      await FollowService.instance.setSortMode(FollowSortMode.watchCount);
    });
    await tester.pump();

    expect(find.textContaining("已看 4 次"), findsNothing);

    await tester.longPress(find.byType(FollowUserCard));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key("follow_watch_count")), findsOneWidget);
    expect(find.text("已看次数"), findsOneWidget);
    expect(find.text("4 次"), findsOneWidget);
    expect(find.text("可多选"), findsOneWidget);
    expect(find.byKey(const Key("follow_action_tag_游戏")), findsOneWidget);
    expect(find.text("完成"), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
  });

  testWidgets("follow card action panel unfollows only after confirmation", (
    tester,
  ) async {
    final id = "${site.id}_unfollow_action";
    await tester.runAsync(() async {
      await DBService.instance.addFollow(
        FollowUser(
          id: id,
          roomId: "unfollow_action",
          siteId: site.id,
          userName: "取消关注主播",
          face: "",
          addTime: DateTime(2026, 1, 1),
          watchCount: 3,
        ),
      );
      FollowService.instance.load();
      final tag = await FollowService.instance.createTag("游戏");
      await FollowService.instance.addTagToFollow(
        FollowService.instance.list.single,
        tag!,
      );
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    await tester.longPress(find.byType(FollowUserCard));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key("follow_action_unfollow")), findsOneWidget);
    expect(find.byKey(const Key("follow_unfollow_confirm")), findsNothing);

    await tester.tap(find.byKey(const Key("follow_action_unfollow")));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining("已看次数和标签归属"), findsOneWidget);

    await tester.tap(find.text("取消"));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(FollowUserCard), findsOneWidget);
    expect(FollowService.instance.list, hasLength(1));

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key("follow_action_unfollow")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key("follow_unfollow_confirm")));
      for (var i = 0; i < 200 && FollowService.instance.list.isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await DBService.instance.flush();
    });
    await tester.pumpAndSettle();

    expect(FollowService.instance.list, isEmpty);
    expect(DBService.instance.followBox.isEmpty, isTrue);
    expect(DBService.instance.getFollowTag("游戏")!.userId, isNot(contains(id)));
    expect(find.byType(FollowUserCard), findsNothing);
    expect(find.text("还没有关注的主播"), findsOneWidget);
  });

  testWidgets("follow page uses the room grid layout", (tester) async {
    await tester.runAsync(() async {
      for (final suffix in ["a", "b"]) {
        await DBService.instance.addFollow(
          FollowUser(
            id: "${site.id}_grid_$suffix",
            roomId: "grid_$suffix",
            siteId: site.id,
            userName: "主播$suffix",
            face: "",
            addTime: DateTime(2026, 1, 1),
          ),
        );
      }
      FollowService.instance.load();
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(FollowUserCard), findsNWidgets(2));

    final cardSize = tester.getSize(find.byType(FollowUserCard).first);
    expect(cardSize.width, lessThanOrEqualTo(240));
    expect(cardSize.height, lessThanOrEqualTo(172));

    final firstTop = tester.getTopLeft(find.text("主播a")).dy;
    final secondTop = tester.getTopLeft(find.text("主播b")).dy;
    expect(secondTop, firstTop);
  });

  testWidgets("follow filter bar orders filters and hides replay", (
    tester,
  ) async {
    await tester.runAsync(() async {
      final rooms = {"直播房间": 2, "轮播房间": 3, "未开播房间": 1, "标签房间": 2};
      var index = 0;
      for (final title in rooms.keys) {
        await DBService.instance.addFollow(
          FollowUser(
            id: "${site.id}_filter_$index",
            roomId: "filter_$index",
            siteId: site.id,
            userName: "主播$index",
            face: "",
            roomTitle: title,
            addTime: DateTime(2026, 1, 1),
          ),
        );
        index += 1;
      }
      FollowService.instance.load();
      final tag = await FollowService.instance.createTag("游戏");
      final tagged = FollowService.instance.list.firstWhere(
        (item) => item.roomTitle == "标签房间",
      );
      await FollowService.instance.addTagToFollow(tagged, tag!);
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    for (final filter in ["全部", "直播中", "轮播", "未开播", "游戏"]) {
      expect(find.byKey(Key("follow_filter_$filter")), findsOneWidget);
    }
    final positions = [
      for (final filter in ["全部", "直播中", "轮播", "未开播", "游戏"])
        tester.getCenter(find.byKey(Key("follow_filter_$filter"))).dx,
    ];
    for (var i = 1; i < positions.length; i++) {
      expect(positions[i], greaterThan(positions[i - 1]));
    }

    await tester.runAsync(() async {
      for (final entry in {
        "直播房间": 2,
        "轮播房间": 3,
        "未开播房间": 1,
        "标签房间": 2,
      }.entries) {
        final item = FollowService.instance.list.firstWhere(
          (item) => item.roomTitle == entry.key,
        );
        FollowService.instance.updateLiveStatus(
          id: item.id,
          liveStatus: entry.value,
        );
      }
    });
    await tester.pump();

    expect(find.text("直播房间"), findsOneWidget);
    expect(find.text("轮播房间"), findsOneWidget);
    expect(find.text("未开播房间"), findsOneWidget);
    expect(find.text("标签房间"), findsOneWidget);

    await tester.tap(find.byKey(const Key("follow_filter_直播中")));
    await tester.pump();
    expect(find.text("直播房间"), findsOneWidget);
    expect(find.text("标签房间"), findsOneWidget);
    expect(find.text("轮播房间"), findsNothing);
    expect(find.text("未开播房间"), findsNothing);

    await tester.tap(find.byKey(const Key("follow_filter_游戏")));
    await tester.pump();
    expect(find.text("标签房间"), findsOneWidget);
    expect(find.text("直播房间"), findsNothing);

    await tester.tap(find.byKey(const Key("follow_filter_全部")));
    await tester.pump();
    await tester.tap(find.byKey(const Key("follow_filter_轮播")));
    await tester.pump();
    expect(find.text("轮播房间"), findsOneWidget);
    expect(find.text("直播房间"), findsNothing);

    await tester.runAsync(() async {
      await FollowService.instance.setShowReplay(false);
    });
    await tester.pumpAndSettle();

    expect(find.byKey(const Key("follow_filter_轮播")), findsNothing);
    expect(find.text("轮播房间"), findsNothing);
    expect(find.text("直播房间"), findsOneWidget);
    expect(find.text("未开播房间"), findsOneWidget);
  });

  testWidgets("follow filter toggle stays aligned with filter chips", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DBService.instance.addFollow(
        FollowUser(
          id: "${site.id}_align",
          roomId: "align",
          siteId: site.id,
          userName: "对齐主播",
          face: "",
          addTime: DateTime(2026, 1, 1),
        ),
      );
      FollowService.instance.load();
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    double centerDelta() {
      final chip = tester.getCenter(find.byKey(const Key("follow_filter_全部")));
      final toggle = tester.getCenter(
        find.byKey(const Key("follow_filter_toggle")),
      );
      return (chip.dy - toggle.dy).abs();
    }

    expect(centerDelta(), lessThan(2.5));

    await tester.tap(find.byKey(const Key("follow_filter_toggle")));
    await tester.pumpAndSettle();
    expect(centerDelta(), lessThan(2.5));
  });

  testWidgets("follow tag manager lists custom tags and opens rename dialog", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DBService.instance.addFollow(
        FollowUser(
          id: "${site.id}_manager",
          roomId: "manager",
          siteId: site.id,
          userName: "管理主播",
          face: "",
          addTime: DateTime(2026, 1, 1),
        ),
      );
      FollowService.instance.load();
      await FollowService.instance.createTag("游戏");
    });

    await tester.pumpWidget(testApp(const FollowPage(autoRefresh: false)));
    await tester.pump();

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text("标签管理"));
    await tester.pumpAndSettle();

    expect(find.text("标签管理"), findsOneWidget);
    expect(find.text("0 个主播"), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    expect(find.text("重命名标签"), findsOneWidget);
    expect(find.widgetWithText(TextField, "游戏"), findsOneWidget);

    await tester.tap(find.text("取消"));
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
  });

  testWidgets("history page shows records and clear confirmation", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await HistoryService.instance.record(site: site, room: room);
    });

    await tester.pumpWidget(testApp(const HistoryPage()));
    await tester.pump();

    expect(find.text("测试主播"), findsOneWidget);
    expect(find.text("清空"), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(HistoryCard), findsOneWidget);

    await tester.tap(find.text("清空"));
    await tester.pumpAndSettle();
    expect(find.text("清空观看记录"), findsWidgets);

    await tester.tap(find.text("取消"));
    await tester.pumpAndSettle();

    expect(find.text("测试主播"), findsOneWidget);
  });

  testWidgets("mine page shows entries without subtitles", (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(testApp(const MinePage()));
    await tester.pump();

    expect(find.text("观看记录"), findsOneWidget);
    expect(find.text("账号管理"), findsOneWidget);
    expect(find.text("链接解析"), findsOneWidget);
    expect(find.text("数据管理与同步"), findsOneWidget);
    expect(find.text("定时关闭"), findsOneWidget);
    expect(find.text("弹幕设置"), findsOneWidget);
    expect(find.text("主题设置"), findsOneWidget);
    expect(find.text("关注设置"), findsOneWidget);
    expect(find.text("直播间设置"), findsOneWidget);
    expect(find.text("主页设置"), findsNothing);
    expect(find.text("外观设置"), findsNothing);
    expect(find.text("关注主播"), findsNothing);
    expect(find.textContaining("共 "), findsNothing);
  });
}
