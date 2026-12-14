import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/video/related/controller.dart';
import 'package:PiliPlus/pages/video/widgets/tv_related_scroll.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定响应：不联网，只验证 controller 的真实分页调用与状态机。
///
/// B 站 Web `archive/related` 与 gRPC `RelatesFeed` 都只给固定 40 条、
/// 没有 cursor（实测），所以首批用相关、续批用现有真实推荐 feed
/// `rcmdVideoList(freshIdx, ps)` 的边界必须在这里钉死。

HotVideoItemModel _hot(
  String bvid, {
  int aid = 1,
  String? redirectUrl,
  String? title,
}) => HotVideoItemModel.fromJson({
  'aid': aid,
  'bvid': bvid,
  'cid': 1000 + aid,
  'pic': null,
  'title': title ?? '相关 $bvid',
  'duration': 120,
  'pubdate': 1700000000,
  'owner': {'mid': 9, 'name': 'UP$aid', 'face': null},
  'stat': {'view': 10000, 'like': 800, 'danmaku': 20},
  'redirect_url': redirectUrl,
});

RcmdVideoItemModel _rec(String bvid, {int aid = 1, String? title}) =>
    RcmdVideoItemModel.fromJson({
      'id': aid,
      'bvid': bvid,
      'cid': 2000 + aid,
      'goto': 'av',
      'pic': null,
      'title': title ?? '推荐 $bvid',
      'duration': 60,
      'pubdate': 1700000000,
      'owner': {'mid': 7, 'name': '推荐UP$aid', 'face': null},
      'stat': {'view': 9000, 'like': 500, 'danmaku': 8},
    });

List<String?> _bvidOf(RelatedController controller) =>
    controller.loadingState.value.dataOrNull?.map((e) => e.bvid).toList() ??
    const [];

