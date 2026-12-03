import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_core/simple_live_core.dart';

/// 本地页面冒烟入口：
/// fvm flutter run -d windows -t tool/smoke_page.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final dir = await Directory.systemTemp.createTemp("simple_live_smoke");
  Hive.init(dir.path);
  await DBService.instance.init();
  await DanmakuSettingsStore.instance.init(DBService.instance.settingsBox);
  await LiveRoomSettingsStore.instance.init(DBService.instance.settingsBox);
  FollowService.instance.load();
  final siteId = const String.fromEnvironment(
    "SITE",
    defaultValue: Constant.kDouyu,
  );
  final roomId = const String.fromEnvironment("ROOM", defaultValue: "9999");
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: FollowService.instance),
        ChangeNotifierProvider.value(value: HistoryService.instance),
        ChangeNotifierProvider.value(value: LiveRoomSettingsStore.instance),
      ],
      child: MaterialApp(
        home: LiveRoomPage(
          site: Sites.allSites[siteId]!,
          room: LiveRoomItem(
            roomId: roomId,
            title: "烟雾测试",
            cover: "",
            userName: "烟雾测试",
          ),
        ),
      ),
    ),
  );
}
