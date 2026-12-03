import 'package:flutter/material.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/widgets/room_card.dart';

class HistoryCard extends StatelessWidget {
  final History item;
  final String? statusText;
  final Color? statusColor;
  final VoidCallback? onTap;

  const HistoryCard({
    required this.item,
    this.statusText,
    this.statusColor,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final site = Sites.allSites[item.siteId];
    return RoomCard(
      cover: item.cover.isNotEmpty ? item.cover : item.face,
      avatar: item.face,
      title: item.userName,
      subtitle: [
        if (site != null) site.shortName,
        Utils.parseTime(item.updateTime),
      ].join(" · "),
      statusText: statusText,
      statusColor: statusColor,
      onTap: onTap,
    );
  }
}
