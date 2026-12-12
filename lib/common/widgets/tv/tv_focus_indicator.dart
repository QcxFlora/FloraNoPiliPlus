import 'package:material_ui/material_ui.dart';

/// 电视端全局焦点指示 + 自动滚动。
///
/// 为什么是"全局"而不是逐个列表包 `TvFocusCard`：
/// - 列表太多（推荐、热门、搜索、收藏、历史、番剧、直播…），逐个包必然漏；
/// - `InkWell` 的 focusColor 画在 Material 的墨迹层，被不透明封面挡住，
///   电视上一米外根本看不出焦点在哪；
/// - 在整棵树之上用一个 Overlay 画描边，任何能获得焦点的控件都能被看见。
///
/// 两件事：
/// 1. 焦点变化时给焦点控件画一圈主色描边（带轻微发光）；
/// 2. 同时调用 [Scrollable.ensureVisible]，让焦点移出屏幕时列表自动滚动。
///
/// 仅在 [PlatformUtils.isTv] 为真时由 `main.dart` 挂载。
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
      if (current == null) {
        if (_rect != null) setState(() => _rect = null);
        return;
      }
      _sync(current);
    });
  }

  void _sync(FocusNode node) {
    if (!mounted || !identical(node, FocusManager.instance.primaryFocus)) return;
    final context = node.context;
    if (context == null) return;

    // 先画在当前位置，避免等滚动动画结束才出现（那样会明显滞后）
    _measure(node);

    // 焦点移出可视区域时把列表滚过来。没有可滚动祖先时这是空操作。
    Scrollable.ensureVisible(
      context,
      alignment: 0.5,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ).then<void>(
      (_) {},
      // 页面在滚动动画结束前被销毁时会抛 ScrollPosition disposed，忽略即可
      onError: (Object _) {},
    ).whenComplete(() {
      if (!mounted) return;
      // 滚动结束后坐标会变，再量一次
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _measure(node);
      });
    });
  }

  void _measure(FocusNode node) {
    if (!mounted) return;
    final context = node.context;
    final renderObject = context?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached || !renderObject.hasSize) {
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
            left: rect.left - 4,
            top: rect.top - 4,
            width: rect.width + 8,
            height: rect.height + 8,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  // 一米外也要看得见：4px 描边 + 外发光
                  border: Border.all(color: primary, width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: primary.withValues(alpha: 0.55),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
