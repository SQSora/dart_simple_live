import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/live_room/models/danmaku_settings_target.dart';
import 'package:simple_live_app/modules/live_room/widgets/danmaku_settings_view.dart';
import 'package:simple_live_app/modules/mine/settings/danmaku_shield_page.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';
import 'package:simple_live_app/widgets/settings/live_settings_tiles.dart';

class DanmakuSettingsPage extends StatefulWidget {
  const DanmakuSettingsPage({super.key});

  @override
  State<DanmakuSettingsPage> createState() => _DanmakuSettingsPageState();
}

class _DanmakuSettingsPageState extends State<DanmakuSettingsPage> {
  late final _DanmakuSettingsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = _DanmakuSettingsController(DanmakuSettingsStore.instance);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("弹幕设置")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const LiveSettingsSectionHeader("弹幕屏蔽"),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              leading: const Icon(Icons.block_outlined),
              title: const Text("关键词屏蔽"),
              subtitle: const Text("支持普通关键词和 /正则/"),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const DanmakuShieldPage()),
                );
              },
            ),
            const LiveSettingsSectionHeader("弹幕设置"),
            DanmakuSettingsView(target: _controller),
          ],
        ),
      ),
    );
  }
}

class _DanmakuSettingsController extends ChangeNotifier
    implements DanmakuSettingsTarget {
  _DanmakuSettingsController(this._store);

  final DanmakuSettingsStore _store;

  @override
  bool get danmakuEnabled => _store.enabled;

  @override
  double get danmakuArea => _store.area;

  @override
  double get danmakuOpacity => _store.opacity;

  @override
  double get danmakuFontSize => _store.fontSize;

  @override
  int get danmakuFontWeight => _store.fontWeight;

  @override
  int get danmakuDuration => _store.duration;

  @override
  int get danmakuTopMargin => _store.topMargin;

  @override
  int get danmakuBottomMargin => _store.bottomMargin;

  @override
  void toggleDanmaku() {
    _store.setEnabled(!_store.enabled);
    notifyListeners();
  }

  @override
  void setDanmakuArea(double value) {
    _store.setArea(value);
    notifyListeners();
  }

  @override
  void setDanmakuOpacity(double value) {
    _store.setOpacity(value);
    notifyListeners();
  }

  @override
  void setDanmakuFontSize(double value) {
    _store.setFontSize(value);
    notifyListeners();
  }

  @override
  void setDanmakuFontWeight(int value) {
    _store.setFontWeight(value);
    notifyListeners();
  }

  @override
  void setDanmakuDuration(int value) {
    _store.setDuration(value);
    notifyListeners();
  }

  @override
  void setDanmakuTopMargin(int value) {
    _store.setTopMargin(value);
    notifyListeners();
  }

  @override
  void setDanmakuBottomMargin(int value) {
    _store.setBottomMargin(value);
    notifyListeners();
  }
}
