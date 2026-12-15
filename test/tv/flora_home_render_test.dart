import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:PiliPlus/common/widgets/tv/tv_account_avatar.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/common/widgets/tv/tv_focus_indicator.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/main.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/main/tv_browse_memory.dart';
import 'package:PiliPlus/utils/oh_font.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// 电视首页生产组件的本地渲染截图。
///
/// 使用生产 `MainLayout`、`TvBrowseRail` / `TvBrowseBar` / `TvBrowsePane`，
/// 暗/亮两张图均截在一级菜单层，展示账号入口、二级栏和推荐内容预览。
/// 首页控制器依赖 GetX、网络和真实 session。推荐网格用固定数据、本地封面
/// 和生产 `VideoCardV` 离线呈现（六列、标题 + 时长、没有「换一换」）。
///
/// 默认跳过；设置 `--dart-define=flora.renderDir=<目录>` 后输出
/// `01_home.png`，并额外输出浅色版 `05_home_light.png`。
const String _renderDir = String.fromEnvironment('flora.renderDir');

const Key _captureKey = ValueKey('flora-home-capture');

/// 与生产推荐页一致的六列固定网格（`Pref.tvGridColumns` 的默认值）。
const int _columns = 6;
const int _itemCount = 18;

const List<String> _titles = [
  '【4K】这可能是今年最好看的动画短片',
  '硬核拆解：为什么这颗芯片这么强',
  '深夜食堂 | 一个人的第 100 顿晚饭',
  '国产独立游戏的美术到底有多能打',
  '3 小时讲透傅里叶变换，从零开始',
  '骑行 3000 公里，我拍到了什么',
  '老式收音机修复全过程，太解压了',
  '这可能是最详细的 Flutter 性能课',
  '海边的日落，4 分钟纯享画质',
  '机械键盘的轴体到底怎么选',
  '在县城开一家书店的第 3 年',
  '用 100 块钱做一桌菜，全家都吃撑',
  '把 20 年前的电脑改成 NAS',
  '雨天的东京，我走了一整天',
  '聊聊我为什么不再用手机拍照',
  '自己动手做一个六轴机械臂',
  '这支 MV 只用了一台老相机',
  '剪辑 6 年，我总结出这 5 条',
];

const List<String> _owners = [
  '影视飓风',
  '硬件茶谈',
  '盗月社食遇记',
  '独立游戏开发',
  '3Blue1Brown',
  '徐云流浪中国',
  '极客湾Geekerwan',
  'Flutter 开发',
  'Linksphotograph',
  '键盘侠',
  '小城书店',
  '王刚',
  '图拉丁吧',
  '东京摄影师',
  '影视飓风',
  '稚晖君',
  'MV 导演',
  '影视飓风',
];

const List<int> _views = [
  1284000,
  421000,
  889000,
  152000,
  98000,
  2331000,
  76000,
  314000,
  662000,
  129000,
  54000,
  457000,
  32000,
  785000,
  246000,
  91000,
  1127000,
  58000,
];

const List<int> _danmu = [
  12000,
  8000,
  15000,
  4000,
  6500,
  9000,
  1200,
  5000,
  7000,
  3000,
  800,
  6000,
  400,
  10000,
  3500,
  900,
  15000,
  700,
];

const List<int> _durations = [
  180,
  257,
  334,
  411,
  428,
  205,
  282,
  359,
  376,
  455,
  230,
  247,
  324,
  401,
  438,
  195,
  329,
  349,
];

const List<int> _daysAgo = [
  3,
  7,
  2,
  5,
  1,
  4,
  6,
  3,
  1,
  14,
  30,
  3,
  2,
  7,
  4,
  21,
  2,
  5,
];

/// 默认 TV 栏目顺序与 `HomeController.setTabConfig`、`MainApp._tvRail` 一致。
const List<(String, String, IconData)> _railDestinations = [
  ('rcmd', '推荐', Icons.grid_view_outlined),
  ('hot', '热门', Icons.trending_up),
  ('rank', '分区', Icons.apps),
  ('bangumi', '番剧', Icons.animation),
  ('cinema', '影视', Icons.movie_outlined),
  ('live', '直播', Icons.live_tv),
  ('dynamics', '动态', CustomIcons.motion_photos_on_outlined),
];

