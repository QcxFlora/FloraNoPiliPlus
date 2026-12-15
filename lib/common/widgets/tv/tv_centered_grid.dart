import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_focus_indicator.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A lazily built grid with one focus target and a separate TV cursor.
///
/// Put this in a bounded viewport. Built cards keep their pointer gestures;
/// [onActivate] and [onLongActivate] handle the remote and provide pointer
/// actions for cards without gestures of their own.
class TvCenteredGrid extends StatefulWidget {
  const TvCenteredGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.onActivate,
    this.columns,
    this.itemExtent,
    this.controller,
    this.onLoadMore,
    this.hasMore,
    this.padding = const EdgeInsets.all(16),
    this.onLongActivate,
    this.focusLabel,
    this.mainAxisSpacing = Style.cardSpace,
    this.crossAxisSpacing = Style.cardSpace,
  }) : assert(itemCount >= 0),
       assert(columns == null || columns > 0),
       assert(
         itemExtent == null || (itemExtent > 0 && itemExtent < double.infinity),
       ),
       assert(mainAxisSpacing >= 0 && mainAxisSpacing < double.infinity),
       assert(crossAxisSpacing >= 0 && crossAxisSpacing < double.infinity);

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final ValueChanged<int> onActivate;
  final int? columns;
  final double? itemExtent;
  final ScrollController? controller;

  /// Loads data only. A returned Future keeps this grid from requesting a
  /// second page while the first is still in flight.
  final FutureOr<void> Function()? onLoadMore;

  /// Read on demand because some controllers learn they reached the end from
  /// an empty response that does not rebuild the list.
  final ValueGetter<bool>? hasMore;
  final EdgeInsets padding;
  final ValueChanged<int>? onLongActivate;
  final String? focusLabel;
  final double mainAxisSpacing;
  final double crossAxisSpacing;

  @override
  State<TvCenteredGrid> createState() => _TvCenteredGridState();
}

typedef _GridGeometry = ({
  int columns,
  double cardWidth,
  double cardHeight,
  double viewportHeight,
  EdgeInsets padding,
  TextDirection direction,
  double mainAxisSpacing,
  double crossAxisSpacing,
});

class _TvCenteredGridState extends State<TvCenteredGrid> {
  static const _stepDuration = Duration(milliseconds: 150);
  static const _loadMoreRetryDelay = Duration(seconds: 1);
  static const _prefetchViewports = 2.5;

  final _focus = TvSelfManagedFocusNode();
  final _internalController = ScrollController();
  final _cursor = ValueNotifier<({int index, double? scrollTarget})>(
    (index: 0, scrollTarget: null),
  );
  _GridGeometry? _geometry;
  int _preferredColumn = 0;
  int _scrollRequest = 0;
  int? _requestedCount;
  Timer? _loadMoreCooldown;
  bool _needsRealignment = false;
  bool _layoutCheckPending = false;
  bool _scrollFramePending = false;
  bool _repeatScroll = false;
  bool _loadMorePending = false;
  bool _loadMoreInFlight = false;
  bool _prefetchActive = true;

  bool get _hasMore =>
      widget.onLoadMore != null && (widget.hasMore?.call() ?? true);

  ScrollController get _controller => widget.controller ?? _internalController;

  ScrollPosition? get _position {
    final controller = _controller;
    if (!controller.hasClients) return null;
    final position = controller.position;
    return position.hasContentDimensions ? position : null;
  }

  double _rowStride(_GridGeometry geometry) =>
      geometry.cardHeight + geometry.mainAxisSpacing;

  double _rowTop(int row, _GridGeometry geometry) =>
      geometry.padding.top + row * _rowStride(geometry);

