import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/common/widgets/tv/tv_remote_test_host.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _firstTab = ValueKey('first-item');
const _secondTab = ValueKey('second-item');

class _Shell extends StatefulWidget {
  const _Shell({
    this.remote = false,
    this.waitForContent = false,
    this.initialTabId = 'week',
    this.hideTabIds = false,
    this.overview = false,
    this.collapseMenus = false,
  });

  final bool remote;
  final bool waitForContent;

  /// The saved stable ID for the `hot` section. `null` models a first launch
  /// or a history entry whose tab was deleted: the UI falls back to index 0.
  final String? initialTabId;

  /// Models the Live bar while the area list is still loading: visible tabs
  /// exist, but there is no stable `tabIds` list to persist yet.
  final bool hideTabIds;

  /// Models a pane with no tabs at all (the generic title-only overview).
  final bool overview;
  final bool collapseMenus;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late final flow = TvBrowseFlow(collapseMenus: widget.collapseMenus);
  final nav = GlobalKey<NavigatorState>();
  String section = 'hot';
  late final Map<String, String?> tabs;
  final previewedTabs = <String, int>{};
  int shortPresses = 0;
  int longPresses = 0;
  int selects = 0;
  int reselects = 0;
  late bool hasContent = !widget.waitForContent;

  @override
  void initState() {
    super.initState();
    tabs = {'hot': widget.initialTabId};
    flow.moveTo(.rail);
  }

  @override
  void dispose() {
    flow.dispose();
    super.dispose();
  }

  void preview(Object value) => setState(() => section = value as String);

  void select(Object value) {
    setState(() => section = value as String);
    flow.moveTo(.header);
  }

  void setHasContent() => setState(() => hasContent = true);