const List<(String, String, IconData)> _accountDestinations = [
  (TvBrowseMemory.history, '观看记录', Icons.history),
  (TvBrowseMemory.subscriptions, '个人订阅', Icons.subscriptions_outlined),
  (TvBrowseMemory.later, '稍后再看', Icons.watch_later_outlined),
  (TvBrowseMemory.favorites, '收藏', Icons.bookmark_border),
  ('settings', '设置', Icons.settings_outlined),
];

/// 推荐页顶栏的真实分类（`TvRecommendations` 的 `_categories`）。
const List<String> _tabs = [
  '推荐',
  '动画榜',
  '音乐榜',
  '游戏榜',
  '知识榜',
  '科技榜',
  '影视榜',
  '美食榜',
];

const double _logicalWidth = 1920;
const double _logicalHeight = 1080;
const int _renderDpr = 8;
const int _expectedPixelWidth = 15360;
const int _expectedPixelHeight = 8640;

/// `setUpAll` 中由 `MyApp.getAllTheme()` 算出的当前 TV 亮/暗主题（叠中文字族）。
late ThemeData _darkTheme;
late ThemeData _lightTheme;

/// 本地封面调色板，只用于离线渲染，不参与业务。
const List<List<Color>> _coverPalettes = [
  [Color(0xFF6B3A78), Color(0xFF2A1C33)],
  [Color(0xFF8A3B45), Color(0xFF341F26)],
  [Color(0xFF8A7330), Color(0xFF332D1C)],
  [Color(0xFF65702D), Color(0xFF262E1B)],
  [Color(0xFF2D7378), Color(0xFF1C2E36)],
  [Color(0xFF3B4A8F), Color(0xFF23243D)],
];

