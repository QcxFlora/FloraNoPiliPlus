import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:get/get.dart';

/// 相关推荐首批：B 站 Web `/x/web-interface/archive/related`。
///
/// 该接口只返回固定的一批（实测 40 条），没有 offset / cursor，
/// 重复请求的列表完全相同，所以它只能当「首批」，不能当「更多」。
typedef RelatedFirstBatch =
    Future<LoadingState<List<HotVideoItemModel>?>> Function(String bvid);

/// 相关推荐续批：现有首页推荐 feed（`/x/web-interface/wbi/index/top/feed/rcmd`）。
///
/// `freshIdx` 是真实的翻页游标（0 起），首页 [RcmdController] 已经在用。
/// 它是项目里唯一能继续翻页的推荐链路；这里只把它当作「相关列表之后
/// 的继续推荐」，并在 controller 里做去重、排除当前视频与数量上限。
typedef RelatedMoreBatch =
    Future<LoadingState<List<RcmdVideoItemModel>>> Function(
      int freshIdx,
      int ps,
    );

/// 单列流里的一个视频条目。
///
/// 首批来自 [HotVideoItemModel]（相关推荐），续批来自
/// [RcmdVideoItemModel]（推荐 feed）；两者都归一到 [HorizontalVideoModel]，
/// 这样卡片与播放跳转复用同一套生产组件。
class RelatedVideoItem extends HorizontalVideoModel {
  RelatedVideoItem._();

  factory RelatedVideoItem.fromRelated(HotVideoItemModel item) {
    final result = RelatedVideoItem._()
      ..aid = item.aid
      ..cid = item.cid
      ..bvid = item.bvid
      ..cover = item.cover
      ..title = item.title
      ..duration = item.duration
      ..pubdate = item.pubdate
      ..desc = item.desc
      ..owner = item.owner
      ..stat = item.stat
      ..dimension = item.dimension
      ..badge = item.badge
      ..redirectUrl = item.redirectUrl
      ..isPugv = item.isPugv
      ..seasonId = item.seasonId
      ..isFollowed = item.isFollowed;
    return result;
  }

  factory RelatedVideoItem.fromRecommend(RcmdVideoItemModel item) {
    final result = RelatedVideoItem._()
      ..aid = item.aid
      ..cid = item.cid
      ..bvid = item.bvid
      ..cover = item.cover
      ..title = item.title
      ..duration = item.duration
      ..pubdate = item.pubdate
      ..owner = item.owner
      ..stat = item.stat
      ..isFollowed = item.isFollowed
      ..isContinuation = true;
    return result;
  }

  /// true 表示来自推荐续批；UI 在这一段前加一条细线小标题，避免把
  /// 通用推荐标成「相关」。
  bool isContinuation = false;

  /// 去重/隔离用的稳定 key。
  String? get key => bvid ?? aid?.toString();
}

