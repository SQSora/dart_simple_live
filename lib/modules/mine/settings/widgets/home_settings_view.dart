import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/services/home_settings_store.dart';

class HomeSettingsView extends StatelessWidget {
  const HomeSettingsView({super.key});

  Widget _buildProxy(
    Widget child,
    int index,
    Animation<double> animation,
  ) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        return Material(
          key: const Key("reorder_proxy"),
          color: Theme.of(context).colorScheme.surface,
          elevation: 2 + animation.value * 6,
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<HomeSettingsStore>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader("底部导航"),
        ReorderableListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: store.reorderTabs,
          proxyDecorator: _buildProxy,
          children: [
            for (var index = 0; index < store.tabOrder.length; index++)
              _ReorderTile(
                key: ValueKey("tab_${store.tabOrder[index].name}"),
                index: index,
                icon: store.tabOrder[index].icon,
                title: store.tabOrder[index].title,
              ),
          ],
        ),
        const _SectionHeader("平台顺序"),
        ReorderableListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: store.reorderPlatforms,
          proxyDecorator: _buildProxy,
          children: [
            for (var index = 0; index < store.platformOrder.length; index++)
              _ReorderTile(
                key: ValueKey("site_${store.platformOrder[index]}"),
                index: index,
                icon: Icons.live_tv_outlined,
                title:
                    Sites.allSites[store.platformOrder[index]]?.name ??
                    store.platformOrder[index],
              ),
          ],
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _ReorderTile extends StatelessWidget {
  final int index;
  final IconData icon;
  final String title;

  const _ReorderTile({
    required this.index,
    required this.icon,
    required this.title,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(icon, color: colorScheme.primary),
      title: Text(title),
      trailing: ReorderableDragStartListener(
        index: index,
        child: Tooltip(
          message: "拖动排序",
          child: Icon(Icons.drag_handle, color: colorScheme.primary),
        ),
      ),
    );
  }
}
