import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/modules/mine/settings/widgets/home_settings_view.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/frosted_list_view.dart';
import 'package:simple_live_app/widgets/settings/live_settings_tiles.dart';

class AppearanceSettingsPage extends StatefulWidget {
  const AppearanceSettingsPage({super.key});

  @override
  State<AppearanceSettingsPage> createState() => _AppearanceSettingsPageState();
}

class _AppearanceSettingsPageState extends State<AppearanceSettingsPage> {
  @override
  Widget build(BuildContext context) {
    final store = context.watch<ThemeSettingsStore>();
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(title: const Text("主题设置")),
      ),
      body: AppSafeBody(
        child: FrostedListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const _SectionHeader("深色模式"),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text("跟随系统"),
                  ),
                  ButtonSegment(value: ThemeMode.light, label: Text("浅色")),
                  ButtonSegment(value: ThemeMode.dark, label: Text("深色")),
                ],
                selected: {store.themeMode},
                onSelectionChanged: (selection) {
                  store.setThemeMode(selection.first);
                },
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: colorScheme.primary,
                  selectedForegroundColor: colorScheme.onPrimary,
                ),
              ),
            ),
            const _SectionHeader("主题色"),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final color in ThemeSettingsStore.presets)
                    _ColorSwatch(
                      key: Key("theme_color_${color.toARGB32()}"),
                      color: color,
                      selected: store.seedColor.toARGB32() == color.toARGB32(),
                      onTap: () => store.setSeedColor(color),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              leading: Icon(Icons.colorize, color: colorScheme.primary),
              title: const Text("自定义颜色"),
              subtitle: Text(_hex(store.seedColor)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _pickCustomColor(store),
            ),
            const _SectionHeader("界面效果"),
            LiveSettingsSwitchTile(
              title: "磨砂效果",
              value: store.frostedBars,
              onChanged: store.setFrostedBars,
            ),
            _divider(context),
            const HomeSettingsView(),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCustomColor(ThemeSettingsStore store) async {
    var hsv = HSVColor.fromColor(store.seedColor);
    final result = await showDialog<Color>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final preview = hsv.toColor();
            return AlertDialog(
              title: const Text("自定义主题色"),
              content: SizedBox(
                width: 320,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: preview,
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            _hex(preview),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        height: 12,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          gradient: LinearGradient(
                            colors: [
                              for (var h = 0; h <= 360; h += 60)
                                HSVColor.fromAHSV(
                                  1,
                                  h.toDouble(),
                                  1,
                                  1,
                                ).toColor(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text("色相 ${hsv.hue.round()}°"),
                      Slider(
                        value: hsv.hue,
                        min: 0,
                        max: 360,
                        divisions: 360,
                        onChanged: (value) {
                          setDialogState(() {
                            hsv = hsv.withHue(value);
                          });
                        },
                      ),
                      Text("饱和度 ${(hsv.saturation * 100).round()}%"),
                      Slider(
                        value: hsv.saturation,
                        divisions: 100,
                        onChanged: (value) {
                          setDialogState(() {
                            hsv = hsv.withSaturation(value);
                          });
                        },
                      ),
                      Text("明度 ${(hsv.value * 100).round()}%"),
                      Slider(
                        value: hsv.value,
                        min: 0.2,
                        divisions: 80,
                        onChanged: (value) {
                          setDialogState(() {
                            hsv = hsv.withValue(value);
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text("取消"),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(preview),
                  child: const Text("使用此颜色"),
                ),
              ],
            );
          },
        );
      },
    );
    if (result != null) {
      store.setSeedColor(result);
    }
  }

  String _hex(Color color) {
    final value = color.toARGB32();
    return "#${value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}";
  }

  Widget _divider(BuildContext context) {
    return Divider(
      height: 1,
      indent: 16,
      endIndent: 16,
      color: Theme.of(
        context,
      ).colorScheme.outlineVariant.withValues(alpha: 0.45),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final checkColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? colorScheme.onSurface : Colors.transparent,
            width: 2,
          ),
        ),
        child: selected ? Icon(Icons.check, size: 20, color: checkColor) : null,
      ),
    );
  }
}
