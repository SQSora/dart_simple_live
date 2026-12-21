import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/background_playback_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

class _FakePlayback extends LivePlaybackController {
  _FakePlayback({
    required super.site,
    required super.roomId,
    required super.repository,
  }) : super(createPlayer: false);

  bool _playing = false;

  @override
  bool get playing => _playing;

  @override
  bool get notLive => false;

  @override
  String? get error => null;

  void setPlaying(bool value) {
    if (_playing == value) {
      return;
    }
    _playing = value;
    notifyListeners();
  }

  @override
  void togglePlay() {
    setPlaying(!_playing);
  }
}

void main() {
  setUpAll(() async {
    await initTestHive();
  });

  setUp(() async {
    await clearTestData();
  });

  tearDownAll(() async {
    await closeTestHive();
  });

  test("background playback starts, updates pause and stops", () async {
    final fixture = _createFixture();
    final platform = fixture.platform;
    final playback = fixture.playback;

    playback.setPlaying(true);
    await fixture.controller.sync();

    expect(platform.startCount, 1);
    expect(platform.lastTitle, "测试直播间");
    expect(platform.lastPlaying, isTrue);

    playback.setPlaying(false);
    await fixture.controller.sync();

    expect(platform.updateCount, 1);
    expect(platform.lastPlaying, isFalse);
    expect(platform.stopCount, 0);

    fixture.controller.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(platform.stopCount, 1);

    fixture.dispose();
  });

  test("disabling background playback stops the service", () async {
    final fixture = _createFixture();
    final platform = fixture.platform;

    fixture.playback.setPlaying(true);
    await fixture.controller.sync();
    expect(platform.startCount, 1);

    LiveRoomSettingsStore.instance.setBackgroundPlayback(false);
    await fixture.controller.sync();

    expect(platform.stopCount, 1);
    expect(platform.updateCount, 0);

    fixture.dispose();
  });

  test("notification permission denial prevents service start", () async {
    var denied = 0;
    final fixture = _createFixture(
      notificationGranted: false,
      onNotificationPermissionDenied: () {
        denied += 1;
      },
    );
    final platform = fixture.platform;

    fixture.playback.setPlaying(true);
    await fixture.controller.sync();

    expect(platform.startCount, 0);
    expect(denied, 1);

    fixture.dispose();
  });

  test("notification commands control playback", () async {
    final fixture = _createFixture();
    final platform = fixture.platform;

    fixture.playback.setPlaying(true);
    await fixture.controller.sync();
    expect(platform.startCount, 1);

    platform.emitCommand("pause");
    await Future<void>.delayed(Duration.zero);
    expect(fixture.playback.playing, isFalse);
    await fixture.controller.sync();
    expect(platform.lastPlaying, isFalse);

    platform.emitCommand("play");
    await Future<void>.delayed(Duration.zero);
    expect(fixture.playback.playing, isTrue);

    platform.emitCommand("stop");
    await Future<void>.delayed(Duration.zero);
    expect(fixture.playback.playing, isFalse);
    expect(platform.stopCount, greaterThanOrEqualTo(1));

    fixture.dispose();
  });

  test("system audio pause command pauses and resumes PiP playback", () async {
    final fixture = _createFixture();
    final platform = fixture.platform;
    final playback = fixture.playback;

    playback.setPlaying(true);
    await fixture.controller.sync();
    expect(platform.startCount, 1);

    platform.emitCommand("systemAudioBegin");
    await Future<void>.delayed(Duration.zero);
    expect(playback.playing, isFalse);
    await fixture.controller.sync();

    platform.emitCommand("systemAudioEnd");
    await Future<void>.delayed(Duration.zero);
    expect(playback.playing, isTrue);

    fixture.dispose();
  });

  test("system audio end does not resume a manual pause", () async {
    final fixture = _createFixture();
    final platform = fixture.platform;
    final playback = fixture.playback;

    playback.setPlaying(true);
    await fixture.controller.sync();

    platform.emitCommand("systemAudioBegin");
    await Future<void>.delayed(Duration.zero);
    expect(playback.playing, isFalse);

    // 用户在语音期间手动继续播放，随后语音结束不能再反向暂停。
    playback.setPlaying(true);
    await fixture.controller.sync();
    platform.emitCommand("systemAudioEnd");
    await Future<void>.delayed(Duration.zero);
    expect(playback.playing, isTrue);

    // 用户主动暂停后，系统音频结束不能把直播恢复。
    playback.setPlaying(false);
    await fixture.controller.sync();
    platform.emitCommand("systemAudioBegin");
    await Future<void>.delayed(Duration.zero);
    platform.emitCommand("systemAudioEnd");
    await Future<void>.delayed(Duration.zero);
    expect(playback.playing, isFalse);

    fixture.dispose();
  });
}

class _Fixture {
  _Fixture({
    required this.playback,
    required this.viewModel,
    required this.platform,
    required this.controller,
  });

  final _FakePlayback playback;
  final LiveRoomViewModel viewModel;
  final FakeBackgroundPlaybackPlatform platform;
  final BackgroundPlaybackController controller;

  void dispose() {
    controller.dispose();
    viewModel.dispose();
    playback.dispose();
  }
}

_Fixture _createFixture({
  bool notificationGranted = true,
  void Function()? onNotificationPermissionDenied,
}) {
  final site = Sites.allSites["bilibili"]!;
  final repository = FakeLiveRoomRepository(site: site);
  final playback = _FakePlayback(
    site: site,
    roomId: "test_room",
    repository: repository,
  );
  final viewModel = LiveRoomViewModel(
    site: site,
    room: LiveRoomItem(
      roomId: "test_room",
      title: "测试直播间",
      cover: "",
      userName: "测试主播",
    ),
    playback: playback,
    repository: repository,
    autoLoad: false,
    trackVisit: false,
    autoExitStore: AutoExitSettingsStore.instance,
    settingsStore: DanmakuSettingsStore.instance,
    liveSettingsStore: LiveRoomSettingsStore.instance,
  );
  final platform = FakeBackgroundPlaybackPlatform()
    ..notificationGranted = notificationGranted;
  final controller = BackgroundPlaybackController(
    playback: playback,
    viewModel: viewModel,
    settings: LiveRoomSettingsStore.instance,
    platform: platform,
    onNotificationPermissionDenied: onNotificationPermissionDenied,
  );
  return _Fixture(
    playback: playback,
    viewModel: viewModel,
    platform: platform,
    controller: controller,
  );
}
