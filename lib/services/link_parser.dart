import 'dart:io';

import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';

class ParsedLiveLink {
  const ParsedLiveLink({required this.site, required this.roomId});

  final Site site;
  final String roomId;
}

/// 把各平台的直播间分享链接解析成站点和房间号。
class LinkParser {
  LinkParser({Future<String> Function(String url)? redirectResolver})
    : _redirectResolver = redirectResolver ?? _resolveRedirect;

  final Future<String> Function(String url) _redirectResolver;

  Future<ParsedLiveLink?> parse(String input, {int depth = 0}) async {
    if (depth > 3) {
      return null;
    }
    final url = input.trim();
    if (url.isEmpty) {
      return null;
    }

    final bilibiliShort = _firstMatch(
      url,
      RegExp(r"(?:https?://)?b23\.tv/[0-9A-Za-z]+", caseSensitive: false),
    );
    if (bilibiliShort != null) {
      final target = bilibiliShort.contains("://")
          ? bilibiliShort
          : "https://$bilibiliShort";
      final location = await _redirectResolver(target);
      return location.isEmpty ? null : parse(location, depth: depth + 1);
    }

    final douyinShort = _firstMatch(
      url,
      RegExp(
        r"(?:https?://)?v\.douyin\.com/[0-9A-Za-z_-]+/?",
        caseSensitive: false,
      ),
    );
    if (douyinShort != null) {
      final target = douyinShort.contains("://")
          ? douyinShort
          : "https://$douyinShort";
      final location = await _redirectResolver(target);
      return location.isEmpty ? null : parse(location, depth: depth + 1);
    }

    final candidate = _extractUrl(url);
    final uri = Uri.tryParse(
      candidate.contains("://") ? candidate : "https://$candidate",
    );
    if (uri == null || uri.host.isEmpty) {
      return null;
    }

    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments.where((item) => item.isNotEmpty).toList();

    // 只看直播间域名和数字房间号，视频、专栏、空间等 B 站链接应返回 null。
    if (host == "live.bilibili.com") {
      return _build(Constant.kBiliBili, _firstSegmentNumeric(segments));
    }

    if (_isDomain(host, "douyu.com")) {
      if (segments.isNotEmpty && segments.first == "topic") {
        return _build(Constant.kDouyu, _numeric(uri.queryParameters["rid"]));
      }
      return _build(Constant.kDouyu, _firstSegmentNumeric(segments));
    }

    if (_isDomain(host, "huya.com")) {
      return _build(Constant.kHuya, _firstSegmentNumeric(segments));
    }

    if (host == "live.douyin.com") {
      return _build(Constant.kDouyin, _firstSegmentNumeric(segments));
    }

    if (host == "webcast.amemv.com") {
      final reflowIndex = segments.indexOf("reflow");
      if (reflowIndex >= 0 && reflowIndex + 1 < segments.length) {
        return _build(Constant.kDouyin, _numeric(segments[reflowIndex + 1]));
      }
    }

    return null;
  }

  ParsedLiveLink? _build(String siteId, String roomId) {
    final site = Sites.allSites[siteId];
    if (site == null || roomId.isEmpty) {
      return null;
    }
    return ParsedLiveLink(site: site, roomId: roomId);
  }

  String _extractUrl(String input) {
    final withScheme = RegExp(
      r"https?://[^\s]+",
      caseSensitive: false,
    ).firstMatch(input)?.group(0);
    if (withScheme != null) {
      return withScheme;
    }
    final bare = RegExp(
      r"(?:^|\s)((?:[a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}/[^\s]+)",
    ).firstMatch(input)?.group(1);
    return bare ?? input;
  }

  String? _firstMatch(String input, RegExp pattern) {
    return pattern.firstMatch(input)?.group(0);
  }

  bool _isDomain(String host, String domain) {
    return host == domain || host.endsWith(".$domain");
  }

  String _firstSegmentNumeric(List<String> segments) {
    return segments.isEmpty ? "" : _numeric(segments.first);
  }

  String _numeric(String? value) {
    final text = value?.trim() ?? "";
    return RegExp(r"^\d+$").hasMatch(text) ? text : "";
  }

  static Future<String> _resolveRedirect(String url) async {
    if (url.isEmpty) {
      return "";
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.followRedirects = false;
      final response = await request.close();
      await response.drain<void>();
      if (response.statusCode >= 300 && response.statusCode < 400) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location != null && location.isNotEmpty) {
          return Uri.parse(url).resolve(location).toString();
        }
      }
      return "";
    } catch (_) {
      return "";
    } finally {
      client.close(force: true);
    }
  }
}
