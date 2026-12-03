import 'package:flutter/material.dart';
import 'package:simple_live_app/services/follow_service.dart';

/// 新建或重命名标签时共用的输入对话框，返回去除首尾空格后的标签名。
Future<String?> showFollowTagNameDialog(
  BuildContext context, {
  required String title,
  String? initialName,
  String? ignoreTagId,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _FollowTagNameDialog(
      title: title,
      initialName: initialName,
      ignoreTagId: ignoreTagId,
    ),
  );
}

class _FollowTagNameDialog extends StatefulWidget {
  final String title;
  final String? initialName;
  final String? ignoreTagId;

  const _FollowTagNameDialog({
    required this.title,
    this.initialName,
    this.ignoreTagId,
  });

  @override
  State<_FollowTagNameDialog> createState() => _FollowTagNameDialogState();
}

class _FollowTagNameDialogState extends State<_FollowTagNameDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    final error = FollowService.instance.validateTagName(
      name,
      ignoreId: widget.ignoreTagId,
    );
    if (error != null) {
      setState(() {
        _errorText = error;
      });
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        maxLength: 20,
        decoration: InputDecoration(
          labelText: "标签名",
          hintText: "例如：游戏、音乐",
          errorText: _errorText,
        ),
        onChanged: (_) {
          if (_errorText != null) {
            setState(() {
              _errorText = null;
            });
          }
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text("取消"),
        ),
        FilledButton(onPressed: _submit, child: const Text("保存")),
      ],
    );
  }
}
