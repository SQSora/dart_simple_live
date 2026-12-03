import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

void main() {
  final site = Sites.supportSites.first;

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
}
