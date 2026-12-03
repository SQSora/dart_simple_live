import 'package:flutter/material.dart';
import 'package:simple_live_app/modules/follow/follow_tag_chip.dart';

/// 关注页顶部的状态与标签筛选栏。
///
/// 折叠时保持单行横向滚动，展开后换行显示全部筛选项。
class FollowFilterBar extends StatelessWidget {
  final List<String> filters;
  final String selected;
  final bool expanded;
  final ValueChanged<String> onSelected;
  final VoidCallback onToggleExpanded;

  const FollowFilterBar({
    required this.filters,
    required this.selected,
    required this.expanded,
    required this.onSelected,
    required this.onToggleExpanded,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            child: Row(
              crossAxisAlignment: expanded
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.topLeft,
                    child: expanded ? _buildExpanded() : _buildCollapsed(),
                  ),
                ),
                SizedBox(
                  width: 36,
                  height: 32,
                  child: IconButton(
                    key: const Key("follow_filter_toggle"),
                    tooltip: expanded ? "收起标签" : "展开标签",
                    color: Theme.of(context).colorScheme.primary,
                    padding: EdgeInsets.zero,
                    iconSize: 22,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 32,
                    ),
                    onPressed: onToggleExpanded,
                    icon: Icon(
                      expanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollapsed() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filter in filters)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _buildChip(filter),
            ),
        ],
      ),
    );
  }

  Widget _buildExpanded() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 180),
      child: SingleChildScrollView(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final filter in filters) _buildChip(filter)],
        ),
      ),
    );
  }

  Widget _buildChip(String filter) {
    return FollowTagChip(
      key: Key("follow_filter_$filter"),
      label: filter,
      selected: selected == filter,
      onTap: () => onSelected(filter),
    );
  }
}
