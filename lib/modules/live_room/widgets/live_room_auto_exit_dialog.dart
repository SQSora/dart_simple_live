import 'dart:async';

import 'package:flutter/material.dart';

enum LiveRoomAutoExitAction { exitApp, closeOnce, delay }

/// 定时关闭到期后的弹窗。
///
/// 用户不操作时按“退出”处理，倒计时以墙钟和每秒 tick 中较小值为准：
/// 应用在后台被挂起时 tick 会暂停，恢复后墙钟会立即判定超时。
class LiveRoomAutoExitDialog extends StatefulWidget {
  static const Duration defaultTimeout = Duration(seconds: 30);

  final Duration timeout;

  const LiveRoomAutoExitDialog({super.key, this.timeout = defaultTimeout});

  @override
  State<LiveRoomAutoExitDialog> createState() => _LiveRoomAutoExitDialogState();
}

class _LiveRoomAutoExitDialogState extends State<LiveRoomAutoExitDialog> {
  Timer? _timer;
  late DateTime _deadline;
  late int _remainingSeconds;
  bool _popped = false;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.timeout.inSeconds;
    _deadline = DateTime.now().add(widget.timeout);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted || _popped) {
      return;
    }
    final wallSeconds =
        (_deadline.difference(DateTime.now()).inMilliseconds / 1000).ceil();
    final tickSeconds = _remainingSeconds - 1;
    final remaining = wallSeconds <= 0
        ? 0
        : (wallSeconds < tickSeconds ? wallSeconds : tickSeconds);
    if (remaining <= 0) {
      _pop(LiveRoomAutoExitAction.exitApp);
      return;
    }
    if (remaining != _remainingSeconds) {
      setState(() {
        _remainingSeconds = remaining;
      });
    }
  }

  void _pop(LiveRoomAutoExitAction action) {
    if (_popped) {
      return;
    }
    _popped = true;
    _timer?.cancel();
    _timer = null;
    Navigator.of(context).pop(action);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text("定时关闭"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("定时关闭已到时。关闭一次只会停止本次直播间的倒计时，不会退出 App。"),
            const SizedBox(height: 12),
            Text(
              "$_remainingSeconds 秒后将自动退出",
              style: TextStyle(color: colorScheme.primary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _pop(LiveRoomAutoExitAction.exitApp),
            child: const Text("退出"),
          ),
          TextButton(
            onPressed: () => _pop(LiveRoomAutoExitAction.closeOnce),
            child: const Text("关闭一次"),
          ),
          FilledButton(
            onPressed: () => _pop(LiveRoomAutoExitAction.delay),
            child: const Text("延迟"),
          ),
        ],
      ),
    );
  }
}
