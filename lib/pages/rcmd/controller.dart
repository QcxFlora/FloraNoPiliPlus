import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

class RcmdController extends CommonListController with RefreshImplMixin {
  late bool enableSaveLastData = Pref.enableSaveLastData;

  /// 可在设置页切换后立即生效，无需重启
  RcmdSource rcmdSource = Pref.rcmdSource;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;

  /// 电视端（Android TV、Windows TV、虚拟 TV）刷新时整体换成新一批内容，
  /// 不保留旧数据也不插旧位置提示。保留为可覆写 getter，测试可在 TV
  /// 构建下覆盖为非电视分支。
  bool get isTvMode => PlatformUtils.isTv;

  @override
  bool get isEnd => false;

  @override
  void onInit() {
    super.onInit();
    page = 0;
    queryData();
  }

  @override
  Future<LoadingState> customGetData() {
    return switch (rcmdSource) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(freshIdx: page),
      // 桌面端：与官方 Windows 客户端一致，每次请求 30 条
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 30,
        desktop: true,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(freshIdx: page, ps: 20),
    };
  }

  @override
  bool handleError(String? errMsg) {
    if (!isTvMode) return enableSaveLastData;
    // 首次加载失败要显示重试；一次刷新失败可以继续浏览已加载卡片。
    return loadingState.value.dataOrNull?.isNotEmpty == true;
  }

  @override
  void handleListResponse(List dataList) {
    if (isTvMode) {
      // 电视端真实刷新：新页直接替换旧列表，不拼旧页、不留旧位置。
      lastRefreshAt = null;
      return;
    }
    if (enableSaveLastData && page == 0) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          if (savedRcmdTip) {
            lastRefreshAt = dataList.length;
          }
          if (response.length > 200) {
            dataList.addAll(response.take(50));
          } else {
            dataList.addAll(response);
          }
        }
      }
    }
  }

  @override
  Future<void> onRefresh() async {
    if (isLoading) return;
    final previousPage = page;
    final previousState = loadingState.value;
    page = 0;
    isEnd = false;
    if (isTvMode) lastRefreshAt = null;
    await queryData();
    if (isTvMode && identical(previousState, loadingState.value)) {
      // 失败时保留的旧列表仍从它原来的页码继续分页。
      page = previousPage;
    }
  }

  void toTopAndRefresh() {
    scrollController.jumpToTop();
    showRefresh();
  }
}
