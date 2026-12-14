import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

abstract final class TvLayoutSpec {
  static const double playerWidthRatio = 0.67;
  static const double twoColumnMinWidth = 900;
  static const double minRightPanelWidth = 280;
  static const pageInset = EdgeInsets.all(FloraTokens.sp3);
}

/// 宽屏把播放器和简介放在同一栏。窄屏将选集和推荐接在简介后。
class TvVideoLayout extends StatelessWidget {
  const TvVideoLayout({
    super.key,
    required this.playerBuilder,
    required this.details,
    required this.sidebar,
    this.onRelatedScroll,
  });

  final Widget Function(double width, double height) playerBuilder;
  final List<Widget> details;
  final List<Widget> sidebar;

  /// 「选集 + 相关推荐」所在那个滚动视图的滚动通知。
  ///
  /// 宽屏是右侧栏，窄屏是左侧同一条自然滚动；页面用它做触底加载，
  /// 不需要把 ScrollController 从布局里漏出去。
  final bool Function(ScrollNotification notification)? onRelatedScroll;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(
          0.0,
          constraints.maxWidth - TvLayoutSpec.pageInset.horizontal,
        );
        final twoColumn =
            sidebar.isNotEmpty &&
            constraints.maxWidth >= TvLayoutSpec.twoColumnMinWidth;
        final playerWidth = twoColumn
            ? math.min(
                width * TvLayoutSpec.playerWidthRatio,
                width - TvLayoutSpec.minRightPanelWidth - FloraTokens.sp5,
              )
            : width;
        final playerHeight = playerWidth / Style.aspectRatio16x9;
        final player = SliverToBoxAdapter(
          child: SizedBox(
            width: playerWidth,
            height: playerHeight,
            child: playerBuilder(playerWidth, playerHeight),
          ),
        );

        Widget scrollView(
          String id,
          List<Widget> slivers, {
          bool Function(ScrollNotification notification)? onScroll,
        }) {
          final view = CustomScrollView(
            key: PageStorageKey(id),
            primary: false,
            slivers: slivers,
          );
          if (onScroll == null) return view;
          return NotificationListener<ScrollNotification>(
            onNotification: onScroll,
            child: view,
          );
        }

        return Padding(
          padding: TvLayoutSpec.pageInset,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: playerWidth,
                child: scrollView(
                  'tvVideoDetails',
                  [
                    player,
                    ...details,
                    if (!twoColumn) ...sidebar,
                  ],
                  onScroll: twoColumn ? null : onRelatedScroll,
                ),
              ),
              if (twoColumn) ...[
                VerticalDivider(
                  width: FloraTokens.sp5,
                  thickness: FloraTokens.hairline,
                  color: FloraTokens.line(ColorScheme.of(context)),
                ),
                Expanded(
                  child: scrollView(
                    'tvVideoSidebar',
                    sidebar,
                    onScroll: onRelatedScroll,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class TvVideoSection extends StatelessWidget {
  const TvVideoSection({super.key, required this.en, required this.zh});

  final String en;
  final String zh;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Column(
      spacing: FloraTokens.sp2,
      children: [
        FloraSectionLabel(en: en, zh: zh),
        const FloraStructureLine(),
      ],
    ),
  );
}

/// 三个相邻操作在窄栏时作为一组换行，评论始终紧接收藏。
class TvVideoActions extends StatelessWidget {
  const TvVideoActions({
    super.key,
    required this.favorite,
    required this.comment,
    required this.watchLater,
    this.leading = const [],
    this.trailing = const [],
  });

  final Widget favorite;
  final Widget? comment;
  final Widget watchLater;
  final List<Widget> leading;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: FloraTokens.sp2,
    runSpacing: FloraTokens.sp2,
    children: [
      ...leading,
      Wrap(
        spacing: FloraTokens.sp2,
        runSpacing: FloraTokens.sp2,
        children: [favorite, ?comment, watchLater],
      ),
      ...trailing,
    ],
  );
}

/// 扁平操作按钮，允许较窄的页面自动换行而不缩小按键尺寸。
class TvVideoAction extends StatelessWidget {
  const TvVideoAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.detail,
    this.selected = false,
    this.focusNode,
    this.onLongPress,
  });

  final String label;
  final String? detail;
  final bool selected;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return OutlinedButton(
      focusNode: focusNode,
      onPressed: onPressed,
      onLongPress: onLongPress,
      style: OutlinedButton.styleFrom(
        foregroundColor: selected ? scheme.primary : scheme.onSurface,
        minimumSize: const Size(0, FloraTokens.buttonHeight),
        padding: const EdgeInsets.symmetric(
          horizontal: FloraTokens.sp3,
          vertical: FloraTokens.sp2,
        ),
        shape: const RoundedRectangleBorder(),
        side: BorderSide(
          color: selected ? scheme.primary : FloraTokens.line(scheme),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        // 只改字号，字族/字重/字距都从主题 label 继承：写死 const TextStyle
        // 会把主题字族丢掉，内置字库（HarmonyOS Sans SC）下就退回系统字甚至方块。
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: FloraTokens.fontContentSmall,
        ),
      ),
      child: Text(detail == null ? label : '$label  $detail'),
    );
  }
}

TraversalDirection? _arrowDirection(LogicalKeyboardKey key) => switch (key) {
  LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
  LogicalKeyboardKey.arrowRight => TraversalDirection.right,
  LogicalKeyboardKey.arrowUp => TraversalDirection.up,
  LogicalKeyboardKey.arrowDown => TraversalDirection.down,
  _ => null,
};

bool _isBackKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.escape ||
    key == LogicalKeyboardKey.browserBack ||
    key == LogicalKeyboardKey.goBack ||
    key == LogicalKeyboardKey.gameButtonB;

bool _isOkKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.enter ||
    key == LogicalKeyboardKey.numpadEnter ||
    key == LogicalKeyboardKey.select ||
    key == LogicalKeyboardKey.gameButtonA ||
    key == LogicalKeyboardKey.space;

/// TV 模态弹层有自己的焦点域，实体按键和虚拟遥控器的 Intent 共用遍历。
class TvPanelFocusShell extends StatefulWidget {
  const TvPanelFocusShell({
    super.key,
    required this.onClose,
    required this.child,
    this.autofocus = true,
  });

  final VoidCallback onClose;
  final Widget child;
  final bool autofocus;

  @override
  State<TvPanelFocusShell> createState() => _TvPanelFocusShellState();
}

class _TvPanelFocusShellState extends State<TvPanelFocusShell> {
  final _scope = FocusScopeNode(debugLabel: 'tvVideoPanel');

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scope.focusedChild == null) _scope.nextFocus();
      });
    }
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: <Type, Action<Intent>>{
        DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
          onInvoke: (intent) {
            FocusManager.instance.primaryFocus?.focusInDirection(
              intent.direction,
            );
            return null;
          },
        ),
      },
      child: FocusScope(
        node: _scope,
        onKeyEvent: (node, event) {
          final key = event.logicalKey;
          if (_isBackKey(key)) {
            if (event is KeyDownEvent) widget.onClose();
            return KeyEventResult.handled;
          }
          final direction = _arrowDirection(key);
          if (direction != null) {
            if (event is KeyDownEvent || event is KeyRepeatEvent) {
              FocusManager.instance.primaryFocus?.focusInDirection(direction);
            }
            return KeyEventResult.handled;
          }
          if (_isOkKey(key)) {
            final focus = FocusManager.instance.primaryFocus?.context;
            if (event is KeyDownEvent && focus != null) {
              Actions.maybeInvoke(focus, const ActivateIntent());
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: widget.child,
      ),
    );
  }
}
