import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/tv/tv_centered_grid.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/pages/rank/zone/controller.dart';
import 'package:PiliPlus/pages/rank/zone/widget/pgc_rank_item.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class ZonePage extends StatefulWidget {
  const ZonePage({
    super.key,
    this.rid,
    this.seasonType,
    this.controllerNamespace,
  });

  final String? controllerNamespace;

  final int? rid;
  final int? seasonType;

  @override
  State<ZonePage> createState() => ZonePageState();
}

class ZonePageState extends State<ZonePage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  late final ZoneController controller;

  @override
  void initState() {
    controller = Get.put(
      ZoneController(rid: widget.rid, seasonType: widget.seasonType),
      tag:
          '${widget.controllerNamespace ?? ''}${widget.rid}${widget.seasonType}',
    );
    super.initState();
  }

  @override
  bool get wantKeepAlive => true;

  bool _refreshing = false;

  /// 电视端：顶栏再次确认当前榜单时调用。
  ///
  /// 和下拉刷新走同一条 controller 路径（[ZoneController.showRefresh]
  /// → `onRefresh`），不新造刷新逻辑；在途标记 + controller 的 `isLoading`
  /// 一起挡住遥控器连按造成的重复请求。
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
    return refreshIndicator(
      key: controller.refreshKey,
      onRefresh: controller.onRefresh,
      child: PlatformUtils.isTv
          ? Obx(() => _buildTvBody(controller.loadingState.value))
          : _scrollBody(Obx(() => _buildBody(controller.loadingState.value))),
    );
  }

  static const _padding = EdgeInsets.only(top: 7, bottom: 100);

  Widget _scrollBody(Widget sliver) => CustomScrollView(
    controller: controller.scrollController,
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [SliverPadding(padding: _padding, sliver: sliver)],
  );

  Widget _buildTvBody(LoadingState<List<dynamic>?> state) {
    if (state case Success(response: final items?) when items.isNotEmpty) {
      void activate(int index, {bool autoPlay = false}) {
        final item = items[index];
        if (item is HotVideoItemModel) {
          pushVideoH(item, autoPlay: autoPlay);
        } else {
          PgcRankItem(item: item).open(autoFullScreen: autoPlay);
        }
      }

      return LayoutBuilder(
        builder: (context, constraints) {
          // Keep the horizontal-card layout's original responsive column count.
          final columns = math.max(
            1,
            ((constraints.maxWidth - _padding.horizontal) /
                    (gridDelegate.maxCrossAxisExtent +
                        gridDelegate.crossAxisSpacing))
                .ceil(),
          );
          return TvCenteredGrid(
            focusLabel: '分类视频网格',
            controller: controller.scrollController,
            padding: _padding,
            columns: columns,
            itemExtent: gridDelegate.mainAxisExtent,
            mainAxisSpacing: gridDelegate.mainAxisSpacing,
            crossAxisSpacing: gridDelegate.crossAxisSpacing,
            itemCount: items.length,
            itemBuilder: (context, index) => _buildCard(items, index),
            onActivate: activate,
            onLongActivate: (index) => activate(index, autoPlay: true),
          );
        },
      );
    }
    return _scrollBody(_buildBody(state));
  }

  Widget _buildCard(List<dynamic> items, int index) {
    final item = items[index];
    if (item is HotVideoItemModel) {
      return VideoCardH(
        videoItem: item,
        onRemove: () => controller.loadingState
          ..value.data!.removeAt(index)
          ..refresh(),
      );
    }
    return PgcRankItem(item: item);
  }

  Widget _buildBody(LoadingState<List<dynamic>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) => _buildCard(response, index),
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
