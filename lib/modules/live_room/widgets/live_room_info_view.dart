import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:simple_live_app/modules/live_room/live_room_view_model.dart';
import 'package:simple_live_app/widgets/panel/app_bottom_panel.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

class LiveRoomInfoView extends StatelessWidget {
  final LiveRoomViewModel viewModel;
  final void Function(BuildContext context, String value) onCopy;

  const LiveRoomInfoView({
    required this.viewModel,
    required this.onCopy,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          _InfoTile(
            label: "房间号",
            value: viewModel.room.roomId,
            onCopy: () => onCopy(context, viewModel.room.roomId),
          ),
          _InfoTile(
            label: "直播间直链",
            value: viewModel.liveUrl,
            onCopy: () => onCopy(context, viewModel.liveUrl),
          ),
          _InfoTile(
            label: "播放直链",
            value: viewModel.playUrl.isEmpty ? "暂不可用" : viewModel.playUrl,
            onCopy: viewModel.playUrl.isEmpty
                ? null
                : () => onCopy(context, viewModel.playUrl),
          ),
          _InfoTile(
            label: "主播简介",
            value: viewModel.introduction.isEmpty ? "暂无简介" : viewModel.introduction,
            onCopy: () => onCopy(context, viewModel.introduction),
          ),
          _InfoTile(
            label: "直播间公告",
            value: viewModel.notice.isEmpty ? "暂无公告" : viewModel.notice,
            onCopy: () => onCopy(context, viewModel.notice),
          ),
        ],
      ),
    );
  }
}

Future<void> showLiveRoomInfoPanel(
  BuildContext context,
  LiveRoomViewModel viewModel,
) {
  return showAppBottomPanel<void>(
    context: context,
    builder: (panelContext) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "直播间信息",
                style: Theme.of(panelContext).textTheme.titleSmall,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: LiveRoomInfoView(
              viewModel: viewModel,
              onCopy: (_, value) {
                Clipboard.setData(ClipboardData(text: value));
                Navigator.of(panelContext).pop();
                AppToast.show(context, "已复制");
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}

class _InfoTile extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onCopy;

  const _InfoTile({required this.label, required this.value, this.onCopy});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      subtitle: Text(
        value,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14),
      ),
      trailing: onCopy == null
          ? null
          : IconButton(
              tooltip: "复制",
              onPressed: onCopy,
              icon: const Icon(Icons.copy, size: 18),
            ),
      onTap: onCopy,
    );
  }
}
