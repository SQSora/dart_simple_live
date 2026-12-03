import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:simple_live_app/app/live_room_launcher.dart';
import 'package:simple_live_app/services/link_parser.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';
import 'package:simple_live_core/simple_live_core.dart';

class LinkParsePage extends StatefulWidget {
  const LinkParsePage({super.key});

  @override
  State<LinkParsePage> createState() => _LinkParsePageState();
}

class _LinkParsePageState extends State<LinkParsePage> {
  final LinkParser _parser = LinkParser();
  final TextEditingController _controller = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode(debugLabel: "link-parse-input");
  final FocusNode _openRoomFocusNode = FocusNode(
    debugLabel: "link-parse-open-room",
  );
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handleInputKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleInputKey);
    _controller.dispose();
    _inputFocusNode.dispose();
    _openRoomFocusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleInputKey(KeyEvent event) {
    if (event is! KeyDownEvent || !_inputFocusNode.hasFocus) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _openRoomFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (FocusScope.of(context).focusInDirection(TraversalDirection.up)) {
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Future<ParsedLiveLink?> _parseInput() async {
    final input = _controller.text.trim();
    if (input.isEmpty) {
      _showMessage("链接不能为空");
      return null;
    }
    final parsed = await _parser.parse(input);
    if (parsed == null) {
      _showMessage("无法解析此链接");
    }
    return parsed;
  }

  Future<void> _openRoom() async {
    if (_loading) {
      return;
    }
    setState(() {
      _loading = true;
    });
    try {
      final parsed = await _parseInput();
      if (parsed == null || !mounted) {
        return;
      }
      openLiveRoomById(context, site: parsed.site, roomId: parsed.roomId);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _getDirectUrl() async {
    if (_loading) {
      return;
    }
    setState(() {
      _loading = true;
    });
    try {
      final parsed = await _parseInput();
      if (parsed == null || !mounted) {
        return;
      }

      final detail = await parsed.site.liveSite.getRoomDetail(
        roomId: parsed.roomId,
      );
      if (!mounted) {
        return;
      }
      final qualities = await parsed.site.liveSite.getPlayQualites(
        detail: detail,
      );
      if (!mounted) {
        return;
      }
      if (qualities.isEmpty) {
        _showMessage("无法读取清晰度");
        return;
      }

      final quality = await _chooseQuality(qualities);
      if (!mounted || quality == null) {
        return;
      }
      final playUrl = await parsed.site.liveSite.getPlayUrls(
        detail: detail,
        quality: quality,
      );
      if (!mounted) {
        return;
      }
      if (playUrl.urls.isEmpty) {
        _showMessage("无法读取播放地址");
        return;
      }

      final url = await _chooseLine(playUrl.urls);
      if (!mounted || url == null) {
        return;
      }
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) {
        return;
      }
      _showMessage("已复制直链");
    } catch (_) {
      if (mounted) {
        _showMessage("读取直链失败");
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<LivePlayQuality?> _chooseQuality(List<LivePlayQuality> qualities) {
    return showDialog<LivePlayQuality>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: const Text("选择清晰度"),
          children: qualities
              .map(
                (quality) => SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(quality),
                  child: Text(quality.quality),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Future<String?> _chooseLine(List<String> urls) {
    return showDialog<String>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: const Text("选择线路"),
          children: [
            for (var i = 0; i < urls.length; i++)
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(urls[i]),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("线路${i + 1}"),
                    Text(
                      urls[i],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    AppToast.show(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("链接解析")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.all(12),
          children: [
            Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.enter):
                    _FocusOpenRoomIntent(),
                SingleActivator(LogicalKeyboardKey.numpadEnter):
                    _FocusOpenRoomIntent(),
                SingleActivator(LogicalKeyboardKey.select):
                    _FocusOpenRoomIntent(),
                SingleActivator(LogicalKeyboardKey.gameButtonA):
                    _FocusOpenRoomIntent(),
              },
              child: Actions(
                actions: {
                  _FocusOpenRoomIntent: CallbackAction<_FocusOpenRoomIntent>(
                    onInvoke: (_) {
                      _openRoomFocusNode.requestFocus();
                      return null;
                    },
                  ),
                },
                child: TextField(
                  controller: _controller,
                  focusNode: _inputFocusNode,
                  minLines: 3,
                  maxLines: 5,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: "输入或粘贴哔哩哔哩/斗鱼/虎牙/抖音直播间链接",
                  ),
                  onSubmitted: (_) => _openRoomFocusNode.requestFocus(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _getDirectUrl,
                    icon: const Icon(Icons.link),
                    label: const Text("获取直链"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.surfaceContainerHighest,
                      foregroundColor: colorScheme.primary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _openRoom,
                    focusNode: _openRoomFocusNode,
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text("进入直播间"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              ),
            const SizedBox(height: 20),
            SelectableText(
              '''支持以下类型的链接解析：
哔哩哔哩：
https://live.bilibili.com/xxxxx
https://b23.tv/xxxxx
虎牙直播：
https://www.huya.com/xxxxx
斗鱼直播：
https://www.douyu.com/xxxxx
https://www.douyu.com/topic/xxx?rid=xxx
抖音直播：
https://v.douyin.com/xxxxx
https://live.douyin.com/xxxxx
https://webcast.amemv.com/webcast/reflow/xxxxx''',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FocusOpenRoomIntent extends Intent {
  const _FocusOpenRoomIntent();
}
