import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// 电视端 / 桌面端设置页的分组骨架。
///
/// 视觉标准来自 `.tools/uishot` 里的 `SettingsScreen`（release/ui/03_settings.png）：
/// 英文小标题 + 中文分组名、2px 结构线、48px 紧凑行、行间 1px 细线、
/// 组与组之间 24。所有数字都取自 [FloraTokens]，不按设备换算——
/// TV 包、手机 TV 测试包、Windows 测试端看到的是同一套常量。
class FloraSettingGroup extends StatelessWidget {
  const FloraSettingGroup({
    super.key,
    required this.en,
    required this.zh,
    required this.children,
  });

  final String en;
  final String zh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FloraSectionLabel(en: en, zh: zh),
        const SizedBox(height: FloraTokens.sp2),
        const FloraStructureLine(),
        for (var i = 0; i < children.length; i++) ...[
          children[i],
          if (i < children.length - 1)
            FloraHairline(color: FloraTokens.line(scheme)),
        ],
        const SizedBox(height: FloraTokens.sp5),
      ],
    );
  }
}

/// 一行设置：左侧标题 + 副标题，右侧控件。
///
/// 焦点不在这里画：电视端由全局 [TvFocusIndicator] 在整棵树之上画 1px 直角描边，
/// 这里再画一圈会变成 3px 的双线，反而偏离参考。
class FloraSettingRow extends StatelessWidget {
  const FloraSettingRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.autofocus = false,
    this.height = FloraTokens.rowHeight,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool autofocus;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final row = SizedBox(
      height: height,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: FloraTokens.fontContent,
                    height: 1.2,
                    color: scheme.onSurface,
                  ),
                ),
                if (subtitle case final subtitle?) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: FloraTokens.fontLabel,
                      height: 1.2,
                      color: FloraTokens.muted(scheme),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: FloraTokens.sp4),
            trailing!,
          ],
        ],
      ),
    );

    if (onTap == null) {
      return row;
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        autofocus: autofocus,
        mouseCursor: SystemMouseCursors.click,
        // 焦点用全局 1px 描边表达，行内不再染色，和 Rhine 的克制一致
        focusColor: Colors.transparent,
        hoverColor: scheme.onSurface.withValues(alpha: 0.04),
        splashFactory: NoSplash.splashFactory,
        child: row,
      ),
    );
  }
}

/// 右侧「值 + >」：数值用主题色，箭头用次级色。
class FloraSettingValue extends StatelessWidget {
  const FloraSettingValue(this.text, {super.key, this.trailing = '>'});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: FloraTokens.fontContentSmall,
            color: scheme.primary,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: FloraTokens.sp2),
          Text(
            trailing!,
            style: TextStyle(
              fontSize: FloraTokens.fontContentSmall,
              color: FloraTokens.muted(scheme),
            ),
          ),
        ],
      ],
    );
  }
}

/// 右箭头（只提示「能进去」）。
class FloraSettingChevron extends StatelessWidget {
  const FloraSettingChevron({super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      '>',
      style: TextStyle(
        fontSize: FloraTokens.fontContent + 4,
        color: FloraTokens.muted(ColorScheme.of(context)),
      ),
    );
  }
}

/// 直角开关：参考图里的方块滑块，不用 Material 的胶囊 Switch。
class FloraSettingToggle extends StatelessWidget {
  const FloraSettingToggle({super.key, required this.value});

  final bool value;

  static const double _width = 42;
  static const double _height = 20;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return SizedBox(
      width: _width,
      height: _height,
      child: ColoredBox(
        color: value
            ? scheme.primary.withValues(alpha: 0.30)
            : FloraTokens.panelSecondary(scheme),
        child: Align(
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: SizedBox.square(
            dimension: _height,
            child: ColoredBox(
              color: value ? scheme.primary : FloraTokens.muted(scheme),
            ),
          ),
        ),
      ),
    );
  }
}

/// 迷你进度条：只显示当前值，点击行本身打开原来的滑条对话框。
class FloraSettingSlider extends StatelessWidget {
  const FloraSettingSlider({
    super.key,
    required this.fraction,
    this.width = 200,
  });

  /// 0~1，超出范围会被夹紧。
  final double fraction;
  final double width;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final value = fraction.clamp(0.0, 1.0);
    return SizedBox(
      width: width,
      child: Row(
        children: [
          Expanded(
            child: Stack(
              children: [
                Container(height: 2, color: FloraTokens.line(scheme)),
                FractionallySizedBox(
                  widthFactor: value,
                  child: Container(height: 2, color: scheme.primary),
                ),
              ],
            ),
          ),
          const SizedBox(width: FloraTokens.sp2),
          Container(
            width: 9,
            height: 9,
            color: scheme.primary,
          ),
        ],
      ),
    );
  }
}

/// 主题行尾部的 3 个色块（基色 + 亮/暗各一档）。
class FloraSettingSwatchStrip extends StatelessWidget {
  const FloraSettingSwatchStrip({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final hsl = HSLColor.fromColor(color);
    final colors = [
      hsl.withLightness((hsl.lightness + 0.14).clamp(0.0, 1.0)).toColor(),
      color,
      hsl.withLightness((hsl.lightness - 0.14).clamp(0.0, 1.0)).toColor(),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final color in colors)
          Padding(
            padding: const EdgeInsets.only(left: FloraTokens.sp1 + 2),
            child: SizedBox.square(
              dimension: 22,
              child: ColoredBox(color: color),
            ),
          ),
      ],
    );
  }
}

