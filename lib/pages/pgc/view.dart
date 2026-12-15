import 'dart:math';

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/button/more_btn.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_sliver_prefetch.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/fav_type.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models_new/fav/fav_pgc/list.dart';
import 'package:PiliPlus/models_new/pgc/pgc_index_result/list.dart';
import 'package:PiliPlus/models_new/pgc/pgc_timeline/result.dart';
import 'package:PiliPlus/pages/pgc/controller.dart';
import 'package:PiliPlus/pages/pgc/widgets/pgc_card_v.dart';
import 'package:PiliPlus/pages/pgc/widgets/pgc_card_v_timeline.dart';
import 'package:PiliPlus/pages/pgc_index/controller.dart';
import 'package:PiliPlus/pages/pgc_index/view.dart';
import 'package:PiliPlus/pages/pgc_index/widgets/pgc_card_v_pgc_index.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:material_ui/material_ui.dart';

class PgcPage extends StatefulWidget {
  const PgcPage({super.key, required this.tabType});

  final HomeTabType tabType;

  @override
  State<PgcPage> createState() => _PgcPageState();
}

class _PgcPageState extends State<PgcPage> with AutomaticKeepAliveClientMixin {
  // Matches the existing cinema index route's titles and indexType values.
  static const _cinemaTabs = ['全部', '电影', '电视剧', '纪录片', '综艺'];
  static const _cinemaTypes = [102, 2, 5, 3, 7];
  static const _cinemaTabIds = [
    'all',
    'movie',
    'television',
    'documentary',
    'variety',
  ];
  static const _bangumiTabIds = ['feed', 'timeline'];
  static int _nextControllerTag = 0;

  late final PgcController controller;
  String? _tvTag;
  bool _hasController = false;
  int _selected = 0;
  final _cinemaControllers = <int, PgcIndexController>{};
  bool _refreshingRcmd = false;
  final _cinemaRefreshing = <int>{};
  final _tvPrefetch = TvSliverPrefetch();
  final _cinemaPrefetch = <PgcIndexController, TvSliverPrefetch>{};

