import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_centered_grid.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/fav/controller_scope.dart';
import 'package:PiliPlus/pages/fav/video/controller.dart';
import 'package:PiliPlus/pages/fav/video/widgets/item.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FavVideoPage extends StatefulWidget {
  const FavVideoPage({super.key});

  @override
  State<FavVideoPage> createState() => _FavVideoPageState();
}

class _FavVideoPageState extends State<FavVideoPage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  late final FavController _favController = FavControllerScope.of(context)
      .put(FavController.new);

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (TvBrowseScope.maybeOf(context) != null) return _buildTv(context);
    return refreshIndicator(
      onRefresh: _favController.onRefresh,
      child: CustomScrollView(
        controller: _favController.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(
              top: 7,
              bottom: 100 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            sliver: Obx(() => _buildBody(_favController.loadingState.value)),
          ),
        ],
      ),
    );
  }

  void _reload() {
    if (_favController.isLoading) return;
    _favController.onReload();
  }

  Future<void> _openFolder(FavFolderInfo item) async {
    final heroTag = Utils.makeHeroTag(item.fid);
    final res = await Get.toNamed(
      '/favDetail',
      arguments: item,
      parameters: {
        'heroTag': heroTag,
        'mediaId': item.id.toString(),
      },
    );
    if (!mounted || res != true) return;
    final state = _favController.loadingState;
    state.value.dataOrNull?.removeWhere((folder) => folder.id == item.id);
    state.refresh();
  }

  Widget _buildTv(BuildContext context) {
    return Obx(() {
      final state = _favController.loadingState.value;
      return switch (state) {
        Loading() => const Center(child: CircularProgressIndicator()),
        Success(:final response) =>
          response == null || response.isEmpty
              ? _FavTvNotice(
                  message: '暂无收藏夹',
                  actionLabel: '刷新',
                  onAction: _reload,
                )
              : TvCenteredGrid(
                  controller: _favController.scrollController,
                  itemCount: response.length,
                  itemBuilder: (context, index) =>
                      _TvFavFolderCard(item: response[index]),
                  onActivate: (index) {
                    _openFolder(response[index]);
                  },
                  onLoadMore: _favController.onLoadMore,
                  hasMore: () => !_favController.isEnd,
                ),
        Error(:final errMsg) => _FavTvNotice(
          message: errMsg ?? '收藏夹加载失败',
          actionLabel: '重试',
          onAction: _reload,
        ),
      };
    });
  }

  Widget _buildBody(LoadingState<List<FavFolderInfo>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (BuildContext context, int index) {
                  if (index == response.length - 1) {
                    _favController.onLoadMore();
                  }
                  final item = response[index];
                  String heroTag = Utils.makeHeroTag(item.fid);
                  return FavVideoItem(
                    heroTag: heroTag,
                    item: item,
                    onTap: () async {
                      final res = await Get.toNamed(
                        '/favDetail',
                        arguments: item,
                        parameters: {
                          'heroTag': heroTag,
                          'mediaId': item.id.toString(),
                        },
                      );
                      if (!mounted || res != true) return;
                      final state = _favController.loadingState;
                      state.value.dataOrNull?.removeWhere(
                        (folder) => folder.id == item.id,
                      );
                      state.refresh();
                    },
                  );
                },
                itemCount: response.length,
              )
            : HttpError(onReload: _favController.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _favController.onReload,
      ),
    };
  }
}

class _FavTvNotice extends StatelessWidget {
  const _FavTvNotice({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 44,
              color: scheme.onSurfaceVariant,
            ),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
            ),
            FilledButton.tonal(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _TvFavFolderCard extends StatelessWidget {
  const _TvFavFolderCard({required this.item});

  final FavFolderInfo item;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final subtitle = [
      '${item.mediaCount}个内容',
      if (item.attr != -1) BiliUtils.isPublicFavText(item.attr),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => NetworkImgLayer(
                  src: item.cover,
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  borderRadius: BorderRadius.zero,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.32,
                    ),
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
