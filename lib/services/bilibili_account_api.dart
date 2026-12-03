import 'dart:convert';
import 'dart:io';

import 'package:simple_live_core/simple_live_core.dart';

enum BilibiliQrPollStatus { success, unscanned, scanned, expired, failed }

class BilibiliQrCode {
  const BilibiliQrCode({required this.url, required this.key});

  final String url;
  final String key;
}

class BilibiliQrPollResult {
  const BilibiliQrPollResult({
    required this.status,
    this.cookie = "",
    this.message = "",
  });

  final BilibiliQrPollStatus status;
  final String cookie;
  final String message;
}

class BilibiliAccountInfo {
  const BilibiliAccountInfo({required this.uid, required this.name});

  final int uid;
  final String name;
}

class BilibiliAccountException implements Exception {
  const BilibiliAccountException(
    this.message, {
    this.code = 0,
    this.authFailed = false,
  });

  final String message;
  final int code;
  final bool authFailed;

  @override
  String toString() => message;
}

abstract class BilibiliAccountApi {
  Future<BilibiliQrCode> createQrCode();

  Future<BilibiliQrPollResult> pollQrCode(String key);

  Future<BilibiliAccountInfo> fetchUserInfo(String cookie);
}

class BilibiliHttpAccountApi implements BilibiliAccountApi {
  static const String _passportBase = "https://passport.bilibili.com";
  static const String _apiBase = "https://api.bilibili.com";

  @override
  Future<BilibiliQrCode> createQrCode() async {
    final response = await _get(
      Uri.parse("$_passportBase/x/passport-login/web/qrcode/generate"),
    );
    final data = response.data;
    if (_asInt(data["code"]) != 0) {
      throw BilibiliAccountException(_message(data, "二维码生成失败"));
    }
    final payload = data["data"];
    if (payload is! Map) {
      throw const BilibiliAccountException("二维码数据格式不正确");
    }
    final url = payload["url"]?.toString() ?? "";
    final key = payload["qrcode_key"]?.toString() ?? "";
    if (url.isEmpty || key.isEmpty) {
      throw const BilibiliAccountException("二维码数据格式不正确");
    }
    return BilibiliQrCode(
      url: url.startsWith("http") ? url : "https://$url",
      key: key,
    );
  }

  @override
  Future<BilibiliQrPollResult> pollQrCode(String key) async {
    final response = await _get(
      Uri.parse(
        "$_passportBase/x/passport-login/web/qrcode/poll",
      ).replace(queryParameters: {"qrcode_key": key}),
    );
    final data = response.data;
    if (_asInt(data["code"]) != 0) {
      return BilibiliQrPollResult(
        status: BilibiliQrPollStatus.failed,
        message: _message(data, "扫码状态获取失败"),
      );
    }
    final payload = data["data"];
    if (payload is! Map) {
      return const BilibiliQrPollResult(
        status: BilibiliQrPollStatus.failed,
        message: "扫码状态格式不正确",
      );
    }

    final statusCode = _asInt(payload["code"]);
    switch (statusCode) {
      case 0:
        final cookies = <String, String>{};
        _addCookieString(
          cookies,
          cookieFromUrl(payload["url"]?.toString() ?? ""),
        );
        // 响应头中的 Cookie 是浏览器实际使用的值，优先于登录跳转 URL。
        _addCookieString(cookies, _mergeCookies(response.cookies));
        final cookie = cookies.entries
            .map((item) => "${item.key}=${item.value}")
            .join("; ");
        if (cookie.isEmpty) {
          return const BilibiliQrPollResult(
            status: BilibiliQrPollStatus.failed,
            message: "登录成功，但未获取到 Cookie",
          );
        }
        return BilibiliQrPollResult(
          status: BilibiliQrPollStatus.success,
          cookie: cookie,
        );
      case 86101:
        return const BilibiliQrPollResult(
          status: BilibiliQrPollStatus.unscanned,
        );
      case 86090:
        return const BilibiliQrPollResult(status: BilibiliQrPollStatus.scanned);
      case 86038:
        return const BilibiliQrPollResult(status: BilibiliQrPollStatus.expired);
      default:
        return BilibiliQrPollResult(
          status: BilibiliQrPollStatus.failed,
          message: _message(Map<String, dynamic>.from(payload), "扫码登录失败"),
        );
    }
  }

