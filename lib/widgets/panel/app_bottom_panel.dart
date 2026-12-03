import 'package:flutter/material.dart';

/// 全 APP 通用的底部面板：从下到上滑入，只有面板顶部有拖拽条。
Future<T?> showAppBottomPanel<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxHeightFactor = 0.9,
  double maxWidth = 600,
  bool isDismissible = true,
  bool enableDrag = true,
  bool showHandle = true,
  bool scrollable = true,
  Color? backgroundColor,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    constraints: BoxConstraints(maxWidth: maxWidth),
    builder: (context) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
        ),
        child: AppBottomPanel(
          showHandle: showHandle,
          scrollable: scrollable,
          backgroundColor: backgroundColor,
          child: builder(context),
        ),
      );
    },
  );
}

class AppBottomPanel extends StatelessWidget {
  final Widget child;
  final bool showHandle;
  final bool scrollable;
  final Color? backgroundColor;

  const AppBottomPanel({
    required this.child,
    this.showHandle = true,
    this.scrollable = true,
    this.backgroundColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor ?? Theme.of(context).colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showHandle) const PanelHandle(),
            Flexible(
              fit: FlexFit.loose,
              child: scrollable
                  ? SingleChildScrollView(primary: false, child: child)
                  : child,
            ),
          ],
        ),
      ),
    );
  }
}

class PanelHandle extends StatelessWidget {
  const PanelHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      width: 35,
      height: 4,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.outlineVariant,
        borderRadius: BorderRadius.circular(10),
      ),
    );
  }
}

class PanelOptionTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  const PanelOptionTile({
    required this.title,
    this.subtitle,
    this.icon,
    this.selected = false,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: icon == null ? null : Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: selected
          ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
          : null,
      onTap: onTap,
    );
  }
}
