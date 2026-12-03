import 'package:flutter/material.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/category/detail/category_detail_page.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_core/simple_live_core.dart';

class CategorySection extends StatefulWidget {
  final Site site;
  final LiveCategory category;

  const CategorySection({
    required this.site,
    required this.category,
    super.key,
  });

  @override
  State<CategorySection> createState() => _CategorySectionState();
}

class _CategorySectionState extends State<CategorySection> {
  late bool _showAll;

  @override
  void initState() {
    super.initState();
    _showAll =
        widget.category.children.where((item) => item.id != "0").length < 19;
  }

  @override
  Widget build(BuildContext context) {
    final children = widget.category.children
        .where((item) => item.id != "0")
        .toList();
    final visible = _showAll ? children : children.take(15).toList();
    final itemCount = visible.length + (_showAll ? 0 : 1);

    return SliverMainAxisGroup(
      slivers: [
        PinnedHeaderSliver(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            color: Theme.of(context).scaffoldBackgroundColor,
            alignment: Alignment.centerLeft,
            child: Text(
              widget.category.name,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 96,
              mainAxisExtent: 88,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              if (index >= visible.length) {
                return _buildShowMore();
              }
              return _buildSubCategory(visible[index]);
            }, childCount: itemCount),
          ),
        ),
      ],
    );
  }

  Widget _buildSubCategory(LiveSubCategory item) {
    return Card(
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  CategoryDetailPage(site: widget.site, category: item),
            ),
          );
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            NetImage(item.pic ?? "", width: 40, height: 40, borderRadius: 8),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShowMore() {
    return Card(
      child: InkWell(
        onTap: () {
          setState(() {
            _showAll = true;
          });
        },
        child: const Center(
          child: Text(
            "显示全部",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12),
          ),
        ),
      ),
    );
  }
}
