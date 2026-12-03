import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/hot/hot_tab_view.dart';
import 'package:simple_live_app/modules/search/live_search_page.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';

class HotPage extends StatelessWidget {
  final ValueNotifier<int> reselect;

  const HotPage({required this.reselect, super.key});

  @override
  Widget build(BuildContext context) {
    final order = context.watch<HomeSettingsStore>().platformOrder;
    final sites = order
        .map((id) => Sites.allSites[id])
        .whereType<Site>()
        .toList();
    if (sites.isEmpty) {
      return const Scaffold(body: SizedBox.shrink());
    }
    return _HotTabs(
      key: ValueKey(order.join(",")),
      sites: sites,
      reselect: reselect,
    );
  }
}

class _HotTabs extends StatefulWidget {
  final List<Site> sites;
  final ValueNotifier<int> reselect;

  const _HotTabs({required this.sites, required this.reselect, super.key});

  @override
  State<_HotTabs> createState() => _HotTabsState();
}

class _HotTabsState extends State<_HotTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final List<GlobalKey<HotTabViewState>> _tabKeys = [];
  final ValueNotifier<bool> _refreshing = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: widget.sites.length, vsync: this);
    for (var i = 0; i < widget.sites.length; i++) {
      _tabKeys.add(GlobalKey<HotTabViewState>());
    }
    widget.reselect.addListener(_onReselect);
  }

  @override
  void dispose() {
    widget.reselect.removeListener(_onReselect);
    _refreshing.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _onReselect() {
    _tabKeys[_tabController.index].currentState?.refreshOrScrollTop();
  }

  Future<void> _refreshCurrentTab() async {
    if (_refreshing.value) {
      return;
    }
    _refreshing.value = true;
    try {
      await _tabKeys[_tabController.index].currentState?.refresh();
    } finally {
      if (mounted) {
        _refreshing.value = false;
      }
    }
  }

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LiveSearchPage(
          sites: widget.sites,
          initialIndex: _tabController.index,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sites = widget.sites;
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(
          leading: ValueListenableBuilder<bool>(
            valueListenable: _refreshing,
            builder: (context, refreshing, _) {
              return IconButton(
                tooltip: "刷新",
                color: colorScheme.primary,
                onPressed: refreshing ? null : _refreshCurrentTab,
                icon: refreshing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorScheme.primary,
                        ),
                      )
                    : const Icon(Icons.refresh),
              );
            },
          ),
          titleSpacing: 0,
          title: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorSize: TabBarIndicatorSize.label,
            labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            dividerColor: Colors.transparent,
            dividerHeight: 0,
            tabs: sites.map((site) => Tab(text: site.name)).toList(),
          ),
          actions: [
            IconButton(
              tooltip: "搜索",
              color: colorScheme.primary,
              onPressed: _openSearch,
              icon: const Icon(Icons.search),
            ),
          ],
        ),
      ),
      body: AppSafeBody(
        bottomSafe: false,
        child: TabBarView(
          controller: _tabController,
          children: [
            for (var i = 0; i < sites.length; i++)
              HotTabView(key: _tabKeys[i], site: sites[i], behindAppBar: true),
          ],
        ),
      ),
    );
  }
}
