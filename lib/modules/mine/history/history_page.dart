import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/live_room_launcher.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/history_card.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<HistoryService>();
    final histories = service.list;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(
          title: const Text("观看记录"),
          actions: [
            TextButton.icon(
              onPressed: histories.isEmpty
                  ? null
                  : () async {
                      final confirmed = await Utils.showConfirmDialog(
                        context,
                        "确定要清空观看记录吗？",
                        title: "清空观看记录",
                      );
                      if (!confirmed) {
                        return;
                      }
                      await service.clear();
                    },
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text("清空"),
            ),
          ],
        ),
      ),
      body: AppSafeBody(
        child: histories.isEmpty
            ? const _HistoryEmptyView()
            : GridView.builder(
                padding: EdgeInsets.fromLTRB(
                  12,
                  12 + kToolbarHeight + MediaQuery.paddingOf(context).top,
                  12,
                  12,
                ),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 240,
                  mainAxisExtent: 172,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: histories.length,
                itemBuilder: (context, index) {
                  final item = histories[index];
                  return Dismissible(
                    key: ValueKey(item.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 24),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.error,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.delete,
                        color: Theme.of(context).colorScheme.onError,
                      ),
                    ),
                    confirmDismiss: (_) {
                      return Utils.showConfirmDialog(
                        context,
                        "确定要删除这条观看记录吗？",
                        title: "删除记录",
                      );
                    },
                    onDismissed: (_) => service.remove(item.id),
                    child: HistoryCard(
                      item: item,
                      onTap: () {
                        openLiveRoomFromRecord(
                          context,
                          siteId: item.siteId,
                          roomId: item.roomId,
                          userName: item.userName,
                          face: item.face,
                        );
                      },
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _HistoryEmptyView extends StatelessWidget {
  const _HistoryEmptyView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.history,
              size: 56,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 8),
            const Text("还没有观看记录"),
            const SizedBox(height: 4),
            Text(
              "进入过的直播间会显示在这里",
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
}
