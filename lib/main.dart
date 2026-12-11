import 'dart:io';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/back_detector.dart';
import 'package:PiliPlus/common/widgets/custom_toast.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/scale_app.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/common/widgets/tv/tv_focus_indicator.dart';
import 'package:PiliPlus/common/widgets/tv/tv_remote_test_host.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/router/app_pages.dart';
import 'package:PiliPlus/pages/phone/phone_app.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/services/logger.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/boot_guard.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/desktop/calc_window_position.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/extension/core_palettes_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/font_utils.dart';
import 'package:PiliPlus/utils/flora_mode.dart';
import 'package:PiliPlus/utils/ios/pip_helper.dart';
import 'package:PiliPlus/utils/json_file_handler.dart';
import 'package:PiliPlus/utils/max_screen_size.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/tv_test_mode.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:catcher_2/catcher_2.dart';
import 'package:collection/collection.dart';
import 'package:dynamic_color/dynamic_color.dart' show DynamicColorPlugin;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

WebViewEnvironment? webViewEnvironment;

EdgeInsets? tmpPadding;

Future<void> _initDownPath() async {
  if (PlatformUtils.isDesktop) {
    final customDownPath = Pref.downloadPath;
    if (customDownPath != null && customDownPath.isNotEmpty) {
      try {
        final dir = Directory(customDownPath);
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }
        downloadPath = customDownPath;
      } catch (e) {
        downloadPath = defDownloadPath;
        await GStorage.setting.delete(SettingBoxKey.downloadPath);
        if (kDebugMode) {
          debugPrint('download path error: $e');
        }
      }
    } else {
      downloadPath = defDownloadPath;
    }
  } else if (Platform.isAndroid) {
    final externalStorageDirPath = (await getExternalStorageDirectory())?.path;
    downloadPath = externalStorageDirPath != null
        ? path.join(externalStorageDirPath, PathUtils.downloadDir)
        : defDownloadPath;
  } else {
    downloadPath = defDownloadPath;
  }
}

Future<void> _initTmpPath() async {
  tmpDirPath = (await getTemporaryDirectory()).path;
}

Future<void> _initAppPath() async {
  appSupportDirPath = (await getApplicationSupportDirectory()).path;
}

void main() async {
  // 手机配对端是同一工程编出的另一种形态：不初始化播放器、存储、账号等电视端设施，
  // 直接跑 Fluent 风格的配对界面（构建时 --dart-define=flora.mode=phone）。
  if (FloraBuild.isPhone) {
    WidgetsFlutterBinding.ensureInitialized();
    runApp(const PhoneApp());
    return;
  }
  ScaledWidgetsFlutterBinding.ensureInitialized();
  // 先把「启动进度」挂到屏幕上。以前初始化全程静默，任何一步抛异常或卡死，
  // 用户只能看到纯黑屏（启动图是黑底），连卡在哪都不知道。
  runApp(const BootShell());
  await _boot();
}

