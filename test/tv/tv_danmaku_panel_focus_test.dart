import 'dart:io';

import 'package:PiliPlus/common/widgets/tv/tv_remote_test_host.dart';
import 'package:PiliPlus/pages/video/widgets/header_mixin.dart';
import 'package:PiliPlus/pages/video/widgets/tv_player_controls.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' as flutter show PopScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

const _playerKey = ValueKey('tvDanmakuTestPlayer');
const _controlsRootKey = ValueKey('tv-player-controls-root');
const _enter = LogicalKeyboardKey.enter;
const _escape = LogicalKeyboardKey.escape;
const _down = LogicalKeyboardKey.arrowDown;
const _left = LogicalKeyboardKey.arrowLeft;
const _up = LogicalKeyboardKey.arrowUp;
const _right = LogicalKeyboardKey.arrowRight;
const _ok = LogicalKeyboardKey.select;

/// 真实弹幕设置面板的 TV DPAD 回归。
///
/// 范围：真实的 [HeaderMixin.showSetDanmaku]（含真实 `PageUtils` 弹层路由）、
/// 真实 [TvPlayerControls] 底栏入口与回焦、真实 Navigator/Focus 系统。
/// 宿主按 `VideoDetailPageV._showTvDanmakuSettings` 的同一份契约在弹层完全
/// 关闭后调用 `TvPlayerControlsState.refocusDanmaku()`，并带上全屏 PopScope。
/// 不是真机/生产入口证据：没有视频播放器、弹幕接口和真实片源。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late PlPlayerController controller;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('tv_danmaku_panel_focus_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    Get.testMode = true;
    controller = PlPlayerController.getInstance();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  late double prevFontScale;
  late double prevFontScaleFs;
  late TvDanmakuPosition prevPosition;

  setUp(() {
    prevFontScale = DanmakuOptions.danmakuFontScale;
    prevFontScaleFs = DanmakuOptions.danmakuFontScaleFS;
    prevPosition = DanmakuOptions.tvDanmakuPosition;
    DanmakuOptions.danmakuFontScale = 1.0;
    DanmakuOptions.danmakuFontScaleFS = 1.2;
    DanmakuOptions.setTvDanmakuPosition(TvDanmakuPosition.middle);
    controller.isFullScreen.value = false;
  });

  tearDown(() {
    DanmakuOptions.danmakuFontScale = prevFontScale;
    DanmakuOptions.danmakuFontScaleFS = prevFontScaleFs;
    DanmakuOptions.setTvDanmakuPosition(prevPosition);
    controller.isFullScreen.value = false;
  });

  testWidgets('底栏打开真实面板：首焦在大小滑杆，DPAD 调值并可选择位置', (
    tester,
  ) async {
    final host = await _pumpHost(
      tester,
      controller,
      fullScreen: true,
      withRemote: true,
    );
    host.openControls();
    await tester.pump();

    await _key(tester, _down);
    await _key(tester, _right);
    await _key(tester, _right);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tvPlayerControlsBottom2',
      reason: '底栏第三项是弹幕设置',
    );

    await _key(tester, _enter);
    await tester.pumpAndSettle();

    expect(find.text('弹幕大小 120%'), findsOneWidget);
    expect(find.text('弹幕位置'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(find.textContaining('智能云屏蔽'), findsNothing);
    expect(find.text('海量弹幕'), findsNothing);
    final size = FocusManager.instance.primaryFocus;
    expect(size?.debugLabel, 'tvDanmakuSizeSlider');

    await _key(tester, _right);
    expect(DanmakuOptions.danmakuFontScaleFS, 1.3);
    expect(DanmakuOptions.danmakuFontScale, 1.3);
    expect(FocusManager.instance.primaryFocus, same(size));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_left));
    await tester.pump();
    expect(DanmakuOptions.danmakuFontScaleFS, 1.2);
    expect(FocusManager.instance.primaryFocus, same(size));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_right));
    await tester.pump();
    expect(DanmakuOptions.danmakuFontScaleFS, 1.3);

    final positions = find.byType(ChoiceChip);
    expect(find.text('弹幕大小 130%'), findsOneWidget);
    expect(
      tester.getCenter(find.byType(Slider)).dy,
      lessThan(tester.getTopLeft(positions.first).dy),
    );
    await _key(tester, _down);
    final focusedIndex = List.generate(3, (index) => index).firstWhere(
      (index) => _focusInside(tester, positions.at(index)),
      orElse: () => -1,
    );
    expect(focusedIndex, greaterThanOrEqualTo(0));
    for (var index = focusedIndex; index > 0; index--) {
      await _key(tester, _left);
    }
    expect(_focusInside(tester, positions.first), isTrue);
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(DanmakuOptions.tvDanmakuPosition, TvDanmakuPosition.top);
    expect(tester.widget<ChoiceChip>(positions.first).selected, isTrue);
    await _key(tester, _right);
    await _key(tester, _right);
    final bottom = FocusManager.instance.primaryFocus;
    expect(_focusInside(tester, positions.last), isTrue);
    await _key(tester, _ok);
    expect(DanmakuOptions.tvDanmakuPosition, TvDanmakuPosition.bottom);
    expect(tester.widget<ChoiceChip>(positions.last).selected, isTrue);
    expect(FocusManager.instance.primaryFocus, same(bottom));
    await _key(tester, _up);
    expect(FocusManager.instance.primaryFocus, same(size));

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();

    expect(find.text('弹幕位置'), findsNothing);
    expect(controller.isFullScreen.value, isTrue);
    expect(host.pageBackCount, 0, reason: '关闭弹层不应触发全屏 PopScope');
    expect(
      tester.widget<IgnorePointer>(find.byKey(_controlsRootKey)).ignoring,
      isFalse,
    );
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tvPlayerControlsBottom2',
      reason: '关闭后回到底栏同一项弹幕设置',
    );
    await _unmountAndFlushIo(tester);
    expect(GStorage.setting.get(SettingBoxKey.tvDanmakuPosition), 'bottom');
    expect(GStorage.setting.get(SettingBoxKey.danmakuFontScale), 1.3);
    expect(GStorage.setting.get(SettingBoxKey.danmakuFontScaleFS), 1.3);
  });

  testWidgets('main.dart 式 Esc 早拦截只关弹层：不退出全屏、回焦同一项、可重开', (
    tester,
  ) async {
    final host = await _pumpHost(tester, controller, fullScreen: true);

    KeyEventResult earlyEsc(KeyEvent event) {
      if (event is KeyDownEvent && event.logicalKey == _escape) {
        Get.key.currentState?.maybePop();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    FocusManager.instance.addEarlyKeyEventHandler(earlyEsc);
    addTearDown(
      () => FocusManager.instance.removeEarlyKeyEventHandler(earlyEsc),
    );

    host.openControls();
    await tester.pump();
    await _key(tester, _down);
    await _key(tester, _right);
    await _key(tester, _right);
    await _key(tester, _enter);
    await tester.pumpAndSettle();
    expect(find.text('弹幕位置'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tvDanmakuSizeSlider',
    );

    // 面板仍打开时重复打开被拦下，不叠第二层路由、不泄漏首焦节点。
    final duplicate = host.showSetDanmaku(waitForTransition: true);
    expect(duplicate, isNull);
    expect(find.text('弹幕位置'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tvDanmakuSizeSlider',
    );

    await _key(tester, _escape);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text('弹幕位置'), findsNothing);
    expect(controller.isFullScreen.value, isTrue);
    expect(host.pageBackCount, 0);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tvPlayerControlsBottom2',
    );

    // 真正关闭完成后可以再次打开，重复打开保护已释放。
    await _key(tester, _enter);
    await tester.pumpAndSettle();
    expect(find.text('弹幕位置'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'tvDanmakuSizeSlider',
    );

    await _key(tester, _escape);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('弹幕位置'), findsNothing);

    // 面板关闭后，全屏 PopScope 仍按原语义处理下一次系统返回。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(host.pageBackCount, 1);
    expect(controller.isFullScreen.value, isFalse);
    await _unmountAndFlushIo(tester);
  });
}

Future<_DanmakuTvHostState> _pumpHost(
  WidgetTester tester,
  PlPlayerController controller, {
  required bool fullScreen,
  bool withRemote = false,
}) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  controller.isFullScreen.value = fullScreen;
  final controlsKey = GlobalKey<TvPlayerControlsState>();
  final playerFocus = FocusNode(debugLabel: 'tvDanmakuTestPlayerFocus');
  addTearDown(playerFocus.dispose);

  await tester.pumpWidget(
    GetMaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      builder: withRemote
          ? (context, child) => TvRemoteTestHost(
              onBack: () => Get.key.currentState?.maybePop(),
              child: child ?? const SizedBox.shrink(),
            )
          : null,
      home: _DanmakuTvHost(
        controller: controller,
        controlsKey: controlsKey,
        playerFocus: playerFocus,
      ),
    ),
  );
  await tester.pump();
  return tester.state<_DanmakuTvHostState>(find.byType(_DanmakuTvHost));
}

