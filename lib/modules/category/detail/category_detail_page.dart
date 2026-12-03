import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/category/detail/category_detail_view_model.dart';
import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_app/widgets/app_safe_body.dart';
import 'package:simple_live_app/widgets/frosted_app_bar.dart';
import 'package:simple_live_app/widgets/room_grid.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';
import 'package:simple_live_core/simple_live_core.dart';

class CategoryDetailPage extends StatefulWidget {
  final Site site;
  final LiveSubCategory category;

  const CategoryDetailPage({
    required this.site,
    required this.category,
    super.key,
  });

  @override
  State<CategoryDetailPage> createState() => _CategoryDetailPageState();
}

class _CategoryDetailPageState extends State<CategoryDetailPage> {
  late final CategoryDetailViewModel _viewModel;
  final ScrollController _scrollController = ScrollController();
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _viewModel = CategoryDetailViewModel(widget.site, widget.category);
    _viewModel.refresh();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      return;
    }
    setState(() {
      _refreshing = true;
    });
    try {
      await _viewModel.refresh();
      if (!mounted) {
        return;
      }
      final error = _viewModel.error;
      if (error != null && _viewModel.items.isNotEmpty) {
        AppToast.show(context, error);
      }
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: FrostedAppBar(
        blur: 14,
        appBar: AppBar(
          leadingWidth: 96,
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: "返回",
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back),
              ),
              IconButton(
                tooltip: "刷新",
                color: colorScheme.primary,
                onPressed: _refreshing ? null : _refresh,
                icon: _refreshing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorScheme.primary,
                        ),
                      )
                    : const Icon(Icons.refresh),
              ),
            ],
          ),
          title: Text(widget.category.name),
        ),
      ),
      body: AppSafeBody(
        child: ChangeNotifierProvider<RoomListViewModel>.value(
          value: _viewModel,
          child: RoomGrid(
            site: widget.site,
            controller: _scrollController,
            behindAppBar: true,
          ),
        ),
      ),
    );
  }
}
