import 'dart:io';

import 'package:flutter/material.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/bilibili_qr_login_page.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/bilibili_web_login_page.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';
import 'package:simple_live_core/simple_live_core.dart';

/// 打开直播间，并在进入哔哩哔哩直播间前处理登录提示。
Future<void> openLiveRoom(
  BuildContext context, {
  required Site site,
  required LiveRoomItem room,
}) async {
  if (site.id == Constant.kBiliBili) {
    final account = BilibiliAccountService.instance;
    if (!account.logined && account.loginTipEnabled) {
      final shouldLogin = await _showBilibiliLoginTip(context, account);
      if (!context.mounted) {
        return;
      }
      if (shouldLogin) {
        final loggedIn = await _openBilibiliLogin(context);
        if (!loggedIn && context.mounted) {
          AppToast.show(context, "未完成登录");
        }
      }
    }
  }

  if (!context.mounted) {
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => LiveRoomPage(site: site, room: room),
    ),
  );
}

/// 使用历史记录或关注列表中保存的信息打开直播间。
///
/// 这些记录只有 roomId、主播名和头像，先用它们构造直播间数据，
/// 避免进入直播间前还要等待网络请求。
Future<void> openLiveRoomFromRecord(
  BuildContext context, {
  required String siteId,
  required String roomId,
  required String userName,
  String face = "",
}) async {
  final site = Sites.allSites[siteId];
  if (site == null) {
    return;
  }

  await openLiveRoom(
    context,
    site: site,
    room: LiveRoomItem(
      roomId: roomId,
      title: userName,
      cover: "",
      userName: userName,
      userAvatar: face,
    ),
  );
}

/// 用解析出的站点和房间号打开直播间。
Future<void> openLiveRoomById(
  BuildContext context, {
  required Site site,
  required String roomId,
}) async {
  await openLiveRoom(
    context,
    site: site,
    room: LiveRoomItem(
      roomId: roomId,
      title: site.name,
      cover: "",
      userName: site.name,
    ),
  );
}

Future<bool> _showBilibiliLoginTip(
  BuildContext context,
  BilibiliAccountService account,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text("登录哔哩哔哩"),
        content: const Text("哔哩哔哩需要登录才能观看高清直播，是否前往登录？"),
        actions: [
          TextButton(
            onPressed: () async {
              await account.setLoginTipEnabled(false);
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop(false);
              }
            },
            child: const Text("不再提示"),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text("暂不登录"),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text("去登录"),
          ),
        ],
      );
    },
  );
  return result == true;
}

Future<bool> _openBilibiliLogin(BuildContext context) async {
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => Platform.isAndroid || Platform.isIOS
          ? const BilibiliWebLoginPage()
          : const BilibiliQrLoginPage(),
    ),
  );
  return result == true;
}
