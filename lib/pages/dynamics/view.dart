import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/pages/common/common_page.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel.dart';
import 'package:PiliPlus/pages/dynamics_create/view.dart';
import 'package:PiliPlus/pages/dynamics_tab/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide DraggableScrollableSheet;

class DynamicsPage extends StatefulWidget {
  const DynamicsPage({super.key});

  @override
  State<DynamicsPage> createState() => _DynamicsPageState();
}

class _DynamicsPageState extends CommonPageState<DynamicsPage>
    with AutomaticKeepAliveClientMixin {
  final _dynamicsController = Get.putOrFind(DynamicsController.new);
  static final _tabIds = DynamicsTabType.values.map((type) => type.name).toList();
  static final _tabLabels = DynamicsTabType.values
      .map((type) => type.label)
      .toList(growable: false);
  UpPanelPosition get upPanelPosition => _dynamicsController.upPanelPosition;
  late final MainController _mainController = Get.find<MainController>();

  bool _restoredTvTab = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = TvBrowseScope.maybeOf(context);
    if (scope == null || _restoredTvTab) return;
    _restoredTvTab = true;
    final tabs = _dynamicsController.tabController;
    final index = scope.initialTabIndex(_tabIds, fallback: tabs.index);
    // UP is picked from the account's followed list, not a fixed category.
    tabs.index = index == DynamicsTabType.up.index ? 0 : index;
  }

  @override
  bool get wantKeepAlive => true;

  Widget _createDynamicBtn(
    ColorScheme colorScheme, {
    bool isRight = true,
  }) => Container(
    width: 34,
    height: 34,
    margin: isRight ? const .only(right: 16) : const .only(left: 16),
    child: IconButton(
      tooltip: '发布动态',
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        backgroundColor: WidgetStatePropertyAll(colorScheme.secondaryContainer),
      ),
      onPressed: () => CreateDynPanel.onCreateDyn(context),
      icon: Icon(Icons.add, size: 18, color: colorScheme.onSecondaryContainer),
    ),
  );

  Widget upPanelPart(ColorScheme colorScheme) {
    final isTop = upPanelPosition == .top;
    final needBg = upPanelPosition.index > 2;
    return Material(
      type: needBg ? .canvas : .transparency,
      color: needBg ? colorScheme.surface : null,
      child: SizedBox(
        width: isTop ? null : 64,
        height: isTop ? 76 : null,
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (notification) {
            final metrics = notification.metrics;
            if (metrics.pixels >= metrics.maxScrollExtent - 300) {
              _dynamicsController.onLoadMore();
            }
            return false;
          },
          child: Obx(
            () => _buildUpPanel(_dynamicsController.loadingState.value),
          ),
        ),
      ),
    );
  }

  Widget _buildUpPanel(LoadingState<FollowUpModel> upState) {
    return switch (upState) {
      Loading() => const SizedBox.shrink(),
      Success(:final response) => UpPanel(
        upData: response,
        dynamicsController: _dynamicsController,
      ),
      Error() => Center(
        child: IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: _dynamicsController.onReload,
        ),
      ),
    };
  }

  bool get checkPage =>
      _mainController.navigationBars[0] != .dynamics &&
      _mainController.selectedIndex.value == 0;

  @override
  bool onNotificationType1(UserScrollNotification notification) {
    if (checkPage) {
      return false;
    }
    return super.onNotificationType1(notification);
  }

  @override
  bool onNotificationType2(ScrollNotification notification) {
    if (checkPage) {
      return false;
    }
    return super.onNotificationType2(notification);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    final inTvBrowse = TvBrowseScope.maybeOf(context) != null;
    final tabController = _dynamicsController.tabController;

    Widget? drawer;
    Widget? endDrawer;

    Widget? leading;
    Widget actions;

    final pages = [
      for (final type in DynamicsTabType.values) DynamicsTabPage(dynamicsType: type),
    ];
    Widget child = inTvBrowse
        ? ListenableBuilder(
            listenable: tabController,
            builder: (context, _) => TvBrowseStack(
              index: tabController.index,
              children: pages,
            ),
          )
        : tabBarView(controller: tabController, children: pages);

    switch (upPanelPosition) {
      case .top:
        child = Column(
          children: [
            upPanelPart(colorScheme),
            Expanded(child: child),
          ],
        );
        actions = _createDynamicBtn(colorScheme);
      case .leftFixed:
        child = Row(
          children: [
            upPanelPart(colorScheme),
            Expanded(child: child),
          ],
        );
        actions = _createDynamicBtn(colorScheme);
      case .rightFixed:
        child = Row(
          children: [
            Expanded(child: child),
            upPanelPart(colorScheme),
          ],
        );
        actions = _createDynamicBtn(colorScheme);
      case .leftDrawer:
        drawer = upPanelPart(colorScheme);
        actions = _createDynamicBtn(colorScheme);
        leading = const DrawerButton();
      case .rightDrawer:
        endDrawer = upPanelPart(colorScheme);
        leading = _createDynamicBtn(colorScheme, isRight: false);
        actions = const EndDrawerButton();
    }

    final appBar = inTvBrowse
        ? PreferredSize(
            preferredSize: const .fromHeight(TvBrowseBar.height),
            child: ListenableBuilder(
              listenable: tabController,
              builder: (context, _) => TvBrowseBar(
                tabs: _tabLabels.take(DynamicsTabType.up.index).toList(),
                tabIds: _tabIds.take(DynamicsTabType.up.index).toList(),
                selectedIndex: tabController.index,
                onSelected: _selectTvTab,
                onReselected: _refreshTvTab,
                leading: leading,
                actions: actions,
              ),
            ),
          )
        : PreferredSize(
            preferredSize: const .fromHeight(50),
            child: Row(
              children: [
                ?leading,
                Expanded(
                  child: TabBar(
                    dividerHeight: 0,
                    isScrollable: true,
                    tabAlignment: .start,
                    dividerColor: Colors.transparent,
                    labelColor: colorScheme.primary,
                    indicatorColor: colorScheme.primary,
                    controller: tabController,
                    unselectedLabelColor: colorScheme.onSurface,
                    labelStyle:
                        TabBarTheme.of(context).labelStyle
                            ?.copyWith(fontSize: 13) ??
                        const TextStyle(fontSize: 13),
                    tabs: DynamicsTabType.values
                        .map((e) => Tab(text: e.label))
                        .toList(),
                    onTap: (_) {
                      if (!tabController.indexIsChanging) {
                        _dynamicsController.animateToTop();
                      }
                    },
                  ),
                ),
                actions,
              ],
            ),
          );

    return Scaffold(
      primary: false,
      resizeToAvoidBottomInset: false,
      backgroundColor: Colors.transparent,
      appBar: appBar,
      drawer: drawer,
      endDrawer: endDrawer,
      body: inTvBrowse ? TvBrowseContent(child: child) : onBuild(child),
    );
  }

  void _selectTvTab(int index) {
    final tabController = _dynamicsController.tabController;
    if (index != tabController.index) tabController.index = index;
  }

  /// Reselecting the current TV tab refreshes the live feed only. The fallback
  /// pull-down path (`showRefresh`) also refreshes the UP follow panel, which is
  /// not wanted here.
  void _refreshTvTab(int index) {
    final tabController = _dynamicsController.tabController;
    if (tabController.index != index || tabController.indexIsChanging) return;
    final controller = _dynamicsController.controller;
    if (controller == null || controller.isLoading) return;
    _dynamicsController.animateToTop();
    controller.onRefresh();
  }
}
