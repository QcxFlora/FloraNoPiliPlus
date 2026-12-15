// Rhine 改版回归核查图：TV 拼音键盘声母盘 / 按「无声母」后的韵母盘 /
// TV 播放器三分区控制层，各落一张 16K（1920×1080 逻辑、DPR 8）截图。
//
// 跑法（在 `work/FloraNoPiliPlus-main` 下，传入全新的绝对目录）：
//   flutter test test/tv/flora_rhine_update_render_test.dart \
//     --dart-define=flora.rhineRenderDir=E:/some/abs/rhine-update-dir
//
// 约束：
// * 未传 `flora.rhineRenderDir` 时整组 skip，默认 CI 不产出图片。
// * 固定逻辑尺寸 1920×1080、DPR 8，即 15360×8640；不提供降采样开关。
// * 只用独立的新文件名；目录必须是绝对路径，目标文件已存在时直接失败，
//   不覆盖任何历史 PNG。本文件本身也不触碰旧渲染测试的输出目录。
// * 搜索键盘只渲染生产 `TvSearchKeyboard`：控制器为空、远端候选为空，
//   完全离线；第二张图用 `tv-ime-key-pinyin-initial-zero` 这个真实按键进入
//   韵母步，不靠私有状态摆拍。
// * 播放器只渲染生产 `TvPlayerControls`，背景是自绘的「视频画面占位」，
//   不引入真实视频帧或外网素材。控制器用 `implements PlPlayerController`
//   的最小假探针（暂停、全屏、未锁控件），不启动 mpv、不创建真实播放器、
//   不联网。按生产的全屏暂停状态自动显示中心三角和底栏。
// * 只补齐 flutter_tester 缺失的三件事：临时 Hive（主题要读 Pref）、
//   随包分发的 HarmonyOS Sans SC、`$FLUTTER_ROOT` 下的 MaterialIcons。
//   主题仍然来自 `MyApp.getAllTheme()` 的深色生产主题，只重挂中文字族。
// * 落盘前打印每张图的逻辑边界、像素尺寸和字节数；测试同时断言这些边界。

import 'dart:io';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/main.dart';
import 'package:PiliPlus/pages/search/widgets/tv_search_keyboard.dart';
import 'package:PiliPlus/pages/video/widgets/tv_player_controls.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/utils/oh_font.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/foundation.dart' show ValueChanged, debugPrint;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// 由 runner 传入的绝对输出目录；为空表示这次只跑默认 skip。
const String _rhineRenderDir = String.fromEnvironment('flora.rhineRenderDir');

const double _logicalWidth = 1920;
const double _logicalHeight = 1080;
const int _renderDpr = 8;
const int _expectedPixelWidth = 15360;
const int _expectedPixelHeight = 8640;

const String _searchInitialsCaptureId = 'flora-rhine-search-initials-capture';
const String _searchZeroFinalsCaptureId =
    'flora-rhine-search-zero-finals-capture';
const String _playerCaptureId = 'flora-rhine-player-capture';

const String _searchInitialsFileName =
    'flora_rhine_update_01_search_initials.png';
const String _searchZeroFinalsFileName =
    'flora_rhine_update_02_search_zero_finals.png';
const String _playerFileName =
    'flora_rhine_update_03_player_controls_fullscreen_paused.png';

const List<String> _outputFileNames = <String>[
  _searchInitialsFileName,
  _searchZeroFinalsFileName,
  _playerFileName,
];

/// 加载进测试引擎的中文字族名。
const String _cjkFont = OhFont.family;

