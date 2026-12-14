import 'package:PiliPlus/utils/flora_mode.dart';
import 'package:material_ui/material_ui.dart';

/// 电视端形态下，`AppBar` / `SliverAppBar` 默认**不画屏幕返回键**。
///
/// 为什么需要这层 facade：本仓库的 material_ui fork 里 `AppBar` 在
/// `lib/src/app_bar.dart` 直接读 `widget.automaticallyImplyLeading` 与
/// `ModalRoute.impliesAppBarDismissal`，`AppBarThemeData` 没有对应字段，
/// 路由层也改不了（`impliesAppBarDismissal` 由 `hasActiveRouteBelow` 算出来）。
/// 所以「TV 全局默认」只能落在 widget 构造这一层，统一走本文件的两个类。
///
/// 规则（与 `lib/pages/setting/widgets/tv_sub_page_shell.dart` 同一口径）：
/// * TV（`flora.mode=tv`，含 Android TV / Windows TV 测试端 / 手机电视测试端）
///   不画屏幕返回按钮，返回只走遥控器 Back / Esc / 鼠标侧键
///   （`main.dart` 的全局 `_onBack → Navigator.maybePop`）。
/// * 非 TV（`flora.mode=phone`）保持 Material 原有行为，一字不变。
/// * 显式 `leading`（Drawer、多选退出、业务按钮、关闭）原样透传，不受影响；
///   显式 `automaticallyImplyLeading: false` 也照旧生效。
const bool floraImplyBackButton = !FloraBuild.isTv;

/// 生产用 `AppBar`：除 `automaticallyImplyLeading` 的 TV 默认外，与
/// `AppBar` 完全一致（参数全部用 super parameter 透传，不复制业务逻辑）。
///
/// 用法：把 `AppBar(` 换成 `FloraAppBar(` 并 import 本文件即可。
class FloraAppBar extends AppBar {
  FloraAppBar({
    super.key,
    super.leading,
    super.automaticallyImplyLeading = floraImplyBackButton,
    super.title,
    super.actions,
    super.automaticallyImplyActions,
    super.flexibleSpace,
    super.bottom,
    super.elevation,
    super.scrolledUnderElevation,
    super.notificationPredicate,
    super.shadowColor,
    super.surfaceTintColor,
    super.shape,
    super.backgroundColor,
    super.foregroundColor,
    super.iconTheme,
    super.actionsIconTheme,
    super.primary,
    super.centerTitle,
    super.excludeHeaderSemantics,
    super.titleSpacing,
    super.toolbarOpacity,
    super.bottomOpacity,
    super.toolbarHeight,
    super.leadingWidth,
    super.toolbarTextStyle,
    super.titleTextStyle,
    super.systemOverlayStyle,
    super.forceMaterialTransparency,
    super.useDefaultSemanticsOrder,
    super.clipBehavior,
    super.actionsPadding,
    super.animateColor,
  });
}

/// 生产用 `SliverAppBar`：TV 不画屏幕返回键，其余行为与 `SliverAppBar` 一致。
///
/// 保留 `const`（`SliverAppBar` 的构造是 const，TV 默认值是编译期常量），
/// 所以 `const SliverAppBar()` 这类占位条可以原样写成
/// `const FloraSliverAppBar()`，不会掉 `prefer_const_constructors`。
class FloraSliverAppBar extends SliverAppBar {
  const FloraSliverAppBar({
    super.key,
    super.leading,
    super.automaticallyImplyLeading = floraImplyBackButton,
    super.title,
    super.actions,
    super.automaticallyImplyActions,
    super.flexibleSpace,
    super.bottom,
    super.elevation,
    super.scrolledUnderElevation,
    super.shadowColor,
    super.surfaceTintColor,
    super.forceElevated,
    super.backgroundColor,
    super.foregroundColor,
    super.iconTheme,
    super.actionsIconTheme,
    super.primary,
    super.centerTitle,
    super.excludeHeaderSemantics,
    super.titleSpacing,
    super.collapsedHeight,
    super.expandedHeight,
    super.floating,
    super.pinned,
    super.snap,
    super.stretch,
    super.stretchTriggerOffset,
    super.onStretchTrigger,
    super.shape,
    super.toolbarHeight,
    super.leadingWidth,
    super.toolbarTextStyle,
    super.titleTextStyle,
    super.systemOverlayStyle,
    super.forceMaterialTransparency,
    super.useDefaultSemanticsOrder,
    super.clipBehavior,
    super.actionsPadding,
  });

  /// `SliverAppBar.medium` 的 TV 安全版本。
  ///
  /// 用 super parameter 转发 + `: super.medium()`：本仓库的 Dart 版本允许两者
  /// 共存（已实测 `dart analyze` 通过），因此参数逐个透传，只替换
  /// `automaticallyImplyLeading` 的 TV 默认。
  ///
  /// `toolbarHeight` 故意不暴露：medium 的默认高度来自 framework 私有常量
  /// （`_MediumScrollUnderFlexibleConfig.collapsedHeight`），在这里硬编码会随
  /// framework 升级漂移；当前仓库没有任何 medium 调用方传它，需要时再加。
  /// 不传即沿用 framework 默认，`test/tv/flora_app_bar_test.dart` 会断言这一点。
  const FloraSliverAppBar.medium({
    super.key,
    super.leading,
    super.automaticallyImplyLeading = floraImplyBackButton,
    super.title,
    super.actions,
    super.automaticallyImplyActions,
    super.flexibleSpace,
    super.bottom,
    super.elevation,
    super.scrolledUnderElevation,
    super.shadowColor,
    super.surfaceTintColor,
    super.forceElevated,
    super.backgroundColor,
    super.foregroundColor,
    super.iconTheme,
    super.actionsIconTheme,
    super.primary,
    super.centerTitle,
    super.excludeHeaderSemantics,
    super.titleSpacing,
    super.collapsedHeight,
    super.expandedHeight,
    super.floating,
    super.pinned,
    super.snap,
    super.stretch,
    super.stretchTriggerOffset,
    super.onStretchTrigger,
    super.shape,
    super.leadingWidth,
    super.toolbarTextStyle,
    super.titleTextStyle,
    super.systemOverlayStyle,
    super.forceMaterialTransparency,
    super.useDefaultSemanticsOrder,
    super.clipBehavior,
    super.actionsPadding,
  }) : super.medium();
}
