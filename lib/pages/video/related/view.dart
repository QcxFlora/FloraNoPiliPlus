import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/video/related/controller.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 相关推荐列表。
///
/// TV 布局下渲染成一列：真实相关（首批）→「更多推荐」小标题 → 现有推荐
/// feed 续批（触底加载）。常规布局仍保持原来的横卡网格。
class RelatedVideoPanel extends StatefulWidget {
  const RelatedVideoPanel({
    super.key,
    required this.heroTag,
    this.tvLayout = false,
  });
  final String heroTag;
  final bool tvLayout;
  @override
  State<RelatedVideoPanel> createState() => _RelatedVideoPanelState();
}

class _RelatedVideoPanelState extends State<RelatedVideoPanel> with GridMixin {
  late final RelatedController _relatedController;

  @override
  void initState() {
    super.initState();
    _relatedController = Get.putOrFind(
      RelatedController.new,
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tvLayout) {
      return Obx(
        () => _buildTvBody(_relatedController.loadingState.value),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.only(top: 7, bottom: 100),
      sliver: Obx(() => _buildBody(_relatedController.loadingState.value)),
    );
  }

  Widget _buildTvBody(LoadingState<List<RelatedVideoItem>?> state) {
    final controller = _relatedController;
    switch (state) {
      case Loading():
        return SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: FloraTokens.sp3),
            child: Text(
              '正在加载相关推荐…',
              style: TextStyle(
                color: FloraTokens.muted(ColorScheme.of(context)),
              ),
            ),
          ),
        );
      case Success(:final response):
        final items = response ?? const <RelatedVideoItem>[];
        if (items.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: FloraTokens.sp3),
              child: Text(
                '暂无相关推荐',
                style: TextStyle(
                  color: FloraTokens.muted(ColorScheme.of(context)),
                ),
              ),
            ),
          );
        }
        final relatedCount = controller.relatedCount.value ?? items.length;
        return SliverMainAxisGroup(
          slivers: [
            SliverList.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                // 首批相关与续批推荐之间只放一条细线小标题，明确来源。
                final showMoreHeader =
                    index == relatedCount && item.isContinuation;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showMoreHeader) const _MoreRecommendHeader(),
                    _TvRelatedVideoItem(
                      key: ValueKey('tv-related-${item.key ?? index}'),
                      item: item,
                    ),
                  ],
                );
              },
            ),
            SliverToBoxAdapter(child: _buildTvFooter(controller)),
          ],
        );
      case Error(:final errMsg):
        return SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: FloraTokens.sp3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: FloraTokens.sp2,
              children: [
                Text(errMsg ?? '加载相关推荐失败'),
                TvVideoAction(
                  key: const ValueKey('tv-related-retry'),
                  label: '重试',
                  onPressed: controller.onReload,
                ),
              ],
            ),
          ),
        );
    }
  }

  /// 列表末尾状态：加载中 / 失败可重试 / 没有更多 / 手动加载下一批。
  Widget _buildTvFooter(RelatedController controller) {
    final scheme = ColorScheme.of(context);
    final mutedStyle = TextStyle(
      fontSize: FloraTokens.fontLabel,
      color: FloraTokens.muted(scheme),
    );
    final Widget child;
    if (controller.loadingMore.value) {
      child = Text('正在加载更多推荐…', style: mutedStyle);
    } else if (controller.loadMoreError.value case final errMsg?) {
      child = Row(
        spacing: FloraTokens.sp2,
        children: [
          Expanded(child: Text(errMsg, style: mutedStyle)),
          TvVideoAction(
            key: const ValueKey('tv-related-more-retry'),
            label: '重试',
            onPressed: controller.retryMore,
          ),
        ],
      );
    } else if (controller.noMore.value) {
      child = Text('没有更多了', style: mutedStyle);
    } else {
      child = Align(
        alignment: Alignment.centerLeft,
        child: TvVideoAction(
          key: const ValueKey('tv-related-more'),
          label: '加载更多',
          onPressed: controller.loadMore,
        ),
      );
    }
    return Padding(
      key: const ValueKey('tv-related-footer'),
      padding: const EdgeInsets.symmetric(vertical: FloraTokens.sp3),
      child: child,
    );
  }

  Widget _buildBody(LoadingState<List<RelatedVideoItem>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  return VideoCardH(
                    videoItem: response[index],
                    onRemove: () => _relatedController.loadingState
                      ..value.data!.removeAt(index)
                      ..refresh(),
                  );
                },
                itemCount: response.length,
              )
            : const SliverToBoxAdapter(),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _relatedController.onReload,
      ),
    };
  }
}

/// 首批真实相关与续批推荐之间的细线小标题。
///
/// 只在这里声明「更多推荐」，不把它混进「相关推荐」；也不做返回按钮。
class _MoreRecommendHeader extends StatelessWidget {
  const _MoreRecommendHeader();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: FloraTokens.sp4, bottom: FloraTokens.sp2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: FloraTokens.sp2,
      children: [
        FloraSectionLabel(en: 'FOR YOU', zh: '更多推荐'),
        FloraStructureLine(),
      ],
    ),
  );
}

/// 单列紧凑记录，不复用需要网格固定高度的手机横卡。
class _TvRelatedVideoItem extends StatelessWidget {
  const _TvRelatedVideoItem({super.key, required this.item});

  static const double _coverWidth = 112;
  static const double _coverHeight = _coverWidth / Style.aspectRatio16x9;
  final RelatedVideoItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    void openDetail() => pushVideoH(item);
    void openPlayer() => pushVideoH(item, autoPlay: true);

    return TvPressWrapper(
      onShortPress: openDetail,
      onLongPress: openPlayer,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: openDetail,
          onLongPress: openPlayer,
          focusColor: scheme.primary.withValues(alpha: 0.12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: FloraTokens.line(scheme)),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(FloraTokens.sp2),
              child: Row(
                spacing: FloraTokens.sp2,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NetworkImgLayer(
                    src: item.cover,
                    width: _coverWidth,
                    height: _coverHeight,
                    borderRadius: BorderRadius.zero,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: FloraTokens.sp1,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: FloraTokens.fontCardTitle,
                          ),
                        ),
                        Text(
                          item.duration > 0
                              ? '${item.owner.name} · ${DurationUtils.formatDuration(item.duration)}'
                              : item.owner.name ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: FloraTokens.fontLabel,
                            color: FloraTokens.muted(scheme),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
