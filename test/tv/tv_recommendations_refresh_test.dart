import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/home/tv_recommendations.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// 电视「推荐」页的真实接线测试（不算组件快照，也不联网）。
///
/// 覆盖 `TvRecommendations` 顶栏「当前项长按刷新」这条真实链路：
///
/// 1. `TvBrowseBar` 的方向键只移动焦点，不确认、不刷新；
/// 2. 短按遥控器 OK / 鼠标点击当前项只确认稳定 ID、下钻内容，不触发刷新，
///    再次短按重进当前分类也不会刷新；
/// 3. 长按当前已确认项（硬件长 OK / 触屏长按 / 鼠标长按）走
///    `TvBrowseBar.onReselected` → `TvRecommendations._onTabReselected`
///    → `RcmdPageState.refreshFromTvTab` → 真实 `RefreshIndicator.show()`
///    → 真实 `RcmdController.onRefresh` → `customGetData`，且同一按只刷新
///    一次、不下钻、不丢菜单焦点；
/// 4. 刷新在途时再次长按被 `_refreshing`/`isLoading` 挡住，长按不会叠加出
///    第二次刷新。
///
/// 替身范围刻意压到最小：只覆写 `RcmdController.customGetData()` 来记录
/// 真实触发次数并返回固定数据；`onRefresh` / `showRefresh` / `refreshKey` /
/// `RefreshIndicator` / `RcmdPage` / `TvBrowseBar` / `TvBrowseFlow` 全部是
/// 生产实现。`RcmdPageState` 里写的是 `Get.put(RcmdController())`，GetX 对
/// 已注册且未 dirty 的同一个 key 不会替换，所以这里先用 `Get.lazyPut` 预注册
/// 替身，页面挂载时 `Get.put` 会复用替身并触发它的真实 `onInit`（开机首次
/// 加载就发生在这个时点）。被 `Get.put(RcmdController())` 现构造出来又丢弃的
/// 那个真实对象不会 `onInit`，不会发请求。
///
/// 封面：只装一个「永远待下载」的本地 cache manager，测试不触网、也不在
/// widget 测试的伪时钟里做真实文件解码；列表仍是生产 `VideoCardV`。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flora_rcmd_refresh_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    Get.testMode = true;
    // 生产 main 里由 DefaultCacheManager.init() 提供；widget 测试没有这一步，
    // 不替换的话第一次取图会读到 null。这里给一个永不完成的本地 manager。
    CachedNetworkImageProvider.defaultCacheManager = _OfflineCacheManager();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(Get.reset);

  testWidgets('短按只确认下钻不刷新，长按当前项才刷新一次', (tester) async {
    final flow = TvBrowseFlow();
    final controller = _RecordingRcmdController();
    Get.lazyPut<RcmdController>(() => controller, fenix: false);

    try {
      // 页面还没挂载：替身不能被提前 onInit。
      expect(controller.fetches, 0, reason: '预注册不能提前发请求');

      await _pumpRecommendations(tester, flow);

      expect(controller.fetches, 1, reason: '开机 RcmdPage.onInit 只加载一次');
      expect(controller.fetchPages, const [0], reason: '首页请求页码为 0');
      expect(controller.isLoading, isFalse);
      expect(find.byType(TvRecommendations), findsOneWidget);
      expect(find.byType(RcmdPage), findsOneWidget);
      expect(
        find.byType(VideoCardV),
        findsWidgets,
        reason: '沿用真实列表组件，而不是测试里自画的占位',
      );

      await _enterHeader(tester, flow);
      expect(_focusedIn(tester, _tabKey(_currentTab)), isTrue);

      // 这个夹具保留菜单可见，覆盖当前项的刷新入口。层级预览由浏览流程用例覆盖。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        _focusedIn(tester, _tabKey(_secondTab)),
        isTrue,
        reason: '右方向键把焦点移到下一个标签',
      );
      expect(_selectedIndex(tester), _currentTab.$1);
      expect(controller.fetches, 1, reason: '方向键不能触发刷新');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_focusedIn(tester, _tabKey(_currentTab)), isTrue);
      expect(_selectedIndex(tester), _currentTab.$1);
      expect(controller.fetches, 1);

      // 遥控器短按 OK：当前项只确认并下钻，不刷新。
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(controller.fetches, 1, reason: '短按当前项不能触发刷新');
      expect(_selectedIndex(tester), _currentTab.$1);
      expect(flow.level, TvBrowseLevel.content, reason: '短按仍按原流程进入内容区');

      // 回到顶栏后再次短按重进当前分类，同样不刷新。
      await _enterHeader(tester, flow);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(controller.fetches, 1, reason: '短按重进当前分类不刷新');
      expect(flow.level, TvBrowseLevel.content);

      // 鼠标点击当前项：与短按相同，只确认下钻，不刷新。
      await _enterHeader(tester, flow);
      await tester.tap(
        _tabText(_currentTab.$2),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(controller.fetches, 1, reason: '鼠标点击当前项不刷新');
      expect(_selectedIndex(tester), _currentTab.$1, reason: '点击当前项不改变选择');
      expect(flow.level, TvBrowseLevel.content);

      // 触屏长按当前项：刷新一次，不下钻，菜单焦点保留。
      await _enterHeader(tester, flow);
      await tester.longPress(
        _tabText(_currentTab.$2),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(controller.fetches, 2, reason: '触屏长按当前项刷新一次');
      expect(controller.fetchPages, const [0, 0]);
      expect(flow.level, TvBrowseLevel.header, reason: '长按刷新不下钻');
      expect(_focusedIn(tester, _tabKey(_currentTab)), isTrue);

      // 鼠标长按当前项：同样刷新一次且不改变层级/焦点。
      await tester.longPress(
        _tabText(_currentTab.$2),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(controller.fetches, 3, reason: '鼠标长按当前项刷新一次');
      expect(controller.fetchPages, const [0, 0, 0]);
      expect(flow.level, TvBrowseLevel.header);
      expect(_focusedIn(tester, _tabKey(_currentTab)), isTrue);

      // 实体遥控器长按 OK：只刷新一次，松开不会补发短按（否则会下钻）。
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(TvPressWrapper.longPressDuration);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(controller.fetches, 4, reason: '硬件长 OK 刷新一次且不触发短按');
      expect(controller.fetchPages, const [0, 0, 0, 0]);
      expect(flow.level, TvBrowseLevel.header, reason: '实体长按不得下钻');
      expect(_focusedIn(tester, _tabKey(_currentTab)), isTrue);
      expect(tester.takeException(), isNull);
    } finally {
      await _unmount(tester);
      flow.dispose();
      Get.reset();
    }
  });

  testWidgets('长按刷新在途时再次长按不叠加副作用', (tester) async {
    final flow = TvBrowseFlow();
    final controller = _RecordingRcmdController();
    Get.lazyPut<RcmdController>(() => controller, fenix: false);

    try {
      await _pumpRecommendations(tester, flow);
      expect(controller.fetches, 1);

      await _enterHeader(tester, flow);

      // 让下一次刷新停在 in-flight 状态，由实体长 OK 启动。
      final gate = Completer<void>();
      controller.hold = gate;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(TvPressWrapper.longPressDuration);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(controller.fetches, 2, reason: '长 OK 启动了这次在途刷新');
      expect(controller.isLoading, isTrue);

      // 在途：鼠标长按当前项，不能排队第二次请求。
      await tester.longPress(
        _tabText(_currentTab.$2),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(controller.fetches, 2, reason: '在途鼠标长按被 _refreshing/isLoading 挡住');

      // 在途：再次实体长 OK，同样不能排队。
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(TvPressWrapper.longPressDuration);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(controller.fetches, 2, reason: '在途硬件长按不能叠加刷新');

      gate.complete();
      controller.hold = null;
      await tester.pumpAndSettle();
      expect(controller.fetches, 2, reason: '在途刷新只完成那一次');
      expect(controller.isLoading, isFalse);

      // 在途结束后恢复：长按仍能正常刷新一次。
      await _enterHeader(tester, flow);
      await tester.longPress(
        _tabText(_currentTab.$2),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(controller.fetches, 3, reason: '清空后恢复真实刷新能力');
      expect(controller.fetchPages, const [0, 0, 0]);
      expect(tester.takeException(), isNull);
    } finally {
      controller.hold = null;
      await _unmount(tester);
      flow.dispose();
      Get.reset();
    }
  });
}

// ── 真实页面夹具 ───────────────────────────────────────────────────────────

const int _currentTabIndex = 0;
const String _currentTabLabel = '推荐';
const String _secondTabLabel = '动画榜';
const (int, String) _currentTab = (_currentTabIndex, _currentTabLabel);
const (int, String) _secondTab = (1, _secondTabLabel);

/// 真实 `TvRecommendations` 放在真实 `TvBrowseScope` / `TvBrowseFlow` 里，
/// 外加生产 `main.dart` 同一组遥控器 Shortcuts（select/enter → ActivateIntent）。
Widget _fixture(TvBrowseFlow flow) {
  return GetMaterialApp(
    debugShowCheckedModeBanner: false,
    // 电视壳层同样关闭 Material 3 的 InkSparkle：测试进程没有打包
    // `packages/material_ui/shaders/ink_sparkle.frag`，而 TV 设置本来就
    // 使用 NoSplash。保留生产加载帧，不靠改尺寸绕过骨架溢出。
    theme: ThemeData(
      useMaterial3: true,
      splashFactory: NoSplash.splashFactory,
    ),
    builder: (context, child) {
      final tvChild = child ?? const SizedBox.shrink();
      return Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.select, includeRepeats: false):
              ActivateIntent(),
          SingleActivator(
            LogicalKeyboardKey.gameButtonA,
            includeRepeats: false,
          ): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
              ActivateIntent(),
          SingleActivator(
            LogicalKeyboardKey.numpadEnter,
            includeRepeats: false,
          ): ActivateIntent(),
        },
        child: tvChild,
      );
    },
    home: Scaffold(
      body: TvBrowseScope(
        flow: flow,
        onSearch: () {},
        child: const TvRecommendations(),
      ),
    ),
  );
}

