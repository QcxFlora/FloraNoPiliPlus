import 'package:material_ui/material_ui.dart';

/// 电视端 / 桌面端视觉 token。
///
/// 来源：Rhine Music DataBase 的「档案终端」视觉规范
/// （docs/RHINE-VISUAL-DESIGN.md，github.com/Rhine-Music-Database）。
/// 用户看过那个项目后要求「学他的」。
///
/// 那套规范的核心不是配色，而是一整套**克制**：
/// - 直角、平面、细线；明确禁止「大圆角卡片」「饱和霓虹」「玻璃拟态」「夸张投影」；
/// - 强调色只给选中线 / 进度 / 关键状态，不拿它大面积染界面；
/// - 字号很小很密（正文 13~15，辅助标签 11~12），靠层级和对齐建立秩序，而不是靠放大；
/// - 焦点是 **1px 实线边框**，不是发光。
///
/// 这里只把「强调色」从它的琥珀 `#D5A348` 换成我们的品牌粉，
/// 其余（间距、字号、线宽、行高）原样照抄，因为它们本来就是按桌面端调的。
///
/// 全部是常量：**不按设备、不按屏宽、不按 DPI 换算**。
/// 手机测试包和电视上看到的是同一套数字，这也正是用户要的。
abstract final class FloraTokens {
  // ── 间距：只允许用这七档，避免各页面自造数字 ──
  static const double sp1 = 4;
  static const double sp2 = 8;
  static const double sp3 = 12;
  static const double sp4 = 16;
  static const double sp5 = 24;
  static const double sp6 = 32;
  static const double sp7 = 40;

  /// 页面外边距（桌面 24~32，取 24 让 1080p 一屏塞得更多）
  static const double pageMargin = sp5;
  static const double pageMarginH = sp6;

  /// 面板内边距（规范 18~25）
  static const double panelPadding = 20;

  // ── 线：这是整套视觉的骨架 ──
  /// 普通分隔线
  static const double hairline = 1;

  /// 主结构线（面板顶部、表头）
  static const double structureLine = 2;

  /// 焦点边框（Rhine 的 Overlay.qml 就是 1px）
  static const double focusWidth = 1.5;

  /// 选项卡当前项下划线
  static const double tabUnderline = 3;

  // ── 形状：直角为主，只给交互元素极小圆角，避免"卡片感" ──
  static const double radiusNone = 0;
  static const double radiusTiny = 2;

  // ── 字号（规范第 4 节）──
  static const double fontPageTitle = 34;
  static const double fontSection = 18;
  static const double fontContent = 14;
  static const double fontContentSmall = 13;
  static const double fontLabel = 12;
  static const double fontMicro = 11;

  /// 卡片标题：内容级，略大一点但仍在 13~15 区间
  static const double fontCardTitle = 14;

  // ── 行高 ──
  /// 列表行（规范 44~56）
  static const double rowHeight = 48;
  static const double rowHeightCompact = 40;

  /// 按钮高度（规范 36~42）
  static const double buttonHeight = 40;

  /// 图标（规范 14~18）
  static const double iconSize = 16;
  static const double iconSizeLarge = 20;

  // ── 动效：短促、不常驻 ──
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration medium = Duration(milliseconds: 200);

  /// 从 ColorScheme 取「强调色」——Rhine 用它给选中线、进度、焦点。
  /// 我们用主题色（品牌粉），但只在关键状态上用。
  static Color accent(ColorScheme scheme) => scheme.primary;

  /// 次级文字
  static Color muted(ColorScheme scheme) => scheme.onSurfaceVariant;

  /// 分隔线
  static Color line(ColorScheme scheme) =>
      scheme.outlineVariant.withValues(alpha: 0.6);

  /// 面板底色：比页面底色稍亮/稍暗一档，形成"纸面"层次
  static Color panel(ColorScheme scheme) => scheme.surfaceContainerLow;

  /// 次级面板（标签底、精选区）
  static Color panelSecondary(ColorScheme scheme) =>
      scheme.surfaceContainerHigh;
}

/// 档案式小标题：`TRACK RECORD / 歌曲档案` 那种「英文编号 + 中文」的组合。
///
/// 规范要求英文只做辅助、中文优先可读，所以英文用很小的字号加字距，
/// 中文用正常内容字号。不要整句都用英文装饰。
class FloraSectionLabel extends StatelessWidget {
  const FloraSectionLabel({
    super.key,
    required this.en,
    required this.zh,
    this.trailing,
  });

  final String en;
  final String zh;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Text(
          en.toUpperCase(),
          style: TextStyle(
            fontSize: FloraTokens.fontMicro,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w500,
            color: FloraTokens.muted(scheme),
          ),
        ),
        const SizedBox(width: FloraTokens.sp2),
        Container(
          width: FloraTokens.sp3,
          height: FloraTokens.hairline,
          color: FloraTokens.line(scheme),
        ),
        const SizedBox(width: FloraTokens.sp2),
        Text(
          zh,
          style: TextStyle(
            fontSize: FloraTokens.fontContent,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// 一条主结构线（面板顶部的深色横线）
class FloraStructureLine extends StatelessWidget {
  const FloraStructureLine({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: FloraTokens.structureLine,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85),
    );
  }
}

/// 一条普通分隔线
class FloraDivider extends StatelessWidget {
  const FloraDivider({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Container(
        height: FloraTokens.hairline,
        color: FloraTokens.line(Theme.of(context).colorScheme),
      ),
    );
  }
}
