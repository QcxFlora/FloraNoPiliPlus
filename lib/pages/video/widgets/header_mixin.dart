import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart'
    show TvPanelFocusShell;
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';

mixin HeaderMixin<T extends StatefulWidget> on State<T> {
  PlPlayerController get plPlayerController;

  bool get isFullScreen => plPlayerController.isFullScreen.value;

  ThemeData? get theme {
    if (plPlayerController.darkVideoPage) {
      return ThemeUtils.darkTheme;
    }
    return null;
  }

  Future<void>? showBottomSheet(
    StatefulWidgetBuilder builder, {
    ValueGetter<EdgeInsets>? padding,
    bool waitForTransition = false,
  }) {
    final theme = this.theme;
    return PageUtils.showVideoBottomSheet(
      context,
      maxWidth: 512,
      padding: padding,
      waitForTransition: waitForTransition,
      child: theme != null
          ? Theme(
              data: theme,
              child: StatefulBuilder(builder: builder),
            )
          : StatefulBuilder(builder: builder),
    );
  }

  Widget resetBtn(ThemeData theme, Object def, VoidCallback onPressed) {
    return iconButton(
      tooltip: '默认值: $def',
      icon: const Icon(Icons.refresh),
      onPressed: onPressed,
      iconColor: theme.colorScheme.outline,
      size: 24,
      iconSize: 24,
    );
  }

  bool _danmakuPanelOpen = false;

  /// 弹幕功能：电视和桌面只保留最常用的大小、位置两个选项。
  Future<void>? showSetDanmaku({
    bool waitForTransition = false,
  }) {
    if (_danmakuPanelOpen) return null;
    _danmakuPanelOpen = true;

    final isFullScreen = this.isFullScreen;
    Future<void>? sheetFuture;
    try {
      sheetFuture = showBottomSheet(
        (sheetContext, setState) {
          Widget buildPanel(BuildContext context, FocusNode? firstFocus) {
            final theme = Theme.of(context);
            const sliderPadding = EdgeInsets.symmetric(vertical: 16);
            final sliderTheme = SliderThemeData(
              trackHeight: 10,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              trackShape: const MSliderTrackShape(),
              thumbColor: theme.colorScheme.primary,
              activeTrackColor: theme.colorScheme.primary,
              inactiveTrackColor: theme.colorScheme.onInverseSurface,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            );

            void setOptions() =>
                plPlayerController.danmakuController?.updateOption(
                  DanmakuOptions.get(
                    notFullscreen: !isFullScreen,
                    speed: plPlayerController.playbackSpeed,
                  ),
                );

            void updateSize(double value) {
              final size = value.toPrecision(2);
              // TV 不再区分窗口/全屏两套字号；用户调一次，两个场景保持一致。
              DanmakuOptions.danmakuFontScale = size;
              DanmakuOptions.danmakuFontScaleFS = size;
              setState(() {});
              setOptions();
            }

            void updatePosition(TvDanmakuPosition position) {
              DanmakuOptions.setTvDanmakuPosition(position);
              setState(() {});
            }

            final currentSize =
                (isFullScreen
                        ? DanmakuOptions.danmakuFontScaleFS
                        : DanmakuOptions.danmakuFontScale)
                    .clamp(0.5, 2.5);

            return Align(
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Material(
                  color: theme.colorScheme.surface,
                  borderRadius: const BorderRadius.all(Radius.circular(12)),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('弹幕设置', style: theme.textTheme.titleLarge),
                        const SizedBox(height: 20),
                        Text('弹幕大小 ${(currentSize * 100).round()}%'),
                        SliderTheme(
                          data: sliderTheme,
                          child: Padding(
                            padding: sliderPadding,
                            child: _tvDanmakuSlider(
                              context: context,
                              focusNode: firstFocus,
                              autofocus: firstFocus != null,
                              min: 0.5,
                              max: 2.5,
                              value: currentSize,
                              divisions: 20,
                              label: '${(currentSize * 100).round()}%',
                              onChanged: updateSize,
                            ),
                          ),
                        ),
                        const Text('弹幕位置'),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            for (final position in TvDanmakuPosition.values)
                              ChoiceChip(
                                label: Text(position.label),
                                selected:
                                    DanmakuOptions.tvDanmakuPosition ==
                                    position,
                                onSelected: (_) => updatePosition(position),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          if (!PlatformUtils.isTv) {
            return buildPanel(sheetContext, null);
          }
          final route = ModalRoute.of(sheetContext);
          return MediaQuery(
            data: MediaQuery.of(sheetContext).copyWith(
              navigationMode: NavigationMode.directional,
            ),
            child: TvPanelFocusShell(
              autofocus: false,
              onClose: () {
                if (route?.isCurrent == true) {
                  Navigator.of(sheetContext).maybePop();
                }
              },
              child: _TvDanmakuFirstFocusHolder(builder: buildPanel),
            ),
          );
        },
        waitForTransition: waitForTransition || PlatformUtils.isTv,
      );
    } catch (_) {
      _danmakuPanelOpen = false;
      rethrow;
    }
    if (sheetFuture == null) {
      _danmakuPanelOpen = false;
      return null;
    }
    return sheetFuture.whenComplete(() {
      _danmakuPanelOpen = false;
      DanmakuOptions.savePresentation();
    });
  }
}

/// 电视端弹幕设置滑杆的虚拟遥控方向意图适配。
///
/// Material Slider 的左右调值靠内部 Shortcuts 转成私有 `_AdjustSliderIntent`；
/// 虚拟遥控器只发 [DirectionalFocusIntent]，若不在这里接住就会落到
/// [TvPanelFocusShell] 的方向遍历上，导致左右键把焦点移走而不是调值。
/// 硬件按键仍先由 Slider 自己的 Shortcuts 处理，这里的逻辑不参与。
Widget _tvDanmakuSlider({
  required BuildContext context,
  FocusNode? focusNode,
  bool autofocus = false,
  required double min,
  required double max,
  int? divisions,
  required double value,
  String? label,
  required ValueChanged<double> onChanged,
}) {
  final slider = Slider(
    focusNode: focusNode,
    autofocus: autofocus,
    min: min,
    max: max,
    divisions: divisions,
    value: value,
    label: label,
    onChanged: onChanged,
  );
  if (!PlatformUtils.isTv) return slider;
  return _TvDanmakuSliderDirectionalActions(
    min: min,
    max: max,
    divisions: divisions,
    value: value,
    onChanged: onChanged,
    platform: Theme.of(context).platform,
    isRtl: Directionality.of(context) == TextDirection.rtl,
    child: slider,
  );
}

class _TvDanmakuSliderDirectionalActions extends StatelessWidget {
  const _TvDanmakuSliderDirectionalActions({
    required this.min,
    required this.max,
    required this.divisions,
    required this.value,
    required this.onChanged,
    required this.platform,
    required this.isRtl,
    required this.child,
  });

  final double min;
  final double max;
  final int? divisions;
  final double value;
  final ValueChanged<double> onChanged;
  final TargetPlatform platform;
  final bool isRtl;
  final Widget child;

  void _handleDirectional(DirectionalFocusIntent intent) {
    final direction = intent.direction;
    if (direction != TraversalDirection.left &&
        direction != TraversalDirection.right) {
      FocusManager.instance.primaryFocus?.focusInDirection(direction);
      return;
    }
    final increase = direction == TraversalDirection.right ? !isRtl : isRtl;
    final delta = increase ? 1 : -1;
    final int? divisions = this.divisions;
    if (divisions != null && divisions > 0) {
      final step = (max - min) / divisions;
      final current = ((value - min) / step)
          .round()
          .clamp(0, divisions)
          .toInt();
      final next = (current + delta).clamp(0, divisions).toInt();
      if (next == current) return;
      onChanged(min + next * step);
      return;
    }
    final range = max - min;
    if (range <= 0) return;
    final unit = switch (platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => 0.1,
      _ => 0.05,
    };
    final normalized = ((value - min) / range).clamp(0.0, 1.0).toDouble();
    final next = (normalized + delta * unit).clamp(0.0, 1.0).toDouble();
    if (next == normalized) return;
    onChanged(min + next * range);
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: <Type, Action<Intent>>{
        DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
          onInvoke: (intent) {
            _handleDirectional(intent);
            return null;
          },
        ),
      },
      child: child,
    );
  }
}

/// 电视端弹幕设置首焦节点：跟随弹层子树生命周期创建/销毁，避免焦点泄漏。
class _TvDanmakuFirstFocusHolder extends StatefulWidget {
  const _TvDanmakuFirstFocusHolder({required this.builder});

  final Widget Function(BuildContext context, FocusNode focusNode) builder;

  @override
  State<_TvDanmakuFirstFocusHolder> createState() =>
      _TvDanmakuFirstFocusHolderState();
}

class _TvDanmakuFirstFocusHolderState
    extends State<_TvDanmakuFirstFocusHolder> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'tvDanmakuSizeSlider');

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _focusNode);
}

class MSliderTrackShape extends RoundedRectSliderTrackShape {
  const MSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    SliderThemeData? sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    const double trackHeight = 3;
    final double trackLeft = offset.dx;
    final double trackTop =
        offset.dy + (parentBox.size.height - trackHeight) / 2;
    final double trackWidth = parentBox.size.width;
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }
}