Future<void> _pumpRecommendations(
  WidgetTester tester,
  TvBrowseFlow flow,
) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_fixture(flow));
  await tester.pumpAndSettle(
    const Duration(milliseconds: 50),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
}

/// 真实壳层里从「左栏」进入「顶栏」：焦点落到当前选中项。
Future<void> _enterHeader(WidgetTester tester, TvBrowseFlow flow) async {
  flow.moveTo(TvBrowseLevel.header);
  await tester.pumpAndSettle();
  expect(
    _focusedIn(tester, _tabKey(_currentTab)),
    isTrue,
    reason: '进入顶栏后焦点应回到当前选中项，后续 OK 才有意义',
  );
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

Finder _tabKey((int, String) tab) => find.byKey(ValueKey(tab));

Finder _tabText(String label) => find.descendant(
  of: find.byType(TvBrowseBar),
  matching: find.text(label),
);

int _selectedIndex(WidgetTester tester) =>
    tester.widget<TvBrowseBar>(find.byType(TvBrowseBar)).selectedIndex;

/// 焦点是否落在 [finder] 命中的 widget（或它的后代）里。
///
/// 与 `tv_browse_flow_test.dart` 同一判定：`Semantics` 是 `InkWell` 的祖先，
/// 不能只看 primaryFocus 是不是 finder 命中的 Element。
bool _focusedIn(WidgetTester tester, Finder finder) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  final expected = finder.evaluate().toSet();
  if (expected.isEmpty) return false;
  if (expected.contains(focused)) return true;
  var found = false;
  focused.visitAncestorElements((element) {
    if (!expected.contains(element)) return true;
    found = true;
    return false;
  });
  return found;
}

