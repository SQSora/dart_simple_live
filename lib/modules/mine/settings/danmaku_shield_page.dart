import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/live_room/widgets/danmaku_shield_view.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';

class DanmakuShieldPage extends StatelessWidget {
  const DanmakuShieldPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("关键词屏蔽")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.all(16),
          children: const [DanmakuShieldView()],
        ),
      ),
    );
  }
}
