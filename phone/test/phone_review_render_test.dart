import 'dart:io';
import 'dart:ui' as ui;

import 'package:flora_phone/main.dart';
import 'package:flora_phone/video_page.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _output = String.fromEnvironment('flora.phoneRenderDir');
const _boundary = ValueKey('phone-review-screen');
const _font = 'FloraReviewCjk';
const _dpr = 3.5;
const _connection = MethodChannel('flora.phone/connection');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('手机配对、保活演示、代理与备份评审图', skip: _output.isEmpty, (tester) async {
    await tester.runAsync(() async {
      final cjk = FontLoader(_font);
      for (final weight in ['Regular', 'Bold']) {
        final file = File('../assets/fonts/HarmonyOS_Sans_SC_$weight.ttf');
        cjk.addFont(
          Future.value(ByteData.sublistView(await file.readAsBytes())),
        );
      }
      await cjk.load();
      for (final (family, asset) in [
        (
          'packages/fluent_ui/FluentIcons',
          'packages/fluent_ui/fonts/FluentIcons.ttf',
        ),
        (
          'packages/fluent_ui/SegoeIcons',
          'packages/fluent_ui/fonts/SegoeIcons.ttf',
        ),
        ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
      ]) {
        await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
      }
    });

    final dir = Directory(_output);
    expect(dir.isAbsolute, isTrue);
    tester.view.physicalSize = const Size(1365, 2954);
    tester.view.devicePixelRatio = _dpr;
    addTearDown(tester.view.reset);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final messenger = tester.binding.defaultBinaryMessenger;
    var running = false;
    messenger.setMockMethodCallHandler(_connection, (call) async {
      if (call.method == 'start') running = true;
      if (call.method == 'status') {
        return {
          'connection': running ? 'connected' : 'off',
          'playback': running ? 'playing' : 'idle',
          'muted': true,
        };
      }
      return null;
    });
    addTearDown(() {
      Session.client = null;
      Session.tvName = null;
      messenger.setMockMethodCallHandler(_connection, null);
    });

    await tester.pumpWidget(
      const RepaintBoundary(
        key: _boundary,
        child: PhoneApp(fontFamily: _font),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('扫码配对后可开启'), findsOneWidget);
    expect(find.text('开始保活'), findsOneWidget);
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.byType(AndroidView), findsNothing);
    final cover = find.byWidgetPredicate(
      (widget) => widget is Image && widget.semanticLabel == '白热封面',
    );
    expect(cover, findsNothing);
    await _capture(tester, dir, '01_pairing.png');

    Session.client = _ReviewClient();
    Session.tvName = 'Flora 演示设备';
    await tester.tap(find.byIcon(FluentIcons.globe));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(FluentIcons.link));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始保活'));
    await tester.pumpAndSettle();
    expect(find.text('正在播放并保持连接'), findsOneWidget);
    expect(find.text('取消静音'), findsOneWidget);
    expect(find.byType(KeepAliveVideo), findsOneWidget);
    // Review renders on Windows use the cover; playback state is supplied by the fake service.
    expect(find.byType(AndroidView), findsNothing);
    expect(cover, findsOneWidget);
    await tester.runAsync(
      () => precacheImage(
        tester.widget<Image>(cover).image,
        tester.element(cover),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<RawImage>(
            find.descendant(of: cover, matching: find.byType(RawImage)),
          )
          .image,
      isNotNull,
    );
    await _capture(tester, dir, '02_keepalive.png');

    await tester.tap(find.byIcon(FluentIcons.globe));
    await tester.pumpAndSettle();
    expect(find.text('代理设置'), findsOneWidget);
    await _capture(tester, dir, '03_proxy.png');

    await tester.tap(find.byIcon(FluentIcons.cloud));
    await tester.pumpAndSettle();
    expect(find.text('立即备份'), findsOneWidget);
    await _capture(tester, dir, '04_backup.png');
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
}

Future<void> _capture(WidgetTester tester, Directory dir, String name) async {
  expect(tester.takeException(), isNull);
  final render = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundary),
  );
  await tester.runAsync(() async {
    final image = await render.toImage(pixelRatio: _dpr);
    try {
      expect(image.width, 1365);
      expect(image.height, 2954);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await dir.create(recursive: true);
      final file = await File(
        '${dir.path}${Platform.pathSeparator}$name',
      ).writeAsBytes(png!.buffer.asUint8List(), flush: true);
      expect(await file.length(), greaterThan(0));
    } finally {
      image.dispose();
    }
  });
}

class _ReviewClient extends PhoneClient {
  _ReviewClient() : super(ip: '192.168.1.23', port: 8765);

  @override
  bool get hasToken => true;
}
