import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseName,
    required this.releaseUrl,
    required this.releaseNotes,
    required this.hasUpdate,
  });

  final String currentVersion;
  final String latestVersion;
  final String releaseName;
  final String releaseUrl;
  final String releaseNotes;
  final bool hasUpdate;
}

typedef AppUpdateFetcher = Future<Map<String, dynamic>> Function();
typedef AppVersionLoader = Future<String> Function();

/// 只从 GitHub Releases 检查最新版本。
class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  static const String githubRepository = "SQSora/dart_simple_live";
  static const String latestReleaseApiUrl =
      "https://api.github.com/repos/$githubRepository/releases/latest";
  static const String latestReleasePageUrl =
      "https://github.com/$githubRepository/releases/latest";

  String? _currentVersion;
  AppUpdateFetcher? _fetcher;
  AppVersionLoader? _versionLoader;

  Future<String> loadVersion() async {
    final cached = _currentVersion;
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    final loader = _versionLoader ?? _platformVersion;
    final version = await loader();
    _currentVersion = version;
    return version;
  }

  static Future<String> _platformVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  @visibleForTesting
  void configureForTesting({
    String? version,
    AppVersionLoader? versionLoader,
    AppUpdateFetcher? fetcher,
  }) {
    _currentVersion = version;
    _versionLoader = versionLoader;
    _fetcher = fetcher;
  }

  Future<AppUpdateInfo> checkForUpdate() async {
    final current = await loadVersion();
    final fetcher = _fetcher ?? _fetchLatestRelease;
    final release = await fetcher();
    final tag = release["tag_name"]?.toString().trim() ?? "";
    if (tag.isEmpty) {
      throw const FormatException("发布信息缺少版本号");
    }
    final latest = normalizeVersion(tag);
    final releaseUrl = release["html_url"]?.toString().trim() ?? "";
    return AppUpdateInfo(
      currentVersion: normalizeVersion(current),
      latestVersion: latest,
      releaseName: release["name"]?.toString().trim() ?? "",
      releaseUrl: releaseUrl.isEmpty ? latestReleasePageUrl : releaseUrl,
      releaseNotes: release["body"]?.toString() ?? "",
      hasUpdate: isVersionNewer(latest, current),
    );
  }

  static String normalizeVersion(String raw) {
    var value = raw.trim();
    if (value.startsWith("v") || value.startsWith("V")) {
      value = value.substring(1);
    }
    value = value.split("+").first;
    final dash = value.indexOf("-");
    if (dash >= 0) {
      value = value.substring(0, dash);
    }
    return value;
  }

  static bool isVersionNewer(String candidate, String current) {
    final candidateParts = _versionParts(candidate);
    final currentParts = _versionParts(current);
    final length = candidateParts.length > currentParts.length
        ? candidateParts.length
        : currentParts.length;
    for (var index = 0; index < length; index++) {
      final left = index < candidateParts.length ? candidateParts[index] : 0;
      final right = index < currentParts.length ? currentParts[index] : 0;
      if (left != right) {
        return left > right;
      }
    }
    return false;
  }

  static List<int> _versionParts(String version) {
    final normalized = normalizeVersion(version);
    if (normalized.isEmpty) {
      return const [];
    }
    return normalized.split(".").map((part) {
      final match = RegExp(r"^\d+").firstMatch(part.trim());
      return match == null ? 0 : int.parse(match.group(0)!);
    }).toList(growable: false);
  }

  Future<Map<String, dynamic>> _fetchLatestRelease() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(Uri.parse(latestReleaseApiUrl))
          .timeout(const Duration(seconds: 8));
      request.headers.set(
        HttpHeaders.acceptHeader,
        "application/vnd.github+json",
      );
      request.headers.set(HttpHeaders.userAgentHeader, "SimpleLive");
      final response = await request
          .close()
          .timeout(const Duration(seconds: 8));
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          "GitHub release request failed: ${response.statusCode}",
        );
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException("GitHub release response is not an object");
      }
      return Map<String, dynamic>.from(decoded);
    } finally {
      client.close(force: true);
    }
  }
}