/// 主题基色色块：56×56 直角、选中 2px 主题色描边 + 右上勾，标签在下方。
class FloraColorSwatch extends StatelessWidget {
  const FloraColorSwatch({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
    this.autofocus = false,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool autofocus;

  static const double box = 56;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final swatch = SizedBox(
      width: 64,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: box,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      border: Border.all(
                        color: selected
                            ? scheme.primary
                            : FloraTokens.line(scheme),
                        width: selected
                            ? FloraTokens.structureLine
                            : FloraTokens.hairline,
                      ),
                    ),
                  ),
                ),
                if (selected)
                  const Positioned(
                    right: 3,
                    top: 3,
                    child: SizedBox.square(
                      dimension: 14,
                      child: ColoredBox(
                        color: Color(0xFF140C10),
                        child: CustomPaint(painter: _CheckPainter()),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: FloraTokens.sp2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: FloraTokens.fontLabel,
              color: selected ? scheme.onSurface : FloraTokens.muted(scheme),
            ),
          ),
        ],
      ),
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        autofocus: autofocus,
        mouseCursor: SystemMouseCursors.click,
        focusColor: Colors.transparent,
        hoverColor: scheme.onSurface.withValues(alpha: 0.04),
        splashFactory: NoSplash.splashFactory,
        child: swatch,
      ),
    );
  }
}

/// 1px 细线（颜色由调用方给，默认取 [FloraTokens.line]）。
class FloraHairline extends StatelessWidget {
  const FloraHairline({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: FloraTokens.hairline,
      width: double.infinity,
      child: ColoredBox(
        color: color ?? FloraTokens.line(ColorScheme.of(context)),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawPath(
      Path()
        ..moveTo(size.width * .22, size.height * .52)
        ..lineTo(size.width * .44, size.height * .74)
        ..lineTo(size.width * .78, size.height * .28),
      paint,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) => false;
}

/// 主题页的实时预览：颜色全部取当前 [ColorScheme]，换基色后立即变化。
///
/// 只做配色示意（左侧竖条 + 标题 + 次级文字 + 两个按钮），
/// 按钮不参与焦点/点击，避免把遥控器焦点带离真实设置项。
class FloraThemePreview extends StatelessWidget {
  const FloraThemePreview({super.key, this.narrow = false});

  /// 窄屏（手机上的电视测试端）把封面和文字改为上下排。
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final cover = Container(
      height: 163,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer,
            scheme.primary.withValues(alpha: 0.55),
            scheme.surfaceContainerHigh,
          ],
        ),
      ),
      child: Row(
        children: [
          Container(width: 3, color: scheme.primary),
          const Spacer(),
        ],
      ),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '这是用当前基色生成的标题样式',
          style: TextStyle(
            fontSize: FloraTokens.fontSection,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: FloraTokens.sp2),
        Text(
          '次级文字用 muted 色，强调只用一处（下面这个按钮和左侧竖条）。',
          style: TextStyle(
            fontSize: FloraTokens.fontContentSmall,
            color: FloraTokens.muted(scheme),
          ),
        ),
        const SizedBox(height: FloraTokens.sp3),
        ExcludeFocus(
          child: IgnorePointer(
            child: Row(
              children: [
                Container(
                  height: FloraTokens.buttonHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: FloraTokens.sp4,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: scheme.primary,
                      width: FloraTokens.focusWidth,
                    ),
                  ),
                  child: Text(
                    '主操作',
                    style: TextStyle(
                      fontSize: FloraTokens.fontContentSmall,
                      color: scheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: FloraTokens.sp2),
                Container(
                  height: FloraTokens.buttonHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: FloraTokens.sp4,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: FloraTokens.line(scheme),
                      width: FloraTokens.hairline,
                    ),
                  ),
                  child: Text(
                    '次操作',
                    style: TextStyle(
                      fontSize: FloraTokens.fontContentSmall,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cover,
          const SizedBox(height: FloraTokens.sp4),
          info,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 289, child: cover),
        const SizedBox(width: FloraTokens.sp4),
        Expanded(child: info),
      ],
    );
  }
}

/// 页面底栏：和参考图一致的状态行（左侧英文栏目 + 中间说明 + 右侧按键提示）。
class FloraStatusBar extends StatelessWidget {
  const FloraStatusBar({
    super.key,
    required this.label,
    this.note = '',
    this.hint = '↑↓←→ 移动   OK 进入   长按 OK 直接播放   返回 上一级',
  });

  final String label;
  final String note;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloraHairline(color: FloraTokens.line(scheme)),
        SizedBox(
          height: 28,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // 窄屏（手机上的电视测试端 320dp）不塞按键提示，避免挤成省略号
              final showHint = constraints.maxWidth >= 640;
              return Row(
                children: [
                  const SizedBox(width: FloraTokens.pageMargin),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: FloraTokens.fontMicro,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: FloraTokens.sp4),
                  Expanded(
                    child: Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: FloraTokens.fontMicro,
                        color: FloraTokens.muted(scheme),
                      ),
                    ),
                  ),
                  if (showHint)
                    Text(
                      hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: FloraTokens.fontMicro,
                        color: FloraTokens.muted(scheme),
                      ),
                    ),
                  const SizedBox(width: FloraTokens.pageMargin),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
