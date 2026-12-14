import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// 电视端「下钻页」的统一子壳：本页标题 + 内容（+ 可选底栏）。
///
/// **导航层规则**：一级左栏（`TvBrowseRail`）和二级浏览选项（`TvBrowseBar`）
/// 是主壳浏览层的专属 chrome，只有被 MainApp 的 `TvBrowseScope` 包住的浏览页
/// 才会出现。设置、应用主题这类下钻页一律走**独立路由**，路由不会继承
/// `TvBrowseScope`，因此天然没有两级菜单；主壳里不需要写任何
/// 「routeName == setting/... 就隐藏」的排除清单。
///
/// **TV 不画屏幕返回按钮**（同一条原则，不设例外）：遥控器 Back / Windows
/// Esc / 鼠标侧键都走全局 `_onBack → Navigator.maybePop`，页面不注册
/// PopScope，所以 Back 只是逐级弹栈（主题 → 设置 → 上层启动来源），
/// 不会误退 App。屏上只留本页标题，首个焦点直接落在真实可操作内容上；
/// 业务页自己的 tab 仍留在内容里，不归这个壳管。
///
/// 非 TV 形态（手机）不经过这个壳：设置 / 主题仍走原来的 Scaffold + AppBar。
class TvSubPageShell extends StatelessWidget {
  const TvSubPageShell({
    super.key,
    required this.title,
    required this.child,
    this.footer,
  });

  /// 本页标题（设置 / 应用主题 …），不来自主壳的二级栏。
  final String title;

  /// 页内内容，通常是唯一一个纵向 ListView。
  final Widget child;

  /// 可选底栏（例如 `FloraStatusBar`）；由页面自己给，壳不依赖任何页面组件。
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return Scaffold(
      backgroundColor: scheme.surface,
      // 与旧设置页一致：状态栏区域自己留白，其余交给 SafeArea 的左右/底部。
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                FloraTokens.pageMargin,
                padding.top + FloraTokens.sp4,
                FloraTokens.pageMargin,
                FloraTokens.sp4,
              ),
              // 只有本页标题，没有返回按钮。
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: FloraTokens.fontPageTitle,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: child),
            ?footer,
          ],
        ),
      ),
    );
  }
}
