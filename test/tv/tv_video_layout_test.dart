import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _playerBox = ValueKey('tv-video-player');
const _relatedKey = ValueKey('tv-video-related');
const _favoriteKey = ValueKey('tv-video-favorite');
const _commentKey = ValueKey('tv-video-comment');
const _watchLaterKey = ValueKey('tv-video-watch-later');
const _actionKeys = [_favoriteKey, _commentKey, _watchLaterKey];

const _detailsScroll = PageStorageKey<String>('tvVideoDetails');
const _sidebarScroll = PageStorageKey<String>('tvVideoSidebar');

class _Focuses {
  final player = FocusNode(debugLabel: 'tvVideoPlayer');
  final related = FocusNode(debugLabel: 'tvVideoRelated');
  final favorite = FocusNode(debugLabel: 'tvVideoFavorite');
  final comment = FocusNode(debugLabel: 'tvVideoComment');
  final watchLater = FocusNode(debugLabel: 'tvVideoWatchLater');

  late final actions = [favorite, comment, watchLater];

  void dispose() {
    player.dispose();
    related.dispose();
    favorite.dispose();
    comment.dispose();
    watchLater.dispose();
  }
}

/// A small page-shaped fixture around the real [TvVideoLayout]. The player is
/// the only autofocus target, just like the TV detail page hands focus to the
/// player first. Favorite/comment/watch-later stay in the left details column;
/// the right sidebar is a separate focusable related-video entry.
class _DetailFixture extends StatelessWidget {
  const _DetailFixture({required this.focuses, required this.belowFoldGap});

  final _Focuses focuses;
  final double belowFoldGap;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: TvVideoLayout(
        playerBuilder: (width, height) => Focus(
          focusNode: focuses.player,
          autofocus: true,
          child: SizedBox(
            key: _playerBox,
            width: width,
            height: height,
            child: const ColoredBox(color: Color(0xFF303030)),
          ),
        ),
        details: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: belowFoldGap),
              child: TvVideoActions(
                favorite: TvVideoAction(
                  key: _favoriteKey,
                  label: '收藏',
                  focusNode: focuses.favorite,
                  onPressed: () {},
                ),
                comment: TvVideoAction(
                  key: _commentKey,
                  label: '评论',
                  focusNode: focuses.comment,
                  onPressed: () {},
                ),
                watchLater: TvVideoAction(
                  key: _watchLaterKey,
                  label: '稍后再看',
                  focusNode: focuses.watchLater,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ],
        sidebar: [
          const TvVideoSection(en: 'RELATED', zh: '相关推荐'),
          SliverToBoxAdapter(
            child: Focus(
              focusNode: focuses.related,
              child: Container(
                key: _relatedKey,
                height: 96,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFF505050)),
                ),
                child: const Text('相关推荐 / 选集'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required Size surface,
  required _Focuses focuses,
  double belowFoldGap = 0,
}) async {
  tester.view.physicalSize = surface;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _DetailFixture(focuses: focuses, belowFoldGap: belowFoldGap),
  );
  await tester.pumpAndSettle();
}

FocusNode? _focusedAction(_Focuses focuses) {
  for (final action in focuses.actions) {
    if (action.hasFocus) return action;
  }
  return null;
}

void main() {
  testWidgets(
    'wide detail page: right arrow and intent both enter the related sidebar',
    (
      tester,
    ) async {
      final focuses = _Focuses();
      addTearDown(focuses.dispose);
      await _pump(
        tester,
        surface: const Size(1280, 800),
        focuses: focuses,
      );

      expect(focuses.player.hasFocus, isTrue);
      expect(find.byKey(_sidebarScroll), findsOneWidget);
      expect(find.byKey(_detailsScroll), findsOneWidget);

      final playerRect = tester.getRect(find.byKey(_playerBox));
      final sidebarRect = tester.getRect(find.byKey(_sidebarScroll));
      expect(
        sidebarRect.left,
        greaterThan(playerRect.right),
        reason: 'wide layouts keep related videos in the right scroll view',
      );
      expect(
        tester.getRect(find.byKey(_favoriteKey)).right,
        lessThan(sidebarRect.left),
        reason: 'favorite/comment/watch-later stay in the left details column',
      );
      expect(
        tester.getRect(find.byKey(_relatedKey)).left,
        greaterThan(playerRect.right),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();

      expect(
        focuses.player.hasFocus,
        isFalse,
        reason: 'the player releases focus',
      );
      expect(
        focuses.related.hasFocus,
        isTrue,
        reason: 'a real right key reaches the related sidebar',
      );

      focuses.player.requestFocus();
      await tester.pumpAndSettle();
      expect(focuses.player.hasFocus, isTrue);

      Actions.invoke(
        focuses.player.context!,
        const DirectionalFocusIntent(TraversalDirection.right),
      );
      await tester.pumpAndSettle();

      expect(
        focuses.player.hasFocus,
        isFalse,
        reason: 'the virtual remote intent shares the same navigation',
      );
      expect(focuses.related.hasFocus, isTrue);
    },
  );

  testWidgets('narrow detail page: down arrow scrolls operations into view', (
    tester,
  ) async {
    final focuses = _Focuses();
    addTearDown(focuses.dispose);
    await _pump(
      tester,
      surface: const Size(720, 800),
      focuses: focuses,
      // The player is 696x391.5; this pushes the left-column operation row
      // below the 800px viewport. It is still built because its sliver starts
      // at the player's bottom, so directional traversal can reach it.
      belowFoldGap: 400,
    );

    expect(focuses.player.hasFocus, isTrue);
    expect(find.byKey(_sidebarScroll), findsNothing);
    expect(find.byKey(_detailsScroll), findsOneWidget);

    final viewport = tester.getRect(find.byKey(_detailsScroll));
    final hiddenRects = [
      for (final key in _actionKeys) tester.getRect(find.byKey(key)),
    ];
    expect(
      hiddenRects.every((rect) => rect.top >= viewport.bottom),
      isTrue,
      reason: 'narrow layouts append the sidebar after the details content',
    );
    expect(
      hiddenRects.every((rect) => rect.right <= viewport.right),
      isTrue,
      reason: 'operations remain in the left details column',
    );

    final scrollable = find.descendant(
      of: find.byKey(_detailsScroll),
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.pixels, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(focuses.player.hasFocus, isFalse, reason: 'down leaves the player');
    final focused = _focusedAction(focuses);
    expect(focused, isNotNull, reason: 'down reaches an operation below');
    final focusedRect = tester.getRect(
      find.byKey(_actionKeys[focuses.actions.indexOf(focused!)]),
    );
    expect(focusedRect.top, greaterThanOrEqualTo(viewport.top));
    expect(focusedRect.bottom, lessThanOrEqualTo(viewport.bottom + 0.01));
    expect(position.pixels, greaterThan(0));
  });
}
