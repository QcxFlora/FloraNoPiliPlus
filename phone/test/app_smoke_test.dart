import 'dart:async';

import 'package:flora_phone/main.dart';
import 'package:flora_phone/pairing_protocol.dart';
import 'package:flora_phone/scan_page.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

void main() {
  testWidgets('三个页面都能渲染，不抛异常（手机尺寸 360x640）', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const PhoneApp());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('配对你的电视'), findsOneWidget);

    // compact 模式下面板只显示图标、不显示标题，所以按图标点
    await tester.tap(find.byIcon(FluentIcons.globe));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('代理设置'), findsOneWidget);

    await tester.tap(find.byIcon(FluentIcons.cloud));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('备份设置'), findsOneWidget);

    // 回到第一页，确认来回切换不会把正文弄丢
    await tester.tap(find.byIcon(FluentIcons.link));
    await tester.pumpAndSettle();
    expect(find.text('配对你的电视'), findsOneWidget);
  });

  testWidgets('配对仅能进入相机扫码，拒绝权限后可以重试或返回', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final camera = _useTestCamera(tester, permissionGranted: false);
    await tester.pumpWidget(const PhoneApp());
    await tester.pumpAndSettle();
    expect(find.byType(TextBox), findsNothing);
    await tester.tap(find.text('扫码配对'));
    await tester.pumpAndSettle();
    expect(find.byType(ScanPage), findsOneWidget);
    expect(find.text('重试相机'), findsOneWidget);
    expect(camera.starts, 1);
    expect(camera.formats, [BarcodeFormat.qrCode]);

    camera.permissionGranted = true;
    await tester.tap(find.text('重试相机'));
    await tester.pumpAndSettle();
    expect(camera.starts, 2);
    expect(find.text('重试相机'), findsNothing);

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(ScanPage), findsNothing);
    expect(find.text('未配对'), findsOneWidget);
    expect(camera.disposals, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('切后台停相机，回到前台继续识别合法二维码', (tester) async {
    final camera = _useTestCamera(tester);
    PairingTarget? scanned;
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              scanned = await Navigator.of(context).push<PairingTarget>(
                FluentPageRoute<PairingTarget>(
                  builder: (_) => const ScanPage(),
                ),
              );
            },
            child: const Text('打开扫描'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开扫描'));
    await tester.pumpAndSettle();
    expect(camera.starts, 1);

    const qr = 'floranopili://pair?ip=192.168.1.23&port=8765&code=001234';
    camera.capture('https://passport.bilibili.com/');
    await tester.pumpAndSettle();
    expect(find.byType(ScanPage), findsOneWidget);
    expect(scanned, isNull);

    final stopCompleted = Completer<void>();
    camera.stopCompleted = stopCompleted.future;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(camera.stops, 1);
    camera.capture(qr);
    await tester.pump();
    expect(scanned, isNull);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(camera.starts, 1);
    stopCompleted.complete();
    await tester.pumpAndSettle();
    expect(camera.starts, 2);
    camera
      ..capture(qr)
      ..capture(qr);
    await tester.pumpAndSettle();
    expect(scanned, (ip: '192.168.1.23', port: 8765, code: '001234'));
    expect(find.byType(ScanPage), findsNothing);
    expect(camera.stops, 2);
    expect(camera.disposals, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('内容区高度有约束（防止 Expanded 在无界高度里炸掉）', (tester) async {
    await tester.pumpWidget(const PhoneApp());
    await tester.pumpAndSettle();
    final ex = tester.takeException();
    expect(ex, isNull, reason: '首帧异常: $ex');
    final size = tester.getSize(find.byType(PhoneHome));
    expect(size.height, greaterThan(0));
  });
}

_TestCamera _useTestCamera(
  WidgetTester tester, {
  bool permissionGranted = true,
}) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final platform = MobileScannerPlatform.instance;
  final camera = _TestCamera(permissionGranted);
  MobileScannerPlatform.instance = camera;
  addTearDown(() async {
    MobileScannerPlatform.instance = platform;
    await camera._captures.close();
  });
  return camera;
}

class _TestCamera extends MobileScannerPlatform {
  _TestCamera(this.permissionGranted);

  bool permissionGranted;
  int starts = 0;
  int stops = 0;
  int disposals = 0;
  Future<void>? stopCompleted;
  List<BarcodeFormat> formats = [];
  final _captures = StreamController<BarcodeCapture?>.broadcast();

  void capture(String raw) {
    _captures.add(
      BarcodeCapture(
        barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: raw)],
      ),
    );
  }

  @override
  Stream<BarcodeCapture?> get barcodesStream => _captures.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Widget buildCameraView() => const SizedBox.expand();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions options) async {
    starts++;
    formats = options.formats;
    if (!permissionGranted) {
      throw const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
    }
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(640, 480),
    );
  }

  @override
  Future<void> stop() async {
    stops++;
    await stopCompleted;
  }

  @override
  Future<void> dispose() async => disposals++;
}
