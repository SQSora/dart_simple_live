import 'package:flutter_test/flutter_test.dart';

import 'conventions_support.dart';

/// 服务注册与页面基础设施的可执行版本。
///
/// 覆盖"新增 store / 新增列表页要同步哪些地方"这类只能靠记忆维持的规则。
void main() {
  final mainSource = readSource('lib/main.dart');
  final testHelpers = readSource('test/test_helpers.dart');
  final services = dartSources('lib/services');

  Set<String> providerValues(String source) => RegExp(
    r'ChangeNotifierProvider\.value\(\s*value:\s*(\w+)\.instance',
    dotAll: true,
  ).allMatches(source).map((match) => match.group(1)!).toSet();

  Set<String> initializedStores(String source) => RegExp(
    r'(\w+)\.instance\.init\(',
  ).allMatches(source).map((match) => match.group(1)!).toSet();

  test('main.dart 与 testApp 注册同一组 Provider', () {
    final appProviders = providerValues(mainSource);
    final testProviders = providerValues(testHelpers);
    expect(
      testProviders.difference(appProviders),
      isEmpty,
      reason:
          'test/test_helpers.dart 注册了 main.dart 没有的 Provider：'
          '${testProviders.difference(appProviders)}',
    );
    expect(
      appProviders.difference(testProviders),
      isEmpty,
      reason:
          'main.dart 新增了 Provider 但没有同步到 test/test_helpers.dart 的 testApp：'
          '${appProviders.difference(testProviders)}。'
          '不同步会导致对应页面在 widget 测试里拿不到 service。',
    );
  });

  test('两处 Provider 的写法一致，没有绕过 .value 的注册', () {
    // 上面那组只比较 `ChangeNotifierProvider.value(...)`。若有人改用
    // `ChangeNotifierProvider(create: ...)`，两边都扫不到、对比会"相等"，
    // 所以这里再按出现次数兜一层。
    int providerCount(String source) =>
        RegExp('ChangeNotifierProvider').allMatches(source).length;
    expect(
      providerCount(testHelpers),
      providerCount(mainSource),
      reason:
          'main.dart 与 test/test_helpers.dart 的 ChangeNotifierProvider '
          '数量不一致；新增服务要两处同时注册，且都用 .value(...) 形式。',
    );
  });

  test('main.dart 初始化的 store 都注册进 MultiProvider', () {
    final providers = providerValues(mainSource);
    final changeNotifiers = <String>{};
    for (final path in services) {
      final source = readSource(path);
      final match = RegExp(
        r'class (\w+) extends ChangeNotifier',
      ).firstMatch(source);
      if (match == null) {
        continue;
      }
      final name = match.group(1)!;
      if (source.contains('static final $name instance')) {
        changeNotifiers.add(name);
      }
    }
    final missing = initializedStores(
      mainSource,
    ).intersection(changeNotifiers).difference(providers);
    expect(
      missing,
      isEmpty,
      reason:
          '这些 ChangeNotifier 服务在 main.dart 里 init 了，但没有注册进 '
          'MultiProvider：$missing。页面拿不到实例时只能退化成全局单例，'
          'widget 测试也无法注入。',
    );
  });

  test('test_helpers 初始化与 main.dart 保持同一组 store', () {
    final appInit = initializedStores(mainSource);
    final testInit = initializedStores(testHelpers);
    expect(
      appInit.difference(testInit),
      isEmpty,
      reason:
          'main.dart 初始化的 store 没有出现在 initTestHive 里：'
          '${appInit.difference(testInit)}',
    );
  });

  test('带 reset() 的 store 在 clearTestData 里被重置', () {
    final resettable = <String>{};
    for (final path in services) {
      final source = readSource(path);
      final match = RegExp(
        r'class (\w+) extends ChangeNotifier',
      ).firstMatch(source);
      if (match == null) {
        continue;
      }
      if (source.contains('Future<void> reset()')) {
        resettable.add(match.group(1)!);
      }
    }
    final resetInTests = RegExp(
      r'(\w+)\.instance\.reset\(\)',
    ).allMatches(testHelpers).map((match) => match.group(1)!).toSet();
    final missing = resettable.difference(resetInTests);
    expect(
      missing,
      isEmpty,
      reason:
          '这些 store 有 reset()，但 clearTestData 没有调用：$missing。'
          '否则同一文件里的后续用例会继承上一个用例的配置。',
    );
  });

  test('列表页 ViewModel 覆写 fetch(page)', () {
    final viewModels = dartSources(
      'lib',
    ).where((path) => readSource(path).contains('extends RoomListViewModel'));
    final violations = <SourceHit>[];
    for (final path in viewModels) {
      if (!readSource(path).contains('fetch(')) {
        violations.add(
          SourceHit(path, 0, 'extends RoomListViewModel 但没有 fetch('),
        );
      }
    }
    expect(
      violations,
      isEmpty,
      reason: describeHits(
        '列表页 ViewModel 必须实现 fetch(int page)',
        violations,
        hint:
            '让 ViewModel 覆写 Future<LiveCategoryResult> fetch(int page)，'
            '刷新、分页和错误态由 RoomListViewModel 统一处理。',
      ),
    );
  });
}
