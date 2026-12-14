import 'dart:math';

import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show ReloadScrollPhysics;
import 'package:PiliPlus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models_new/popular/popular_series_list/list.dart';
import 'package:PiliPlus/models_new/popular/popular_series_one/config.dart';
import 'package:PiliPlus/pages/popular_series/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:material_ui/material_ui.dart';

class PopularSeriesPage extends StatefulWidget {
  const PopularSeriesPage({super.key}) : _embedded = false;
  const PopularSeriesPage.embedded({super.key}) : _embedded = true;

  final bool _embedded;

  @override
  State<PopularSeriesPage> createState() => PopularSeriesPageState();
}

class PopularSeriesPageState extends State<PopularSeriesPage> with GridMixin {
  static int _nextControllerTag = 0;
  late final String _controllerTag = 'popular-series-${_nextControllerTag++}';
  late final PopularSeriesController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(PopularSeriesController(), tag: _controllerTag);
  }

  @override
  void dispose() {
    Get.delete<PopularSeriesController>(tag: _controllerTag);
    super.dispose();
  }

  bool _refreshing = false;

  /// 电视端：顶栏再次确认当前页签时调用。
  ///
  /// 滚回页首后走 `RefreshIndicator.show → onRefresh` 的原链路，不另造
  /// 刷新逻辑；在途标记和 `isLoading` 一起挡住遥控器连按。
  Future<void> refreshFromTvTab() async {
    if (_refreshing || _controller.isLoading) return;
    _refreshing = true;
    try {
      final scroll = _controller.scrollController;
      if (scroll.hasClients) scroll.jumpTo(0);
      await _controller.showRefresh();
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = refreshIndicator(
      key: _controller.refreshKey,
      onRefresh: _controller.onRefresh,
      child: CustomScrollView(
        controller: widget._embedded ? _controller.scrollController : null,
        physics: ReloadScrollPhysics(controller: _controller),
        slivers: [
          ViewSliverSafeArea(
            sliver: Obx(() => _buildBody(_controller.loadingState.value)),
          ),
        ],
      ),
    );
    return widget._embedded
        ? body
        : SimpleScaffold(
            appBar: FloraAppBar(
              title: Obx(() => Text(_controller.config.value?.name ?? '每周必看')),
            ),
            body: body,
          );
  }

  Widget _buildBody(LoadingState<List<HotVideoItemModel>?> value) {
    switch (value) {
      case Loading():
        return gridSkeleton;
      case Success<List<HotVideoItemModel>?>(:final response):
        Widget sliver;
        if (response != null && response.isNotEmpty) {
          sliver = SliverGrid.builder(
            gridDelegate: gridDelegate,
            itemCount: response.length,
            itemBuilder: (context, index) {
              final item = response[index];
              return VideoCardH(
                videoItem: item,
                onTap: () {
                  final config = _controller.config.value;
                  PageUtils.toVideoPage(
                    bvid: item.bvid,
                    cid: item.cid!,
                    dimension: item.dimension,
                    extraArguments: {
                      'sourceType': SourceType.playlist,
                      'favTitle': '每周必看 ${config?.label ?? ''}',
                      'mediaId': config?.mediaId,
                      'desc': true,
                      'oid': item.aid,
                      'isContinuePlaying': index != 0,
                    },
                  );
                },
              );
            },
          );
        } else {
          sliver = HttpError(onReload: _controller.onReload);
        }
        if (_controller.config.value case final config?) {
          sliver = SliverMainAxisGroup(
            slivers: [_buildSeriesList(config), sliver],
          );
        }
        return sliver;
      case Error(:final errMsg):
        return HttpError(errMsg: errMsg, onReload: _controller.onReload);
    }
  }

  Future<void> _selectSeries() async {
    final seriesList = _controller.seriesList;
    if (seriesList == null || seriesList.isEmpty) return;
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final width = min(
      min(
        size.width - padding.horizontal - 80,
        size.height - padding.vertical - 48,
      ),
      525.0,
    );
    if (width <= 0) return;
    final currIndex = seriesList.indexWhere(
      (e) => e.number == _controller.number,
    );
    final number = await showDialog<int>(
      context: context,
      builder: (context) => _SeriesPicker(
        seriesList: seriesList,
        selectedIndex: currIndex,
        width: width,
      ),
    );
    if (!mounted || number == null || _controller.isLoading) return;
    _controller
      ..number = number
      ..onReload();
  }

  Widget _buildSeriesList(PopularSeriesConfig config) {
    final colorScheme = ColorScheme.of(context);
    final label = Text.rich(
      style: TextStyle(
        height: 1,
        fontSize: 14,
        color: colorScheme.onSurfaceVariant,
      ),
      strutStyle: const StrutStyle(height: 1, leading: 0, fontSize: 14),
      TextSpan(
        children: [
          TextSpan(text: config.label ?? '选择期数'),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(
              size: 18,
              Icons.keyboard_arrow_down,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    Widget child = widget._embedded
        ? TextButton(onPressed: _selectSeries, child: label)
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _selectSeries,
            child: label,
          );
    if (_controller.reminder case final reminder?) {
      final text = Text(reminder, style: TextStyle(color: colorScheme.outline));
      child = Row(
        spacing: 16,
        children: [
          child,
          if (widget._embedded) Flexible(child: text) else text,
        ],
      );
    }
    return SliverFloatingHeaderWidget(
      backgroundColor: colorScheme.surface,
      child: Padding(padding: const .only(left: 14, bottom: 7), child: child),
    );
  }
}

class _SeriesPicker extends StatefulWidget {
  const _SeriesPicker({
    required this.seriesList,
    required this.selectedIndex,
    required this.width,
  });

  final List<PopularSeriesListItem> seriesList;
  final int selectedIndex;
  final double width;

  @override
  State<_SeriesPicker> createState() => _SeriesPickerState();
}

class _SeriesPickerState extends State<_SeriesPicker> {
  late final _scrollController = ScrollController(
    initialScrollOffset: max(
      0,
      widget.selectedIndex * 44 + 34 - widget.width / 2,
    ),
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    clipBehavior: Clip.hardEdge,
    child: SizedBox(
      width: widget.width,
      height: widget.width,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(vertical: 12),
        itemCount: widget.seriesList.length,
        itemExtent: 44,
        itemBuilder: (context, index) {
          final item = widget.seriesList[index];
          final isCurrent = index == widget.selectedIndex;
          final number = item.number;
          return ListTile(
            dense: true,
            minTileHeight: 44,
            enabled: !isCurrent && number != null,
            onTap: isCurrent || number == null
                ? null
                : () => Navigator.of(context).pop(number),
            title: Text(item.name ?? '', style: const TextStyle(fontSize: 14)),
            trailing: isCurrent ? const Icon(Icons.check, size: 20) : null,
            contentPadding: const EdgeInsetsGeometry.symmetric(horizontal: 16),
          );
        },
      ),
    ),
  );
}