  bool get _atLastRow {
    final columns = _geometry?.columns;
    return columns != null &&
        widget.itemCount > 0 &&
        _cursor.value.index ~/ columns == (widget.itemCount - 1) ~/ columns;
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_checkLoadMore);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Keep visited tabs mounted for cursor and scroll restoration. Hidden
    // tabs and covered routes do not fill their pagination buffer.
    _prefetchActive =
        TickerMode.of(context) && (ModalRoute.isCurrentOf(context) ?? true);
    if (_prefetchActive) _scheduleLayoutCheck();
  }

  @override
  void didUpdateWidget(TvCenteredGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _internalController).removeListener(
        _checkLoadMore,
      );
      _controller.addListener(_checkLoadMore);
      _clearScrollTarget();
      _scheduleLayoutCheck();
    }
    if (oldWidget.itemCount != widget.itemCount) {
      _requestedCount = null;
      final lastIndex = math.max(0, widget.itemCount - 1);
      if (_cursor.value.index > lastIndex) {
        _clearScrollTarget();
        _cursor.value = (index: lastIndex, scrollTarget: null);
        _needsRealignment = true;
      }
      _scheduleLayoutCheck();
    }
    if (oldWidget.onLoadMore == null && widget.onLoadMore != null) {
      _requestedCount = null;
      _scheduleLayoutCheck();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_checkLoadMore);
    _loadMoreCooldown?.cancel();
    _focus.dispose();
    _internalController.dispose();
    _cursor.dispose();
    super.dispose();
  }

  void _scheduleLayoutCheck() {
    if (_layoutCheckPending) return;
    _layoutCheckPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _layoutCheckPending = false;
      if (!mounted) return;
      if (_needsRealignment && _focus.hasPrimaryFocus && widget.itemCount > 0) {
        _centerOn(_cursor.value.index, jump: true);
      }
      _needsRealignment = false;
      _checkLoadMore();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _checkLoadMore() {
    final geometry = _geometry;
    final position = _position;
    if (geometry == null || position == null || !_prefetchActive) return;
    final reserve = math.max(
      geometry.viewportHeight * _prefetchViewports,
      _rowStride(geometry) * 5,
    );
    // The remote cursor may already be several rows ahead of the animation.
    final ahead = math.max(
      position.pixels,
      _cursor.value.scrollTarget ?? position.pixels,
    );
    if (position.maxScrollExtent - ahead <= reserve ||
        (_focus.hasPrimaryFocus && _atLastRow)) {
      _scheduleLoadMore();
    } else if (!_loadMoreInFlight && !(_loadMoreCooldown?.isActive ?? false)) {
      // A pointer user can leave and revisit the prefetch zone after a failure.
      _requestedCount = null;
    }
  }

  void _scheduleLoadMore({bool retry = false}) {
    if (!_prefetchActive ||
        _loadMorePending ||
        _loadMoreInFlight ||
        !_hasMore ||
        widget.itemCount == 0) {
      return;
    }
    if (_requestedCount == widget.itemCount &&
        (!retry || (_loadMoreCooldown?.isActive ?? false))) {
      return;
    }
    _loadMorePending = true;
    // Appending a page can cause a rebuild. Start the request outside layout.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMorePending = false;
      if (!mounted || !_prefetchActive || !_hasMore || widget.itemCount == 0)
        return;
      unawaited(_loadMore(widget.onLoadMore!, widget.itemCount));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _loadMore(FutureOr<void> Function() callback, int count) async {
    _requestedCount = count;
    _loadMoreInFlight = true;
    try {
      await callback();
    } catch (error) {
      if (kDebugMode) debugPrint('TV feed pagination: $error');
    } finally {
      _loadMoreInFlight = false;
      if (mounted) {
        _loadMoreCooldown?.cancel();
        if (widget.itemCount == count) {
          // An empty/failed page leaves the existing cards and focus intact.
          // A fresh Down at the end can retry after the cooldown.
          _loadMoreCooldown = Timer(_loadMoreRetryDelay, () {});
        } else {
          _scheduleLayoutCheck();
        }
      }
    }
  }

  void _clearScrollTarget() {
    _scrollRequest++;
    _cursor.value = (index: _cursor.value.index, scrollTarget: null);
  }

  void _centerOn(int index, {bool jump = false, bool repeat = false}) {
    final geometry = _geometry;
    final position = _position;
    if (geometry == null || position == null) {
      _cursor.value = (index: index, scrollTarget: null);
      _needsRealignment = true;
      _scheduleLayoutCheck();
      return;
    }
    final rowCenter =
        _rowTop(index ~/ geometry.columns, geometry) + geometry.cardHeight / 2;
    final target = (rowCenter - geometry.viewportHeight / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (_cursor.value.scrollTarget == target && !jump) {
      _cursor.value = (index: index, scrollTarget: target);
      return;
    }

    // Publish the destination first. The overlay uses this offset while the
    // viewport animates, so two centered rows share the exact same cursor Y.
    _scrollRequest++;
    _cursor.value = (index: index, scrollTarget: target);
    if (jump ||
        (position.pixels - target).abs() < 0.01 ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      if (position.pixels != target || position.isScrollingNotifier.value) {
        position.jumpTo(target);
      }
      _clearScrollTarget();
      return;
    }
    _repeatScroll = repeat;
    if (_scrollFramePending) return;
    _scrollFramePending = true;
    // Collapse key repeats delivered in one frame into a single animation.
    // The cursor keeps its exact selected row even before the cards mount.
    WidgetsBinding.instance.scheduleFrameCallback((_) {
      _scrollFramePending = false;
      if (!mounted) return;
      final target = _cursor.value.scrollTarget;
      final position = _position;
      final geometry = _geometry;
      if (target == null || position == null || geometry == null) return;
      final request = _scrollRequest;
      final repeat = _repeatScroll;
      final duration = repeat
          ? Duration(
              milliseconds:
                  (((target - position.pixels).abs() / _rowStride(geometry)) *
                          80)
                      .round()
                      .clamp(80, 220),
            )
          : _stepDuration;
      unawaited(
        position
            .animateTo(
              target,
              duration: duration,
              curve: repeat ? Curves.linear : Curves.easeOutCubic,
            )
            .whenComplete(() {
              if (!mounted || request != _scrollRequest) return;
              _clearScrollTarget();
              // A mouse wheel can cancel the driven scroll before its target.
              if (_focus.hasPrimaryFocus) _chooseVisibleRow();
            }),
      );
    });
  }

  void _chooseVisibleRow() {
    final geometry = _geometry;
    final position = _position;
    if (geometry == null ||
        position == null ||
        widget.itemCount == 0 ||
        _cursor.value.scrollTarget != null) {
      return;
    }
    final index = _cursor.value.index;
    final top = _rowTop(index ~/ geometry.columns, geometry) - position.pixels;
    // A partially visible pointer selection is still valid on focus return.
    if (top + geometry.cardHeight > 0 && top < geometry.viewportHeight) return;

    final firstCenter = geometry.padding.top + geometry.cardHeight / 2;
    final row =
        ((position.pixels + geometry.viewportHeight / 2 - firstCenter) /
                _rowStride(geometry))
            .round()
            .clamp(
              0,
              (widget.itemCount - 1) ~/ geometry.columns,
            );
    final firstInRow = row * geometry.columns;
    _cursor.value = (
      index: math.min(firstInRow + _preferredColumn, widget.itemCount - 1),
      scrollTarget: null,
    );
  }

  bool _move(TraversalDirection direction, {bool repeat = false}) {
    final geometry = _geometry;
    if (geometry == null || widget.itemCount == 0) return false;
    _chooseVisibleRow();
    final index = _cursor.value.index;
    final row = index ~/ geometry.columns;
    final col = index % geometry.columns;
    if (direction == TraversalDirection.up ||
        direction == TraversalDirection.down) {
      final nextRow = row + (direction == TraversalDirection.up ? -1 : 1);
      final firstInRow = nextRow * geometry.columns;
      if (nextRow < 0 || firstInRow >= widget.itemCount) {
        if (direction == TraversalDirection.down && _hasMore) {
          _scheduleLoadMore(retry: !repeat);
          // While a page can still arrive, keep Down and the cursor here.
          return true;
        }
        return false;
      }
      _centerOn(
        math.min(firstInRow + _preferredColumn, widget.itemCount - 1),
        repeat: repeat,
      );
      _checkLoadMore();
      return true;
    }

    final forward =
        (direction == TraversalDirection.right) ==
        (geometry.direction == TextDirection.ltr);
    final nextCol = col + (forward ? 1 : -1);
    final next = row * geometry.columns + nextCol;
    if (nextCol < 0 ||
        nextCol >= geometry.columns ||
        next >= widget.itemCount) {
      return false;
    }
    _preferredColumn = nextCol;
    _cursor.value = (index: next, scrollTarget: _cursor.value.scrollTarget);
    return true;
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
      LogicalKeyboardKey.arrowRight => TraversalDirection.right,
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    // Allow one deliberate edge press to reach the enclosing traversal policy.
    // Repeats stay in this grid when the remote is held at an edge.
    final isRepeat = event is KeyRepeatEvent;
    return _move(direction, repeat: isRepeat) || isRepeat
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  void _activate({bool long = false}) {
    if (widget.itemCount == 0) return;
    _chooseVisibleRow();
    final index = _cursor.value.index;
    if (long) {
      widget.onLongActivate?.call(index);
    } else {
      widget.onActivate(index);
    }
  }

  void _pointerSelection(int index) {
    final geometry = _geometry!;
    _preferredColumn = index % geometry.columns;
    final position = _position;
    if (_cursor.value.scrollTarget != null) {
      _clearScrollTarget();
      // The clicked card is at the current scroll position, including mid-step.
      if (position != null) position.jumpTo(position.pixels);
    }
    _cursor.value = (index: index, scrollTarget: null);
    _focus.requestFocus();
  }

  Widget _buildCard(BuildContext context, int index) => Listener(
    onPointerDown: (event) {
      if ((event.buttons & kPrimaryButton) != 0) _pointerSelection(index);
    },
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onActivate(index),
      onLongPress: widget.onLongActivate == null
          ? null
          : () => widget.onLongActivate?.call(index),
      child: widget.itemBuilder(context, index),
    ),
  );

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth == 0) {
      if (notification is ScrollStartNotification &&
          notification.dragDetails != null) {
        _clearScrollTarget();
      } else if (notification is ScrollEndNotification &&
          _cursor.value.scrollTarget == null &&
          _focus.hasPrimaryFocus) {
        _chooseVisibleRow();
      }
    }
    return false;
  }

  Widget _buildOutline(BuildContext context, _GridGeometry geometry) {
    final color = ColorScheme.of(context).primary;
    return IgnorePointer(
      child: ClipRect(
        child: ListenableBuilder(
          listenable: Listenable.merge([_focus, _cursor]),
          builder: (context, _) {
            if (!_focus.hasPrimaryFocus || widget.itemCount == 0) {
              return const SizedBox.expand();
            }
            final (index: index, scrollTarget: target) = _cursor.value;
            final col = index % geometry.columns;
            final visualColumn = geometry.direction == TextDirection.ltr
                ? col
                : geometry.columns - 1 - col;
            final left =
                geometry.padding.left +
                visualColumn * (geometry.cardWidth + geometry.crossAxisSpacing);
            final top = _rowTop(index ~/ geometry.columns, geometry);
            Widget outline(double offset) => Stack(
              children: [
                Positioned(
                  left: left,
                  top: top - offset,
                  width: geometry.cardWidth,
                  height: geometry.cardHeight,
                  child: DecoratedBox(
                    key: const ValueKey('tv-centered-grid-outline'),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: color,
                        width: FloraTokens.focusWidth,
                      ),
                    ),
                  ),
                ),
              ],
            );
            // Only pointer scrolling needs a per-tick outline update.
            return target != null
                ? outline(target)
                : ListenableBuilder(
                    listenable: _controller,
                    builder: (_, _) => outline(_position?.pixels ?? 0),
                  );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = widget.columns ?? Pref.tvGridColumns;
      final usableWidth = math.max(
        0.0,
        constraints.maxWidth - widget.padding.horizontal,
      );
      final cardWidth = math.max(
        0.0,
        (usableWidth - widget.crossAxisSpacing * (columns - 1)) / columns,
      );
      final cardHeight =
          widget.itemExtent ??
          cardWidth / Style.aspectRatio16x9 +
              MediaQuery.textScalerOf(context).scale(78);
      final geometry = (
        columns: columns,
        cardWidth: cardWidth,
        cardHeight: cardHeight,
        viewportHeight: constraints.maxHeight,
        padding: widget.padding,
        direction: Directionality.of(context),
        mainAxisSpacing: widget.mainAxisSpacing,
        crossAxisSpacing: widget.crossAxisSpacing,
      );
      if (_geometry != geometry) {
        _needsRealignment |= _geometry != null;
        if (_geometry?.columns != columns) {
          _preferredColumn = _cursor.value.index % columns;
        }
        _geometry = geometry;
        _scheduleLayoutCheck();
      }
      return Actions(
        actions: {
          DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
            onInvoke: (intent) =>
                _move(intent.direction) ||
                _focus.focusInDirection(intent.direction),
          ),
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              child: NotificationListener<ScrollNotification>(
                onNotification: _handleScroll,
                child: GridView.builder(
                  controller: _controller,
                  primary: false,
                  padding: widget.padding,
                  scrollCacheExtent: ScrollCacheExtent.pixels(
                    math.min(cardHeight, 160),
                  ),
                  physics: const AlwaysScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: cardHeight,
                    crossAxisSpacing: geometry.crossAxisSpacing,
                    mainAxisSpacing: geometry.mainAxisSpacing,
                  ),
                  itemBuilder: _buildCard,
                  itemCount: widget.itemCount,
                ),
              ),
            ),
            _buildOutline(context, geometry),
            // Reuse the remote press recognizer on a focus host so it cannot
            // scale the scrolling content or the viewport-aligned outline.
            IgnorePointer(
              child: TvPressWrapper(
                onShortPress: _activate,
                onLongPress: widget.onLongActivate == null
                    ? null
                    : () => _activate(long: true),
                child: Focus(
                  focusNode: _focus,
                  debugLabel: widget.focusLabel ?? 'TV grid',
                  canRequestFocus: widget.itemCount > 0,
                  onKeyEvent: _handleKey,
                  onFocusChange: (focused) {
                    if (focused) _chooseVisibleRow();
                  },
                  child: Semantics(
                    label: widget.focusLabel,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
