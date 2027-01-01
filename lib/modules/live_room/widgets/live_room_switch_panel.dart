import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/widgets/follow_user_card.dart';
import 'package:simple_live_app/widgets/history_card.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';

/// 长按播放器时打开的快速切台面板，包含关注列表和播放历史。
Future<void> showLiveRoomSwitchPanel(
  BuildContext context,
  LiveRoomViewModel viewModel,
) {
  final size = MediaQuery.sizeOf(context);
  final useSidePanel = size.width >= 700 && size.width > size.height;
  if (useSidePanel) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: "关闭",
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Theme.of(dialogContext).colorScheme.surface,
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: math.min(400, size.width * 0.9),
              height: double.infinity,
              child: SafeArea(
                left: false,
                child: LiveRoomSwitchPanel(
                  viewModel: viewModel,
                  showCloseButton: true,
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return SlideTransition(
          position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: child,
        );
      },
    );
  }

  return showAppBottomPanel<void>(
    context: context,
    maxHeightFactor: 0.75,
    scrollable: false,
    builder: (panelContext) {
      return SizedBox(
        height: MediaQuery.sizeOf(panelContext).height * 0.6,
        child: LiveRoomSwitchPanel(
          viewModel: viewModel,
          showCloseButton: false,
        ),
      );
    },
  );
}

class LiveRoomSwitchPanel extends StatelessWidget {
  final LiveRoomViewModel viewModel;
  final bool showCloseButton;
  final bool closeOnSelect;

  const LiveRoomSwitchPanel({
    required this.viewModel,
    this.showCloseButton = false,
    this.closeOnSelect = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          _buildHeader(context),
          Divider(
            height: 1,
            color: Theme.of(
              context,
            ).colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _FollowList(viewModel: viewModel, closeOnSelect: closeOnSelect),
                _HistoryList(
                  viewModel: viewModel,
                  closeOnSelect: closeOnSelect,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final tabs = const TabBar(
      indicatorSize: TabBarIndicatorSize.tab,
      labelPadding: EdgeInsets.zero,
      indicatorWeight: 1,
      dividerColor: Colors.transparent,
      dividerHeight: 0,
      tabs: [
        Tab(text: "关注列表"),
        Tab(text: "播放历史"),
      ],
    );
    if (!showCloseButton) {
      return tabs;
    }
    return Row(
      children: [
        IconButton(
          tooltip: "关闭",
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back),
        ),
        Expanded(child: tabs),
      ],
    );
  }
}

class _FollowList extends StatelessWidget {
  final LiveRoomViewModel viewModel;
  final bool closeOnSelect;

  const _FollowList({required this.viewModel, required this.closeOnSelect});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<FollowService>();
    final users = service.showReplay
        ? service.liveList
        : service.liveList.where((item) => item.liveStatus == 2).toList();
    if (users.isEmpty) {
      return _EmptyListView(
        text: service.showReplay ? "暂无正在直播或轮播的关注主播" : "暂无正在直播的关注主播",
        onRefresh: service.refreshStatuses,
      );
    }

    return RefreshIndicator(
      onRefresh: service.refreshStatuses,
      child: GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 240,
          mainAxisExtent: 172,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: users.length,
        itemBuilder: (context, index) {
          final user = users[index];
          return FollowUserCard(
            item: user,
            onTap: () {
              if (closeOnSelect) {
                Navigator.of(context).pop();
              }
              unawaited(viewModel.switchToUser(user));
            },
          );
        },
      ),
    );
  }
}

class _HistoryList extends StatelessWidget {
  final LiveRoomViewModel viewModel;
  final bool closeOnSelect;

  const _HistoryList({required this.viewModel, required this.closeOnSelect});

  @override
  Widget build(BuildContext context) {
    final histories = context.watch<HistoryService>().list;
    if (histories.isEmpty) {
      return const _EmptyListView(text: "暂无播放历史");
    }

    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisExtent: 172,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: histories.length,
      itemBuilder: (context, index) {
        final item = histories[index];
        final isCurrent =
            viewModel.site.id == item.siteId &&
            viewModel.room.roomId == item.roomId;
        return HistoryCard(
          item: item,
          statusText: isCurrent ? "正在观看" : null,
          statusColor: isCurrent ? Theme.of(context).colorScheme.primary : null,
          onTap: () {
            if (closeOnSelect) {
              Navigator.of(context).pop();
            }
            unawaited(
              viewModel.switchToRoom(
                siteId: item.siteId,
                roomId: item.roomId,
                userName: item.userName,
                face: item.face,
              ),
            );
          },
        );
      },
    );
  }
}

class _EmptyListView extends StatelessWidget {
  final String text;
  final Future<void> Function()? onRefresh;

  const _EmptyListView({required this.text, this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final content = LayoutBuilder(
      builder: (context, constraints) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: constraints.maxHeight,
              child: Center(
                child: Text(
                  text,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    if (onRefresh == null) {
      return content;
    }
    return RefreshIndicator(onRefresh: onRefresh!, child: content);
  }
}
