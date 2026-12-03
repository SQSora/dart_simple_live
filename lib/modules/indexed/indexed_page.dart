import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/home_tabs.dart';
import 'package:simple_live_app/modules/category/category_page.dart';
import 'package:simple_live_app/modules/follow/follow_page.dart';
import 'package:simple_live_app/modules/hot/hot_page.dart';
import 'package:simple_live_app/modules/mine/mine_page.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/widgets/frosted_bar.dart';

const double _bottomNavHeight = 64;

class IndexedPage extends StatefulWidget {
  const IndexedPage({super.key});

  @override
  State<IndexedPage> createState() => _IndexedPageState();
}

class _IndexedPageState extends State<IndexedPage> {
  final ValueNotifier<int> _hotReselect = ValueNotifier(0);
  final ValueNotifier<int> _categoryReselect = ValueNotifier(0);
  final Map<HomeTab, Widget> _pages = {};
  final FocusNode _bottomNavFocusGroup = FocusNode(
    debugLabel: "home-bottom-navigation",
    canRequestFocus: false,
    skipTraversal: true,
  );
  final FocusNode _railFocusGroup = FocusNode(
    debugLabel: "home-navigation-rail",
    canRequestFocus: false,
    skipTraversal: true,
  );
  late HomeTab _currentTab;
  bool _isLandscape = false;

  @override
  void initState() {
    super.initState();
    _currentTab = HomeSettingsStore.instance.tabOrder.first;
    _pages[_currentTab] = _buildPage(_currentTab);
    FocusManager.instance.addLateKeyEventHandler(_handleNavigationKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeLateKeyEventHandler(_handleNavigationKey);
    _hotReselect.dispose();
    _categoryReselect.dispose();
    _bottomNavFocusGroup.dispose();
    _railFocusGroup.dispose();
    super.dispose();
  }

  /// 菜单键 / 多任务键直接把焦点送到当前选中的导航项。
  KeyEventResult _handleNavigationKey(KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.contextMenu &&
        key != LogicalKeyboardKey.appSwitch) {
      return KeyEventResult.ignored;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return KeyEventResult.ignored;
    }
    // 输入框优先处理自己的菜单键。
    final primaryFocus = FocusManager.instance.primaryFocus;
    if (primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() !=
        null) {
      return KeyEventResult.ignored;
    }
    if (!_focusNavigation()) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  bool _focusNavigation() {
    final group = _isLandscape ? _railFocusGroup : _bottomNavFocusGroup;
    final tabs = HomeSettingsStore.instance.tabOrder;
    if (tabs.isEmpty) {
      return false;
    }
    final selectedIndex = tabs.indexOf(_currentTab).clamp(0, tabs.length - 1);
    final nodes = group.traversalDescendants
        .where((node) {
          final nodeContext = node.context;
          if (nodeContext == null) {
            return false;
          }
          return nodeContext.findAncestorWidgetOfExactType<NavigationBar>() !=
                  null ||
              nodeContext.findAncestorWidgetOfExactType<NavigationRail>() !=
                  null;
        })
        .toList(growable: false);
    if (nodes.isEmpty) {
      return false;
    }
    final node = nodes[selectedIndex.clamp(0, nodes.length - 1)];
    node.requestFocus();
    final nodeContext = node.context;
    if (nodeContext != null) {
      Scrollable.ensureVisible(
        nodeContext,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    }
    return true;
  }

  Widget _buildPage(HomeTab tab) {
    return switch (tab) {
      HomeTab.follow => const FollowPage(),
      HomeTab.hot => HotPage(reselect: _hotReselect),
      HomeTab.category => CategoryPage(reselect: _categoryReselect),
      HomeTab.mine => const MinePage(),
    };
  }

  void _select(HomeTab tab) {
    if (tab == _currentTab) {
      switch (tab) {
        case HomeTab.hot:
          _hotReselect.value++;
          break;
        case HomeTab.category:
          _categoryReselect.value++;
          break;
        default:
          break;
      }
      return;
    }
    setState(() {
      _currentTab = tab;
      _pages.putIfAbsent(tab, () => _buildPage(tab));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = context.watch<HomeSettingsStore>().tabOrder;
    final themeSettings = context.watch<ThemeSettingsStore>();
    final selectedIndex = tabs.indexOf(_currentTab).clamp(0, tabs.length - 1);

    return OrientationBuilder(
      builder: (context, orientation) {
        final isLandscape = orientation == Orientation.landscape;
        _isLandscape = isLandscape;
        final mediaQuery = MediaQuery.of(context);
        final pageMediaQuery = isLandscape
            ? mediaQuery
            : mediaQuery.copyWith(
                padding: mediaQuery.padding.copyWith(
                  bottom: mediaQuery.padding.bottom + _bottomNavHeight,
                ),
              );
        return Scaffold(
          extendBody: true,
          body: Row(
            children: [
              Visibility(
                visible: isLandscape,
                child: MediaQuery.removePadding(
                  context: context,
                  removeBottom: true,
                  child: Focus(
                    focusNode: _railFocusGroup,
                    canRequestFocus: false,
                    skipTraversal: true,
                    includeSemantics: false,
                    child: NavigationRail(
                      selectedIndex: selectedIndex,
                      onDestinationSelected: (index) => _select(tabs[index]),
                      labelType: NavigationRailLabelType.all,
                      destinations: tabs
                          .map(
                            (tab) => NavigationRailDestination(
                              icon: Icon(tab.icon),
                              selectedIcon: Icon(tab.selectedIcon),
                              label: Text(tab.title),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeBottom: false,
                  removeLeft: isLandscape,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        left: isLandscape
                            ? BorderSide(
                                color: Colors.grey.withAlpha(50),
                                width: 1,
                              )
                            : BorderSide.none,
                      ),
                    ),
                    child: MediaQuery(
                      data: pageMediaQuery,
                      child: IndexedStack(
                        index: selectedIndex,
                        children: [
                          for (final tab in tabs)
                            KeyedSubtree(
                              key: ValueKey(tab),
                              child: _pages[tab] ?? const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: Visibility(
            visible: !isLandscape,
            child: FrostedBar(
              showShadow: true,
              blur: 14,
              enabled: themeSettings.frostedBars,
              child: Focus(
                focusNode: _bottomNavFocusGroup,
                canRequestFocus: false,
                skipTraversal: true,
                includeSemantics: false,
                child: NavigationBar(
                  height: _bottomNavHeight,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  elevation: 0,
                  selectedIndex: selectedIndex,
                  onDestinationSelected: (index) => _select(tabs[index]),
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
                  destinations: tabs
                      .map(
                        (tab) => NavigationDestination(
                          icon: Icon(tab.icon),
                          selectedIcon: Icon(tab.selectedIcon),
                          label: tab.title,
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
