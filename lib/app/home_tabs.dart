import 'package:flutter/material.dart';

/// 主页底栏栏目及其展示信息。
enum HomeTab {
  follow("关注", Icons.favorite_border, Icons.favorite),
  hot("热门", Icons.local_fire_department_outlined, Icons.local_fire_department),
  category("分区", Icons.grid_view_outlined, Icons.grid_view),
  mine("设置", Icons.person_outline, Icons.person);

  const HomeTab(this.title, this.icon, this.selectedIcon);

  final String title;
  final IconData icon;
  final IconData selectedIcon;

  static HomeTab? fromName(String name) {
    for (final tab in values) {
      if (tab.name == name) {
        return tab;
      }
    }
    return null;
  }
}
