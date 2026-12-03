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
  final ScrollController _controller = ScrollController();
  int _lastRevision = -1;
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_controller.hasClients) {
      return;
    }
    final position = _controller.position;
    _autoScroll = position.pixels >= position.maxScrollExtent - 48;
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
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
          _autoScroll = true;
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
          if (_autoScroll) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_controller.hasClients) {
                _controller.jumpTo(_controller.position.maxScrollExtent);
              }
            });
          }
        }

        return ListView.builder(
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
        );
      },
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
