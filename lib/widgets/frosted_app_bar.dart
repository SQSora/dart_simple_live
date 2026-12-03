import 'package:flutter/material.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/widgets/frosted_bar.dart';

/// 给任意 AppBar 套上统一的磨砂背景。
///
/// 只有页面允许内容滚到 AppBar 下方时才需要传入大于 0 的 [blur]；
/// 其他页面使用相同的渐变样式即可，避免无意义的背景模糊开销。
class FrostedAppBar extends StatelessWidget implements PreferredSizeWidget {
  final AppBar appBar;
  final double blur;
  final bool showBorder;
  final bool flat;

  const FrostedAppBar({
    required this.appBar,
    this.blur = 0,
    this.showBorder = true,
    this.flat = false,
    super.key,
  });

  @override
  Size get preferredSize => appBar.preferredSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: ThemeSettingsStore.instance,
      builder: (context, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            FrostedBar(
              top: true,
              blur: blur,
              enabled: ThemeSettingsStore.instance.frostedBars,
              flat: flat,
              showBorder: showBorder,
              child: const SizedBox.expand(),
            ),
            Theme(
              data: theme.copyWith(
                appBarTheme: theme.appBarTheme.copyWith(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                ),
              ),
              child: appBar,
            ),
          ],
        );
      },
    );
  }
}
