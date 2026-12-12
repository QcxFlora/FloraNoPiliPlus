import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 电视端页面尺寸：**统一常量，不随设备/分辨率放大**（小 UI 大内容）。
///
/// 布局结构可以按端分叉，但尺寸只能从这里取，
/// 不要写 `PlatformUtils.isTv ? <数字> : <数字>` 这种按设备改尺寸的写法。
abstract final class TvLayoutSpec {
  /// 左栏播放器目标占宽（需求：65%~70%，取 67%）。
  static const double playerWidthRatio = 0.67;

  /// 窗口宽度低于该值（或非电视端）不走两栏，回退原有单栏布局。
  static const double twoColumnMinWidth = 900;

  /// 右栏最小可用宽度；再窄就把播放器撑满，避免右栏被挤成一条缝。
  static const double minRightPanelWidth = 280;
}

/// 电视端两栏骨架：左播放器（16:9）+ 右信息栏。
///
/// 只负责「摆放」，不掺页面业务逻辑；宽度由调用方按 [TvLayoutSpec] 算好传入
/// （播放器宽度本身按 16:9 推导），不做任何设备缩放。
class TvTwoColumnLayout extends StatelessWidget {
  const TvTwoColumnLayout({
    super.key,
    required this.playerWidth,
    required this.playerHeight,
    required this.rightWidth,
    required this.rightHeight,
    required this.player,
    this.right,
  });

  final double playerWidth;
  final double playerHeight;
  final double rightWidth;
  final double rightHeight;
  final Widget player;

  /// 右栏；为 null 时（全屏播放）只显示播放器。
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    final Widget? right = this.right;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: playerWidth,
          height: playerHeight,
          child: player,
        ),
        if (right != null)
          SizedBox(
            width: rightWidth,
            height: rightHeight,
            child: right,
          ),
      ],
    );
  }
}

/// 右栏焦点守卫 + 独立焦点域。
///
/// 播放器整页被 PlayerFocus（player_focus.dart）包了一层，它的 Actions 把
/// DirectionalFocusIntent / ActivateIntent 都映射成「播放器动作」，Focus 的
/// onKeyEvent 也把方向键收走做快进/音量。所以右栏必须自己接管，否则焦点进了右栏
/// 就再也动不了、遥控器也点不响按钮：
/// - 左：交回播放器（对应「向左回播放器」）；
/// - 右 / 上 / 下：在本域内按几何方向遍历；
/// - 确定：重新派发 ActivateIntent，让右栏里的按钮/卡片正常触发；
/// - 其它键（返回等）不拦截，交给系统。
///
/// 传入的 [scopeNode] 用于「进右栏时聚焦右栏第一项」，
/// 由页面在 [TvLayoutSpec] 两栏模式下主动调用 [FocusScopeNode.nextFocus]。
class TvRightPanelFocusGuard extends StatelessWidget {
  const TvRightPanelFocusGuard({
    super.key,
    required this.scopeNode,
    required this.onExitToPlayer,
    required this.child,
  });

  /// 右栏独立焦点域（页面持有，便于从播放器主动把焦点交进来）
  final FocusScopeNode scopeNode;

  /// 从右栏回到播放器的回调。
  final VoidCallback onExitToPlayer;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FocusScope(
      node: scopeNode,
      child: Actions(
        actions: <Type, Action<Intent>>{
          // 手机测试包的虚拟遥控器发的是 Intent（不是按键事件），
          // 这里必须拦下方向 Intent，否则会被外层 PlayerFocus 当成「快进/调音量」。
          DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
            onInvoke: (intent) {
              FocusManager.instance.primaryFocus?.focusInDirection(
                intent.direction,
              );
              return null;
            },
          ),
        },
        child: Focus(
          // 守卫自身不占焦点、不参与遍历，只作为祖先接收冒泡上来的按键
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent) {
              return KeyEventResult.ignored;
            }
            final LogicalKeyboardKey key = event.logicalKey;
            if (key == LogicalKeyboardKey.arrowLeft) {
              onExitToPlayer();
              return KeyEventResult.handled;
            }
            if (key == LogicalKeyboardKey.enter ||
                key == LogicalKeyboardKey.select ||
                key == LogicalKeyboardKey.gameButtonA) {
              final BuildContext? focusContext =
                  FocusManager.instance.primaryFocus?.context;
              if (focusContext == null) {
                return KeyEventResult.ignored;
              }
              Actions.invoke(focusContext, const ActivateIntent());
              return KeyEventResult.handled;
            }
            final TraversalDirection? direction;
            if (key == LogicalKeyboardKey.arrowRight) {
              direction = TraversalDirection.right;
            } else if (key == LogicalKeyboardKey.arrowUp) {
              direction = TraversalDirection.up;
            } else if (key == LogicalKeyboardKey.arrowDown) {
              direction = TraversalDirection.down;
            } else {
              direction = null;
            }
            if (direction == null) {
              return KeyEventResult.ignored;
            }
            FocusManager.instance.primaryFocus?.focusInDirection(direction);
            return KeyEventResult.handled;
          },
          child: child,
        ),
      ),
    );
  }
}
