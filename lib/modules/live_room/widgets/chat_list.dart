import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/modules/live_room/models/chat_message.dart';
import 'package:simple_live_app/modules/live_room/widgets/message_action_panel.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';

class ChatList extends StatefulWidget {
  const ChatList({super.key});

  @override
  State<ChatList> createState() => _ChatListState();
}

class _ChatListState extends State<ChatList> {
  /// 距离底部多少像素仍算“停在底部”。
  static const double _followThreshold = 8;

  final ScrollController _controller = ScrollController();
  int _lastRevision = -1;
  bool _follow = true;

  /// “回到最新”的动画期间不改跟随状态：动画从历史位置往底部走，
  /// 每一帧都远离底部，会把刚打开的跟随又关掉。
  bool _returningToLatest = false;

  LiveRoomViewModel? _viewModel;
  bool _pinnedSynced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _viewModel ??= context.read<LiveRoomViewModel>();
    if (_pinnedSynced) {
      return;
    }
    _pinnedSynced = true;
    // 列表重新挂载时默认跟底，把视图模型的裁剪策略同步回来。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _viewModel?.setChatPinned(_follow);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _isNearBottom(ScrollMetrics metrics) =>
      metrics.pixels >= metrics.maxScrollExtent - _followThreshold;

  /// 任何用户滚动（拖动、滚轮、触摸板、惯性）都会更新跟随状态。
  ///
  /// 滚轮和触摸板没有 `dragDetails`，不能只看拖动；程序化的“回到最新”动画
  /// 由 `_returningToLatest` 屏蔽。
  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical ||
        notification is! ScrollUpdateNotification ||
        _returningToLatest) {
      return false;
    }
    final delta = notification.scrollDelta;
    if (delta == null || delta == 0) {
      return false;
    }
    _setFollow(_isNearBottom(notification.metrics));
    return false;
  }

  void _setFollow(bool follow) {
    if (_follow == follow) {
      return;
    }
    _follow = follow;
    _viewModel?.setChatPinned(follow);
    if (!mounted) {
      return;
    }
    // 通知来自拖动 / 惯性 / 滚轮，延后一帧再重建“回到最新”按钮，
    // 避免在滚动回调里同步 setState。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  void _jumpToBottom() {
    if (!_controller.hasClients) {
      return;
    }
    _controller.jumpTo(_controller.position.maxScrollExtent);
  }

  void _handleBackToLatest() {
    _setFollow(true);
    if (!_controller.hasClients) {
      return;
    }
    _returningToLatest = true;
    _controller
        .animateTo(
          _controller.position.maxScrollExtent,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        )
        .whenComplete(() {
          _returningToLatest = false;
        });
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.read<LiveRoomViewModel>();
    final settings = context.watch<LiveRoomSettingsStore>();
    return ValueListenableBuilder<int>(
      valueListenable: viewModel.chatRevision,
      builder: (context, revision, _) {
        final messages = viewModel.messages;
        if (messages.isEmpty) {
          _lastRevision = revision;
          _follow = true;
          return Center(
            child: Text(
              "暂无聊天",
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }

        if (revision != _lastRevision) {
          _lastRevision = revision;
          if (_follow) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _jumpToBottom();
              }
            });
          }
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: ListView.builder(
                controller: _controller,
                padding: const EdgeInsets.all(12),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  return ChatBubble(
                    message: messages[index],
                    fontSize: settings.chatTextSize,
                    gap: settings.chatTextGap,
                    bubbleStyle: settings.chatBubbleStyle,
                  );
                },
              ),
            ),
            if (!_follow)
              Positioned(
                right: 12,
                bottom: 12,
                child: _BackToLatestButton(onPressed: _handleBackToLatest),
              ),
          ],
        );
      },
    );
  }
}

class _BackToLatestButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _BackToLatestButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surfaceContainerHigh,
      elevation: 2,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key("chat_back_to_latest"),
        borderRadius: BorderRadius.circular(16),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.arrow_downward,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                "回到最新",
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final double fontSize;
  final double gap;
  final bool bubbleStyle;

  const ChatBubble({
    required this.message,
    this.fontSize = 14,
    this.gap = 4,
    this.bubbleStyle = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textColor = message.isSystem
        ? colorScheme.onSurfaceVariant
        : colorScheme.onSurface;
    final name = message.isSystem ? "" : "${message.userName}：";
    final text = Text.rich(
      TextSpan(
        text: name,
        style: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontSize: fontSize,
        ),
        children: [
          TextSpan(
            text: message.content,
            style: TextStyle(
              color: textColor,
              fontSize: fontSize,
              fontStyle: message.isSystem ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ],
      ),
    );

    final Widget content;
    if (bubbleStyle && !message.isSystem) {
      content = Container(
        margin: EdgeInsets.only(bottom: gap),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.8),
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(12),
            bottomLeft: Radius.circular(12),
            bottomRight: Radius.circular(12),
          ),
        ),
        child: text,
      );
    } else {
      content = Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: text,
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: message.isSystem
          ? content
          : GestureDetector(
              onTap: () => showMessageActionPanel(context, message),
              child: content,
            ),
    );
  }
}
