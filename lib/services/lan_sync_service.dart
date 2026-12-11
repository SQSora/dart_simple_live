import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/services/app_config_package.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/data_package_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';

class LanSyncDevice {
  final String id;
  final String name;
  final String address;
  final int port;
  final String type;

  const LanSyncDevice({
    required this.id,
    required this.name,
    required this.address,
    required this.port,
    required this.type,
  });
}

/// 同一局域网内的数据同步：UDP 发现设备，HTTP 传输数据。
///
/// 服务采用页面级生命周期：局域网同步页面打开时启动，退出页面时停止。
/// UDP 与 HTTP 的字段、端口和同步接口保持与原版 Simple Live 一致，
/// 以便两边的设备可以互相发现并同步关注、标签、观看记录和哔哩哔哩账号。
class LanSyncService extends ChangeNotifier {
  LanSyncService._();

  static final LanSyncService instance = LanSyncService._();

  static const int udpPort = 23235;
  static const int httpPort = 23234;
  static const String appVersion = "1.0.0";

  final String _deviceId =
      "${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}"
      "${Random().nextInt(1 << 32).toRadixString(36)}";
  final List<LanSyncDevice> _devices = [];
  final List<String> _localAddresses = [];

  HttpServer? _server;
  RawDatagramSocket? _udp;
  Timer? _broadcastTimer;
  Future<void>? _starting;
  int _startToken = 0;
  bool _running = false;
  String? _error;
  String _pairingCode = _newPairingCode();
  static const int _maxBodyBytes = 5 * 1024 * 1024;

  final StreamController<String> _receipts =
      StreamController<String>.broadcast();
  final Map<String, String> _pendingReceipts = <String, String>{};
  Timer? _receiptTimer;

  List<LanSyncDevice> get devices => List.unmodifiable(_devices);
  List<String> get localAddresses => List.unmodifiable(_localAddresses);
  bool get running => _running;
  String? get error => _error;

  /// 接收同步数据成功后的提示，页面据此弹轻提示。
  Stream<String> get receipts => _receipts.stream;

  /// 配置和账号同步需要对方设备上显示的配对码。
  String get pairingCode => _pairingCode;

  static String _newPairingCode() {
    return (Random.secure().nextInt(9000) + 1000).toString();
  }

  String _deviceName = "Simple Live";

  String get deviceName => _deviceName;

  /// Android / iOS 的 `Platform.localHostname` 固定返回 "localhost"，
  /// 这里优先取设备机型；桌面端继续用系统主机名。
  Future<String> _resolveDeviceName() async {
    if (Platform.isAndroid) {
      try {
        final model = (await DeviceInfoPlugin().androidInfo).model.trim();
        if (model.isNotEmpty) {
          return model;
        }
      } catch (_) {
        // 插件不可用时退回通用名称。
      }
      return "Android 设备";
    }
    if (Platform.isIOS) {
      try {
        final info = await DeviceInfoPlugin().iosInfo;
        final name = info.name.trim();
        if (name.isNotEmpty) {
          return name;
        }
        final model = info.model.trim();
        if (model.isNotEmpty) {
          return model;
        }
      } catch (_) {
        // 插件不可用时退回通用名称。
      }
      return "iPhone";
    }
    final host = Platform.localHostname.trim();
    if (host.isEmpty || host.toLowerCase() == "localhost") {
      return "Simple Live";
    }
    return host;
  }

  Future<void> start() async {
    if (_running) {
      return;
    }
    final current = _starting;
    if (current != null) {
      await current;
      return;
    }

    final future = _startInternal();
    _starting = future;
    try {
      await future;
    } finally {
      if (identical(_starting, future)) {
        _starting = null;
      }
    }
  }

