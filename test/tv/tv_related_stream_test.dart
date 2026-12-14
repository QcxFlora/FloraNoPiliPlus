import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/video/related/controller.dart';
import 'package:PiliPlus/pages/video/related/view.dart';
import 'package:PiliPlus/pages/video/widgets/tv_episode_strip.dart';
import 'package:PiliPlus/pages/video/widgets/tv_related_scroll.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_sidebar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 详情页「选集在上、相关推荐在下」的单列流与真触底加载。
///
/// 数据全部是固定响应（不联网），但走的是生产 controller 的
/// queryData/loadMore、生产 RelatedVideoPanel、生产 TvVideoLayout +
/// TvRelatedScrollTrigger。滚动是真实拖动，不是点「加载更多」。

const _playerKey = ValueKey('test-player');
const _episodeSectionKey = ValueKey('test-episodes');
const _sidebarKey = PageStorageKey<String>('tvVideoSidebar');
const _heroTag = 'tv-related-widget-test';

HotVideoItemModel _hot(int index) => HotVideoItemModel.fromJson({
  'aid': index,
  'bvid': 'BV$index',
  'cid': 1000 + index,
  'pic': null,
  'title': '相关视频 $index',
  'duration': 120,
  'pubdate': 1700000000,
  'owner': {'mid': 9, 'name': 'UP$index', 'face': null},
  'stat': {'view': 10000, 'like': 800, 'danmaku': 20},
});

RcmdVideoItemModel _rec(int index) => RcmdVideoItemModel.fromJson({
  'id': index,
  'bvid': 'BV$index',
  'cid': 2000 + index,
  'goto': 'av',
  'pic': null,
  'title': '推荐视频 $index',
  'duration': 60,
  'pubdate': 1700000000,
  'owner': {'mid': 7, 'name': '推荐UP$index', 'face': null},
  'stat': {'view': 9000, 'like': 500, 'danmaku': 8},
});

class _Harness extends StatelessWidget {
  const _Harness({
    required this.trigger,
    required this.playerFocus,
    this.onEpisode,
  });

  final TvRelatedScrollTrigger trigger;
  final FocusNode playerFocus;
  final ValueChanged<int>? onEpisode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        splashFactory: NoSplash.splashFactory,
      ),
      home: Scaffold(
        body: SizedBox(
          width: 1280,
          height: 800,
          child: TvVideoLayout(
            playerBuilder: (width, height) => Focus(
              focusNode: playerFocus,
              autofocus: true,
              child: SizedBox(key: _playerKey, width: width, height: height),
            ),
            details: const [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('标题 / UP / 操作 / 简介'),
                ),
              ),
            ],
            sidebar: [
              TvVideoSidebar(
                episodes: SliverToBoxAdapter(
                  child: Padding(
                    key: _episodeSectionKey,
                    padding: const EdgeInsets.all(8),
                    child: TvEpisodeStrip(
                      entries: [
                        for (var i = 1; i <= 3; i++)
                          TvEpisodeEntry(
                            label: 'P$i',
                            selected: i == 1,
                            onSelected: () => onEpisode?.call(i),
                          ),
                      ],
                    ),
                  ),
                ),
                related: const [
                  TvVideoSection(en: 'RELATED', zh: '相关推荐'),
                  RelatedVideoPanel(heroTag: _heroTag, tvLayout: true),
                ],
              ),
            ],
            onRelatedScroll: trigger.handle,
          ),
        ),
      ),
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required RelatedController controller,
  required TvRelatedScrollTrigger trigger,
  required FocusNode playerFocus,
  ValueChanged<int>? onEpisode,
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _Harness(
      trigger: trigger,
      playerFocus: playerFocus,
      onEpisode: onEpisode,
    ),
  );
  await tester.pumpAndSettle();
}