Future<void> main() async {
  if (_renderDir.isEmpty) {
    testWidgets(
      '电视首页生产组件截图',
      (tester) async {},
      skip: true,
    );
    return;
  }

  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late List<Uint8List> covers;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flora_home_render_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    await _loadFonts();
    final (light, dark) = MyApp.getAllTheme();
    _darkTheme = _withCjkFont(dark);
    _lightTheme = _withCjkFont(light);
  });

  tearDownAll(() async {
    // 封面只在内存里，不再产生 tempDir/covers 文件句柄；tempDir 仅给 Hive
    // 用。清缓存后关闭 Hive，再直接删临时目录（不再吞 errno 32/5）。
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    _covers = null;
    await Hive.close();
    await _deleteTempDir(tempDir);
  });

  Future<List<Uint8List>> ensureCovers(WidgetTester tester) async {
    final ready = _covers;
    if (ready != null) return ready;
    final generated = await tester.runAsync(_generateCovers);
    return _covers = generated!;
  }

  /// 安装本地封面缓存管理器，全程离线。
  ///
  /// 这里**不能**先把 `defaultCacheManager` 读出来再保存：该静态字段的初始化
  /// 表达式就是 `DefaultCacheManager.instance!`，而测试进程里没有任何地方调用
  /// `DefaultCacheManager.init()`，一读就会抛空检查异常。
  void useLocalCovers(List<Uint8List> covers) {
    CachedNetworkImageProvider.defaultCacheManager = _CoverCacheManager(covers);
  }

  Future<TvBrowseFlow> pumpHome(
    WidgetTester tester, {
    required bool dark,
  }) async {
    tester.view.physicalSize = const Size(
      _logicalWidth * _renderDpr,
      _logicalHeight * _renderDpr,
    );
    tester.view.devicePixelRatio = _renderDpr.toDouble();
    addTearDown(tester.view.reset);

    final flow = TvBrowseFlow(collapseMenus: true);
    addTearDown(flow.dispose);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? _darkTheme : _lightTheme,
        home: RepaintBoundary(
          key: _captureKey,
          child: TvFocusIndicator(
            child: Material(
              child: MainLayout(
                sideBar: TvBrowseRail(
                  flow: flow,
                  destinations: [
                    for (final (id, label, icon) in _railDestinations)
                      TvRailDestination(id: id, label: label, icon: Icon(icon)),
                  ],
                  selectedId: 'rcmd',
                  onSelected: (id) {
                    if (id == 'rcmd') flow.moveTo(TvBrowseLevel.header);
                  },
                  account: const TvAccountAvatar(),
                  accountLabel: '扫码登录',
                  onAccount: () {},
                  accountDestinations: [
                    for (final (id, label, icon) in _accountDestinations)
                      TvRailDestination(id: id, label: label, icon: Icon(icon)),
                  ],
                ),
                bottomNav: null,
                body: TvBrowseScope(
                  flow: flow,
                  onSearch: () {},
                  child: TvBrowsePane(
                    header: const TvBrowseBar(tabs: _tabs),
                    child: _homeContent(_videoItems),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    flow.moveTo(TvBrowseLevel.rail);
    await tester.pumpAndSettle();

    // 图片解码在真实事件循环里完成，而 cached_network_image 的 async* 续体
    // 落在测试的 FakeAsync zone 中；只在 runAsync 里等待不会 flush 这些微任务。
    // 交替让真实事件循环推进解码、再 pump 刷新续体和帧，直到 18 张封面都
    // 替换掉 loading 占位图。
    bool coversLoaded() => find
        .byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/images/loading.png',
        )
        .evaluate()
        .isEmpty;
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (coversLoaded()) break;
    }
    await tester.pumpAndSettle();
    expect(
      coversLoaded(),
      isTrue,
      reason: '首页 18 张本地封面应已解码并替换占位图，实际仍有占位图',
    );
    return flow;
  }

  Future<void> capture(WidgetTester tester, String fileName) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_captureKey),
    );
    expect(boundary.size, const Size(_logicalWidth, _logicalHeight));
    final outputDir = Directory(_renderDir)..createSync(recursive: true);
    final file = File('${outputDir.path}/$fileName');
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _renderDpr.toDouble());
      try {
        expect(
          image.width,
          _expectedPixelWidth,
          reason: '实际像素宽必须是 $_expectedPixelWidth（1920×$_renderDpr）',
        );
        expect(
          image.height,
          _expectedPixelHeight,
          reason: '实际像素高必须是 $_expectedPixelHeight（1080×$_renderDpr）',
        );
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        expect(data, isNotNull, reason: 'PNG 编码失败');
        await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
      } finally {
        image.dispose();
      }
    });
    expect(file.existsSync(), isTrue);
    expect(file.lengthSync(), greaterThan(0));
  }

  testWidgets('首页暗色：一级菜单、二级栏和六列推荐预览', (tester) async {
    covers = await ensureCovers(tester);
    useLocalCovers(covers);

    final flow = await pumpHome(tester, dark: true);

    expect(find.byType(TvBrowseRail), findsOneWidget);
    expect(find.byType(TvBrowseBar), findsOneWidget);
    expect(find.byType(TvBrowsePane), findsOneWidget);
    expect(find.byType(FloraSectionLabel), findsOneWidget);
    expect(find.byType(VideoCardV), findsNWidgets(_itemCount));
    expect(find.text('换一换'), findsNothing);
    expect(find.text(_titles.first), findsOneWidget);
    expect(find.text('03:00'), findsOneWidget);

    _expectSixColumns(tester);
    _expectRailOverview(tester);
    await capture(tester, '01_home.png');

    // 截图停在一级菜单，另外验证继续浏览时两个菜单会依次收起。
    await _expectMenusCollapse(tester, flow);

    // 卸载最后一帧，释放封面图片/解码资源，避免 Windows 上临时目录句柄
    // 一直活到进程退出（tearDownAll 删除临时目录时不能吞掉清理错误）。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('首页浅色：一级菜单、二级栏和六列推荐预览', (tester) async {
    covers = await ensureCovers(tester);
    useLocalCovers(covers);

    await pumpHome(tester, dark: false);
    _expectSixColumns(tester);
    _expectRailOverview(tester);
    await capture(tester, '05_home_light.png');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

List<Uint8List>? _covers;

Future<void> _deleteTempDir(Directory dir) async {
  if (!dir.existsSync()) return;
  await dir.delete(recursive: true);
}

/// 生产色板/焦点样式保持 `MyApp.getAllTheme()` 原样，只把字形换成随包分发的
/// HarmonyOS Sans SC（`flutter_tester` 没有系统字体）。
ThemeData _withCjkFont(ThemeData base) => base.copyWith(
  textTheme: base.textTheme.apply(fontFamily: OhFont.family),
  primaryTextTheme: base.primaryTextTheme.apply(fontFamily: OhFont.family),
);

Future<void> _loadFonts() async {
  final regular = await _bundledFont(OhFont.assetRegular);
  final bold = await _bundledFont(OhFont.assetBold);
  // 用随包分发的 OpenHarmony 字体（Regular 400 + Bold 700 两张静态字重），
  // 不再借 C:/Windows/Fonts 的系统字：截图要和真机同一套字形。
  await (FontLoader(OhFont.family)
        ..addFont(Future.value(regular))
        ..addFont(Future.value(bold)))
      .load();
  // Roboto 兜底：Material Typography 的默认族，兜住没走主题字体的 Text
  await (FontLoader('Roboto')..addFont(Future.value(regular))).load();
  await (FontLoader(
    'custom_icon',
  )..addFont(_bundledFont('assets/fonts/custom_icon.ttf'))).load();

  final iconFont = _findMaterialIconFont();
  if (iconFont == null) {
    throw StateError(
      '找不到 MaterialIcons 字体：'
      '请设置 FLUTTER_ROOT，或确认 .tools/flutter 缓存完整',
    );
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(ByteData.sublistView(await iconFont.readAsBytes())),
      ))
      .load();
}

/// 读随包分发的字库：先走资产 bundle，bundle 里没有就直接读工程内的文件
/// （`flutter test` 的 cwd 是包根目录）。
Future<ByteData> _bundledFont(String asset) async {
  try {
    return await rootBundle.load(asset);
  } catch (_) {
    final file = File(asset);
    if (!file.existsSync()) rethrow;
    return ByteData.sublistView(await file.readAsBytes());
  }
}

File? _findMaterialIconFont() {
  const relative =
      'bin/cache/artifacts/material_fonts/materialicons-regular.otf';
  final envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    final file = File('$envRoot/$relative');
    if (file.existsSync()) return file;
  }
  var dir = Directory.current;
  for (var i = 0; i < 8; i++) {
    final file = File('${dir.path}/.tools/flutter/$relative');
    if (file.existsSync()) return file;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

Future<List<Uint8List>> _generateCovers() async {
  final files = <Uint8List>[];
  for (var i = 0; i < _itemCount; i++) {
    final palette = _coverPalettes[i % _coverPalettes.length];
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const width = 640.0;
    const height = 360.0;

    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, width, height),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset.zero,
          const ui.Offset(width, height),
          palette,
        ),
    );

    // 抽象缩略图：柔和光斑 + 两条信息块，避免伪造真实视频画面。
    canvas.drawCircle(
      const ui.Offset(width * 0.8, height * 0.18),
      height * 0.34,
      ui.Paint()..color = const Color(0x2EFFFFFF),
    );
    canvas.drawCircle(
      const ui.Offset(width * 0.16, height * 0.95),
      height * 0.5,
      ui.Paint()..color = const Color(0x33000000),
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        const ui.Rect.fromLTWH(width * 0.58, height * 0.2, width * 0.26, 16),
        const ui.Radius.circular(2),
      ),
      ui.Paint()..color = const Color(0x1FFFFFFF),
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        const ui.Rect.fromLTWH(width * 0.1, height * 0.62, width * 0.3, 38),
        const ui.Radius.circular(2),
      ),
      ui.Paint()..color = const Color(0x1AFFFFFF),
    );
    final line = ui.Path()
      ..moveTo(width * 0.52, height * 0.78)
      ..lineTo(width, height * 0.46);
    canvas.drawPath(
      line,
      ui.Paint()
        ..color = const Color(0x14FFFFFF)
        ..strokeWidth = 2,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    files.add(Uint8List.fromList(data!.buffer.asUint8List()));
  }
  return files;
}