  Widget pane(String id) => TvBrowseScope(
    active: section == id,
    flow: flow,
    savedTabId: tabs[id],
    onSearch: () => nav.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Search'))),
    ),
    onTabSelected: (tab) => setState(() => tabs[id] = tab),
    child: Builder(
      builder: (context) {
        final selected =
            previewedTabs[id] ??
            TvBrowseScope.maybeOf(context)!
                .initialTabIndex(const ['feed', 'week']);
        return TvBrowsePane(
          header: TvBrowseBar(
            tabs: widget.overview
                ? const []
                : [id == 'hot' ? 'Trending' : 'For you', 'Weekly'],
            tabIds: widget.hideTabIds ? null : const ['feed', 'week'],
            selectedIndex: selected,
            onSelected: (index) => setState(() {
              selects++;
              if (widget.collapseMenus) previewedTabs[id] = index;
            }),
            onReselected: (_) => setState(() => reselects++),
          ),
          child: !hasContent
              ? const Center(child: Text('Loading'))
              : Align(
                  alignment: Alignment.topLeft,
                  child: TvPressWrapper(
                    onShortPress: () => shortPresses++,
                    onLongPress: () => longPresses++,
                    child: TextButton(
                      key: selected == 0 ? _firstTab : _secondTab,
                      onPressed: () => shortPresses++,
                      child: Text('$id/$selected'),
                    ),
                  ),
                ),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: nav,
    theme: ThemeData(splashFactory: NoSplash.splashFactory),
    builder: (_, child) {
      final wrapped = Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.select, includeRepeats: false):
              ActivateIntent(),
        },
        child: child!,
      );
      return widget.remote
          ? TvRemoteTestHost(
              onBack: () => nav.currentState!.maybePop(),
              child: wrapped,
            )
          : wrapped;
    },
    home: PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) flow.back();
      },
      child: Scaffold(
        body: Row(
          children: [
            TvBrowseRail(
              flow: flow,
              selectedId: section,
              destinations: const [
                TvRailDestination(
                  id: 'rcmd',
                  label: 'Recommend',
                  icon: Icon(Icons.home),
                ),
                TvRailDestination(
                  id: 'hot',
                  label: 'Hot',
                  icon: Icon(Icons.whatshot),
                ),
              ],
              account: const Icon(Icons.person),
              accountSelected: false,
              onAccount: () {},
              onPreview: widget.collapseMenus ? preview : null,
              onSelected: select,
            ),
            Expanded(
              child: TvBrowseStack(
                index: section == 'hot' ? 1 : 0,
                children: [pane('rcmd'), pane('hot')],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PressProbe extends StatefulWidget {
  const _PressProbe({required this.disableAnimations});

  final bool disableAnimations;

  @override
  State<_PressProbe> createState() => _PressProbeState();
}

class _PressProbeState extends State<_PressProbe> {
  final node = FocusNode(debugLabel: 'press-probe');
  int shortPresses = 0;
  int buttonPresses = 0;

  @override
  void dispose() {
    node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: ThemeData(splashFactory: NoSplash.splashFactory),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: widget.disableAnimations,
        ),
        child: Scaffold(
          body: Center(
            child: TvPressWrapper(
              onShortPress: () => shortPresses++,
              onLongPress: () {},
              child: TextButton(
                focusNode: node,
                autofocus: true,
                onPressed: () => buttonPresses++,
                child: const SizedBox(
                  width: 120,
                  height: 80,
                  child: Center(child: Text('probe')),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Finder _pressTransform() => find.descendant(
  of: find.byType(TvPressWrapper),
  matching: find.byWidgetPredicate(
    (widget) => widget is Transform && !widget.transformHitTests,
  ),
);

Future<_PressProbeState> _pumpProbe(
  WidgetTester tester, {
  required bool disableAnimations,
}) async {
  await tester.pumpWidget(_PressProbe(disableAnimations: disableAnimations));
  await tester.pumpAndSettle();
  return tester.state<_PressProbeState>(find.byType(_PressProbe));
}

Future<_ShellState> _pump(WidgetTester tester, _Shell shell) async {
  await tester.pumpWidget(shell);
  await tester.pumpAndSettle();
  return tester.state<_ShellState>(find.byType(_Shell));
}

/// `TvRailDestination.id` is statically `Object`, so the rail builds
/// `ValueKey(entry.id)` as a `ValueKey<Object>`. `ValueKey.==` compares
/// `runtimeType` first, therefore finders must use `ValueKey<Object>('hot')`
/// (a `ValueKey<String>` never matches, even though both print `[<'hot'>]`).
bool _focusedIn(WidgetTester tester, Finder finder) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  // Verify real node ancestry, including Focus injected by a control.
  final expected = finder.evaluate().toSet();
  if (expected.contains(focused)) return true;
  bool found = false;
  focused.visitAncestorElements((element) {
    if (!expected.contains(element)) return true;
    found = true;
    return false;
  });
  if (!found) {
    debugPrint('Focused: ${FocusManager.instance.primaryFocus} for $finder');
    debugPrint('finder matches: ${expected.length}');
    debugDumpFocusTree();
  }
  return found;
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Future<void> _longKey(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool withRepeats = false,
}) async {
  await tester.sendKeyDownEvent(key);
  if (withRepeats) {
    await tester.pump(const Duration(milliseconds: 200));
    await tester.sendKeyRepeatEvent(key);
    await tester.sendKeyRepeatEvent(key);
    await tester.pump(
      TvPressWrapper.longPressDuration - const Duration(milliseconds: 200),
    );
  } else {
    await tester.pump(TvPressWrapper.longPressDuration);
  }
  await tester.sendKeyUpEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'restores a section/tab, but arrows move only inside each level',
    (tester) async {
      final state = await _pump(tester, const _Shell());
      expect(find.text('hot/1'), findsOneWidget);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey<Object>('hot'))),
        isTrue,
      );

      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey<Object>('hot'))),
        isTrue,
      );
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );

      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(state.tabs['hot'], 'week', reason: 'arrow is not a confirmation');
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.content);
      expect(state.tabs['hot'], 'feed');
      expect(_focusedIn(tester, find.byKey(_firstTab)), isTrue);
      expect(state.shortPresses, 0);
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.shortPresses, 1);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((0, 'Trending')))),
        isTrue,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.rail);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey<Object>('hot'))),
        isTrue,
      );

      await _key(tester, LogicalKeyboardKey.arrowUp);
      expect(state.section, 'hot');
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.section, 'rcmd');
      expect(state.flow.level, TvBrowseLevel.header);
      expect(find.text('rcmd/0'), findsOneWidget);
      expect(find.text('hot/0'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('preview switches content and OK collapses the current menu', (
    tester,
  ) async {
    final state = await _pump(tester, const _Shell(collapseMenus: true));
    final railChoice = find.byKey(const ValueKey<Object>('rcmd'));
    final tabChoice = find.byKey(const ValueKey((1, 'Weekly')));

    await _key(tester, LogicalKeyboardKey.arrowUp);
    expect(state.flow.level, TvBrowseLevel.rail);
    expect(_focusedIn(tester, railChoice), isTrue);
    expect(find.text('rcmd/0'), findsOneWidget);

    await _key(tester, LogicalKeyboardKey.enter);
    expect(state.flow.level, TvBrowseLevel.header);
    expect(railChoice, findsNothing);
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(_focusedIn(tester, tabChoice), isTrue);
    expect(find.text('rcmd/1'), findsOneWidget);
    expect(state.tabs['rcmd'], isNull);

    await _key(tester, LogicalKeyboardKey.select);
    expect(state.flow.level, TvBrowseLevel.content);
    expect(tabChoice, findsNothing);
    expect(state.tabs['rcmd'], 'week');
    expect(_focusedIn(tester, find.byKey(_secondTab)), isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_focusedIn(tester, tabChoice), isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_focusedIn(tester, railChoice), isTrue);
  });

  testWidgets(
    'content focus waits for data and returns without trapping Back',
    (tester) async {
      final state = await _pump(tester, const _Shell(waitForContent: true));
      await _key(tester, LogicalKeyboardKey.select);
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.content);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV content');
      state.setHasContent();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(_focusedIn(tester, find.byKey(_secondTab)), isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.header);
    },
  );

  testWidgets(
    'virtual remote shares level Back and dispatches short/long OK once',
    (tester) async {
      final state = await _pump(tester, const _Shell(remote: true));
      final ok = find.text('OK');
      final back = find.text('返回');
      await tester.tap(ok);
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.header);
      await tester.tap(ok);
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.content);
      await tester.tap(ok);
      await tester.longPress(ok);
      await tester.pumpAndSettle();
      expect(state.shortPresses, 1);
      expect(state.longPresses, 1);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.header);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.rail);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey<Object>('hot'))),
        isTrue,
      );
    },
  );

  testWidgets(
    'mouse can choose a tab and a different section without artificial scaling',
    (tester) async {
      final state = await _pump(tester, const _Shell());
      await tester.tap(find.text('Trending'));
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.content);
      expect(state.tabs['hot'], 'feed');
      await tester.tap(find.text('Recommend'));
      await tester.pumpAndSettle();
      expect(state.section, 'rcmd');
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        tester.getSize(find.byType(TvBrowseRail)).width,
        TvBrowseRail.width,
      );
      expect(
        tester.getSize(find.byType(TvBrowseBar)).height,
        TvBrowseBar.height,
      );
    },
  );

  testWidgets(
    'short confirm enters content without refreshing; long press refreshes once',
    (tester) async {
      final state = await _pump(tester, const _Shell());
      expect(find.text('hot/1'), findsOneWidget);
      expect(state.selects, 0);
      expect(state.reselects, 0);

      // Rail OK enters the header on the saved tab; no refresh happens yet.
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );
      expect(state.selects, 0);
      expect(state.reselects, 0);

      // Arrows only move the cursor between tabs.
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((0, 'Trending')))),
        isTrue,
      );
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );
      expect(state.selects, 0);
      expect(state.reselects, 0);
      expect(state.tabs['hot'], 'week');

      // Short OK on the confirmed tab only confirms/persists and enters its
      // content; it never refreshes.
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.reselects, 0);
      expect(state.selects, 0);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.content);
      expect(_focusedIn(tester, find.byKey(_secondTab)), isTrue);

      // Switching to the other tab keeps the select/persist path and is not a
      // refresh.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.reselects, 0);
      expect(state.selects, 1);
      expect(state.tabs['hot'], 'feed');
      expect(state.flow.level, TvBrowseLevel.content);
      expect(_focusedIn(tester, find.byKey(_firstTab)), isTrue);

      // A mouse click on the current tab also only confirms and enters content.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trending'));
      await tester.pumpAndSettle();
      expect(state.reselects, 0);
      expect(state.selects, 1);
      expect(state.tabs['hot'], 'feed');
      expect(state.flow.level, TvBrowseLevel.content);
      expect(_focusedIn(tester, find.byKey(_firstTab)), isTrue);

      // ...while a click on a different tab still just selects it.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      expect(state.reselects, 0);
      expect(state.selects, 2);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.content);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'confirming the fallback tab persists the real stable ID without refreshing',
    (tester) async {
      // No valid saved ID: initialTabIndex falls back to 0 (feed). Confirming
      // that fallback must remember "feed", or every launch falls back again.
      final state = await _pump(tester, const _Shell(initialTabId: null));
      expect(state.tabs['hot'], isNull);
      expect(find.text('hot/0'), findsOneWidget);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey<Object>('hot'))),
        isTrue,
      );

      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((0, 'Trending')))),
        isTrue,
      );

      // Short OK on the selected fallback persists the stable ID through the
      // normal tab-selected path but does not refresh or trigger onSelected.
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.reselects, 0);
      expect(state.selects, 0);
      expect(state.tabs['hot'], 'feed');
      expect(state.flow.level, TvBrowseLevel.content);
      expect(_focusedIn(tester, find.byKey(_firstTab)), isTrue);
    },
  );

  testWidgets(
    'a stale saved tab ID falls back and is replaced by the real ID',
    (tester) async {
      final state = await _pump(
        tester,
        const _Shell(initialTabId: 'removed_area'),
      );
      expect(state.tabs['hot'], 'removed_area');
      expect(find.text('hot/0'), findsOneWidget);

      await _key(tester, LogicalKeyboardKey.select);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((0, 'Trending')))),
        isTrue,
      );
      await _key(tester, LogicalKeyboardKey.select);

      expect(state.reselects, 0);
      expect(state.selects, 0);
      expect(state.tabs['hot'], 'feed');
      expect(state.flow.level, TvBrowseLevel.content);
    },
  );

  testWidgets(
    'a loading live tab list refreshes on long press without overwriting the saved ID',
    (tester) async {
      final state = await _pump(
        tester,
        const _Shell(initialTabId: 'week', hideTabIds: true),
      );
      expect(state.tabs['hot'], 'week');

      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);
      await _longKey(tester, LogicalKeyboardKey.select);

      // tabIds is null while loading. Long press refreshes once but must not
      // replace the real saved area with a placeholder or empty value.
      expect(state.reselects, 1);
      expect(state.selects, 0);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );

      // A following short press enters content without another refresh.
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.reselects, 1);
      expect(state.selects, 0);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.content);
      expect(_focusedIn(tester, find.byKey(_secondTab)), isTrue);
    },
  );

  testWidgets(
    'a loading live tab list never persists its placeholder ID',
    (tester) async {
      final state = await _pump(
        tester,
        const _Shell(initialTabId: null, hideTabIds: true),
      );
      expect(state.tabs['hot'], isNull);

      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);
      await _longKey(tester, LogicalKeyboardKey.select);

      // The visible "推荐" row is a placeholder while tabIds is null; the
      // long-press refresh may happen but Hive must keep its missing/old real
      // area ID.
      expect(state.reselects, 1);
      expect(state.selects, 0);
      expect(state.tabs['hot'], isNull);
      expect(state.flow.level, TvBrowseLevel.header);

      await _key(tester, LogicalKeyboardKey.select);
      expect(state.reselects, 1);
      expect(state.selects, 0);
      expect(state.tabs['hot'], isNull);
      expect(state.flow.level, TvBrowseLevel.content);
    },
  );

  testWidgets(
    'the tab-less overview enters content without refreshing or saving an ID',
    (tester) async {
      final state = await _pump(
        tester,
        const _Shell(initialTabId: null, overview: true),
      );

      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((0, '总览')))),
        isTrue,
      );

      // No refresh callback is invented for the overview: long press is inert.
      await _longKey(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);
      expect(state.reselects, 0);
      expect(state.selects, 0);
      expect(state.tabs['hot'], isNull);

      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.content);
      expect(state.reselects, 0);
      expect(state.selects, 0);
      expect(state.tabs['hot'], isNull);
      expect(_focusedIn(tester, find.byKey(_firstTab)), isTrue);
    },
  );

  testWidgets(
    'hardware long OK refreshes the confirmed tab once without short or descent',
    (tester) async {
      final state = await _pump(tester, const _Shell());
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );

      await _longKey(tester, LogicalKeyboardKey.select);
      expect(state.reselects, 1);
      expect(state.selects, 0);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.header, reason: '长按不下钻');
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
        reason: '长按后菜单焦点不丢',
      );

      // Key repeat while holding must not turn one long press into several
      // refreshes, nor a short confirm on release.
      await _longKey(
        tester,
        LogicalKeyboardKey.select,
        withRepeats: true,
      );
      expect(state.reselects, 2);
      expect(state.selects, 0);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'touch and mouse long press refresh the confirmed tab once and keep focus',
    (tester) async {
      final state = await _pump(tester, const _Shell());
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.flow.level, TvBrowseLevel.header);

      await tester.longPress(
        find.text('Weekly'),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(state.reselects, 1);
      expect(state.selects, 0);
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );

      await tester.longPress(
        find.text('Weekly'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(state.reselects, 2);
      expect(state.selects, 0);
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );

      // The short click that follows still only enters content, no refresh.
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      expect(state.reselects, 2);
      expect(state.selects, 0);
      expect(state.flow.level, TvBrowseLevel.content);
      expect(_focusedIn(tester, find.byKey(_secondTab)), isTrue);
    },
  );

  testWidgets(
    'long press on an unconfirmed preview refreshes nothing and writes no ID',
    (tester) async {
      final state = await _pump(
        tester,
        const _Shell(collapseMenus: true, initialTabId: 'week'),
      );
      const confirmedTab = ValueKey((1, 'Weekly'));
      const previewTab = ValueKey((0, 'Trending'));
      await _key(tester, LogicalKeyboardKey.select);
      expect(_focusedIn(tester, find.byKey(confirmedTab)), isTrue);

      // Moving focus previews the other tab without confirming it.
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(_focusedIn(tester, find.byKey(previewTab)), isTrue);
      expect(state.selects, 1, reason: '方向键预览会调用 onSelected 但不刷新');
      expect(state.reselects, 0);
      expect(state.tabs['hot'], 'week');

      // Hardware long OK on the unconfirmed preview: inert, no descend, focus
      // stays on the previewed menu item.
      await _longKey(tester, LogicalKeyboardKey.select);
      expect(state.reselects, 0);
      expect(state.selects, 1);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.header);
      expect(_focusedIn(tester, find.byKey(previewTab)), isTrue);

      // Touch long press on the unconfirmed preview is equally inert.
      await tester.longPress(
        find.text('Trending'),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(state.reselects, 0);
      expect(state.selects, 1);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.header);
      expect(_focusedIn(tester, find.byKey(previewTab)), isTrue);

      // Only a short confirm pins the previewed tab and enters content.
      await _key(tester, LogicalKeyboardKey.select);
      expect(state.reselects, 0);
      expect(state.tabs['hot'], 'feed');
      expect(state.flow.level, TvBrowseLevel.content);
      expect(_focusedIn(tester, find.byKey(_firstTab)), isTrue);
    },
  );

  testWidgets(
    'virtual remote long OK refreshes the confirmed tab once without descending',
    (tester) async {
      final state = await _pump(tester, const _Shell(remote: true));
      final ok = find.text('OK');

      // Long OK on the confirmed rail item stays in the rail (no callback, no
      // fabricated refresh, no down-drill).
      await tester.longPress(ok);
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.rail);
      expect(state.section, 'hot');

      await tester.tap(ok);
      await tester.pumpAndSettle();
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );

      await tester.longPress(ok);
      await tester.pumpAndSettle();
      expect(state.reselects, 1);
      expect(state.selects, 0);
      expect(state.tabs['hot'], 'week');
      expect(state.flow.level, TvBrowseLevel.header);
      expect(
        _focusedIn(tester, find.byKey(const ValueKey((1, 'Weekly')))),
        isTrue,
      );

      // A normal virtual OK still confirms and enters content without refresh.
      await tester.tap(ok);
      await tester.pumpAndSettle();
      expect(state.reselects, 1);
      expect(state.selects, 0);
      expect(state.flow.level, TvBrowseLevel.content);
      expect(_focusedIn(tester, find.byKey(_secondTab)), isTrue);
    },
  );

  testWidgets(
    'press feedback keeps the focused child mounted and fires short OK once',
    (tester) async {
      final probe = await _pumpProbe(tester, disableAnimations: false);
      expect(probe.node.hasFocus, isTrue);
      final idle = tester.widget<Transform>(_pressTransform());
      expect(idle.transform.storage[0], 1.0);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      // The first animated frame used to swap the child's parent and unmount
      // the InkWell/Focus. It must keep the same real focus node instead.
      await tester.pump();
      expect(probe.node.hasFocus, isTrue);
      expect(FocusManager.instance.primaryFocus, same(probe.node));

      await tester.pump(const Duration(milliseconds: 180));
      final pressed = tester.widget<Transform>(_pressTransform());
      expect(pressed.transform.storage[0], lessThan(1.0));
      expect(pressed.transformHitTests, isFalse);

      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(probe.shortPresses, 1);
      expect(probe.node.hasFocus, isTrue);
      final rest = tester.widget<Transform>(_pressTransform());
      expect(rest.transform.storage[0], 1.0);
    },
  );

  testWidgets(
    'reduced motion keeps identity scale and the original hit rect',
    (tester) async {
      final probe = await _pumpProbe(tester, disableAnimations: true);
      final idle = tester.widget<Transform>(_pressTransform());
      expect(idle.transform.storage[0], 1.0);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 180));
      final pressed = tester.widget<Transform>(_pressTransform());
      expect(pressed.transform.storage[0], 1.0);
      expect(probe.node.hasFocus, isTrue);

      // A point 1px inside the original top-left is outside the 2% shrink but
      // must still hit, because transformHitTests is off. Tapping here also
      // proves reduced motion did not change the button's geometry.
      final button = tester.renderObject<RenderBox>(find.byType(TextButton));
      final center = button.localToGlobal(button.size.center(Offset.zero));
      final originalTopLeft = center - button.size.center(Offset.zero);
      await tester.tapAt(originalTopLeft + const Offset(1, 1));
      await tester.pumpAndSettle();
      expect(probe.buttonPresses, 1);

      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(probe.shortPresses, 1);
    },
  );

  testWidgets('hardware long OK does not also fire short OK on release', (
    tester,
  ) async {
    final state = await _pump(tester, const _Shell());
    await _key(tester, LogicalKeyboardKey.select);
    await _key(tester, LogicalKeyboardKey.select);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(TvPressWrapper.longPressDuration);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(state.longPresses, 1);
    expect(state.shortPresses, 0);
  });
}