/// setUpAll 中由 `MyApp.getAllTheme()` 算出的深色生产主题（叠加中文字族）。
late ThemeData _theme;
Directory? _tempDir;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 未指定输出目录时整组 skip；不创建目录、不加载字体、不初始化 Hive。
  final bool skipCapture = _rhineRenderDir.isEmpty;

  setUpAll(() async {
    if (skipCapture) return;

    final outDir = Directory(_rhineRenderDir);
    if (!outDir.isAbsolute) {
      throw StateError(
        'flora.rhineRenderDir 必须是绝对路径，收到：$_rhineRenderDir',
      );
    }
    await outDir.create(recursive: true);

    // 先整体拒绝，避免前两张写完后才发现第三张会覆盖历史图。
    for (final name in _outputFileNames) {
      final existing = File(p.join(_rhineRenderDir, name));
      if (existing.existsSync()) {
        throw StateError(
          '拒绝覆盖已有核查图：${existing.path}。'
          '请把 flora.rhineRenderDir 指向一个全新的独立目录。',
        );
      }
    }

    await _loadFonts();

    // 临时 Hive：Pref（字体族/主题色）与 MyApp.getAllTheme() 都依赖它。
    _tempDir = await Directory.systemTemp.createTemp(
      'flora_rhine_update_render_',
    );
    appSupportDirPath = _tempDir!.path;
    await GStorage.init();
    Get.testMode = true;

    final (_, dark) = MyApp.getAllTheme();
    _theme = _withCjkFont(dark);
  });

  tearDownAll(() async {
    if (skipCapture) return;
    await Hive.close();
    final dir = _tempDir;
    if (dir != null && await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  testWidgets('RHINE 1/3 TV 搜索键盘：声母盘（初始态）', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await _pumpSearchKeyboard(tester, controller);

    expect(
      find.byKey(
        const ValueKey<String>('tv-ime-key-pinyin-initial-zero'),
      ),
      findsOneWidget,
      reason: '声母盘必须包含使用真实 key 的「无声母」键',
    );
    expect(
      find.byKey(const ValueKey<String>('tv-ime-key-pinyin-initial-b')),
      findsOneWidget,
    );
    expect(find.text('声母'), findsOneWidget);
    expect(find.textContaining('韵母 · 当前声母'), findsNothing);
    expect(controller.text, isEmpty);
    expect(tester.takeException(), isNull);

    await _capturePng(
      tester,
      const ValueKey<String>(_searchInitialsCaptureId),
      _searchInitialsFileName,
    );
  }, skip: skipCapture);

  testWidgets('RHINE 2/3 TV 搜索键盘：按「无声母」后的韵母盘', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await _pumpSearchKeyboard(
      tester,
      controller,
      captureKey: const ValueKey<String>(_searchZeroFinalsCaptureId),
    );

    final zeroInitial = find.byKey(
      const ValueKey<String>('tv-ime-key-pinyin-initial-zero'),
    );
    expect(zeroInitial, findsOneWidget);
    await tester.ensureVisible(zeroInitial);
    await tester.tap(zeroInitial);
    await tester.pumpAndSettle();

    expect(
      find.byKey(
        const ValueKey<String>('tv-ime-key-pinyin-initial-zero'),
      ),
      findsNothing,
      reason: '进入韵母步后声母网格应整体替换，不再保留声母键',
    );
    expect(
      find.byKey(const ValueKey<String>('tv-ime-key-pinyin-final-a')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('tv-ime-key-pinyin-final-ueng')),
      findsNothing,
      reason: '韵母盘已移除 ueng 键',
    );
    expect(find.text('ueng'), findsNothing);
    expect(
      find.textContaining('韵母 · 当前声母：无声母'),
      findsOneWidget,
    );
    expect(find.text('…无声母'), findsOneWidget);
    expect(controller.text, isEmpty, reason: '「无声母」本身不写入占位文本');
    expect(tester.takeException(), isNull);

    await _capturePng(
      tester,
      const ValueKey<String>(_searchZeroFinalsCaptureId),
      _searchZeroFinalsFileName,
    );
  }, skip: skipCapture);

  testWidgets('RHINE 3/3 TV 播放器：全屏暂停三角和底栏（假媒体、无 mpv）', (
    tester,
  ) async {
    final controller = _ProbePlayerController();
    final controlsKey = GlobalKey<TvPlayerControlsState>();

    await _pumpPlayer(tester, controller, controlsKey);

    expect(find.byType(TvPlayerControls), findsOneWidget);
    expect(find.text('视频画面占位'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('tv-controls-danmaku')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // 夹具使用真实挂载时的已加载暂停状态自动显示控件。
    expect(controlsKey.currentState, isNotNull);
    await tester.pump(const Duration(milliseconds: 250));

    expect(controller.playerStatus, PlayerStatus.paused);
    expect(controller.isFullScreen.value, isTrue);
    expect(controller.controlsLock.value, isFalse);

    final opacity = tester.widget<AnimatedOpacity>(
      find.byKey(const ValueKey<String>('tv-player-controls-opacity')),
    );
    expect(opacity.opacity, 1.0, reason: '全屏暂停后控制层必须完全显现');
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tvPlayerControlsCenter',
    );

    // 全屏暂停时中心为继续播放三角，选集、清晰度和弹幕设置都在底栏。
    Finder button(String id) => find.byKey(ValueKey<String>('tv-controls-$id'));
    for (final id in ['danmaku', 'center', 'episodes', 'quality']) {
      expect(button(id), findsOneWidget, reason: '缺少 TV 播放器控制键：$id');
    }
    for (final id in ['backward', 'forward', 'fullscreen']) {
      expect(button(id), findsNothing, reason: '全屏覆层不显示该控制键：$id');
    }
    for (final label in ['弹幕设置', '选集', '清晰度']) {
      expect(find.text(label), findsOneWidget);
    }
    for (final label in ['暂停', '后退10秒', '前进10秒', '退出全屏']) {
      expect(find.text(label), findsNothing);
    }

    final center = tester.getRect(button('center'));
    final episodes = tester.getRect(button('episodes'));
    final quality = tester.getRect(button('quality'));
    final danmaku = tester.getRect(button('danmaku'));
    final triangle = find.descendant(
      of: button('center'),
      matching: find.byIcon(Icons.play_arrow_rounded),
    );
    expect(triangle, findsOneWidget);
    expect(
      find.descendant(of: button('center'), matching: find.byType(Text)),
      findsNothing,
    );
    expect(tester.getCenter(triangle), center.center);
    expect(center.bottom, lessThan(episodes.top));
    expect(episodes.center.dy, closeTo(quality.center.dy, 0.5));
    expect(episodes.center.dy, closeTo(danmaku.center.dy, 0.5));
    expect(episodes.right, lessThan(quality.left));
    expect(quality.right, lessThan(danmaku.left));
    expect(
      find.descendant(of: button('bottom-hud'), matching: button('danmaku')),
      findsOneWidget,
    );

    await _capturePng(
      tester,
      const ValueKey<String>(_playerCaptureId),
      _playerFileName,
    );

    // 控制层带 4 秒隐藏/500ms 刷新定时器；测试结束前必须卸载页面。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }, skip: skipCapture);
}

// ── 夹具页面 ────────────────────────────────────────────────────────

Future<void> _pumpSearchKeyboard(
  WidgetTester tester,
  TextEditingController controller, {
  Key captureKey = const ValueKey<String>(_searchInitialsCaptureId),
}) async {
  await _pumpCaptureApp(
    tester,
    controller,
    ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: TvSearchKeyboard(controller: controller),
    ),
    pageKey: _searchCapturePageKey,
    captureKey: captureKey,
  );
}

const Key _searchCapturePageKey = ValueKey<String>(
  'flora-rhine-search-capture-page',
);

/// 用生产组件铺满 1920×1080 逻辑视口；外面只加页面底色和居中的真实宽度限制。
Future<void> _pumpCaptureApp(
  WidgetTester tester,
  TextEditingController controller,
  Widget keyboard, {
  required Key pageKey,
  required Key captureKey,
}) async {
  tester.view.physicalSize = const Size(
    _logicalWidth * _renderDpr,
    _logicalHeight * _renderDpr,
  );
  tester.view.devicePixelRatio = _renderDpr.toDouble();
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    RepaintBoundary(
      key: captureKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme,
        darkTheme: _theme,
        themeMode: ThemeMode.dark,
        home: _KeyboardFixturePage(
          key: pageKey,
          controller: controller,
          keyboard: keyboard,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _KeyboardFixturePage extends StatelessWidget {
  const _KeyboardFixturePage({
    super.key,
    required this.controller,
    required this.keyboard,
  });

  final TextEditingController controller;
  final Widget keyboard;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SizedBox(width: double.infinity, child: keyboard),
        ),
      ),
    );
  }
}

Future<void> _pumpPlayer(
  WidgetTester tester,
  _ProbePlayerController controller,
  GlobalKey<TvPlayerControlsState> controlsKey,
) async {
  tester.view.physicalSize = const Size(
    _logicalWidth * _renderDpr,
    _logicalHeight * _renderDpr,
  );
  tester.view.devicePixelRatio = _renderDpr.toDouble();
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey<String>(_playerCaptureId),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme,
        darkTheme: _theme,
        themeMode: ThemeMode.dark,
        home: Scaffold(
          body: Focus(
            autofocus: true,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                const _VideoPlaceholder(),
                TvPlayerControls(
                  key: controlsKey,
                  controller: controller,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// 纯平面占位，不使用任何外部图片或项目截图；标签明确说明不是实际视频。
class _VideoPlaceholder extends StatelessWidget {
  const _VideoPlaceholder();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: const Color(0xFF07090D),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // 细十字参考线只帮助确认覆盖层边界，不模拟真实画面内容。
          Center(
            child: Container(
              width: 1,
              height: double.infinity,
              color: scheme.onSurface.withValues(alpha: 0.05),
            ),
          ),
          Center(
            child: Container(
              width: double.infinity,
              height: 1,
              color: scheme.onSurface.withValues(alpha: 0.05),
            ),
          ),
          Align(
            alignment: const Alignment(0, -0.3),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: FloraTokens.sp5,
                vertical: FloraTokens.sp4,
              ),
              decoration: BoxDecoration(
                color: const Color(0xCC0D1118),
                border: Border.all(
                  color: scheme.onSurface.withValues(alpha: 0.18),
                  width: FloraTokens.hairline,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '视频画面占位',
                    style: TextStyle(
                      fontFamily: _cjkFont,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: FloraTokens.sp2),
                  Text(
                    '测试用静态平面占位 · 非真实视频画面',
                    style: TextStyle(
                      fontFamily: _cjkFont,
                      fontSize: FloraTokens.fontContentSmall,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── 最小 PlPlayerController 假探针 ──────────────────────────────────

/// 只实现 `TvPlayerControls` 实际读取的字段；不创建媒体、不启动 mpv、不联网。
/// 形状与真实 `PlPlayerController` 一致，但状态固定为全屏暂停、控件未锁定，
/// 显示居中的继续播放三角和三个底栏动作。
class _ProbePlayerController extends Fake implements PlPlayerController {
  @override
  PlayerStatus playerStatus = PlayerStatus.paused;

  @override
  final RxBool isFullScreen = true.obs;

  @override
  final RxBool controlsLock = false.obs;

  @override
  bool get isExitingFullScreenOnBack => false;

  @override
  final Rx<DataStatus> dataStatus = Rx<DataStatus>(DataStatus.loaded);

  @override
  bool isLive = false;

  @override
  void addStatusLister(ValueChanged<PlayerStatus> listener) {}

  @override
  void removeStatusLister(ValueChanged<PlayerStatus> listener) {}
}

// ── 主题、字体、渲染与落盘 ──────────────────────────────────────────

ThemeData _withCjkFont(ThemeData base) => base.copyWith(
  textTheme: base.textTheme.apply(fontFamily: _cjkFont),
  primaryTextTheme: base.primaryTextTheme.apply(fontFamily: _cjkFont),
);

Future<void> _loadFonts() async {
  final regular = await _bundledFont(OhFont.assetRegular);
  final bold = await _bundledFont(OhFont.assetBold);

  await (FontLoader(_cjkFont)
        ..addFont(Future.value(regular))
        ..addFont(Future.value(bold)))
      .load();
  await (FontLoader('Roboto')..addFont(Future.value(regular))).load();

  final icons = _findMaterialIcons();
  final iconBytes = await icons.readAsBytes();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(Future.value(ByteData.sublistView(iconBytes)))).load();
}

Future<ByteData> _bundledFont(String asset) async {
  try {
    return await rootBundle.load(asset);
  } catch (_) {
    final file = File(asset);
    if (!file.existsSync()) rethrow;
    return ByteData.sublistView(await file.readAsBytes());
  }
}

File _findMaterialIcons() {
  const relative =
      'bin/cache/artifacts/material_fonts/materialicons-regular.otf';
  final roots = <String>[];
  final envRoot = Platform.environment['FLUTTER_ROOT']?.trim();
  if (envRoot != null && envRoot.isNotEmpty) roots.add(envRoot);

  Directory? dir = File(Platform.resolvedExecutable).parent;
  while (dir != null) {
    roots.add(dir.path);
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }

  for (final root in roots) {
    final candidate = File(p.join(root, relative));
    if (candidate.existsSync()) return candidate;
  }

  throw StateError(
    '找不到 MaterialIcons（icons 会画成方块）。'
    '请设置 FLUTTER_ROOT；已尝试：$roots',
  );
}

/// 截取指定 RepaintBoundary 的 PNG。先校验逻辑边界与像素尺寸，再写入；
/// 任何已有同名文件都会在写入前被拒绝。
Future<void> _capturePng(
  WidgetTester tester,
  Key captureKey,
  String name,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(captureKey),
  );
  final logicalBounds = boundary.localToGlobal(Offset.zero) & boundary.size;
  expect(
    logicalBounds,
    const Rect.fromLTWH(0, 0, _logicalWidth, _logicalHeight),
    reason: '截图边界必须从 (0,0) 覆盖完整 1920×1080 逻辑视口',
  );

  final file = File(p.join(_rhineRenderDir, name));
  if (file.existsSync()) {
    fail(
      '拒绝覆盖已有核查图：${file.path}。'
      '请把 flora.rhineRenderDir 指向一个全新的独立目录。',
    );
  }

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

      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      expect(bytes, isNotNull, reason: 'PNG 编码失败');
      final pngBytes = bytes!.buffer.asUint8List();

      final written = await file.writeAsBytes(pngBytes, flush: true);
      expect(written.existsSync(), isTrue);
      expect(written.lengthSync(), pngBytes.length);

      debugPrint(
        'FLORA_RHINE_RENDER name=$name '
        'boundary=${logicalBounds.left.toInt()},${logicalBounds.top.toInt()} '
        '${logicalBounds.width.toInt()}x${logicalBounds.height.toInt()} '
        'pixels=${image.width}x${image.height} bytes=${pngBytes.length}',
      );
    } finally {
      image.dispose();
    }
  });
}
