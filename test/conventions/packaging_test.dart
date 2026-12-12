import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'conventions_support.dart';

/// 构建与打包相关的跨文件不变量。
///
/// 这些值分散在 CMake、gradle、Inno Setup、Xcode 工程和 workflow 里，
/// 任何一处改名都会让发布产物悄悄变形，但连 `flutter analyze` 都发现不了。
void main() {
  String firstMatch(String source, RegExp pattern, String path) {
    final match = pattern.firstMatch(source);
    if (match == null) {
      throw StateError('$path 里找不到 ${pattern.pattern}');
    }
    return match.group(1)!.trim();
  }

  String lockVersion(String package) {
    final lines = sourceLines('pubspec.lock');
    final header = '  $package:';
    final start = lines.indexWhere((line) => line.trimRight() == header);
    if (start < 0) {
      throw StateError('pubspec.lock 里没有 $package');
    }
    for (var i = start + 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.isNotEmpty && !line.startsWith('    ')) {
        break;
      }
      final match = RegExp(r'^    version: "([^"]+)"').firstMatch(line);
      if (match != null) {
        return match.group(1)!;
      }
    }
    throw StateError('pubspec.lock 里 $package 没有 version');
  }

  group('可执行文件名', () {
    test('Windows / Linux / 安装包使用同一个 BINARY_NAME', () {
      final windowsName = firstMatch(
        readSource('windows/CMakeLists.txt'),
        RegExp(r'set\(BINARY_NAME "([^"]+)"\)'),
        'windows/CMakeLists.txt',
      );
      final linuxName = firstMatch(
        readSource('linux/CMakeLists.txt'),
        RegExp(r'set\(BINARY_NAME "([^"]+)"\)'),
        'linux/CMakeLists.txt',
      );
      expect(linuxName, windowsName, reason: '两个平台的 BINARY_NAME 必须一致');

      final installer = readSource('windows/packaging/exe/setup.iss');
      final referenced = RegExp(
        r'\{app\}\\([A-Za-z0-9_]+)\.exe',
      ).allMatches(installer).map((match) => match.group(1)!).toSet();
      expect(
        referenced,
        {windowsName},
        reason:
            'setup.iss 引用了 $referenced，但 CMake 的 BINARY_NAME 是 '
            '$windowsName。改 BINARY_NAME 时必须同步 setup.iss 的每一处 exe 名。',
      );
    });

    test('窗口标题与安装包 AppName 一致', () {
      final title = firstMatch(
        readSource('windows/runner/main.cpp'),
        RegExp(r'window\.Create\(L"([^"]+)"'),
        'windows/runner/main.cpp',
      );
      final appName = firstMatch(
        readSource('windows/packaging/exe/setup.iss'),
        RegExp(r'^AppName=(.+)$', multiLine: true),
        'windows/packaging/exe/setup.iss',
      );
      expect(title, appName, reason: '改窗口标题时要同步 setup.iss 的 AppName');
    });
  });

  group('应用标识', () {
    const expected = 'com.sora.simple_live';

    test('Android 与 Linux 的 application id 一致', () {
      final gradle = readSource('android/app/build.gradle.kts');
      final namespace = firstMatch(
        gradle,
        RegExp(r'namespace = "([^"]+)"'),
        'android/app/build.gradle.kts',
      );
      final applicationId = firstMatch(
        gradle,
        RegExp(r'applicationId = "([^"]+)"'),
        'android/app/build.gradle.kts',
      );
      final linux = firstMatch(
        readSource('linux/CMakeLists.txt'),
        RegExp(r'set\(APPLICATION_ID "([^"]+)"\)'),
        'linux/CMakeLists.txt',
      );
      expect(namespace, expected);
      expect(applicationId, expected);
      expect(linux, expected, reason: 'Linux APPLICATION_ID 必须与 Android 一致');
    });

    test('Apple bundle id 一致且不含下划线', () {
      const appleId = 'com.sora.simpleLive';
      final macos = firstMatch(
        readSource('macos/Runner/Configs/AppInfo.xcconfig'),
        RegExp(r'^PRODUCT_BUNDLE_IDENTIFIER = ([^\s]+)$', multiLine: true),
        'macos/Runner/Configs/AppInfo.xcconfig',
      );
      expect(macos, appleId);
      expect(macos, isNot(contains('_')), reason: 'Apple bundle id 不允许下划线');

      final iosIds = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = (com\.sora[^;]+);')
          .allMatches(readSource('ios/Runner.xcodeproj/project.pbxproj'))
          .map((match) => match.group(1)!)
          .toSet();
      final iosMain = iosIds
          .where((id) => !id.contains('.RunnerTests'))
          .toSet();
      expect(iosMain, {
        appleId,
      }, reason: 'iOS Runner 的 bundle id 必须与 macOS 相同：$iosIds');
    });
  });

  test('Android 启动图标只保留 webp 与自适应图标配置', () {
    final icons = Directory('android/app/src/main/res')
        .listSync(recursive: true)
        .whereType<File>()
        .map((file) => file.path.replaceAll(r'\', '/'))
        .where((path) => path.split('/').last.startsWith('ic_launcher'))
        .toList();
    final png = icons
        .where((path) => path.toLowerCase().endsWith('.png'))
        .toList();
    expect(png, isEmpty, reason: '同名 PNG 与 webp 会因资源重名导致打包失败，只保留 webp：$png');
    expect(
      icons.where((path) => path.endsWith('ic_launcher.webp')),
      isNotEmpty,
      reason: '缺少 mipmap-*/ic_launcher.webp',
    );
    expect(
      icons.where((path) => path.endsWith('mipmap-anydpi-v26/ic_launcher.xml')),
      isNotEmpty,
      reason: '缺少自适应图标 mipmap-anydpi-v26/ic_launcher.xml',
    );
  });

  group('构建配置', () {
    test('CI 与发布流程都用 .fvmrc 里的 Flutter 版本', () {
      final fvmrc = readSource('.fvmrc');
      final version = firstMatch(
        fvmrc,
        RegExp(r'"flutter"\s*:\s*"([^"]+)"'),
        '.fvmrc',
      );
      expect(version, isNotEmpty);
      for (final workflow in [
        '.github/workflows/ci.yml',
        '.github/workflows/release.yml',
      ]) {
        expect(
          readSource(workflow),
          contains('flutter-version-file: .fvmrc'),
          reason: '$workflow 必须固定使用 .fvmrc 的版本，否则和本地 fvm 不一致',
        );
      }
    });

    test('dart_quickjs 仍然指向本地 packages 目录', () {
      final pubspec = readSource('pubspec.yaml');
      expect(
        pubspec,
        matches(
          RegExp(
            r'dependency_overrides:[\s\S]*?dart_quickjs:\s*\n\s*path:\s*packages/dart_quickjs',
          ),
        ),
        reason: 'core 的 pubspec 仍声明 GitHub 源，删掉这个 override 会去访问 GitHub',
      );
    });

    test('connectivity_plus 的 Windows 构建仍然开启 /utf-8', () {
      final cmake = readSource('windows/CMakeLists.txt');
      expect(
        cmake,
        matches(RegExp(r'if\(TARGET connectivity_plus_plugin\)[\s\S]*?/utf-8')),
        reason: '中文代码页下 MSVC 会把插件里的 UTF-8 字符报 C4819 并因 /WX 失败',
      );
    });

    test('Android 关闭 Kotlin 增量编译', () {
      expect(
        readSource('android/gradle.properties'),
        contains('kotlin.incremental=false'),
        reason: 'Kotlin 增量缓存无法在跨盘工程与 pub cache 之间计算相对路径',
      );
    });

    test('proguard 放行开关只保留到 flutter_inappwebview_android 升级', () {
      final gradle = readSource('android/gradle.properties');
      final hasFlag = gradle.contains(
        'android.r8.proguardAndroidTxt.disallowed=false',
      );
      final version = lockVersion('flutter_inappwebview_android');
      if (version == '1.1.3') {
        expect(
          hasFlag,
          isTrue,
          reason: '1.1.3 仍引用 proguard-android.txt，AGP 9 需要这个临时开关',
        );
      } else {
        expect(
          hasFlag,
          isFalse,
          reason:
              'flutter_inappwebview_android 已升级到 $version，'
              '请删除 android/gradle.properties 里的 '
              'android.r8.proguardAndroidTxt.disallowed=false',
        );
      }
    });
  });
}
