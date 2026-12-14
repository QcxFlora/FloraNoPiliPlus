import 'dart:io';

import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:PiliPlus/utils/flora_mode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 共享自动返回 + 保留业务 leading 的最小回归集。
///
/// 规则：TV 形态（`flora.mode=tv`，含 Android TV / Windows TV 测试端 /
/// 手机电视测试端）不画页面级屏幕返回键，返回只走遥控器 Back / Esc /
/// 鼠标侧键；非 TV（`flora.mode=phone`）保持 Material 原行为。
///
/// 本文件在两种形态下都能跑：断言全部以 [floraImplyBackButton] 为基准，
/// 所以 `--dart-define=flora.mode=phone` 的构建同样会验证「手机端有返回键」。
void main() {
  group('默认值跟随运行形态', () {
    test('floraImplyBackButton = !FloraBuild.isTv', () {
      expect(floraImplyBackButton, !FloraBuild.isTv);
    });

    test('三种构造都使用同一默认', () {
      expect(FloraAppBar().automaticallyImplyLeading, floraImplyBackButton);
      expect(
        const FloraSliverAppBar().automaticallyImplyLeading,
        floraImplyBackButton,
      );
      expect(
        const FloraSliverAppBar.medium().automaticallyImplyLeading,
        floraImplyBackButton,
      );
    });

    test('显式值照旧覆盖（既有 false 不被改写）', () {
      expect(
        FloraAppBar(automaticallyImplyLeading: true).automaticallyImplyLeading,
        isTrue,
      );
      expect(
        FloraAppBar(automaticallyImplyLeading: false).automaticallyImplyLeading,
        isFalse,
      );
      expect(
        const FloraSliverAppBar(
          automaticallyImplyLeading: true,
        ).automaticallyImplyLeading,
        isTrue,
      );
    });
  });

  group('业务 leading 原样保留', () {
    const leadingKey = Key('business-leading');

    test('AppBar / Sliver / medium 都透传 leading', () {
      expect(
        FloraAppBar(leading: const SizedBox(key: leadingKey)).leading?.key,
        leadingKey,
      );
      expect(
        const FloraSliverAppBar(leading: SizedBox(key: leadingKey))
            .leading
            ?.key,
        leadingKey,
      );
      expect(
        const FloraSliverAppBar.medium(
          leading: SizedBox(key: leadingKey),
        ).leading?.key,
        leadingKey,
      );
    });

    test('medium 未暴露 toolbarHeight，沿用 framework 默认', () {
      expect(
        const FloraSliverAppBar.medium().toolbarHeight,
        const SliverAppBar.medium().toolbarHeight,
      );
      expect(const FloraSliverAppBar.medium().pinned, isTrue);
    });
  });

  group('真实路由栈里的自动 leading', () {
    testWidgets('只有非 TV 才出现自动 BackButton', (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      );
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              Scaffold(appBar: FloraAppBar(title: const Text('详情'))),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byType(BackButton),
        floraImplyBackButton ? findsOneWidget : findsNothing,
      );
    });

    testWidgets('medium 变体走真实路由也遵守同一默认', (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      );
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
            body: CustomScrollView(
              slivers: [
                FloraSliverAppBar.medium(title: Text('中号标题')),
                SliverFillRemaining(child: SizedBox.shrink()),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byType(BackButton),
        floraImplyBackButton ? findsOneWidget : findsNothing,
      );
    });

    testWidgets('TV 下显式 leading（Drawer/取消）仍然渲染', (tester) async {
      const leadingKey = Key('business-leading');
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      );
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: FloraAppBar(
              leading: const SizedBox(key: leadingKey),
              title: const Text('详情'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(leadingKey), findsOneWidget);
    });
  });

  test('lib 内没有漏迁的裸 AppBar/SliverAppBar 构造', () {
    // `\b` 保证 `FloraAppBar(` / `DynamicSliverAppBar(` 不会被误判；
    // 注释行单独过滤（facade 文档里会举例写到 `const SliverAppBar()`）。
    final rawBar = RegExp(
      r'\b(AppBar|SliverAppBar\.(medium|large)|SliverAppBar)\(',
    );
    final comment = RegExp(r'^\s*//');
    final root = _repoRoot();
    final hits = <String>[];
    for (final entity in Directory(
      '${root.path}/lib',
    ).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path
          .replaceAll('\\', '/')
          .substring(root.path.replaceAll('\\', '/').length + 1);
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (comment.hasMatch(lines[i])) continue;
        if (rawBar.hasMatch(lines[i])) hits.add('$path:${i + 1}');
      }
    }
    expect(
      hits,
      isEmpty,
      reason:
          '下钻页统一用 FloraAppBar / FloraSliverAppBar（TV 不画屏幕返回键），'
          '漏迁位置：$hits',
    );
  });
}

/// 测试可能在仓库根或被 flutter test 切到子目录，向上找到含 pubspec.yaml 的根。
Directory _repoRoot() {
  var dir = Directory.current;
  while (true) {
    if (File('${dir.path}/pubspec.yaml').existsSync() &&
        Directory('${dir.path}/lib').existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('找不到仓库根目录：${Directory.current.path}');
    }
    dir = parent;
  }
}