/// 只提供 `readAsBytes` 的内存 File：cached_network_image 的 IO loader 只需
/// 这一个方法，不创建任何临时封面文件，Windows 上也就没有文件句柄可残留。
class _MemoryCoverFile implements File {
  _MemoryCoverFile(this._bytes);

  final Uint8List _bytes;

  @override
  Future<Uint8List> readAsBytes() async => Uint8List.fromList(_bytes);

  @override
  String get path => 'memory://flora-cover/${identityHashCode(_bytes)}';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CoverCacheManager extends BaseCacheManager with ImageCacheManager {
  _CoverCacheManager(this.files);

  final List<Uint8List> files;

  File _fileFor(String url) {
    final match = RegExp(r'cover/(\d+)').firstMatch(url);
    final index = match == null ? 0 : int.parse(match.group(1)!) % files.length;
    return _MemoryCoverFile(files[index]);
  }

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    return Stream.value(
      FileInfo(
        _fileFor(url),
        FileSource.Cache,
        DateTime.now().add(const Duration(days: 1)),
        url,
      ),
    );
  }

  @override
  Stream<FileResponse> getImageFile(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
    int? maxHeight,
    int? maxWidth,
  }) => getFileStream(
    url,
    key: key,
    headers: headers,
    withProgress: withProgress,
  );

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) {
    return Future.value(null);
  }

  @override
  Future<File> getSingleFile(
    String url, {
    String? key,
    Map<String, String>? headers,
  }) {
    return Future.value(_fileFor(url));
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
    throw UnimplementedError('offline cover cache is read only');
  }

  @override
  Future<void> removeFile(String key) async {}

  @override
  Future<void> emptyCache() async {}

  @override
  Future<void> dispose() async {}
}

