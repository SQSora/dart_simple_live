import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/hot/hot_view_model.dart';
import 'package:simple_live_app/view_models/room_list_view_model.dart';
import 'package:simple_live_app/widgets/room_grid.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

class HotTabView extends StatefulWidget {
  final Site site;
  final bool behindAppBar;

  const HotTabView({required this.site, this.behindAppBar = false, super.key});

  @override
  State<HotTabView> createState() => HotTabViewState();
}

class HotTabViewState extends State<HotTabView>
    with AutomaticKeepAliveClientMixin {
  late final HotViewModel _viewModel;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _viewModel = HotViewModel(widget.site);
    _viewModel.refresh();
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
    await _viewModel.refresh();
    if (!mounted) {
      return;
    }
    final error = _viewModel.error;
    if (error != null && _viewModel.items.isNotEmpty) {
      AppToast.show(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ChangeNotifierProvider<RoomListViewModel>.value(
      value: _viewModel,
      child: RoomGrid(
        site: widget.site,
        controller: _scrollController,
        behindAppBar: widget.behindAppBar,
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}
