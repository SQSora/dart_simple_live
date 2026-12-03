import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/category/category_section.dart';
import 'package:simple_live_app/modules/category/category_view_model.dart';
import 'package:simple_live_app/widgets/status_views.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

class CategoryTabView extends StatefulWidget {
  final Site site;

  const CategoryTabView({required this.site, super.key});

  @override
  State<CategoryTabView> createState() => CategoryTabViewState();
}

class CategoryTabViewState extends State<CategoryTabView>
    with AutomaticKeepAliveClientMixin {
  late final CategoryViewModel _viewModel;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _viewModel = CategoryViewModel(widget.site);
    _viewModel.load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  void refreshOrScrollTop() {
    if (_scrollController.hasClients && _scrollController.offset > 0) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.linear,
      );
    } else {
      _refresh();
    }
  }

  Future<void> refresh() => _refresh();

  Future<void> _refresh() async {
    await _viewModel.load();
    if (!mounted) {
      return;
    }
    final error = _viewModel.error;
    if (error != null && _viewModel.categories.isNotEmpty) {
      AppToast.show(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ChangeNotifierProvider<CategoryViewModel>.value(
      value: _viewModel,
      child: _CategoryTabBody(
        site: widget.site,
        scrollController: _scrollController,
        onRefresh: _refresh,
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class _CategoryTabBody extends StatelessWidget {
  final Site site;
  final ScrollController scrollController;
  final Future<void> Function() onRefresh;

  const _CategoryTabBody({
    required this.site,
    required this.scrollController,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<CategoryViewModel>();
    if (viewModel.loading && viewModel.categories.isEmpty) {
      return const LoadingView();
    }
    if (viewModel.error != null && viewModel.categories.isEmpty) {
      return ErrorView(
        message: viewModel.error!,
        onRetry: () {
          onRefresh();
        },
      );
    }
    if (viewModel.categories.isEmpty) {
      return EmptyView(
        onRefresh: () {
          onRefresh();
        },
      );
    }

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return CustomScrollView(
      controller: scrollController,
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        for (final category in viewModel.categories)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: CategorySection(
              key: ValueKey(category.id),
              site: site,
              category: category,
            ),
          ),
        SliverToBoxAdapter(child: SizedBox(height: 12 + bottomInset)),
      ],
    );
  }
}
