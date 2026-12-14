import 'dart:io';

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/tv/tv_account_avatar.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/pages/fav/view.dart';
import 'package:PiliPlus/pages/home/tv_recommendations.dart';
import 'package:PiliPlus/pages/home/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/main/tv_browse_memory.dart';
import 'package:PiliPlus/pages/mine/view.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/desktop/tray_controller.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi;

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends PopScopeState<MainApp>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  final _mainController = Get.put(MainController());
  final _tvFlow = PlatformUtils.isTv ? TvBrowseFlow() : null;

  /// 「我的」页头齿轮的焦点。它是内容区里唯一带 selected 的 choice，
  /// 所以从设置路由返回后 TvBrowseFlow 会自己把焦点交回这里。
  final _mineSettingsFocus = PlatformUtils.isTv
      ? (TvBrowseChoiceNode()..selected = true)
      : null;

  late EdgeInsets _padding;
  late ColorScheme _colorScheme;
  Brightness? _brightness;

  @override
  bool get initCanPop => false;

  @override
  void initState() {
    super.initState();
    _tvFlow?.moveTo(.rail);
    addObserverMobile(this);
    if (Platform.isMacOS) {
      HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    }
    if (PlatformUtils.isDesktop) {
      WindowController.instance.init();
      TrayController.instance.init();
    }
    if (!Platform.isMacOS) {
      PiliScheme.init();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _padding = MediaQuery.viewPaddingOf(context);
    _colorScheme = ColorScheme.of(context);
    final brightness = _colorScheme.brightness;
    NetworkImgLayer.reduce =
        NetworkImgLayer.reduceLuxColor != null && brightness.isDark;
    if (PlatformUtils.isDesktop) {
      if (_brightness != brightness) {
        _brightness = brightness;
        nativeapi.Application.instance.setBrightness(
          brightness == .dark ? .dark : .light,
        );
      }
    }
    if (PlatformUtils.isTv) {
      // 电视端固定使用左侧导航：遥控器上下选中，比底部导航更符合操作习惯，
      // 也避免横屏下底部栏被遮挡
      _mainController.useBottomNav = false;
    } else if (!_mainController.useSideBar) {
      _mainController.useBottomNav = MediaQuery.isPortraitOf(context);
    }
  }

  @override
  void didPopNext() {
    addObserverMobile(this);
    _mainController
      ..checkUnreadDynamic()
      ..checkDefaultSearch(true)
      ..checkUnread(_mainController.useBottomNav);
    super.didPopNext();
  }

  @override
  void didPushNext() {
    removeObserverMobile(this);
    super.didPushNext();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _mainController
        ..checkUnreadDynamic()
        ..checkDefaultSearch(true)
        ..checkUnread(_mainController.useBottomNav);
    }
  }

  @override
  void dispose() {
    if (Platform.isMacOS) {
      HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    }
    if (PlatformUtils.isDesktop) {
      WindowController.instance.dispose();
      TrayController.instance.dispose();
    }
    removeObserverMobile(this);
    PiliScheme.listener?.cancel();
    _mineSettingsFocus?.dispose();
    _tvFlow?.dispose();
    GStorage.close();
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    return event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyR &&
        HardwareKeyboard.instance.isMetaPressed &&
        _mainController.refreshRecommendations();
  }

  @pragma('vm:prefer-inline')
  static void _onBack() {
    if (Platform.isAndroid) {
      AndroidHelper.back();
    }
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) return;
    if (_tvFlow case final flow?) {
      // 下钻页（设置 / 主题）是独立路由，系统 Back 先由它们自己的路由弹栈；
      // 只有回到浏览层后，这里才轮到 content → header → rail / 系统返回。
      if (!flow.back()) _onBack();
      return;
    }
    if (_mainController.directExitOnBack) {
      _onBack();
    } else {
      if (_mainController.selectedIndex.value != 0) {
        _mainController
          ..setIndex(0)
          ..barOffset?.value = 0.0
          ..showBottomBar?.value = true
          ..setSearchBar();
      } else {
        _onBack();
      }
    }
  }

  Widget? get _bottomNav {
    Widget? bottomNav;
    if (_mainController.navigationBars.length > 1) {
      if (_mainController.floatingNavBar) {
        bottomNav = Obx(
          () => FloatingNavigationBar(
            onDestinationSelected: _mainController.setIndex,
            selectedIndex: _mainController.selectedIndex.value,
            destinations: _mainController.navigationBars
                .map(
                  (e) => FloatingNavigationDestination(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    selectedIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      } else if (_mainController.enableMYBar) {
        bottomNav = Obx(
          () => NavigationBar(
            maintainBottomViewPadding: true,
            onDestinationSelected: _mainController.setIndex,
            selectedIndex: _mainController.selectedIndex.value,
            destinations: _mainController.navigationBars
                .map(
                  (e) => NavigationDestination(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    selectedIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      } else {
        bottomNav = Obx(
          () => BottomNavigationBar(
            currentIndex: _mainController.selectedIndex.value,
            onTap: _mainController.setIndex,
            iconSize: 16,
            selectedFontSize: 12,
            unselectedFontSize: 12,
            type: .fixed,
            items: _mainController.navigationBars
                .map(
                  (e) => BottomNavigationBarItem(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    activeIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      }

      if (_mainController.hideBottomBar) {
        if (_mainController.barOffset case final barOffset?) {
          return Obx(
            () => FractionalTranslation(
              translation: Offset(0.0, barOffset.value / Style.topBarHeight),
              child: bottomNav,
            ),
          );
        }
        if (_mainController.showBottomBar case final showBottomBar?) {
          return Obx(
            () => AnimatedSlide(
              curve: Curves.easeInOutCubicEmphasized,
              duration: const Duration(milliseconds: 500),
              offset: Offset(0, showBottomBar.value ? 0 : 1),
              child: bottomNav,
            ),
          );
        }
      }
    }

    return bottomNav;
  }

  Widget _sideBar() {
    if (_mainController.navigationBars.length > 1) {
      if (MediaQuery.isTabletOf(context) && _mainController.optTabletNav) {
        return Padding(
          padding: const .only(top: 25),
          child: MediaQuery.removePadding(
            context: context,
            removeRight: true,
            child: Obx(
              () => DrawerTheme(
                data: DrawerThemeData(
                  width:
                      (_mainController.hideSideBarLabel ? 80 : 130) +
                      _padding.left,
                ),
                child: NavigationDrawerTheme(
                  // 档案终端视觉：不用圆角胶囊指示器，改成**直角极浅底 + 主题色文字**，
                  // 行高按规范 48（原来 64 是"电视放大"，已废弃）。
                  data: NavigationDrawerThemeData(
                    tileHeight: FloraTokens.rowHeight,
                    indicatorColor: _colorScheme.primary.withValues(
                      alpha: 0.10,
                    ),
                    indicatorShape: const RoundedRectangleBorder(
                      borderRadius: .all(.circular(FloraTokens.radiusTiny)),
                    ),
                    labelTextStyle: WidgetStateProperty.resolveWith(
                      (states) => TextStyle(
                        fontSize: FloraTokens.fontContent,
                        fontWeight: states.contains(WidgetState.selected)
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: states.contains(WidgetState.selected)
                            ? _colorScheme.primary
                            : _colorScheme.onSurfaceVariant,
                      ),
                    ),
                    iconTheme: WidgetStateProperty.resolveWith(
                      (states) => IconThemeData(
                        size: FloraTokens.iconSizeLarge,
                        color: states.contains(WidgetState.selected)
                            ? _colorScheme.primary
                            : _colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  child: NavigationDrawer(
                    /// apply `lib/scripts/navigation_drawer.patch`
                    flex: 5,
                    backgroundColor: Colors.transparent,
                    onDestinationSelected: _mainController.setIndex,
                    selectedIndex: _mainController.selectedIndex.value,
                    header: Expanded(flex: 4, child: userAndSearchVertical()),
                    tilePadding: const EdgeInsets.symmetric(
                      vertical: FloraTokens.sp1,
                      horizontal: FloraTokens.sp3,
                    ),
                    indicatorShape: const RoundedRectangleBorder(
                      borderRadius: .all(.circular(FloraTokens.radiusTiny)),
                    ),
                    children: _mainController.navigationBars
                        .map(
                          (e) => NavigationDrawerDestination(
                            label: _mainController.hideSideBarLabel
                                ? Semantics(
                                    label: e.label,
                                    child: const SizedBox.shrink(),
                                  )
                                : Text(e.label),
                            icon: _buildIcon(type: e),
                            selectedIcon: _buildIcon(type: e, selected: true),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return Obx(
        () => NavigationRailTheme(
          // 与抽屉保持一致：直角极浅底指示器、行高 48、字号 14、图标 20
          data: NavigationRailThemeData(
            minWidth: 88,
            indicatorColor: _colorScheme.primary.withValues(alpha: 0.10),
            indicatorShape: const RoundedRectangleBorder(
              borderRadius: .all(.circular(FloraTokens.radiusTiny)),
            ),
            selectedIconTheme: IconThemeData(
              size: FloraTokens.iconSizeLarge,
              color: _colorScheme.primary,
            ),
            unselectedIconTheme: IconThemeData(
              size: FloraTokens.iconSizeLarge,
              color: _colorScheme.onSurfaceVariant,
            ),
            selectedLabelTextStyle: TextStyle(
              fontSize: FloraTokens.fontContent,
              fontWeight: FontWeight.w600,
              color: _colorScheme.primary,
            ),
            unselectedLabelTextStyle: TextStyle(
              fontSize: FloraTokens.fontContent,
              color: _colorScheme.onSurfaceVariant,
            ),
          ),
          child: NavigationRail(
            groupAlignment: 0.5,
            labelType: _mainController.hideSideBarLabel ? .none : .selected,
            leading: userAndSearchVertical(),
            backgroundColor: Colors.transparent,
            onDestinationSelected: _mainController.setIndex,
            selectedIndex: _mainController.selectedIndex.value,
            destinations: _mainController.navigationBars
                .map(
                  (e) => NavigationRailDestination(
                    label: Text(e.label),
                    icon: _buildIcon(type: e),
                    selectedIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        ),
      );
    }
    return Container(
      width: 80,
      margin: .only(top: 12 + _padding.top, left: _padding.left),
      child: userAndSearchVertical(),
    );
  }

  void _openTvSearch() {
    final home = _mainController.homeController;
    Get.toNamed(
      '/search',
      parameters: home.enableSearchWord
          ? {'hintText': home.defaultSearch.value}
          : null,
    );
  }

  static IconData _tvHomeIcon(HomeTabType tab) => switch (tab) {
    .rcmd => Icons.grid_view_outlined,
    .hot => Icons.trending_up,
    .rank => Icons.apps,
    .live => Icons.live_tv,
    .bangumi => Icons.animation,
    .cinema => Icons.movie_outlined,
  };

  void _confirmTvSection(String id) {
    _mainController.selectTvSection(id);
    _tvFlow!.moveTo(.header);
  }

  /// 浏览层 chrome 归 MainApp 独占：一级左栏和每个浏览页的二级选项只在
  /// [_tvPages] 的 TvBrowseScope 里出现。设置 / 应用主题这类下钻页一律走
  /// **独立路由**——路由不会继承 TvBrowseScope，所以它们天然没有两级菜单，
  /// 这里也就不需要任何「按页面 / 路由名隐藏菜单」的条件。
  ///
  /// 返回时先让设置路由弹栈，再把浏览层拉回 content，「我的」齿轮重新拿到
  /// 焦点；rail 的选中栏目、各栏分类（TvBrowseMemory / TvBrowseStack 的已访页）
  /// 都留在当前壳里，不重建、不清空。
  Future<void> _openTvSettings() async {
    final flow = _tvFlow;
    if (flow == null) return;
    // 入口快照：只有回到同一个栏目、且 MainApp 重新成为当前路由时，才把
    // 焦点交回齿轮。若设置是被 offAll / 换栈清掉的，不要抢新路由的焦点。
    final section = _mainController.tvSection.value;
    await Get.toNamed('/setting', preventDuplicates: false);
    if (!mounted || section != _mainController.tvSection.value) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    // 齿轮在「我的」内容区：鼠标从 rail 直接点进来时，原焦点不在齿轮上，
    // 这里显式回到 content，让 gear（唯一的 selected choice）接管焦点。
    flow.moveTo(.content);
  }

  Widget _tvRail() {
    final main = _mainController;
    final account = main.accountService;
    return Obx(() {
      final current = main.tvSection.value;
      final face = account.isLogin.value ? account.face.value : null;
      return TvBrowseRail(
        flow: _tvFlow,
        safeInsets: _padding,
        destinations: [
          for (final tab in main.homeController.tabs)
            TvRailDestination(
              id: tab.name,
              label: tab.label,
              icon: Icon(_tvHomeIcon(tab)),
            ),
          TvRailDestination(
            id: NavigationBarType.dynamics.name,
            label: NavigationBarType.dynamics.label,
            icon: _buildIcon(type: .dynamics),
          ),
          const TvRailDestination(
            id: TvBrowseMemory.favorites,
            label: '收藏',
            icon: Icon(Icons.bookmark_border),
          ),
        ],
        selectedId: current,
        account: TvAccountAvatar(face: face),
        accountSelected: current == NavigationBarType.mine.name,
        onAccount: () => _confirmTvSection(NavigationBarType.mine.name),
        onSelected: (id) => _confirmTvSection(id as String),
      );
    });
  }

  Widget _tvPages() {
    final main = _mainController;
    return Obx(() {
      final ids = main.tvSections;
      final selected = main.tvSection.value;
      final pages = <Widget>[
        for (final tab in main.homeController.tabs)
          tab == .rcmd ? const TvRecommendations() : tab.page,
        NavigationBarType.dynamics.page,
        _tvFavorites(),
        TvBrowsePane(
          header: const TvBrowseBar(title: '我的'),
          child: MinePage(
            onOpenSettings: _openTvSettings,
            focusNode: _mineSettingsFocus,
          ),
        ),
      ];
      return TvBrowseStack(
        index: ids.indexOf(selected),
        children: [
          for (final (index, page) in pages.indexed)
            TvBrowseScope(
              key: ValueKey(ids[index]),
              flow: _tvFlow,
              // 同一时刻只让一个浏览页挂 header/content，避免两个 region 抢焦点；
              // 下钻页是独立路由，不在这份列表里，也不会继承这里的 scope。
              active: ids[index] == selected,
              onSearch: _openTvSearch,
              savedTabId: TvBrowseMemory.readTab(ids[index]),
              onTabSelected: (tabId) =>
                  TvBrowseMemory.selectTab(ids[index], tabId),
              child: page,
            ),
        ],
      );
    });
  }

  Widget _tvFavorites() {
    // 不在内层再套 Obx：这里读取 isLogin 要落在外层 _tvPages 的 Obx 里，
    // 换帐号时同一次构建就能用最新的 savedTabId 重新挂 FavPage(key: mid)。
    final signedIn = _mainController.accountService.isLogin.value;
    // Never reuse a previous user's mounted scroll/list state.
    return signedIn
        ? FavPage.embedded(key: ValueKey(Accounts.main.mid))
        : TvBrowsePane(
            header: const TvBrowseBar(title: '收藏'),
            child: Center(
              child: FilledButton.icon(
                onPressed: () => Get.toNamed('/loginPage'),
                icon: const Icon(Icons.qr_code),
                label: const Text('扫码登录以查看收藏'),
              ),
            ),
          );
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (_tvFlow != null) {
      child = _tvPages();
    } else if (_mainController.mainTabBarView) {
      child = TabBarView(
        controller: _mainController.controller,
        physics: const NeverScrollableScrollPhysics(),
        scrollDirection: _mainController.useBottomNav ? .horizontal : .vertical,
        children: _mainController.navigationBars
            .map((nav) => nav.page)
            .toList(),
      );
    } else {
      child = PageView(
        controller: _mainController.controller,
        physics: const NeverScrollableScrollPhysics(),
        children: _mainController.navigationBars
            .map((nav) => nav.page)
            .toList(),
      );
    }

    Widget? sideBar;
    Widget? bottomNav;
    final EdgeInsets padding;
    if (PlatformUtils.isTv) {
      sideBar = _tvRail();
      padding = EdgeInsets.only(top: _padding.top, right: _padding.right);
    } else if (_mainController.useBottomNav) {
      bottomNav = _bottomNav;
      if (bottomNav != null) {
        bottomNav = MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: bottomNav,
        );
      }
      padding = _padding.copyWith(bottom: 0);
    } else {
      sideBar = DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: _colorScheme.outline.withValues(alpha: 0.06),
            ),
          ),
        ),
        child: _sideBar(),
      );
      padding = .only(top: _padding.top, right: _padding.right);
    }

    child = Material(
      child: MainLayout(
        sideBar: sideBar,
        bottomNav: bottomNav,
        body: Padding(padding: padding, child: child),
      ),
    );

    if (PlatformUtils.isMobile) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarBrightness: _colorScheme.brightness,
          statusBarIconBrightness: _colorScheme.brightness.reverse,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: _colorScheme.brightness.reverse,
        ),
        child: child,
      );
    }

    return child;
  }

  Widget _buildIcon({required NavigationBarType type, bool selected = false}) {
    final icon = selected ? type.selectIcon : type.icon;
    return type == .dynamics
        ? Obx(() {
            final dynCount = _mainController.dynCount.value;
            return Badge(
              isLabelVisible: dynCount > 0,
              label: _mainController.dynamicBadgeMode == .number
                  ? Text(dynCount.toString())
                  : null,
              padding: const .symmetric(horizontal: 6),
              child: icon,
            );
          })
        : icon;
  }

  Widget userAndSearchVertical() {
    return Column(
      children: [
        userAvatar(colorScheme: _colorScheme, mainController: _mainController),
        const SizedBox(height: 8),
        msgBadge(_mainController),
        IconButton(
          tooltip: '搜索',
          icon: const Icon(Icons.search_outlined, semanticLabel: '搜索'),
          onPressed: () => Get.toNamed('/search'),
        ),
      ],
    );
  }
}
