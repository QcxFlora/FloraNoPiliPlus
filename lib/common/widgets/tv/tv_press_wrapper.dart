import 'dart:async';

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/physics.dart'
    show SpringDescription, SpringSimulation, Tolerance;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyRepeatEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

/// The on-screen remote's long OK uses the same card action as hardware OK.
class TvLongActivateIntent extends Intent {
  const TvLongActivateIntent();
}

/// 遥控器「短按 / 长按 OK」识别器，附带按压反馈。
///
/// 背景：列表卡片原来靠 [InkWell.onLongPress] 识别长按，但那是**触摸**手势，
/// 遥控器按 OK 根本不会触发。而 [InkWell.onTap] 又是「按下即触发」，
/// 没法区分长短按。
///
/// 做法：把自己挂在卡片外面，作为 Focus 树上的**祖先**拦截按键。
/// 按键事件从被聚焦的 InkWell 节点往外冒泡，会先经过这里，
/// 于是可以在变成 ActivateIntent 之前把事件吃掉：
/// - 按下后 450ms 内松开 → 短按（[onShortPress]）
/// - 按住超过 450ms → 长按（[onLongPress]），松开时不再触发短按
///
/// 传入 `onLongPress: null` 时进入**纯短按模式**：不启动长按计时器，
/// 按下只给按压反馈，松手才触发 [onShortPress]；并额外支持空格键
/// （播放控制层原有 OK/空格触发动作的语义）。长按模式与虚拟遥控的
/// [TvLongActivateIntent] 保持原样。
///
/// 按压反馈借鉴 lilt（commit 18201d7f…，MIT）的「按下只给反馈、松手才触发」：
/// 按下时用无过冲的 140ms 弹簧轻微缩小，松开时用带一次小回弹的 340ms 弹簧
/// 回到原尺寸。缩放只发生在 paint 阶段（[Transform.scale] 且关闭
/// `transformHitTests`），不改变布局、命中范围或焦点。系统开启
/// `disableAnimations`（减少动态效果）时完全不缩放。
///
/// 非电视端直接返回 child，一行行为都不改。
class TvPressWrapper extends StatefulWidget {
  const TvPressWrapper({
    super.key,
    required this.onShortPress,
    this.onLongPress,
    required this.child,
  });

  /// 短按：打开视频页（详情页），或纯短按模式下的动作回调
  final VoidCallback onShortPress;

  /// 长按：直接开始播放；为 null 时是纯短按模式（不拦截长按计时）
  final VoidCallback? onLongPress;

  final Widget child;

  /// 判定长按的时长。太短容易误触，太长手感迟钝。
  static const Duration longPressDuration = Duration(milliseconds: 450);

  /// 按下时的视觉缩放。只缩 2%，保持 Rhine 的克制，不改变卡片几何。
  static const double pressedScale = 0.98;

  @override
  State<TvPressWrapper> createState() => _TvPressWrapperState();
}

