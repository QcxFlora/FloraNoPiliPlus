import 'dart:ui' as ui;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/utils/boot_guard.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _debugDiagnostics = bool.fromEnvironment('flora.bootDiagnostics');

void main() {
  testWidgets('默认启动只显示原生 2K 电视 Banner，不显示排障面板', (
    tester,
  ) async {
    final banner = await tester.runAsync(() async {
      final bytes = await rootBundle.load(Assets.floraTvBanner);
      expect(bytes.lengthInBytes, greaterThan(50_000));
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    });
    expect(banner, isNotNull);
    expect(banner!.width, 2560);
    expect(banner.height, 1440);
    banner.dispose();

    await tester.pumpWidget(const BootShell());
    Boot.step('正在初始化本地存储');
    Boot.warn('测试启动警告');
    await tester.pump(const Duration(seconds: 21));

    final widget = tester.widget<Image>(find.byType(Image));
    expect(widget.image, const AssetImage(Assets.floraTvBanner));
    expect(widget.fit, BoxFit.contain);
    expect(find.byType(Text), findsNothing);
    expect(Boot.state.value.steps, isEmpty);
    expect(Boot.state.value.stalled, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: _debugDiagnostics);

  testWidgets('显式开启调试选项时，启动步骤和异常仍可查看', (
    tester,
  ) async {
    addTearDown(() => Boot.state.value = const BootState());
    await tester.pumpWidget(const BootShell());
    Boot.step('正在初始化本地存储');
    await tester.pump();
    expect(find.textContaining('正在初始化本地存储'), findsOneWidget);
    await tester.pump(const Duration(seconds: 21));
    expect(find.textContaining('已经 20 秒'), findsOneWidget);
    Boot.fail(StateError('测试启动失败'), StackTrace.empty);
    await tester.pump();
    expect(find.textContaining('测试启动失败'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !_debugDiagnostics);
}
