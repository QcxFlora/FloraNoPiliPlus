import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/pages/popular_precious/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:material_ui/material_ui.dart';

class PopularPreciousPage extends StatefulWidget {
  const PopularPreciousPage({super.key}) : _embedded = false;
  const PopularPreciousPage.embedded({super.key}) : _embedded = true;

  final bool _embedded;

  @override
  State<PopularPreciousPage> createState() => PopularPreciousPageState();
}

class PopularPreciousPageState extends State<PopularPreciousPage>
    with GridMixin {
  static int _nextControllerTag = 0;
  late final String _controllerTag = 'popular-precious-${_nextControllerTag++}';
  late final PopularPreciousController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(PopularPreciousController(), tag: _controllerTag);
  }

  @override
  void dispose() {
    Get.delete<PopularPreciousController>(tag: _controllerTag);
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
        physics: const AlwaysScrollableScrollPhysics(),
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
            appBar: FloraAppBar(title: const Text('入站必刷')),
            body: body,
          );
  }

  Widget _buildBody(LoadingState<List<HotVideoItemModel>?> value) {
    switch (value) {
      case Loading():
        return gridSkeleton;
      case Success<List<HotVideoItemModel>?>(:final response):
        if (response == null || response.isEmpty) {
          return HttpError(onReload: _controller.onReload);
        }
        return SliverGrid.builder(
          gridDelegate: gridDelegate,
          itemCount: response.length,
          itemBuilder: (context, index) {
            final item = response[index];
            return VideoCardH(
              videoItem: item,
              onTap: () {
                PageUtils.toVideoPage(
                  bvid: item.bvid,
                  cid: item.cid!,
                  dimension: item.dimension,
                  extraArguments: {
                    'sourceType': SourceType.playlist,
                    'favTitle': '入站必刷',
                    'mediaId': _controller.mediaId,
                    'desc': true,
                    'oid': item.aid,
                    'isContinuePlaying': index != 0,
                  },
                );
              },
            );
          },
        );
      case Error(:final errMsg):
        return HttpError(errMsg: errMsg, onReload: _controller.onReload);
    }
  }
}
