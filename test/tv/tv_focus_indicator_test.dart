import 'package:PiliPlus/common/widgets/tv/tv_focus_indicator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _outlineKey = ValueKey('tv-focus-indicator-outline');
const _targetKey = ValueKey('tv-focus-indicator-target');

class _IndicatorScaffold extends StatelessWidget {
  const _IndicatorScaffold({
    required this.child,
    this.stackSize = const Size(800, 500),
    this.offset = const Offset(60, 40),
  });

  final Widget child;
  final Size stackSize;
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: EdgeInsets.only(left: offset.dx, top: offset.dy),
            child: SizedBox(
              width: stackSize.width,
              height: stackSize.height,
              child: TvFocusIndicator(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReparentedPlayer extends StatefulWidget {
  const _ReparentedPlayer({
    super.key,
    required this.focusNode,
    required this.targetKey,
  });

  final FocusNode focusNode;
  final Key targetKey;

  @override
  State<_ReparentedPlayer> createState() => _ReparentedPlayerState();
}

class _ReparentedPlayerState extends State<_ReparentedPlayer> {
  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: widget.focusNode,
      autofocus: true,
      child: Container(
        key: widget.targetKey,
        color: const Color(0xFF303030),
        alignment: Alignment.center,
        child: const Text('player'),
      ),
    );
  }
}

class _CountingScrollController extends ScrollController {
  _CountingScrollController({super.debugLabel});

  int ensureVisibleCalls = 0;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _CountingScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
      onEnsureVisible: () {
        ensureVisibleCalls++;
      },
    );
  }
}

class _CountingScrollPosition extends ScrollPositionWithSingleContext {
  _CountingScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
    required this.onEnsureVisible,
  });

  final VoidCallback onEnsureVisible;

  @override
  Future<void> ensureVisible(
    RenderObject object, {
    double alignment = 0.0,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
    ScrollPositionAlignmentPolicy alignmentPolicy =
        ScrollPositionAlignmentPolicy.explicit,
    RenderObject? targetRenderObject,
  }) {
    onEnsureVisible();
    return super.ensureVisible(
      object,
      alignment: alignment,
      duration: duration,
      curve: curve,
      alignmentPolicy: alignmentPolicy,
      targetRenderObject: targetRenderObject,
    );
  }
}

Future<void> _pumpApp(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_IndicatorScaffold(child: child));
  await tester.pumpAndSettle();
}

void _expectOutlineMatches(WidgetTester tester, Finder target) {
  final targetRect = tester.getRect(target);
  final outlineRect = tester.getRect(find.byKey(_outlineKey));
  expect(
    outlineRect,
    rectMoreOrLessEquals(targetRect.inflate(2), epsilon: 0.01),
  );
}

Future<void> _expectStableFrames(WidgetTester tester, {int frames = 4}) async {
  expect(tester.binding.hasScheduledFrame, isFalse);
  for (var i = 0; i < frames; i++) {
    // Force one external frame so the indicator's post-frame callback runs;
    // it must not schedule a follow-up frame when geometry is unchanged.
    tester.binding.scheduleFrame();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isFalse);
  }
}

