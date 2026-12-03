import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/live_room/models/danmaku_settings_target.dart';

const _fontWeightLabels = ["极细", "很细", "细", "正常", "小粗", "偏粗", "粗", "很粗", "极粗"];

class DanmakuSettingsView extends StatelessWidget {
  final DanmakuSettingsTarget target;

  const DanmakuSettingsView({required this.target, super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: target,
      builder: (context, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SettingsRow(
              title: "默认开关",
              trailing: _SettingsSwitch(
                value: target.danmakuEnabled,
                onChanged: (_) => target.toggleDanmaku(),
              ),
              onTap: target.toggleDanmaku,
            ),
            _divider(context),
            _NumberRow(
              title: "显示区域",
              value: (target.danmakuArea * 100).round(),
              displayValue: "${(target.danmakuArea * 100).round()}%",
              min: 10,
              max: 100,
              step: 10,
              onChanged: (value) => target.setDanmakuArea(value / 100.0),
            ),
            _divider(context),
            _NumberRow(
              title: "不透明度",
              value: (target.danmakuOpacity * 100).round(),
              displayValue: "${(target.danmakuOpacity * 100).round()}%",
              min: 10,
              max: 100,
              step: 10,
              onChanged: (value) => target.setDanmakuOpacity(value / 100.0),
            ),
            _divider(context),
            _NumberRow(
              title: "字体大小",
              value: target.danmakuFontSize.round(),
              displayValue: "${target.danmakuFontSize.round()}",
              min: 8,
              max: 48,
              step: 1,
              onChanged: (value) =>
                  target.setDanmakuFontSize(value.toDouble()),
            ),
            _divider(context),
            _NumberRow(
              title: "字体粗细",
              value: target.danmakuFontWeight,
              displayValue:
                  _fontWeightLabels[(target.danmakuFontWeight - 1)
                      .clamp(0, _fontWeightLabels.length - 1)
                      .toInt()],
              min: 1,
              max: 9,
              step: 1,
              onChanged: target.setDanmakuFontWeight,
            ),
            _divider(context),
            _NumberRow(
              title: "滚动速度",
              subtitle: "弹幕持续时间(秒)，越小速度越快",
              value: target.danmakuDuration,
              displayValue: "${target.danmakuDuration}",
              min: 4,
              max: 20,
              step: 1,
              onChanged: target.setDanmakuDuration,
            ),
            _divider(context),
            _NumberRow(
              title: "顶部边距",
              subtitle: "曲面屏显示不全可设置此选项",
              value: target.danmakuTopMargin,
              displayValue: "${target.danmakuTopMargin}",
              min: 0,
              max: 48,
              step: 4,
              onChanged: target.setDanmakuTopMargin,
            ),
            _divider(context),
            _NumberRow(
              title: "底部边距",
              subtitle: "曲面屏显示不全可设置此选项",
              value: target.danmakuBottomMargin,
              displayValue: "${target.danmakuBottomMargin}",
              min: 0,
              max: 48,
              step: 4,
              onChanged: target.setDanmakuBottomMargin,
            ),
          ],
        );
      },
    );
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

class _SettingsRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  const _SettingsRow({
    required this.title,
    required this.trailing,
    this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class _SettingsSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Transform.scale(
      scale: 1.15,
      child: Switch(
        value: value,
        onChanged: onChanged,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? colorScheme.onPrimary
              : colorScheme.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest;
        }),
      ),
    );
  }
}

class _NumberRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final int value;
  final String displayValue;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  const _NumberRow({
    required this.title,
    required this.value,
    required this.displayValue,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return _SettingsRow(
      title: title,
      subtitle: subtitle,
      trailing: _Stepper(
        value: value,
        displayValue: displayValue,
        min: min,
        max: max,
        step: step,
        onChanged: onChanged,
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  final int value;
  final String displayValue;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  const _Stepper({
    required this.value,
    required this.displayValue,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () {
              var newValue = value - step;
              if (newValue < min) {
                newValue = min;
              }
              onChanged(newValue);
            },
            icon: Icon(
              Icons.remove,
              size: 18,
              color: colorScheme.primary,
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: Text(
              displayValue,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () {
              var newValue = value + step;
              if (newValue > max) {
                newValue = max;
              }
              onChanged(newValue);
            },
            icon: Icon(
              Icons.add,
              size: 18,
              color: colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
