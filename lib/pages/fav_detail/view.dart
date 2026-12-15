import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/common/widgets/tv/tv_centered_grid.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/audio/view.dart';
import 'package:PiliPlus/pages/common/page_order/page_order_btn_mixin.dart';
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/pages/fav_detail/controller.dart';
import 'package:PiliPlus/pages/fav_detail/widget/fav_video_card.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:material_ui/material_ui.dart';

class FavDetailPage extends StatefulWidget {
  const FavDetailPage({super.key});

  @override
  State<FavDetailPage> createState() => _FavDetailPageState();
}

class _FavDetailPageState extends State<FavDetailPage>
    with
        GridMixin,
        PageOrderBtnMixin<FavDetailPage, FavDetailData, FavDetailItemModel> {
  @override
  late final FavDetailController controller;
  late String mediaId;
  TvBrowseFlow? _tvFlow;

  @override
  void initState() {
    super.initState();
    mediaId = Get.parameters['mediaId']!;
    controller = Get.put(
      FavDetailController(),
      tag: Utils.makeHeroTag(mediaId),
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

  late EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    padding = MediaQuery.viewPaddingOf(context);
    if (PlatformUtils.isTv) return _buildTvPage(context, theme);
    return Obx(
      () {
        final enableMultiSelect = controller.enableMultiSelect.value;
        return popScope(
          canPop: !enableMultiSelect,
          onPopInvokedWithResult: (didPop, result) {
            if (enableMultiSelect) {
              controller.handleSelect();
            }
          },
          child: SimpleScaffold(
            fab: Padding(
              padding: .only(
                right: kFloatingActionButtonMargin + padding.right,
                bottom: kFloatingActionButtonMargin + padding.bottom,
              ),
              child: Obx(
                () => controller.folderInfo.value.mediaCount > 0
                    ? AnimatedSlide(
                        offset: controller.isPlayAll.value
                            ? Offset.zero
                            : const Offset(0.75, 0),
                        duration: const Duration(milliseconds: 120),
                        child: GestureDetector(
                          onHorizontalDragDown: (details) =>
                              controller.dx = details.localPosition.dx,
                          onHorizontalDragStart: (details) =>
                              controller.setIsPlayAll(
                                details.localPosition.dx < controller.dx,
                              ),
                          child: FloatingActionButton.extended(
                            onPressed: () {
                              if (controller.isPlayAll.value) {
                                controller.toViewPlayAll();
                              } else {
                                controller.setIsPlayAll(true);
                              }
                            },
                            label: const Text('播放全部'),
                            icon: const Icon(Icons.playlist_play),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
            body: refreshIndicator(
              onRefresh: controller.onRefresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                controller: controller.scrollController,
                slivers: [
                  _buildHeader(enableMultiSelect, theme),
                  SliverPadding(
                    padding: EdgeInsets.only(
                      left: padding.left,
                      right: padding.right,
                      bottom: padding.bottom + 100,
                    ),
                    sliver: Obx(
                      () => _buildBody(
                        enableMultiSelect,
                        theme,
                        controller.loadingState.value,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _reloadTv() {
    if (controller.isLoading) return;
    controller.onReload();
  }

  void _activateTv(int index) {
    final data = controller.loadingState.value.dataOrNull;
    if (data == null || index < 0 || index >= data.length) return;
    final item = data[index];
    // 0/4/16/...: 正常；9: up 自己删除；1: 其他原因删除
    if (const [1, 9].contains(item.attr)) {
      final mid = item.upper?.mid;
      if (mid != null) Get.toNamed('/member?mid=$mid');
      return;
    }
    switch (item.type) {
      case 12:
        final id = item.id;
        if (id != null) {
          AudioPage.toAudioPage(
            oid: id,
            itemType: 3,
            from: PlaylistSource.AUDIO_CARD,
          );
        }
      case 24:
        final seasonId = item.ogv?.seasonId;
        if (seasonId != null) {
          PageUtils.viewPgc(seasonId: seasonId, epId: item.id);
        }
      default:
        controller.onViewFav(item, index);
    }
  }

  Widget _buildTvPage(BuildContext context, ThemeData theme) {
    final content = Obx(() {
      final state = controller.loadingState.value;
      return switch (state) {
        Loading() => const Center(child: CircularProgressIndicator()),
        Success(:final response) =>
          response == null || response.isEmpty
              ? _FavDetailTvNotice(
                  message: '收藏夹为空',
                  actionLabel: '刷新',
                  onAction: _reloadTv,
                )
              : TvCenteredGrid(
                  controller: controller.scrollController,
                  itemCount: response.length,
                  itemBuilder: (context, index) =>
                      _TvFavVideoCard(item: response[index]),
                  onActivate: _activateTv,
                  onLoadMore: controller.onLoadMore,
                  hasMore: () => !controller.isEnd,
                  padding: EdgeInsets.fromLTRB(
                    16 + padding.left,
                    12,
                    16 + padding.right,
                    16 + padding.bottom,
                  ),
                ),
        Error(:final errMsg) => _FavDetailTvNotice(
          message: errMsg ?? '收藏夹加载失败',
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
      final folder = controller.folderInfo.value;
      return SimpleScaffold(
        backgroundColor: theme.colorScheme.surface,
        appBar: FloraAppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                folder.title.isEmpty ? '收藏夹' : folder.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '共${folder.mediaCount}条视频',
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
          actions: _actions(theme),
        ),
        body: body,
      );
    });
  }

  Widget _buildHeader(bool enableMultiSelect, ThemeData theme) {
    return FloraSliverAppBar.medium(
      leadingWidth: enableMultiSelect ? 125 : null,
      leading: enableMultiSelect
          ? Row(
              mainAxisSize: .min,
              children: [
                IconButton(
                  tooltip: '取消',
                  onPressed: controller.handleSelect,
                  icon: const Icon(Icons.close_outlined),
                ),
                Obx(
                  () {
                    return Text(
                      '已选: ${controller.checkedCount}',
                      style: const TextStyle(fontSize: 15),
                    );
                  },
                ),
              ],
            )
          : null,
      expandedHeight: kToolbarHeight + 127,
      pinned: true,
      title: enableMultiSelect
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  controller.folderInfo.value.title,
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  '共${controller.folderInfo.value.mediaCount}条视频',
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
      actions: enableMultiSelect ? _selectActions(theme) : _actions(theme),
      flexibleSpace: _flexibleSpace(theme),
    );
  }

  List<Widget> _actions(ThemeData theme) {
    return [
      IconButton(
        tooltip: '搜索',
        onPressed: () {
          final folderInfo = controller.folderInfo.value;
          Get.toNamed(
            '/favSearch',
            arguments: {
              'type': 0,
              'mediaId': int.parse(mediaId),
              'title': folderInfo.title,
              'count': folderInfo.mediaCount,
              'isOwner': controller.isOwner,
            },
          );
        },
        icon: const Icon(Icons.search_outlined),
      ),
      Obx(() {
        final attr = controller.folderInfo.value.attr;
        return attr == -1 || !BiliUtils.isPublicFav(attr)
            ? const SizedBox.shrink()
            : PlatformUtils.isTv
            ? const SizedBox.shrink()
            : IconButton(
                iconSize: 22,
                tooltip: '分享',
                onPressed: () => ShareUtils.shareText(
                  'https://www.bilibili.com/medialist/detail/ml${controller.mediaId}',
                ),
                icon: const Icon(Icons.share),
              );
      }),
      pageOrderBtn,
      Obx(
        () {
          return PopupMenuButton<FavOrderType>(
            icon: const Icon(Icons.sort),
            initialValue: controller.order.value,
            tooltip: '排序方式',
            onSelected: (value) => controller
              ..order.value = value
              ..onReload(),
            itemBuilder: (context) => FavOrderType.values
                .map(
                  (e) => PopupMenuItem(
                    value: e,
                    child: Text(e.label),
                  ),
                )
                .toList(),
          );
        },
      ),
      if (controller.account.isLogin)
        PopupMenuButton(
          icon: const Icon(Icons.more_vert),
          itemBuilder: (context) {
            final isOwner = controller.isOwner;
            final folderInfo = controller.folderInfo.value;
            return [
              if (isOwner) ...[
                PopupMenuItem(
                  onTap: controller.onSort,
                  child: const Text('排序'),
                ),
                PopupMenuItem(
                  onTap: () =>
                      Get.toNamed(
                        '/createFav',
                        parameters: {'mediaId': mediaId},
                      )?.then((res) {
                        if (res is FavFolderInfo) {
                          controller.folderInfo.value = res;
                        }
                      }),
                  child: const Text('编辑信息'),
                ),
              ] else
                PopupMenuItem(
                  onTap: () => controller.onFav(folderInfo.favState == 1),
                  child: Text('${folderInfo.favState == 1 ? '取消' : ''}收藏'),
                ),
              // 电视端不提供分享
              if (!PlatformUtils.isTv && BiliUtils.isPublicFav(folderInfo.attr))
                PopupMenuItem(
                  onTap: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (context) => RepostPanel(
                      rid: controller.mediaId,
                      dynType: 4300,
                      pic: folderInfo.cover,
                      title: folderInfo.title,
                      uname: folderInfo.upper?.name,
                    ),
                  ),
                  child: const Text('分享至动态'),
                ),
              if (isOwner) ...<PopupMenuEntry>[
                PopupMenuItem(
                  onTap: controller.cleanFav,
                  child: const Text('清除失效内容'),
                ),
                if (!BiliUtils.isDefaultFav(folderInfo.attr)) ...[
                  const PopupMenuDivider(height: 12),
                  PopupMenuItem(
                    onTap: () => showConfirmDialog(
                      context: context,
                      title: const Text('确定删除该收藏夹?'),
                      onConfirm: () =>
                          FavHttp.deleteFolder(mediaIds: mediaId).then((res) {
                            if (res.isSuccess) {
                              SmartDialog.showToast('删除成功');
                              Get.back(result: true);
                            } else {
                              res.toast();
                            }
                          }),
                    ),
                    child: Text(
                      '删除',
                      style: TextStyle(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ];
          },
        ),
      const SizedBox(width: 10),
    ];
  }

  List<Widget> _selectActions(ThemeData theme) {
    final btnStyle = TextButton.styleFrom(visualDensity: .compact);
    final textStyle = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return [
      TextButton(
        style: btnStyle,
        onPressed: () => controller.handleSelect(checked: true),
        child: const Text('全选'),
      ),
      TextButton(
        style: btnStyle,
        onPressed: () => RequestUtils.onCopyOrMove<FavDetailItemModel>(
          context: context,
          isCopy: true,
          ctr: controller,
          mediaId: controller.mediaId,
          mid: controller.account.mid,
        ),
        child: Text('复制', style: textStyle),
      ),
      TextButton(
        style: btnStyle,
        onPressed: () => RequestUtils.onCopyOrMove<FavDetailItemModel>(
          context: context,
          isCopy: false,
          ctr: controller,
          mediaId: controller.mediaId,
          mid: controller.account.mid,
        ),
        child: Text('移动', style: textStyle),
      ),
      TextButton(
        style: btnStyle,
        onPressed: controller.onRemove,
        child: Text(
          '删除',
          style: TextStyle(color: theme.colorScheme.error),
        ),
      ),
      const SizedBox(width: 10),
    ];
  }

  Widget _flexibleSpace(ThemeData theme) {
    final style = TextStyle(
      height: 1,
      fontSize: 12.5,
      color: theme.colorScheme.outline,
    );
    return FlexibleSpaceBar(
      background: Padding(
        padding: EdgeInsets.only(
          top: kToolbarHeight + padding.top + 10,
          left: 12 + padding.left,
          right: 12,
          bottom: 7,
        ),
        child: SizedBox(
          height: 110,
          child: Obx(
            () {
              final folderInfo = controller.folderInfo.value;
              return Row(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Hero(
                        tag: controller.heroTag,
                        child: NetworkImgLayer(
                          width: 176,
                          height: 110,
                          src: folderInfo.cover,
                        ),
                      ),
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Obx(() {
                          if (controller.isOwner ||
                              controller.loadingState.value is! Success) {
                            return const SizedBox.shrink();
                          }
                          bool isFav = folderInfo.favState == 1;
                          return iconButton(
                            size: 28,
                            iconSize: 18,
                            tooltip: '${isFav ? '取消' : ''}收藏',
                            onPressed: () => controller.onFav(isFav),
                            icon: isFav
                                ? const Icon(Icons.favorite)
                                : const Icon(Icons.favorite_border),
                            bgColor: isFav
                                ? theme.colorScheme.secondaryContainer
                                : theme.colorScheme.onInverseSurface,
                            iconColor: isFav
                                ? theme.colorScheme.onSecondaryContainer
                                : theme.colorScheme.onSurfaceVariant,
                          );
                        }),
                      ),
                    ],
                  ),
                  if (folderInfo.title.isNotEmpty)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              folderInfo.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: theme.textTheme.titleMedium!.fontSize,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Get.toNamed(
                              '/member?mid=${folderInfo.upper!.mid}',
                            ),
                            child: Text(
                              folderInfo.upper!.name!,
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (folderInfo.intro?.isNotEmpty == true) ...[
                            Text(
                              folderInfo.intro!,
                              style: style,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            '共${folderInfo.mediaCount}条视频 · '
                            '${BiliUtils.isPublicFavText(folderInfo.attr)}',
                            style: style,
                          ),
                        ],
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

  Widget _buildBody(
    bool enableMultiSelect,
    ThemeData theme,
    LoadingState<List<FavDetailItemModel>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (index == response.length) {
                    controller.onLoadMore();
                    return Container(
                      height: 60,
                      alignment: Alignment.center,
                      child: Text(
                        controller.isEnd ? '没有更多了' : '加载中...',
                        style: TextStyle(
                          color: theme.colorScheme.outline,
                          fontSize: 13,
                        ),
                      ),
                    );
                  }
                  FavDetailItemModel item = response[index];
                  return FavVideoCardH(
                    item: item,
                    index: index,
                    ctr: controller,
                  );
                },
                itemCount: response.length + 1,
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }
}

class _FavDetailTvNotice extends StatelessWidget {
  const _FavDetailTvNotice({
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

class _TvFavVideoCard extends StatelessWidget {
  const _TvFavVideoCard({required this.item});

  final FavDetailItemModel item;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final typeLabel = item.type == 12 ? '音频' : item.ogv?.typeName;
    final duration = item.duration;
    final subtitle = [
      DateFormatUtils.dateFormat(item.favTime),
      if (item.upper?.name?.isNotEmpty == true) item.upper!.name!,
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
              if (typeLabel?.isNotEmpty == true)
                PBadge(text: typeLabel, top: 6, right: 6),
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