  Future<void> _startInternal() async {
    final token = ++_startToken;
    _pairingCode = _newPairingCode();
    _error = null;
    final resolvedName = await _resolveDeviceName();
    if (token != _startToken) {
      return;
    }
    _deviceName = resolvedName;
    HttpServer? server;
    RawDatagramSocket? udp;
    try {
      server = await HttpServer.bind(InternetAddress.anyIPv4, httpPort);
      if (token != _startToken) {
        await server.close(force: true);
        return;
      }
      _server = server;
      server.listen(_handleRequest);

      final addresses = await _getLocalAddresses();
      if (token != _startToken) {
        if (identical(_server, server)) {
          _server = null;
        }
        await server.close(force: true);
        return;
      }
      _localAddresses
        ..clear()
        ..addAll(addresses);

      udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, udpPort);
      if (token != _startToken) {
        udp.close();
        if (identical(_server, server)) {
          _server = null;
        }
        await server.close(force: true);
        return;
      }
      udp.broadcastEnabled = true;
      udp.listen(_handleDatagram);
      _udp = udp;

      _running = true;
      _sendHello();
      _sendInfo(_broadcastAddress);
      var tick = 0;
      _broadcastTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        _sendInfo(_broadcastAddress);
        tick += 1;
        if (tick % 3 == 0) {
          // 周期性 hello 让防火墙/NAT 状态下的设备也能主动触发对方回包。
          _sendHello();
        }
      });
      notifyListeners();
    } catch (e) {
      udp?.close();
      if (identical(_udp, udp)) {
        _udp = null;
      }
      if (identical(_server, server)) {
        _server = null;
      }
      await server?.close(force: true);
      if (token == _startToken) {
        _running = false;
        _broadcastTimer?.cancel();
        _broadcastTimer = null;
        _error = _formatStartError(e);
        notifyListeners();
      }
    }
  }

  String _formatStartError(Object error) {
    if (error is SocketException) {
      final code = error.osError?.errorCode;
      if (code == 48 ||
          code == 98 ||
          code == 10048 ||
          error.message.toLowerCase().contains("address already in use")) {
        return "同步端口 23234/23235 已被占用，请关闭其他 Simple Live 实例或占用端口的程序。";
      }
    }
    return error.toString();
  }

  Future<void> stop() async {
    _startToken++;
    _starting = null;
    _broadcastTimer?.cancel();
    _broadcastTimer = null;
    _receiptTimer?.cancel();
    _receiptTimer = null;
    _pendingReceipts.clear();
    final wasRunning = _running;
    _running = false;
    _udp?.close();
    _udp = null;
    final server = _server;
    _server = null;
    await server?.close(force: true);
    _devices.clear();
    if (wasRunning) {
      notifyListeners();
    }
  }

  void refreshDevices() {
    _devices.clear();
    notifyListeners();
    _sendHello();
  }

  Future<List<String>> _getLocalAddresses() async {
    final result = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          if (address.isLoopback ||
              address.isLinkLocal ||
              address.address.startsWith("169.254.")) {
            continue;
          }
          result.add(address.address);
        }
      }
    } catch (_) {
      // 获取不到地址时仍然启动服务，只影响界面展示。
    }
    return result;
  }

  InternetAddress get _broadcastAddress => InternetAddress("255.255.255.255");

  void _handleDatagram(RawSocketEvent event) {
    if (event != RawSocketEvent.read) {
      return;
    }
    while (true) {
      final datagram = _udp?.receive();
      if (datagram == null) {
        return;
      }
      _handleDatagramData(datagram);
    }
  }

  void _handleDatagramData(Datagram datagram) {
    try {
      final data = json.decode(utf8.decode(datagram.data));
      if (data is! Map || data["id"] == _deviceId) {
        return;
      }
      if (data["type"] == "hello") {
        // 同时单播和广播回复：单播用于同一网卡直连，广播兼容原项目和多网卡场景。
        _sendInfo(datagram.address);
        _sendInfo(_broadcastAddress);
        return;
      }
      // 原版把平台名直接放在 type 中，且不携带 port；这里同时兼容。
      final type = (data["platform"] ?? data["type"])?.toString() ?? "";
      final name = data["name"]?.toString().trim() ?? "";
      final device = LanSyncDevice(
        id: data["id"]?.toString() ?? "",
        name: name.isEmpty ? "未知设备" : name,
        address: datagram.address.address,
        port: int.tryParse(data["port"]?.toString() ?? "") ?? httpPort,
        type: type,
      );
      if (device.id.isEmpty) {
        return;
      }
      final index = _devices.indexWhere((item) => item.id == device.id);
      if (index == -1) {
        _devices.add(device);
      } else {
        _devices[index] = device;
      }
      notifyListeners();
    } catch (_) {
      // 忽略局域网内其他程序发来的非法 UDP 数据。
    }
  }

  void _sendHello() {
    _send({"id": _deviceId, "type": "hello"});
  }

  void _sendInfo(InternetAddress address) {
    _send({
      "id": _deviceId,
      "type": Platform.operatingSystem,
      "name": deviceName,
      "platform": Platform.operatingSystem,
      "port": httpPort,
    }, address: address);
  }

  void _send(Map<String, dynamic> data, {InternetAddress? address}) {
    final udp = _udp;
    if (udp == null) {
      return;
    }
    final target = address ?? _broadcastAddress;
    udp.send(utf8.encode(json.encode(data)), target, udpPort);
  }

  /// 一次同步会连续请求多个接口，这里做短防抖合并成一条提示，
  /// 避免接收端连续弹出的轻提示互相顶掉。
  void _queueReceipt(String label, String text) {
    _pendingReceipts[label] = text;
    _receiptTimer?.cancel();
    _receiptTimer = Timer(const Duration(milliseconds: 600), _flushReceipts);
  }

  void _flushReceipts() {
    _receiptTimer = null;
    if (_pendingReceipts.isEmpty) {
      return;
    }
    final detail = _pendingReceipts.values.join("、");
    _pendingReceipts.clear();
    if (!_receipts.isClosed) {
      _receipts.add("已接收同步：$detail");
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method == "GET" && request.uri.path == "/info") {
        await _json(response, {
          "id": _deviceId,
          "type": Platform.operatingSystem,
          "name": deviceName,
          "version": appVersion,
          "address": _localAddresses.isNotEmpty ? _localAddresses.first : "",
          "port": httpPort,
          "platform": Platform.operatingSystem,
          "addresses": _localAddresses,
        });
        return;
      }

      if (request.method == "POST") {
        final path = request.uri.path;
        final needsPairing =
            path == "/sync/config" || path == "/sync/account/bilibili";
        if (needsPairing &&
            request.uri.queryParameters["code"] != _pairingCode) {
          response.statusCode = HttpStatus.forbidden;
          await _json(response, {
            "status": false,
            "message": "配对码不正确，请在对方设备上查看配对码",
          });
          return;
        }
        final overlay = request.uri.queryParameters["overlay"] == "1";
        if (request.uri.path == "/sync/follow") {
          final items = await _readArray(request);
          if (overlay) {
            await DBService.instance.followBox.clear();
          }
          for (final item in items) {
            await DBService.instance.addFollow(FollowUser.fromJson(item));
          }
          FollowService.instance.load();
          if (items.isNotEmpty) {
            unawaited(FollowService.instance.refreshStatuses());
          }
          _queueReceipt("follow", "关注 ${items.length} 条");
          await _success(response);
          return;
        }
        if (request.uri.path == "/sync/tag") {
          final items = await _readArray(request);
          if (overlay) {
            await DBService.instance.tagBox.clear();
          }
          for (final item in items) {
            await DBService.instance.mergeFollowTag(
              FollowUserTag.fromJson(item),
            );
          }
          FollowService.instance.load();
          _queueReceipt("tag", "关注标签 ${items.length} 个");
          await _success(response);
          return;
        }
        if (request.uri.path == "/sync/history") {
          final items = await _readArray(request);
          if (overlay) {
            await DBService.instance.historyBox.clear();
          }
          for (final item in items) {
            final history = History.fromJson(item);
            final existing = DBService.instance.getHistory(history.id);
            if (existing != null &&
                existing.updateTime.isAfter(history.updateTime)) {
              continue;
            }
            await DBService.instance.addOrUpdateHistory(history);
          }
          HistoryService.instance.reload();
          _queueReceipt("history", "观看记录 ${items.length} 条");
          await _success(response);
          return;
        }
        if (request.uri.path == "/sync/account/bilibili") {
          final data = await _readObject(request);
          final cookie = data["cookie"]?.toString().trim() ?? "";
          final account = BilibiliAccountService.instance;
          if (cookie.isEmpty) {
            await account.logout(clearWebCookies: false);
          } else {
            await account.setCookie(cookie);
            unawaited(account.refreshUserInfo());
          }
          _queueReceipt(
            "account",
            cookie.isEmpty ? "哔哩哔哩账号（已退出）" : "哔哩哔哩账号",
          );
          await _success(response);
          return;
        }
        if (request.uri.path == "/sync/config") {
          final data = await _readObject(request);
          await AppConfigPackage.apply(data);
          _queueReceipt("config", "配置");
          await _success(response);
          return;
        }
      }

      response.statusCode = HttpStatus.notFound;
      await _json(response, {"status": false, "message": "not found"});
    } catch (e) {
      // 与原版一致：同步失败也返回 200，由 status 字段表达结果。
      await _json(response, {"status": false, "message": e.toString()});
    }
  }

  Future<String> _readBody(HttpRequest request) async {
    final builder = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in request) {
      total += chunk.length;
      if (total > _maxBodyBytes) {
        throw const FormatException("同步数据过大");
      }
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes());
  }

  Future<List<Map<String, dynamic>>> _readArray(HttpRequest request) async {
    final body = await _readBody(request);
    final decoded = json.decode(body);
    if (decoded is! List) {
      throw const FormatException("同步数据格式不正确");
    }
    return decoded.map((item) {
      if (item is! Map) {
        throw const FormatException("同步数据格式不正确");
      }
      return Map<String, dynamic>.from(item);
    }).toList();
  }

  Future<Map<String, dynamic>> _readObject(HttpRequest request) async {
    final body = await _readBody(request);
    final decoded = json.decode(body);
    if (decoded is! Map) {
      throw const FormatException("同步数据格式不正确");
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> _success(HttpResponse response) {
    return _json(response, {"status": true, "message": "success"});
  }

  Future<void> _json(HttpResponse response, Map<String, dynamic> data) async {
    response.headers.contentType = ContentType(
      "application",
      "json",
      charset: "utf-8",
    );
    response.write(json.encode(data));
    await response.close();
  }

  Future<LanSyncDevice> fetchDeviceInfo(
    String address, {
    int port = httpPort,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client.getUrl(
        Uri.parse("http://$address:$port/info"),
      );
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      if (response.statusCode != HttpStatus.ok) {
        throw Exception("无法连接设备");
      }
      final data = json.decode(body);
      if (data is! Map) {
        throw Exception("设备信息格式不正确");
      }
      return LanSyncDevice(
        id: data["id"]?.toString() ?? "",
        name: data["name"]?.toString() ?? "未知设备",
        address: address,
        port: int.tryParse(data["port"]?.toString() ?? "") ?? port,
        type: (data["type"] ?? data["platform"])?.toString() ?? "",
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<DataApplyResult> sendData(
    LanSyncDevice device,
    AppDataPackage package, {
    required bool overlay,
    String pairingCode = "",
  }) async {
    final needsPairing =
        package.bilibiliCookie.isNotEmpty || package.config.isNotEmpty;
    if (needsPairing && pairingCode.trim().isEmpty) {
      throw Exception("同步配置或账号需要输入对方设备上的配对码");
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      if (package.follows.isNotEmpty) {
        await _post(
          client,
          device,
          "/sync/follow",
          package.follows.map((item) => item.toJson()).toList(),
          overlay: overlay,
        );
      }
      if (package.tags.isNotEmpty) {
        await _post(
          client,
          device,
          "/sync/tag",
          package.tags.map((item) => item.toJson()).toList(),
          overlay: overlay,
        );
      }
      if (package.histories.isNotEmpty) {
        await _post(
          client,
          device,
          "/sync/history",
          package.histories.map((item) => item.toJson()).toList(),
          overlay: overlay,
        );
      }
      if (package.bilibiliCookie.isNotEmpty) {
        await _post(client, device, "/sync/account/bilibili", {
          "cookie": package.bilibiliCookie,
        }, pairingCode: pairingCode);
      }
      var configSynced = false;
      String? configError;
      if (package.config.isNotEmpty) {
        try {
          await _post(
            client,
            device,
            "/sync/config",
            package.config,
            pairingCode: pairingCode,
          );
          configSynced = true;
        } catch (e) {
          configError = e.toString();
        }
      }
      return DataApplyResult(
        follows: package.follows.length,
        tags: package.tags.length,
        histories: package.histories.length,
        bilibiliAccount: package.bilibiliCookie.isNotEmpty,
        config: configSynced,
        configError: configError,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _post(
    HttpClient client,
    LanSyncDevice device,
    String path,
    Object data, {
    bool? overlay,
    String? pairingCode,
  }) async {
    final query = <String, String>{};
    if (overlay != null) {
      query["overlay"] = overlay ? "1" : "0";
    }
    if (pairingCode != null && pairingCode.isNotEmpty) {
      query["code"] = pairingCode;
    }
    final uri = Uri.parse(
      "http://${device.address}:${device.port}$path",
    ).replace(queryParameters: query.isEmpty ? null : query);
    final request = await client.postUrl(uri);
    request.headers.contentType = ContentType.json;
    request.write(json.encode(data));
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    dynamic result;
    try {
      result = json.decode(body);
    } catch (_) {
      throw Exception("同步失败：对方返回了无法识别的内容");
    }
    if (result is! Map || result["status"] != true) {
      final message = result is Map ? result["message"]?.toString() : null;
      throw Exception(message == null || message.isEmpty ? "同步失败" : message);
    }
  }
}