RelatedController _controller({
  required Future<LoadingState<List<HotVideoItemModel>?>> Function(String)
  first,
  required Future<LoadingState<List<RcmdVideoItemModel>>> Function(int, int)
  more,
  String bvid = 'BVCurrent',
}) => RelatedController(
  autoQuery: false,
  bvid: bvid,
  firstBatch: first,
  moreBatch: more,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('related first batch + real more feed', () {
    test('loadMore 走 moreBatch(0, ps)，追加在首批之后且标记续批', () async {
      final moreCalls = <(int, int)>[];
      final controller = _controller(
        first: (_) async => Success([
          _hot('BV1', aid: 1),
          _hot('BV2', aid: 2),
          _hot('BV3', aid: 3),
        ]),
        more: (freshIdx, ps) async {
          moreCalls.add((freshIdx, ps));
          return Success([_rec('BV8', aid: 8), _rec('BV9', aid: 9)]);
        },
      );

      await controller.queryData();
      expect(_bvidOf(controller), ['BV1', 'BV2', 'BV3']);
      expect(controller.relatedCount.value, 3);
      expect(controller.firstLoaded, isTrue);

      await controller.loadMore();

      // 首批成功后 loadMore 不能再重取 Web 首批。
      expect(moreCalls, [(0, RelatedController.moreBatchSize)]);
      expect(_bvidOf(controller), ['BV1', 'BV2', 'BV3', 'BV8', 'BV9']);
      final items = controller.loadingState.value.dataOrNull!;
      expect(items.take(3).every((e) => !e.isContinuation), isTrue);
      expect(items.skip(3).every((e) => e.isContinuation), isTrue);
      expect(controller.loadMoreError.value, isNull);
    });

    test('首批排除当前视频本身', () async {
      final controller = _controller(
        first: (_) async => Success([
          _hot('BVCurrent', aid: 1),
          _hot('BV2', aid: 2),
        ]),
        more: (_, _) async => const Success(<RcmdVideoItemModel>[]),
      );
      await controller.queryData();
      expect(_bvidOf(controller), ['BV2']);
    });

    test('续批去重：重复 bvid 不追加，下一批仍前进一个 freshIdx', () async {
      final moreCalls = <(int, int)>[];
      final controller = _controller(
        first: (_) async => Success([_hot('BV1', aid: 1), _hot('BV2', aid: 2)]),
        more: (freshIdx, ps) async {
          moreCalls.add((freshIdx, ps));
          return switch (freshIdx) {
            0 => Success([_rec('BV2', aid: 2), _rec('BV5', aid: 5)]),
            _ => Success([_rec('BV6', aid: 6)]),
          };
        },
      );

      await controller.queryData();
      await controller.loadMore();
      expect(_bvidOf(controller), ['BV1', 'BV2', 'BV5']);

      await controller.loadMore();
      expect(moreCalls, [
        (0, RelatedController.moreBatchSize),
        (1, RelatedController.moreBatchSize),
      ]);
      expect(_bvidOf(controller), ['BV1', 'BV2', 'BV5', 'BV6']);
    });

    test('续批失败只记录错误，滚动反复调用不会自动重试，retryMore 才重试', () async {
      final moreCalls = <(int, int)>[];
      var fail = true;
      final controller = _controller(
        first: (_) async => Success([_hot('BV1', aid: 1)]),
        more: (freshIdx, ps) async {
          moreCalls.add((freshIdx, ps));
          return fail ? const Error('网络错误') : Success([_rec('BV4', aid: 4)]);
        },
      );

      await controller.queryData();
      await controller.loadMore();
      expect(controller.loadMoreError.value, '网络错误');
      expect(_bvidOf(controller), ['BV1']);

      // 模拟继续触底：不会自动重试。
      await controller.loadMore();
      await controller.loadMore();
      expect(moreCalls.length, 1);

      fail = false;
      await controller.retryMore();
      expect(moreCalls.length, 2);
      expect(moreCalls.last, (0, RelatedController.moreBatchSize));
      expect(controller.loadMoreError.value, isNull);
      expect(_bvidOf(controller), ['BV1', 'BV4']);
    });

    test('首批失败后 loadMore 不会自动补首批；首批错误可重试', () async {
      var firstCalls = 0;
      final controller = _controller(
        first: (_) async {
          firstCalls++;
          return firstCalls == 1
              ? const Error('首批失败')
              : Success([_hot('BV1', aid: 1)]);
        },
        more: (_, _) async => Success([_rec('BV2', aid: 2)]),
      );

      await controller.queryData();
      expect(controller.loadingState.value, isA<Error>());
      expect(controller.firstLoaded, isFalse);

      await controller.loadMore();
      expect(firstCalls, 1);

      await controller.onReload();
      expect(firstCalls, 2);
      expect(_bvidOf(controller), ['BV1']);
      expect(controller.firstLoaded, isTrue);
    });

    test('后端回空列表后明确没有更多，不再发续批请求', () async {
      var moreCalls = 0;
      final controller = _controller(
        first: (_) async => Success([_hot('BV1', aid: 1)]),
        more: (_, _) async {
          moreCalls++;
          return const Success(<RcmdVideoItemModel>[]);
        },
      );

      await controller.queryData();
      await controller.loadMore();
      expect(controller.noMore.value, isTrue);
      expect(controller.isEnd, isTrue);

      await controller.loadMore();
      expect(moreCalls, 1);
    });

    test('连续两页全是重复条目后停止，避免缓存页空转', () async {
      var moreCalls = 0;
      final controller = _controller(
        first: (_) async => Success([_hot('BV1', aid: 1), _hot('BV2', aid: 2)]),
        more: (_, _) async {
          moreCalls++;
          return Success([_rec('BV2', aid: 2)]);
        },
      );

      await controller.queryData();
      await controller.loadMore();
      expect(controller.noMore.value, isFalse);
      await controller.loadMore();
      expect(controller.noMore.value, isTrue);
      expect(moreCalls, 2);

      await controller.loadMore();
      expect(moreCalls, 2);
    });

    test('切视频重置首批/续批/去重，旧 bvid 的在途回包被丢弃', () async {
      final gate = Completer<LoadingState<List<HotVideoItemModel>?>>();
      final firstBvids = <String>[];
      late RelatedController controller;
      controller = _controller(
        bvid: 'BV_OLD',
        first: (bvid) {
          firstBvids.add(bvid);
          if (bvid == 'BV_OLD') return gate.future;
          // 新视频自己的相关列表：bvid 必须与当前视频不同，
          // 否则会被「排除当前视频」的正確逻辑过滤掉。
          return Future.value(
            Success([_hot('BV_NEW_RELATED', aid: 2)]),
          );
        },
        more: (_, _) async => const Success(<RcmdVideoItemModel>[]),
      );

      final pending = controller.queryData();
      controller.switchVideo('BV_NEW');
      // 旧请求晚到，不能覆盖新视频的结果。
      gate.complete(Success([_hot('BV_OLD_RELATED', aid: 3)]));
      await pending;
      await Future<void>.delayed(Duration.zero);

      expect(firstBvids, ['BV_OLD', 'BV_NEW']);
      expect(_bvidOf(controller), ['BV_NEW_RELATED']);
      expect(controller.firstLoaded, isTrue);
    });

    test('首批保留 redirectUrl（番剧重定向）', () async {
      final controller = _controller(
        first: (_) async => Success([
          _hot(
            'BV1',
            aid: 1,
            redirectUrl: 'https://www.bilibili.com/bangumi/play/ep1',
          ),
        ]),
        more: (_, _) async => const Success(<RcmdVideoItemModel>[]),
      );
      await controller.queryData();
      expect(
        controller.loadingState.value.dataOrNull!.single.redirectUrl,
        'https://www.bilibili.com/bangumi/play/ep1',
      );
    });
  });

  group('TvRelatedScrollTrigger', () {
    FixedScrollMetrics metrics({
      double pixels = 800,
      double max = 1000,
      double viewport = 600,
      AxisDirection axis = AxisDirection.down,
    }) => FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: max,
      pixels: pixels,
      viewportDimension: viewport,
      axisDirection: axis,
      devicePixelRatio: 1,
    );

    Future<BuildContext> pumpContext(WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (ctx) {
            context = ctx;
            return const SizedBox();
          },
        ),
      );
      return context;
    }

    testWidgets('只认外层纵向、用户滚动、距底 280 内', (tester) async {
      final context = await pumpContext(tester);
      ScrollUpdateNotification update({
        // max=1000：pixels=800 时 extentAfter=200，进入 280 阈值内。
        double pixels = 800,
        AxisDirection axis = AxisDirection.down,
        int depth = 0,
      }) => ScrollUpdateNotification(
        metrics: metrics(pixels: pixels, axis: axis),
        context: context,
        depth: depth,
      );

      expect(TvRelatedScrollTrigger.shouldLoadMore(update()), isTrue);
      expect(
        TvRelatedScrollTrigger.shouldLoadMore(update(pixels: 400)),
        isFalse,
        reason: '离底部还远时不加载',
      );
      expect(
        TvRelatedScrollTrigger.shouldLoadMore(update(depth: 1)),
        isFalse,
        reason: '嵌套/横向列表不触发',
      );
      expect(
        TvRelatedScrollTrigger.shouldLoadMore(
          update(axis: AxisDirection.right),
        ),
        isFalse,
        reason: '横向滚动不触发',
      );
      expect(
        TvRelatedScrollTrigger.shouldLoadMore(
          ScrollStartNotification(
            metrics: metrics(),
            context: context,
          ),
        ),
        isFalse,
        reason: '只认用户滚动/停稳通知',
      );
    });

    testWidgets('同一帧多次通知只调度一次，且延到帧后执行', (tester) async {
      final context = await pumpContext(tester);
      var calls = 0;
      final trigger = TvRelatedScrollTrigger(onLoadMore: () => calls++);
      final notification = ScrollUpdateNotification(
        metrics: metrics(),
        context: context,
        // Flutter 的 ViewportNotificationMixin 默认 depth 是 0；这里显式
        // 写出来，避免合成通知和真实框架的初始值对不上。
        depth: 0,
      );

      trigger
        ..handle(notification)
        ..handle(notification);
      expect(calls, 0, reason: '不能在布局阶段同步执行');
      // addPostFrameCallback 要等一帧：显式请求一次 visual update 再 pump。
      tester.binding.ensureVisualUpdate();
      await tester.pump();
      expect(calls, 1);
    });
  });
}
