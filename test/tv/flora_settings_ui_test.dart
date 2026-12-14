import 'dart:io';

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/main.dart';
import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/models/common/theme/theme_type.dart';
import 'package:PiliPlus/pages/setting/pages/color_select.dart';
import 'package:PiliPlus/pages/setting/view.dart';
import 'package:PiliPlus/pages/setting/widgets/flora_setting_section.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// 电视端设置 / 应用主题的纯本地 UI 测试。
///
/// 只跑 widgets，不联网：Hive 写在系统临时目录里，测试结束删掉。
/// 覆盖 320（手机电视测试端）与 720 逻辑宽度、DPAD 焦点/确认、
/// 以及主题基色索引的持久化语义（索引不能飘）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flora_settings_test_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    Get.testMode = true;
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  tearDown(() async {
    await GStorage.setting.deleteAll([
      SettingBoxKey.customColor,
      SettingBoxKey.themeMode,
      SettingBoxKey.schemeVariant,
      SettingBoxKey.dynamicColor,
    ]);
  });

  ThemeData themeFor(Color seed) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    ),
    // 生产 TV 主题同款（ThemeUtils.getThemeData: splashFactory 在 TV 下关掉
    // InkSparkle）：flutter_tester 没有 packages/material_ui 的 shader 资产，
    // 鼠标点击 InkResponse 会报 ink_sparkle.frag not found。这不是业务异常。
    splashFactory: NoSplash.splashFactory,
  );

  Future<void> pumpPage(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(720, 1280),
    Color seed = const Color(0xFFF06292),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: themeFor(seed),
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
  }

  /// 和真实 GetMaterialApp 一样从 `/` 起，设置 / 主题是注册过的独立路由，
  /// 这样才能测「路由盖住主壳」「Back 逐级弹栈」。
  Future<void> pumpRouted(
    WidgetTester tester, {
    required Widget home,
    Size size = const Size(1280, 720),
    Color seed = const Color(0xFFF06292),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: themeFor(seed),
        initialRoute: '/',
        getPages: [
          GetPage(name: '/', page: () => home),
          GetPage(name: '/setting', page: () => const SettingPage()),
          GetPage(name: '/colorSetting', page: () => const ColorSelectPage()),
        ],
      ),
    );
    await tester.pump();
  }

  group('分组骨架', () {
    testWidgets('渲染英文/中文分组标题、2px 结构线和行间细线', (tester) async {
      await pumpPage(
        tester,
        const FloraSettingGroup(
          en: 'Appearance',
          zh: '外观',
          children: [
            FloraSettingRow(title: '应用主题', subtitle: '莫奈配色 · 品牌粉 · 深色'),
            FloraSettingRow(
              title: '主页列数（电视端）',
              subtitle: '当前 6 列（3~8 可调）',
              trailing: FloraSettingValue('6 列'),
            ),
          ],
        ),
      );

      expect(find.text('APPEARANCE'), findsOneWidget);
      expect(find.text('外观'), findsOneWidget);
      expect(find.byType(FloraStructureLine), findsOneWidget);
      expect(find.text('应用主题'), findsOneWidget);
      expect(find.text('6 列'), findsOneWidget);
      // 两行之间恰好一条 1px 细线
      expect(find.byType(FloraHairline), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('叶行标题 14 / 副标题 12，行高 48 常量', (tester) async {
      await pumpPage(
        tester,
        const FloraSettingRow(title: '默认清晰度', subtitle: '当前 1080P 高码率'),
      );

      final title = tester.widget<Text>(find.text('默认清晰度'));
      final subtitle = tester.widget<Text>(find.text('当前 1080P 高码率'));
      expect(title.style?.fontSize, FloraTokens.fontContent);
      expect(subtitle.style?.fontSize, FloraTokens.fontLabel);
      expect(
        tester.getSize(find.byType(FloraSettingRow)).height,
        FloraTokens.rowHeight,
      );
    });
  });

  group('焦点与键盘', () {
    testWidgets('DPAD 下移焦点，Enter 触发对应行', (tester) async {
      var first = 0;
      var second = 0;
      await pumpPage(
        tester,
        Column(
          children: [
            FloraSettingRow(
              title: '第一行',
              autofocus: true,
              onTap: () => first++,
            ),
            FloraSettingRow(
              title: '第二行',
              onTap: () => second++,
            ),
          ],
        ),
      );

      await tester.pumpAndSettle();
      expect(first, 0);

      // 自动焦点在第一行，Enter 应触发第一行
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(first, 1);
      expect(second, 0);

      // 方向键下移后，Enter 应触发第二行
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(first, 1);
      expect(second, 1);
    });

    testWidgets('开关与迷你滑条不抢焦点，只有行本身可聚焦', (tester) async {
      await pumpPage(
        tester,
        Column(
          children: [
            const FloraSettingRow(
              title: '硬解优先',
              trailing: FloraSettingToggle(value: true),
              onTap: _noop,
            ),
            const FloraSettingRow(
              title: '界面缩放',
              trailing: FloraSettingSlider(fraction: 0.4),
              onTap: _noop,
            ),
          ],
        ),
      );

      expect(find.byType(Switch), findsNothing);
      expect(find.byType(Slider), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('主题色块与实时预览', () {
    testWidgets('选中色块是 2px 主题色直角描边，点击回调索引', (tester) async {
      var tapped = -1;
      await pumpPage(
        tester,
        Wrap(
          spacing: 32,
          children: [
            for (var i = 0; i < 3; i++)
              FloraColorSwatch(
                color: Color(0xFFF06292 + i),
                label: '色 $i',
                selected: i == 1,
                onTap: () => tapped = i,
              ),
          ],
        ),
      );

      final selectedBox = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.ancestor(
                of: find.text('色 1'),
                matching: find.byType(FloraColorSwatch),
              ),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final border =
          (selectedBox.decoration as BoxDecoration).border! as Border;
      expect(border.top.width, FloraTokens.structureLine);
      expect(
        border.top.color,
        Theme.of(tester.element(find.text('色 1'))).colorScheme.primary,
      );

      await tester.tap(find.text('色 2'));
      expect(tapped, 2);
    });

    testWidgets('预览颜色跟随当前 ColorScheme（换基色即变）', (tester) async {
      await pumpPage(
        tester,
        const FloraThemePreview(),
        seed: const Color(0xFFF06292),
      );
      final pink = Theme.of(tester.element(find.text('主操作'))).colorScheme;
      Color primaryBorder(WidgetTester tester) {
        final box = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('主操作'),
                matching: find.byType(Container),
              )
              .first,
        );
        return (box.decoration! as BoxDecoration).border!.top.color;
      }

      expect(primaryBorder(tester), pink.primary);
      expect(find.text('这是用当前基色生成的标题样式'), findsOneWidget);
      expect(find.text('次级文字用 muted 色，强调只用一处（下面这个按钮和左侧竖条）。'), findsOneWidget);
    });

    testWidgets('窄屏预览改为上下排，320 宽不溢出', (tester) async {
      await pumpPage(
        tester,
        const FloraThemePreview(narrow: true),
        size: const Size(320, 640),
      );
      expect(find.text('这是用当前基色生成的标题样式'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('真实页面入口（独立路由）', () {
    testWidgets('设置首页显示常用入口，主题、清晰度和详细分类移到子页', (tester) async {
      await pumpPage(tester, const SettingPage(), size: const Size(1280, 720));
      await tester.pumpAndSettle();

      expect(find.text('设置'), findsOneWidget);
      expect(find.text('常用'), findsOneWidget);
      expect(find.text('高级设置'), findsOneWidget);
      expect(find.text('外观'), findsOneWidget);
      expect(find.text('播放'), findsOneWidget);
      expect(find.text('手机配对'), findsOneWidget);
      // 新首页只放分类入口：APPEARANCE / 应用主题 / 默认清晰度在各自子页内
      expect(find.text('APPEARANCE'), findsNothing);
      expect(find.text('应用主题'), findsNothing);
      expect(find.text('默认清晰度'), findsNothing);
      expect(find.text('账号与配对'), findsOneWidget);
      // 电视端不画屏幕返回键：遥控器 Back / Esc / 鼠标侧键走全局 Back
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      // 一级 rail / 二级浏览栏只属于主壳浏览层，下钻页拿不到 TvBrowseScope
      expect(find.byType(TvBrowseRail), findsNothing);
      expect(find.byType(TvBrowseBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320 宽设置页与主题页都不溢出', (tester) async {
      await pumpPage(
        tester,
        const SettingPage(),
        size: const Size(320, 640),
      );
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpPage(
        tester,
        const ColorSelectPage(),
        size: const Size(320, 640),
      );
      await tester.pumpAndSettle();
      expect(find.text('应用主题'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('主题页列出 8 个预设并实时预览', (tester) async {
      await pumpPage(
        tester,
        const ColorSelectPage(),
        size: const Size(1280, 720),
      );
      await tester.pumpAndSettle();

      expect(find.text('莫奈配色'), findsOneWidget);
      expect(find.text('系统动态取色已关闭'), findsOneWidget);
      expect(find.text('深色'), findsOneWidget);
      expect(find.text('调色板风格'), findsNothing);
      expect(find.byType(FloraColorSwatch), findsNWidgets(8));
      expect(find.text('PREVIEW'), findsOneWidget);
      expect(find.text('THEME'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('主题页首焦点落在当前基色色块，DPAD 可移动并确认', (tester) async {
      await pumpPage(
        tester,
        const ColorSelectPage(),
        size: const Size(1280, 720),
      );
      await tester.pumpAndSettle();

      // 新装默认选第一个预设（品牌粉）。
      final currentLabel = colorThemeTypes[kThemePresetIndexes.first].label;
      final currentSwatch = find.ancestor(
        of: find.text(currentLabel),
        matching: find.byType(FloraColorSwatch),
      );
      expect(
        _focusInside(currentSwatch),
        isTrue,
        reason: '没有屏幕返回键后，首焦点必须落在真实可操作的色块上',
      );

      // 右移到第二个预设：焦点仍在真实可操作内容上（选中/写盘由下面的
      // 持久化用例覆盖，这里不触发 Hive 真 IO）。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();

      final nextLabel = colorThemeTypes[kThemePresetIndexes[1]].label;
      expect(
        _focusInside(
          find.ancestor(
            of: find.text(nextLabel),
            matching: find.byType(FloraColorSwatch),
          ),
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('导航层：下钻页是独立路由', () {
    testWidgets('设置/外观/主题没有一级 rail 和二级浏览栏，Back 逐级回退并回到齿轮', (tester) async {
      await pumpRouted(
        tester,
        home: const _BrowseShell(),
        size: const Size(1280, 720),
      );
      await tester.pumpAndSettle();
      final shell = tester.state<_BrowseShellState>(find.byType(_BrowseShell));

      // 浏览层：一级 rail + 二级「我的」选项
      expect(find.byType(TvBrowseRail), findsOneWidget);
      expect(find.byType(TvBrowseBar), findsOneWidget);

      // 鼠标点「我的」齿轮 = MainApp 的 _openTvSettings 入口
      await tester.tap(find.byTooltip('设置'));
      await tester.pumpAndSettle();

      // 设置首页整页盖住主壳：两级菜单和屏幕返回键都不在
      expect(find.byType(TvBrowseRail), findsNothing);
      expect(find.byType(TvBrowseBar), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('APPEARANCE'), findsNothing);
      // 首个焦点在真实可操作的分类入口「外观」行
      expect(
        _focusInside(
          find.ancestor(of: find.text('外观'), matching: find.byType(InkWell)),
        ),
        isTrue,
      );

      // 设置 → 外观（分类子页）：同一导航层规则，APPEARANCE/应用主题在此显示
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('APPEARANCE'), findsOneWidget);
      expect(find.text('应用主题'), findsOneWidget);
      expect(find.byType(TvBrowseBar), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      // 外观子页首焦点在真实可操作的「应用主题」行
      expect(
        _focusInside(
          find.ancestor(of: find.text('应用主题'), matching: find.byType(InkWell)),
        ),
        isTrue,
      );

      // 外观 → 应用主题：同一导航层规则
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('应用主题'), findsOneWidget);
      expect(find.text('莫奈配色'), findsOneWidget);
      expect(find.byType(TvBrowseBar), findsNothing);
      expect(find.byType(BackButton), findsNothing);

      // 全局 Back（main.dart 的 _onBack 就是 Navigator.maybePop）：主题 → 外观
      await Navigator.of(
        tester.element(find.byType(ColorSelectPage)),
      ).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('APPEARANCE'), findsOneWidget);
      expect(find.text('莫奈配色'), findsNothing);
      // Back 后焦点回到启动来源「应用主题」；再按 OK 应再次进入主题
      expect(
        _focusInside(
          find.ancestor(of: find.text('应用主题'), matching: find.byType(InkWell)),
        ),
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('莫奈配色'), findsOneWidget);

      // 再 Back：主题 → 外观
      await Navigator.of(
        tester.element(find.byType(ColorSelectPage)),
      ).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('APPEARANCE'), findsOneWidget);

      // 外观 → 设置：Back 回到设置首页，焦点回到启动来源「外观」
      await Navigator.of(tester.element(find.text('APPEARANCE'))).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('账号与配对'), findsOneWidget);
      expect(find.text('APPEARANCE'), findsNothing);
      expect(
        _focusInside(
          find.ancestor(of: find.text('外观'), matching: find.byType(InkWell)),
        ),
        isTrue,
      );

      // 设置 → 浏览层：rail / 二级栏恢复，焦点回到启动来源（我的齿轮）
      await Navigator.of(tester.element(find.byType(SettingPage))).maybePop();
      await tester.pumpAndSettle();

      expect(find.byType(TvBrowseRail), findsOneWidget);
      expect(find.byType(TvBrowseBar), findsOneWidget);
      expect(FocusManager.instance.primaryFocus, same(shell.gear));
    });
  });

  group('固定莫奈配色与偏好', () {
    test('全新偏好默认品牌粉、深色和 Tonal Spot', () {
      expect(Pref.themeType, ThemeType.dark);
      expect(Pref.themeMode, ThemeMode.dark);
      expect(Pref.customColor, 0);
      expect(Pref.schemeVariant, FlexSchemeVariant.tonalSpot);
      final (light, dark) = MyApp.getAllTheme();
      const pink = Color(0xFFF06292);
      expect(light.colorScheme, pink.asColorSchemeSeed(.tonalSpot, .light));
      expect(dark.colorScheme, pink.asColorSchemeSeed(.tonalSpot, .dark));
    });

    test('旧调色板和动态取色值不起效，手选基色和模式仍有效', () async {
      final blue = kThemePresetIndexes[6];
      await GStorage.setting.putAll({
        SettingBoxKey.dynamicColor: true,
        SettingBoxKey.schemeVariant: FlexSchemeVariant.monochrome.index,
        SettingBoxKey.customColor: blue,
        SettingBoxKey.themeMode: ThemeType.light.index,
      });
      final seed = colorThemeTypes[blue].color;
      final (light, dark) = MyApp.getAllTheme();
      expect(Pref.themeMode, ThemeMode.light);
      expect(light.colorScheme, seed.asColorSchemeSeed(.tonalSpot, .light));
      expect(dark.colorScheme, seed.asColorSchemeSeed(.tonalSpot, .dark));
    });

    test('无效旧值回落到默认品牌粉和深色', () async {
      await GStorage.setting.putAll({
        SettingBoxKey.customColor: 0xFFF06292,
        SettingBoxKey.themeMode: -1,
      });
      expect(Pref.customColor, 0);
      expect(Pref.themeType, ThemeType.dark);
    });
    test('8 个预设索引保持稳定，不能改色后重映射', () {
      // 已存 customColor 是按这个表的下标；改表会让老用户的主题悄悄变掉
      expect(kThemePresetIndexes, [0, 2, 3, 4, 7, 9, 12, 15]);
      expect(kThemePresetIndexes, hasLength(8));
      expect(kThemePresetIndexes.toSet(), hasLength(8));
      expect(
        colorThemeTypes[kThemePresetIndexes.first].color,
        const Color(0xFFF06292),
      );
      // 8 个中文名必须可区分
      final labels = kThemePresetIndexes
          .map((i) => colorThemeTypes[i].label)
          .toSet();
      expect(labels, hasLength(8));
    });

    testWidgets('点选色块写入同一个索引，重读仍是同一基色', (tester) async {
      await pumpPage(
        tester,
        const ColorSelectPage(),
        size: const Size(1280, 720),
      );

      final target = kThemePresetIndexes[3];
      final label = colorThemeTypes[target].label;
      // 点色块会触发 Hive 真 IO（写盘 + flush）。testWidgets 的 fake async
      // 时钟不会推进真实 IO，直接在测试体里 await 会把用例挂死，所以点击与
      // flush 都放进 runAsync 里；pumpAndSettle 留在外面走测试时钟。
      await tester.runAsync(() async {
        await tester.tap(find.text(label));
        await GStorage.setting.flush();
      });
      await tester.pumpAndSettle();

      expect(Pref.customColor, target);
      expect(GStorage.setting.get(SettingBoxKey.customColor), target);
      expect(
        colorThemeTypes[Pref.customColor].color,
        colorThemeTypes[target].color,
      );
    });
  });
}

void _noop() {}

/// 当前主焦点是否落在 [container] 里面。
///
/// 不用 `Focus.of`：焦点可能挂在 InkWell 内部的 Focus 节点上，
/// 这里比较 element identity，断言的是「焦点确实在这一行 / 这个色块上」。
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

/// 主壳浏览层的最小复刻：一级 rail + 二级「我的」选项 + 齿轮入口。
///
/// 打开设置直接 `Get.toNamed('/setting')`，弹栈后 `moveTo(.content)`，
/// 与 MainApp 的 `_openTvSettings` 走同一条导航层路径。
class _BrowseShell extends StatefulWidget {
  const _BrowseShell();

  @override
  State<_BrowseShell> createState() => _BrowseShellState();
}

class _BrowseShellState extends State<_BrowseShell> {
  final _flow = TvBrowseFlow();
  final gear = TvBrowseChoiceNode();

  @override
  void initState() {
    super.initState();
    gear.selected = true;
  }

  @override
  void dispose() {
    gear.dispose();
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TvBrowseScope(
      flow: _flow,
      onSearch: _noop,
      // 真实主壳在 Material 里包 MainLayout；这里用 Scaffold 提供同样的
      // Material 祖先，避免 IconButton 的 InkResponse 在测试里无 Material 报错。
      child: Scaffold(
        body: Row(
          children: [
            TvBrowseRail(
              flow: _flow,
              destinations: const [
                TvRailDestination(
                  id: 'mine',
                  label: '我的',
                  icon: Icon(Icons.person_outline),
                ),
                TvRailDestination(
                  id: 'fav',
                  label: '收藏',
                  icon: Icon(Icons.bookmark_border),
                ),
              ],
              selectedId: 'mine',
              onSelected: (Object _) {},
              account: const SizedBox.square(dimension: 52),
              accountSelected: true,
              onAccount: _noop,
            ),
            Expanded(
              child: TvBrowsePane(
                header: const TvBrowseBar(title: '我的'),
                child: Center(
                  child: IconButton(
                    focusNode: gear,
                    tooltip: '设置',
                    onPressed: () async {
                      await Get.toNamed('/setting');
                      if (!mounted) return;
                      _flow.moveTo(.content);
                    },
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