bool _focusInside(WidgetTester tester, Key key) {
  final root = tester.element(find.byKey(key));
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  var inside = false;
  context.visitAncestorElements((element) {
    if (element == root) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

RelatedController _registerController({
  int relatedCount = 12,
  int moreCount = 3,
  bool failMore = false,
}) {
  late final RelatedController controller;
  controller = RelatedController(
    autoQuery: false,
    bvid: 'BV0',
    firstBatch: (_) async =>
        Success([for (var i = 1; i <= relatedCount; i++) _hot(i)]),
    moreBatch: (freshIdx, ps) async {
      if (failMore) return const Error('推荐加载失败');
      return Success([
        for (var i = 0; i < moreCount; i++) _rec(100 + freshIdx * 10 + i),
      ]);
    },
  );
  Get.put<RelatedController>(controller, tag: _heroTag);
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    Get.testMode = true;
  });

  tearDown(Get.reset);

  testWidgets('选集在上、相关推荐在下，右栏是一条单列流', (tester) async {
    final controller = _registerController();
    await controller.queryData();
    final playerFocus = FocusNode(debugLabel: 'player');
    addTearDown(playerFocus.dispose);

    await _pump(
      tester,
      controller: controller,
      trigger: TvRelatedScrollTrigger(onLoadMore: controller.loadMore),
      playerFocus: playerFocus,
    );

    final episodeRect = tester.getRect(find.byKey(_episodeSectionKey));
    final relatedLabel = find.text('相关推荐');
    final relatedRect = tester.getRect(relatedLabel);
    final firstItemRect = tester.getRect(
      find.byKey(const ValueKey('tv-related-BV1')),
    );

    expect(
      relatedRect.top,
      greaterThanOrEqualTo(episodeRect.bottom),
      reason: '选集必须排在相关推荐上面',
    );
    expect(
      firstItemRect.top,
      greaterThanOrEqualTo(relatedRect.bottom),
      reason: '相关推荐标题在列表上方，整体单列向下',
    );
    // 宽屏右栏：选集/相关都在播放器右边。
    final playerRect = tester.getRect(find.byKey(_playerKey));
    expect(episodeRect.left, greaterThan(playerRect.right));
    expect(firstItemRect.left, greaterThan(playerRect.right));
  });

  testWidgets('选集横条可直接选择（不弹窗）', (tester) async {
    final controller = _registerController();
    await controller.queryData();
    final playerFocus = FocusNode(debugLabel: 'player');
    addTearDown(playerFocus.dispose);
    var selected = 0;

    await _pump(
      tester,
      controller: controller,
      trigger: TvRelatedScrollTrigger(onLoadMore: controller.loadMore),
      playerFocus: playerFocus,
      onEpisode: (value) => selected = value,
    );

    await tester.tap(find.byKey(const ValueKey('tv-episode-1')));
    await tester.pump();
    expect(selected, 2);
  });

  testWidgets('真实拖到底触发 controller.loadMore，追加下一批', (tester) async {
    var moreBatchCalls = 0;
    final controller = RelatedController(
      autoQuery: false,
      bvid: 'BV0',
      firstBatch: (_) async => Success([for (var i = 1; i <= 12; i++) _hot(i)]),
      moreBatch: (freshIdx, ps) async {
        moreBatchCalls++;
        return Success([_rec(101), _rec(102), _rec(103)]);
      },
    );
    Get.put<RelatedController>(controller, tag: _heroTag);
    await controller.queryData();
    // 用生产 trigger 的同一段判定；fake 只记录真实调用。
    final trigger = TvRelatedScrollTrigger(onLoadMore: controller.loadMore);
    final playerFocus = FocusNode(debugLabel: 'player');
    addTearDown(playerFocus.dispose);

    await _pump(
      tester,
      controller: controller,
      trigger: trigger,
      playerFocus: playerFocus,
    );
    expect(controller.loadingState.value.dataOrNull!.length, 12);

    await tester.drag(find.byKey(_sidebarKey), const Offset(0, -2000));
    await tester.pump();
    await tester.pump();

    expect(moreBatchCalls, 1, reason: '触底必须真的走一次续批请求');
    expect(controller.loadingState.value.dataOrNull!.length, 15);
    expect(
      controller.loadingState.value.dataOrNull!
          .skip(12)
          .every(
            (e) => e.isContinuation,
          ),
      isTrue,
    );
  });

  testWidgets('续批失败后继续触底不自动重试，末尾重试按钮才重试', (tester) async {
    var fail = true;
    var fetchCalls = 0;
    final controller = RelatedController(
      autoQuery: false,
      bvid: 'BV0',
      firstBatch: (_) async => Success([for (var i = 1; i <= 12; i++) _hot(i)]),
      moreBatch: (freshIdx, ps) async {
        fetchCalls++;
        if (fail) return const Error('推荐加载失败');
        return Success([_rec(101)]);
      },
    );
    Get.put<RelatedController>(controller, tag: _heroTag);
    await controller.queryData();

    final trigger = TvRelatedScrollTrigger(onLoadMore: controller.loadMore);
    final playerFocus = FocusNode(debugLabel: 'player');
    addTearDown(playerFocus.dispose);
    await _pump(
      tester,
      controller: controller,
      trigger: trigger,
      playerFocus: playerFocus,
    );

    await tester.drag(find.byKey(_sidebarKey), const Offset(0, -2000));
    await tester.pump();
    await tester.pump();
    expect(fetchCalls, 1);
    expect(controller.loadMoreError.value, '推荐加载失败');
    expect(find.text('推荐加载失败'), findsOneWidget);

    // 继续拖到底：loadMore 被显式 guard 挡住，不自动重试。
    await tester.drag(find.byKey(_sidebarKey), const Offset(0, -200));
    await tester.pump();
    await tester.pump();
    expect(fetchCalls, 1);

    fail = false;
    await tester.tap(find.byKey(const ValueKey('tv-related-more-retry')));
    await tester.pump();
    await tester.pump();
    expect(fetchCalls, 2);
    expect(controller.loadMoreError.value, isNull);
    expect(controller.loadingState.value.dataOrNull!.length, 13);
  });

  testWidgets('播放器上按右键进入右栏（选集/相关），Back 不额外加返回按钮', (
    tester,
  ) async {
    final controller = _registerController();
    await controller.queryData();
    final playerFocus = FocusNode(debugLabel: 'player');
    addTearDown(playerFocus.dispose);

    await _pump(
      tester,
      controller: controller,
      trigger: TvRelatedScrollTrigger(onLoadMore: controller.loadMore),
      playerFocus: playerFocus,
    );

    expect(playerFocus.hasFocus, isTrue);
    expect(_focusInside(tester, _sidebarKey), isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    expect(
      _focusInside(tester, _sidebarKey),
      isTrue,
      reason: '遥控右键必须横进右栏，而不是留在播放器',
    );
  });
}
