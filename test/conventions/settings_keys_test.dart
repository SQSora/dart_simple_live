import 'package:flutter_test/flutter_test.dart';

import 'conventions_support.dart';

/// 设置键与 Hive 容器的可执行版本。
///
/// 每新增一个配置项都要同时决定"要不要进备份白名单"，这件事没有任何机制
/// 会提醒你；下面几条把它变成会红的测试。
void main() {
  final libFiles = dartSources('lib', includeGenerated: false);
  final constants = parseClassStringConstants(libFiles);
  final keyEntries = constants.keys
      .where((qualified) => qualified.toLowerCase().endsWith('key'))
      .toList();

  /// 登录态与 Cookie 单独放在完整备份的 account 字段，不进入配置白名单。
  ///
  /// 下面这条测试要求"所有设置键都必须能被备份"，这是有意的压力：新增设置项时
  /// 必须主动决定它属于配置、账号，还是根本不进备份。要排除某个键，把它加到
  /// `accountOnly` 并写清理由，不要放宽断言。
  const accountOnly = {
    'BilibiliCookie',
    'BilibiliUserName',
    'BilibiliUserId',
    'BilibiliLoginTip',
    'DouyinCookie',
  };

  test('同一个设置键只声明一次', () {
    final byLiteral = <String, List<String>>{};
    for (final entry in keyEntries) {
      byLiteral.putIfAbsent(constants[entry]!, () => []).add(entry);
    }
    final duplicates = byLiteral.entries
        .where((entry) => entry.value.length > 1)
        .map((entry) => '${entry.key} => ${entry.value.join(', ')}')
        .toList();
    expect(
      duplicates,
      isEmpty,
      reason:
          '这些键在多个文件里各自声明了字面量：$duplicates。'
          '重复声明会在只改一处时让读写分叉，统一引用 store 上的常量。',
    );
  });

  test('settingsBox 的读写都用常量，不写字面量', () {
    final hits = findHits(
      r'settingsBox\.(?:get|put|containsKey|delete)\(\s*"',
      paths: libFiles,
      useRegExp: true,
    );
    expect(
      hits,
      isEmpty,
      reason: describeHits(
        'settingsBox 读写不得使用字面量键',
        hits,
        hint: '引用对应 store 上的 static const xxxKey。',
      ),
    );
  });

  test('AppConfigPackage.keys 覆盖除登录态以外的所有设置键', () {
    final source = readSource('lib/services/app_config_package.dart');
    final match = RegExp(
      r'static const List<String> keys = \[([\s\S]*?)\];',
    ).firstMatch(source);
    expect(match, isNotNull, reason: 'AppConfigPackage.keys 的结构变了，请同步本测试');

    final entries = match!
        .group(1)!
        .split('\n')
        .map((line) => line.replaceAll(',', '').trim())
        .where((line) => line.isNotEmpty)
        .toList();

    final literalEntries = entries
        .where((entry) => entry.startsWith('"'))
        .toList();
    expect(
      literalEntries,
      isEmpty,
      reason:
          '配置白名单里不要写字面量键（$literalEntries），'
          '改为引用 store 上的常量，否则改名时两处会分叉。',
    );

    final resolved = <String>[];
    final unknown = <String>[];
    for (final entry in entries) {
      final value = constants[entry];
      if (value == null) {
        unknown.add(entry);
      } else {
        resolved.add(value);
      }
    }
    expect(unknown, isEmpty, reason: '白名单里有无法解析的条目：$unknown');

    final expected = keyEntries
        .map((entry) => constants[entry]!)
        .where((value) => !accountOnly.contains(value))
        .toSet();
    expect(
      resolved.toSet(),
      expected,
      reason:
          '配置白名单与实际设置键不一致。'
          '缺少（导入后不会生效）：${expected.difference(resolved.toSet())}；'
          '多余：${resolved.toSet().difference(expected)}。',
    );
    expect(resolved.length, resolved.toSet().length, reason: '白名单里有重复条目');
  });

  group('Hive 容器', () {
    test('box 名称与类型符合约定', () {
      final source = readSource('lib/services/db_service.dart');
      final typed = <String, String>{
        for (final match in RegExp(
          r'Hive\.openBox<(\w+)>\("(\w+)"\)',
        ).allMatches(source))
          match.group(1)!: match.group(2)!,
      };
      final untyped = RegExp(
        r'Hive\.openBox\("(\w+)"\)',
      ).allMatches(source).map((match) => match.group(1)!).toSet();

      expect(typed, {
        'FollowUser': 'FollowUser',
        'FollowUserTag': 'FollowUserTag',
        'History': 'History',
      }, reason: 'box 名与模型名必须一一对应，改名会让用户的旧数据读不出来');
      expect(untyped, {'LocalStorage'});
    });
  });
}
