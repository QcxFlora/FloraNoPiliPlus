import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/common/widgets/tv/tv_centered_grid.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/models_new/sub/sub_detail/data.dart';
import 'package:PiliPlus/models_new/sub/sub_detail/media.dart';
import 'package:PiliPlus/pages/common/page_order/page_order_btn_mixin.dart';
import 'package:PiliPlus/pages/subscription_detail/controller.dart';
import 'package:PiliPlus/pages/subscription_detail/widget/sub_video_card.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SubDetailPage extends StatefulWidget {
  const SubDetailPage({super.key});

  @override
  State<SubDetailPage> createState() => _SubDetailPageState();

  static Future<void>? toSubDetailPage(
    int id, {
    String? heroTag,
    SubItemModel? subInfo,
  }) {
    return Get.toNamed(
      '/subDetail',
      arguments: {
        'id': id,
        'subInfo': subInfo,
        'heroTag': heroTag,
      },
    );
  }
}

class _SubDetailPageState extends State<SubDetailPage>
    with
        GridMixin,
        PageOrderBtnMixin<SubDetailPage, SubDetailData, SubDetailItemModel> {
  @override
  late final SubDetailController controller;
  TvBrowseFlow? _tvFlow;

  @override
  void initState() {
    super.initState();
    controller = Get.put(
      SubDetailController(),
      tag: Utils.makeHeroTag(Get.parameters['id']),
    );
    if (PlatformUtils.isTv) {
      _tvFlow = TvBrowseFlow()..moveTo(.content);
    }
  }

  @override
  void dispose() {
    _tvFlow?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    if (PlatformUtils.isTv) {
      return _buildTvPage(context, theme, padding);
    }
    return Material(
      color: theme.colorScheme.surface,
      child: refreshIndicator(
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _appBar(theme, padding),
            SliverPadding(
              padding: EdgeInsets.only(
                top: 7,
                left: padding.left,
                right: padding.right,
                bottom: padding.bottom + 100,
              ),
              sliver: Obx(
                () => _buildBody(controller.loadingState.value),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _reloadTv() {
    if (controller.isLoading) return;
    controller.onReload();
  }

  Widget _buildTvPage(
    BuildContext context,
    ThemeData theme,
    EdgeInsets padding,
  ) {
    final content = Obx(() {
      final state = controller.loadingState.value;
      return switch (state) {
        Loading() => const Center(child: CircularProgressIndicator()),
        Success(:final response) =>
          response == null || response.isEmpty
              ? _SubDetailTvNotice(
                  message: '合集暂无内容',
                  actionLabel: '刷新',
                  onAction: _reloadTv,
                )
              : TvCenteredGrid(
                  controller: controller.scrollController,
                  itemCount: response.length,
                  itemBuilder: (context, index) =>
                      _TvSubVideoCard(item: response[index]),
                  onActivate: (index) {
                    onPushSubVideo(response[index]);
                  },
                  onLoadMore: controller.onLoadMore,
                  hasMore: () => !controller.isEnd,
                  padding: EdgeInsets.fromLTRB(
                    16 + padding.left,
                    12,
                    16 + padding.right,
                    16 + padding.bottom,
                  ),
                ),
        Error(:final errMsg) => _SubDetailTvNotice(
          message: errMsg ?? '合集加载失败',
          actionLabel: '重试',
          onAction: _reloadTv,
        ),
      };
    });
    final flow = _tvFlow;
    final body = flow == null
        ? content
        : TvBrowseRegion(flow: flow, level: .content, child: content);
    return Obx(() {
      final loading = controller.loadingState.value;
      final info = controller.subInfo;
      final title = info?.title?.isNotEmpty == true ? info!.title! : '合集';
      final subtitle = loading is Loading
          ? '加载中…'
          : info != null
          ? '共${info.mediaCount ?? 0}条视频'
          : '';
      return SimpleScaffold(
        backgroundColor: theme.colorScheme.surface,
        appBar: FloraAppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle.isNotEmpty)
                Text(subtitle, style: theme.textTheme.labelSmall),
            ],
          ),
          actions: [pageOrderBtn, const SizedBox(width: 10)],
        ),
        body: body,
      );
    });
  }

  Widget _buildBody(LoadingState<List<SubDetailItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    controller.onLoadMore();
                  }
                  return SubVideoCardH(
                    videoItem: response[index],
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

  Widget _appBar(ThemeData theme, EdgeInsets padding) {
    final info = controller.subInfo;
    if (info != null) return _buildAppBar(theme, padding, info);
    return Obx(() {
      return switch (controller.loadingState.value) {
        Loading() || Error() => const FloraSliverAppBar(),
        Success() => _buildAppBar(
          theme,
          padding,
          controller.subInfo!,
        ),
      };
    });
  }

  Widget _buildAppBar(ThemeData theme, EdgeInsets padding, SubItemModel info) {
    final style = TextStyle(
      height: 1,
      fontSize: 12.5,
      color: theme.colorScheme.outline,
    );
    Widget cover = NetworkImgLayer(
      width: 176,
      height: 110,
      src: info.cover,
    );
    if (controller.heroTag != null) {
      cover = Hero(
        tag: controller.heroTag!,
        child: cover,
      );
    }
    return FloraSliverAppBar.medium(
      expandedHeight: kToolbarHeight + 132,
      pinned: true,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            info.title!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          Text(
            '共${info.mediaCount}条视频',
            style: theme.textTheme.labelMedium,
          ),
        ],
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.2),
              ),
            ),
          ),
          padding: EdgeInsets.only(
            top: kToolbarHeight + padding.top + 10,
            left: 12 + padding.left,
            right: 12,
            bottom: 12,
          ),
          child: Row(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cover,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        info.title!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () =>
                          Get.toNamed('/member?mid=${info.upper!.mid}'),
                      child: Text(
                        info.upper!.name!,
                        style: TextStyle(color: theme.colorScheme.primary),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('共${info.mediaCount}条视频', style: style),
                    const SizedBox(height: 4),
                    Text(
                      '${NumUtils.numFormat(info.viewCount ?? info.cntInfo?.play)}次播放',
                      style: style,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [pageOrderBtn, const SizedBox(width: 10)],
    );
  }
}

class _SubDetailTvNotice extends StatelessWidget {
  const _SubDetailTvNotice({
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

class _TvSubVideoCard extends StatelessWidget {
  const _TvSubVideoCard({required this.item});

  final SubDetailItemModel item;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final duration = item.duration;
    final play = item.cntInfo?.play;
    final subtitle = [
      DateFormatUtils.dateFormat(item.pubtime),
      if (play != null) '${NumUtils.numFormat(play)}播放',
    ].where((text) => text.isNotEmpty).join(' · ');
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
              if (duration != null && duration > 0)
                PBadge(
                  text: DurationUtils.formatDuration(duration),
                  right: 6,
                  bottom: 6,
                  type: PBadgeType.gray,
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
                    item.title ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.32,
                    ),
                  ),
                ),
                if (subtitle.isNotEmpty)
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