Future<void> _boot() async {
  // 先把启动屏画出来再干重活：MediaKit.ensureInitialized() 是同步调用，
  // 直接执行会占住 UI 线程，首帧永远出不来——那就又回到黑屏了。
  await WidgetsBinding.instance.endOfFrame;
  try {
    Boot.step('初始化播放器（libmpv）');
    try {
      MediaKit.ensureInitialized();
    } catch (e) {
      // 播放器起不来不该拖死整个界面：设置、配对这些页面还能用
      Boot.warn('播放器初始化失败：$e');
    }

    Boot.step('初始化应用目录');
    await _initAppPath();

    Boot.step('打开本地存储');
    try {
      await GStorage.init();
    } catch (e) {
      await Utils.copyText(e.toString(), needToast: false);
      if (kDebugMode) debugPrint('GStorage init error: $e');
      rethrow;
    }

    Boot.step('读取系统动态取色');
    if (Pref.dynamicColor) {
      try {
        await MyApp.initPlatformState();
      } catch (e) {
        Boot.warn('动态取色不可用：$e');
      }
    }

    ScaledWidgetsFlutterBinding.instance.scaleFactor = Pref.uiScale;
    Boot.step('预加载目录 / 缓存 / 字体');
    await Future.wait([
      _initDownPath(),
      _initTmpPath(),
      CacheManager.ensureInitialized(),
      ?FontUtils.init(),
    ]);
    Boot.step('注册后台服务');
    Get
      ..lazyPut(AccountService.new)
      ..lazyPut(DownloadService.new);
    HttpOverrides.global = _CustomHttpOverrides();

    Boot.step('初始化屏幕方向与服务');
    if (PlatformUtils.isMobile) {
      if (Platform.isAndroid) MaxScreenSize.init();
      await Future.wait([
        if (Pref.horizontalScreen) ?fullMode() else ?portraitUpMode(),
        setupServiceLocator(),
        if (Platform.isIOS) IOSPipHelper.init(),
      ]);
    } else if (Platform.isWindows) {
      if (await WebViewEnvironment.getAvailableVersion() != null) {
        webViewEnvironment = await WebViewEnvironment.create(
          settings: WebViewEnvironmentSettings(
            userDataFolder: path.join(appSupportDirPath, 'flutter_inappwebview'),
          ),
        );
      }
    } else if (Platform.isMacOS || Platform.isLinux) {
      await setupServiceLocator();
    }

    Boot.step('初始化网络');
    Request();
    Request.setCookie();
    RequestUtils.syncHistoryStatus();

    SmartDialog.config.toast = SmartConfigToast(displayType: .onlyRefresh);

    FocusManager.instance.addEarlyKeyEventHandler(_onKeyEvent);

    if (PlatformUtils.isMobile) {
      SystemChrome.setEnabledSystemUIMode(.edgeToEdge);
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          statusBarColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
        ),
      );
      if (Platform.isAndroid) {
        FlutterDisplayMode.supported.then((mode) {
          final String? storageDisplay = GStorage.setting.get(
            SettingBoxKey.displayMode,
          );
          DisplayMode? displayMode;
          if (storageDisplay != null) {
            displayMode = mode.firstWhereOrNull(
              (e) => e.toString() == storageDisplay,
            );
          }
          FlutterDisplayMode.setPreferredMode(displayMode ?? DisplayMode.auto);
        });
      } else {
        ScreenBrightnessPlatform.instance.setAutoReset(false);
      }
    }

    if (Pref.enableLog) {
      Boot.step('初始化日志与异常捕获');
      // 异常捕获 logo记录
      final customParameters = {
        'Build Time': DateFormatUtils.format(
          BuildConfig.buildTime,
          format: DateFormatUtils.longFormatDs,
        ),
        'Commit Hash': BuildConfig.commitHash,
        'MPV Api Version': _mpvApiVersion(),
      };
      final fileHandler = await JsonFileHandler.init();

      Catcher2(
        [?fileHandler, const ConsoleHandler()],
        const MyApp(),
        logger: logger,
        customParameters: customParameters,
      );
    } else {
      Boot.step('进入主界面');
      runApp(const MyApp());
    }
    Boot.done();

    if (PlatformUtils.isDesktop) {
      final window = WindowManager.instance.getCurrent();
      if (window != null) {
        final showTitleBar = Pref.showWindowTitleBar;
        // macOS 隐藏标题栏时改用 contentUnderTitleBar，保持窗口可拖动
        final useContentUnderTitleBar = Platform.isMacOS && !showTitleBar;
        window
          ..titleBarStyle = useContentUnderTitleBar || showTitleBar
              ? .normal
              : .hidden
          ..isWindowControlButtonsVisible = true
          ..bounds = calcWindowBounds()
          ..minimumSize = DeviceUtils.desktopMinSize
          ..isVisibleInTaskbar = true
          ..title = Constants.appName;
        if (useContentUnderTitleBar) window.setContentUnderTitleBar(true);
        if (Pref.isWindowMaximized) window.maximize();
        void show([_]) => window
          ..focus()
          ..show();
        switch (WidgetsBinding.instance.schedulerPhase) {
          case .idle || .postFrameCallbacks:
            WidgetsBinding.instance.scheduleFrameCallback(show);
          case .transientCallbacks || .midFrameMicrotasks || .persistentCallbacks:
            WidgetsBinding.instance.addPostFrameCallback(show);
        }
      }
    }
  } catch (e, st) {
    // 任何一步失败都画到屏幕上，别再让用户对着黑屏猜
    Boot.fail(e, st);
  }
}

/// libmpv 没加载成功时读 apiVersion 会抛异常，日志元数据不该因此挂掉
String _mpvApiVersion() {
  try {
    final v = NativePlayer.apiVersion;
    return '${v >> 16}.${v & 0xFFFF}';
  } catch (e) {
    return '不可用（$e）';
  }
}

KeyEventResult _onKeyEvent(KeyEvent event) {
  if (event is KeyDownEvent && event.logicalKey == .escape) {
    _onBack();
    return .handled;
  }
  return .ignored;
}

