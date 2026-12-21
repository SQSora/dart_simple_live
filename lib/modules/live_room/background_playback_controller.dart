import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/playback/live_playback_controller.dart';
import 'package:simple_live_app/services/background_playback_platform.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';

/// 把 media_kit 的播放状态同步到 Android 的 mediaPlayback 前台服务。
///
/// 服务不持有播放器，只负责系统声明、通知/MediaSession 和 wake lock；
/// 真正的播放仍然在 Flutter 侧的 LivePlaybackController。
class BackgroundPlaybackController {
  BackgroundPlaybackController({
    required this.playback,
    required this.viewModel,
    required this.settings,
    required this.platform,
    this.onNotificationPermissionDenied,
  }) {
    playback.addListener(_onPlaybackChanged);
    viewModel.addListener(_scheduleSync);
    settings.addListener(_scheduleSync);
    _commandSubscription = platform.commands.listen(_handleCommand);
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        _notificationDenied = false;
        _scheduleSync();
      },
    );
    _scheduleSync();
  }

  final LivePlaybackController playback;
  final LiveRoomViewModel viewModel;
  final LiveRoomSettingsStore settings;
  final BackgroundPlaybackPlatform platform;
  final VoidCallback? onNotificationPermissionDenied;

  StreamSubscription<String>? _commandSubscription;
  AppLifecycleListener? _lifecycleListener;
  bool _disposed = false;
  bool _syncing = false;
  bool _syncAgain = false;
  Completer<void>? _syncCompleter;
  bool _serviceStarted = false;
  bool _starting = false;
  bool _notificationDenied = false;
  bool _permissionDeniedNotified = false;
  bool _pausedBySystemAudio = false;

  String? _lastTitle;
  String? _lastSubtitle;
  bool? _lastPlaying;

  void _scheduleSync() {
    unawaited(sync());
  }

  void _onPlaybackChanged() {
    if (playback.playing) {
      _pausedBySystemAudio = false;
    }
    _scheduleSync();
  }

  @visibleForTesting
  Future<void> sync() {
    if (_disposed) {
      return Future.value();
    }
    if (_syncing) {
      _syncAgain = true;
      return _syncCompleter?.future ?? Future.value();
    }
    _syncing = true;
    final completer = Completer<void>();
    _syncCompleter = completer;
    unawaited(_runSyncLoop(completer));
    return completer.future;
  }

  Future<void> _runSyncLoop(Completer<void> completer) async {
    try {
      do {
        _syncAgain = false;
        await _syncOnce();
      } while (_syncAgain && !_disposed);
    } finally {
      _syncing = false;
      _syncCompleter = null;
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  Future<void> _syncOnce() async {
    if (_disposed) {
      return;
    }
    if (!settings.backgroundPlayback) {
      await _stopService();
      return;
    }
    if (playback.notLive || playback.error != null) {
      await _stopService();
      return;
    }
    if (!_serviceStarted) {
      if (!playback.playing) {
        return;
      }
      await _startService();
      return;
    }

    final title = viewModel.title;
    final subtitle = viewModel.userName;
    final playing = playback.playing;
    if (title == _lastTitle &&
        subtitle == _lastSubtitle &&
        playing == _lastPlaying) {
      return;
    }
    _lastTitle = title;
    _lastSubtitle = subtitle;
    _lastPlaying = playing;
    try {
      await platform.update(
        title: title,
        subtitle: subtitle,
        isPlaying: playing,
      );
    } catch (error) {
      debugPrint("BackgroundPlayback update failed: $error");
    }
  }

  Future<void> _startService() async {
    if (_starting || _notificationDenied || _disposed) {
      return;
    }
    _starting = true;
    try {
      final granted = await platform.requestNotificationPermission();
      if (!granted) {
        _notificationDenied = true;
        if (!_permissionDeniedNotified) {
          _permissionDeniedNotified = true;
          onNotificationPermissionDenied?.call();
        }
        return;
      }
      await platform.start(
        title: viewModel.title,
        subtitle: viewModel.userName,
        isPlaying: playback.playing,
      );
      if (_disposed) {
        await platform.stop();
        return;
      }
      _serviceStarted = true;
      _lastTitle = viewModel.title;
      _lastSubtitle = viewModel.userName;
      _lastPlaying = playback.playing;
    } catch (error) {
      debugPrint("BackgroundPlayback start failed: $error");
    } finally {
      _starting = false;
    }
  }

  Future<void> _stopService() async {
    if (!_serviceStarted) {
      return;
    }
    _serviceStarted = false;
    _lastTitle = null;
    _lastSubtitle = null;
    _lastPlaying = null;
    try {
      await platform.stop();
    } catch (error) {
      debugPrint("BackgroundPlayback stop failed: $error");
    }
  }

  Future<bool> pauseForAutoExit() async {
    final wasPlaying = _serviceStarted && playback.playing;
    _pausedBySystemAudio = false;
    if (wasPlaying) {
      try {
        await playback.player?.pause();
      } catch (_) {
        // 播放器已经释放时直接继续停止服务。
      }
    }
    await _stopService();
    return wasPlaying;
  }

  Future<void> resumeAfterAutoExit(bool wasPlaying) async {
    if (!wasPlaying) {
      return;
    }
    try {
      await playback.player?.play();
    } catch (error) {
      debugPrint("BackgroundPlayback resume failed: $error");
    }
    _scheduleSync();
  }

  Future<void> openNotificationSettings() {
    return platform.openNotificationSettings();
  }

  void _handleCommand(String command) {
    switch (command) {
      case "play":
        if (!playback.playing && playback.error == null) {
          playback.togglePlay();
        }
        break;
      case "pause":
        _pausedBySystemAudio = false;
        if (playback.playing) {
          playback.togglePlay();
        }
        break;
      case "stop":
        _pausedBySystemAudio = false;
        unawaited(_stopPlayback());
        break;
      case "systemAudioBegin":
        // 画中画共存模式下不持有焦点，由原生侧监听音频模式通知系统音频占用。
        if (playback.playing && playback.error == null) {
          _pausedBySystemAudio = true;
          playback.togglePlay();
        }
        break;
      case "systemAudioEnd":
        if (_pausedBySystemAudio &&
            !playback.playing &&
            playback.error == null) {
          _pausedBySystemAudio = false;
          playback.togglePlay();
        } else if (!_pausedBySystemAudio || playback.playing) {
          _pausedBySystemAudio = false;
        }
        break;
    }
  }

  Future<void> _stopPlayback() async {
    _pausedBySystemAudio = false;
    if (playback.playing) {
      playback.togglePlay();
    }
    await _stopService();
  }

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    playback.removeListener(_onPlaybackChanged);
    viewModel.removeListener(_scheduleSync);
    settings.removeListener(_scheduleSync);
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    unawaited(_commandSubscription?.cancel());
    _commandSubscription = null;
    unawaited(_stopService());
    platform.dispose();
  }
}