class _TvPressWrapperState extends State<TvPressWrapper>
    with SingleTickerProviderStateMixin {
  // These follow lilt's `anim.Interactive` (response 0.14, damping 1) and
  // `ui.CursorRelease` (response 0.57, damping 0.4) but are shortened for a TV
  // remote: 140ms press with no overshoot, 340ms release with one light bounce.
  static final SpringDescription _pressSpring =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 140),
      );
  static final SpringDescription _releaseSpring =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 340),
        bounce: 0.5,
      );
  static const Tolerance _tolerance = Tolerance(
    distance: 0.0002,
    velocity: 0.001,
  );

  AnimationController? _press;
  Timer? _timer;
  bool _longFired = false;
  LogicalKeyboardKey? _shortPressed;
  bool _reduceMotion = false;

  bool get _shortOnly => widget.onLongPress == null;

  AnimationController get _pressController =>
      _press ??= AnimationController.unbounded(vsync: this, value: 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Non-TV wrappers return the child untouched, so they must not subscribe
    // every card to MediaQuery changes just for an animation that never runs.
    if (!PlatformUtils.isTv) return;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce == _reduceMotion) return;
    _reduceMotion = reduce;
    if (!reduce) return;
    // Turning reduced motion on mid-press must stop the current motion, not
    // let a running spring finish.
    final controller = _press;
    if (controller != null) {
      controller
        ..stop()
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _press?.dispose();
    super.dispose();
  }

  void _showPressed({required bool pressed}) {
    if (!PlatformUtils.isTv || _reduceMotion) return;
    final target = pressed ? TvPressWrapper.pressedScale : 1.0;
    final controller = pressed ? _pressController : _press;
    // A route push can make focus leave while a card is already at rest.
    // Do not start an empty 1 -> 1 spring in that case.
    if (controller == null) return;
    if (!controller.isAnimating &&
        (controller.value - target).abs() < 0.0005 &&
        controller.velocity.abs() < 0.001) {
      return;
    }
    controller.animateWith(
      SpringSimulation(
        pressed ? _pressSpring : _releaseSpring,
        controller.value,
        target,
        controller.velocity,
        tolerance: _tolerance,
        snapToEnd: true,
      ),
    );
  }

  bool _isActivateKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.gameButtonA ||
      (_shortOnly && key == LogicalKeyboardKey.space);

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (!_isActivateKey(event.logicalKey)) return KeyEventResult.ignored;

    if (_shortOnly) {
      switch (event) {
        case KeyDownEvent():
          _shortPressed = event.logicalKey;
          _showPressed(pressed: true);
          // 吃掉按下事件，避免 InkWell/Shortcuts 立刻当成 tap
          return KeyEventResult.handled;

        case KeyRepeatEvent():
          return KeyEventResult.handled;

        case KeyUpEvent():
          final pending = _shortPressed;
          _shortPressed = null;
          _showPressed(pressed: false);
          // 只认同一物理按键的松开，避免 Enter 按住时另一键松开误触发。
          if (pending == event.logicalKey) widget.onShortPress();
          return KeyEventResult.handled;

        default:
          return KeyEventResult.ignored;
      }
    }

    switch (event) {
      case KeyDownEvent():
        _longFired = false;
        _timer?.cancel();
        _showPressed(pressed: true);
        _timer = Timer(TvPressWrapper.longPressDuration, () {
          _timer = null;
          if (!mounted || !node.hasFocus) return;
          _longFired = true;
          widget.onLongPress!();
        });
        // 吃掉按下事件，避免 InkWell 立刻当成 tap
        return KeyEventResult.handled;

      case KeyRepeatEvent():
        // 部分遥控器长按会连发，这里忽略，交给上面那个计时器
        return KeyEventResult.handled;

      case KeyUpEvent():
        final pending = _timer;
        pending?.cancel();
        _timer = null;
        if (_longFired) {
          _longFired = false;
          _showPressed(pressed: false);
          return KeyEventResult.handled; // 长按已触发，不要再打开详情页
        }
        if (pending != null) widget.onShortPress();
        _showPressed(pressed: false);
        return KeyEventResult.handled;

      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformUtils.isTv) return widget.child;
    final onLongPress = widget.onLongPress;
    final content = onLongPress == null
        ? widget.child
        : Actions(
            actions: {
              TvLongActivateIntent: CallbackAction<TvLongActivateIntent>(
                onInvoke: (_) {
                  onLongPress();
                  return true;
                },
              ),
            },
            child: widget.child,
          );
    // canRequestFocus: false —— 自己不参与焦点遍历，只作为祖先拦截冒泡上来的按键
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKeyEvent,
      onFocusChange: (focused) {
        if (!focused) {
          _timer?.cancel();
          _timer = null;
          _longFired = false;
          _shortPressed = null;
          _showPressed(pressed: false);
        }
      },
      // Keep the same Transform for idle, pressed and reduced-motion frames.
      // Swapping it in/out remounts the child (and its InkWell/Focus), which
      // would drop focus and cancel the press on the first animated frame.
      child: AnimatedBuilder(
        animation: _reduceMotion
            ? const AlwaysStoppedAnimation<double>(1)
            : _pressController,
        child: content,
        builder: (context, child) {
          final scale = _reduceMotion ? 1.0 : _pressController.value;
          return Transform.scale(
            scale: scale,
            alignment: Alignment.center,
            // Cosmetic only: the original layout/hit rect stays authoritative.
            transformHitTests: false,
            child: child,
          );
        },
      ),
    );
  }
}
