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
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/pages/home/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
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
  late EdgeInsets _padding;
  late ColorScheme _colorScheme;
  Brightness? _brightness;

  @override
  bool get initCanPop => false;

  @override
  void initState() {
    super.initState();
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

  Widget _tvRail() {
    final main = _mainController;
    final nav = main.navigationBars;
    final home = main.homeController;
    final account = main.accountService;
    return Obx(() {
      final current = nav[main.selectedIndex.value];
      final face = account.isLogin.value ? account.face.value : null;
      return ListenableBuilder(
        listenable: home.tabController,
        builder: (context, _) => TvBrowseRail(
          safeInsets: _padding,
          destinations: [
            for (final tab in home.tabs)
              TvRailDestination(
                id: tab,
                label: tab.label,
                icon: Icon(_tvHomeIcon(tab)),
              ),
            TvRailDestination(
              id: NavigationBarType.dynamics,
              label: NavigationBarType.dynamics.label,
              icon: _buildIcon(type: .dynamics),
            ),
            const TvRailDestination(
              id: 'favorites',
              label: '收藏',
              icon: Icon(Icons.bookmark_border),
            ),
          ],
          selectedId: current == .home
              ? home.tabs[home.tabController.index]
              : current,
          account: TvAccountAvatar(face: face),
          accountSelected: current == .mine,
          onAccount: () => main.toMinePage(),
          onSelected: (id) {
            if (id is HomeTabType) {
              home.tabController.index = home.tabs.indexOf(id);
              final index = nav.indexOf(NavigationBarType.home);
              if (main.selectedIndex.value != index) main.setIndex(index);
            } else if (id == NavigationBarType.dynamics) {
              final index = nav.indexOf(NavigationBarType.dynamics);
              if (main.selectedIndex.value != index) main.setIndex(index);
            } else if (id == 'favorites') {
              Get.toNamed(account.isLogin.value ? '/fav' : '/loginPage');
            }
          },
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget page(NavigationBarType nav) {
      final page = nav.page;
      if (!PlatformUtils.isTv) return page;
      return Obx(
        () => ExcludeFocus(
          excluding:
              _mainController.navigationBars[_mainController
                  .selectedIndex
                  .value] !=
              nav,
          child: nav == .mine
              ? Column(
                  children: [
                    const TvBrowseBar(title: '我的'),
                    Expanded(child: page),
                  ],
                )
              : page,
        ),
      );
    }

    Widget child;
    if (_mainController.mainTabBarView) {
      child = TabBarView(
        controller: _mainController.controller,
        physics: const NeverScrollableScrollPhysics(),
        scrollDirection: _mainController.useBottomNav ? .horizontal : .vertical,
        children: _mainController.navigationBars.map(page).toList(),
      );
    } else {
      child = PageView(
        controller: _mainController.controller,
        physics: const NeverScrollableScrollPhysics(),
        children: _mainController.navigationBars.map(page).toList(),
      );
    }

    Widget? sideBar;
    Widget? bottomNav;
    final EdgeInsets padding;
    if (PlatformUtils.isTv) {
      sideBar = _tvRail();
      padding = EdgeInsets.only(top: _padding.top, right: _padding.right);
      child = TvBrowseScope(onSearch: _openTvSearch, child: child);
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
