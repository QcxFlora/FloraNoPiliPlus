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
import 'package:material_ui/material_ui.dart';

class PopularPreciousPage extends StatefulWidget {
  const PopularPreciousPage({super.key}) : _embedded = false;
  const PopularPreciousPage.embedded({super.key}) : _embedded = true;

  final bool _embedded;

  @override
  State<PopularPreciousPage> createState() => _PopularPreciousPageState();
}

class _PopularPreciousPageState extends State<PopularPreciousPage>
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

  @override
  Widget build(BuildContext context) {
    final body = refreshIndicator(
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
            appBar: AppBar(title: const Text('入站必刷')),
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
