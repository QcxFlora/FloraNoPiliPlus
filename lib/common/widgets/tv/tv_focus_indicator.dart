import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// A composite widget that owns its focus outline and scrolling uses this node.
class TvSelfManagedFocusNode extends FocusNode {
  TvSelfManagedFocusNode({super.debugLabel});
}

/// 电视端全局焦点指示 + 自动滚动。
///
/// 为什么是"全局"而不是逐个列表包 `TvFocusCard`：
/// - 列表太多（推荐、热门、搜索、收藏、历史、番剧、直播…），逐个包必然漏；
/// - `InkWell` 的 focusColor 画在 Material 的墨迹层，被不透明封面挡住，
///   电视上一米外根本看不出焦点在哪；
/// - 在整棵树之上用一个 Overlay 画描边，任何能获得焦点的控件都能被看见。
///
/// 两件事：
/// 1. 焦点变化时给焦点控件画一圈**直角细描边**（1.5px，无圆角、无发光）。
///    这是照 Rhine Music DataBase 的做法（它的 Overlay.qml 就是 `border.width: 1`）：
///    焦点靠一条清晰的线表达，不靠染色、不靠光晕、不靠放大。
/// 2. 焦点**真的快要移出可视区时**才调用 [Scrollable.ensureVisible]，
///    并且把焦点停在视口 35% 处，不让它贴着上下边缘。
///
/// 仅在电视模式下由 `main.dart` 挂载。
class TvFocusIndicator extends StatefulWidget {
  const TvFocusIndicator({super.key, required this.child});

  final Widget child;

  @override
  State<TvFocusIndicator> createState() => _TvFocusIndicatorState();
}

class _TvFocusIndicatorState extends State<TvFocusIndicator> {
  /// 焦点控件的屏幕矩形（逻辑像素）；null 表示当前没有需要提示的焦点
  Rect? _rect;
  FocusNode? _node;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_handleFocusChange);
    // 首帧后补一次：启动时焦点可能已经存在，不会再收到变化回调
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleFocusChange());
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_handleFocusChange);
    super.dispose();
  }

  void _handleFocusChange() {
    final node = FocusManager.instance.primaryFocus;
    if (identical(node, _node)) return;
    _node = node;
    // 焦点回调可能发生在布局过程中（比如 autofocus），这里一律推迟到帧后，
    // 既避免 setState during build，也保证拿到的坐标是本帧布局后的
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = FocusManager.instance.primaryFocus;
      if (!identical(current, node)) return;
      if (current == null || current is TvSelfManagedFocusNode) {
        if (_rect != null) setState(() => _rect = null);
        return;
      }
      _sync(current);
    });
  }

  void _sync(FocusNode node) {
    if (!mounted || !identical(node, FocusManager.instance.primaryFocus)) {
      return;
    }
    final context = node.context;
    if (context == null) return;

    // 先画在当前位置，避免等滚动动画结束才出现（那样会明显滞后）
    _measure(node);

    // 已经舒舒服服在可视区里就别动——否则每次焦点变化都会把列表"吸"到固定位置，
    // 相邻卡片之间来回按方向键时画面会一直抖。
    if (_isComfortablyVisible(context)) return;

    // 需要滚动时，让焦点停在视口 35%（纵向）/ 25%（横向）处，
    // 而不是贴着上下边缘——遥控器长按连发时视线才追得上。
    final axis = Scrollable.maybeOf(context)?.position.axis ?? Axis.vertical;
    Scrollable.ensureVisible(
          context,
          alignment: axis == Axis.vertical ? 0.35 : 0.25,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
        )
        .then<void>(
          (_) {},
          // 页面在滚动动画结束前被销毁时会抛 ScrollPosition disposed，忽略即可
          onError: (Object _) {},
        )
        .whenComplete(() {
          if (!mounted) return;
          // 滚动结束后坐标会变，再量一次
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _measure(node);
          });
        });
  }

  /// 焦点是否已经"舒服地"落在可视区里（四周留 12% 边距）。
  ///
  /// 留边距是为了让用户知道「上面/下面还有内容」，同时避免贴边。
  bool _isComfortablyVisible(BuildContext context) {
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return true; // 没有可滚动祖先，不用滚
    final viewport = scrollable.context.findRenderObject();
    final renderObject = context.findRenderObject();
    if (viewport is! RenderBox ||
        renderObject is! RenderBox ||
        !viewport.hasSize ||
        !renderObject.hasSize) {
      return true; // 拿不到尺寸时宁可不滚
    }
    final viewRect = viewport.localToGlobal(Offset.zero) & viewport.size;
    final itemRect =
        renderObject.localToGlobal(Offset.zero) & renderObject.size;
    final marginX = viewRect.width * 0.12;
    final marginY = viewRect.height * 0.12;
    return itemRect.top >= viewRect.top + marginY &&
        itemRect.bottom <= viewRect.bottom - marginY &&
        itemRect.left >= viewRect.left + marginX &&
        itemRect.right <= viewRect.right - marginX;
  }

  void _measure(FocusNode node) {
    if (!mounted || !identical(node, FocusManager.instance.primaryFocus)) {
      return;
    }
    final context = node.context;
    final renderObject = context?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return;
    }
    final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    if (rect.isEmpty) return;
    // 整屏大小的焦点（比如焦点落在 Scrollable 本身）画个框没有意义，直接不画
    final screen = MediaQuery.maybeSizeOf(this.context);
    if (screen != null &&
        rect.width > screen.width * 0.9 &&
        rect.height > screen.height * 0.9) {
      if (_rect != null) setState(() => _rect = null);
      return;
    }
    if (_rect == rect) return;
    setState(() => _rect = rect);
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (_rect case final rect?)
          AnimatedPositioned(
            // 位置变化时有轻微跟随动画，视线容易追上
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            left: rect.left - 2,
            top: rect.top - 2,
            width: rect.width + 4,
            height: rect.height + 4,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  // 直角 + 细线，和 Rhine 的档案终端一致。
                  // 圆角会让人误以为是"卡片"，而卡片在这套视觉里是被明确禁止的。
                  borderRadius: BorderRadius.zero,
                  border: Border.all(
                    color: primary,
                    width: FloraTokens.focusWidth,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
