import 'package:flutter/material.dart';

class LiveSettingsSectionHeader extends StatelessWidget {
  final String title;

  const LiveSettingsSectionHeader(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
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

class LiveSettingsSwitchTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const LiveSettingsSwitchTile({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Transform.scale(
        scale: 1.1,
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
      ),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    );
  }
}

class LiveSettingsNumberTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final int value;
  final String displayValue;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  const LiveSettingsNumberTile({
    required this.title,
    required this.value,
    required this.displayValue,
    required this.min,
    required this.max,
    required this.onChanged,
    this.subtitle,
    this.step = 1,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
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

class LiveSettingsChoiceTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String valueLabel;
  final VoidCallback? onTap;

  const LiveSettingsChoiceTile({
    required this.title,
    required this.valueLabel,
    this.subtitle,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            valueLabel,
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: colorScheme.outline),
        ],
      ),
      onTap: onTap,
    );
  }
}

class LiveSettingsDivider extends StatelessWidget {
  const LiveSettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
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
              final next = (value - step).clamp(min, max);
              onChanged(next);
            },
            icon: Icon(Icons.remove, size: 18, color: colorScheme.primary),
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
              final next = (value + step).clamp(min, max);
              onChanged(next);
            },
            icon: Icon(Icons.add, size: 18, color: colorScheme.primary),
          ),
        ],
      ),
    );
  }
}
