import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/models/db/history.dart';

import 'conventions_support.dart';

/// Hive 适配器的可执行版本。
///
/// 仓库没有 build_runner / hive_ce_generator，`.g.dart` 是手写的：
/// 漏改、序号错位、字段顺序不一致都不会让 `flutter analyze` 失败，
/// 只会在用户升级后悄悄读错字段。这里把"手改要对齐"变成测试。
void main() {
  const models = [
    'lib/models/db/follow_user.dart',
    'lib/models/db/follow_user_tag.dart',
    'lib/models/db/history.dart',
  ];

  group('字段声明与手写适配器一致', () {
    for (final path in models) {
      test(path, () {
        final source = readSource(path);
        final adapterPath = path.replaceAll('.dart', '.g.dart');
        final adapter = readSource(adapterPath);

        final typeId = int.parse(
          RegExp(r'@HiveType\(typeId: (\d+)\)').firstMatch(source)!.group(1)!,
        );
        final adapterTypeId = int.parse(
          RegExp(r'final int typeId = (\d+);').firstMatch(adapter)!.group(1)!,
        );
        expect(
          adapterTypeId,
          typeId,
          reason: '$adapterPath 的 typeId 与 @HiveType 不一致',
        );

        final declared = <int, String>{};
        for (final match in RegExp(
          r'@HiveField\((\d+)(?:,[^)]*)?\)\s*\r?\n\s*[\w<>?, ]+\s+(\w+);',
        ).allMatches(source)) {
          final index = int.parse(match.group(1)!);
          declared[index] = match.group(2)!;
        }
        expect(declared, isNotEmpty, reason: '$path 里没有解析到 @HiveField');

        final written = <int, String>{};
        for (final match in RegExp(
          r'\.\.writeByte\((\d+)\)\s*\r?\n\s*\.\.write\(obj\.(\w+)\)',
        ).allMatches(adapter)) {
          written[int.parse(match.group(1)!)] = match.group(2)!;
        }
        expect(
          written,
          declared,
          reason:
              'write() 的字段与序号必须和 @HiveField 完全对应；'
              '两边只差一个序号就会读错数据。',
        );

        final count = int.parse(
          RegExp(
            r'writer\s*\r?\n\s*\.\.writeByte\((\d+)\)',
          ).firstMatch(adapter)!.group(1)!,
        );
        expect(
          count,
          declared.length,
          reason: 'write() 开头的字段数（$count）与实际字段数（${declared.length}）不一致',
        );

        final readIndices = RegExp(r'fields\[(\d+)\]')
            .allMatches(adapter)
            .map((match) => int.parse(match.group(1)!))
            .toSet();
        expect(
          readIndices,
          declared.keys.toSet(),
          reason: 'read() 读取的字段序号与 @HiveField 不一致',
        );
        expect(
          declared.keys.every((index) => index < 256),
          isTrue,
          reason: 'Hive 字段序号以单字节写入，必须小于 256',
        );
      });
    }
  });

  group('字段值字节往返', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('hive_contract_test');
      Hive.init(tempDir.path);
      if (!Hive.isAdapterRegistered(1)) {
        Hive.registerAdapter(FollowUserAdapter());
      }
      if (!Hive.isAdapterRegistered(2)) {
        Hive.registerAdapter(HistoryAdapter());
      }
      if (!Hive.isAdapterRegistered(3)) {
        Hive.registerAdapter(FollowUserTagAdapter());
      }
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('FollowUser 往返后每个字段值不变', () async {
      final user = FollowUser(
        id: 'bilibili_123',
        roomId: '123',
        siteId: 'bilibili',
        userName: '主播名',
        face: 'face.png',
        cover: 'cover.png',
        roomTitle: '直播间标题',
        online: 4321,
        addTime: DateTime(2024, 1, 2, 3, 4, 5),
        tag: '自定义标签',
        watchCount: 17,
      );
      final back = await _roundTrip<FollowUser>('FollowUser', 'k', user);
      expect(back.toJson(), user.toJson());
      expect(
        user.toJson().length,
        _declaredFieldCount('lib/models/db/follow_user.dart'),
        reason:
            '每个 @HiveField 都必须出现在 toJson/fromJson 里，'
            '否则备份会静默丢掉这个字段',
      );
    });

    test('History 往返后每个字段值不变', () async {
      final history = History(
        id: 'douyu_9',
        roomId: '9',
        siteId: 'douyu',
        userName: '主播',
        face: 'face.png',
        cover: 'cover.png',
        updateTime: DateTime(2025, 6, 7, 8, 9, 10),
      );
      final back = await _roundTrip<History>('History', 'k', history);
      expect(back.toJson(), history.toJson());
      expect(
        history.toJson().length,
        _declaredFieldCount('lib/models/db/history.dart'),
        reason:
            '每个 @HiveField 都必须出现在 toJson/fromJson 里，'
            '否则备份会静默丢掉这个字段',
      );
    });

    test('FollowUserTag 往返后每个字段值不变', () async {
      final tag = FollowUserTag(
        id: 'tag_1',
        tag: '关注标签',
        userId: ['bilibili_1', 'douyu_2'],
      );
      final back = await _roundTrip<FollowUserTag>('FollowUserTag', 'k', tag);
      expect(back.toJson(), tag.toJson());
      expect(
        tag.toJson().length,
        _declaredFieldCount('lib/models/db/follow_user_tag.dart'),
        reason:
            '每个 @HiveField 都必须出现在 toJson/fromJson 里，'
            '否则备份会静默丢掉这个字段',
      );
    });
  });
}

/// 源码里 `@HiveField(...)` 的个数，用来校验 toJson 是否覆盖所有落盘字段。
int _declaredFieldCount(String path) =>
    RegExp(r'@HiveField\(').allMatches(readSource(path)).length;

/// 写盘 → 关闭 → 重新打开读取，走的是真实的 Hive 二进制路径。
Future<T> _roundTrip<T>(String boxName, String key, T value) async {
  var box = await Hive.openBox<T>(boxName);
  await box.put(key, value);
  await box.close();
  box = await Hive.openBox<T>(boxName);
  final back = box.get(key);
  expect(back, isNotNull, reason: '重新打开 $boxName 后读不到 $key');
  return back as T;
}
