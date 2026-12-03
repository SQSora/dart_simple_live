import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

Future<void> showDanmakuShieldSheet(BuildContext context) {
  return showAppBottomPanel<void>(
    context: context,
    scrollable: false,
    builder: (panelContext) {
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(panelContext).bottom + 16,
        ),
        child: const DanmakuShieldView(),
      );
    },
  );
}

class DanmakuShieldView extends StatefulWidget {
  const DanmakuShieldView({super.key});

  @override
  State<DanmakuShieldView> createState() => _DanmakuShieldViewState();
}

class _DanmakuShieldViewState extends State<DanmakuShieldView> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<LiveRoomSettingsStore>();
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          decoration: InputDecoration(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            border: const OutlineInputBorder(),
            hintText: "请输入关键词或正则表达式",
            suffixIcon: TextButton.icon(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text("添加"),
            ),
          ),
          onSubmitted: (_) => _add(),
        ),
        const SizedBox(height: 4),
        Text(
          '以"/"开头和结尾将视作正则表达式，如"/\\d+/"表示屏蔽所有数字',
          style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                "已添加 ${store.shieldKeywords.length} 个关键词（点击移除）",
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (store.shieldKeywords.isNotEmpty)
              TextButton(
                onPressed: store.clearShieldKeywords,
                child: const Text("清空"),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final keyword in store.shieldKeywords)
              InputChip(
                label: Text(keyword),
                onDeleted: () => store.removeShieldKeyword(keyword),
              ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  void _add() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      return;
    }
    if (_isRegex(value) && !_isValidRegex(value)) {
      _showMessage("正则表达式格式不正确");
      return;
    }
    final added = context.read<LiveRoomSettingsStore>().addShieldKeyword(value);
    if (!added) {
      _showMessage("该关键词已存在");
      return;
    }
    _controller.clear();
  }

  bool _isRegex(String value) {
    return value.length > 2 && value.startsWith("/") && value.endsWith("/");
  }

  bool _isValidRegex(String value) {
    try {
      RegExp(value.substring(1, value.length - 1));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    AppToast.show(context, message);
  }
}
