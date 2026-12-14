import 'dart:io';

import 'package:PiliPlus/common/widgets/tv/tv_remote_test_host.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/pages/video/widgets/tv_player_controls.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/foundation.dart'
    show ValueChanged, ValueListenable, ValueNotifier;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show Player;

/// 电视端播放器控制层三分区回归。
///
/// 覆盖真实 [FocusNode] 焦点导航、中心调进度、顶/底区返回中心、
/// OK 触发对应动作、菜单/Back/自动隐藏、选集/画质/全屏/弹幕设置回调，
/// 以及祖先 PlayerFocus 风格节点不会抢到已被控制层消费的方向键/OK。
/// 控制器是真实 [PlPlayerController] 单例；播放器相关副作用通过组件上
/// `@visibleForTesting` 钩子记录，播放状态用可控 `ValueNotifier` 驱动，
/// 不联网、不初始化 mpv、不宣称真实媒体硬件。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late PlPlayerController controller;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('tv_player_controls_test_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    Get.testMode = true;
    controller = PlPlayerController.getInstance();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() {
    controller
      ..playerStatus = PlayerStatus.paused
      ..isLive = false
      ..isFullScreen.value = false
      ..controlsLock.value = false;
  });

  testWidgets('菜单键呼出并聚焦中心，三分区动作齐全且不抢焦点', (tester) async {
    final probes = _Probes(controller);
    final host = await _pumpHost(tester, controller, probes);

    expect(_isHidden(tester), isTrue);
    expect(find.text('弹幕设置'), findsOneWidget);
    expect(find.text('播放'), findsOneWidget);
    expect(find.text('选集'), findsOneWidget);
    expect(find.text('清晰度'), findsOneWidget);
    expect(find.text('全屏'), findsOneWidget);

    await _openWithMenu(tester, host);

    expect(_isHidden(tester), isFalse);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('中心左右实际调进度、按方向独立节流、不漏给 PlayerFocus', (tester) async {
    final probes = _Probes(controller);
    final host = await _pumpHost(tester, controller, probes);
    await _openWithMenu(tester, host);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(probes.backward, [const Duration(seconds: 10)]);

    // 连发同一方向被节流；重复事件也不能发展成多次 seek。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(probes.backward, hasLength(1));

    // 另一方向独立，不需要等上一次冷却结束。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(probes.forward, [const Duration(seconds: 10)]);

    await tester.pump(const Duration(milliseconds: 250));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(probes.backward, hasLength(2));
    expect(probes.backward.last, const Duration(seconds: 10));

    expect(_focusIn(tester, 'tv-controls-center'), isTrue);
    expect(host.strayKeys, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('中心上下进顶/底，顶 ArrowDown 回中，底 ArrowUp 回中，区内移动', (tester) async {
    final probes = _Probes(controller);
    final host = await _pumpHost(tester, controller, probes);
    await _openWithMenu(tester, host);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-danmaku'), isTrue);

    // 顶区再上、左右都留在顶区。
    for (final key in [
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
      expect(_focusIn(tester, 'tv-controls-danmaku'), isTrue);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-backward'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-forward'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-episodes'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-forward'), isTrue);

    // 底区再下仍留在底区。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-forward'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    // 回到中心后，下方向记得上次所在底区动作。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-forward'), isTrue);

    expect(host.strayKeys, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('OK 中心切换播放，底区/顶区 OK 执行对应功能', (tester) async {
    final probes = _Probes(controller);
    var episodes = 0;
    var quality = 0;
    var danmaku = 0;
    final host = await _pumpHost(
      tester,
      controller,
      probes,
      onEpisodes: () => episodes++,
      onQuality: () => quality++,
      onDanmakuSettings: () => danmaku++,
    );
    await _openWithMenu(tester, host);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(probes.togglePlayCount, 1);
    expect(find.text('暂停'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(probes.backward, [const Duration(seconds: 10)]);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(episodes, 1);
    expect(_isHidden(tester), isTrue);

    await _openWithMenu(tester, host);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(_focusIn(tester, 'tv-controls-quality'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(quality, 1);
    expect(_isHidden(tester), isTrue);

    await _openWithMenu(tester, host);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-danmaku'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(danmaku, 1);
    expect(_isHidden(tester), isTrue);

    expect(host.strayKeys, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全屏动作经测试探针记录并保持控制层，文案随状态刷新', (tester) async {
    final probes = _Probes(controller);
    final host = await _pumpHost(tester, controller, probes);
    await _openWithMenu(tester, host);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(_focusIn(tester, 'tv-controls-fullscreen'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(probes.fullscreenRequests, [true]);
    expect(_isHidden(tester), isFalse);

    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('退出全屏'), findsOneWidget);
    expect(_focusIn(tester, 'tv-controls-fullscreen'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(probes.fullscreenRequests, [true, false]);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('全屏'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('菜单键/Back 收起并回焦播放器，4 秒自动隐藏', (tester) async {
    final probes = _Probes(controller);
    final host = await _pumpHost(tester, controller, probes);
    await _openWithMenu(tester, host);

    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);
    expect(host.strayKeys, isEmpty);

    await _openWithMenu(tester, host);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);
    expect(host.strayKeys, isEmpty);

    await _openWithMenu(tester, host);
    await tester.pump(const Duration(seconds: 3));
    expect(_isHidden(tester), isFalse);
    await tester.pump(const Duration(seconds: 1, milliseconds: 100));
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('直播中心左右不调用进度，避免对直播 seek', (tester) async {
    controller.isLive = true;
    final probes = _Probes(controller);
    final host = await _pumpHost(tester, controller, probes);
    await _openWithMenu(tester, host);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();

    expect(probes.backward, isEmpty);
    expect(probes.forward, isEmpty);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);
    expect(host.strayKeys, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全屏 paused 状态事件自动呼出并聚焦中心，暂停常驻，恢复播放后隐藏回焦', (
    tester,
  ) async {
    final status = ValueNotifier<PlayerStatus>(PlayerStatus.paused);
    addTearDown(status.dispose);
    final probes = _Probes(controller, status: status);
    controller.isFullScreen.value = true;
    final host = await _pumpFocusHost(
      tester,
      controller,
      probes,
      status: status,
    );

    expect(_isHidden(tester), isTrue);
    // 正常播放事件不呼出。
    status.value = PlayerStatus.playing;
    await tester.pump();
    expect(_isHidden(tester), isTrue);

    // 全屏播放收到 .paused（生产由真实媒体事件触发；这里由可控状态源
    // 驱动同一个 status listener 分支）。
    status.value = PlayerStatus.paused;
    await tester.pump();

    expect(_isHidden(tester), isFalse);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isFalse);
    expect(find.text('播放'), findsOneWidget);

    // 已暂停的全屏覆盖层不因 4 秒计时隐藏。
    await tester.pump(const Duration(seconds: 5));
    expect(_isHidden(tester), isFalse);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    // 中心 OK -> 测试替身执行与真实 onDoubleTapCenter 相同的语义：切到 playing。
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(probes.togglePlayCount, 1);
    expect(find.text('暂停'), findsOneWidget);

    // 恢复播放后回到 4 秒隐藏节奏，并把焦点还给播放器节点。
    await tester.pump(const Duration(seconds: 4, milliseconds: 100));
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('自动进入只在全屏且焦点属于播放器时发生，Back 收起后不循环重抢', (tester) async {
    final status = ValueNotifier<PlayerStatus>(PlayerStatus.playing);
    addTearDown(status.dispose);
    final probes = _Probes(controller, status: status);
    controller.isFullScreen.value = false;
    final host = await _pumpFocusHost(
      tester,
      controller,
      probes,
      status: status,
    );

    // 非全屏暂停：保持原行为，不自动呼出。
    status.value = PlayerStatus.paused;
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    // 全屏，但焦点在页面其它控件（右栏等）：不抢焦点。
    controller.isFullScreen.value = true;
    await tester.pump();
    host.focusOutside();
    await tester.pump();
    status.value = PlayerStatus.playing;
    await tester.pump();
    status.value = PlayerStatus.paused;
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.outsideFocus.hasPrimaryFocus, isTrue);

    // 全屏且焦点就在播放器局部：自动进入中心。
    host.focusPlayer();
    await tester.pump();
    status.value = PlayerStatus.playing;
    await tester.pump();
    status.value = PlayerStatus.paused;
    await tester.pump();
    expect(_isHidden(tester), isFalse);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    // 用户 Back 收起后回焦播放器；暂停状态沿用，不应再次循环自动进入。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    await tester.pump(const Duration(seconds: 6));
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    // 控件锁开启时不自动呼出（锁定期间只有播放器按键）。
    controller.controlsLock.value = true;
    await tester.pump();
    status.value = PlayerStatus.playing;
    await tester.pump();
    status.value = PlayerStatus.paused;
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    controller.controlsLock.value = false;

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('弹幕/选集弹层关闭后回到播放器，清晰度无弹层也不丢焦', (tester) async {
    final status = ValueNotifier<PlayerStatus>(PlayerStatus.playing);
    addTearDown(status.dispose);
    var quality = 0;
    final probes = _Probes(controller, status: status);
    controller.isFullScreen.value = true;
    final host = await _pumpFocusHost(
      tester,
      controller,
      probes,
      status: status,
      onQuality: () => quality++,
    );

    // 弹幕设置：打开真实模态路由，关闭后焦点回到播放器。
    await _openWithMenuNode(tester, host.playerFocus);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-danmaku'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.panelPushes, 1);
    await tester.pump(const Duration(milliseconds: 400));
    expect(host.playerFocus.hasPrimaryFocus, isFalse);
    host.popPanel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    // 选集：同样先回焦播放器，弹层关闭后仍可用。
    await _openWithMenuNode(tester, host.playerFocus);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-episodes'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.panelPushes, 2);
    await tester.pump(const Duration(milliseconds: 400));
    host.popPanel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    // 清晰度是一键循环，不弹层：收起后立即回焦播放器。
    await _openWithMenuNode(tester, host.playerFocus);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(_focusIn(tester, 'tv-controls-quality'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(quality, 1);
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    '硬件 OK 经真实 PlayerFocus 触发 onDoubleTapCenter 暂停，Up/Down 进顶/底且不调音量/进度',
    (
      tester,
    ) async {
      final probe = _PlayerControllerProbe()..isFullScreen.value = true;
      await _pumpProbeFocusHost(tester, probe);
      expect(_isHidden(tester), isTrue);

      // 普通遥控器 OK 走 PlayerFocus 的按键入口，由它调用真实
      // onDoubleTapCenter；探针内部模拟媒体 playing -> paused 并派发 status。
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();

      expect(probe.doubleTapCount, 1);
      expect(probe.playerStatus, PlayerStatus.paused);
      expect(_isHidden(tester), isFalse);
      expect(_focusIn(tester, 'tv-controls-center'), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(_focusIn(tester, 'tv-controls-danmaku'), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_focusIn(tester, 'tv-controls-center'), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_focusIn(tester, 'tv-controls-backward'), isTrue);

      // 进入三分区后，上下键只导航，不能再落到 PlayerFocus 的音量调节；
      // 全程也没有触发 seek。
      expect(probe.volumeCount, 0);
      expect(probe.forwardCount, 0);
      expect(probe.backwardCount, 0);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('虚拟遥控 OK 走 Actions/ActivateIntent 暂停并自动进入中心，方向键仍走三分区', (
    tester,
  ) async {
    final probe = _PlayerControllerProbe()..isFullScreen.value = true;
    final host = await _pumpProbeFocusHost(tester, probe, withRemote: true);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);
    expect(_isHidden(tester), isTrue);

    // TvRemoteTestHost 的 OK 按钮发真实 ActivateIntent，不是直接改状态。
    await tester.tap(find.text('OK'));
    await tester.pump();

    expect(probe.doubleTapCount, 1);
    expect(probe.playerStatus, PlayerStatus.paused);
    expect(_isHidden(tester), isFalse);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    // 同一套 DirectionalFocusIntent 路线：上进顶区、下回中心。
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-danmaku'), isTrue);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-backward'), isTrue);
    expect(probe.volumeCount, 0);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('动作键按住只缩放、松手才触发一次，空格可用且焦点/命中几何不变', (
    tester,
  ) async {
    final probes = _Probes(controller);
    final host = await _pumpHost(tester, controller, probes);
    await _openWithMenu(tester, host);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    final center = find.byKey(const ValueKey('tv-controls-center'));
    final transformFinder = find.descendant(
      of: center,
      matching: find.byWidgetPredicate(
        (widget) => widget is Transform && !widget.transformHitTests,
      ),
    );
    expect(transformFinder, findsOneWidget);
    expect(
      tester.widget<Transform>(transformFinder).transform.storage[0],
      1.0,
    );

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    final pressed = tester.widget<Transform>(transformFinder);
    expect(pressed.transform.storage[0], lessThan(1.0));
    expect(pressed.transformHitTests, isFalse);
    expect(probes.togglePlayCount, 0);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    // 按住超过旧长按时长也不触发：短按模式没有长按动作。
    await tester.pump(const Duration(milliseconds: 500));
    expect(probes.togglePlayCount, 0);

    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(probes.togglePlayCount, 1);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(probes.togglePlayCount, 1);
    expect(
      tester.widget<Transform>(transformFinder).transform.storage[0],
      closeTo(1.0, 0.001),
    );

    // 空格仍走按钮动作，并且同样只在松手时触发一次。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(probes.togglePlayCount, 1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(probes.togglePlayCount, 2);
    expect(host.strayKeys, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('320 窄视窗底部 HUD 自然换行且不溢出，焦点顺序不变', (tester) async {
    final probes = _Probes(controller);
    final host = await _pumpHost(
      tester,
      controller,
      probes,
      size: const Size(320, 180),
    );
    await _openWithMenu(tester, host);
    expect(tester.takeException(), isNull);
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);

    const screen = Rect.fromLTWH(0, 0, 320, 180);
    const bottomIds = [
      'backward',
      'forward',
      'episodes',
      'quality',
      'fullscreen',
    ];
    Rect controlRect(String id) => tester.getRect(
      find.descendant(
        of: find.byKey(ValueKey('tv-controls-$id')),
        matching: find.byType(AnimatedContainer),
      ),
    );
    final rowTops = <double>[];
    for (final id in bottomIds) {
      final rect = controlRect(id);
      expect(screen.contains(rect.topLeft), isTrue, reason: id);
      expect(
        screen.contains(rect.bottomRight - const Offset(0.01, 0.01)),
        isTrue,
        reason: id,
      );
      if (!rowTops.any((top) => (top - rect.top).abs() < 0.5)) {
        rowTops.add(rect.top);
      }
    }
    // 320 宽时 5 个动作自然换到 2 行，首行保留 3–4 列。
    expect(rowTops, hasLength(2));
    final firstRowTop = rowTops.reduce((a, b) => a < b ? a : b);
    final firstRowCount = bottomIds
        .where((id) => (controlRect(id).top - firstRowTop).abs() < 0.5)
        .length;
    expect(firstRowCount, greaterThanOrEqualTo(3));
    expect(firstRowCount, lessThanOrEqualTo(4));

    // 换行后焦点顺序仍是 后退 → 前进 → 选集 → 清晰度 → 全屏。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-backward'), isTrue);
    for (final next in [
      'forward',
      'episodes',
      'quality',
      'fullscreen',
      'backward',
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_focusIn(tester, 'tv-controls-$next'), isTrue);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_focusIn(tester, 'tv-controls-center'), isTrue);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// 记录控制器真实副作用（通过组件测试钩子），并同步玩家状态用于文案断言。
class _Probes {
  _Probes(this.controller, {this.status});

  final PlPlayerController controller;

  /// 可控播放状态源：出现时组件观察它而不是 controller 的媒体 listener。
  final ValueNotifier<PlayerStatus>? status;

  final List<Duration> backward = [];
  final List<Duration> forward = [];
  final List<bool> fullscreenRequests = [];
  int togglePlayCount = 0;

  void onBackward(Duration duration) => backward.add(duration);

  void onForward(Duration duration) => forward.add(duration);

  void onTogglePlay() {
    togglePlayCount++;
    final next = controller.playerStatus.isPlaying
        ? PlayerStatus.paused
        : PlayerStatus.playing;
    controller.playerStatus = next;
    status?.value = next;
  }

  void onToggleFullScreen(bool status) {
    fullscreenRequests.add(status);
    controller.isFullScreen.value = status;
  }
}

class _Host extends StatefulWidget {
  const _Host({
    required this.controller,
    required this.probes,
    this.onEpisodes,
    this.onQuality,
    this.onDanmakuSettings,
    this.size = const Size(1280, 720),
  });

  final PlPlayerController controller;
  final _Probes probes;
  final VoidCallback? onEpisodes;
  final VoidCallback? onQuality;
  final VoidCallback? onDanmakuSettings;
  final Size size;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final GlobalKey<TvPlayerControlsState> controlsKey =
      GlobalKey<TvPlayerControlsState>();
  final FocusNode playerFocus = FocusNode(debugLabel: 'testPlayerFocus');
  final List<LogicalKeyboardKey> strayKeys = [];

  @override
  void dispose() {
    playerFocus.dispose();
    super.dispose();
  }

  void focusPlayer() {
    playerFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
        // 模拟 PlayerFocus：播放器节点持有焦点并消费按键；菜单键
        // 按生产 contract 调 toggleAndFocus()。控制层内的按键应被内层消费，
        // 不应再冒泡到这里（否则会被记录进 strayKeys 或误触 PlayerFocus 逻辑）。
        body: Focus(
          focusNode: playerFocus,
          autofocus: true,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.contextMenu) {
              controlsKey.currentState?.toggleAndFocus();
              return KeyEventResult.handled;
            }
            if (event is KeyDownEvent) {
              strayKeys.add(event.logicalKey);
            }
            return KeyEventResult.handled;
          },
          child: SizedBox(
            width: widget.size.width,
            height: widget.size.height,
            child: TvPlayerControls(
              key: controlsKey,
              controller: widget.controller,
              onEpisodes: widget.onEpisodes,
              onQuality: widget.onQuality,
              onDanmakuSettings: widget.onDanmakuSettings,
              debugOnBackward: widget.probes.onBackward,
              debugOnForward: widget.probes.onForward,
              debugOnTogglePlay: widget.probes.onTogglePlay,
              debugOnToggleFullScreen: widget.probes.onToggleFullScreen,
            ),
          ),
        ),
      ),
    );
  }
}

/// 轻量控制器探针：只实现覆盖层 / [PlayerFocus] 真正用到的入口。
///
/// [onDoubleTapCenter] 由真实 [PlayerFocus] 的 OK 入口调用，内部模拟媒体
/// playing -> paused 并向真实 status listener 派发；测试不直接 set status
/// 充做 OK，也不初始化 mpv、不联网。
class _PlayerControllerProbe implements PlPlayerController {
  _PlayerControllerProbe({PlayerStatus initialStatus = PlayerStatus.playing})
    : playerStatus = initialStatus;

  @override
  PlayerStatus playerStatus;

  @override
  final RxBool isFullScreen = RxBool(false);

  @override
  final RxBool controlsLock = RxBool(false);

  @override
  final Rx<DataStatus> dataStatus = Rx(DataStatus.loaded);

  final Set<ValueChanged<PlayerStatus>> _statusListeners = {};

  @override
  bool isLive = false;

  @override
  final Player? videoPlayerController = _FakePlayer();

  int doubleTapCount = 0;
  int forwardCount = 0;
  int backwardCount = 0;
  int volumeCount = 0;

  @override
  void addStatusLister(ValueChanged<PlayerStatus> listener) =>
      _statusListeners.add(listener);

  @override
  void removeStatusLister(ValueChanged<PlayerStatus> listener) =>
      _statusListeners.remove(listener);

  @override
  Future<void> onDoubleTapCenter() async {
    doubleTapCount++;
    playerStatus = playerStatus.isPlaying
        ? PlayerStatus.paused
        : PlayerStatus.playing;
    for (final listener in List<ValueChanged<PlayerStatus>>.of(
      _statusListeners,
    )) {
      listener(playerStatus);
    }
  }

  @override
  void onForward(Duration duration) => forwardCount++;

  @override
  void onBackward(Duration duration) => backwardCount++;

  @override
  Future<void> setVolume(double volume, {bool showIndicator = true}) async {
    volumeCount++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// [PlayerFocus] 只做 null 判断；用最小假 Player 提供非空入口。
class _FakePlayer implements Player {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ProbeFocusHost extends StatefulWidget {
  const _ProbeFocusHost({required this.controller, this.withRemote = false});

  final PlPlayerController controller;
  final bool withRemote;

  @override
  State<_ProbeFocusHost> createState() => _ProbeFocusHostState();
}

class _ProbeFocusHostState extends State<_ProbeFocusHost> {
  final GlobalKey<TvPlayerControlsState> controlsKey =
      GlobalKey<TvPlayerControlsState>();
  final FocusNode playerFocus = FocusNode(debugLabel: 'probePlayerFocus');

  @override
  void dispose() {
    playerFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget content = PlayerFocus(
      plPlayerController: widget.controller,
      onSendDanmaku: () {},
      onMenu: () => controlsKey.currentState?.toggleAndFocus(),
      onActivity: () => controlsKey.currentState?.show(),
      focusNode: playerFocus,
      child: SizedBox(
        width: 1280,
        height: 720,
        child: TvPlayerControls(
          key: controlsKey,
          controller: widget.controller,
        ),
      ),
    );
    if (widget.withRemote) {
      content = TvRemoteTestHost(child: content, onBack: () {});
    }
    return MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(body: content),
    );
  }
}

Future<_ProbeFocusHostState> _pumpProbeFocusHost(
  WidgetTester tester,
  _PlayerControllerProbe probe, {
  bool withRemote = false,
}) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _ProbeFocusHost(controller: probe, withRemote: withRemote),
  );
  await tester.pump();
  final host = tester.state<_ProbeFocusHostState>(
    find.byType(_ProbeFocusHost),
  );
  expect(host.playerFocus.hasPrimaryFocus, isTrue);
  return host;
}

class _FocusHost extends StatefulWidget {
  const _FocusHost({
    required this.controller,
    required this.probes,
    required this.status,
    this.onQuality,
  });

  final PlPlayerController controller;
  final _Probes probes;
  final ValueListenable<PlayerStatus> status;
  final VoidCallback? onQuality;

  @override
  State<_FocusHost> createState() => _FocusHostState();
}

/// 用真实 [PlayerFocus] 包住覆盖层，复现「播放器节点持有焦点 -> 全屏暂停
/// 自动进入 -> 弹层/面板返回」的生产焦点链路。状态源可控，不触碰媒体硬件。
class _FocusHostState extends State<_FocusHost> {
  final GlobalKey<TvPlayerControlsState> controlsKey =
      GlobalKey<TvPlayerControlsState>();
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final FocusNode playerFocus = FocusNode(debugLabel: 'realPlayerFocus');
  final FocusNode outsideFocus = FocusNode(debugLabel: 'outsidePlayerFocus');
  int panelPushes = 0;

  @override
  void dispose() {
    playerFocus.dispose();
    outsideFocus.dispose();
    super.dispose();
  }

  void focusPlayer() => playerFocus.requestFocus();

  void focusOutside() => outsideFocus.requestFocus();

  /// 模拟弹幕设置/选集：推一个持有焦点的真实模态路由。
  void pushPanel() {
    panelPushes++;
    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (context) => const Scaffold(
          body: Center(
            child: Focus(autofocus: true, child: Text('测试弹层')),
          ),
        ),
      ),
    );
  }

  void popPanel() => navigatorKey.currentState?.pop();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
        body: Stack(
          children: [
            PlayerFocus(
              plPlayerController: widget.controller,
              onSendDanmaku: () {},
              onMenu: () => controlsKey.currentState?.toggleAndFocus(),
              onActivity: () => controlsKey.currentState?.show(),
              focusNode: playerFocus,
              child: SizedBox(
                width: 1280,
                height: 720,
                child: TvPlayerControls(
                  key: controlsKey,
                  controller: widget.controller,
                  onEpisodes: pushPanel,
                  onQuality: widget.onQuality,
                  onDanmakuSettings: pushPanel,
                  debugOnBackward: widget.probes.onBackward,
                  debugOnForward: widget.probes.onForward,
                  debugOnTogglePlay: widget.probes.onTogglePlay,
                  debugOnToggleFullScreen: widget.probes.onToggleFullScreen,
                  debugStatusListenable: widget.status,
                ),
              ),
            ),
            // 页面右侧/其它控件的焦点替身：不属于播放器局部，自动进入不能抢。
            Positioned(
              left: 0,
              top: 0,
              child: Focus(
                focusNode: outsideFocus,
                child: const SizedBox(width: 1, height: 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<_FocusHostState> _pumpFocusHost(
  WidgetTester tester,
  PlPlayerController controller,
  _Probes probes, {
  required ValueNotifier<PlayerStatus> status,
  VoidCallback? onQuality,
}) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _FocusHost(
      controller: controller,
      probes: probes,
      status: status,
      onQuality: onQuality,
    ),
  );
  await tester.pump();
  final host = tester.state<_FocusHostState>(find.byType(_FocusHost));
  expect(host.playerFocus.hasPrimaryFocus, isTrue);
  return host;
}

Future<_HostState> _pumpHost(
  WidgetTester tester,
  PlPlayerController controller,
  _Probes probes, {
  VoidCallback? onEpisodes,
  VoidCallback? onQuality,
  VoidCallback? onDanmakuSettings,
  Size size = const Size(1280, 720),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _Host(
      controller: controller,
      probes: probes,
      onEpisodes: onEpisodes,
      onQuality: onQuality,
      onDanmakuSettings: onDanmakuSettings,
      size: size,
    ),
  );
  await tester.pump();
  final host = tester.state<_HostState>(find.byType(_Host));
  expect(host.playerFocus.hasPrimaryFocus, isTrue);
  return host;
}

Future<void> _openWithMenu(WidgetTester tester, _HostState host) async {
  host.focusPlayer();
  await tester.pump();
  await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
  await tester.pump();
  expect(_isHidden(tester), isFalse);
  expect(_focusIn(tester, 'tv-controls-center'), isTrue);
}

Future<void> _openWithMenuNode(
  WidgetTester tester,
  FocusNode playerFocus,
) async {
  playerFocus.requestFocus();
  await tester.pump();
  await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
  await tester.pump();
  expect(_isHidden(tester), isFalse);
  expect(_focusIn(tester, 'tv-controls-center'), isTrue);
}

bool _isHidden(WidgetTester tester) {
  final root = tester.widget<IgnorePointer>(
    find.byKey(const ValueKey('tv-player-controls-root')),
  );
  return root.ignoring;
}

bool _focusIn(WidgetTester tester, String key) {
  final root = tester.element(find.byKey(ValueKey(key)));
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  if (context == root) return true;
  var inside = false;
  context.visitAncestorElements((element) {
    if (element == root) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}