void _onBack() {
  if (SmartDialog.checkExist()) {
    SmartDialog.dismiss();
    return;
  }

  final route = Get.routing.route;
  if (route is GetPageRoute) {
    if (route.popDisposition == .doNotPop) {
      route.onPopInvokedWithResult(false, null);
      return;
    }
  }

  final navigator = Get.key.currentState!;
  if (navigator.canPop()) {
    navigator.pop();
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static ColorScheme? _light, _dark;

  static (ThemeData, ThemeData) getAllTheme() {
    final dynamicColor = _light != null && _dark != null && Pref.dynamicColor;

    final ColorScheme lightScheme, darkScheme;
    if (dynamicColor) {
      lightScheme = _light!;
      darkScheme = _dark!;
    } else {
      final customColor = Pref.customColor;
      final brandColor =
          colorThemeTypes.elementAtOrNull(customColor)?.color ??
          Color(customColor);
      final variant = Pref.schemeVariant;

      lightScheme = brandColor.asColorSchemeSeed(variant, .light);
      darkScheme = brandColor.asColorSchemeSeed(variant, .dark);
    }

    return (
      ThemeUtils.lightTheme = ThemeUtils.getThemeData(
        colorScheme: lightScheme,
        isDynamic: dynamicColor,
      ),
      ThemeUtils.darkTheme = ThemeUtils.getThemeData(
        isDark: true,
        colorScheme: darkScheme,
        isDynamic: dynamicColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (light, dark) = getAllTheme();
    return GetMaterialApp(
      title: Constants.appName,
      theme: light,
      darkTheme: dark,
      themeMode: ThemeUtils.themeMode = Pref.themeMode,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      locale: const Locale("zh", "CN"),
      fallbackLocale: const Locale("zh", "CN"),
      supportedLocales: const [Locale("zh", "CN"), Locale("en", "US")],
      initialRoute: '/',
      getPages: Routes.getPages,
      defaultTransition: Pref.pageTransition,
      builder: FlutterSmartDialog.init(
        toastBuilder: CustomToast.new,
        loadingBuilder: LoadingWidget.new,
        notifyStyle: const FlutterSmartNotifyStyle(
          warningBuilder: NotifyWarning.new,
        ),
        builder: _builder,
      ),
      navigatorObservers: [
        routeObserver,
        FlutterSmartDialog.observer,
      ],
      scrollBehavior: PlatformUtils.isDesktop
          ? const CustomScrollBehavior()
          : null,
    );
  }

  static Widget _builder(BuildContext context, Widget? child) {
    final uiScale = Pref.uiScale;
    final mediaQuery = MediaQuery.of(context);
    final textScaler = TextScaler.linear(Pref.defaultTextScale);
    if (uiScale != 1.0) {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          size: mediaQuery.size / uiScale,
          padding: tmpPadding ?? mediaQuery.padding / uiScale,
          viewInsets: mediaQuery.viewInsets / uiScale,
          viewPadding: tmpPadding ?? mediaQuery.viewPadding / uiScale,
          devicePixelRatio: mediaQuery.devicePixelRatio * uiScale,
        ),
        child: child!,
      );
    } else {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          padding: tmpPadding,
          viewPadding: tmpPadding,
        ),
        child: child!,
      );
    }
    if (PlatformUtils.isDesktop) {
      return BackDetector(
        onBack: _onBack,
        child: child,
      );
    }
    if (PlatformUtils.isTv) {
      // 遥控器「OK」键在 Android 上是 KEYCODE_DPAD_CENTER，对应 LogicalKeyboardKey.select。
      // Flutter 默认快捷键表没有把 select 映射到 ActivateIntent，电视上会出现
      // 「焦点能移动但按 OK 没反应」，这里补上；gameButtonA 兼容部分手柄。
      final Widget tvChild = child ?? const SizedBox.shrink();
      Widget wrapped = Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        },
        child: tvChild,
      );
      // 手机测试模式：屏蔽触控 + 屏幕虚拟遥控器
      if (TvTestMode.enabled) {
        wrapped = TvRemoteTestHost(child: wrapped);
      }
      // 全局焦点描边 + 焦点自动滚动。放在最外层，任何页面的焦点都能被看见，
      // 不必再给每个列表单独包 TvFocusCard（包了也总会漏）。
      return TvFocusIndicator(child: wrapped);
    }
    return child;
  }

  /// from [DynamicColorBuilderState.initPlatformState]
  ///
  /// Android 12+ 从系统读壁纸取色；读不到就返回 false，让调用方回落到指定颜色。
  static Future<bool> initPlatformState() async {
    if (_light != null || _dark != null) return true;
    // Platform messages may fail, so we use a try/catch PlatformException.
    try {
      final colors = await DynamicColorPlugin.channel.invokeMethod(
        DynamicColorPlugin.methodName,
      );

      if (colors != null) {
        final corePalettes = CorePalettesExt.fromList(colors.toList());
        if (kDebugMode) {
          debugPrint('dynamic_color: Core palette detected.');
        }
        _light = corePalettes.toColorScheme();
        _dark = corePalettes.toColorScheme(brightness: Brightness.dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain core palette.');
      }
    }

    try {
      final Color? accentColor = await DynamicColorPlugin.getAccentColor();

      if (accentColor != null) {
        if (kDebugMode) {
          debugPrint('dynamic_color: Accent color detected.');
        }
        final variant = Pref.schemeVariant;
        _light = accentColor.asColorSchemeSeed(variant, .light);
        _dark = accentColor.asColorSchemeSeed(variant, .dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain accent color.');
      }
    }
    if (kDebugMode) {
      debugPrint('dynamic_color: Dynamic color not detected on this device.');
    }
    GStorage.setting.put(SettingBoxKey.dynamicColor, false);
    return false;
  }
}

class _CustomHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // ..maxConnectionsPerHost = 32
    /// The default value is 15 seconds.
    //   ..idleTimeout = const Duration(seconds: 15);
    if (kDebugMode || Pref.badCertificateCallback) {
      client.badCertificateCallback = (cert, host, port) => true;
    }
    return client;
  }
}
