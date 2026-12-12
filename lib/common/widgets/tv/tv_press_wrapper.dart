import 'dart:async';

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyRepeatEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

/// 遥控器「短按 / 长按 OK」识别器。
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
/// 非电视端直接返回 child，一行行为都不改。
class TvPressWrapper extends StatefulWidget {
  const TvPressWrapper({
    super.key,
    required this.onShortPress,
    required this.onLongPress,
    required this.child,
  });

  /// 短按：打开视频页（详情页）
  final VoidCallback onShortPress;

  /// 长按：直接开始播放
  final VoidCallback onLongPress;

  final Widget child;

  /// 判定长按的时长。太短容易误触，太长手感迟钝。
  static const Duration longPressDuration = Duration(milliseconds: 450);

  @override
  State<TvPressWrapper> createState() => _TvPressWrapperState();
}

class _TvPressWrapperState extends State<TvPressWrapper> {
  Timer? _timer;
  bool _longFired = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool _isActivateKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.gameButtonA;

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (!_isActivateKey(event.logicalKey)) return KeyEventResult.ignored;

    switch (event) {
      case KeyDownEvent():
        _longFired = false;
        _timer?.cancel();
        _timer = Timer(TvPressWrapper.longPressDuration, () {
          if (!mounted) return;
          _longFired = true;
          widget.onLongPress();
        });
        // 吃掉按下事件，避免 InkWell 立刻当成 tap
        return KeyEventResult.handled;

      case KeyRepeatEvent():
        // 部分遥控器长按会连发，这里忽略，交给上面那个计时器
        return KeyEventResult.handled;

      case KeyUpEvent():
        _timer?.cancel();
        _timer = null;
        if (_longFired) {
          _longFired = false;
          return KeyEventResult.handled; // 长按已触发，不要再打开详情页
        }
        widget.onShortPress();
        return KeyEventResult.handled;

      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformUtils.isTv) return widget.child;
    // canRequestFocus: false —— 自己不参与焦点遍历，只作为祖先拦截冒泡上来的按键
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKeyEvent,
      child: widget.child,
    );
  }
}