void main() {
  testWidgets(
    'same focused node resizing to full screen clears outline and restores',
    (tester) async {
      final focusNode = FocusNode(debugLabel: 'resizable');
      addTearDown(focusNode.dispose);
      final box = ValueNotifier<Rect>(
        const Rect.fromLTWH(100, 80, 300, 160),
      );
      addTearDown(box.dispose);

      await _pumpApp(
        tester,
        ValueListenableBuilder<Rect>(
          valueListenable: box,
          builder: (context, rect, _) => Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: Focus(
                  focusNode: focusNode,
                  autofocus: true,
                  child: const SizedBox.expand(key: _targetKey),
                ),
              ),
            ],
          ),
        ),
      );

      expect(FocusManager.instance.primaryFocus, same(focusNode));
      _expectOutlineMatches(tester, find.byKey(_targetKey));
      await _expectStableFrames(tester);

      // Same node and same focus identity; only its layout grows to full screen.
      box.value = const Rect.fromLTWH(0, 0, 800, 500);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focusNode));
      expect(find.byKey(_outlineKey), findsNothing);
      await _expectStableFrames(tester);

      // 90% boundary with floating point noise is still treated as full screen.
      box.value = Rect.fromLTWH(0, 0, 720 - 1e-9, 450 - 1e-9);
      await tester.pumpAndSettle();
      expect(find.byKey(_outlineKey), findsNothing);

      // Back to a window rectangle at a new position and size.
      box.value = const Rect.fromLTWH(140, 110, 360, 200);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focusNode));
      _expectOutlineMatches(tester, find.byKey(_targetKey));
      await _expectStableFrames(tester);
    },
  );

  testWidgets(
    'reparenting the same GlobalKey subtree with the same focus updates outline',
    (tester) async {
      final focusNode = FocusNode(debugLabel: 'reparented-player');
      addTearDown(focusNode.dispose);
      final playerKey = GlobalKey(debugLabel: 'player-subtree');
      final fullscreen = ValueNotifier<bool>(false);
      addTearDown(fullscreen.dispose);

      await _pumpApp(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: fullscreen,
          builder: (context, isFullscreen, _) {
            final player = _ReparentedPlayer(
              key: playerKey,
              focusNode: focusNode,
              targetKey: _targetKey,
            );
            return Stack(
              children: [
                if (isFullscreen)
                  Positioned.fill(
                    child: ColoredBox(
                      color: const Color(0xFF101010),
                      child: player,
                    ),
                  )
                else
                  Positioned(
                    left: 120,
                    top: 90,
                    width: 280,
                    height: 150,
                    child: player,
                  ),
              ],
            );
          },
        ),
      );

      expect(FocusManager.instance.primaryFocus, same(focusNode));
      final playerState = tester.state(find.byKey(playerKey));
      _expectOutlineMatches(tester, find.byKey(_targetKey));
      await _expectStableFrames(tester);

      // Move the same GlobalKey subtree under a different parent, full screen.
      fullscreen.value = true;
      await tester.pumpAndSettle();
      expect(tester.state(find.byKey(playerKey)), same(playerState));
      expect(FocusManager.instance.primaryFocus, same(focusNode));
      expect(find.byKey(_outlineKey), findsNothing);
      await _expectStableFrames(tester);

      // Reparent it back to the window slot; the focus identity never changed.
      fullscreen.value = false;
      await tester.pumpAndSettle();
      expect(tester.state(find.byKey(playerKey)), same(playerState));
      expect(FocusManager.instance.primaryFocus, same(focusNode));
      _expectOutlineMatches(tester, find.byKey(_targetKey));
      await _expectStableFrames(tester);
    },
  );

  testWidgets('empty geometry and unmounted node clear the stale outline', (
    tester,
  ) async {
    final focusNode = FocusNode(debugLabel: 'mutable-geometry');
    addTearDown(focusNode.dispose);
    final present = ValueNotifier<bool>(true);
    addTearDown(present.dispose);
    final boxSize = ValueNotifier<Size>(const Size(220, 120));
    addTearDown(boxSize.dispose);

    await _pumpApp(
      tester,
      ValueListenableBuilder<bool>(
        valueListenable: present,
        builder: (context, isPresent, _) {
          if (!isPresent) return const SizedBox.expand();
          return ValueListenableBuilder<Size>(
            valueListenable: boxSize,
            builder: (context, size, _) => Stack(
              children: [
                Positioned(
                  left: 100,
                  top: 80,
                  child: Focus(
                    focusNode: focusNode,
                    autofocus: true,
                    child: SizedBox(
                      key: _targetKey,
                      width: size.width,
                      height: size.height,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    expect(FocusManager.instance.primaryFocus, same(focusNode));
    _expectOutlineMatches(tester, find.byKey(_targetKey));

    // Still focused, but layout collapses to zero: the stale outline must go.
    boxSize.value = Size.zero;
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, same(focusNode));
    expect(find.byKey(_outlineKey), findsNothing);

    // Growth back restores a matching outline.
    boxSize.value = const Size(260, 140);
    await tester.pumpAndSettle();
    _expectOutlineMatches(tester, find.byKey(_targetKey));

    // Unmount the focused widget entirely.
    present.value = false;
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, isNot(same(focusNode)));
    expect(find.byKey(_outlineKey), findsNothing);
    await _expectStableFrames(tester);
  });

  testWidgets(
    'self-managed focus is ignored and ensureVisible is not repeated on frames',
    (tester) async {
      final controller = _CountingScrollController();
      addTearDown(controller.dispose);
      final selfNode = TvSelfManagedFocusNode(debugLabel: 'self-managed');
      addTearDown(selfNode.dispose);
      final normalNode = FocusNode(debugLabel: 'normal-offscreen');
      addTearDown(normalNode.dispose);

      await _pumpApp(
        tester,
        SizedBox(
          width: 800,
          height: 300,
          child: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                for (var i = 0; i < 20; i++)
                  SizedBox(
                    height: 100,
                    child: Center(
                      child: i == 12
                          ? Focus(
                              focusNode: normalNode,
                              child: const SizedBox(
                                key: _targetKey,
                                width: 300,
                                height: 80,
                              ),
                            )
                          : i == 15
                          ? Focus(
                              focusNode: selfNode,
                              child: const SizedBox(
                                width: 300,
                                height: 80,
                              ),
                            )
                          : Text('item $i'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

      // Self-managed focus: no outline and no automatic scroll.
      selfNode.requestFocus();
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(selfNode));
      expect(find.byKey(_outlineKey), findsNothing);
      expect(controller.ensureVisibleCalls, 0);
      expect(controller.offset, 0);

      // Normal off-screen focus scrolls once, then stays stable for frames.
      normalNode.requestFocus();
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(normalNode));
      expect(controller.ensureVisibleCalls, 1);
      expect(controller.offset, greaterThan(0));
      _expectOutlineMatches(tester, find.byKey(_targetKey));

      final focusedOffset = controller.offset;
      for (var i = 0; i < 4; i++) {
        tester.binding.scheduleFrame();
        await tester.pump(const Duration(milliseconds: 100));
        expect(controller.offset, focusedOffset);
        expect(controller.ensureVisibleCalls, 1);
        expect(tester.binding.hasScheduledFrame, isFalse);
        _expectOutlineMatches(tester, find.byKey(_targetKey));
      }

      // Manual page scrolling keeps the user offset and moves the outline along.
      final manualOffset = focusedOffset + 60;
      controller.jumpTo(manualOffset);
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(manualOffset, 0.01));
      expect(controller.ensureVisibleCalls, 1);
      _expectOutlineMatches(tester, find.byKey(_targetKey));
      await _expectStableFrames(tester);
    },
  );

  testWidgets('disposing the indicator stops pending post-frame work', (
    tester,
  ) async {
    final focusNode = FocusNode(debugLabel: 'dispose');
    addTearDown(focusNode.dispose);

    await _pumpApp(
      tester,
      Focus(
        focusNode: focusNode,
        autofocus: true,
        child: const SizedBox(
          key: _targetKey,
          width: 200,
          height: 100,
        ),
      ),
    );
    expect(find.byKey(_outlineKey), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