  bool get _isBangumi => widget.tabType == HomeTabType.bangumi;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasController) return;
    final scope = TvBrowseScope.maybeOf(context);
    if (scope != null) {
      _tvTag = 'pgc-tv-${_nextControllerTag++}';
    }
    controller = Get.put(
      PgcController(tabType: widget.tabType),
      tag: _tvTag ?? widget.tabType.name,
    );
    _hasController = true;
    if (scope != null) _setSelection(scope.initialTabIndex(_tabIds));
  }

  List<String> get _tabIds => !_isBangumi
      ? _cinemaTabIds
      : controller.showPgcTimeline
      ? _bangumiTabIds
      : const ['feed'];

  @override
  void dispose() {
    if (_tvTag case final tag?) {
      for (final index in _cinemaControllers.keys) {
        Get.delete<PgcIndexController>(tag: '$tag-$index');
      }
      Get.delete<PgcController>(tag: tag);
    }
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  void _selectTab(int index) {
    if (_selected != index) setState(() => _setSelection(index));
  }

  void _setSelection(int index) {
    _selected = index;
    if (!_isBangumi && index > 0) {
      // Do not reuse the numeric GetX tags owned by the standalone index.
      _cinemaControllers.putIfAbsent(
        index,
        () => Get.put(
          PgcIndexController(_cinemaTypes[index]),
          tag: '$_tvTag-$index',
        ),
      );
    }
  }

  /// 顶栏已选项再次确认（OK / 再点一次）时调用：只刷新当前页自己的内容，
  /// 不重新选中。三个页签各走它真实的刷新入口，不新造查询逻辑；切换页签
  /// 仍走 [_selectTab]，不会触发刷新。
  Future<void> _reselectTab(int index) async {
    if (index != _selected) return;
    if (index == 0) {
      await _refreshRecommendations();
    } else if (_isBangumi) {
      await controller.queryPgcTimeline();
    } else {
      await _refreshCinemaTab(index);
    }
  }

  /// 推荐页：和下拉刷新同一条 controller 路径（[PgcController.showRefresh]
  /// → `onRefresh`），在途标记 + `isLoading` 一起挡住遥控器连按造成的重复
  /// 请求，初次加载期间也不会再插一次。
  Future<void> _refreshRecommendations() async {
    if (_refreshingRcmd || controller.isLoading) return;
    _refreshingRcmd = true;
    try {
      final scroll = controller.scrollController;
      if (scroll.hasClients) scroll.jumpTo(0);
      await controller.showRefresh();
    } finally {
      _refreshingRcmd = false;
    }
  }

  /// 电影/电视剧等分类页：条件已就绪时走列表自己的 `onRefresh`，否则重取
  /// 筛选条件——和分类页刷新指示器同一条重试路径。已选条件、页码、选中项
  /// 都不动。
  Future<void> _refreshCinemaTab(int index) async {
    final indexController = _cinemaControllers[index];
    if (indexController == null) return;
    // 初次加载 / 上一次刷新还没回来时不重复请求。
    if (indexController.isLoading ||
        indexController.conditionState.value is Loading) {
      return;
    }
    if (!_cinemaRefreshing.add(index)) return;
    try {
      final scroll = indexController.scrollController;
      if (scroll.hasClients) scroll.jumpTo(0);
      await _reloadCinemaIndex(indexController);
    } finally {
      _cinemaRefreshing.remove(index);
    }
  }

  Future<void> _reloadCinemaIndex(PgcIndexController indexController) {
    if (indexController.conditionState.value is Success) {
      return indexController.onRefresh();
    }
    indexController.conditionState.value = LoadingState.loading();
    return indexController.getPgcIndexCondition();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    if (TvBrowseScope.maybeOf(context) == null) {
      return _buildRecommendations(theme);
    }
    final tabs = _isBangumi
        ? controller.showPgcTimeline
              ? const ['推荐', '追番时间表']
              : const ['推荐']
        : _cinemaTabs;
    return TvBrowsePane(
      header: TvBrowseBar(
        title: widget.tabType.label,
        tabs: tabs,
        tabIds: _tabIds,
        selectedIndex: _selected,
        onSelected: _selectTab,
        onReselected: _reselectTab,
        actions: _isBangumi
            ? IconButton(
                tooltip: '番剧索引',
                onPressed: () => Get.to(const PgcIndexPage()),
                icon: const Icon(Icons.filter_list),
              )
            : null,
      ),
      child: TvBrowseStack(
        index: _selected,
        children: [
          _buildRecommendations(theme, inBrowseShell: true),
          if (_isBangumi && controller.showPgcTimeline)
            _TvPgcTimeline(controller: controller),
          if (!_isBangumi)
            for (var index = 1; index < tabs.length; index++)
              switch (_cinemaControllers[index]) {
                final indexController? => _buildCinemaIndex(indexController),
                null => const SizedBox.shrink(),
              },
        ],
      ),
    );
  }

  Widget _buildRecommendations(ThemeData theme, {bool inBrowseShell = false}) {
    return refreshIndicator(
      key: controller.refreshKey,
      onRefresh: controller.onRefresh,
      child: CustomScrollView(
        controller: controller.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          _buildFollow(theme),
          if (!inBrowseShell && controller.showPgcTimeline)
            SliverToBoxAdapter(
              child: SizedBox(
                height:
                    Grid.smallCardWidth / 2 / 0.75 +
                    MediaQuery.textScalerOf(context).scale(96),
                child: Obx(
                  () => _buildTimeline(theme, controller.timelineState.value),
                ),
              ),
            ),
          ..._buildRcmd(theme, inBrowseShell: inBrowseShell),
        ],
      ),
    );
  }

  Widget _buildCinemaIndex(PgcIndexController indexController) {
    return refreshIndicator(
      onRefresh: () => _reloadCinemaIndex(indexController),
      child: CustomScrollView(
        controller: indexController.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Style.safeSpace,
              12,
              Style.safeSpace,
              100,
            ),
            sliver: Obx(
              () => switch (indexController.conditionState.value) {
                Loading() => linearLoading,
                Error(:final errMsg) => HttpError(
                  errMsg: errMsg,
                  onReload: () => _reloadCinemaIndex(indexController),
                ),
                Success() => _buildRcmdBody(
                  indexController.loadingState.value,
                  onLoadMore: indexController.onLoadMore,
                  onReload: indexController.onReload,
                  showLoading: true,
                  prefetch: _cinemaPrefetch.putIfAbsent(
                    indexController,
                    TvSliverPrefetch.new,
                  ),
                  canLoad: () =>
                      !indexController.isLoading && !indexController.isEnd,
                ),
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeline(
    ThemeData theme,
    LoadingState<List<TimelineResult>?> loadingState,
  ) => switch (loadingState) {
    Loading() => m3eLoading,
    Success(:final response) =>
      response != null && response.isNotEmpty
          ? Builder(
              builder: (context) {
                final initialIndex = max(
                  0,
                  response.indexWhere((item) => item.isToday == 1),
                );
                return DefaultTabController(
                  initialIndex: initialIndex,
                  length: response.length,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 16),
                          Text('追番时间表', style: theme.textTheme.titleMedium),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TabBar(
                              isScrollable: true,
                              tabAlignment: TabAlignment.start,
                              dividerHeight: 0,
                              overlayColor: const WidgetStatePropertyAll(
                                Colors.transparent,
                              ),
                              splashFactory: NoSplash.splashFactory,
                              padding: const EdgeInsets.only(right: 10),
                              indicatorPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 10,
                              ),
                              indicator: BoxDecoration(
                                color: theme.colorScheme.secondaryContainer,
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(20),
                                ),
                              ),
                              indicatorSize: TabBarIndicatorSize.tab,
                              labelColor:
                                  theme.colorScheme.onSecondaryContainer,
                              labelStyle:
                                  TabBarTheme.of(context).labelStyle
                                      ?.copyWith(fontSize: 14) ??
                                  const TextStyle(fontSize: 14),
                              dividerColor: Colors.transparent,
                              tabs: [
                                for (final day in response)
                                  Tab(text: _timelineDayLabel(day)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          physics: const NeverScrollableScrollPhysics(),
                          children: response.map((item) {
                            final episodes = item.episodes;
                            if (episodes == null || episodes.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              scrollDirection: Axis.horizontal,
                              itemCount: episodes.length,
                              padding: EdgeInsets.zero,
                              itemBuilder: (context, index) {
                                return Container(
                                  width: Grid.smallCardWidth / 2,
                                  margin: EdgeInsets.only(
                                    left: Style.safeSpace,
                                    right: index == episodes.length - 1
                                        ? Style.safeSpace
                                        : 0,
                                  ),
                                  child: PgcCardVTimeline(
                                    item: episodes[index],
                                  ),
                                );
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                );
              },
            )
          : const SizedBox.shrink(),
    Error(:final errMsg) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: controller.queryPgcTimeline,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        child: Text(errMsg ?? '', textAlign: TextAlign.center),
      ),
    ),
  };

  List<Widget> _buildRcmd(ThemeData theme, {required bool inBrowseShell}) => [
    if (!inBrowseShell) _buildRcmdTitle(theme),
    SliverPadding(
      padding: EdgeInsets.fromLTRB(
        Style.safeSpace,
        inBrowseShell ? 12 : 0,
        Style.safeSpace,
        100,
      ),
      sliver: Obx(
        () => _buildRcmdBody(
          controller.loadingState.value,
          onLoadMore: controller.onLoadMore,
          onReload: controller.onReload,
          showLoading: inBrowseShell,
          prefetch: inBrowseShell ? _tvPrefetch : null,
          canLoad: () => !controller.isLoading && !controller.isEnd,
        ),
      ),
    ),
  ];

  Widget _buildRcmdTitle(ThemeData theme) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 10, left: 16, right: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('推荐', style: theme.textTheme.titleMedium),
          moreTextButton(
            padding: const EdgeInsets.symmetric(vertical: 2),
            onTap: () {
              if (widget.tabType == HomeTabType.bangumi) {
                Get.to(const PgcIndexPage());
              } else {
                List<String> titles = const ['全部', '电影', '电视剧', '纪录片', '综艺'];
                List<int> types = const [102, 2, 5, 3, 7];
                Get.to(
                  SimpleScaffold(
                    appBar: FloraAppBar(title: const Text('索引')),
                    body: DefaultTabController(
                      length: types.length,
                      child: Builder(
                        builder: (context) {
                          return Column(
                            children: [
                              ViewSafeArea(
                                child: TabBar(
                                  tabs: titles
                                      .map((title) => Tab(text: title))
                                      .toList(),
                                  onTap: (index) {
                                    try {
                                      if (!DefaultTabController.of(context)
                                          .indexIsChanging) {
                                        Get.find<PgcIndexController>(
                                          tag: types[index].toString(),
                                        ).animateToTop();
                                      }
                                    } catch (_) {}
                                  },
                                ),
                              ),
                              Expanded(
                                child: tabBarView(
                                  children: types
                                      .map(
                                        (type) => PgcIndexPage(indexType: type),
                                      )
                                      .toList(),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                );
              }
            },
            color: theme.colorScheme.secondary,
          ),
        ],
      ),
    ),
  );

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Grid.smallCardWidth * 0.6,
    childAspectRatio: 0.75,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(50),
  );

  Widget _buildRcmdBody(
    LoadingState<List<PgcIndexItem>?> loadingState, {
    required Future<void> Function() onLoadMore,
    required VoidCallback onReload,
    required bool showLoading,
    TvSliverPrefetch? prefetch,
    required bool Function() canLoad,
  }) {
    return switch (loadingState) {
      Loading() => showLoading ? linearLoading : const SliverToBoxAdapter(),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (prefetch != null) {
                    prefetch.observe(
                      context,
                      response,
                      index,
                      canLoad: canLoad,
                      load: onLoadMore,
                    );
                  } else if (index == response.length - 1) {
                    onLoadMore();
                  }
                  return PgcCardVPgcIndex(item: response[index]);
                },
                itemCount: response.length,
              )
            : HttpError(onReload: onReload),
      Error(:final errMsg) => HttpError(errMsg: errMsg, onReload: onReload),
    };
  }

  Widget _buildFollow(ThemeData theme) => SliverToBoxAdapter(
    child: Obx(
      () => controller.accountService.isLogin.value
          ? Column(
              children: [
                _buildFollowTitle(theme),
                SizedBox(
                  height:
                      Grid.smallCardWidth / 2 / 0.75 +
                      MediaQuery.textScalerOf(context).scale(50),
                  child: Obx(
                    () => _buildFollowBody(controller.followState.value),
                  ),
                ),
              ],
            )
          : const SizedBox.shrink(),
    ),
  );

  Widget _buildFollowTitle(ThemeData theme) => Padding(
    padding: const EdgeInsets.only(left: 16),
    child: Row(
      children: [
        Obx(
          () => Text(
            '最近${widget.tabType == HomeTabType.bangumi ? '追番' : '追剧'}${controller.followCount.value == -1 ? '' : ' ${controller.followCount.value}'}',
            style: theme.textTheme.titleMedium,
          ),
        ),
        const Spacer(),
        IconButton(
          tooltip: '刷新',
          onPressed: () => controller
            ..followPage = 1
            ..followEnd = false
            ..queryPgcFollow(),
          icon: const Icon(Icons.refresh, size: 20),
        ),
        Obx(
          () => controller.accountService.isLogin.value
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: moreTextButton(
                    text: '查看全部',
                    onTap: () => Get.toNamed(
                      '/fav',
                      arguments: widget.tabType == HomeTabType.bangumi
                          ? FavTabType.bangumi.index
                          : FavTabType.cinema.index,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    color: theme.colorScheme.secondary,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );

  Widget _buildFollowBody(LoadingState<List<FavPgcItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() => m3eLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? ListView.builder(
                controller: controller.followController,
                scrollDirection: Axis.horizontal,
                itemCount: response.length,
                padding: EdgeInsets.zero,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    controller.queryPgcFollow(false);
                  }
                  return Container(
                    width: Grid.smallCardWidth / 2,
                    margin: EdgeInsets.only(
                      left: Style.safeSpace,
                      right: index == response.length - 1 ? Style.safeSpace : 0,
                    ),
                    child: PgcCardV(item: response[index]),
                  );
                },
              )
            : Center(
                child: Text(
                  '还没有${widget.tabType == HomeTabType.bangumi ? '追番' : '追剧'}',
                ),
              ),
      Error(:final errMsg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        child: Text(errMsg ?? '', textAlign: TextAlign.center),
      ),
    };
  }
}

String _timelineDayLabel(TimelineResult day) {
  if (day.isToday == 1) return '${day.date ?? ''} 今天';
  const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
  final weekday = day.dayOfWeek ?? 0;
  return weekday >= 1 && weekday <= weekdays.length
      ? '${day.date ?? ''} 周${weekdays[weekday - 1]}'
      : day.date ?? '';
}

class _TvPgcTimeline extends StatefulWidget {
  const _TvPgcTimeline({required this.controller});

  final PgcController controller;

  @override
  State<_TvPgcTimeline> createState() => _TvPgcTimelineState();
}

class _TvPgcTimelineState extends State<_TvPgcTimeline> {
  int? _dateTs;

  @override
  Widget build(BuildContext context) => refreshIndicator(
    onRefresh: widget.controller.queryPgcTimeline,
    child: CustomScrollView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        Obx(
          () => switch (widget.controller.timelineState.value) {
            Loading() => linearLoading,
            Success(:final response) =>
              response == null || response.isEmpty
                  ? HttpError(onReload: widget.controller.queryPgcTimeline)
                  : _buildSchedule(response),
            Error(:final errMsg) => HttpError(
              errMsg: errMsg,
              onReload: widget.controller.queryPgcTimeline,
            ),
          },
        ),
      ],
    ),
  );

  Widget _buildSchedule(List<TimelineResult> days) {
    final selected = _dateTs == null
        ? -1
        : days.indexWhere((day) => day.dateTs == _dateTs);
    final index = selected >= 0
        ? selected
        : max(0, days.indexWhere((day) => day.isToday == 1));
    final episodes = days[index].episodes;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Style.safeSpace),
            child: Align(
              alignment: Alignment.centerLeft,
              child: DropdownButton<int>(
                value: index,
                onChanged: (next) {
                  if (next != null) {
                    setState(() => _dateTs = days[next].dateTs);
                  }
                },
                items: [
                  for (var i = 0; i < days.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${days[i].date ?? ''}${days[i].isToday == 1 ? ' 今天' : ''}',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (episodes == null || episodes.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(Style.safeSpace),
              child: Text('当天没有更新'),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Style.safeSpace,
              12,
              Style.safeSpace,
              32,
            ),
            sliver: SliverGrid.builder(
              key: ValueKey(index),
              gridDelegate: SliverGridDelegateWithExtentAndRatio(
                mainAxisSpacing: Style.cardSpace,
                crossAxisSpacing: Style.cardSpace,
                maxCrossAxisExtent: Grid.smallCardWidth * 0.6,
                childAspectRatio: 0.75,
                mainAxisExtent: MediaQuery.textScalerOf(context).scale(50),
              ),
              itemCount: episodes.length,
              itemBuilder: (context, index) =>
                  PgcCardVTimeline(item: episodes[index]),
            ),
          ),
      ],
    );
  }
}
