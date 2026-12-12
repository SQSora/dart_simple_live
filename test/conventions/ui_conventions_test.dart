import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'conventions_support.dart';

/// 页面与 UI 约定的可执行版本。
///
/// 这些规则原先只写在 AGENTS.md 里，靠人和 agent 自觉遵守；
/// 现在它们在这里失败，并且失败信息直接给出替代组件。
void main() {
  final libFiles = dartSources('lib');

  const bottomPanel = 'lib/widgets/panel/app_bottom_panel.dart';
  const toast = 'lib/widgets/toast/app_toast.dart';
  const screenAwake =
      'lib/modules/live_room/display/live_screen_awake_platform.dart';
  const appExit = 'lib/app/app_exit.dart';

  final forbidden = <_Forbidden>[
    _Forbidden(
      pattern: 'showModalBottomSheet',
      allowed: {bottomPanel},
      rule: '所有底部面板必须通过 showAppBottomPanel 打开',
      hint:
          '改用 $bottomPanel 里的 showAppBottomPanel(...)；'
          '只有它允许直接调用 showModalBottomSheet。',
    ),
    _Forbidden(
      pattern: 'SnackBar',
      rule: '轻提示统一使用 AppToast.show，不使用 SnackBar',
      hint:
          '改用 $toast 的 AppToast.show(context, "文案")；'
          '会压在视频画面上的提示传 overMedia: true。',
    ),
    _Forbidden(
      pattern: 'ScaffoldMessenger',
      rule: '轻提示统一使用 AppToast.show，不使用 ScaffoldMessenger',
      hint: '改用 $toast 的 AppToast.show(context, "文案")。',
    ),
    _Forbidden(
      pattern: r'wakelock\s*:\s*true',
      useRegExp: true,
      rule: '不要在 Video 上开启 wakelock',
      hint:
          '屏幕常亮统一由 LiveScreenAwakePlatform + wakelock_plus 控制，'
          'Video 一律写 wakelock: false。',
    ),
    _Forbidden(
      pattern: 'WakelockPlus.',
      allowed: {screenAwake},
      rule: '屏幕常亮只允许在 LiveScreenAwakePlatform 内操作',
      hint: '通过 $screenAwake 的 enable() / disable() 控制常亮。',
    ),
    _Forbidden(
      pattern: 'exit(0)',
      allowed: {appExit},
      rule: '退出应用必须走 AppExit',
      hint:
          '改用 $appExit；它会先暂停播放、关闭常亮并 flush Hive，'
          '再按平台选择 window_manager / SystemNavigator.pop / exit(0)。',
    ),
    _Forbidden(
      pattern: 'SystemNavigator.pop',
      allowed: {appExit},
      rule: '退出应用必须走 AppExit',
      hint: '改用 $appExit。',
    ),
    _Forbidden(
      pattern: 'SafeArea(',
      allowed: {
        'lib/widgets/app_safe_body.dart',
        bottomPanel,
        'lib/modules/live_room/live_room_page.dart',
        'lib/modules/live_room/widgets/live_room_switch_panel.dart',
      },
      rule: '页面主体只用 AppSafeBody 处理左右安全区',
      hint:
          '页面根部改用 AppSafeBody(child: ...)；顶部交给 AppBar，'
          '底部交给 Scaffold / IndexedPage，不要再套完整 SafeArea。',
    ),
  ];

  for (final rule in forbidden) {
    test(rule.rule, () {
      expectOnlyIn(
        rule.pattern,
        libFiles,
        allowedFiles: rule.allowed,
        useRegExp: rule.useRegExp,
        rule: rule.rule,
        hint: rule.hint,
      );
    });
  }

  test('每个页面的 AppBar 都由 FrostedAppBar 包裹', () {
    // 关注页列表非空时用透明 AppBar + 自定义 FrostedBar，与筛选栏共用背景。
    const exceptions = {'lib/modules/follow/follow_page.dart'};
    for (final exception in exceptions) {
      expect(
        File(exception).existsSync(),
        isTrue,
        reason: '允许列表里的 $exception 已经不存在，请更新本测试',
      );
    }

    final wrapped = RegExp(r'appBar:\s*FrostedAppBar\(');
    final pages = dartSources(
      'lib/modules',
    ).where((path) => path.endsWith('_page.dart')).toList();
    final violations = <SourceHit>[];
    for (final page in pages) {
      if (exceptions.contains(page)) {
        continue;
      }
      final source = readSource(page);
      if (!source.contains('AppBar(')) {
        continue;
      }
      if (!wrapped.hasMatch(source)) {
        violations.add(
          SourceHit(page, 0, 'AppBar 没有写在 appBar: FrostedAppBar(...) 里'),
        );
      }
    }
    expect(
      violations,
      isEmpty,
      reason: describeHits(
        '页面 AppBar 必须由 FrostedAppBar 包裹',
        violations,
        hint:
            '把 Scaffold.appBar 改成 FrostedAppBar(appBar: AppBar(...))；'
            '内容会滚到栏下的页面传 blur > 0。'
            '只有关注页在列表非空时例外（透明 AppBar + FrostedBar）。',
      ),
    );
  });

  test('设置类页面使用 FrostedListView 而不是裸 ListView', () {
    final settingsPages = dartSources(
      'lib/modules/mine/settings',
    ).where((path) => path.endsWith('_page.dart')).toList();
    final violations = <SourceHit>[];
    for (final page in settingsPages) {
      final source = readSource(page);
      if (!source.contains('ListView(') || source.contains('FrostedListView')) {
        continue;
      }
      violations.add(SourceHit(page, 0, '设置页使用裸 ListView'));
    }
    expect(
      violations,
      isEmpty,
      reason: describeHits(
        '设置子页面列表使用 FrostedListView 以计入顶部安全区',
        violations,
        hint:
            '改用 lib/widgets/frosted_list_view.dart 的 FrostedListView(children: [...])。',
      ),
    );
  });
}

class _Forbidden {
  const _Forbidden({
    required this.pattern,
    required this.rule,
    this.allowed = const {},
    this.hint,
    this.useRegExp = false,
  });

  final String pattern;
  final String rule;
  final Set<String> allowed;
  final String? hint;
  final bool useRegExp;
}