  @override
  Future<BilibiliAccountInfo> fetchUserInfo(String cookie) async {
    final response = await _get(
      Uri.parse("$_apiBase/x/member/web/account"),
      cookie: cookie,
    );
    final data = response.data;
    final code = _asInt(data["code"]);
    if (code != 0) {
      throw BilibiliAccountException(
        _message(data, "获取用户信息失败"),
        code: code,
        authFailed: code == -101 || code == -111,
      );
    }
    final payload = data["data"];
    if (payload is! Map) {
      throw const BilibiliAccountException("用户信息格式不正确");
    }
    return BilibiliAccountInfo(
      uid: _asInt(payload["mid"]),
      name: payload["uname"]?.toString() ?? "",
    );
  }

  Future<_BilibiliHttpResponse> _get(Uri uri, {String cookie = ""}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        BiliBiliSite.kDefaultUserAgent,
      );
      request.headers.set(
        HttpHeaders.refererHeader,
        "https://www.bilibili.com/",
      );
      if (cookie.isNotEmpty) {
        request.headers.set(HttpHeaders.cookieHeader, cookie);
      }
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      dynamic decoded;
      try {
        decoded = json.decode(body);
      } catch (_) {
        throw const BilibiliAccountException("B站返回了无法识别的内容");
      }
      if (decoded is! Map) {
        throw const BilibiliAccountException("B站返回的数据格式不正确");
      }

      final cookies = <String>[];
      response.headers.forEach((name, values) {
        if (name.toLowerCase() != HttpHeaders.setCookieHeader) {
          return;
        }
        for (final value in values) {
          final item = value.split(";").first.trim();
          if (item.isNotEmpty) {
            cookies.add(item);
          }
        }
      });

      return _BilibiliHttpResponse(
        data: Map<String, dynamic>.from(decoded),
        cookies: cookies,
      );
    } on BilibiliAccountException {
      rethrow;
    } on SocketException catch (e) {
      throw BilibiliAccountException("网络连接失败：${e.message}");
    } catch (e) {
      throw BilibiliAccountException("请求B站失败：$e");
    } finally {
      client.close(force: true);
    }
  }

  String _mergeCookies(Iterable<String> cookies) {
    final values = <String, String>{};
    for (final item in cookies) {
      final index = item.indexOf("=");
      if (index <= 0) {
        continue;
      }
      values[item.substring(0, index)] = item.substring(index + 1);
    }
    return values.entries.map((item) => "${item.key}=${item.value}").join("; ");
  }

  void _addCookieString(Map<String, String> values, String cookie) {
    if (cookie.isEmpty) {
      return;
    }
    for (final item in cookie.split(";")) {
      final text = item.trim();
      final index = text.indexOf("=");
      if (index <= 0) {
        continue;
      }
      values[text.substring(0, index)] = text.substring(index + 1);
    }
  }

  /// 从扫码登录成功跳转 URL 中提取 Cookie，供测试验证解码行为。
  String cookieFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.query.isEmpty) {
      return "";
    }
    const keys = {
      "SESSDATA",
      "bili_jct",
      "DedeUserID",
      "DedeUserID__ckMd5",
      "sid",
    };
    final values = <String, String>{};
    for (final match in RegExp(
      r"(?:^|&)([^=&]+)=([^&]*)",
    ).allMatches(uri.query)) {
      final key = _decodeCookiePart(match.group(1)!);
      if (keys.contains(key)) {
        values[key] = _decodeCookiePart(match.group(2)!);
      }
    }
    return values.entries.map((item) => "${item.key}=${item.value}").join("; ");
  }

  String _decodeCookiePart(String value) {
    try {
      return Uri.decodeComponent(value);
    } catch (_) {
      return value;
    }
  }

  int _asInt(dynamic value) {
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? "") ?? 0;
  }

  String _message(Map<String, dynamic> data, String fallback) {
    final message = data["message"]?.toString() ?? "";
    return message.isEmpty || message == "0" ? fallback : message;
  }
}

class _BilibiliHttpResponse {
  const _BilibiliHttpResponse({required this.data, required this.cookies});

  final Map<String, dynamic> data;
  final List<String> cookies;
}
