import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

/// 电视端大号覆盖控制层。
///
/// 交互设计（配合 PlayerFocus 使用）：
/// - 遥控器任意有效按键 -> [show]：只呼出、不抢焦点，4 秒无操作自动隐藏；
/// - 菜单键 -> [toggleAndFocus]：呼出并把焦点移入本层，左右方向键切换按钮、OK 触发，
///   再按菜单键收起；
/// - 收起后把焦点还给呼出前的节点（播放器的 Focus），避免遥控器按键落到别处。
///
/// 每个按钮 >= 84x92（满足 >=56x56 的触控/焦点目标），聚焦时白底高亮，远距离可辨认。
class TvPlayerControls extends StatefulWidget {
  const TvPlayerControls({
    super.key,
    required this.controller,
    required this.onExit,
    this.onEpisodes,
    this.onQuality,
  });

  final PlPlayerController controller;

  /// 退出播放（全屏时由调用方决定先退出全屏）
  final VoidCallback onExit;

  /// 选集
  final VoidCallback? onEpisodes;

  /// 清晰度
  final VoidCallback? onQuality;

  @override
  State<TvPlayerControls> createState() => TvPlayerControlsState();
}

class TvPlayerControlsState extends State<TvPlayerControls> {
  static const Duration _autoHideAfter = Duration(seconds: 4);
  static const Size _buttonSize = Size(84, 92);

