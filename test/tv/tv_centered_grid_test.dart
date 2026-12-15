import 'dart:async';

import 'package:PiliPlus/common/widgets/tv/tv_centered_grid.dart';
import 'package:PiliPlus/common/widgets/tv/tv_focus_indicator.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _gridKey = ValueKey('test grid');
const _outline = ValueKey('tv-centered-grid-outline');
const _columns = 3;
const _cardHeight = 100.0;
const _rowStride = 108.0;
const _firstCardCenter = 66.0; // 16 padding + half the card.

Finder _card(int index) => find.byKey(ValueKey('card $index'));

Future<void> _mount(
  WidgetTester tester, {
  required ScrollController controller,
  required ValueChanged<int> onActivate,
  ValueChanged<int>? onLongActivate,
  FutureOr<void> Function()? onLoadMore,
  ValueGetter<bool>? hasMore,
  bool active = true,
  IndexedWidgetBuilder? itemBuilder,
  int count = 90,
  double height = 300,
  bool wrapGlobalIndicator = true,
}) async {
  final body = Center(
    child: SizedBox(
      width: 320,
      height: height,
      child: TvCenteredGrid(
        key: _gridKey,
        controller: controller,
        columns: _columns,
        itemExtent: _cardHeight,
        itemCount: count,
        itemBuilder: itemBuilder ?? (_, index) => _buildCard(index),
        onActivate: onActivate,
        onLongActivate: onLongActivate,
        onLoadMore: onLoadMore,
        hasMore: hasMore,
        focusLabel: 'test TV grid',
      ),
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TickerMode(
          enabled: active,
          child: wrapGlobalIndicator ? TvFocusIndicator(child: body) : body,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _buildCard(int index) => ColoredBox(
  key: ValueKey('card $index'),
  color: const Color(0xFF515151),
  child: Center(child: Text('card $index')),
);

Future<FocusNode> _focusGrid(WidgetTester tester) async {
  final focusFinder = find.byWidgetPredicate(
    (widget) => widget is Focus && widget.focusNode is TvSelfManagedFocusNode,
  );
  final node = tester.widget<Focus>(focusFinder).focusNode!..requestFocus();
  await tester.pumpAndSettle();
  expect(FocusManager.instance.primaryFocus, same(node));
  return node;
}

double _outlineY(WidgetTester tester) =>
    tester.getCenter(find.byKey(_outline)).dy;

void main() {
  testWidgets(
    'real vertical steps hold the cursor at center during every frame',
    (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final activated = <int>[];
      final childFocus = FocusNode();
      addTearDown(childFocus.dispose);
      await _mount(
        tester,
        controller: controller,
        onActivate: activated.add,
        itemBuilder: (_, index) => index == 0
            ? Focus(
                focusNode: childFocus,
                autofocus: true,
                child: _buildCard(index),
              )
            : _buildCard(index),
      );
      final node = await _focusGrid(tester);
      childFocus.requestFocus();
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, same(node));
      expect(find.byType(AnimatedPositioned), findsNothing);
      final grid = tester.getRect(find.byKey(_gridKey));
      expect(_outlineY(tester), closeTo(grid.top + _firstCardCenter, 0.01));
      expect(controller.offset, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final firstOffset = _firstCardCenter + _rowStride - grid.height / 2;
      expect(controller.offset, closeTo(firstOffset, 0.01));
      final x = tester.getCenter(find.byKey(_outline)).dx;
      final centeredY = grid.center.dy;
      expect(_outlineY(tester), closeTo(centeredY, 0.01));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      for (final elapsed in [20, 35, 40]) {
        await tester.pump(Duration(milliseconds: elapsed));
        expect(controller.offset, greaterThan(firstOffset));
        expect(controller.offset, lessThan(firstOffset + _rowStride));
        expect(_outlineY(tester), closeTo(centeredY, 0.01));
        expect(tester.getCenter(find.byKey(_outline)).dx, closeTo(x, 0.01));
        expect(FocusManager.instance.primaryFocus, same(node));
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(firstOffset + _rowStride, 0.01));
      expect(
        tester.getCenter(_card(7)),
        tester.getCenter(find.byKey(_outline)),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      expect(activated, isEmpty);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(activated, [7]);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expect(_outlineY(tester), closeTo(centeredY, 0.01));
      expect(controller.offset, greaterThan(firstOffset));
      expect(controller.offset, lessThan(firstOffset + _rowStride));
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(firstOffset, 0.01));
      expect(
        tester.getCenter(_card(4)),
        tester.getCenter(find.byKey(_outline)),
      );
    },
  );

  testWidgets('clamps at both ends and remembers the column on a short row', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final activated = <int>[];
    await _mount(
      tester,
      controller: controller,
      onActivate: activated.add,
      count: 14,
    );
    final node = await _focusGrid(tester);
    final grid = tester.getRect(find.byKey(_gridKey));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(controller.offset, controller.position.minScrollExtent);
    expect(_outlineY(tester), closeTo(grid.top + _firstCardCenter, 0.01));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    for (var step = 0; step < 4; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(controller.offset, controller.position.maxScrollExtent);
    expect(_outlineY(tester), closeTo(grid.bottom - _firstCardCenter, 0.01));
    expect(tester.getCenter(_card(13)), tester.getCenter(find.byKey(_outline)));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, same(node));
    expect(controller.offset, controller.position.maxScrollExtent);
    Actions.invoke(node.context!, const ActivateIntent());
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    Actions.invoke(node.context!, const ActivateIntent());
    expect(activated, [13, 11]);
  });

  testWidgets('real key repeats can target a row that is not built yet', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final activated = <int>[];
    await _mount(
      tester,
      controller: controller,
      onActivate: activated.add,
      height: 130,
    );
    final node = await _focusGrid(tester);
    expect(_card(30), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    for (var step = 0; step < 9; step++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    expect(_card(30), findsNothing);
    Actions.invoke(node.context!, const ActivateIntent());
    expect(activated, [30]);
    final grid = tester.getRect(find.byKey(_gridKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 35));
    expect(_outlineY(tester), closeTo(grid.center.dy, 0.01));
    await tester.pumpAndSettle();
    expect(
      controller.offset,
      closeTo(_firstCardCenter + 10 * _rowStride - 65, 0.01),
    );
    expect(FocusManager.instance.primaryFocus, same(node));
    expect(tester.getCenter(_card(30)), tester.getCenter(find.byKey(_outline)));
  });

  testWidgets('restores focus and accepts virtual OK, long OK and pointer', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final activated = <int>[];
    final longActivated = <int>[];
    final originalCardTaps = <int>[];
    await _mount(
      tester,
      controller: controller,
      onActivate: activated.add,
      onLongActivate: longActivated.add,
      itemBuilder: (_, index) => index == 2
          ? GestureDetector(
              onTap: () => originalCardTaps.add(index),
              child: _buildCard(index),
            )
          : _buildCard(index),
    );
    final node = await _focusGrid(tester);
    final context = node.context!;
    Actions.invoke(
      context,
      const DirectionalFocusIntent(TraversalDirection.down),
    );
    await tester.pumpAndSettle();
    Actions.invoke(context, const ActivateIntent());
    Actions.invoke(context, const TvLongActivateIntent());
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump(TvPressWrapper.longPressDuration);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    expect(activated, [3]);
    expect(longActivated, [3, 3]);

    node.unfocus();
    await tester.pumpAndSettle();
    expect(find.byKey(_outline), findsNothing);
    await _focusGrid(tester);
    Actions.invoke(context, const ActivateIntent());
    expect(activated, [3, 3]);
    await tester.tap(_card(2));
    await tester.pumpAndSettle();
    expect(originalCardTaps, [2]);
    expect(activated, [3, 3]);
    // Row zero is clipped by 8 px at this offset but its center is visible.
    expect(tester.getCenter(find.byKey(_outline)), tester.getCenter(_card(2)));
    Actions.invoke(context, const ActivateIntent());
    expect(activated, [3, 3, 2]);
    await tester.longPress(_card(1));
    await tester.pumpAndSettle();
    expect(longActivated, [3, 3, 1]);

    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(_card(4)),
        scrollDelta: const Offset(0, 540),
      ),
    );
    await tester.pumpAndSettle();
    final outlineAfterPointer = _outlineY(tester);
    expect(
      tester
          .getRect(find.byKey(_gridKey))
          .contains(
            Offset(
              tester.getCenter(find.byKey(_outline)).dx,
              outlineAfterPointer,
            ),
          ),
      isTrue,
    );
    Actions.invoke(
      context,
      const DirectionalFocusIntent(TraversalDirection.down),
    );
    await tester.pumpAndSettle();
    Actions.invoke(context, const ActivateIntent());
    // Mouse offset is 564, so the closest center is row 6. Down goes to row 7.
    expect(activated.last, 22);
  });

  testWidgets('prefetches a short first page once per item count', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var requests = 0;
    void loadMore() => requests++;
    await _mount(
      tester,
      controller: controller,
      onActivate: (_) {},
      onLoadMore: loadMore,
      count: 3,
    );
    final node = await _focusGrid(tester);
    expect(requests, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(requests, 1);
    await _mount(
      tester,
      controller: controller,
      onActivate: (_) {},
      onLoadMore: loadMore,
      count: 6,
    );
    expect(requests, 2);
    expect(FocusManager.instance.primaryFocus, same(node));
  });

  testWidgets('held Down prefetches data and continues on appended rows', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final reply = Completer<void>();
    final activated = <int>[];
    var requests = 0;
    var count = 42;
    Future<void> loadMore() async {
      requests++;
      await reply.future;
    }

    Future<void> mount() => _mount(
      tester,
      controller: controller,
      onActivate: activated.add,
      onLoadMore: loadMore,
      count: count,
    );

    await mount();
    final node = await _focusGrid(tester);
    expect(requests, 0);
    const down = LogicalKeyboardKey.arrowDown;
    await tester.sendKeyDownEvent(down);
    await tester.pump(const Duration(milliseconds: 70));
    for (var row = 2; row <= 8; row++) {
      await tester.sendKeyRepeatEvent(down);
      await tester.pump(const Duration(milliseconds: 70));
    }
    expect(requests, 1);
    expect(controller.position.extentAfter, greaterThan(3 * _rowStride));
    expect(FocusManager.instance.primaryFocus, same(node));

    // Slow reply. The cursor can reach the last real row while the request
    // stays in flight for longer than the retry cooldown.
    for (var i = 0; i < 22; i++) {
      await tester.sendKeyRepeatEvent(down);
      await tester.pump(const Duration(milliseconds: 70));
    }
    expect(requests, 1);
    expect(FocusManager.instance.primaryFocus, same(node));
    Actions.invoke(node.context!, const ActivateIntent());
    expect(activated, [39]);
    expect(controller.offset, controller.position.maxScrollExtent);
    final beforeAppend = controller.offset;

    count += 36;
    reply.complete();
    await mount();
    expect(requests, 1);
    expect(controller.offset, beforeAppend);
    expect(FocusManager.instance.primaryFocus, same(node));
    await tester.sendKeyRepeatEvent(down);
    await tester.sendKeyUpEvent(down);
    await tester.pumpAndSettle();
    Actions.invoke(node.context!, const ActivateIntent());
    expect(activated, [39, 42]);
    expect(controller.offset, greaterThan(beforeAppend));
  });

  testWidgets(
    'failed early request keeps focus, retries once, and stops at end',
    (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var requests = 0;
      var hasMore = true;
      await _mount(
        tester,
        controller: controller,
        onActivate: (_) {},
        hasMore: () => hasMore,
        onLoadMore: () async {
          if (++requests == 1) throw StateError('simulated timeout');
          hasMore = false; // An empty tail page can leave itemCount unchanged.
        },
        count: 6,
      );
      final node = await _focusGrid(tester);
      expect(requests, 1);
      const down = LogicalKeyboardKey.arrowDown;
      await tester.sendKeyDownEvent(down);
      for (var i = 0; i < 9; i++) {
        await tester.sendKeyRepeatEvent(down);
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(requests, 1);
      expect(FocusManager.instance.primaryFocus, same(node));
      await tester.sendKeyUpEvent(down);
      await tester.sendKeyEvent(down);
      await tester.pumpAndSettle();
      expect(requests, 2);
      await tester.pump(const Duration(seconds: 2));
      await tester.sendKeyEvent(down);
      await tester.pumpAndSettle();
      expect(requests, 2);
    },
  );

  testWidgets('mounted but hidden feeds defer their prefetch until shown', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var requests = 0;
    for (final active in [false, true]) {
      await _mount(
        tester,
        controller: controller,
        onActivate: (_) {},
        onLoadMore: () => requests++,
        count: 3,
        active: active,
      );
      expect(requests, active ? 1 : 0);
    }
  });
}
