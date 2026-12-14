import 'dart:async';

import 'package:flora_phone/pairing_protocol.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:mobile_scanner/mobile_scanner.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> with WidgetsBindingObserver {
  final _camera = MobileScannerController(
    autoStart: false,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _finished = false;
  late bool _foreground;
  bool _updatingCamera = false;
  String? _cameraError;
  bool _invalidCode = false;

  bool get _shouldRunCamera =>
      _foreground && !_finished && _cameraError == null;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    _foreground = binding.lifecycleState == AppLifecycleState.resumed;
    binding
      ..addObserver(this)
      ..addPostFrameCallback((_) => unawaited(_syncCamera()));
  }

  Future<void> _syncCamera() async {
    if (_updatingCamera) return;
    _updatingCamera = true;
    try {
      // 权限弹窗和快速切换前后台都可能发生在相机启动或停止期间。
      while (mounted && _shouldRunCamera != _camera.value.isRunning) {
        if (_shouldRunCamera) {
          await _camera.start();
          if (!mounted) return;
          final error = _camera.value.error;
          if (error != null) _showCameraError(error);
          if (!_camera.value.isRunning) return;
        } else {
          await _camera.stop();
        }
      }
    } on MobileScannerException catch (error) {
      _showCameraError(error);
    } on MissingPluginException {
      if (mounted) setState(() => _cameraError = '此设备无法打开手机摄像头。');
    } on PlatformException {
      if (mounted) setState(() => _cameraError = '相机操作失败，请重试。');
    } finally {
      _updatingCamera = false;
    }
  }

  void _retryCamera() {
    setState(() => _cameraError = null);
    unawaited(_syncCamera());
  }

  void _showCameraError(MobileScannerException error) {
    if (!mounted) return;
    setState(() {
      _cameraError = switch (error.errorCode) {
        MobileScannerErrorCode.permissionDenied =>
          '请在手机系统设置中允许「Flora 配对」使用相机，再点重试。',
        MobileScannerErrorCode.unsupported => '此设备没有可用的摄像头。',
        _ => '相机启动失败。关闭占用相机的应用后重试。',
      };
    });
  }

  Future<void> _disposeCamera() async {
    try {
      await _camera.dispose();
    } on Exception {
      // 此时扫码页已经离开。
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (!mounted || !_foreground || _finished) return;
    if (ModalRoute.isCurrentOf(context) != true) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (barcode.format != BarcodeFormat.qrCode || raw == null) continue;
      final target = PairingProtocol.parseQr(raw);
      if (target == null) continue;
      _finished = true;
      unawaited(_syncCamera());
      Navigator.of(context).pop<PairingTarget>(target);
      return;
    }
    if (!_invalidCode && capture.barcodes.isNotEmpty) {
      setState(() => _invalidCode = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    unawaited(_syncCamera());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_disposeCamera());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cameraError = _cameraError;
    return ScaffoldPage(
      header: const PageHeader(title: Text('扫描电视配对二维码')),
      content: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          const Text('在电视打开「设置 → 手机配对」，将屏幕上的二维码对准摄像头。'),
          const SizedBox(height: 16),
          AspectRatio(
            aspectRatio: 1.2,
            child: MobileScanner(
              controller: _camera,
              onDetect: _onDetect,
              placeholderBuilder: (_) => const Center(child: Text('正在开启相机…')),
              errorBuilder: (_, _) => const Center(child: Text('相机不可用')),
            ),
          ),
          if (cameraError != null) ...[
            const SizedBox(height: 12),
            Text(cameraError),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _retryCamera,
              child: const Text('重试相机'),
            ),
          ] else if (_invalidCode) ...[
            const SizedBox(height: 12),
            const Text('请扫描电视「手机配对」页的二维码。B 站登录请在电视的登录页单独完成。'),
          ],
          const SizedBox(height: 12),
          Button(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('返回'),
          ),
        ],
      ),
    );
  }
}
