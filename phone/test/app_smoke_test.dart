import 'dart:ui' show Size;

import 'package:flora_phone/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('三个页面都能渲染，不抛异常（手机尺寸 360x640）', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const PhoneApp());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('配对你的电视'), findsOneWidget);

    await tester.tap(find.text('代理').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('代理设置'), findsOneWidget);

    await tester.tap(find.text('备份').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('备份设置'), findsOneWidget);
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
