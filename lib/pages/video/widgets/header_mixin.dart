import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/menu_row.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart'
    show TvPanelFocusShell;
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:get/get.dart';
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

  /// 弹幕功能
  Future<void>? showSetDanmaku({
    bool isLive = false,
    bool waitForTransition = false,
  }) {
    if (_danmakuPanelOpen) return null;
    _danmakuPanelOpen = true;
    // 屏蔽类型
    const blockTypesList = [
      (value: 2, label: '滚动'),
      (value: 5, label: '顶部'),
      (value: 4, label: '底部'),
      (value: 6, label: '彩色'),
      (value: 7, label: '高级'),
    ];

    final danmakuController = plPlayerController.danmakuController;

    final isFullScreen = this.isFullScreen;

    Future<void>? sheetFuture;
    try {
      sheetFuture = showBottomSheet(
        (sheetContext, setState) {
          Widget buildPanel(BuildContext context, FocusNode? firstFocus) {
            final theme = Theme.of(context);

            void setOptions() => danmakuController?.updateOption(
              DanmakuOptions.get(
                notFullscreen: !isFullScreen,
                speed: plPlayerController.playbackSpeed,
              ),
            );

            const EdgeInsets sliderPadding = .symmetric(vertical: 16);

            final sliderTheme = SliderThemeData(
              trackHeight: 10,
              padding: const .symmetric(horizontal: 6),
              trackShape: const MSliderTrackShape(),
              thumbColor: theme.colorScheme.primary,
              activeTrackColor: theme.colorScheme.primary,
              inactiveTrackColor: theme.colorScheme.onInverseSurface,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
            );

            void updateLineHeight(double val) {
              DanmakuOptions.danmakuLineHeight = val.toPrecision(1);
              setState(() {});
              setOptions();
            }

            void updateDuration(double val) {
              DanmakuOptions.danmakuDuration = val.toPrecision(1);
              setState(() {});
              setOptions();
            }

            void updateStaticDuration(double val) {
              DanmakuOptions.danmakuStaticDuration = val.toPrecision(1);
              setState(() {});
              setOptions();
            }

            void updateFontSizeFS(double val) {
              DanmakuOptions.danmakuFontScaleFS = val.toPrecision(2);
              setState(() {});
              if (isFullScreen) {
                setOptions();
              }
            }

            void updateFontSize(double val) {
              DanmakuOptions.danmakuFontScale = val.toPrecision(2);
              setState(() {});
              if (!isFullScreen) {
                setOptions();
              }
            }

            void updateStrokeWidth(double val) {
              DanmakuOptions.danmakuStrokeWidth = val;
              setState(() {});
              setOptions();
            }

            void updateFontWeight(double val) {
              DanmakuOptions.danmakuFontWeight = val.toInt();
              setState(() {});
              setOptions();
            }

            void updateOpacity(double val) {
              plPlayerController.danmakuOpacity.value = val.toPrecision(2);
              setState(() {});
            }

            void updateShowArea(double val) {
              DanmakuOptions.danmakuShowArea = val.toPrecision(1);
              setState(() {});
              setOptions();
            }

            void updateDanmakuWeight(double val) {
              DanmakuOptions.danmakuWeight = val.toInt();
              setState(() {});
            }

            void onUpdateBlockType(int blockType, bool blocked) {
              if (blocked) {
                DanmakuOptions.blockTypes.remove(blockType);
              } else {
                DanmakuOptions.blockTypes.add(blockType);
              }
              DanmakuOptions.blockColorful = DanmakuOptions.blockTypes.contains(
                6,
              );
              setState(() {});
              setOptions();
            }

            return Padding(
              padding: const EdgeInsets.all(12),
              child: Material(
                clipBehavior: Clip.hardEdge,
                color: theme.colorScheme.surface,
                borderRadius: const BorderRadius.all(Radius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: SliderTheme(
                    data: sliderTheme,
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        const SizedBox(
                          height: 45,
                          child: Center(
                            child: Text('弹幕设置', style: TextStyle(fontSize: 14)),
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (!isLive) ...[
                          Row(
                            mainAxisAlignment: .spaceBetween,
                            children: [
                              Text('智能云屏蔽 ${DanmakuOptions.danmakuWeight} 级'),
                              TextButton(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () => Get
                                  ..back()
                                  ..toNamed(
                                    '/danmakuBlock',
                                    arguments: plPlayerController,
                                  ),
                                child: Text(
                                  "屏蔽管理(${plPlayerController.filters.count})",
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: sliderPadding,
                            child: _tvDanmakuSlider(
                              context: context,
                              focusNode: firstFocus,
                              autofocus:
                                  PlatformUtils.isTv &&
                                  firstFocus != null &&
                                  !isLive,
                              min: 0,
                              max: 11,
                              value: DanmakuOptions.danmakuWeight.toDouble(),
                              divisions: 11,
                              label: DanmakuOptions.danmakuWeight.toString(),
                              onChanged: updateDanmakuWeight,
                            ),
                          ),
                        ],
                        const Text('按类型屏蔽'),
                        SingleChildScrollView(
                          scrollDirection: .horizontal,
                          padding: const .symmetric(vertical: 10),
                          child: Row(
                            spacing: 10,
                            children: blockTypesList.map(
                              (e) {
                                final blocked = DanmakuOptions.blockTypes
                                    .contains(
                                      e.value,
                                    );
                                return ActionRowLineItem(
                                  onTap: () =>
                                      onUpdateBlockType(e.value, blocked),
                                  text: e.label,
                                  selectStatus: blocked,
                                );
                              },
                            ).toList(),
                          ),
                        ),
                        const Text('其他'),
                        SingleChildScrollView(
                          scrollDirection: .horizontal,
                          padding: const .symmetric(vertical: 10),
                          child: Row(
                            spacing: 10,
                            children: [
                              ActionRowLineItem(
                                selectStatus: DanmakuOptions.danmakuMassiveMode,
                                onTap: () {
                                  DanmakuOptions.danmakuMassiveMode =
                                      !DanmakuOptions.danmakuMassiveMode;
                                  setState(() {});
                                  setOptions();
                                },
                                text: '海量弹幕',
                              ),
                              ActionRowLineItem(
                                selectStatus:
                                    DanmakuOptions.danmakuStatic2Scroll,
                                onTap: () {
                                  DanmakuOptions.danmakuStatic2Scroll =
                                      !DanmakuOptions.danmakuStatic2Scroll;
                                  setState(() {});
                                  setOptions();
                                },
                                text: '固定转滚动',
                              ),
                              ActionRowLineItem(
                                selectStatus: DanmakuOptions.danmakuFixedV,
                                onTap: () {
                                  DanmakuOptions.danmakuFixedV =
                                      !DanmakuOptions.danmakuFixedV;
                                  setState(() {});
                                  setOptions();
                                },
                                text: '滚动弹幕固定速度',
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '显示区域 ${(DanmakuOptions.danmakuShowArea * 100).toStringAsFixed(1)}%',
                            ),
                            resetBtn(theme, '50.0%', () => updateShowArea(0.5)),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 0.1,
                            max: 1,
                            value: DanmakuOptions.danmakuShowArea,
                            divisions: 9,
                            label: '${DanmakuOptions.danmakuShowArea * 100}%',
                            onChanged: updateShowArea,
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '不透明度 ${(plPlayerController.danmakuOpacity * 100).toStringAsFixed(1)}%',
                            ),
                            resetBtn(theme, '100.0%', () => updateOpacity(1.0)),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 0,
                            max: 1,
                            value: plPlayerController.danmakuOpacity.value,
                            divisions: 100,
                            label:
                                '${(plPlayerController.danmakuOpacity * 100).toStringAsFixed(1)}%',
                            onChanged: updateOpacity,
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '字体粗细 ${DanmakuOptions.danmakuFontWeight + 1}（可能无法精确调节）',
                            ),
                            resetBtn(theme, 6, () => updateFontWeight(5)),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 0,
                            max: 8,
                            value: DanmakuOptions.danmakuFontWeight.toDouble(),
                            divisions: 8,
                            label: '${DanmakuOptions.danmakuFontWeight + 1}',
                            onChanged: updateFontWeight,
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('描边粗细 ${DanmakuOptions.danmakuStrokeWidth}'),
                            resetBtn(theme, 1.5, () => updateStrokeWidth(1.5)),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 0,
                            max: 5,
                            value: DanmakuOptions.danmakuStrokeWidth,
                            divisions: 10,
                            label: DanmakuOptions.danmakuStrokeWidth.toString(),
                            onChanged: updateStrokeWidth,
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '字体大小 ${(DanmakuOptions.danmakuFontScale * 100).toStringAsFixed(1)}%',
                            ),
                            resetBtn(
                              theme,
                              '100.0%',
                              () => updateFontSize(1.0),
                            ),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 0.5,
                            max: 2.5,
                            value: DanmakuOptions.danmakuFontScale,
                            divisions: 200,
                            label:
                                '${(DanmakuOptions.danmakuFontScale * 100).toStringAsFixed(1)}%',
                            onChanged: updateFontSize,
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '全屏字体大小 ${(DanmakuOptions.danmakuFontScaleFS * 100).toStringAsFixed(1)}%',
                            ),
                            resetBtn(
                              theme,
                              '120.0%',
                              () => updateFontSizeFS(1.2),
                            ),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 0.5,
                            max: 2.5,
                            value: DanmakuOptions.danmakuFontScaleFS,
                            divisions: 200,
                            label:
                                '${(DanmakuOptions.danmakuFontScaleFS * 100).toStringAsFixed(1)}%',
                            onChanged: updateFontSizeFS,
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('滚动弹幕时长 ${DanmakuOptions.danmakuDuration} 秒'),
                            resetBtn(theme, 7.0, () => updateDuration(7.0)),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 1,
                            max: 50,
                            value: DanmakuOptions.danmakuDuration,
                            divisions: 49,
                            label: DanmakuOptions.danmakuDuration.toString(),
                            onChanged: updateDuration,
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '静态弹幕时长 ${DanmakuOptions.danmakuStaticDuration} 秒',
                            ),
                            resetBtn(
                              theme,
                              4.0,
                              () => updateStaticDuration(4.0),
                            ),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 1,
                            max: 50,
                            value: DanmakuOptions.danmakuStaticDuration,
                            divisions: 49,
                            label: DanmakuOptions.danmakuStaticDuration
                                .toString(),
                            onChanged: updateStaticDuration,
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('弹幕行高 ${DanmakuOptions.danmakuLineHeight}'),
                            resetBtn(theme, 1.6, () => updateLineHeight(1.6)),
                          ],
                        ),
                        Padding(
                          padding: sliderPadding,
                          child: _tvDanmakuSlider(
                            context: context,
                            min: 1.0,
                            max: 3.0,
                            value: DanmakuOptions.danmakuLineHeight,
                            onChanged: updateLineHeight,
                          ),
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
              // 方向模式下 Slider 只把左右键用于调值，上下键交还给焦点遍历。
              navigationMode: NavigationMode.directional,
            ),
            child: TvPanelFocusShell(
              // 非直播时由「智能云屏蔽」滑杆显式 autofocus；直播没有这一项，
              // 交给外壳把首焦落到类型屏蔽组。
              autofocus: isLive,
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
      DanmakuOptions.save(plPlayerController.danmakuOpacity.value);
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
  final FocusNode _focusNode = FocusNode(debugLabel: 'tvDanmakuWeightSlider');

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
