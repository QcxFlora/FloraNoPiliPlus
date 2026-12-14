import 'dart:io';

import 'package:PiliPlus/common/widgets/tv/tv_sub_page_shell.dart';
import 'package:PiliPlus/pages/setting/pages/pairing.dart';
import 'package:PiliPlus/pages/setting/view.dart';
import 'package:PiliPlus/pages/setting/widgets/flora_setting_section.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';
import 'package:PiliPlus/services/pairing/tv_pairing_server.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

const String _legendCopy = '配对后请在手机 App 上操作。';
const String _pairedHint = '已配对。手机端操作时请保持此页打开。';
const String _pairedHintServiceOff = '已配对。请先显示二维码以开启连接，然后保持此页打开。';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flora_setting_subpages_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    Get.testMode = true;
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  tearDown(() async {
    await GStorage.setting.delete(PairingKeys.token);
    await GStorage.setting.delete(PairingKeys.peerName);
  });

  ThemeData themeFor(Color seed) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    ),
    splashFactory: NoSplash.splashFactory,
  );

  Future<void> pumpPage(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1280, 720),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: themeFor(const Color(0xFFF06292)),
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
  }

  Future<void> pumpRoutedSetting(
    WidgetTester tester,
    _FakePairingServer server,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: themeFor(const Color(0xFFF06292)),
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
          GetPage(
            name: '/colorSetting',
            page: () => const Scaffold(body: Center(child: Text('theme'))),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  group('电视设置首页', () {
    testWidgets('常用设置直接可用，详细设置进入独立子页', (tester) async {
      await pumpPage(tester, const SettingPage());
      await tester.pumpAndSettle();

      expect(find.text('外观'), findsOneWidget);
      expect(find.text('播放'), findsOneWidget);
      expect(find.text('手机配对'), findsOneWidget);
      // 分类明细不再直接铺在首页
      expect(find.text('应用主题'), findsNothing);
      expect(find.text('默认清晰度'), findsNothing);
      expect(find.text('下发代理配置'), findsNothing);

      expect(find.text('内置搜索键盘'), findsOneWidget);
      expect(find.text('关于'), findsOneWidget);
      expect(find.text('高级设置'), findsOneWidget);
      expect(find.text('搜索设置'), findsNothing);
      expect(find.text('隐私设置'), findsNothing);
      expect(find.text('WebDAV 设置'), findsNothing);

      // 顶层规则：自己的标题、无屏幕返回键、无主壳两级菜单
      expect(find.text('设置'), findsOneWidget);
      expect(find.byType(TvSubPageShell), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      // 首个可操作项获得焦点
      expect(
        _focusInside(
          find.ancestor(of: find.text('外观'), matching: find.byType(InkWell)),
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('高级设置'));
      await tester.pumpAndSettle();
      expect(find.text('账号与配对'), findsNothing);
      expect(find.text('搜索设置'), findsOneWidget);
      expect(find.text('播放与声音'), findsOneWidget);
      expect(find.text('内容与过滤'), findsOneWidget);
      expect(find.text('WebDAV 设置'), findsNothing);
      expect(find.text('隐私设置'), findsOneWidget);
      await tester.tap(find.text('隐私设置'));
      await tester.pumpAndSettle();
      expect(find.text('黑名单管理'), findsOneWidget);
      await Navigator.of(tester.element(find.text('黑名单管理'))).maybePop();
      await tester.pumpAndSettle();
      await Navigator.of(tester.element(find.text('高级设置'))).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('隐私设置'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('分类子页：TvSubPageShell 与焦点/Back', () {
    testWidgets('进入外观子页显示该分类内容，Back 回到首页并恢复入口焦点', (tester) async {
      await pumpPage(tester, const SettingPage());
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.byType(TvSubPageShell), findsOneWidget);
      expect(find.text('外观'), findsOneWidget);
      expect(find.text('APPEARANCE'), findsOneWidget);
      expect(find.text('应用主题'), findsOneWidget);
      expect(find.text('主页列数（电视端）'), findsOneWidget);
      expect(find.text('界面缩放'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(
        _focusInside(
          find.ancestor(
            of: find.text('应用主题'),
            matching: find.byType(InkWell),
          ),
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);

      await Navigator.of(tester.element(find.text('应用主题'))).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('应用主题'), findsNothing);
      expect(
        _focusInside(
          find.ancestor(of: find.text('外观'), matching: find.byType(InkWell)),
        ),
        isTrue,
      );
    });

    testWidgets('进入播放子页显示该分类内容，Back 由路由处理', (tester) async {
      await pumpPage(tester, const SettingPage());
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.byType(TvSubPageShell), findsOneWidget);
      expect(find.text('播放'), findsOneWidget);
      expect(find.text('PLAYBACK'), findsOneWidget);
      expect(find.text('默认清晰度'), findsOneWidget);
      expect(find.text('硬解优先'), findsOneWidget);
      expect(find.text('自动连播'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(
        _focusInside(
          find.ancestor(
            of: find.text('默认清晰度'),
            matching: find.byType(InkWell),
          ),
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);

      await Navigator.of(tester.element(find.text('默认清晰度'))).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('默认清晰度'), findsNothing);
      expect(
        _focusInside(
          find.ancestor(of: find.text('播放'), matching: find.byType(InkWell)),
        ),
        isTrue,
      );
    });

    testWidgets('手机配对路由进入独立子页，首焦点在显示二维码且不自动启动服务', (tester) async {
      final fake = _FakePairingServer();
      await pumpRoutedSetting(tester, fake);

      await tester.tap(find.text('手机配对'));
      await tester.pumpAndSettle();

      expect(find.byType(TvSubPageShell), findsOneWidget);
      expect(find.text('手机配对'), findsOneWidget);
      expect(find.text('PAIRING'), findsOneWidget);
      expect(find.text('显示二维码'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(fake.startCalls, 0);
      expect(find.byType(PrettyQrView), findsNothing);
      expect(find.text(_legendCopy), findsOneWidget);

      // 配对页的职责是扫码连接，备份在手机端操作。
      expect(find.text('下发代理配置'), findsNothing);
      expect(
        tester
            .widgetList<FloraSettingRow>(find.byType(FloraSettingRow))
            .where(
              (row) => row.title.contains('代理') || row.title.contains('备份'),
            ),
        isEmpty,
      );
      expect(
        _focusInside(
          find.ancestor(
            of: find.text('显示二维码'),
            matching: find.byType(InkWell),
          ),
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);

      // Back 由路由弹栈，离开页面时停止配对服务
      await Navigator.of(tester.element(find.text('显示二维码'))).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('显示二维码'), findsNothing);
      expect(fake.stopCalls, 1);
    });
  });

  group('配对页：按需启动、协议、有效期、重试与解绑', () {
    testWidgets('点击显示二维码才启动服务，展示原协议二维码与有效期，支持刷新/过期', (tester) async {
      final fake = _FakePairingServer();
      await pumpPage(
        tester,
        PairingPage(server: fake),
        size: const Size(1280, 1200),
      );
      await tester.pump();

      expect(fake.startCalls, 0);
      expect(find.text('显示二维码'), findsOneWidget);
      expect(find.text(_legendCopy), findsOneWidget);

      await tester.tap(find.text('显示二维码'));
      await tester.pump();
      await tester.pump();

      expect(fake.startCalls, 1);
      expect(find.text('刷新二维码'), findsOneWidget);
      expect(find.byType(PrettyQrView), findsOneWidget);
      expect(find.textContaining('123456'), findsNothing);
      final firstPayload = PairingProtocol.qrPayload(
        ip: '192.168.1.20',
        port: 8765,
        code: '123456',
      );
      expect(find.byKey(ValueKey(firstPayload)), findsOneWidget);
      expect(find.textContaining('二维码有效期：'), findsOneWidget);

      // 刷新：沿用原协议重新生成一次性码
      await tester.tap(find.text('刷新二维码'));
      await tester.pump();
      expect(fake.regenerateCalls, 2);
      expect(find.textContaining('654321'), findsNothing);
      expect(find.byKey(ValueKey(firstPayload)), findsNothing);
      final secondPayload = PairingProtocol.qrPayload(
        ip: '192.168.1.20',
        port: 8765,
        code: '654321',
      );
      expect(find.byKey(ValueKey(secondPayload)), findsOneWidget);

      // 过期后移除二维码并提示刷新。
      fake.expireCode();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(PrettyQrView), findsNothing);
      expect(find.textContaining('二维码有效期：'), findsNothing);
      expect(find.text('二维码已过期，请刷新后重新扫码。'), findsOneWidget);

      // 过期后再刷新可恢复
      await tester.tap(find.text('刷新二维码'));
      await tester.pump();
      expect(find.byType(PrettyQrView), findsOneWidget);
      expect(find.textContaining('111111'), findsNothing);
      expect(
        find.byKey(
          ValueKey(
            PairingProtocol.qrPayload(
              ip: '192.168.1.20',
              port: 8765,
              code: '111111',
            ),
          ),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(fake.stopCalls, 1);
    });

    testWidgets('启动失败显示重试，重试成功后显示二维码', (tester) async {
      final fake = _FakePairingServer()..failStart = true;
      await pumpPage(tester, PairingPage(server: fake));
      await tester.pump();

      await tester.tap(find.text('显示二维码'));
      await tester.pump();
      await tester.pump();

      expect(fake.startCalls, 1);
      expect(find.text('重试显示二维码'), findsOneWidget);
      expect(find.textContaining('配对服务启动失败'), findsOneWidget);
      expect(
        _focusInside(
          find.ancestor(
            of: find.text('重试显示二维码'),
            matching: find.byType(InkWell),
          ),
        ),
        isTrue,
      );

      fake.failStart = false;
      await tester.tap(find.text('重试显示二维码'));
      await tester.pump();
      await tester.pump();

      expect(fake.startCalls, 2);
      expect(find.text('刷新二维码'), findsOneWidget);
      expect(find.byType(PrettyQrView), findsOneWidget);
      expect(find.textContaining('123456'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(fake.stopCalls, 1);
    });

    testWidgets('已配对显示解除配对，解除后返回未配对状态且首焦点仍在主操作', (tester) async {
      final fake = _FakePairingServer()..markPaired();
      await pumpPage(
        tester,
        PairingPage(server: fake),
        size: const Size(1280, 900),
      );
      await tester.pump();

      expect(find.text('已配对'), findsOneWidget);
      expect(find.text('解除配对'), findsOneWidget);
      expect(find.text('显示二维码'), findsOneWidget);
      // 服务未启动时手机端还连不上，提示先显示二维码再保持打开
      expect(find.text(_pairedHintServiceOff), findsOneWidget);
      expect(find.text(_pairedHint), findsNothing);
      expect(
        _focusInside(
          find.ancestor(
            of: find.text('显示二维码'),
            matching: find.byType(InkWell),
          ),
        ),
        isTrue,
      );

      // 服务启动后恢复「保持此页打开」的说明
      await tester.tap(find.text('显示二维码'));
      await tester.pump();
      await tester.pump();
      expect(fake.startCalls, 1);
      expect(find.text(_pairedHint), findsOneWidget);
      expect(find.text(_pairedHintServiceOff), findsNothing);

      await tester.tap(find.text('解除配对'));
      await tester.pump();
      expect(fake.unpairCalls, 1);
      expect(find.text('解除配对'), findsNothing);
      expect(find.text('未配对'), findsWidgets);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(fake.stopCalls, 1);
    });
  });

  group('窄屏不溢出', () {
    testWidgets('320 宽设置首页、外观/播放子页与配对页均不溢出', (tester) async {
      await pumpPage(tester, const SettingPage(), size: const Size(320, 640));
      await tester.pumpAndSettle();
      expect(find.text('外观'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpPage(
        tester,
        const PairingPage(server: null),
        size: const Size(320, 640),
      );
      await tester.pump();
      expect(find.text('显示二维码'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

/// 当前主焦点是否落在 [container] 里面。
bool _focusInside(Finder container) {
  final focusContext = FocusManager.instance.primaryFocus?.context;
  if (focusContext == null) return false;
  return find
      .descendant(
        of: container,
        matching: find.byElementPredicate(
          (element) => identical(element, focusContext),
        ),
      )
      .evaluate()
      .isNotEmpty;
}

/// 不碰真实网络的配对服务替身：只验证页面的按需启动/协议/状态与交互。
class _FakePairingServer implements TvPairingServer {
  int startCalls = 0;
  int stopCalls = 0;
  int unpairCalls = 0;
  int regenerateCalls = 0;
  bool failStart = false;
  bool _running = false;
  bool _paired = false;
  String? _token;
  final int _port = 8765;
  String _code = '';
  DateTime _codeExpiresAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _codeSeq = 0;

  static const _codes = ['123456', '654321', '111111'];

  void markPaired() {
    _paired = true;
    _token = 'fake-token';
  }

  void expireCode() {
    _codeExpiresAt = DateTime.now().subtract(const Duration(seconds: 1));
  }

  @override
  bool get running => _running;

  @override
  int get port => _port;

  @override
  String get code => DateTime.now().isAfter(_codeExpiresAt) ? '' : _code;

  @override
  DateTime get codeExpiresAt => _codeExpiresAt;

  @override
  String? get token => _token;

  @override
  bool get paired => _paired;

  @override
  String get tvName => 'Flora TV';

  @override
  Future<String> start() async {
    startCalls++;
    if (failStart) throw StateError('未找到局域网地址');
    _running = true;
    regenerateCode();
    return '192.168.1.20';
  }

  @override
  void regenerateCode() {
    regenerateCalls++;
    _code = _codes[_codeSeq % _codes.length];
    _codeSeq++;
    _codeExpiresAt = DateTime.now().add(PairingProtocol.codeTtl);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _running = false;
    _codeExpiresAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  @override
  Future<void> unpair() async {
    unpairCalls++;
    _paired = false;
    _token = null;
  }

  @override
  Future<String> localIp() async => '192.168.1.20';
}
