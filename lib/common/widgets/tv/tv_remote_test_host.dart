import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:material_ui/material_ui.dart';

/// 手机上的电视测试宿主。
///
/// 做两件事：
/// 1. **屏蔽触控**：整个 App 包在 [AbsorbPointer] 里，手指怎么点、怎么滑都不生效，
///    模拟真实电视只有遥控器的输入环境；
/// 2. **虚拟遥控器**：屏幕右下角浮一个方向键面板，把按键翻译成和硬件遥控器
///    完全相同的 Intent（[DirectionalFocusIntent] / [ActivateIntent]），
///    所以测的是真实焦点逻辑，不是另一套模拟实现。
///
/// 打开方式：`flutter build apk --dart-define=flora.remoteTest=true`
class TvRemoteTestHost extends StatelessWidget {
  const TvRemoteTestHost({super.key, required this.child, required this.onBack});

  final Widget child;
  final VoidCallback onBack;

  BuildContext? get _focusContext {
    BuildContext? context = FocusManager.instance.primaryFocus?.context;
    if (context == null) {
      // 没有焦点时退回到根 scope，DirectionalFocusIntent 会自己找最近的候选
      context = FocusManager.instance.rootScope.context;
    }
    return context;
  }

  void _move(TraversalDirection direction) {
    final context = _focusContext;
    if (context == null) return;
    Actions.maybeInvoke(context, DirectionalFocusIntent(direction));
  }

  void _activate() {
    final context = _focusContext;
    if (context == null) return;
    final action = Actions.maybeFind<ActivateIntent>(context);
    if (action != null && action.isEnabled(const ActivateIntent())) {
      Actions.invoke(context, const ActivateIntent());
    } else {
      // 部分控件（如 Card + GestureDetector）没有 ActivateIntent，
      // 再试一次按钮语义上的「选中」
      Actions.maybeInvoke(context, const ButtonActivateIntent());
    }
  }

  void _activateLong() {
    final context = _focusContext;
    if (context != null &&
        Actions.maybeInvoke(context, const TvLongActivateIntent()) == true) {
      return;
    }
    _activate();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // 触控全屏蔽：所有指针事件到不了下层 UI
        AbsorbPointer(child: child),
        Positioned(
          right: 16,
          bottom: 16,
          child: ExcludeFocus(
            child: _RemotePad(
              onUp: () => _move(TraversalDirection.up),
              onDown: () => _move(TraversalDirection.down),
              onLeft: () => _move(TraversalDirection.left),
              onRight: () => _move(TraversalDirection.right),
              onOk: _activate,
              onLongOk: _activateLong,
              onBack: onBack,
            ),
          ),
        ),
      ],
    );
  }
}

class _RemotePad extends StatefulWidget {
  const _RemotePad({
    required this.onUp,
    required this.onDown,
    required this.onLeft,
    required this.onRight,
    required this.onOk,
    required this.onLongOk,
    required this.onBack,
  });

  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onLeft;
  final VoidCallback onRight;
  final VoidCallback onOk;
  final VoidCallback onLongOk;
  final VoidCallback onBack;

  @override
  State<_RemotePad> createState() => _RemotePadState();
}

class _RemotePadState extends State<_RemotePad> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);

    if (_collapsed) {
      return _padButton(
        icon: Icons.settings_remote,
        onTap: () => setState(() => _collapsed = false),
        size: 52,
        colorScheme: colorScheme,
      );
    }

    Widget padBtn(IconData icon, VoidCallback onTap, {double size = 52}) =>
        _padButton(
          icon: icon,
          onTap: onTap,
          size: size,
          colorScheme: colorScheme,
        );

    return Container(
      padding: const .fromLTRB(10, 10, 10, 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        mainAxisSize: .min,
        children: [
          Row(
            mainAxisSize: .min,
            children: [
              const SizedBox(width: 62),
              padBtn(Icons.keyboard_arrow_up, widget.onUp),
              const SizedBox(width: 62),
              _padButton(
                icon: Icons.close_fullscreen,
                onTap: () => setState(() => _collapsed = true),
                size: 30,
                colorScheme: colorScheme,
              ),
            ],
          ),
          Row(
            mainAxisSize: .min,
            children: [
              padBtn(Icons.keyboard_arrow_left, widget.onLeft),
              Container(
                margin: const .symmetric(horizontal: 6),
                child: _padButton(
                  icon: Icons.circle_outlined,
                  label: 'OK',
                  onTap: widget.onOk,
                  onLongPress: widget.onLongOk,
                  size: 62,
                  colorScheme: colorScheme,
                ),
              ),
              padBtn(Icons.keyboard_arrow_right, widget.onRight),
            ],
          ),
          Row(
            mainAxisSize: .min,
            children: [
              const SizedBox(width: 62),
              padBtn(Icons.keyboard_arrow_down, widget.onDown),
              const SizedBox(width: 62),
              SizedBox(
                width: 30,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(30, 24),
                  ),
                  onPressed: widget.onBack,
                  child: Text(
                    '返回',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _padButton({
    required IconData icon,
    required VoidCallback onTap,
    required double size,
    required ColorScheme colorScheme,
    String? label,
    VoidCallback? onLongPress,
  }) {
    return Material(
      color: Colors.white.withValues(alpha: 0.10),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: label == null
                ? Icon(icon, color: Colors.white, size: size * 0.52)
                : Text(
                    label,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.26,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
