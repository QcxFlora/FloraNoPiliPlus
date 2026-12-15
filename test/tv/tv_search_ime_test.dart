import 'dart:io';

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/pages/search/view.dart';
import 'package:PiliPlus/pages/search/widgets/tv_pinyin_ime.dart';
import 'package:PiliPlus/pages/search/widgets/tv_search_keyboard.dart';
import 'package:PiliPlus/pages/setting/view.dart';
import 'package:PiliPlus/pages/setting/widgets/flora_setting_section.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _SearchResultProbe extends StatelessWidget {
  const _SearchResultProbe();

  @override
  Widget build(BuildContext context) {
    final keyword = Get.parameters['keyword'] ?? '';
    return Scaffold(
      body: Center(
        child: Text(
          'search-result:$keyword',
          key: const ValueKey<String>('probe-search-result'),
        ),
      ),
    );
  }
}

class _HomeProbe extends StatelessWidget {
  const _HomeProbe();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          key: const ValueKey<String>('probe-open-search'),
          onPressed: () => Get.toNamed('/search'),
          child: const Text('open-search'),
        ),
      ),
    );
  }
}

/// TV 搜索页拼音键盘的本地测试（不联网）。
///
/// 覆盖：
/// 1. 声母/韵母键位齐全，声母含「无声母」，w 声母可拼 weng，不含 ueng 键/提示/内部映射，补齐 ü 编码；
/// 2. 声韵组合按合法音节表校验，不是笛卡尔积；零声母沿用原 `spell(null, finalCode)`；
/// 3. 两步拼音：初始只展示声母，选声母后替换为韵母网格，选完韵母返回声母步；
/// 4. 「无声母」不往查询写占位，选韵母后按原零声母表拼成规范音节；
/// 5. 待选声母可返回/退格取消并保留已输入文本；
/// 6. 10 列网格的按键矩形等大、按列对齐，320 逻辑宽也不溢出；
/// 7. 单个「键盘切换」按键循环 拼音 -> 英文 QWERTY -> 数字/符号 -> 拼音，保留输入；
/// 8. 输入写入原 TextEditingController 并回调 onChange/onSubmitted；
/// 9. 真实离线词典资产加载、词频排序、候选分页展开、在线建议候选、拼音原文降级、清空和焦点恢复；
/// 10. 遥控器方向键/OK/Enter/虚拟遥控 ActivateIntent 的焦点与激活语义；
/// 11. 设置 → 常用 → 内置搜索键盘：持久化开关；关闭后 TV SearchPage
///     恢复真正可编辑 TextField（系统输入法），清空与 Back 分工不变。
void main() {
  const keyHeight = FloraTokens.buttonHeight;
  const keySpacing = FloraTokens.sp1;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await TvPinyinIme.loadDictionary();
  });

  Future<TextEditingController> pumpKeyboard(
    WidgetTester tester, {
    TextEditingController? controller,
    List<String> remoteCandidates = const <String>[],
    String? remoteCandidatesQuery,
    ValueChanged<String>? onChanged,
    VoidCallback? onSubmitted,
    Size size = const Size(720, 1400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ctrl = controller ?? TextEditingController();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFFF06292),
            brightness: Brightness.dark,
          ),
          splashFactory: NoSplash.splashFactory,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: SizedBox(
                    width: double.infinity,
                    child: TvSearchKeyboard(
                      controller: ctrl,
                      onChanged: onChanged,
                      onSubmitted: onSubmitted,
                      remoteCandidates: remoteCandidates,
                      remoteCandidatesQuery: remoteCandidatesQuery,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return ctrl;
  }

  Finder keyFinder(String id) => find.byKey(ValueKey<String>('tv-ime-key-$id'));

  Finder modeSwitchFinder() =>
      find.byKey(const ValueKey<String>('tv-ime-mode-switch'));

  Finder currentModeFinder() =>
      find.byKey(const ValueKey<String>('tv-ime-mode-current'));

  String currentMode(WidgetTester tester) =>
      tester.widget<Text>(currentModeFinder()).data!;

  Future<void> tapModeSwitch(WidgetTester tester) async {
    await tester.ensureVisible(modeSwitchFinder());
    await tester.tap(modeSwitchFinder());
    await tester.pump();
  }

  /// 单键循环到指定模式：拼音 -> 英文 QWERTY -> 数字/符号 -> 拼音。
  Future<void> cycleToMode(WidgetTester tester, String label) async {
    for (var i = 0; i < 3; i++) {
      if (currentMode(tester) == label) return;
      await tapModeSwitch(tester);
    }
    expect(currentMode(tester), label);
  }

  Finder allKeyRects() => find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith('tv-ime-key-');
  });

  Future<void> tapKey(WidgetTester tester, String id) async {
    final finder = keyFinder(id);
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
  }

  group('pinyin key set and legal syllable table', () {
    test('声母含无声母，韵母键位齐全，补齐 w 声母与 ü 编码，不提供 ueng', () {
      final initials = TvPinyinIme.initialKeys.map((e) => e.code).toSet();
      expect(
        initials,
        {
          'b', 'p', 'm', 'f', 'd', 't', 'n', 'l', 'g', 'k', 'h',
          'j', 'q', 'x', 'zh', 'ch', 'sh', 'r', 'z', 'c', 's', 'y',
          'w',
          // 零声母（无声母）
          '',
        },
      );
      // 常用教学表 23 声母 + 无声母 = 24 键。
      expect(TvPinyinIme.initialKeys, hasLength(24));
      expect(
        TvPinyinIme.initialKeys
            .where((e) => e.label == '无声母')
            .map((e) => e.code),
        [''],
      );

      final finals = TvPinyinIme.finalKeys.map((e) => e.code).toSet();
      for (final required in <String>[
        'a', 'o', 'e', 'i', 'u', 'v', 'ao', 'ou', 'iu', 'ie', 'ia',
        'ian', 'iang', 'ue', 'ua', 'uan', 'uang', 'ai', 'ei', 'ui',
        'an', 'en', 'in', 'un', 'ang', 'eng', 'ing', 'ong',
        // 补齐项
        'uo', 'uai', 'iao', 'iong', 'er', 'vn', 'van',
      ]) {
        expect(finals, contains(required), reason: '缺少韵母 $required');
      }
      // 35 个可输入韵母；ê/-i 只是语音学概念，不设无意义输入键。
      expect(TvPinyinIme.finalKeys, hasLength(35));
      expect(finals, isNot(contains('ê')));
      expect(finals, isNot(contains('-i')));
      expect(finals, isNot(contains('ueng')));
      final labels = TvPinyinIme.finalKeys.map((e) => e.label).toSet();
      expect(labels, containsAll(<String>['ü', 'üe', 'ün', 'üan']));
      expect(labels, isNot(contains('ueng')));
    });

    test('键盘源码不再包含 ueng 键、提示或内部映射', () {
      for (final path in <String>[
        'lib/pages/search/widgets/tv_pinyin_ime.dart',
        'lib/pages/search/widgets/tv_search_keyboard.dart',
      ]) {
        expect(
          File(path).readAsStringSync().contains('ueng'),
          isFalse,
          reason: '$path 不应再出现 ueng',
        );
      }
    });

    test('只接受合法声韵组合（拒绝笛卡尔积），ü 用 v 码规范化', () {
      expect(TvPinyinIme.spell('zh', 'uang'), 'zhuang');
      expect(TvPinyinIme.spell('sh', 'uai'), 'shuai');
      expect(TvPinyinIme.spell('g', 'uo'), 'guo');
      expect(TvPinyinIme.spell('j', 'iao'), 'jiao');
      expect(TvPinyinIme.spell('x', 'iong'), 'xiong');
      expect(TvPinyinIme.spell('d', 'iao'), 'diao');
      expect(TvPinyinIme.spell('l', 'ue'), 'lve');
      expect(TvPinyinIme.spell('n', 'ue'), 'nve');
      expect(TvPinyinIme.spell('l', 'v'), 'lv');
      expect(TvPinyinIme.spell('n', 'v'), 'nv');
      expect(TvPinyinIme.spell('j', 'van'), 'juan');
      expect(TvPinyinIme.spell('q', 'vn'), 'qun');
      expect(TvPinyinIme.spell('y', 'ue'), 'yue');
      expect(TvPinyinIme.spell('y', 'van'), 'yuan');

      // 零声母沿用原 spell(null, finalCode) 表，不改写规则。
      expect(TvPinyinIme.spell(null, 'er'), 'er');
      expect(TvPinyinIme.spell(null, 'uai'), 'wai');
      expect(TvPinyinIme.spell(null, 'uo'), 'wo');
      expect(TvPinyinIme.spell(null, 'ui'), 'wei');
      expect(TvPinyinIme.spell(null, 'a'), 'a');
      // ueng 键与内部映射都已移除：零声母或任何声母拼 ueng 都返回 null。
      expect(TvPinyinIme.spell(null, 'ueng'), isNull);
      expect(TvPinyinIme.spell('', 'ueng'), isNull);
      expect(TvPinyinIme.spell('w', 'ueng'), isNull);
      expect(TvPinyinIme.isValidCombination('w', 'ueng'), isFalse);
      expect(TvPinyinIme.spell('w', 'a'), 'wa');
      expect(TvPinyinIme.spell('w', 'o'), 'wo');
      expect(TvPinyinIme.spell('w', 'ai'), 'wai');
      expect(TvPinyinIme.spell('w', 'ei'), 'wei');
      expect(TvPinyinIme.spell('w', 'an'), 'wan');
      expect(TvPinyinIme.spell('w', 'en'), 'wen');
      expect(TvPinyinIme.spell('w', 'ang'), 'wang');
      expect(TvPinyinIme.spell('w', 'eng'), 'weng');
      expect(TvPinyinIme.spell('w', 'u'), 'wu');
      expect(TvPinyinIme.isValidCombination('w', 'eng'), isTrue);

      // 非法组合必须拒绝，不能把所有声母和韵母直接拼起来。
      expect(TvPinyinIme.spell('b', 'ue'), isNull);
      expect(TvPinyinIme.spell('f', 'iang'), isNull);
      expect(TvPinyinIme.spell('j', 'a'), isNull);
      expect(TvPinyinIme.spell('n', 'van'), isNull);
      expect(TvPinyinIme.spell('l', 'van'), isNull);
      expect(TvPinyinIme.spell('zh', 'er'), isNull);
      expect(TvPinyinIme.isValidCombination('b', 'iang'), isFalse);
      // w+uo 会拼出 wuo，不能与零声母 uo -> wo 重复映射。
      expect(TvPinyinIme.spell('w', 'uo'), isNull);
      expect(TvPinyinIme.isValidCombination('w', 'uo'), isFalse);
      expect(TvPinyinIme.spell('w', 'e'), isNull);
      expect(TvPinyinIme.spell('w', 'i'), isNull);
      expect(TvPinyinIme.spell('w', 'in'), isNull);
      expect(TvPinyinIme.spell('w', 'ong'), isNull);
      expect(TvPinyinIme.spell('w', 'ou'), isNull);
      // 所有声母（含 w 本身）都不能拼 ueng；w+eng 才是 weng。
      for (final initial in TvPinyinIme.initialKeys.where(
        (key) => key.code.isNotEmpty,
      )) {
        expect(
          TvPinyinIme.spell(initial.code, 'ueng'),
          isNull,
          reason: '声母 ${initial.code} 不应拼 ueng',
        );
      }
      // 无声母走原零声母表：合法的零声母韵母都有规范拼写；
      // ong 不能单独成音节，只用于声母后（如 zhong），不应在「无声母」下拼出。
      for (final finalKey in TvPinyinIme.finalKeys) {
        final spelled = TvPinyinIme.spell(null, finalKey.code);
        if (finalKey.code == 'ong') {
          expect(spelled, isNull);
          continue;
        }
        expect(spelled, isNotNull, reason: '零声母 + ${finalKey.code} 应有拼写');
        expect(spelled, isNotEmpty);
      }

      var validCount = 0;
      for (final initial in TvPinyinIme.initialKeys) {
        for (final finalKey in TvPinyinIme.finalKeys) {
          if (TvPinyinIme.isValidCombination(initial.code, finalKey.code)) {
            validCount++;
          }
        }
      }
      expect(
        validCount,
        lessThan(TvPinyinIme.initialKeys.length * TvPinyinIme.finalKeys.length),
      );
    });

    test('真实离线词典资产加载：单字/多字候选、词频排序、拼音规范化', () async {
      final dictionary = await TvPinyinIme.loadDictionary();
      expect(identical(dictionary, TvPinyinIme.loadedDictionary), isTrue);
      expect(TvPinyinIme.localEntryCount, greaterThan(50000));
      expect(dictionary.charEntryCount, greaterThan(10000));
      expect(dictionary.phraseEntryCount, greaterThan(40000));
      expect(dictionary.candidates('zhongguo').first, '中国');
      expect(dictionary.candidates('zhong').first, '中');
      expect(dictionary.candidates('lve'), contains('略'));
      expect(dictionary.candidates('weng'), contains('翁'));
      expect(dictionary.candidates('nv'), contains('女'));
      expect(dictionary.candidates('bengdiandian'), isEmpty);
      expect(TvPinyinIme.candidates('zhongguo'), contains('中国'));
      expect(TvPinyinIme.hasLocalEntry('zhongguo'), isTrue);
    });

    test('同一拼音候选按词频排序并可分页，分页之间不重复', () async {
      final dictionary = await TvPinyinIme.loadDictionary();
      final total = dictionary.candidateCount('zhong');
      expect(total, greaterThan(16));
      final first = dictionary.page('zhong', limit: 8, offset: 0);
      final second = dictionary.page('zhong', limit: 8, offset: 8);
      expect(first.items, hasLength(8));
      expect(first.items.first, '中');
      expect(first.total, total);
      expect(first.hasMore, isTrue);
      expect(second.items, hasLength(8));
      expect(second.items.first, isNot('中'));
      expect(
        first.items.toSet().intersection(second.items.toSet()),
        isEmpty,
      );
      final all = dictionary.candidates('zhong', limit: 1000);
      expect(all, hasLength(total));
      expect(all.toSet(), hasLength(total));
      expect(dictionary.page('zhong', limit: 8, offset: total).items, isEmpty);
    });
  });

  group('TV keyboard grid layout and two-step pinyin', () {
    testWidgets('初始只展示声母网格；选声母后替换为韵母网格且等大对齐', (tester) async {
      await pumpKeyboard(tester);

      void expectAligned(Size expected, int expectedRows) {
        final elements = allKeyRects().evaluate().toList();
        expect(elements, isNotEmpty);
        final rects = <Rect>[];
        for (final element in elements) {
          final box = element.renderObject! as RenderBox;
          final size = box.size;
          final topLeft = box.localToGlobal(Offset.zero);
          expect(size.width, closeTo(expected.width, 0.01));
          expect(size.height, closeTo(expected.height, 0.01));
          rects.add(Offset(topLeft.dx, topLeft.dy) & size);
        }

        final xs = rects.map((r) => r.left).toSet().toList()..sort();
        expect(xs.length, 10);
        for (var i = 1; i < xs.length; i++) {
          expect(
            xs[i] - xs[i - 1],
            closeTo(expected.width + keySpacing, 0.02),
            reason: '列间距应与固定列宽一致',
          );
        }

        final rows = <double, List<Rect>>{};
        for (final rect in rects) {
          rows.putIfAbsent(rect.top, () => <Rect>[]).add(rect);
        }
        expect(rows.length, expectedRows);
        for (final row in rows.values) {
          row.sort((a, b) => a.left.compareTo(b.left));
          expect(row.length, lessThanOrEqualTo(10));
          for (var i = 1; i < row.length; i++) {
            expect(
              row[i].left - row[i - 1].left,
              closeTo(expected.width + keySpacing, 0.02),
            );
          }
        }
      }

      // 初始拼音步：24 声母（含无声母）+ 4 操作键 = 28 键，3 + 1 = 4 行。
      expect(allKeyRects(), findsNWidgets(28));
      final keySize = tester.getSize(keyFinder('pinyin-initial-b'));
      expect(keySize.height, keyHeight);
      expectAligned(keySize, 4);
      expect(keyFinder('pinyin-initial-w'), findsOneWidget);
      expect(keyFinder('pinyin-initial-zero'), findsOneWidget);
      expect(
        find.descendant(
          of: keyFinder('pinyin-initial-zero'),
          matching: find.text('无声母'),
        ),
        findsOneWidget,
      );
      // 初始步不展示韵母网格。
      expect(keyFinder('pinyin-final-a'), findsNothing);
      expect(keyFinder('pinyin-final-ueng'), findsNothing);
      expect(
        tester
            .widget<InkWell>(keyFinder('pinyin-initial-zero'))
            .focusNode
            ?.debugLabel,
        'tv-ime-key-pinyin-initial-zero',
      );

      // 选中声母 b 后：声母网格消失，替换为 35 韵母 + 4 操作键 = 39 键，4 + 1 = 5 行。
      await tapKey(tester, 'pinyin-initial-b');
      expect(keyFinder('pinyin-initial-b'), findsNothing);
      expect(allKeyRects(), findsNWidgets(39));
      expectAligned(keySize, 5);
      expect(keyFinder('pinyin-final-uo'), findsOneWidget);
      expect(keyFinder('pinyin-final-uai'), findsOneWidget);
      expect(keyFinder('pinyin-final-iao'), findsOneWidget);
      expect(keyFinder('pinyin-final-iong'), findsOneWidget);
      expect(keyFinder('pinyin-final-er'), findsOneWidget);
      expect(keyFinder('pinyin-final-vn'), findsOneWidget);
      expect(keyFinder('pinyin-final-van'), findsOneWidget);
      // 不再提供 ueng 韵母键（w + eng 才是 weng）。
      expect(keyFinder('pinyin-final-ueng'), findsNothing);
      expect(find.text('ueng'), findsNothing);
      expect(
        find.textContaining('ueng'),
        findsNothing,
      );

      // 英文 QWERTY 模式：26 字母 + 4 操作键 = 30 个按键，3 字母行 + 1 操作行。
      await cycleToMode(tester, '英文 QWERTY');
      expect(allKeyRects(), findsNWidgets(30));
      expectAligned(keySize, 4);
      for (final letter in 'qwertyuiopasdfghjklzxcvbnm'.split('')) {
        expect(keyFinder('english-$letter'), findsOneWidget);
      }

      // 数字/符号模式：4 符号行 + 1 操作行 = 44 个按键。
      await cycleToMode(tester, '数字/符号');
      expect(allKeyRects(), findsNWidgets(44));
      expectAligned(keySize, 5);
      for (final label in <String>['0', '1', '9', '?', r'$', r'\', '|']) {
        expect(keyFinder('symbol-$label'), findsOneWidget);
      }

      // 再切回拼音，仍是初始声母步。
      await cycleToMode(tester, '拼音');
      expect(allKeyRects(), findsNWidgets(28));
      expect(keyFinder('pinyin-initial-b'), findsOneWidget);
      expect(keyFinder('pinyin-final-a'), findsNothing);
    });

    testWidgets('320 逻辑宽度下按键仍等大无溢出', (tester) async {
      await pumpKeyboard(tester, size: const Size(320, 1280));
      expect(tester.takeException(), isNull);
      final elements = allKeyRects().evaluate().toList();
      expect(elements, hasLength(28));
      final sizes = elements
          .map((e) => (e.renderObject! as RenderBox).size)
          .toSet();
      expect(sizes, hasLength(1));
      final size = sizes.single;
      expect(size.height, keyHeight);
      expect(size.width, greaterThan(20));
      expect(tester.takeException(), isNull);

      // 韵母步同样等大无溢出。
      await tapKey(tester, 'pinyin-initial-b');
      final finalElements = allKeyRects().evaluate().toList();
      expect(finalElements, hasLength(39));
      final finalSizes = finalElements
          .map((e) => (e.renderObject! as RenderBox).size)
          .toSet();
      expect(finalSizes, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  });

  group('mode switching', () {
    testWidgets('单个「键盘切换」按键循环三种模式，显示当前模式并保留输入', (
      tester,
    ) async {
      final controller = TextEditingController();
      await pumpKeyboard(tester, controller: controller);

      // 只有一个显眼的键盘切换按键，不再保留旧的三个独立模式选项。
      expect(modeSwitchFinder(), findsOneWidget);
      expect(find.text('键盘切换'), findsOneWidget);
      expect(currentMode(tester), '拼音');
      expect(
        find.byKey(const ValueKey<String>('tv-ime-mode-pinyin')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('tv-ime-mode-english')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('tv-ime-mode-symbols')),
        findsNothing,
      );
      expect(keyFinder('pinyin-initial-zh'), findsOneWidget);
      expect(keyFinder('english-q'), findsNothing);
      expect(keyFinder('symbol-1'), findsNothing);

      await tapKey(tester, 'pinyin-initial-n');
      await tapKey(tester, 'pinyin-final-i');
      expect(controller.text, 'ni');

      await tapModeSwitch(tester);
      expect(currentMode(tester), '英文 QWERTY');
      expect(keyFinder('pinyin-initial-zh'), findsNothing);
      expect(keyFinder('english-q'), findsOneWidget);
      expect(keyFinder('symbol-1'), findsNothing);
      expect(controller.text, 'ni');

      await tapModeSwitch(tester);
      expect(currentMode(tester), '数字/符号');
      expect(keyFinder('english-q'), findsNothing);
      expect(keyFinder('symbol-1'), findsOneWidget);
      expect(controller.text, 'ni');

      await tapModeSwitch(tester);
      expect(currentMode(tester), '拼音');
      expect(keyFinder('pinyin-initial-zh'), findsOneWidget);
      expect(keyFinder('symbol-1'), findsNothing);
      expect(controller.text, 'ni');

      // 单次 OK 按顺序循环，切换后继续输入保留原查询。
      await cycleToMode(tester, '英文 QWERTY');
      await tapKey(tester, 'english-h');
      await tapKey(tester, 'english-a');
      await tapKey(tester, 'english-o');
      expect(controller.text, 'nihao');
    });
  });

  group('input goes through original controller and submit', () {
    testWidgets('两步拼音维护 composition，候选写回 controller，原文可直接 submit', (
      tester,
    ) async {
      final controller = TextEditingController();
      final changes = <String>[];
      var submits = 0;
      await pumpKeyboard(
        tester,
        controller: controller,
        onChanged: changes.add,
        onSubmitted: () => submits++,
      );

      // 初始焦点落在键盘网格按键上（页面内键盘，不依赖宿主软键盘）。
      final initialFocus = FocusManager.instance.primaryFocus;
      expect(initialFocus, isNotNull);
      expect(initialFocus!.debugLabel, startsWith('tv-ime-key-'));

      // 初始步只有声母，选 zh 前查询为空；选 zh 后替换为韵母网格，焦点迁移到韵母。
      await tapKey(tester, 'pinyin-initial-zh');
      expect(controller.text, isEmpty);
      expect(changes, isEmpty);
      expect(keyFinder('pinyin-initial-zh'), findsNothing);
      expect(keyFinder('pinyin-final-ong'), findsOneWidget);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'tv-ime-key-pinyin-final-a',
      );

      // 选 ong -> zhong，回到声母步；写入原 controller 并触发原 onChange。
      await tapKey(tester, 'pinyin-final-ong');
      expect(controller.text, 'zhong');
      expect(changes.last, 'zhong');
      expect(keyFinder('pinyin-initial-zh'), findsOneWidget);
      expect(keyFinder('pinyin-final-ong'), findsNothing);
      expect(find.text('离线词典候选（非完整词库）'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-local-中')),
        findsOneWidget,
      );
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'tv-ime-key-pinyin-initial-zh',
      );

      // 继续 g + uo -> zhongguo，命中本地词“中国”。
      await tapKey(tester, 'pinyin-initial-g');
      await tapKey(tester, 'pinyin-final-uo');
      expect(controller.text, 'zhongguo');
      expect(changes.last, 'zhongguo');
      final chinaCandidate = find.byKey(
        const ValueKey<String>('tv-ime-candidate-local-中国'),
      );
      expect(chinaCandidate, findsOneWidget);
      await tester.ensureVisible(chinaCandidate);
      await tester.tap(chinaCandidate);
      await tester.pump();
      expect(controller.text, '中国');
      expect(changes.last, '中国');

      // 候选点选后焦点回到键盘网格，而不是消失。
      await tester.pump();
      final afterCandidateFocus = FocusManager.instance.primaryFocus;
      expect(afterCandidateFocus, isNotNull);
      expect(afterCandidateFocus!.debugLabel, startsWith('tv-ime-key-'));

      // 非法组合 b + üe 被拒绝：不改变 query，仍停在韵母步可重选或返回。
      await tapKey(tester, 'pinyin-initial-b');
      await tapKey(tester, 'pinyin-final-ue');
      expect(controller.text, '中国');
      expect(
        find.byKey(const ValueKey<String>('tv-ime-feedback')),
        findsOneWidget,
      );
      expect(keyFinder('pinyin-final-ue'), findsOneWidget);
      expect(keyFinder('pinyin-initial-b'), findsNothing);
      expect(find.text('退回声母'), findsOneWidget);
      await tapKey(tester, 'action-backspace');
      expect(controller.text, '中国');
      expect(keyFinder('pinyin-initial-b'), findsOneWidget);
      expect(keyFinder('pinyin-final-ue'), findsNothing);

      // 清空：controller 清空，onChange 收到空串，焦点仍在键盘。
      await tapKey(tester, 'action-clear');
      expect(controller.text, '');
      expect(changes.last, '');
      await tester.pump();
      final afterClearFocus = FocusManager.instance.primaryFocus;
      expect(afterClearFocus, isNotNull);
      expect(afterClearFocus!.debugLabel, startsWith('tv-ime-key-'));

      // 无候选时保留拼音原文，搜索键走真实 onSubmitted（原 submit）。
      await tapKey(tester, 'pinyin-initial-b');
      await tapKey(tester, 'pinyin-final-eng');
      await tapKey(tester, 'pinyin-initial-d');
      await tapKey(tester, 'pinyin-final-ian');
      await tapKey(tester, 'pinyin-initial-d');
      await tapKey(tester, 'pinyin-final-ian');
      expect(controller.text, 'bengdiandian');
      expect(find.text('离线词典候选（非完整词库）'), findsNothing);
      expect(find.text('暂无候选，可直接按拼音原文搜索'), findsOneWidget);
      await tapKey(tester, 'action-search');
      expect(submits, 1);
      expect(controller.text, 'bengdiandian');
    });

    testWidgets('「无声母」不写占位，选韵母走原零声母表拼成规范音节，无 ueng 键', (
      tester,
    ) async {
      final controller = TextEditingController();
      await pumpKeyboard(tester, controller: controller);

      // 初始步只有声母，无声母在声母网格内，提示里也不出现 ueng。
      expect(keyFinder('pinyin-initial-zero'), findsOneWidget);
      expect(keyFinder('pinyin-final-ueng'), findsNothing);
      expect(find.textContaining('ueng'), findsNothing);
      await tapKey(tester, 'pinyin-initial-zero');
      // 选了无声母但还没选韵母：查询仍为空，不能写入占位符。
      expect(controller.text, isEmpty);
      expect(keyFinder('pinyin-initial-zero'), findsNothing);
      expect(keyFinder('pinyin-final-ueng'), findsNothing);
      expect(find.textContaining('ueng'), findsNothing);
      expect(
        find.textContaining('当前声母：无声母'),
        findsOneWidget,
      );

      // 无声母 + a -> a；无声母 + u -> wu。
      await tapKey(tester, 'pinyin-final-a');
      expect(controller.text, 'a');
      expect(keyFinder('pinyin-initial-zero'), findsOneWidget);
      expect(keyFinder('pinyin-final-a'), findsNothing);

      await tapKey(tester, 'action-clear');
      await tapKey(tester, 'pinyin-initial-zero');
      expect(controller.text, isEmpty);
      await tapKey(tester, 'pinyin-final-u');
      expect(controller.text, 'wu');
    });

    testWidgets('待选声母可退回/删除并保留已输入文本', (tester) async {
      final controller = TextEditingController();
      await pumpKeyboard(tester, controller: controller);

      await tapKey(tester, 'pinyin-initial-n');
      await tapKey(tester, 'pinyin-final-i');
      expect(controller.text, 'ni');

      // 进入韵母步后，用「返回/退格」取消待选声母：不删除已输入的 ni。
      await tapKey(tester, 'pinyin-initial-zh');
      expect(controller.text, 'ni');
      expect(keyFinder('pinyin-final-ong'), findsOneWidget);
      await tapKey(tester, 'action-backspace');
      expect(controller.text, 'ni');
      expect(keyFinder('pinyin-initial-zh'), findsOneWidget);
      expect(keyFinder('pinyin-final-ong'), findsNothing);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'tv-ime-key-pinyin-initial-zh',
      );

      // 物理退格键同样取消待选声母，保留已输入文本并回到声母步。
      await tapKey(tester, 'pinyin-initial-ch');
      expect(controller.text, 'ni');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(controller.text, 'ni');
      expect(keyFinder('pinyin-initial-ch'), findsOneWidget);
      expect(keyFinder('pinyin-final-a'), findsNothing);
    });

    testWidgets('外部真实改文本会取消待选声母，纯 selection 变化不打断', (tester) async {
      final controller = TextEditingController(text: 'abc');
      await pumpKeyboard(tester, controller: controller);

      await tapKey(tester, 'pinyin-initial-b');
      expect(keyFinder('pinyin-final-a'), findsOneWidget);

      // 纯 selection 变化不打断待选声母。
      controller.selection = const TextSelection.collapsed(offset: 1);
      await tester.pump();
      expect(keyFinder('pinyin-final-a'), findsOneWidget);
      expect(keyFinder('pinyin-initial-b'), findsNothing);

      // 同一 controller 的真实文本变化取消待选声母，回到声母步。
      controller.text = 'xyz';
      await tester.pump();
      expect(controller.text, 'xyz');
      expect(keyFinder('pinyin-initial-b'), findsOneWidget);
      expect(keyFinder('pinyin-final-a'), findsNothing);
    });

    testWidgets('w 声母可输入 weng，w+uo 被拒绝，无 ueng 键，候选来自离线词典', (
      tester,
    ) async {
      final controller = TextEditingController();
      await pumpKeyboard(tester, controller: controller);

      expect(find.textContaining('ueng'), findsNothing);
      // w + eng -> weng（w 声母走自身合法音节表）。
      await tapKey(tester, 'pinyin-initial-w');
      expect(keyFinder('pinyin-final-ueng'), findsNothing);
      expect(find.textContaining('ueng'), findsNothing);
      await tapKey(tester, 'pinyin-final-eng');
      expect(controller.text, 'weng');
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-local-翁')),
        findsOneWidget,
      );

      // 无声母也没有 ueng 键：选 eng 得到零声母规范拼写 eng，不是 weng。
      await tapKey(tester, 'action-clear');
      await tapKey(tester, 'pinyin-initial-zero');
      expect(controller.text, isEmpty);
      expect(keyFinder('pinyin-final-ueng'), findsNothing);
      await tapKey(tester, 'pinyin-final-eng');
      expect(controller.text, 'eng');

      // w + uo 不是合法音节，不能重复零声母 uo -> wo 的映射。
      await tapKey(tester, 'action-clear');
      await tapKey(tester, 'pinyin-initial-w');
      await tapKey(tester, 'pinyin-final-uo');
      expect(controller.text, '');
      expect(
        find.byKey(const ValueKey<String>('tv-ime-feedback')),
        findsOneWidget,
      );
      // 被标禁的韵母仍保持焦点可达，可退回重选。
      expect(keyFinder('pinyin-final-uo'), findsOneWidget);
    });

    testWidgets('离线词典同一拼音候选可分页展开并选中后续页候选', (tester) async {
      final controller = TextEditingController();
      final changes = <String>[];
      await pumpKeyboard(
        tester,
        controller: controller,
        onChanged: changes.add,
      );

      await tapKey(tester, 'pinyin-initial-zh');
      await tapKey(tester, 'pinyin-final-ong');
      expect(controller.text, 'zhong');
      expect(find.text('离线词典候选（非完整词库）'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-local-中')),
        findsOneWidget,
      );

      final pageLabelFinder = find.byKey(
        const ValueKey<String>('tv-ime-local-page'),
      );
      expect(pageLabelFinder, findsOneWidget);
      final firstPageLabel = tester.widget<Text>(pageLabelFinder).data;
      expect(firstPageLabel, contains('共'));
      final nextFinder = find.byKey(
        const ValueKey<String>('tv-ime-candidate-local-next'),
      );
      expect(nextFinder, findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-local-prev')),
        findsNothing,
      );

      List<String> localChipLabels() {
        final chips = find.byWidgetPredicate((widget) {
          final key = widget.key;
          return key is ValueKey<String> &&
              key.value.startsWith('tv-ime-candidate-local-') &&
              key.value != 'tv-ime-candidate-local-prev' &&
              key.value != 'tv-ime-candidate-local-next';
        });
        return chips
            .evaluate()
            .map(
              (element) => (element.widget.key! as ValueKey<String>).value
                  .substring('tv-ime-candidate-local-'.length),
            )
            .toList();
      }

      final firstPage = localChipLabels();
      expect(firstPage, hasLength(8));
      expect(firstPage, contains('中'));

      await tester.ensureVisible(nextFinder);
      await tester.tap(nextFinder);
      await tester.pump();

      final secondPageLabel = tester.widget<Text>(pageLabelFinder).data;
      expect(secondPageLabel, isNot(firstPageLabel));
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-local-prev')),
        findsOneWidget,
      );
      final secondPage = localChipLabels();
      expect(secondPage, hasLength(8));
      expect(secondPage.toSet().intersection(firstPage.toSet()), isEmpty);
      expect(secondPage, isNot(contains('中')));

      final target = secondPage.first;
      final targetFinder = find.byKey(
        ValueKey<String>('tv-ime-candidate-local-$target'),
      );
      await tester.ensureVisible(targetFinder);
      await tester.tap(targetFinder);
      await tester.pump();
      expect(controller.text, target);
      expect(changes.last, target);
    });

    testWidgets('在线搜索建议中的汉字候选可替换查询，非汉字建议不冒充转字', (
      tester,
    ) async {
      final controller = TextEditingController();
      final changes = <String>[];
      await pumpKeyboard(
        tester,
        controller: controller,
        onChanged: changes.add,
        remoteCandidates: const <String>['中国', '中文', 'zhongguo'],
      );

      await tapKey(tester, 'pinyin-initial-zh');
      await tapKey(tester, 'pinyin-final-ong');
      expect(controller.text, 'zhong');

      expect(find.text('搜索建议'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-remote-中国')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-remote-zhongguo')),
        findsNothing,
      );

      final remoteChina = find.byKey(
        const ValueKey<String>('tv-ime-candidate-remote-中国'),
      );
      await tester.ensureVisible(remoteChina);
      await tester.tap(remoteChina);
      await tester.pump();
      expect(controller.text, '中国');
      expect(changes.last, '中国');

      // 搜索键仍走真实 onSubmitted。
      await tapKey(tester, 'action-search');
      expect(controller.text, '中国');
    });

    testWidgets('英文 QWERTY 与数字/符号盘把字符写入同一个 controller', (
      tester,
    ) async {
      final controller = TextEditingController();
      final changes = <String>[];
      await pumpKeyboard(
        tester,
        controller: controller,
        onChanged: changes.add,
      );

      await cycleToMode(tester, '英文 QWERTY');
      for (final letter in 'qwerty'.split('')) {
        await tapKey(tester, 'english-$letter');
      }
      expect(controller.text, 'qwerty');
      expect(changes.last, 'qwerty');

      await tapKey(tester, 'action-backspace');
      expect(controller.text, 'qwert');

      await tapKey(tester, 'action-clear');
      expect(controller.text, '');

      await cycleToMode(tester, '数字/符号');
      await tapKey(tester, 'symbol-1');
      await tapKey(tester, 'symbol-2');
      await tapKey(tester, 'symbol-3');
      await tapKey(tester, r'symbol-$');
      expect(controller.text, '123\$');
      expect(changes.last, '123\$');

      await tapKey(tester, 'action-space');
      expect(controller.text, '123\$ ');
    });

    testWidgets('切换模式保留已输入的拼音原文，不偷偷丢弃 query', (tester) async {
      final controller = TextEditingController();
      await pumpKeyboard(tester, controller: controller);

      await tapKey(tester, 'pinyin-initial-n');
      await tapKey(tester, 'pinyin-final-i');
      expect(controller.text, 'ni');

      await cycleToMode(tester, '英文 QWERTY');
      expect(controller.text, 'ni');

      await tapKey(tester, 'english-h');
      await tapKey(tester, 'english-a');
      await tapKey(tester, 'english-o');
      expect(controller.text, 'nihao');
    });
  });

  group('DPAD remote navigation', () {
    String? focusedLabel() => FocusManager.instance.primaryFocus?.debugLabel;

    Future<void> pressKey(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }

    /// 焦点是否落在 [finder] 命中的控件（或其子树）上。
    bool focusedIn(WidgetTester tester, Finder finder) {
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) return false;
      final expected = finder.evaluate().toSet();
      if (expected.contains(focused)) return true;
      var found = false;
      focused.visitAncestorElements((element) {
        if (!expected.contains(element)) return true;
        found = true;
        return false;
      });
      return found;
    }

    testWidgets('方向键只移焦：不写查询、不切模式、不显示韵母', (tester) async {
      final controller = TextEditingController();
      final changes = <String>[];
      await pumpKeyboard(
        tester,
        controller: controller,
        onChanged: changes.add,
      );

      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-b');
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-p');
      expect(controller.text, isEmpty);
      expect(changes, isEmpty);

      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-j');
      expect(controller.text, isEmpty);
      expect(keyFinder('pinyin-initial-zh'), findsOneWidget);
      expect(keyFinder('pinyin-final-a'), findsNothing);
      expect(currentMode(tester), '拼音');

      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-h');
      expect(controller.text, isEmpty);
      expect(changes, isEmpty);
    });

    testWidgets('select 单键循环模式，enter 输入字符', (tester) async {
      final controller = TextEditingController();
      final changes = <String>[];
      await pumpKeyboard(
        tester,
        controller: controller,
        onChanged: changes.add,
      );

      // b 正上方是「键盘切换」按键；按 OK 单次切到英文 QWERTY。
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedLabel(), 'tv-ime-mode-switch');
      expect(currentMode(tester), '拼音');
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(keyFinder('english-q'), findsOneWidget);
      expect(keyFinder('pinyin-initial-b'), findsNothing);
      expect(controller.text, isEmpty);
      expect(currentMode(tester), '英文 QWERTY');
      expect(focusedLabel(), 'tv-ime-mode-switch');

      // 焦点仍在切换键，可继续再按 OK 切到数字/符号。
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(currentMode(tester), '数字/符号');
      expect(keyFinder('symbol-1'), findsOneWidget);
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(currentMode(tester), '拼音');
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(currentMode(tester), '英文 QWERTY');

      // 下移进入 QWERTY，enter 输入当前高亮字符。
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      final first = focusedLabel()!;
      expect(first, startsWith('tv-ime-key-english-'));
      final firstLetter = first.substring('tv-ime-key-english-'.length);
      expect(firstLetter, hasLength(1));

      await pressKey(tester, LogicalKeyboardKey.enter);
      expect(controller.text, firstLetter);
      expect(changes.last, firstLetter);

      // 右移到下一个字母再按 OK，证明移动本身不输入、OK 才输入。
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      final second = focusedLabel()!;
      expect(second, startsWith('tv-ime-key-english-'));
      expect(second, isNot(first));
      final secondLetter = second.substring('tv-ime-key-english-'.length);
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(controller.text, firstLetter + secondLetter);
      expect(changes.last, firstLetter + secondLetter);
    });

    testWidgets('方向键穿梭声母/韵母/操作区，OK 上屏并返回声母步', (tester) async {
      final controller = TextEditingController();
      await pumpKeyboard(tester, controller: controller);

      // 声母区下移，OK 选中 b 后自动切到韵母区并移焦。
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-h');
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-s');
      await pressKey(tester, LogicalKeyboardKey.arrowUp);

      // 回到 b 所在顶行：上移到 b，再上移到键盘切换键，下移回 b。
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-b');
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedLabel(), 'tv-ime-mode-switch');
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-b');
      await pressKey(tester, LogicalKeyboardKey.select);
      await tester.pump();
      expect(focusedLabel(), 'tv-ime-key-pinyin-final-a');
      expect(controller.text, isEmpty);

      // 韵母共 4 行，从 a 下移 4 次到操作行的「退回声母」。
      for (var i = 0; i < 4; i++) {
        await pressKey(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(focusedLabel(), 'tv-ime-key-action-backspace');
      await pressKey(tester, LogicalKeyboardKey.select);
      await tester.pump();
      expect(controller.text, isEmpty);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-b');

      // 再选一次 b + a，OK 拼出声母韵母并回到声母步。
      await pressKey(tester, LogicalKeyboardKey.select);
      await tester.pump();
      expect(focusedLabel(), 'tv-ime-key-pinyin-final-a');
      await pressKey(tester, LogicalKeyboardKey.select);
      await tester.pump();
      expect(controller.text, 'ba');
      expect(keyFinder('pinyin-initial-a'), findsNothing);
      expect(keyFinder('pinyin-initial-b'), findsOneWidget);
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-b');
    });

    testWidgets('网格切换后虚拟遥控 ActivateIntent 可选中当前焦点键', (tester) async {
      final controller = TextEditingController();
      await pumpKeyboard(tester, controller: controller);

      // 选中 zh：焦点应迁移到韵母网格，而不是丢在已移除的声母节点上。
      await tapKey(tester, 'pinyin-initial-zh');
      await tester.pump();
      expect(focusedLabel(), 'tv-ime-key-pinyin-final-a');

      // 虚拟遥控（TvRemoteTestHost）直接对当前焦点调用 ActivateIntent。
      final context = FocusManager.instance.primaryFocus!.context!;
      expect(Actions.maybeFind<ActivateIntent>(context), isNotNull);
      Actions.invoke(context, const ActivateIntent());
      await tester.pump();
      expect(controller.text, 'zha');
      expect(focusedLabel(), 'tv-ime-key-pinyin-initial-zh');

      // 声母步上再通过同一个 ActivateIntent 选中「无声母」。
      await tapKey(tester, 'pinyin-initial-zero');
      await tester.pump();
      // 焦点在韵母 a；直接激活它 => 无声母 + a = a。
      final finalContext = FocusManager.instance.primaryFocus!.context!;
      Actions.invoke(finalContext, const ActivateIntent());
      await tester.pump();
      expect(controller.text, 'zhaa');
    });

    testWidgets('方向键进入候选区，OK 选中候选', (tester) async {
      final controller = TextEditingController();
      final changes = <String>[];
      await pumpKeyboard(
        tester,
        controller: controller,
        onChanged: changes.add,
        remoteCandidates: const <String>['中国', '中文'],
        remoteCandidatesQuery: 'zhong',
      );

      await tapKey(tester, 'pinyin-initial-zh');
      await tapKey(tester, 'pinyin-final-ong');
      expect(controller.text, 'zhong');

      final remoteChina = find.byKey(
        const ValueKey<String>('tv-ime-candidate-remote-中国'),
      );
      expect(remoteChina, findsOneWidget);
      final candidateChips = find.byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<String> &&
            key.value.startsWith('tv-ime-candidate-');
      });

      // 从声母网格向上进入组合候选区；本地候选在上，在线建议在其上方。
      var reachedCandidate = false;
      for (var i = 0; i < 8; i++) {
        await pressKey(tester, LogicalKeyboardKey.arrowUp);
        if (focusedIn(tester, candidateChips)) {
          reachedCandidate = true;
          break;
        }
      }
      expect(reachedCandidate, isTrue, reason: '方向键应能从声母网格进入候选区');

      // 再上移到在线建议区；焦点会落在横向最近的在线候选上。
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedLabel(), startsWith('candidate-remote-'));
      if (!focusedIn(tester, remoteChina)) {
        await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      }
      expect(focusedIn(tester, remoteChina), isTrue);

      await pressKey(tester, LogicalKeyboardKey.enter);
      expect(controller.text, '中国');
      expect(changes.last, '中国');
    });

    testWidgets('composition 变化后旧在线建议隐藏，本地候选仍按当前拼音给出', (
      tester,
    ) async {
      final controller = TextEditingController();
      await pumpKeyboard(
        tester,
        controller: controller,
        remoteCandidates: const <String>['中国', '中文'],
        remoteCandidatesQuery: 'zhong',
      );

      await tapKey(tester, 'pinyin-initial-zh');
      await tapKey(tester, 'pinyin-final-ong');
      expect(controller.text, 'zhong');
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-remote-中国')),
        findsOneWidget,
      );

      // 继续输入 guo：在线建议还属于 zhong，不得继续作为当前候选展示。
      await tapKey(tester, 'pinyin-initial-g');
      await tapKey(tester, 'pinyin-final-uo');
      expect(controller.text, 'zhongguo');
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-remote-中国')),
        findsNothing,
      );
      expect(find.text('搜索建议'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('tv-ime-candidate-local-中国')),
        findsOneWidget,
      );
    });
  });

  group('SearchPage TV integration and settings', () {
    late Directory tempDir;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      tempDir = await Directory.systemTemp.createTemp('tv_search_ime_page_');
      appSupportDirPath = tempDir.path;
      await GStorage.init();
      Get.testMode = true;
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
      Get.testMode = true;
      // 关闭联网的推荐/搜索建议，测试只走本地键盘与真实 submit 路由。
      await GStorage.setting.put(SettingBoxKey.enableHotKey, false);
      await GStorage.setting.put(SettingBoxKey.enableSearchRcmd, false);
      await GStorage.setting.put(SettingBoxKey.searchSuggestion, false);
      await GStorage.setting.put(SettingBoxKey.recordSearchHistory, false);
      await GStorage.setting.put(SettingBoxKey.tvSearchBuiltinKeyboard, true);
    });

    tearDown(() async {
      await GStorage.setting.put(SettingBoxKey.tvSearchBuiltinKeyboard, true);
      Get.reset();
    });

    ThemeData tvTheme() => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFF06292),
        brightness: Brightness.dark,
      ),
      splashFactory: NoSplash.splashFactory,
    );

    Future<void> pumpSearchPage(
      WidgetTester tester, {
      String initialRoute = '/',
      required List<GetPage> pages,
    }) async {
      tester.view.physicalSize = const Size(720, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        GetMaterialApp(
          theme: tvTheme(),
          initialRoute: initialRoute,
          getPages: pages,
        ),
      );
      await tester.pump();
    }

    testWidgets('TV 设置 → 常用 → 内置搜索键盘：默认开启，点击写盘并持久化', (
      tester,
    ) async {
      // 删除旧值回到默认开启。Hive 写盘要在真实异步区域完成，否则 widget
      // 测试的 FakeAsync 会让 `await box.delete` 一直挂起。
      await tester.runAsync(() async {
        await GStorage.setting.delete(SettingBoxKey.tvSearchBuiltinKeyboard);
      });
      expect(Pref.tvSearchBuiltinKeyboard, isTrue);

      tester.view.physicalSize = const Size(1280, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        GetMaterialApp(theme: tvTheme(), home: const SettingPage()),
      );
      await tester.pumpAndSettle();

      expect(find.text('常用'), findsOneWidget);
      expect(find.text('高级设置'), findsOneWidget);
      final rowFinder = find.byKey(
        const ValueKey<String>('tv-setting-builtin-keyboard'),
      );
      expect(rowFinder, findsOneWidget);
      expect(find.text('内置搜索键盘'), findsOneWidget);
      expect(find.text('搜索时使用 Flora 键盘'), findsOneWidget);
      expect(
        tester
            .widget<FloraSettingToggle>(
              find.descendant(
                of: rowFinder,
                matching: find.byType(FloraSettingToggle),
              ),
            )
            .value,
        isTrue,
      );

      // 点击该行直接切换，写盘到现有 GStorage.setting。
      // 点击会触发 Hive 真 IO；必须在真实异步区里发起并 flush，否则 FakeAsync
      // 下 Future 不完成，pump/pumpAndSettle 留在测试时钟里。
      await tester.ensureVisible(rowFinder);
      await tester.runAsync(() async {
        await tester.tap(rowFinder);
        await GStorage.setting.flush();
      });
      await tester.pumpAndSettle();
      expect(
        GStorage.setting.get(SettingBoxKey.tvSearchBuiltinKeyboard),
        isFalse,
      );
      expect(Pref.tvSearchBuiltinKeyboard, isFalse);
      expect(find.text('搜索时使用系统输入法'), findsOneWidget);

      // 再点一次恢复开启。
      await tester.runAsync(() async {
        await tester.tap(rowFinder);
        await GStorage.setting.flush();
      });
      await tester.pumpAndSettle();
      expect(
        GStorage.setting.get(SettingBoxKey.tvSearchBuiltinKeyboard),
        isTrue,
      );
      expect(Pref.tvSearchBuiltinKeyboard, isTrue);
      expect(find.text('搜索时使用 Flora 键盘'), findsOneWidget);
    });

    testWidgets('TV SearchPage 初始只显示声母，两步拼音写入原 controller 并走真实 submit', (
      tester,
    ) async {
      await pumpSearchPage(
        tester,
        pages: [
          GetPage(name: '/', page: () => const SearchPage()),
          GetPage(
            name: '/searchResult',
            page: () => const _SearchResultProbe(),
          ),
        ],
      );

      // TV 下没有 TextField，输入完全来自页面内键盘（不唤起宿主软键盘）。
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TvSearchKeyboard), findsOneWidget);
      expect(keyFinder('pinyin-final-ong'), findsNothing);

      // 初始声母步：选 zh 后才替换显示韵母网格。
      await tapKey(tester, 'pinyin-initial-zh');
      expect(keyFinder('pinyin-initial-zh'), findsNothing);
      expect(keyFinder('pinyin-final-ong'), findsOneWidget);
      await tapKey(tester, 'pinyin-final-ong');
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey<String>('tv-search-query-display')),
            )
            .data,
        'zhong',
      );
      expect(keyFinder('pinyin-initial-zh'), findsOneWidget);

      // 不选候选、直接按“搜索”，走原 SSearchController.submit 跳到结果页，
      // 查询词就是拼音原文（无完整中文转换时的合理降级）。
      await tapKey(tester, 'action-search');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('probe-search-result')),
        findsOneWidget,
      );
      expect(find.text('search-result:zhong'), findsOneWidget);
    });

    testWidgets('TV SearchPage 遥控方向键移焦、单键切模式、OK 输入并走真实 submit', (tester) async {
      await pumpSearchPage(
        tester,
        pages: [
          GetPage(name: '/', page: () => const SearchPage()),
          GetPage(
            name: '/searchResult',
            page: () => const _SearchResultProbe(),
          ),
        ],
      );

      expect(find.byType(TextField), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'tv-ime-key-pinyin-initial-b',
      );

      String? label() => FocusManager.instance.primaryFocus?.debugLabel;
      String queryText() => tester
          .widget<Text>(
            find.byKey(const ValueKey<String>('tv-search-query-display')),
          )
          .data!;

      // 右移只移焦，不写查询。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(label(), 'tv-ime-key-pinyin-initial-p');
      expect(queryText(), '用下方键盘输入拼音 / 英文 / 符号');

      // 上移进「键盘切换」，单次 OK 切到英文 QWERTY。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(label(), 'tv-ime-mode-switch');
      expect(currentMode(tester), '拼音');
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(currentMode(tester), '英文 QWERTY');
      expect(
        find.byKey(const ValueKey<String>('tv-ime-key-english-q')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('tv-ime-key-pinyin-initial-b')),
        findsNothing,
      );

      // 下移进入 QWERTY，Enter 输入当前高亮字母。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      final focused = label()!;
      expect(focused, startsWith('tv-ime-key-english-'));
      final letter = focused.substring('tv-ime-key-english-'.length);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(queryText(), letter);

      // 键盘搜索键走真实 SSearchController.submit。
      await tapKey(tester, 'action-search');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('probe-search-result')),
        findsOneWidget,
      );
      expect(find.text('search-result:$letter'), findsOneWidget);
    });

    testWidgets('TV 工具栏清空只清查询，不触发路由返回；UID 与真实搜索保持', (
      tester,
    ) async {
      await pumpSearchPage(
        tester,
        pages: [
          GetPage(name: '/', page: () => const _HomeProbe()),
          GetPage(name: '/search', page: () => const SearchPage()),
          GetPage(
            name: '/searchResult',
            page: () => const _SearchResultProbe(),
          ),
        ],
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('probe-open-search')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);

      // 纯数字输入后 UID 按钮出现。
      await cycleToMode(tester, '数字/符号');
      await tapKey(tester, 'symbol-1');
      await tapKey(tester, 'symbol-2');
      await tapKey(tester, 'symbol-3');
      expect(find.byIcon(Icons.person_outline), findsOneWidget);

      final display = find.byKey(
        const ValueKey<String>('tv-search-query-display'),
      );
      String queryText() => tester.widget<Text>(display).data!;
      expect(queryText(), '123');

      // 有内容时清空：只清 query 与 UID 状态，留在搜索页。
      await tester.tap(find.byTooltip('清空'));
      await tester.pumpAndSettle();
      expect(queryText(), '用下方键盘输入拼音 / 英文 / 符号');
      expect(find.byIcon(Icons.person_outline), findsNothing);
      expect(find.byType(SearchPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('probe-open-search')),
        findsNothing,
      );

      // 空查询再按一次：旧实现会走 onClear -> Get.back()，必须仍是搜索页。
      await tester.tap(find.byTooltip('清空'));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('probe-open-search')),
        findsNothing,
      );

      // 清空后真实搜索仍可用。
      await cycleToMode(tester, '英文 QWERTY');
      await tapKey(tester, 'english-q');
      await tapKey(tester, 'english-w');
      await tapKey(tester, 'action-search');
      await tester.pumpAndSettle();
      expect(find.text('search-result:qw'), findsOneWidget);

      // 遥控 Back 路由保留：结果页 -> 搜索页 -> 首页。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('probe-open-search')),
        findsOneWidget,
      );
    });

    testWidgets('TV 工具栏清空空查询时取消待选声母/韵母步，不写占位也不返回', (
      tester,
    ) async {
      await pumpSearchPage(
        tester,
        pages: [
          GetPage(name: '/', page: () => const _HomeProbe()),
          GetPage(name: '/search', page: () => const SearchPage()),
        ],
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('probe-open-search')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);

      // 空查询待选声母：进入韵母步但 query 仍为空、无占位文本。
      await tapKey(tester, 'pinyin-initial-zh');
      expect(keyFinder('pinyin-final-ong'), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey<String>('tv-search-query-display')),
            )
            .data,
        '用下方键盘输入拼音 / 英文 / 符号',
      );

      // 工具栏清空：取消半个音节，回到声母步，留在搜索页。
      await tester.tap(find.byTooltip('清空'));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      expect(keyFinder('pinyin-initial-zh'), findsOneWidget);
      expect(keyFinder('pinyin-final-ong'), findsNothing);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey<String>('tv-search-query-display')),
            )
            .data,
        '用下方键盘输入拼音 / 英文 / 符号',
      );
      expect(
        find.byKey(const ValueKey<String>('probe-open-search')),
        findsNothing,
      );
    });

    testWidgets('关闭内置搜索键盘后 TV SearchPage 使用系统 TextField，清空不误 Back，Back 正常弹栈', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await GStorage.setting.put(
          SettingBoxKey.tvSearchBuiltinKeyboard,
          false,
        );
        await GStorage.setting.flush();
      });
      expect(Pref.tvSearchBuiltinKeyboard, isFalse);

      await pumpSearchPage(
        tester,
        pages: [
          GetPage(name: '/', page: () => const _HomeProbe()),
          GetPage(name: '/search', page: () => const SearchPage()),
          GetPage(
            name: '/searchResult',
            page: () => const _SearchResultProbe(),
          ),
        ],
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('probe-open-search')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);

      // 无自制网格，恢复真正可编辑的 TextField（走 OS 输入法）。
      expect(find.byType(TvSearchKeyboard), findsNothing);
      final fieldFinder = find.byType(TextField);
      expect(fieldFinder, findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('tv-search-query-display')),
        findsNothing,
      );
      final controller = tester.widget<TextField>(fieldFinder).controller;
      expect(controller, isNotNull);
      // 搜索页独立路由没有主壳两级浏览栏/返回条。
      expect(find.byType(TvBrowseRail), findsNothing);
      expect(find.byType(TvBrowseBar), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);

      // 可编辑：输入走同一 TextEditingController 与原 onChange（UID 校验生效）。
      await tester.enterText(fieldFinder, '123');
      await tester.pump();
      expect(controller!.text, '123');
      expect(find.byIcon(Icons.person_outline), findsOneWidget);

      // 有内容清空：只清查询，不触发路由返回；同一 controller 保持。
      await tester.tap(find.byTooltip('清空'));
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
      expect(
        tester.widget<TextField>(fieldFinder).controller,
        same(controller),
      );
      expect(find.byIcon(Icons.person_outline), findsNothing);
      expect(find.byType(SearchPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('probe-open-search')),
        findsNothing,
      );

      // 空查询再按清空：仍留在搜索页（清空与 Back 分工不变）。
      await tester.tap(find.byTooltip('清空'));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('probe-open-search')),
        findsNothing,
      );

      // 通过系统输入法写入并提交，走真实搜索链路。
      await tester.enterText(fieldFinder, 'abc');
      await tester.pump();
      await tester.tap(find.byTooltip('搜索'));
      await tester.pumpAndSettle();
      expect(find.text('search-result:abc'), findsOneWidget);

      // Back 逐级弹栈：结果页 -> 搜索页 -> 首页。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('probe-open-search')),
        findsOneWidget,
      );
    });

    testWidgets('设置切换后重新进入 TV SearchPage 会读取持久化的内置键盘开关', (
      tester,
    ) async {
      await pumpSearchPage(
        tester,
        pages: [
          GetPage(name: '/', page: () => const _HomeProbe()),
          GetPage(name: '/search', page: () => const SearchPage()),
        ],
      );
      // 默认开启：进入搜索页显示内置键盘。
      await tester.tap(find.byKey(const ValueKey<String>('probe-open-search')));
      await tester.pumpAndSettle();
      expect(find.byType(TvSearchKeyboard), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      // 退出搜索页，在设置里关闭持久项后重新进入。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await GStorage.setting.put(
          SettingBoxKey.tvSearchBuiltinKeyboard,
          false,
        );
        await GStorage.setting.flush();
      });
      await tester.tap(find.byKey(const ValueKey<String>('probe-open-search')));
      await tester.pumpAndSettle();
      expect(find.byType(TvSearchKeyboard), findsNothing);
      expect(find.byType(TextField), findsOneWidget);

      // 再次退出并打开持久项，重新进入恢复内置键盘。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await GStorage.setting.put(SettingBoxKey.tvSearchBuiltinKeyboard, true);
        await GStorage.setting.flush();
      });
      await tester.tap(find.byKey(const ValueKey<String>('probe-open-search')));
      await tester.pumpAndSettle();
      expect(find.byType(TvSearchKeyboard), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });
}
