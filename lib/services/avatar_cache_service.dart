import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// 主播头像的磁盘缓存，文件写入应用缓存目录，避免每次进入页面都重新下载。
class AvatarCacheService {
  AvatarCacheService._();

  static final AvatarCacheService instance = AvatarCacheService._();

  static const String _folderName = "avatars";
  static const String _userAgent = "SimpleLive/1.0";
  static const Duration _maxAge = Duration(days: 7);
  static const int _maxFiles = 300;

  final Map<String, Future<File?>> _pending = {};
  Future<Directory?>? _directoryFuture;
  bool _trimmed = false;

  String normalizeUrl(String url) {
    var value = url.trim();
    if (value.isEmpty) {
      return "";
    }
    if (value.startsWith("//")) {
      value = "https:$value";
    }
    return value;
  }

  /// 返回头像文件；缓存缺失或过期时会下载并写入应用缓存目录。
  Future<File?> fileOf(String url) {
    final normalized = normalizeUrl(url);
    if (normalized.isEmpty) {
      return Future.value(null);
    }
    return _pending.putIfAbsent(normalized, () {
      final future = _loadFile(normalized);
      unawaited(
        future.then((_) {
          _pending.remove(normalized);
        }, onError: (_) {
          _pending.remove(normalized);
        }),
      );
      return future;
    });
  }

  /// 提前把头像写入缓存，失败时保持静默。
  void precache(String url) {
    unawaited(fileOf(url));
  }

  Future<File?> _loadFile(String url) async {
    final directory = await _ensureDirectory();
    if (directory == null) {
      return null;
    }
    final file = File(
      "${directory.path}${Platform.pathSeparator}${_hash(url)}.img",
    );
    try {
      if (await file.exists()) {
        final stat = await file.stat();
        if (stat.size > 0 &&
            DateTime.now().difference(stat.modified) < _maxAge) {
          return file;
        }
      }
      final bytes = await _download(url);
      if (bytes == null || bytes.isEmpty) {
        return null;
      }
      final temp = File("${file.path}.tmp");
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
      return file;
    } catch (_) {
      return null;
    }
  }

  Future<Directory?> _ensureDirectory() {
    return _directoryFuture ??= _createDirectory();
  }

  Future<Directory?> _createDirectory() async {
    try {
      final base = await getApplicationCacheDirectory();
      final directory = Directory(
        "${base.path}${Platform.pathSeparator}$_folderName",
      );
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      if (!_trimmed) {
        _trimmed = true;
        unawaited(_trim(directory));
      }
      return directory;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _download(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasAbsolutePath) {
      return null;
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      if (uri.host.endsWith("hdslb.com")) {
        request.headers.set(
          HttpHeaders.refererHeader,
          "https://live.bilibili.com/",
        );
      }
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _trim(Directory directory) async {
    try {
      final stats = <MapEntry<File, DateTime>>[];
      await for (final entity in directory.list()) {
        if (entity is! File || entity.path.endsWith(".tmp")) {
          continue;
        }
        try {
          stats.add(MapEntry(entity, (await entity.stat()).modified));
        } catch (_) {
          // 文件可能刚好被系统清理，忽略即可。
        }
      }
      if (stats.length <= _maxFiles) {
        return;
      }
      stats.sort((a, b) => a.value.compareTo(b.value));
      for (final entry in stats.take(stats.length - _maxFiles)) {
        try {
          await entry.key.delete();
        } catch (_) {
          // 缓存文件删除失败不影响后续使用。
        }
      }
    } catch (_) {
      // 缓存清理失败可以忽略，下次启动再试。
    }
  }

  String _hash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, "0");
  }
}
