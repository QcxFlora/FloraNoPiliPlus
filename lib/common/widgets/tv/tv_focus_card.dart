import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

/// 电视端卡片的焦点包装。
///
/// 解决两个问题：
/// 1. **焦点可见**：默认 Material 卡片的焦点态几乎看不出来，遥控器操作时找不到焦点在哪；
/// 2. **自动滚动**：Flutter 的 [Scrollable] 不会在子控件获得焦点时自动滚动，
///    电视上按方向键走到屏幕外就"失联"了，这里在焦点进入时调用 [Scrollable.ensureVisible]。
///
/// 包装后不改变布局尺寸：描边始终占位，只在获得焦点时改变颜色，避免焦点移动引起抖动。
class TvFocusCard extends StatefulWidget {
  const TvFocusCard({
    super.key,
    required this.child,
    this.borderRadius = 12,
  });

  final Widget child;
  final double borderRadius;

  @override
  State<TvFocusCard> createState() => _TvFocusCardState();
}

class _TvFocusCardState extends State<TvFocusCard> {
  bool _focused = false;

  void _handleFocusChange(bool focused) {
    if (focused == _focused) return;
    setState(() => _focused = focused);
    if (!focused || !mounted) return;
    // 必须等这一帧布局完成后再滚动，否则拿到的还是旧位置
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final child = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: _handleFocusChange,
      child: widget.child,
    );

    if (!PlatformUtils.isTv) return child;

    final colorScheme = ColorScheme.of(context);
    return AnimatedScale(
      scale: _focused ? 1.03 : 1.0,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius + 2),
          border: Border.all(
            color: _focused ? colorScheme.primary : Colors.transparent,
            width: 3,
          ),
        ),
        child: child,
      ),
    );
  }
}
