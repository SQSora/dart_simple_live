import 'package:flutter/material.dart';

class ChatMessage {
  final String userName;
  final String content;
  final Color? color;
  final bool isSystem;

  const ChatMessage({
    required this.userName,
    required this.content,
    this.color,
    this.isSystem = false,
  });
}
