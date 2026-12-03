import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/follow/follow_tag_dialog.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

/// 标签管理面板：新建、重命名和删除自定义标签。
Future<void> showFollowTagManagerPanel(BuildContext context) {
  return showAppBottomPanel<void>(
    context: context,
    scrollable: false,
    builder: (panelContext) {
      return ListenableBuilder(
        listenable: FollowService.instance,
        builder: (context, _) {
          final service = FollowService.instance;
          final tags = service.tags;
          final height = math.min(
            380.0,
            MediaQuery.sizeOf(context).height * 0.6,
          );
          return SizedBox(
            height: height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          "标签管理",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final name = await showFollowTagNameDialog(
                            panelContext,
                            title: "新建标签",
                          );
                          if (name == null || !panelContext.mounted) {
                            return;
                          }
                          final tag = await service.createTag(name);
                          if (tag == null || !panelContext.mounted) {
                            return;
                          }
                          AppToast.show(panelContext, "已新建标签「$name」");
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text("新建"),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: tags.isEmpty
                      ? Center(
                          child: Text(
                            "还没有自定义标签",
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(
                                panelContext,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          itemCount: tags.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, indent: 16),
                          itemBuilder: (context, index) {
                            final tag = tags[index];
                            return ListTile(
                              title: Text(tag.tag),
                              subtitle: Text("${tag.userId.length} 个主播"),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    key: Key("follow_tag_edit_${tag.id}"),
                                    tooltip: "重命名",
                                    onPressed: () async {
                                      final name =
                                          await showFollowTagNameDialog(
                                            panelContext,
                                            title: "重命名标签",
                                            initialName: tag.tag,
                                            ignoreTagId: tag.id,
                                          );
                                      if (name == null ||
                                          !panelContext.mounted) {
                                        return;
                                      }
                                      final renamed = await service.renameTag(
                                        tag,
                                        name,
                                      );
                                      if (!renamed || !panelContext.mounted) {
                                        return;
                                      }
                                      AppToast.show(
                                        panelContext,
                                        "已重命名为「$name」",
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 20,
                                    ),
                                  ),
                                  IconButton(
                                    key: Key("follow_tag_delete_${tag.id}"),
                                    tooltip: "删除",
                                    onPressed: () async {
                                      final confirmed = await showDialog<bool>(
                                        context: panelContext,
                                        builder: (dialogContext) {
                                          return AlertDialog(
                                            title: const Text("删除标签"),
                                            content: Text(
                                              "删除「${tag.tag}」后，标签下的主播会回到无标签状态。",
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.of(
                                                  dialogContext,
                                                ).pop(false),
                                                child: const Text("取消"),
                                              ),
                                              FilledButton(
                                                onPressed: () => Navigator.of(
                                                  dialogContext,
                                                ).pop(true),
                                                child: const Text("删除"),
                                              ),
                                            ],
                                          );
                                        },
                                      );
                                      if (confirmed != true ||
                                          !panelContext.mounted) {
                                        return;
                                      }
                                      await service.deleteTag(tag);
                                      if (!panelContext.mounted) {
                                        return;
                                      }
                                      AppToast.show(
                                        panelContext,
                                        "已删除标签「${tag.tag}」",
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