  final FocusNode _focusNode = FocusNode(debugLabel: 'tvPlayerControls');
  FocusNode? _previousFocus;
  Timer? _hideTimer;
  Timer? _refreshTimer;
  bool _visible = false;
  bool _collapsing = false;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _refreshTimer?.cancel();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!mounted) return;
    if (_focusNode.hasFocus) {
      // 焦点进入时刷新一次，让当前按钮高亮
      if (_visible) setState(() {});
    } else if (_visible) {
      // 焦点被别处抢走（弹出面板等），直接收起，但不要回抢焦点
      _collapse(restoreFocus: false);
    }
  }

  /// 呼出控制层（不抢焦点）
  void show() {
    if (!mounted) return;
    if (!_visible) {
      setState(() => _visible = true);
    }
    _restartTimers();
  }

  /// 呼出并让焦点进入控制层（菜单键）
  void focusFirst() {
    if (!mounted) return;
    if (!_visible) {
      final currentFocus = FocusManager.instance.primaryFocus;
      if (currentFocus != null && currentFocus != _focusNode) {
        _previousFocus = currentFocus;
      }
      setState(() => _visible = true);
    }
    _restartTimers();
    _focusNode.requestFocus();
  }

  /// 菜单键：展开/收起控制层
  void toggleAndFocus() {
    if (_visible && _focusNode.hasFocus) {
      _collapse();
    } else {
      focusFirst();
    }
  }

  void _restartTimers() {
    _hideTimer?.cancel();
    _hideTimer = Timer(_autoHideAfter, () => _collapse());
    // playerStatus 不是可监听对象，展示期间定时刷新，保证播放/暂停图标正确
    _refreshTimer ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && _visible) setState(() {});
    });
  }

  void _collapse({bool restoreFocus = true}) {
    if (_collapsing || !mounted) return;
    _collapsing = true;
    _hideTimer?.cancel();
    _hideTimer = null;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    if (_visible) {
      setState(() => _visible = false);
    }
    if (_focusNode.hasFocus) {
      _focusNode.unfocus();
    }
    if (restoreFocus) {
      final previous = _previousFocus;
      _previousFocus = null;
      // 把焦点还给播放器，否则方向键/OK 会落到页面上的其它控件
      previous?.requestFocus();
    }
    _collapsing = false;
  }

  bool _isActivateKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.space ||
      key == LogicalKeyboardKey.gameButtonA;

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final isDown = event is KeyDownEvent;

    if (_isActivateKey(key)) {
      if (isDown) _activate();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp) {
      if (isDown) _move(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown) {
      if (isDown) _move(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.contextMenu) {
      if (isDown) _collapse();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.browserBack) {
      if (isDown) _collapse();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      if (isDown) {
        widget.controller.onDoubleTapCenter();
        _restartTimers();
      }
      return KeyEventResult.handled;
    }
    // 其余按键不消费，交给祖先节点 PlayerFocus 继续处理
    return KeyEventResult.ignored;
  }

  void _move(int delta) {
    final length = _buildActions().length;
    if (length == 0) return;
    setState(() {
      _index = (_index + delta) % length;
      if (_index < 0) _index += length;
    });
    _restartTimers();
  }

  void _activate() {
    final actions = _buildActions();
    if (actions.isEmpty) return;
    var index = _index;
    if (index >= actions.length) index = actions.length - 1;
    if (index < 0) index = 0;
    actions[index].onTap();
    _restartTimers();
  }

  List<_TvAction> _buildActions() {
    final ctr = widget.controller;
    final isPlaying = ctr.playerStatus.isPlaying;
    final isFullScreen = ctr.isFullScreen.value;
    return <_TvAction>[
      _TvAction(
        icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
        label: isPlaying ? '暂停' : '播放',
        onTap: ctr.onDoubleTapCenter,
      ),
      _TvAction(
        icon: Icons.replay_10_rounded,
        label: '后退10秒',
        onTap: () => ctr.onBackward(const Duration(seconds: 10)),
      ),
      _TvAction(
        icon: Icons.forward_10_rounded,
        label: '前进10秒',
        onTap: () => ctr.onForward(const Duration(seconds: 10)),
      ),
      _TvAction(
        icon: Icons.video_library_rounded,
        label: '选集',
        onTap: () {
          _collapse(restoreFocus: false);
          widget.onEpisodes?.call();
        },
      ),
      _TvAction(
        icon: Icons.high_quality_rounded,
        label: '清晰度',
        onTap: () {
          _collapse(restoreFocus: false);
          widget.onQuality?.call();
        },
      ),
      _TvAction(
        icon: isFullScreen
            ? Icons.fullscreen_exit_rounded
            : Icons.fullscreen_rounded,
        label: isFullScreen ? '退出全屏' : '全屏',
        onTap: () => ctr.triggerFullScreen(status: !isFullScreen),
      ),
      _TvAction(
        icon: Icons.logout_rounded,
        label: '退出',
        onTap: () {
          _collapse(restoreFocus: false);
          widget.onExit();
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final actions = _buildActions();
    var index = _index;
    if (index >= actions.length) index = actions.length - 1;
    if (index < 0) index = 0;
    final hasFocus = _focusNode.hasFocus;
    return IgnorePointer(
      ignoring: !_visible,
      child: AnimatedOpacity(
        opacity: _visible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 28),
            child: Focus(
              focusNode: _focusNode,
              canRequestFocus: _visible,
              onKeyEvent: _onKeyEvent,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xA6000000),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: hasFocus ? Colors.white70 : Colors.white24,
                    width: 1.5,
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 14,
                  runSpacing: 12,
                  children: [
                    for (var i = 0; i < actions.length; i++)
                      _TvActionButton(
                        action: actions[i],
                        focused: _visible && hasFocus && i == index,
                        size: _buttonSize,
                        onTap: () {
                          _index = i;
                          _activate();
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TvAction {
  const _TvAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _TvActionButton extends StatelessWidget {
  const _TvActionButton({
    required this.action,
    required this.focused,
    required this.size,
    required this.onTap,
  });

  final _TvAction action;
  final bool focused;
  final Size size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = focused ? Colors.black : Colors.white;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          color: focused ? Colors.white : const Color(0x40FFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: focused ? Colors.white : Colors.white30,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(action.icon, size: 32, color: foreground),
            const SizedBox(height: 6),
            Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: foreground,
                fontWeight: focused ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
