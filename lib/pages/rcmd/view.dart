import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/tv/tv_centered_grid.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key});

  @override
  State<RcmdPage> createState() => RcmdPageState();
}

class RcmdPageState extends State<RcmdPage> with AutomaticKeepAliveClientMixin {
  final controller = Get.put(RcmdController());

  @override
  bool get wantKeepAlive => true;

  bool _refreshing = false;

  /// 长按电视顶栏当前分类时，复用原有的下拉刷新流程。
  /// 在途标记让长按和后台分页共用同一个 controller。
  Future<void> refreshFromTvTab() async {
    if (_refreshing || controller.isLoading) return;
    _refreshing = true;
    try {
      final scroll = controller.scrollController;
      if (scroll.hasClients) scroll.jumpTo(0);
      await controller.showRefresh();
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    // 电视端多一行轻量标题区（RECOMMEND / 推荐 + 结构细线）；桌面端那个
    // 悬浮 FAB 在 TV 上不出现，长按顶栏当前选项刷新。
    const isTv = PlatformUtils.isTv;
    final child = Container(
      clipBehavior: .hardEdge,
      margin: const .symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: isTv
            ? Column(
                crossAxisAlignment: .stretch,
                children: [
                  _tvHeader(),
                  Expanded(
                    child: Obx(
                      () => _buildTvBody(
                        colorScheme,
                        controller.loadingState.value,
                      ),
                    ),
                  ),
                ],
              )
            : _scrollBody(
                SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final delegate = _gridDelegate();
                    return Obx(
                      () => _buildBody(
                        colorScheme,
                        controller.loadingState.value,
                        delegate,
                      ),
                    );
                  },
                ),
                top: Style.cardSpace,
              ),
      ),
    );
    if (PlatformUtils.isDesktop && !isTv && Pref.showRefreshFAB) {
      return ScaffoldLayout(
        body: child,
        fab: Padding(
          padding: const .only(
            right: kFloatingActionButtonMargin,
            bottom: 80 + kFloatingActionButtonMargin,
          ),
          child: FloatingActionButton(
            tooltip: '刷新',
            onPressed: controller.toTopAndRefresh,
            backgroundColor: colorScheme.secondaryContainer,
            foregroundColor: colorScheme.onSecondaryContainer,
            child: const Icon(Icons.refresh),
          ),
        ),
      );
    }
    return child;
  }

  static const double _bottomPadding = 100;

  Widget _scrollBody(Widget sliver, {double top = 0}) => CustomScrollView(
    controller: controller.scrollController,
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [
      SliverPadding(
        padding: EdgeInsets.only(top: top, bottom: _bottomPadding),
        sliver: sliver,
      ),
    ],
  );

  /// 标题保持原高度，视频网格在剩余的有界空间内自己滚动。
  Widget _tvHeader() => const Padding(
    padding: .only(top: Style.cardSpace, bottom: FloraTokens.sp3),
    child: Column(
      crossAxisAlignment: .stretch,
      children: [
        FloraSectionLabel(en: 'RECOMMEND', zh: '推荐'),
        SizedBox(height: FloraTokens.sp2),
        FloraStructureLine(),
      ],
    ),
  );

  SliverGridDelegate _gridDelegate() => SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Pref.recommendCardWidth,
    childAspectRatio: Style.aspectRatio,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(90),
  );

  Widget _buildTvBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> state,
  ) => switch (state) {
    Success(response: final items?) when items.isNotEmpty => _buildTvGrid(
      colorScheme,
      items,
    ),
    Loading() => _scrollBody(
      SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = Pref.tvGridColumns;
          final cellWidth =
              (constraints.crossAxisExtent - Style.cardSpace * (columns - 1)) /
              columns;
          // 骨架的四行占位和内边距固定为 69，缩小文字时也要放得下。
          final textExtent = MediaQuery.textScalerOf(context)
              .scale(78)
              .clamp(69.0, double.infinity);
          return _buildSkeleton(
            SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: Style.cardSpace,
              crossAxisSpacing: Style.cardSpace,
              mainAxisExtent: cellWidth / Style.aspectRatio16x9 + textExtent,
            ),
          );
        },
      ),
    ),
    Success() => _scrollBody(HttpError(onReload: controller.onReload)),
    Error(:final errMsg) => _scrollBody(
      HttpError(errMsg: errMsg, onReload: controller.onReload),
    ),
  };

  void _refreshFromMarker() {
    if (PlatformUtils.isTv && (_refreshing || controller.isLoading)) return;
    controller
      ..animateToTop()
      ..onRefresh();
  }

  Widget _buildTvGrid(ColorScheme colorScheme, List<dynamic> items) {
    final lastRefreshAt = controller.lastRefreshAt;
    final marker =
        lastRefreshAt != null &&
            lastRefreshAt >= 0 &&
            lastRefreshAt <= items.length
        ? lastRefreshAt
        : null;
    int itemIndex(int index) =>
        marker != null && index > marker ? index - 1 : index;
    BaseRcmdVideoItemModel videoAt(int index) => items[itemIndex(index)];

    void activate(int index, {bool autoPlay = false}) {
      if (index == marker) {
        if (autoPlay) _refreshFromMarker();
      } else {
        VideoCardV.openVideo(videoAt(index), autoPlay: autoPlay);
      }
    }

    return TvCenteredGrid(
      focusLabel: '推荐视频网格',
      controller: controller.scrollController,
      padding: const EdgeInsets.only(bottom: _bottomPadding),
      itemCount: items.length + (marker == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == marker) {
          return _refreshMarker(
            colorScheme,
            _refreshFromMarker,
            longPress: true,
          );
        }
        final actualIndex = itemIndex(index);
        return VideoCardV(
          videoItem: videoAt(index),
          onRemove: () {
            final lastRefreshAt = controller.lastRefreshAt;
            if (lastRefreshAt != null && actualIndex < lastRefreshAt) {
              controller.lastRefreshAt = lastRefreshAt - 1;
            }
            controller.loadingState
              ..value.data!.removeAt(actualIndex)
              ..refresh();
          },
        );
      },
      onActivate: activate,
      onLongActivate: (index) => activate(index, autoPlay: true),
      onLoadMore: () async {
        if (!_refreshing) await controller.onLoadMore();
      },
    );
  }

  Widget _refreshMarker(
    ColorScheme colorScheme,
    VoidCallback onRefresh, {
    bool longPress = false,
  }) => GestureDetector(
    onTap: longPress ? null : onRefresh,
    onLongPress: longPress ? onRefresh : null,
    child: Card(
      child: Container(
        alignment: Alignment.center,
        padding: const .symmetric(horizontal: 10),
        child: Text(
          longPress ? '上次看到这里\n长按刷新' : '上次看到这里\n点击刷新',
          textAlign: .center,
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
      ),
    ),
  );

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState,
    SliverGridDelegate delegate,
  ) {
    return switch (loadingState) {
      Loading() => _buildSkeleton(delegate),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: delegate,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    controller.onLoadMore();
                  }
                  if (controller.lastRefreshAt != null) {
                    if (controller.lastRefreshAt == index) {
                      return _refreshMarker(colorScheme, _refreshFromMarker);
                    }
                    final actualIndex = index > controller.lastRefreshAt!
                        ? index - 1
                        : index;
                    return VideoCardV(
                      videoItem: response[actualIndex],
                      onRemove: () {
                        if (controller.lastRefreshAt != null &&
                            actualIndex < controller.lastRefreshAt!) {
                          controller.lastRefreshAt =
                              controller.lastRefreshAt! - 1;
                        }
                        controller.loadingState
                          ..value.data!.removeAt(actualIndex)
                          ..refresh();
                      },
                    );
                  } else {
                    return VideoCardV(
                      videoItem: response[index],
                      onRemove: () => controller.loadingState
                        ..value.data!.removeAt(index)
                        ..refresh(),
                    );
                  }
                },
                itemCount: controller.lastRefreshAt != null
                    ? response.length + 1
                    : response.length,
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  // TV 网格是「16:9 封面 + 固定 78 文字区」，骨架封面必须用同一比例，
  // 否则骨架比正式卡片高，文字区被压出 RenderFlex bottom overflow。
  // 非 TV 网格（mainAxisExtent 90 + 16:10）保持原来的 16:10。
  Widget _buildSkeleton(SliverGridDelegate delegate) => SliverGrid(
    gridDelegate: delegate,
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(
        aspectRatio: PlatformUtils.isTv
            ? Style.aspectRatio16x9
            : Style.aspectRatio,
      ),
    ),
  );
}
