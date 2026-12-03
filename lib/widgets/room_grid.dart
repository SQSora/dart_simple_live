import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_app/widgets/live_room_card.dart';
import 'package:simple_live_app/widgets/status_views.dart';

class RoomGrid extends StatelessWidget {
  final Site site;
  final ScrollController? controller;
  final String? emptyMessage;
  final bool behindAppBar;

  const RoomGrid({
    required this.site,
    this.controller,
    this.emptyMessage,
    this.behindAppBar = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<RoomListViewModel>();
    if (viewModel.loading && viewModel.items.isEmpty) {
      return const LoadingView();
    }
    if (viewModel.error != null && viewModel.items.isEmpty) {
      return ErrorView(message: viewModel.error!, onRetry: viewModel.refresh);
    }
    if (viewModel.items.isEmpty) {
      return EmptyView(
        message: emptyMessage ?? "这里什么都没有",
        onRefresh: viewModel.refresh,
      );
    }

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final topInset = behindAppBar ? MediaQuery.paddingOf(context).top : 0.0;
    return GridView.builder(
      controller: controller,
      padding: EdgeInsets.fromLTRB(12, 12 + topInset, 12, 12 + bottomInset),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisExtent: 172,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: viewModel.items.length + (viewModel.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= viewModel.items.length) {
          return _LoadMoreTile(viewModel: viewModel);
        }
        return LiveRoomCard(site, viewModel.items[index]);
      },
    );
  }
}

class _LoadMoreTile extends StatefulWidget {
  final RoomListViewModel viewModel;

  const _LoadMoreTile({required this.viewModel});

  @override
  State<_LoadMoreTile> createState() => _LoadMoreTileState();
}

class _LoadMoreTileState extends State<_LoadMoreTile> {
  @override
  void initState() {
    super.initState();
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant _LoadMoreTile oldWidget) {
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
      return Card(
        child: InkWell(
          onTap: viewModel.loadMore,
          child: Center(
            child: Padding(
              padding: AppStyle.edgeInsetsA8,
              child: Text(
                "加载失败：${viewModel.loadMoreError}\n点击重试",
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return const Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }
}
