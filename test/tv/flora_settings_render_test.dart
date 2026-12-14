// 用生产页面渲染 TV 设置、外观、播放、高级设置、应用主题和两种配对状态。
//
// 跑法（在 `work/FloraNoPiliPlus-main` 下，由外部 runner 带绝对目录）：
//   flutter test test/tv/flora_settings_render_test.dart \
//     --dart-define=flora.renderDir=E:/some/abs/dir
//
// 默认按 16K 出图：逻辑布局仍为 1920×1080，捕获像素比 8（15360×8640）。
// 需要控制测试内存时可覆盖像素比：
//   --dart-define=flora.renderDpr=2
// 4K 历史证据只读：本文件只往 `flora.renderDir` 里写，不修改旧 PNG。
//
// 没传 `flora.renderDir` 时整组 skip（默认的 CI 跑法不会产出图片）。
//
// 这组图只做「页面内容」：设置首页与三个子页都从生产 `/setting` 路由进入
// （外观 / 播放是 SettingPage 内部的 `Get.to`，手机配对走 `/pairing`），
// 应用主题仍是独立的 `/colorSetting` 路由。它们都不带主壳的一级 rail /
// 二级浏览栏，也没有屏幕返回键，那部分由壳层截图负责。
// 返回实际靠遥控器 Back / Esc / 鼠标侧键，不在这一层画。
//
// 配对页使用离线替身。分别捕获入口态和主动打开二维码后的状态。
//
// 和真机不一样、必须在这里补齐的三件事：
//   1. Hive：`MyApp.getAllTheme()` 读 `Pref.customColor` / `Pref.schemeVariant`，
//      而 Pref 读 `GStorage.setting`。所以先 `GStorage.init()`（临时目录，
//      结束删掉），否则 `Pref` 会炸。主题本身不依赖其它初始化。
//   2. 字体：flutter_tester 没有系统字体，中文和图标都会画成方块。
//      这里加载随包分发的 HarmonyOS Sans SC（Regular 400 + Bold 700，
//      见 lib/utils/oh_font.dart）和 `$FLUTTER_ROOT` 下的 MaterialIcons。
//   3. 本地 ThemeData 配合：生产主题 `fontFamily` 取
//      `FontUtils.effectiveFontFamily`（电视形态就是 HarmonyOS Sans SC），
//      测试引擎里再把同一个族注册一遍，并给 textTheme 叠一层同族 ——
//      色板/尺寸/焦点色全部仍来自 `MyApp.getAllTheme()`，只换字形。
//
// 主题取自 `MyApp.getAllTheme()`。用新建偏好的实际默认模式渲染。

import 'dart:io';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/tv/tv_sub_page_shell.dart';
import 'package:PiliPlus/main.dart';
import 'package:PiliPlus/pages/setting/pages/color_select.dart';
import 'package:PiliPlus/pages/setting/pages/pairing.dart';
import 'package:PiliPlus/pages/setting/view.dart';
import 'package:PiliPlus/services/pairing/tv_pairing_server.dart';
import 'package:PiliPlus/utils/oh_font.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pretty_qr_code/pretty_qr_code.dart';

/// 由 runner 传入的绝对输出目录；为空表示这次不截图。
const String _renderDir = String.fromEnvironment('flora.renderDir');

const double _logicalWidth = 1920;
const double _logicalHeight = 1080;

/// 捕获像素比：默认 8 即 16K（15360×8640）；可用
/// `--dart-define=flora.renderDpr=...` 降低到更小的输出以节省测试内存。
const int _renderDpr = int.fromEnvironment('flora.renderDpr', defaultValue: 8);

const Key _settingsCaptureKey = ValueKey('flora-settings-capture');
const Key _advancedCaptureKey = ValueKey('flora-advanced-settings-capture');
const Key _appearanceCaptureKey = ValueKey(
  'flora-settings-appearance-capture',
);
const Key _playbackCaptureKey = ValueKey('flora-settings-playback-capture');
const Key _pairingCaptureKey = ValueKey('flora-settings-pairing-capture');
const Key _colorCaptureKey = ValueKey('flora-color-capture');

/// 生产亮色和深色主题（叠加测试用中文字族）。
late ThemeData _lightTheme;
late ThemeData _darkTheme;

