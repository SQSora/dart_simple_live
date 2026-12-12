/// 约定测试的公共工具。
///
/// 这些测试直接扫描仓库源码来守住"团队约定"，而不是再写一份文档：
/// 约定一旦被写进测试，就不需要 agent 在每个会话里重新阅读它。
/// 扫描以仓库根目录为基准，`flutter test` 的工作目录就是包根目录。
library;

import 'dart:io';

/// 源码中的一处命中，用于生成可执行的失败信息。
class SourceHit {
  const SourceHit(this.path, this.line, this.text);

  final String path;
  final int line;
  final String text;

  @override
  String toString() => '$path:$line  ${text.trim()}';
}

/// 递归收集目录下的 Dart 源文件，返回相对路径并使用 `/` 分隔。
List<String> dartSources(
  String directory, {
  bool includeGenerated = true,
  Set<String> excludeFiles = const {},
}) {
  final dir = Directory(directory);
  if (!dir.existsSync()) {
    throw StateError('约定测试找不到目录 $directory（请在仓库根目录运行 flutter test）');
  }
  final paths = <String>[];
  for (final entity in dir.listSync(recursive: true)) {
    if (entity is! File) {
      continue;
    }
    final path = relativePath(entity.path);
    if (!path.endsWith('.dart')) {
      continue;
    }
    if (!includeGenerated && path.endsWith('.g.dart')) {
      continue;
    }
    if (excludeFiles.contains(path)) {
      continue;
    }
    paths.add(path);
  }
  paths.sort();
  return paths;
}

/// 把任意路径规范成相对仓库根目录、以 `/` 分隔的形式。
String relativePath(String path) {
  var result = path.replaceAll(r'\', '/');
  final cwd = Directory.current.path.replaceAll(r'\', '/');
  if (result.startsWith('$cwd/')) {
    result = result.substring(cwd.length + 1);
  }
  return result;
}

String readSource(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw StateError('约定测试找不到文件 $path（请在仓库根目录运行 flutter test）');
  }
  return file.readAsStringSync();
}

List<String> sourceLines(String path) => readSource(path).split('\n');

/// 纯注释行一律不参与匹配。
///
/// 文档注释里经常出现"不要用 SnackBar"这类示例，直接扫描会误报；
/// 这里只跳过整行注释，行号保持不变，行尾注释仍然会被扫到（宁可漏判不误判）。
bool isCommentLine(String line) {
  final trimmed = line.trimLeft();
  return trimmed.startsWith('//') ||
      trimmed.startsWith('/*') ||
      trimmed.startsWith('*') ||
      trimmed.startsWith('*/');
}

/// 在给定文件里查找字面量或正则，返回全部命中。
List<SourceHit> findHits(
  String pattern, {
  required Iterable<String> paths,
  bool useRegExp = false,
}) {
  final regex = useRegExp ? RegExp(pattern) : null;
  final hits = <SourceHit>[];
  for (final path in paths) {
    final lines = sourceLines(path);
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (isCommentLine(line)) {
        continue;
      }
      final matched = regex != null
          ? regex.hasMatch(line)
          : line.contains(pattern);
      if (matched) {
        hits.add(SourceHit(path, i + 1, line));
      }
    }
  }
  return hits;
}

/// 把命中列表拼成一段可以直接照做的失败信息。
String describeHits(String rule, List<SourceHit> hits, {String? hint}) {
  final buffer = StringBuffer()
    ..writeln('约定被打破：$rule')
    ..writeln(hits.isEmpty ? '（无命中）' : '命中 ${hits.length} 处：');
  for (final hit in hits) {
    buffer.writeln('  $hit');
  }
  if (hint != null) {
    buffer.write('修复方式：$hint');
  }
  return buffer.toString();
}

/// 断言某个模式只出现在允许的文件里。
void expectOnlyIn(
  String pattern,
  Iterable<String> paths, {
  Set<String> allowedFiles = const {},
  bool useRegExp = false,
  String? hint,
  required String rule,
}) {
  final hits = findHits(
    pattern,
    paths: paths,
    useRegExp: useRegExp,
  ).where((hit) => !allowedFiles.contains(hit.path)).toList();
  if (hits.isEmpty) {
    return;
  }
  throw StateError(describeHits(rule, hits, hint: hint));
}

/// 解析形如 `static const String xxxKey = "SomeKey";` 的键声明。
///
/// 以 `Class.constant` 为键，因为不同 store 会用同名的常量
/// （例如 `durationKey` 同时存在于弹幕与定时关闭 store）。
Map<String, String> parseClassStringConstants(Iterable<String> paths) {
  final constPattern = RegExp(
    r'static const String (\w+)\s*=\s*"([A-Za-z0-9_]+)";',
  );
  final classPattern = RegExp(r'^\s*class (\w+)');
  final constants = <String, String>{};
  for (final path in paths) {
    String? className;
    for (final line in sourceLines(path)) {
      final classMatch = classPattern.firstMatch(line);
      if (classMatch != null) {
        className = classMatch.group(1);
        continue;
      }
      final match = constPattern.firstMatch(line);
      if (match != null && className != null) {
        constants['$className.${match.group(1)!}'] = match.group(2)!;
      }
    }
  }
  return constants;
}
