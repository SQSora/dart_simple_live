import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/playback/flv_parser.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/playback/local_flv_proxy.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'flv_parser_test.dart' show buildFlvHeader, buildFlvTag;
import 'test_helpers.dart';

class _DynamicDouyuRepository extends FakeLiveRoomRepository {
  _DynamicDouyuRepository({
    required super.site,
    required this.onGetPlayUrls,
    super.detail,
  });

  final LivePlayUrl Function(int callIndex) onGetPlayUrls;
  int getPlayUrlsCalls = 0;

  @override
  Future<LivePlayUrl> getPlayUrls(
    LiveRoomDetail detail,
    LivePlayQuality quality,
  ) async {
    final result = onGetPlayUrls(getPlayUrlsCalls);
    getPlayUrlsCalls += 1;
    return result;
  }
}

class _ShortLivedFlvServer {
  _ShortLivedFlvServer({required this.totalFrames});

  final int totalFrames;
  HttpServer? _server;
  int _lastIssuedFrame = 0;
  int _connections = 0;

  int get port => _server!.port;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((request) {
      unawaited(_handle(request));
    });
  }

  Future<void> _handle(HttpRequest request) async {
    _connections += 1;
    final response = request.response;
    response.statusCode = HttpStatus.ok;
    response.headers.set(HttpHeaders.contentTypeHeader, 'video/x-flv');
    response.bufferOutput = false;

    const gop = 5;
    var frame = _connections == 1 ? 0 : ((_lastIssuedFrame ~/ gop) * gop);
    var sent = 0;

    response.add(buildFlvHeader());
    response.add(buildFlvTag(type: 18, timestamp: 0, payload: [0x02, 0x00]));
    response.add(buildFlvTag(type: 8, timestamp: 10, payload: [0xAF, 0x00, 1]));
    response.add(
      buildFlvTag(type: 9, timestamp: 10, payload: [0x17, 0x00, 0, 0, 0, 1]),
    );

    final timer = Timer.periodic(const Duration(milliseconds: 25), (t) async {
      if (sent >= 20 || frame >= totalFrames) {
        t.cancel();
        await response.close().catchError((_) {});
        return;
      }
      final ts = 5000 + frame * 33;
      final isKey = frame % gop == 0;
      try {
        response.add(
          buildFlvTag(
            type: 9,
            timestamp: ts,
            payload: [isKey ? 0x17 : 0x27, 0x01, 0, 0, 0, frame],
          ),
        );
      } catch (_) {
        t.cancel();
        return;
      }
      if (frame > _lastIssuedFrame) {
        _lastIssuedFrame = frame;
      }
      frame += 1;
      sent += 1;
    });

    unawaited(
      response.done.then((_) => timer.cancel(), onError: (_) => timer.cancel()),
    );
  }

  Future<void> close() async {
    await _server?.close(force: true);
  }
}