/// 加载进测试引擎的中文字族名（同时兼任 Roboto 兜底）。
const String _cjkFont = OhFont.family;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 为空时整组 skip（`testWidgets` 的 skip 只收 bool，理由放在用例名下）。
  final bool skipCapture = _renderDir.isEmpty;

  late Directory tempDir;

  setUpAll(() async {
    if (skipCapture) return;

    if (_renderDpr <= 0) {
      throw StateError('flora.renderDpr 必须是正整数，收到：$_renderDpr');
    }

    final outDir = Directory(_renderDir);
    if (!outDir.isAbsolute) {
      throw StateError('flora.renderDir 必须是绝对路径，收到：$_renderDir');
    }
    await outDir.create(recursive: true);

    await _loadFonts();

    // 临时 Hive：Pref / MyApp.getAllTheme() 都靠它活着。
    tempDir = await Directory.systemTemp.createTemp('flora_settings_render_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    Get.testMode = true;

    expect(Pref.themeMode, ThemeMode.dark);
    expect(Pref.customColor, 0);
    final (light, dark) = MyApp.getAllTheme();
    _lightTheme = _withCjkFont(light);
    _darkTheme = _withCjkFont(dark);
  });

  tearDownAll(() async {
    if (skipCapture) return;
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  testWidgets('03 设置首页（生产 /setting 路由）', (tester) async {
    await _pumpRoutedSettings(tester, _settingsCaptureKey);

    expect(find.text('设置'), findsOneWidget);
    expect(find.text('常用'), findsOneWidget);
    expect(find.text('账号与配对'), findsOneWidget);
    expect(find.text('高级设置'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('播放'), findsOneWidget);
    expect(find.text('手机配对'), findsOneWidget);
    expect(find.text('搜索设置'), findsNothing);
    expect(find.text('隐私设置'), findsNothing);
    // 新首页只保留分类入口；旧首页直接铺开的明细已移到各子页
    expect(find.text('APPEARANCE'), findsNothing);
    expect(find.text('应用主题'), findsNothing);
    expect(find.text('默认清晰度'), findsNothing);
    final scheme = Theme.of(tester.element(find.text('设置'))).colorScheme;
    expect(scheme, _darkTheme.colorScheme);
    // 独立路由页自带标题，不用 AppBar；TV 也不画屏幕返回键
    expect(find.byType(TvSubPageShell), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byTooltip('返回'), findsNothing);
    expect(tester.takeException(), isNull);

    await _capturePng(tester, _settingsCaptureKey, '03_settings.png');
  }, skip: skipCapture);

  testWidgets('03a 外观子页（生产 /setting → 外观）', (tester) async {
    await _pumpRoutedSettings(tester, _appearanceCaptureKey);
    await _openSettingEntry(tester, '外观');

    expect(find.byType(TvSubPageShell), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('APPEARANCE'), findsOneWidget);
    expect(find.text('应用主题'), findsOneWidget);
    expect(find.text('主页列数（电视端）'), findsOneWidget);
    expect(find.text('界面缩放'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byTooltip('返回'), findsNothing);
    expect(tester.takeException(), isNull);

    await _capturePng(
      tester,
      _appearanceCaptureKey,
      '03_settings_appearance.png',
    );
  }, skip: skipCapture);

  testWidgets('03b 播放子页（生产 /setting → 播放）', (tester) async {
    await _pumpRoutedSettings(tester, _playbackCaptureKey);
    await _openSettingEntry(tester, '播放');

    expect(find.byType(TvSubPageShell), findsOneWidget);
    expect(find.text('播放'), findsOneWidget);
    expect(find.text('PLAYBACK'), findsOneWidget);
    expect(find.text('默认清晰度'), findsOneWidget);
    expect(find.text('硬解优先'), findsOneWidget);
    expect(find.text('自动连播'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byTooltip('返回'), findsNothing);
    expect(tester.takeException(), isNull);

    await _capturePng(
      tester,
      _playbackCaptureKey,
      '03_settings_playback.png',
    );
  }, skip: skipCapture);

  testWidgets('03d 高级设置分组（生产 /setting → 高级设置）', (tester) async {
    await _pumpRoutedSettings(tester, _advancedCaptureKey);
    await _openSettingEntry(tester, '高级设置');
    expect(find.text('播放与声音'), findsOneWidget);
    expect(find.text('内容与过滤'), findsOneWidget);
    expect(find.text('界面与网络'), findsOneWidget);
    expect(find.text('WebDAV 设置'), findsNothing);
    expect(find.text('搜索设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capturePng(tester, _advancedCaptureKey, '03_settings_advanced.png');
  }, skip: skipCapture);

  testWidgets('03c 手机配对与仅扫码状态', (tester) async {
    final fake = _RenderPairingServer();
    await _pumpRoutedSettings(tester, _pairingCaptureKey, pairingServer: fake);
    await _openSettingEntry(tester, '手机配对');

    expect(find.byType(TvSubPageShell), findsOneWidget);
    expect(find.text('手机配对'), findsOneWidget);
    expect(find.text('PAIR DEVICE'), findsOneWidget);
    expect(find.text('显示二维码'), findsOneWidget);
    expect(find.byType(PrettyQrView), findsNothing);
    expect(find.text('配对状态'), findsOneWidget);
    expect(find.text('未配对'), findsWidgets);
    expect(find.text('PAIRING'), findsOneWidget);
    expect(find.text('配对后请在手机 App 上操作。'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byTooltip('返回'), findsNothing);
    expect(fake.startCalls, 0, reason: '进入配对页时还未点击显示二维码');
    expect(tester.takeException(), isNull);

    await _capturePng(
      tester,
      _pairingCaptureKey,
      '03_settings_pairing.png',
    );
  }, skip: skipCapture);

  testWidgets('03e 手机配对仅显示二维码与有效期', (tester) async {
    final fake = _RenderPairingServer();
    await _pumpProductionPage(
      tester,
      PairingPage(server: fake),
      _pairingCaptureKey,
    );
    expect(fake.startCalls, 0);
    await _openSettingEntry(tester, '显示二维码');
    expect(fake.startCalls, 1);
    expect(find.text('刷新二维码'), findsOneWidget);
    expect(find.byType(PrettyQrView), findsOneWidget);
    expect(find.textContaining('二维码有效期'), findsOneWidget);
    expect(find.textContaining('000123'), findsNothing);
    expect(tester.takeException(), isNull);
    await _capturePng(tester, _pairingCaptureKey, '03_settings_pairing_qr.png');
  }, skip: skipCapture);

  testWidgets('04 应用主题页（生产 ColorSelectPage 独立路由）', (tester) async {
    await _pumpProductionPage(
      tester,
      const ColorSelectPage(),
      _colorCaptureKey,
    );

    expect(find.text('应用主题'), findsOneWidget);
    expect(find.text('莫奈配色'), findsOneWidget);
    expect(find.text('系统动态取色已关闭'), findsOneWidget);
    expect(find.text('品牌粉'), findsOneWidget);
    expect(find.text('深色'), findsOneWidget);
    expect(find.text('调色板风格'), findsNothing);
    expect(find.text('THEME'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byTooltip('返回'), findsNothing);
    expect(tester.takeException(), isNull);

    await _capturePng(tester, _colorCaptureKey, '04_color.png');
  }, skip: skipCapture);
}

// ── 主题 ────────────────────────────────────────────────────────────

/// 生产色板不动，只把字形换成随包分发的 HarmonyOS Sans SC。
///
/// `ThemeData.copyWith` 没有 fontFamily 参数，所以直接给两级 textTheme
/// 叠字体；颜色、尺寸、焦点样式仍是 `MyApp.getAllTheme()` 的产物。
ThemeData _withCjkFont(ThemeData base) => base.copyWith(
  textTheme: base.textTheme.apply(fontFamily: _cjkFont),
  primaryTextTheme: base.primaryTextTheme.apply(fontFamily: _cjkFont),
);

// ── 字体 ────────────────────────────────────────────────────────────

Future<void> _loadFonts() async {
  final regular = await _bundledFont(OhFont.assetRegular);
  final bold = await _bundledFont(OhFont.assetBold);

  // HarmonyOS Sans SC：主题显式指定的族（Regular 400 + Bold 700 两张静态字重）；
  // Roboto：Material Typography 的默认族，防止某些 Text 没走主题字体。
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

/// MaterialIcons 的常规位置是 `<flutter-root>/bin/cache/artifacts/material_fonts/`。
///
/// 优先 `FLUTTER_ROOT`；拿不到时从 `flutter_tester` 的可执行路径往上找
/// （它在 `<root>/bin/cache/artifacts/engine/<platform>/`），这样 runner
/// 忘了导环境变量也能跑。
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
    '请把 FLUTTER_ROOT 指向 Flutter SDK；已尝试：$roots',
  );
}

// ── 渲染与落盘 ──────────────────────────────────────────────────────

Future<void> _pumpProductionPage(
  WidgetTester tester,
  Widget page,
  Key captureKey,
) {
  return _pumpProductionApp(
    tester,
    captureKey,
    _productionApp(home: Scaffold(body: page)),
  );
}

/// 从生产 `/setting` 路由进入，并把 `/pairing` 路由替换成注入 fake 的页面。
///
/// 外观 / 播放没有命名路由，由 SettingPage 自己 `Get.to` 推入；这样截到的
/// 是生产页面和真实导航结果，不是测试里另拼的壳。
Future<void> _pumpRoutedSettings(
  WidgetTester tester,
  Key captureKey, {
  TvPairingServer? pairingServer,
}) async {
  final server = pairingServer ?? _RenderPairingServer();
  await _pumpProductionApp(
    tester,
    captureKey,
    _productionApp(
      initialRoute: '/setting',
      getPages: [
        GetPage(
          name: '/',
          page: () => const Scaffold(body: Center(child: Text('launcher'))),
        ),
        GetPage(name: '/setting', page: () => const SettingPage()),
        GetPage(
          name: '/pairing',
          page: () => PairingPage(server: server),
        ),
        GetPage(name: '/colorSetting', page: () => const ColorSelectPage()),
      ],
    ),
  );
}

/// 走生产页面里同一个入口行（点击与 DPAD OK 走同一个 InkWell onTap）。
Future<void> _openSettingEntry(WidgetTester tester, String title) async {
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

GetMaterialApp _productionApp({
  Widget? home,
  String? initialRoute,
  List<GetPage<dynamic>>? getPages,
}) {
  return GetMaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _lightTheme,
    darkTheme: _darkTheme,
    themeMode: Pref.themeMode,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
    locale: const Locale('zh', 'CN'),
    fallbackLocale: const Locale('zh', 'CN'),
    home: home,
    initialRoute: initialRoute,
    getPages: getPages,
  );
}

Future<void> _pumpProductionApp(
  WidgetTester tester,
  Key captureKey,
  Widget app,
) async {
  // 逻辑尺寸固定 1920×1080；物理像素由 _renderDpr 放大（默认 16K）。
  tester.view.physicalSize = const Size(
    _logicalWidth * _renderDpr,
    _logicalHeight * _renderDpr,
  );
  tester.view.devicePixelRatio = _renderDpr.toDouble();
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    // RepaintBoundary 包住整个 App：截图含 Scaffold 底色，逻辑尺寸 1920x1080。
    RepaintBoundary(key: captureKey, child: app),
  );
  await tester.pumpAndSettle();
}

/// `toImage` 与 `dart:io` 都是真实异步，必须放在 `tester.runAsync` 里，
/// 否则 fake async 时钟不会推进，测试会挂死。
Future<void> _capturePng(
  WidgetTester tester,
  Key captureKey,
  String name,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(captureKey),
  );
  expect(
    boundary.size,
    const Size(_logicalWidth, _logicalHeight),
    reason: 'RepaintBoundary 的逻辑尺寸必须是 1920x1080',
  );

  final file = File(p.join(_renderDir, name));
  final expectedWidth = (_logicalWidth * _renderDpr).round();
  final expectedHeight = (_logicalHeight * _renderDpr).round();

  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: _renderDpr.toDouble(),
    );
    try {
      expect(
        image.width,
        expectedWidth,
        reason: '实际像素宽必须是 $expectedWidth（1920×$_renderDpr）',
      );
      expect(
        image.height,
        expectedHeight,
        reason: '实际像素高必须是 $expectedHeight（1080×$_renderDpr）',
      );

      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      expect(bytes, isNotNull, reason: 'PNG 编码失败');

      await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(0));
    } finally {
      image.dispose();
    }
  });

  // 截图之外的副作用检查：真实文件确实落在传入目录里。
  expect(file.path, p.join(_renderDir, name));
}

/// 截图用的配对服务替身：不监听端口、不读取网卡、不联网。
///
/// 使用文档保留地址及测试值演示二维码。
class _RenderPairingServer implements TvPairingServer {
  int startCalls = 0;
  bool _running = false;
  DateTime _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  bool get running => _running;

  @override
  int get port => 8765;

  @override
  String get code => _running ? '000123' : '';

  @override
  DateTime get codeExpiresAt => _expiresAt;

  @override
  String? get token => null;

  @override
  bool get paired => false;

  @override
  String get tvName => 'Flora TV';

  @override
  Future<String> start() async {
    startCalls++;
    _running = true;
    regenerateCode();
    return localIp();
  }

  @override
  void regenerateCode() {
    _expiresAt = DateTime.now().add(const Duration(minutes: 2));
  }

  @override
  Future<void> stop() async {
    _running = false;
  }

  @override
  Future<void> unpair() async {}

  @override
  Future<String> localIp() async => '192.0.2.1';
}
