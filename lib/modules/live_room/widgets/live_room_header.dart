import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/widgets/cached_avatar.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

class LiveRoomHeader extends StatelessWidget {
  final bool showLiveStats;
  final VoidCallback? onShowInfo;

  const LiveRoomHeader({
    this.showLiveStats = false,
    this.onShowInfo,
    super.key,
  });

  Widget _buildStat({
    required IconData icon,
    required String label,
    Color? iconColor,
    Color? labelColor,
    VoidCallback? onTap,
  }) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            height: 1.0,
            color: labelColor,
          ),
        ),
      ],
    );

    return SizedBox(
      height: 40,
      child: onTap == null
          ? Center(child: content)
          : TextButton(
              onPressed: onTap,
              style: TextButton.styleFrom(
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                alignment: Alignment.center,
              ),
              child: content,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<LiveRoomViewModel>();
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: "返回",
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back),
          ),
          SizedBox(width: 8),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: ClipOval(
              child: CachedAvatar(
                viewModel.userAvatar,
                width: 38,
                height: 38,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  viewModel.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  viewModel.isReplay
                      ? "${viewModel.site.name} · 轮播"
                      : viewModel.site.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (showLiveStats) ...[
            _buildStat(
              icon: Icons.local_fire_department,
              label: Utils.onlineToString(viewModel.online),
              iconColor: Colors.orange,
            ),
            _buildStat(
              icon: Icons.info_outline,
              label: "信息",
              iconColor: colorScheme.primary,
              labelColor: colorScheme.primary,
              onTap: onShowInfo,
            ),
            const SizedBox(width: 4),
          ],
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () async {
              final success = await viewModel.toggleFollow();
              if (!context.mounted) {
                return;
              }
              AppToast.show(
                context,
                success
                    ? (viewModel.followed ? "已关注" : "已取消关注")
                    : "操作失败，请重试",
              );
            },
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: Icon(
              viewModel.followed ? Icons.favorite : Icons.favorite_border,
              size: 18,
            ),
            label: Text(viewModel.followed ? "已关注" : "关注"),
          ),
        ],
      ),
    );
  }
}
