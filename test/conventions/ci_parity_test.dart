import 'package:flutter_test/flutter_test.dart';

import 'conventions_support.dart';

/// CI 与发布流程的可执行版本。
///
/// "每次 push 和发版跑同一套检查"、"tag 必须等于 pubspec 版本"、
/// "产物命名统一"这三条原先写在文档里，改工作流时很容易漏。
void main() {
  final ci = readSource('.github/workflows/ci.yml');
  final release = readSource('.github/workflows/release.yml');
  final installer = readSource('windows/packaging/exe/setup.iss');

  test('CI 与发布流程执行同一组检查命令', () {
    const commands = [
      'run: flutter analyze',
      'run: flutter test',
      'run: dart analyze packages/simple_live_core --no-fatal-warnings',
    ];
    for (final command in commands) {
      for (final (name, source) in [('ci.yml', ci), ('release.yml', release)]) {
        expect(
          source,
          contains(command),
          reason:
              '$name 缺少检查步骤 "$command"；'
              'CI 与发布必须保持同一套严格度，否则发版时才暴露问题。',
        );
      }
    }
  });

  test('发布 tag 与 pubspec 版本强校验', () {
    expect(
      release,
      contains(r"""sed -n 's/^version:"""),
      reason: '发布流程必须从 pubspec.yaml 解析版本号',
    );
    expect(
      release,
      matches(
        RegExp(r'GITHUB_REF_TYPE" = "tag"[\s\S]{0,300}?!= "\$pubspec_version"'),
      ),
      reason:
          'tag 与 pubspec 版本不一致时必须在 prepare job 失败，'
          '已发布的产物版本号才不会和 tag 分叉。',
    );
  });

  test('发布产物命名统一', () {
    const artifacts = [
      r'SimpleLive-$version-android-armeabi-v7a.apk',
      r'SimpleLive-$version-android-arm64-v8a.apk',
      r'SimpleLive-$version-android-x86_64.apk',
      r'SimpleLive-$version-ios-unsigned.ipa',
      r'SimpleLive-$version-macos.dmg',
      r'SimpleLive-$version-macos.zip',
      r'SimpleLive-$version-linux-x64.tar.gz',
      r'SimpleLive-$version-windows-x64.zip',
    ];
    for (final artifact in artifacts) {
      expect(
        release,
        contains(artifact),
        reason:
            '发布流程缺少产物 $artifact；产物名统一为 '
            'SimpleLive-<版本>-<平台>[-架构].<扩展名>',
      );
    }
    expect(
      installer,
      contains(
        'OutputBaseFilename=SimpleLive-{#MyAppVersion}-windows-x64-setup',
      ),
      reason: 'Windows 安装包命名必须和其它产物同一套规则',
    );
  });

  test('安装包脚本与发布流程的 define 名一致', () {
    for (final define in ['MyAppVersion', 'DistDir']) {
      expect(
        installer,
        contains('#ifndef $define'),
        reason: 'setup.iss 缺少 $define 的默认值定义',
      );
      expect(
        release,
        contains('/D$define='),
        reason:
            'release.yml 必须通过 /D$define=... 传入 $define，'
            '否则安装包版本号会退回脚本里的 0.0.0',
      );
    }
  });
}