/// 视频详情页「相关推荐」列表。
///
/// 数据边界（与 lead 对齐）：
/// - 第 1 批：Web 真实相关 40 条（固定，无分页）；实测 gRPC
///   `View/RelatesFeed` 同样固定 40 条且回包不带 cursor，所以本次不接
///   gRPC 增量通道，也不伪造 offset。
/// - 第 2 批起：现有首页推荐 feed，每次 20 条，按 bvid 去重、排除当前视频；
///   UI 用「更多推荐」小标题明确来源，不叫相关推荐。
/// - 不设按批数硬截断：后端回空列表立即停；连续两次「有回包但全是
///   重复/过滤」也停，避免缓存页来回空转。
/// - 失败保留已加载内容，只暴露 [retryMore] 单次手动重试，不自动重试；
/// - 切视频走 [switchVideo]，用 generation 丢弃在途旧回包。
class RelatedController
    extends CommonListController<List<RelatedVideoItem>?, RelatedVideoItem> {
  RelatedController({
    this.autoQuery = true,
    String? bvid,
    RelatedFirstBatch? firstBatch,
    RelatedMoreBatch? moreBatch,
  }) : bvid = bvid ?? Get.arguments['bvid'],
       _firstBatch = firstBatch ?? _defaultFirstBatch,
       _moreBatch = moreBatch ?? _defaultMoreBatch;

  String bvid;
  final bool autoQuery;
  final RelatedFirstBatch _firstBatch;
  final RelatedMoreBatch _moreBatch;

  /// 续批每页条数（与首页 Web 推荐一致）。
  static const int moreBatchSize = 20;

  /// 连续多少次「有回包但没有新条目」后判定到底。
  ///
  /// 一次重复页可能只是上游把上一页又塞回来；连续两次仍没有新 bvid
  /// 就停止，既不空转，也不会把重复条目当「更多」。
  static const int emptyStreakLimit = 2;

  /// 首批真实相关的条数（UI 用来在续批前插分隔标题）。
  final RxnInt relatedCount = RxnInt();

  /// 续批是否在途 / 最近一次续批错误 / 是否已到底。
  final RxBool loadingMore = false.obs;
  final RxnString loadMoreError = RxnString();
  final RxBool noMore = false.obs;

  final Set<String> _seen = <String>{};
  int _generation = 0;
  int _moreBatchIndex = 0;
  int _emptyStreak = 0;

  /// 首批是否已成功装载。首批/续批靠它区分，不用 page 承担两套含义。
  bool _firstLoaded = false;

  bool get firstLoaded => _firstLoaded;

  static Future<LoadingState<List<HotVideoItemModel>?>> _defaultFirstBatch(
    String bvid,
  ) => VideoHttp.relatedVideoList(bvid: bvid);

  static Future<LoadingState<List<RcmdVideoItemModel>>> _defaultMoreBatch(
    int freshIdx,
    int ps,
  ) => VideoHttp.rcmdVideoList(freshIdx: freshIdx, ps: ps);

  @override
  void onInit() {
    super.onInit();
    if (autoQuery) queryData();
  }

  /// 详情页切到另一个 bvid 时调用（分P/合集切换不改 bvid，不需要调用）。
  void switchVideo(String bvid) {
    if (this.bvid == bvid) return;
    this.bvid = bvid;
    // 先清在途标记再换 generation：旧请求的 finally 会因 stale 跳过，
    // 不能把新视频卡在 isLoading / loadingMore。
    isLoading = false;
    loadingMore.value = false;
    _generation++;
    _firstLoaded = false;
    _moreBatchIndex = 0;
    _emptyStreak = 0;
    _seen.clear();
    relatedCount.value = null;
    loadMoreError.value = null;
    noMore.value = false;
    isEnd = false;
    page = 1;
    loadingState.value = LoadingState<List<RelatedVideoItem>?>.loading();
    queryData();
  }

  /// 触底加载下一批。
  ///
  /// 显式 guard：首批没成功、正在加载、已到底、或上一次续批失败时
  /// 都直接返回。失败只允许用户点 [retryMore]，滚动不会自动重试。
  Future<void> loadMore() {
    if (!_firstLoaded ||
        isLoading ||
        loadingMore.value ||
        noMore.value ||
        loadMoreError.value != null) {
      return Future<void>.value();
    }
    return queryData(false);
  }

  /// 续批失败后的单次手动重试（不重置已加载内容）。
  Future<void> retryMore() {
    if (loadMoreError.value == null || loadingMore.value || noMore.value) {
      return Future<void>.value();
    }
    loadMoreError.value = null;
    return queryData(false);
  }

  @override
  Future<void> onRefresh() {
    isLoading = false;
    loadingMore.value = false;
    _generation++;
    _firstLoaded = false;
    _moreBatchIndex = 0;
    _emptyStreak = 0;
    _seen.clear();
    relatedCount.value = null;
    loadMoreError.value = null;
    noMore.value = false;
    isEnd = false;
    page = 1;
    return queryData();
  }

  @override
  Future<void> onReload() {
    isLoading = false;
    loadingMore.value = false;
    _generation++;
    _firstLoaded = false;
    _moreBatchIndex = 0;
    _emptyStreak = 0;
    _seen.clear();
    relatedCount.value = null;
    loadMoreError.value = null;
    noMore.value = false;
    isEnd = false;
    page = 1;
    loadingState.value = LoadingState<List<RelatedVideoItem>?>.loading();
    return queryData();
  }

  @override
  Future<LoadingState<List<RelatedVideoItem>?>> customGetData() async {
    // queryData 已被完整覆写；保留实现只为满足基类契约。
    final res = await _firstBatch(bvid);
    if (res case Success(:final response)) {
      return Success(
        (response ?? const <HotVideoItemModel>[])
            .map(RelatedVideoItem.fromRelated)
            .toList(),
      );
    }
    return Error(res is Error ? res.errMsg : null);
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (isLoading || loadingMore.value) return;
    // 首批只由 _firstLoaded 决定：首批成功后 loadMore() 一定走续批，
    // 不会再把 Web 相关首批当「更多」重取一遍。
    final bool firstPage = isRefresh || !_firstLoaded;
    if (!firstPage && (noMore.value || isEnd)) return;

    final int generation = _generation;
    final String target = bvid;

    if (firstPage) {
      isLoading = true;
      try {
        final res = await _guardFirstBatch(target);
        if (_isStale(generation, target)) return;
        switch (res) {
          case Success(:final response):
            final items = _acceptRelated(
              response ?? const <HotVideoItemModel>[],
            );
            _seen
              ..clear()
              ..addAll(items.map((e) => e.key).whereType<String>());
            relatedCount.value = items.length;
            _moreBatchIndex = 0;
            _emptyStreak = 0;
            _firstLoaded = true;
            page = 1;
            isEnd = items.isEmpty;
            noMore.value = items.isEmpty;
            loadMoreError.value = null;
            loadingState.value = Success(items);
          case Error(:final errMsg, :final code):
            if (!handleError(errMsg)) {
              loadingState.value = Error(errMsg, code: code);
            }
          case Loading():
            break;
        }
      } finally {
        if (!_isStale(generation, target)) isLoading = false;
      }
      return;
    }

    loadingMore.value = true;
    loadMoreError.value = null;
    try {
      final res = await _guardMoreBatch(_moreBatchIndex, moreBatchSize);
      if (_isStale(generation, target)) return;
      switch (res) {
        case Success(:final response):
          if (response.isEmpty) {
            // 后端明确没有列表了：直接收尾，不再请求。
            noMore.value = true;
            isEnd = true;
            break;
          }
          final items = _acceptMore(response);
          _moreBatchIndex++;
          if (items.isEmpty) {
            _emptyStreak++;
            if (_emptyStreak >= emptyStreakLimit) {
              // 连续两页全是重复/过滤后的条目：停，不再空转。
              noMore.value = true;
              isEnd = true;
            }
          } else {
            _emptyStreak = 0;
            if (loadingState.value case Success(:final data)) {
              data!.addAll(items);
              loadingState.refresh();
            }
            page = 1 + _moreBatchIndex;
          }
        case Error(:final errMsg):
          loadMoreError.value = errMsg ?? '加载失败，请重试';
        case Loading():
          break;
      }
    } finally {
      if (!_isStale(generation, target)) loadingMore.value = false;
    }
  }

  /// Dio / WBI 等异常也落成 [Error]，保证首批错误态可重试。
  Future<LoadingState<List<HotVideoItemModel>?>> _guardFirstBatch(
    String target,
  ) async {
    try {
      return await _firstBatch(target);
    } catch (e) {
      return Error(e.toString());
    }
  }

  /// 续批异常只写 [loadMoreError]，已加载列表保持原样、可手动重试。
  Future<LoadingState<List<RcmdVideoItemModel>>> _guardMoreBatch(
    int freshIdx,
    int ps,
  ) async {
    try {
      return await _moreBatch(freshIdx, ps);
    } catch (e) {
      return Error(e.toString());
    }
  }

  List<RelatedVideoItem> _acceptRelated(List<HotVideoItemModel> raw) {
    final items = <RelatedVideoItem>[];
    final seen = <String>{};
    for (final item in raw) {
      final key = item.bvid ?? item.aid?.toString();
      if (key == null || key == bvid || !seen.add(key)) continue;
      items.add(RelatedVideoItem.fromRelated(item));
    }
    return items;
  }

  List<RelatedVideoItem> _acceptMore(List<RcmdVideoItemModel> raw) {
    final items = <RelatedVideoItem>[];
    for (final item in raw) {
      final key = item.bvid ?? item.aid?.toString();
      if (key == null || key == bvid || !_seen.add(key)) continue;
      items.add(RelatedVideoItem.fromRecommend(item));
    }
    return items;
  }

  bool _isStale(int generation, String target) =>
      isClosed || generation != _generation || target != bvid;
}