final List<RcmdVideoItemModel> _videoItems = List.generate(
  _itemCount,
  (index) {
    final now = DateTime.now();
    return RcmdVideoItemModel.fromJson({
      'id': 1000 + index,
      'bvid': 'BV1xx411c7m${index.toString().padLeft(2, '0')}',
      'cid': 2000 + index,
      'goto': 'av',
      'uri': null,
      'pic': 'https://flora.local/cover/${index.toString().padLeft(2, '0')}',
      'title': _titles[index],
      'duration': _durations[index],
      'pubdate':
          now
              .subtract(Duration(days: _daysAgo[index], hours: 2))
              .millisecondsSinceEpoch ~/
          1000,
      'owner': {'mid': 100 + index, 'name': _owners[index]},
      'stat': {
        'view': _views[index],
        'like': _views[index] ~/ 20,
        'danmaku': _danmu[index],
      },
      'is_followed': 0,
    });
  },
  growable: false,
);

Widget _homeContent(List<RcmdVideoItemModel> items) {
  return Container(
    margin: const EdgeInsets.symmetric(horizontal: Style.safeSpace),
    // 这里原来只给了 `clipBehavior: Clip.hardEdge` 而没有 decoration，
    // Container 在 clipBehavior != none 时要求有 decoration，会直接断言。
    // 这块本来就没有背景色，用 ClipRect 做同样的硬边裁剪即可。
    child: ClipRect(
      child: CustomScrollView(
        physics: const NeverScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.only(top: Style.cardSpace, bottom: 100),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final columns = Pref.tvGridColumns;
                final cellWidth =
                    (constraints.crossAxisExtent -
                        Style.cardSpace * (columns - 1)) /
                    columns;
                return SliverMainAxisGroup(
                  slivers: [
                    const SliverToBoxAdapter(child: _TvRecommendHeader()),
                    SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: Style.cardSpace,
                        crossAxisSpacing: Style.cardSpace,
                        mainAxisExtent:
                            cellWidth * 9 / 16 +
                            MediaQuery.textScalerOf(context).scale(78),
                      ),
                      itemCount: items.length,
                      itemBuilder: (context, index) =>
                          VideoCardV(videoItem: items[index]),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

/// 对应 `RcmdPage._tvHeader()`：`RECOMMEND / 推荐` + 一条结构线。
class _TvRecommendHeader extends StatelessWidget {
  const _TvRecommendHeader();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: FloraTokens.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FloraSectionLabel(en: 'RECOMMEND', zh: '推荐'),
          SizedBox(height: FloraTokens.sp2),
          FloraStructureLine(),
        ],
      ),
    );
  }
}

void _expectSixColumns(WidgetTester tester) {
  expect(Pref.tvGridColumns, _columns);
  final rects = [
    for (var i = 0; i < _columns; i++)
      tester.getRect(find.byType(VideoCardV).at(i)),
  ];
  for (var i = 1; i < rects.length; i++) {
    expect(rects[i].top, closeTo(rects[0].top, 0.5));
    expect(rects[i].left, greaterThan(rects[i - 1].left));
  }
  final nextRow = tester.getRect(find.byType(VideoCardV).at(_columns));
  expect(nextRow.top, greaterThan(rects.first.bottom));
}

final _recommendationRail = find.byKey(const ValueKey<Object>('rcmd'));
final _recommendationTab = find.byKey(const ValueKey((0, '推荐')));

void _expectRailOverview(WidgetTester tester) {
  final selected = find.descendant(
    of: _recommendationRail,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.selected == true &&
          widget.properties.label == '推荐',
    ),
  );
  expect(selected, findsOneWidget);
  expect(_focusInside(tester, _recommendationRail), isTrue);
  expect(_recommendationTab, findsOneWidget);
  expect(find.byKey(const ValueKey('tv-search')), findsOneWidget);
  expect(find.text('我的'), findsNothing);

  final avatar = find.byKey(const ValueKey('tv-account'));
  expect(avatar, findsOneWidget);
  expect(
    tester.getRect(avatar).top,
    greaterThan(
      tester.getRect(find.byKey(const ValueKey<Object>('dynamics'))).bottom,
    ),
  );
  var previousBottom = tester.getRect(avatar).bottom;
  for (final (id, label, _) in _accountDestinations) {
    final entry = find.byKey(ValueKey<Object>(id));
    expect(
      find.descendant(of: entry, matching: find.text(label)),
      findsOneWidget,
    );
    final rect = tester.getRect(entry);
    expect(rect.top, greaterThanOrEqualTo(previousBottom));
    previousBottom = rect.bottom;
  }
  expect(previousBottom, lessThan(_logicalHeight));
}