class _DanmakuTvHost extends StatefulWidget {
  const _DanmakuTvHost({
    required this.controller,
    required this.controlsKey,
    required this.playerFocus,
  });

  final PlPlayerController controller;
  final GlobalKey<TvPlayerControlsState> controlsKey;
  final FocusNode playerFocus;

  @override
  State<_DanmakuTvHost> createState() => _DanmakuTvHostState();
}

class _DanmakuTvHostState extends State<_DanmakuTvHost>
    with HeaderMixin<_DanmakuTvHost> {
  int pageBackCount = 0;
  bool _danmakuOpen = false;

  @override
  PlPlayerController get plPlayerController => widget.controller;

  void openControls() {
    widget.controlsKey.currentState?.toggleAndFocus();
  }

  Future<void> _openDanmaku() async {
    if (!mounted || _danmakuOpen) return;
    _danmakuOpen = true;
    final pageRoute = ModalRoute.of(context);
    try {
      final route = showSetDanmaku(waitForTransition: true);
      if (route != null) await route;
    } finally {
      _danmakuOpen = false;
      if (mounted && (pageRoute == null || pageRoute.isCurrent)) {
        final controls = widget.controlsKey.currentState;
        if (controls == null || !controls.refocusDanmaku()) {
          widget.playerFocus.requestFocus();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return flutter.PopScope<Object?>(
      canPop: !widget.controller.isFullScreen.value,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && widget.controller.isFullScreen.value) {
          pageBackCount++;
          setState(() {
            widget.controller.isFullScreen.value = false;
          });
        }
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: Focus(
                key: _playerKey,
                focusNode: widget.playerFocus,
                autofocus: true,
                child: const SizedBox(width: 1, height: 1),
              ),
            ),
            TvPlayerControls(
              key: widget.controlsKey,
              controller: widget.controller,
              onDanmakuSettings: _openDanmaku,
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
}

bool _focusInside(WidgetTester tester, Finder finder) {
  final root = tester.element(finder);
  var inside = false;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
    if (element != root) return true;
    inside = true;
    return false;
  });
  return inside;
}

/// 显式卸载最后一帧并让 Hive 真 IO 在测试结束前完成。
///
/// 关闭弹层时真实 `DanmakuOptions.save` 会写 `GStorage.setting`；testWidgets
/// 的 FakeAsync 不推进真实 IO，直接留在写队列里会让 tearDownAll 的
/// `Hive.close()` 永久等待。交替放行真实事件循环与 fake 微任务后再 flush。
Future<void> _unmountAndFlushIo(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.runAsync(() async {
    await GStorage.setting.flush();
  });
  await tester.pump();
}
