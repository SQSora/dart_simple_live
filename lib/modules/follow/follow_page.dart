import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/live_room_launcher.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/follow/follow_card_action_panel.dart';
import 'package:simple_live_app/modules/follow/follow_filter_bar.dart';
import 'package:simple_live_app/modules/follow/follow_tag_manager_panel.dart';
import 'package:simple_live_app/modules/mine/settings/follow_settings_page.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/follow_user_card.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_bar.dart';

class FollowPage extends StatefulWidget {
  /// 测试中可关闭进入页面时的网络状态刷新。
  final bool autoRefresh;

  const FollowPage({this.autoRefresh = true, super.key});

  @override
  State<FollowPage> createState() => _FollowPageState();
}

class _FollowPageState extends State<FollowPage> {
  late final FollowService _service;
  final GlobalKey _filterBarKey = GlobalKey();
  String _selectedFilter = "全部";
  bool _tagsExpanded = false;
  bool _filterResetScheduled = false;
  bool _filterBarMeasureScheduled = false;
  double _filterBarHeight = 49;

  @override
  void initState() {
    super.initState();
    _service = FollowService.instance;
    _service.addListener(_handleServiceChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _service.load();
      if (widget.autoRefresh) {
        _service.refreshStatuses();
      }
    });
  }

  @override
  void dispose() {
    _service.removeListener(_handleServiceChanged);
    super.dispose();
  }

  void _scheduleFilterBarMeasure() {
    if (_filterBarMeasureScheduled) {
      return;
    }
    _filterBarMeasureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _filterBarMeasureScheduled = false;
      if (!mounted) {
        return;
      }
      final box =
          _filterBarKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) {
        return;
      }
      final height = box.size.height;
      if ((height - _filterBarHeight).abs() <= 0.5) {
        return;
      }
      setState(() {
        _filterBarHeight = height;
      });
    });
  }

  void _handleServiceChanged() {
    if (!mounted || _filterResetScheduled) {
      return;
    }
    if (_isFilterAvailable(_selectedFilter)) {
      return;
    }
    _filterResetScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _filterResetScheduled = false;
      if (!mounted || _isFilterAvailable(_selectedFilter)) {
        return;
      }
      setState(() {
        _selectedFilter = "全部";
      });
    });
  }

  bool _isFilterAvailable(String filter) {
    if (filter == "轮播") {
      return _service.showReplay;
    }
    if (FollowService.builtinTagNames.contains(filter)) {
      return true;
    }
    return _service.tags.any((tag) => tag.tag == filter);
  }

  List<String> _buildFilters(FollowService service) {
    final filters = [
      "全部",
      "直播中",
      if (service.showReplay) "轮播",
      "未开播",
      ...service.tags.map((tag) => tag.tag),
    ];
    final seen = <String>{};
    return filters.where(seen.add).toList();
  }

  List<FollowUser> _filterUsers(FollowService service, String filter) {
    var users = service.list;
    if (!service.showReplay) {
      users = users.where((item) => item.liveStatus != 3).toList();
    }
    switch (filter) {
      case "全部":
        return users;
      case "直播中":
        return users.where((item) => item.liveStatus == 2).toList();
      case "轮播":
        return users.where((item) => item.liveStatus == 3).toList();
      case "未开播":
        return users.where((item) => item.liveStatus == 1).toList();
    }
    for (final tag in service.tags) {
      if (tag.tag == filter) {
        return users.where((item) => tag.userId.contains(item.id)).toList();
      }
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<FollowService>();
    final themeSettings = context.watch<ThemeSettingsStore>();
    final users = service.list;
    final colorScheme = Theme.of(context).colorScheme;
    final filters = _buildFilters(service);
    final selected = _isFilterAvailable(_selectedFilter)
        ? _selectedFilter
        : "全部";
    final visibleUsers = _filterUsers(service, selected);

    final appBar = AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      title: const Text("关注"),
      actions: [
        IconButton(
          tooltip: "刷新",
          color: colorScheme.primary,
          onPressed: service.updating ? null : service.refreshStatuses,
          icon: service.updating
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colorScheme.primary,
                  ),
                )
              : const Icon(Icons.refresh),
        ),
        PopupMenuButton<String>(
          tooltip: "筛选与设置",
          iconColor: colorScheme.primary,
          onSelected: (value) async {
            if (value == "toggleReplay") {
              await service.setShowReplay(!service.showReplay);
              return;
            }
            if (value == "tags") {
              await showFollowTagManagerPanel(context);
              return;
            }
            if (value == "settings") {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FollowSettingsPage()),
              );
              return;
            }
            final mode = switch (value) {
              "watchCount" => FollowSortMode.watchCount,
              "followTime" => FollowSortMode.followTime,
              "liveStartTime" => FollowSortMode.liveStartTime,
              _ => null,
            };
            if (mode != null) {
              await service.setSortMode(mode);
            }
          },
          itemBuilder: (context) => [
            for (final mode in FollowSortMode.values)
              PopupMenuItem(
                value: mode.name,
                child: Row(
                  children: [
                    Icon(
                      service.sortMode == mode
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Text("按${mode.label}排序"),
                  ],
                ),
              ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: "toggleReplay",
              child: Row(
                children: [
                  Icon(
                    service.showReplay
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  const Text("显示轮播直播间"),
                ],
              ),
            ),
            PopupMenuItem(
              value: "tags",
              child: Row(
                children: [
                  Icon(
                    Icons.sell_outlined,
                    size: 20,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  const Text("标签管理"),
                ],
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: "settings",
              child: Row(
                children: [
                  Icon(
                    Icons.settings_outlined,
                    size: 20,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  const Text("关注设置"),
                ],
              ),
            ),
          ],
        ),
      ],
    );
    return Scaffold(
      extendBodyBehindAppBar: users.isNotEmpty,
      appBar: users.isEmpty ? FrostedAppBar(blur: 14, appBar: appBar) : appBar,
      body: users.isEmpty
          ? _buildEmptyView()
          : Builder(
              builder: (bodyContext) {
                final mediaQuery = MediaQuery.of(bodyContext);
                final topInset = mediaQuery.padding.top;
                final bottomInset = mediaQuery.padding.bottom;
                final gridTop = topInset + _filterBarHeight + 12;
                _scheduleFilterBarMeasure();
                return AppSafeBody(
                  bottomSafe: false,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: visibleUsers.isEmpty
                            ? Padding(
                                padding: EdgeInsets.fromLTRB(
                                  0,
                                  gridTop,
                                  0,
                                  bottomInset,
                                ),
                                child: _buildFilteredEmptyView(),
                              )
                            : GridView.builder(
                                padding: EdgeInsets.fromLTRB(
                                  12,
                                  gridTop,
                                  12,
                                  12 + bottomInset,
                                ),
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                      maxCrossAxisExtent: 240,
                                      mainAxisExtent: 172,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                    ),
                                itemCount: visibleUsers.length,
                                itemBuilder: (context, index) {
                                  final user = visibleUsers[index];
                                  return FollowUserCard(
                                    item: user,
                                    onTap: () {
                                      openLiveRoomFromRecord(
                                        context,
                                        siteId: user.siteId,
                                        roomId: user.roomId,
                                        userName: user.userName,
                                        face: user.face,
                                      );
                                    },
                                    onLongPress: () {
                                      showFollowCardActionPanel(context, user);
                                    },
                                  );
                                },
                              ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: topInset + _filterBarHeight,
                        child: FrostedBar(
                          top: true,
                          blur: 14,
                          enabled: themeSettings.frostedBars,
                          child: const SizedBox.expand(),
                        ),
                      ),
                      Positioned(
                        top: topInset,
                        left: 0,
                        right: 0,
                        child:
                            NotificationListener<SizeChangedLayoutNotification>(
                              onNotification: (_) {
                                _scheduleFilterBarMeasure();
                                return true;
                              },
                              child: SizeChangedLayoutNotifier(
                                child: FollowFilterBar(
                                  key: _filterBarKey,
                                  filters: filters,
                                  selected: selected,
                                  expanded: _tagsExpanded,
                                  onSelected: (filter) {
                                    setState(() {
                                      _selectedFilter = filter;
                                    });
                                  },
                                  onToggleExpanded: () {
                                    setState(() {
                                      _tagsExpanded = !_tagsExpanded;
                                    });
                                  },
                                ),
                              ),
                            ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildEmptyView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.favorite_border,
              size: 56,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 8),
            const Text("还没有关注的主播"),
            const SizedBox(height: 4),
            Text(
              "在直播间点击关注后会显示在这里",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilteredEmptyView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.filter_alt_off_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 8),
            const Text("没有符合条件的直播间"),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () {
                setState(() {
                  _selectedFilter = "全部";
                });
              },
              child: const Text("查看全部"),
            ),
          ],
        ),
      ),
    );
  }
}
