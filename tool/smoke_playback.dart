import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/data/live_room_repository.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_core/simple_live_core.dart';

/// 本地播放冒烟入口：
/// fvm flutter run -d windows -t tool/smoke_playback.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const SmokeApp());
}

class SmokeApp extends StatefulWidget {
  const SmokeApp({super.key});

  @override
  State<SmokeApp> createState() => _SmokeAppState();
}

class _SmokeAppState extends State<SmokeApp> {
  late final Site _site;
  late final LiveRoomRepository _repository;
  late final LivePlaybackController _playback;
  Timer? _logTimer;
  Timer? _screenshotTimer;
  LiveDanmaku? _danmaku;

  @override
  void initState() {
    super.initState();
    final siteId = const String.fromEnvironment(
      "SITE",
      defaultValue: Constant.kDouyu,
    );
    final roomId = const String.fromEnvironment(
      "ROOM",
      defaultValue: "9999",
    );
    _site = Sites.allSites[siteId]!;
    _repository = SiteLiveRoomRepository(_site);
    _playback = LivePlaybackController(
      site: _site,
      roomId: roomId,
      repository: _repository,
    );
    _playback.addListener(_log);
    _logTimer = Timer.periodic(const Duration(seconds: 2), (_) => _log());
    _load(roomId);
  }

  Future<void> _load(String roomId) async {
    try {
      final detail = await _repository.getRoomDetail(roomId);
      debugPrint(
        "SMOKE detail room=${detail.roomId} title=${detail.title} "
        "status=${detail.status} isRecord=${detail.isRecord} "
        "online=${detail.online} danmaku=${detail.danmakuData != null}",
      );
      await _playback.attach(detail);
      debugPrint(
        "SMOKE attach done qualities=${_playback.qualities.length} "
        "current=${_playback.qualityLabel} lines=${_playback.lines.length}",
      );

      final danmakuArgs = detail.danmakuData;
      if (danmakuArgs != null) {
        final danmaku = _repository.createDanmaku();
        _danmaku = danmaku;
        danmaku.onMessage = (message) {
          if (message.type == LiveMessageType.chat) {
            debugPrint("SMOKE danmaku ${message.userName}: ${message.message}");
          } else if (message.type == LiveMessageType.online) {
            debugPrint("SMOKE online ${message.data}");
          }
        };
        danmaku.onReady = () => debugPrint("SMOKE danmaku ready");
        danmaku.onClose = (message) =>
            debugPrint("SMOKE danmaku close: $message");
        unawaited(danmaku.start(danmakuArgs));
      }

      _screenshotTimer = Timer(const Duration(seconds: 6), () async {
        final data = await _playback.player?.screenshot(format: 'image/png');
        if (data == null) {
          debugPrint("SMOKE screenshot null");
          return;
        }
        final file = File(
          "${Directory.systemTemp.path}/simple_live_smoke.png",
        );
        await file.writeAsBytes(data);
        debugPrint("SMOKE screenshot ${file.path} ${data.length}");
      });
    } catch (e, stack) {
      debugPrint("SMOKE load failed: $e\n$stack");
    }
  }

  void _log() {
    debugPrint(
      "SMOKE state playing=${_playback.playing} "
      "loading=${_playback.loading} buffering=${_playback.buffering} "
      "pos=${_playback.player?.state.position.inSeconds} "
      "error=${_playback.error} url=${_playback.currentUrl}",
    );
  }

  @override
  void dispose() {
    _logTimer?.cancel();
    _screenshotTimer?.cancel();
    _danmaku?.stop();
    _playback
      ..removeListener(_log)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: _playback.videoController == null
                ? const CircularProgressIndicator()
                : Video(
                    controller: _playback.videoController!,
                    controls: (_) => const SizedBox.shrink(),
                    wakelock: false,
                  ),
          ),
        ),
      ),
    );
  }
}
