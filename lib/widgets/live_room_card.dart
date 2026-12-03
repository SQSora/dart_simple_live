import 'package:flutter/material.dart';
import 'package:simple_live_app/app/live_room_launcher.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/widgets/room_card.dart';
import 'package:simple_live_core/simple_live_core.dart';

class LiveRoomCard extends StatelessWidget {
  final Site site;
  final LiveRoomItem item;
  final bool showSiteName;

  const LiveRoomCard(
    this.site,
    this.item, {
    this.showSiteName = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return RoomCard(
      cover: item.cover,
      avatar: item.userAvatar,
      title: item.title,
      subtitle: [if (showSiteName) site.shortName, item.userName].join(" · "),
      statusText: item.isReplay ? "轮播" : null,
      statusColor: item.isReplay ? Colors.orange : null,
      online: item.online,
      onTap: () {
        openLiveRoom(context, site: site, room: item);
      },
    );
  }
}
