import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_sliver_prefetch.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/hot/controller.dart';
import 'package:PiliPlus/pages/popular_precious/view.dart';
import 'package:PiliPlus/pages/popular_series/view.dart';
import 'package:PiliPlus/pages/rank/view.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:material_ui/material_ui.dart';

class HotPage extends StatefulWidget {
  const HotPage({super.key});

  @override
  State<HotPage> createState() => _HotPageState();
}

class _HotPageState extends State<HotPage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  static int _nextControllerTag = 0;
  String? _controllerTag;
  late final HotController controller;
  bool _hasController = false;
  static const _tabIds = ['overall', 'weekly', 'precious'];
  int? _selected;
  final _seriesKey = GlobalKey<PopularSeriesPageState>();
  final _preciousKey = GlobalKey<PopularPreciousPageState>();
  bool _refreshingHot = false;
  final _tvPrefetch = TvSliverPrefetch();

  /// 长按顶栏当前项：把列表滚回页首，再走它自己的刷新链路。
  ///
  /// 三个页签的刷新各由自己的 controller 负责，这里只做转发；切换页签
  /// 仍走 [TvBrowseBar.onSelected]，不会触发刷新。
  void _refreshCurrentTab(int index) {
    switch (index) {
      case 0:
        _refreshHot();
      case 1:
        _seriesKey.currentState?.refreshFromTvTab();
      case 2:
        _preciousKey.currentState?.refreshFromTvTab();
    }
  }

  /// 综合热门：和下拉刷新同一条 controller 路径（[HotController.showRefresh]
  /// → `onRefresh`），在途标记 + `isLoading` 一起挡住遥控器连按。
  Future<void> _refreshHot() async {
    if (_refreshingHot || controller.isLoading) return;
    _refreshingHot = true;
    try {
      final scroll = controller.scrollController;
      if (scroll.hasClients) scroll.jumpTo(0);
      await controller.showRefresh();
    } finally {
      _refreshingHot = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasController) return;
    if (TvBrowseScope.maybeOf(context) != null ||
        ModalRoute.of(context)?.settings.name == '/hot') {
      _controllerTag = 'hot-page-${_nextControllerTag++}';
    }
    // The mobile home tab is still looked up by its untagged controller.
    controller = Get.put(HotController(), tag: _controllerTag);
    _hasController = true;
  }

  @override
  void dispose() {
    if (_controllerTag case final tag?) Get.delete<HotController>(tag: tag);
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  Widget _buildEntranceItem({
    required String iconUrl,
    required String title,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        spacing: 4,
        mainAxisSize: MainAxisSize.min,
        children: [
          NetworkImgLayer(width: 35, height: 35, type: .emote, src: iconUrl),
          Text(title, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  void _openRank() {
    try {
      final homeController = Get.find<HomeController>();
      final index = homeController.tabs.indexOf(HomeTabType.rank);
      if (index != -1) {
        homeController.tabController.animateTo(index);
      } else {
        Get.to(
          SimpleScaffold(
            appBar: FloraAppBar(title: const Text('排行榜')),
            body: const ViewSafeArea(child: RankPage()),
          ),
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scope = TvBrowseScope.maybeOf(context);
    if (scope == null) return _buildFeed(showEntrances: Pref.showHotRcmd);
    final selected = _selected ??= scope.initialTabIndex(_tabIds);
    return TvBrowsePane(
      header: TvBrowseBar(
        title: '热门',
        tabs: const ['综合热门', '每周必看', '入站必刷'],
        tabIds: _tabIds,
        selectedIndex: selected,
        onSelected: (index) {
          if (index != selected) setState(() => _selected = index);
        },
        onReselected: _refreshCurrentTab,
      ),
      child: TvBrowseStack(
        index: selected,
        children: [
          _buildFeed(showEntrances: false, tv: true),
          PopularSeriesPage.embedded(key: _seriesKey),
          PopularPreciousPage.embedded(key: _preciousKey),
        ],
      ),
    );
  }

  Widget _buildFeed({required bool showEntrances, bool tv = false}) =>
      refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          controller: controller.scrollController,
          slivers: [
            if (showEntrances)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const .only(left: 12, top: 12, right: 12),
                  child: Row(
                    mainAxisAlignment: .spaceEvenly,
                    children: [
                      _buildEntranceItem(
                        iconUrl: 'https://i0.hdslb.com/bfs/archive/a3f11218aaf4521b4967db2ae164ecd3052586b9.png',
                        title: '排行榜',
                        onTap: _openRank,
                      ),
                      _buildEntranceItem(
                        iconUrl: 'https://i0.hdslb.com/bfs/archive/552ebe8c4794aeef30ebd1568b59ad35f15e21ad.png',
                        title: '每周必看',
                        onTap: () => Get.toNamed('/popularSeries'),
                      ),
                      _buildEntranceItem(
                        iconUrl: 'https://i0.hdslb.com/bfs/archive/3693ec9335b78ca57353ac0734f36a46f3d179a9.png',
                        title: '入站必刷',
                        onTap: () => Get.toNamed('/popularPrecious'),
                      ),
                    ],
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.only(top: 7, bottom: 100),
              sliver: Obx(
                () => _buildBody(controller.loadingState.value, tv: tv),
              ),
            ),
          ],
        ),
      );

  Widget _buildBody(
    LoadingState<List<HotVideoItemModel>?> loadingState, {
    required bool tv,
  }) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (tv) {
                    _tvPrefetch.observe(
                      context,
                      response,
                      index,
                      canLoad: () => !controller.isLoading && !controller.isEnd,
                      load: controller.onLoadMore,
                    );
                  } else if (index == response.length - 1) {
                    controller.onLoadMore();
                  }
                  return VideoCardH(
                    videoItem: response[index],
                    onRemove: () => controller.loadingState
                      ..value.data!.removeAt(index)
                      ..refresh(),
                  );
                },
                itemCount: response.length,
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }
}
