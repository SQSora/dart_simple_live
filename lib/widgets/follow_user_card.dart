import 'package:flutter/material.dart';
import 'package:simple_live_app/app/follow_status.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/widgets/room_card.dart';

class FollowUserCard extends StatelessWidget {
  final FollowUser item;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const FollowUserCard({
    required this.item,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final site = Sites.allSites[item.siteId];
    final colorScheme = Theme.of(context).colorScheme;
    final isLive = item.liveStatus == 2;
    final isReplay = item.liveStatus == 3;

    return RoomCard(
      cover: item.cover.isNotEmpty ? item.cover : item.face,
      avatar: item.face,
      title: item.roomTitle.isNotEmpty ? item.roomTitle : "暂无直播标题",
      subtitle: item.userName,
      platformLabel: site?.shortName,
      statusText: followStatusText(item),
      statusColor: isLive
          ? Colors.green
          : (isReplay ? Colors.orange : colorScheme.outline),
      online: item.online > 0 ? item.online : null,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