void main() {
  final site = Sites.supportSites.first;
  final douyuSite = Sites.allSites[Constant.kDouyu]!;

  test('loads qualities, lines and current url', () async {
    final repository = FakeLiveRoomRepository(site: site);
    final controller = LivePlaybackController(
      site: site,
      roomId: "test_room",
      repository: repository,
      createPlayer: false,
    );
    addTearDown(controller.dispose);

    await controller.attach(repository.detail);

    expect(controller.notLive, isFalse);
    expect(controller.qualities.length, 3);
    expect(controller.lines.single, "https://example.com/test.flv");
    expect(controller.currentUrl, "https://example.com/test.flv");
    expect(controller.error, isNull);
  });

  test('keeps the old stream when a quality has no urls', () async {
    final repository = FakeLiveRoomRepository(site: site);
    final controller = LivePlaybackController(
      site: site,
      roomId: "test_room",
      repository: repository,
      createPlayer: false,
    );
    addTearDown(controller.dispose);

    await controller.attach(repository.detail);
    final oldQuality = controller.currentQuality;
    final oldUrl = controller.currentUrl;

    repository.playUrl = LivePlayUrl(urls: const []);
    await controller.selectQuality(2);

    expect(controller.currentQuality, oldQuality);
    expect(controller.currentUrl, oldUrl);
    expect(controller.error, isNotNull);
  });

  test('marks an offline room as not live', () async {
    final repository = FakeLiveRoomRepository(
      site: site,
      detail: LiveRoomDetail(
        roomId: "offline",
        title: "离线直播间",
        cover: "",
        userName: "主播",
        userAvatar: "",
        online: 0,
        status: false,
        url: "https://live.bilibili.com/offline",
      ),
    );
    final controller = LivePlaybackController(
      site: site,
      roomId: "offline",
      repository: repository,
      createPlayer: false,
    );
    addTearDown(controller.dispose);

    await controller.attach(repository.detail);

    expect(controller.notLive, isTrue);
    expect(controller.qualities, isEmpty);
    expect(controller.lines, isEmpty);
  });

  test('plays a replay room', () async {
    final repository = FakeLiveRoomRepository(
      site: site,
      detail: LiveRoomDetail(
        roomId: "replay",
        title: "轮播直播间",
        cover: "",
        userName: "主播",
        userAvatar: "",
        online: 0,
        status: false,
        isRecord: true,
        url: "https://live.bilibili.com/replay",
      ),
    );
    final controller = LivePlaybackController(
      site: site,
      roomId: "replay",
      repository: repository,
      createPlayer: false,
    );
    addTearDown(controller.dispose);

    await controller.attach(repository.detail);

    expect(controller.notLive, isFalse);
    expect(controller.qualities.length, 3);
    expect(controller.lines, isNotEmpty);
    expect(controller.error, isNull);
  });

  test('shouldUseSeamlessFlvProxy matches only live expiring Douyu FLV', () {
    expect(
      LivePlaybackController.shouldUseSeamlessFlvProxy(
        site: douyuSite,
        url: 'https://cdn.example.com/live/room.flv?wsAuth=abc&expire=300',
        isRecord: false,
        startPosition: null,
      ),
      isTrue,
    );
    expect(
      LivePlaybackController.shouldUseSeamlessFlvProxy(
        site: douyuSite,
        url: 'https://cdn.example.com/live/room.flv?expire=0',
        isRecord: false,
        startPosition: null,
      ),
      isFalse,
    );
    expect(
      LivePlaybackController.shouldUseSeamlessFlvProxy(
        site: douyuSite,
        url: 'https://cdn.example.com/live/room.m3u8?expire=300',
        isRecord: false,
        startPosition: null,
      ),
      isFalse,
    );
    expect(
      LivePlaybackController.shouldUseSeamlessFlvProxy(
        site: douyuSite,
        url: 'https://cdn.example.com/live/room.flv?expire=300',
        isRecord: true,
        startPosition: null,
      ),
      isFalse,
    );
    expect(
      LivePlaybackController.shouldUseSeamlessFlvProxy(
        site: douyuSite,
        url: 'https://cdn.example.com/live/room.flv?expire=300',
        isRecord: false,
        startPosition: const Duration(seconds: 5),
      ),
      isFalse,
    );
    expect(
      LivePlaybackController.shouldUseSeamlessFlvProxy(
        site: site,
        url: 'https://cdn.example.com/live/room.flv?expire=300',
        isRecord: false,
        startPosition: null,
      ),
      isFalse,
    );
  });

  test(
    'Douyu expiring FLV renews silently via local proxy without reopening player',
    () async {
      final server = _ShortLivedFlvServer(totalFrames: 36);
      await server.start();
      addTearDown(server.close);

      final douyuDetail = LiveRoomDetail(
        roomId: '9999',
        title: '斗鱼测试间',
        cover: '',
        userName: '主播',
        userAvatar: '',
        online: 100,
        status: true,
        url: 'https://www.douyu.com/9999',
      );
      final repository = _DynamicDouyuRepository(
        site: douyuSite,
        detail: douyuDetail,
        onGetPlayUrls: (callIndex) => LivePlayUrl(
          urls: [
            'http://127.0.0.1:${server.port}/live/room.flv?expire=300&token=t$callIndex',
          ],
        ),
      );

      final openedUrls = <String>[];
      LocalFlvProxy? createdProxy;
      final observedLoadingDuringPlay = <bool>[];
      final observedBufferingDuringPlay = <bool>[];
      late final LivePlaybackController controller;
      controller = LivePlaybackController(
        site: douyuSite,
        roomId: '9999',
        repository: repository,
        createPlayer: false,
        openMediaOverride: (url, headers) async {
          openedUrls.add(url);
        },
        flvProxyFactory:
            ({
              required initialTarget,
              required resolveNextTarget,
              onTargetSwitched,
            }) {
              createdProxy = LocalFlvProxy(
                initialTarget: initialTarget,
                resolveNextTarget: resolveNextTarget,
                onTargetSwitched: onTargetSwitched,
                refreshIntervalOverride: const Duration(milliseconds: 220),
                handoverTimeout: const Duration(seconds: 3),
                retryDelay: const Duration(milliseconds: 100),
              );
              return createdProxy!;
            },
      );
      addTearDown(controller.dispose);

      await controller.attach(douyuDetail);

      expect(controller.isUsingSeamlessProxy, isTrue);
      expect(openedUrls.length, 1);
      expect(openedUrls.single, controller.seamlessProxyUrl.toString());
      expect(openedUrls.single, startsWith('http://127.0.0.1:'));
      expect(controller.currentUrl, contains('token=t0'));

      void listener() {
        observedLoadingDuringPlay.add(controller.loading);
        observedBufferingDuringPlay.add(controller.buffering);
      }

      controller.addListener(listener);
      addTearDown(() => controller.removeListener(listener));

      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => client.close(force: true));
      final resp = await (await client.getUrl(
        controller.seamlessProxyUrl!,
      )).close();
      final bytes = await resp.fold<List<int>>([], (acc, c) => acc..addAll(c));

      final tags = FlvStreamParser().addChunk(bytes);
      final videoIds = tags
          .where((t) => t.isVideo && t.isMediaData)
          .map((t) => t.payload[5])
          .toList();

      expect(openedUrls.length, 1);
      expect(createdProxy!.handoverCount, greaterThanOrEqualTo(2));
      expect(controller.currentUrl, isNot(contains('token=t0')));
      expect(controller.error, isNull);
      expect(observedLoadingDuringPlay, everyElement(isFalse));
      expect(observedBufferingDuringPlay, everyElement(isFalse));
      expect(videoIds, List<int>.generate(36, (i) => i));

      // switchRoom / selectQuality / dispose 必须关闭代理
      controller.switchRoom(
        site: site,
        roomId: 'other',
        repository: FakeLiveRoomRepository(site: site),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.isUsingSeamlessProxy, isFalse);
      expect(createdProxy!.isClosed, isTrue);
    },
  );

  test('selectQuality and dispose close active seamless proxy', () async {
    final server = _ShortLivedFlvServer(totalFrames: 100);
    await server.start();
    addTearDown(server.close);

    final douyuDetail = LiveRoomDetail(
      roomId: '8888',
      title: '斗鱼测试间2',
      cover: '',
      userName: '主播',
      userAvatar: '',
      online: 100,
      status: true,
      url: 'https://www.douyu.com/8888',
    );
    final repository = _DynamicDouyuRepository(
      site: douyuSite,
      detail: douyuDetail,
      onGetPlayUrls: (callIndex) {
        if (callIndex == 0) {
          return LivePlayUrl(
            urls: [
              'http://127.0.0.1:${server.port}/live/room.flv?expire=300&q=0',
            ],
          );
        }
        return LivePlayUrl(
          urls: ['http://127.0.0.1:${server.port}/live/room.flv?expire=0&q=1'],
        );
      },
    );

    final proxies = <LocalFlvProxy>[];
    final controller = LivePlaybackController(
      site: douyuSite,
      roomId: '8888',
      repository: repository,
      createPlayer: false,
      openMediaOverride: (url, headers) async {},
      flvProxyFactory:
          ({
            required initialTarget,
            required resolveNextTarget,
            onTargetSwitched,
          }) {
            final proxy = LocalFlvProxy(
              initialTarget: initialTarget,
              resolveNextTarget: resolveNextTarget,
              onTargetSwitched: onTargetSwitched,
            );
            proxies.add(proxy);
            return proxy;
          },
    );

    await controller.attach(douyuDetail);
    expect(proxies.length, 1);
    expect(controller.isUsingSeamlessProxy, isTrue);

    await controller.selectQuality(2);
    expect(proxies.first.isClosed, isTrue);
    expect(controller.isUsingSeamlessProxy, isFalse);

    // 再次切回 expire=300 画质后 dispose 关闭代理
    final controller2 = LivePlaybackController(
      site: douyuSite,
      roomId: '8888',
      repository: _DynamicDouyuRepository(
        site: douyuSite,
        detail: douyuDetail,
        onGetPlayUrls: (_) => LivePlayUrl(
          urls: [
            'http://127.0.0.1:${server.port}/live/room.flv?expire=300&q=0',
          ],
        ),
      ),
      createPlayer: false,
      openMediaOverride: (url, headers) async {},
    );
    await controller2.attach(douyuDetail);
    expect(controller2.isUsingSeamlessProxy, isTrue);
    final uri = controller2.seamlessProxyUrl!;
    controller2.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 80));

    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    addTearDown(() => client.close(force: true));
    await expectLater(client.getUrl(uri), throwsA(isA<SocketException>()));
  });
}
