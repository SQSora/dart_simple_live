import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// 锁屏/后台播放的 Android 平台能力。
abstract interface class BackgroundPlaybackPlatform {
  Stream<String> get commands;

  Future<bool> requestNotificationPermission();

  Future<bool> isNotificationPermissionGranted();

  Future<void> openNotificationSettings();

  Future<void> start({
    required String title,
    required String subtitle,
    required bool isPlaying,
  });

  Future<void> update({
    required String title,
    required String subtitle,
    required bool isPlaying,
  });

  Future<void> stop();

  void dispose();
}

class SystemBackgroundPlaybackPlatform implements BackgroundPlaybackPlatform {
  static const MethodChannel _channel = MethodChannel(
    "simple_live/background_playback",
  );

  final StreamController<String> _commands = StreamController.broadcast();

  bool get _supported => Platform.isAndroid;

  SystemBackgroundPlaybackPlatform() {
    if (!_supported) {
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == "command") {
        final command = call.arguments;
        if (command is String) {
          _commands.add(command);
        }
      }
      return null;
    });
  }

  @override
  Stream<String> get commands => _commands.stream;

  @override
  Future<bool> requestNotificationPermission() async {
    if (!_supported) {
      return true;
    }
    final granted = await _channel.invokeMethod<bool>(
      "requestNotificationPermission",
    );
    return granted ?? false;
  }

  @override
  Future<bool> isNotificationPermissionGranted() async {
    if (!_supported) {
      return true;
    }
    final granted = await _channel.invokeMethod<bool>(
      "isNotificationPermissionGranted",
    );
    return granted ?? false;
  }

  @override
  Future<void> openNotificationSettings() async {
    if (!_supported) {
      return;
    }
    await _channel.invokeMethod<void>("openNotificationSettings");
  }

  @override
  Future<void> start({
    required String title,
    required String subtitle,
    required bool isPlaying,
  }) async {
    if (!_supported) {
      return;
    }
    await _channel.invokeMethod<void>("start", {
      "title": title,
      "subtitle": subtitle,
      "isPlaying": isPlaying,
    });
  }

  @override
  Future<void> update({
    required String title,
    required String subtitle,
    required bool isPlaying,
  }) async {
    if (!_supported) {
      return;
    }
    await _channel.invokeMethod<void>("update", {
      "title": title,
      "subtitle": subtitle,
      "isPlaying": isPlaying,
    });
  }

  @override
  Future<void> stop() async {
    if (!_supported) {
      return;
    }
    await _channel.invokeMethod<void>("stop");
  }

  @override
  void dispose() {
    if (_supported) {
      _channel.setMethodCallHandler(null);
    }
    _commands.close();
  }
}