// ── 最小替身 ───────────────────────────────────────────────────────────────

/// 只覆写 `customGetData()`：记录真实触发（次数与当时 page），返回固定数据。
/// `onRefresh` / `showRefresh` / `refreshKey` / `isLoading` / `scrollController`
/// 全部保留生产实现。
class _RecordingRcmdController extends RcmdController {
  final List<int> fetchPages = <int>[];

  /// 非空时让本次 `customGetData` 停在 in-flight，测试用它验证去重。
  Completer<void>? hold;

  int get fetches => fetchPages.length;

  @override
  Future<LoadingState<dynamic>> customGetData() async {
    fetchPages.add(page);
    final gate = hold;
    if (gate != null) {
      await gate.future;
    }
    return Success<List<dynamic>>(_videoItems());
  }
}

List<dynamic> _videoItems() {
  // Keep the test's viewport away from the production prefetch zone. Request
  // counts below are for explicit menu refresh, not for fetching more rows.
  return List<dynamic>.generate(
    144,
    (index) => RcmdVideoItemModel.fromJson({
      'id': 1000 + index,
      'bvid': 'BV1xx411c7m${index.toString().padLeft(2, '0')}',
      'cid': 2000 + index,
      'goto': 'av',
      'uri': null,
      'pic': 'https://flora.local/cover/${index % 6}.jpg',
      'title': '接线测试视频 $index',
      'duration': 120 + index,
      'pubdate': 1700000000 + index,
      'owner': {'mid': 100 + index, 'name': '接线测试 UP $index'},
      'stat': {'view': 10000 + index, 'like': 100, 'danmaku': 10},
      'is_followed': 0,
    }),
  );
}

/// 永远拿不到文件的本地 cache manager：不联网，也不在伪时钟里做真实解码。
class _OfflineCacheManager extends BaseCacheManager with ImageCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    // 保持 pending：生产 `CachedNetworkImage` 会渲染自己的占位层。
    return Stream<FileResponse>.fromFuture(Completer<FileResponse>().future);
  }

  @override
  Stream<FileResponse> getImageFile(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
    int? maxHeight,
    int? maxWidth,
  }) {
    return getFileStream(
      url,
      key: key,
      headers: headers,
      withProgress: withProgress,
    );
  }

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) {
    return Future<FileInfo?>.value(null);
  }

  @override
  Future<File> getSingleFile(
    String url, {
    String? key,
    Map<String, String>? headers,
  }) {
    throw UnimplementedError('offline test cache is read only');
  }

  @override
  Future<File> putFile(
    String url,
    List<int> fileBytes, {
    String? key,
    String? eTag,
    Duration maxAge = const Duration(days: 30),
    String fileExtension = 'file',
  }) {
    throw UnimplementedError('offline test cache is read only');
  }

  @override
  Future<void> removeFile(String key) async {}

  @override
  Future<void> emptyCache() async {}

  @override
  Future<void> dispose() async {}
}
