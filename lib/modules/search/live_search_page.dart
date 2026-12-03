import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/live_room_launcher.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/search/search_view_model.dart';
import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/room_grid.dart';
import 'package:simple_live_app/widgets/status_views.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';
import 'package:simple_live_core/simple_live_core.dart';

class LiveSearchPage extends StatefulWidget {
  final List<Site> sites;
  final int initialIndex;

  const LiveSearchPage({required this.sites, this.initialIndex = 0, super.key})
    : assert(sites.length > 0);

  @override
  State<LiveSearchPage> createState() => _LiveSearchPageState();
}

class _LiveSearchPageState extends State<LiveSearchPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _textController = TextEditingController();
  LiveSearchMode _mode = LiveSearchMode.room;
  String _keyword = "";
  int _searchToken = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: widget.sites.length,
      vsync: this,
      initialIndex: widget.initialIndex
          .clamp(0, widget.sites.length - 1)
          .toInt(),
    );
    _textController.addListener(_handleTextChanged);
  }

  @override
  void dispose() {
    _textController.removeListener(_handleTextChanged);
    _textController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _submit() {
    final keyword = _textController.text.trim();
    if (keyword.isEmpty) {
      AppToast.show(context, "请输入搜索关键词");
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _keyword = keyword;
      _searchToken++;
    });
  }

  void _clear() {
    _textController.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _keyword = "";
      _searchToken++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: FrostedAppBar(
        appBar: AppBar(
          leading: BackButton(color: colorScheme.primary),
          title: TextField(
            controller: _textController,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: "搜索直播间或主播",
              isDense: true,
              filled: true,
              fillColor: colorScheme.surfaceContainerHighest,
              contentPadding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
              border: OutlineInputBorder(
                borderRadius: AppStyle.radius24,
                borderSide: BorderSide.none,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_textController.text.isNotEmpty)
                    IconButton(
                      tooltip: "清空",
                      color: colorScheme.onSurfaceVariant,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 36,
                        height: 36,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: _clear,
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  IconButton(
                    tooltip: "搜索",
                    color: colorScheme.primary,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: _submit,
                    icon: const Icon(Icons.search, size: 22),
                  ),
                ],
              ),
            ),
          ),
          bottom: widget.sites.length > 1
              ? TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorSize: TabBarIndicatorSize.label,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 16),
                  tabs: widget.sites
                      .map((site) => Tab(text: site.name))
                      .toList(),
                )
              : null,
        ),
      ),
      body: AppSafeBody(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: SegmentedButton<LiveSearchMode>(
                segments: const [
                  ButtonSegment(
                    value: LiveSearchMode.room,
                    icon: Icon(Icons.live_tv_outlined, size: 18),
                    label: Text("直播间"),
                  ),
                  ButtonSegment(
                    value: LiveSearchMode.anchor,
                    icon: Icon(Icons.person_outline, size: 18),
                    label: Text("主播"),
                  ),
                ],
                selected: {_mode},
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: colorScheme.primary,
                  selectedForegroundColor: colorScheme.onPrimary,
                ),
                onSelectionChanged: (selection) {
                  setState(() {
                    _mode = selection.first;
                  });
                },
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  for (final site in widget.sites)
                    _SearchPlatformView(
                      site: site,
                      keyword: _keyword,
                      searchToken: _searchToken,
                      mode: _mode,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchPlatformView extends StatefulWidget {
  final Site site;
  final String keyword;
  final int searchToken;
  final LiveSearchMode mode;

  const _SearchPlatformView({
    required this.site,
    required this.keyword,
    required this.searchToken,
    required this.mode,
  });

  @override
  State<_SearchPlatformView> createState() => _SearchPlatformViewState();
}

class _SearchPlatformViewState extends State<_SearchPlatformView>
    with AutomaticKeepAliveClientMixin {
  SearchRoomListViewModel? _roomViewModel;
  SearchAnchorListViewModel? _anchorViewModel;

  @override
  void initState() {
    super.initState();
    _ensureViewModel();
  }

  @override
  void didUpdateWidget(covariant _SearchPlatformView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.keyword != oldWidget.keyword ||
        widget.searchToken != oldWidget.searchToken) {
      _disposeViewModels();
      _ensureViewModel();
      return;
    }
    if (widget.mode != oldWidget.mode) {
      _ensureViewModel();
    }
  }

  @override
  void dispose() {
    _disposeViewModels();
    super.dispose();
  }

  void _disposeViewModels() {
    _roomViewModel?.dispose();
    _roomViewModel = null;
    _anchorViewModel?.dispose();
    _anchorViewModel = null;
  }

  void _ensureViewModel() {
    if (widget.keyword.isEmpty) {
      return;
    }
    if (widget.mode == LiveSearchMode.room) {
      _roomViewModel ??= SearchRoomListViewModel(widget.site, widget.keyword)
        ..refresh();
      return;
    }
    if (!widget.site.supportsAnchorSearch) {
      return;
    }
    _anchorViewModel ??= SearchAnchorListViewModel(widget.site, widget.keyword)
      ..refresh();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.keyword.isEmpty) {
      return _SearchStartView(site: widget.site);
    }
    if (widget.mode == LiveSearchMode.room) {
      final viewModel = _roomViewModel;
      if (viewModel == null) {
        return const LoadingView();
      }
      return ChangeNotifierProvider<RoomListViewModel>.value(
        value: viewModel,
        child: RoomGrid(site: widget.site, emptyMessage: "没有找到相关直播间"),
      );
    }
    if (!widget.site.supportsAnchorSearch) {
      return EmptyView(message: "${widget.site.name}暂不支持搜索主播");
    }
    final viewModel = _anchorViewModel;
    if (viewModel == null) {
      return const LoadingView();
    }
    return ChangeNotifierProvider<SearchAnchorListViewModel>.value(
      value: viewModel,
      child: _AnchorResults(site: widget.site),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class _SearchStartView extends StatelessWidget {
  final Site site;

  const _SearchStartView({required this.site});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.manage_search, size: 64, color: colorScheme.outline),
            const SizedBox(height: 12),
            Text(
              "搜索${site.name}的直播间和主播",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 4),
            Text(
              "输入关键词后按搜索",
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnchorResults extends StatelessWidget {
  final Site site;

  const _AnchorResults({required this.site});

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<SearchAnchorListViewModel>();
    if (viewModel.loading && viewModel.items.isEmpty) {
      return const LoadingView();
    }
    if (viewModel.error != null && viewModel.items.isEmpty) {
      return ErrorView(message: viewModel.error!, onRetry: viewModel.refresh);
    }
    if (viewModel.items.isEmpty) {
      return const EmptyView(message: "没有找到相关主播");
    }

    return ListView.builder(
      padding: AppStyle.edgeInsetsA12,
      itemCount: viewModel.items.length + (viewModel.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= viewModel.items.length) {
          return _AnchorLoadMore(viewModel: viewModel);
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _AnchorCard(site: site, item: viewModel.items[index]),
        );
      },
    );
  }
}

class _AnchorCard extends StatelessWidget {
  final Site site;
  final LiveAnchorItem item;

  const _AnchorCard({required this.site, required this.item});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: NetImage(item.avatar, width: 48, height: 48, borderRadius: 24),
        title: Text(
          item.userName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: item.liveStatus ? Colors.green : colorScheme.outline,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              item.liveStatus ? "直播中" : "未开播",
              style: TextStyle(
                fontSize: 12,
                color: item.liveStatus ? null : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          openLiveRoom(
            context,
            site: site,
            room: LiveRoomItem(
              roomId: item.roomId,
              title: item.userName,
              cover: "",
              userName: item.userName,
              userAvatar: item.avatar,
            ),
          );
        },
      ),
    );
  }
}

class _AnchorLoadMore extends StatefulWidget {
  final SearchAnchorListViewModel viewModel;

  const _AnchorLoadMore({required this.viewModel});

  @override
  State<_AnchorLoadMore> createState() => _AnchorLoadMoreState();
}

class _AnchorLoadMoreState extends State<_AnchorLoadMore> {
  @override
  void initState() {
    super.initState();
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant _AnchorLoadMore oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleLoad();
  }

  void _scheduleLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final viewModel = widget.viewModel;
      if (viewModel.hasMore &&
          !viewModel.loading &&
          !viewModel.loadingMore &&
          viewModel.loadMoreError == null) {
        viewModel.loadMore();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = widget.viewModel;
    if (viewModel.loadMoreError != null) {
      return Center(
        child: TextButton(
          onPressed: viewModel.loadMore,
          child: Text("加载失败，点击重试：${viewModel.loadMoreError}"),
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}