Future<void> _expectMenusCollapse(
  WidgetTester tester,
  TvBrowseFlow flow,
) async {
  final card = find.byType(VideoCardV).first;
  final overviewRect = tester.getRect(card);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  expect(flow.level, TvBrowseLevel.header);
  expect(_recommendationRail, findsNothing);
  expect(_focusInside(tester, _recommendationTab), isTrue);
  final headerRect = tester.getRect(card);
  expect(overviewRect.left - headerRect.left, closeTo(TvBrowseRail.width, 0.5));

  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  expect(flow.level, TvBrowseLevel.content);
  expect(_recommendationRail, findsNothing);
  expect(_recommendationTab, findsNothing);
  expect(
    headerRect.top - tester.getRect(card).top,
    closeTo(TvBrowseBar.height, 0.5),
  );

  expect(flow.back(), isTrue);
  await tester.pumpAndSettle();
  expect(_focusInside(tester, _recommendationTab), isTrue);
  expect(flow.back(), isTrue);
  await tester.pumpAndSettle();
  _expectRailOverview(tester);
}

bool _focusInside(WidgetTester tester, Finder finder) {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  final target = tester.element(finder);
  if (identical(context, target)) return true;
  var inside = false;
  context.visitAncestorElements((ancestor) {
    if (identical(ancestor, target)) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}
