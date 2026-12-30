import 'package:flutter/material.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/follow/follow_tag_chip.dart';
import 'package:simple_live_app/modules/follow/follow_tag_dialog.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/cached_avatar.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

/// 关注卡长按后的通用操作面板。
Future<void> showFollowCardActionPanel(BuildContext context, FollowUser item) {
  final site = Sites.allSites[item.siteId];
  return showAppBottomPanel<void>(
    context: context,
    builder: (panelContext) {
      return ListenableBuilder(
        listenable: FollowService.instance,
        builder: (context, _) {
          final service = FollowService.instance;
          final tags = service.tags;
          final selected = service.tagNamesOf(item.id);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    ClipOval(
                      child: CachedAvatar(item.face, width: 48, height: 48),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (site != null)
                            Text(
                              site.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(
                                  panelContext,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key("follow_watch_count"),
                leading: const Icon(Icons.visibility_outlined),
                title: const Text("已看次数"),
                trailing: Text("${item.watchCount} 次"),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    const Text(
                      "标签",
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "可多选",
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(
                          panelContext,
                        ).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: tags.isEmpty
                    ? Text(
                        "还没有自定义标签，可以在下面新建。",
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(
                            panelContext,
                          ).colorScheme.onSurfaceVariant,
                        ),
                      )
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final tag in tags)
                            FollowTagChip(
                              key: Key("follow_action_tag_${tag.tag}"),
                              label: tag.tag,
                              selected: selected.contains(tag.tag),
                              onTap: () async {
                                final removing = selected.contains(tag.tag);
                                await service.toggleTagForFollow(item, tag);
                                if (!panelContext.mounted) {
                                  return;
                                }
                                AppToast.show(
                                  panelContext,
                                  removing
                                      ? "已移除标签「${tag.tag}」"
                                      : "已添加标签「${tag.tag}」",
                                );
                              },
                            ),
                        ],
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FollowTagChip(
                      key: const Key("follow_action_new_tag"),
                      label: "新建标签",
                      icon: Icons.add,
                      onTap: () async {
                        final name = await showFollowTagNameDialog(
                          panelContext,
                          title: "新建标签",
                        );
                        if (name == null || !panelContext.mounted) {
                          return;
                        }
                        final tag = await service.createTag(name);
                        if (tag == null) {
                          return;
                        }
                        await service.addTagToFollow(item, tag);
                        if (!panelContext.mounted) {
                          return;
                        }
                        AppToast.show(panelContext, "已新建标签「$name」");
                      },
                    ),
                  ],
                ),
              ),
              if (selected.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4, right: 8),
                    child: TextButton.icon(
                      onPressed: () async {
                        await service.clearFollowTags(item);
                        if (!panelContext.mounted) {
                          return;
                        }
                        AppToast.show(panelContext, "已清空标签");
                      },
                      icon: const Icon(Icons.clear_all, size: 18),
                      label: const Text("清空标签"),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    TextButton.icon(
                      key: const Key("follow_action_unfollow"),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(
                          panelContext,
                        ).colorScheme.error,
                      ),
                      onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: panelContext,
                          builder: (dialogContext) {
                            return AlertDialog(
                              title: const Text("取消关注"),
                              content: Text(
                                "取消关注「${item.userName}」后，已看次数和标签归属也会一并清除。",
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(false),
                                  child: const Text("取消"),
                                ),
                                FilledButton(
                                  key: const Key("follow_unfollow_confirm"),
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(true),
                                  child: const Text("取消关注"),
                                ),
                              ],
                            );
                          },
                        );
                        if (confirmed != true || !panelContext.mounted) {
                          return;
                        }
                        await service.unfollow(item.id);
                        if (!panelContext.mounted) {
                          return;
                        }
                        AppToast.show(panelContext, "已取消关注");
                        Navigator.of(panelContext).pop();
                      },
                      icon: const Icon(Icons.person_remove_outlined, size: 18),
                      label: const Text("取消关注"),
                    ),
                    const Spacer(),
                    FilledButton.tonal(
                      onPressed: () => Navigator.of(panelContext).pop(),
                      child: const Text("完成"),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    },
  );
}
