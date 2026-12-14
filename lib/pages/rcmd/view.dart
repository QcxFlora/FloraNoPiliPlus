import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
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

class RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final controller = Get.put(RcmdController());

  @override
  bool get wantKeepAlive => true;

  bool _refreshing = false;

  /// 电视端：顶栏「推荐」再次确认（已选中时再按 OK / 再点一次）时调用。
  ///
  /// 走的是和下拉刷新同一条 controller 路径（[RcmdController.showRefresh]
  /// → `onRefresh`），不新造刷新逻辑。遥控器连按会连续触发，所以用一个
  /// 在途标记挡住重复刷新，controller 的 `isLoading` 再兜一层。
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
    // 悬浮 FAB 在 TV 上不出现——TV 的刷新入口是顶栏当前选项再按一次 OK。
    const isTv = PlatformUtils.isTv;
    final child = Container(
      clipBehavior: .hardEdge,
      margin: const .symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const .only(top: Style.cardSpace, bottom: 100),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final delegate = _gridDelegate(
                    constraints.crossAxisExtent,
                  );
                  final body = Obx(
                    () => _buildBody(
                      colorScheme,
                      controller.loadingState.value,
                      delegate,
                    ),
                  );
                  // 非电视端原样返回网格，不加任何包裹层。
                  if (!isTv) return body;
                  return SliverMainAxisGroup(
                    slivers: [_tvHeader(), body],
                  );
                },
              ),
            ),
          ],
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

  /// 电视端推荐页的轻量标题区：`RECOMMEND · 推荐` + 一条结构细线。
  ///
  /// 只在电视端插入；手机 / 桌面仍走原来的（非 TV）布局。
  Widget _tvHeader() => const SliverToBoxAdapter(
    child: Padding(
      padding: .only(bottom: FloraTokens.sp3),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          FloraSectionLabel(en: 'RECOMMEND', zh: '推荐'),
          SizedBox(height: FloraTokens.sp2),
          FloraStructureLine(),
        ],
      ),
    ),
  );

  // 电视端改成**固定列数**（默认 6，设置里可调 3~8）：遥控器横移一次跨一整列，
  // 自适应列宽会出现"这一行列数变了"的跳变，手感很差。
  /// 电视端固定列数（默认 6，设置可调 3~8）。
  ///
  /// 桌面端思路：列数写死、不随屏宽变化；格子高 = 封面(16:9) + 固定文字区。
  /// 格子宽度用 SliverLayoutBuilder 拿真实可用宽度，不去猜"整屏减侧栏"。
  SliverGridDelegate _gridDelegate(double crossAxisExtent) {
    if (PlatformUtils.isTv) {
      final columns = Pref.tvGridColumns;
      final cellW =
          (crossAxisExtent - Style.cardSpace * (columns - 1)) / columns;
      return SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: Style.cardSpace,
        crossAxisSpacing: Style.cardSpace,
        // 文字区固定 78：放两行标题 + 一行 UP 主/播放量
        mainAxisExtent: cellW * 9 / 16 +
            MediaQuery.textScalerOf(context).scale(78),
      );
    }
    return SliverGridDelegateWithExtentAndRatio(
      mainAxisSpacing: Style.cardSpace,
      crossAxisSpacing: Style.cardSpace,
      maxCrossAxisExtent: Pref.recommendCardWidth,
      childAspectRatio: Style.aspectRatio,
      mainAxisExtent: MediaQuery.textScalerOf(context).scale(90),
    );
  }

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
                      return GestureDetector(
                        onTap: () => controller
                          ..animateToTop()
                          ..onRefresh(),
                        child: Card(
                          child: Container(
                            alignment: Alignment.center,
                            padding: const .symmetric(horizontal: 10),
                            child: Text(
                              '上次看到这里\n点击刷新',
                              textAlign: .center,
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      );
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
    delegate: SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(
        aspectRatio: PlatformUtils.isTv
            ? Style.aspectRatio16x9
            : Style.aspectRatio,
      ),
    ),
  );
}
