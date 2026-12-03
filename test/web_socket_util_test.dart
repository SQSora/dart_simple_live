import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_core/src/common/web_socket_util.dart';

void main() {
  test('closing while connecting does not start a new session', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final sockets = <WebSocket>[];
    final subscription = server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
    });

    var readyCount = 0;
    final utils = WebScoketUtils(
      url: "ws://127.0.0.1:${server.port}",
      heartBeatTime: 100,
      onReady: () => readyCount += 1,
    );

    utils.connect();
    utils.close();

    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(utils.status, SocketStatus.closed);
    expect(readyCount, 0);

    for (final socket in sockets) {
      await socket.close();
    }
    await subscription.cancel();
    await server.close(force: true);
  });

  test('normal connection becomes ready', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final sockets = <WebSocket>[];
    final subscription = server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
    });

    final ready = Completer<void>();
    final utils = WebScoketUtils(
      url: "ws://127.0.0.1:${server.port}",
      heartBeatTime: 100,
      onReady: () {
        if (!ready.isCompleted) {
          ready.complete();
        }
      },
    );

    utils.connect();
    await ready.future.timeout(const Duration(seconds: 2));
    expect(utils.status, SocketStatus.connected);
    utils.close();

    for (final socket in sockets) {
      await socket.close();
    }
    await subscription.cancel();
    await server.close(force: true);
  });
}
