import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/widgets/tv/tv_remote_test_host.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/view.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/pages/video/widgets/tv_player_controls.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' as flutter show PopScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show Player;

const _enter = LogicalKeyboardKey.enter;
const _menu = LogicalKeyboardKey.contextMenu;
const _left = LogicalKeyboardKey.arrowLeft;
const _right = LogicalKeyboardKey.arrowRight;
const _up = LogicalKeyboardKey.arrowUp;
const _down = LogicalKeyboardKey.arrowDown;
const _back = LogicalKeyboardKey.escape;
const _seekStep = Duration(seconds: 10);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late PlPlayerController realController;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('tv_player_controls_test_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    Get.testMode = true;
    realController = PlPlayerController.getInstance();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  testWidgets('菜单打开中心，弹幕设置与其他功能共用底栏', (tester) async {
    final player = _PlayerControllerProbe();
    final host = await _pumpHost(tester, player);
    expect(_isHidden(tester), isTrue);
    final bottom = _control('bottom-hud');
    for (final id in ['episodes', 'quality', 'danmaku']) {
      expect(
        find.descendant(of: bottom, matching: _control(id)),
        findsOneWidget,
      );
    }
    expect(_control('danmaku'), findsOneWidget);
    expect(
      tester.getTopLeft(bottom).dy,
      greaterThan(tester.getBottomLeft(_control('center')).dy),
    );
    _expectNoSeekButtons();

    await _open(tester);
    expect(host.playerFocus.hasPrimaryFocus, isFalse);
    await _key(tester, _up);
    _expectFocus(tester, 'center');
    await _key(tester, _down);
    _expectFocus(tester, 'episodes');
    await _key(tester, _right);
    _expectFocus(tester, 'quality');
    await _key(tester, _down);
    _expectFocus(tester, 'quality');
    await _key(tester, _up);
    _expectFocus(tester, 'center');
    await _key(tester, _down);
    _expectFocus(tester, 'quality');
    expect(player.forward, isEmpty);
    expect(player.backward, isEmpty);
    expect(player.volumeCount, 0);
    await _unmount(tester);
  });

  testWidgets('中心方向键实际调进度，左右独立节流', (tester) async {
    final player = _PlayerControllerProbe();
    await _pumpHost(tester, player);
    await _open(tester);
    await _key(tester, _left);
    await _key(tester, _left);
    await _key(tester, _right);
    expect(player.backward, [_seekStep]);
    expect(player.forward, [_seekStep]);

    await tester.pump(const Duration(milliseconds: 250));
    await _key(tester, _left);
    expect(player.backward, [_seekStep, _seekStep]);
    _expectFocus(tester, 'center');
    await _unmount(tester);
  });

  testWidgets('直播中心方向键不调用进度', (tester) async {
    final player = _PlayerControllerProbe()..isLive = true;
    await _pumpHost(tester, player);
    await _open(tester);
    await _key(tester, _left);
    await _key(tester, _right);
    expect(player.backward, isEmpty);
    expect(player.forward, isEmpty);
    _expectFocus(tester, 'center');
    await _unmount(tester);
  });

  testWidgets('选集和弹幕弹层关闭后回焦，清晰度无弹层也回焦', (tester) async {
    final player = _PlayerControllerProbe();
    var qualityChanges = 0;
    final host = await _pumpHost(
      tester,
      player,
      withPanels: true,
      onQuality: () => qualityChanges++,
    );
    for (final (right, control, label) in [
      (2, 'danmaku', '测试弹幕弹层'),
      (0, 'episodes', '测试选集弹层'),
    ]) {
      await _open(tester);
      await _key(tester, _down);
      for (var i = 0; i < right; i++) {
        await _key(tester, _right);
      }
      _expectFocus(tester, control);
      await _key(tester, _enter);
      expect(_isHidden(tester), isTrue);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(label), findsOneWidget);
      expect(host.playerFocus.hasPrimaryFocus, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(host.playerFocus.hasPrimaryFocus, isTrue);
    }

    await _open(tester);
    await _key(tester, _down);
    await _key(tester, _right);
    _expectFocus(tester, 'quality');
    await _key(tester, LogicalKeyboardKey.select);
    expect(qualityChanges, 1);
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);
    await _unmount(tester);
  });

  for (final fullScreen in [false, true]) {
    testWidgets('全屏按钮已移除且底栏焦点只在三个功能之间移动（全屏=$fullScreen）', (tester) async {
      final player = _PlayerControllerProbe(initialStatus: PlayerStatus.playing)
        ..isFullScreen.value = fullScreen;
      await _pumpHost(tester, player);
      await _open(tester);
      expect(_control('fullscreen'), findsNothing);
      expect(find.text('全屏'), findsNothing);
      expect(find.text('退出全屏'), findsNothing);
      _expectNoSeekButtons();
      await _key(tester, _down);
      _expectFocus(tester, 'episodes');
      await _key(tester, _left);
      _expectFocus(tester, 'danmaku');
      await _key(tester, _right);
      _expectFocus(tester, 'episodes');
      await _key(tester, _right);
      _expectFocus(tester, 'quality');
      await _unmount(tester);
    });
  }

  testWidgets('窗口菜单和 Back 收起覆盖层，四秒自动隐藏', (tester) async {
    final player = _PlayerControllerProbe();
    final host = await _pumpHost(tester, player);
    for (final key in [_menu, _back]) {
      await _open(tester);
      await _key(tester, key);
      expect(_isHidden(tester), isTrue);
      expect(host.playerFocus.hasPrimaryFocus, isTrue);
    }

    await _open(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(_isHidden(tester), isFalse);
    await tester.pump(const Duration(seconds: 1, milliseconds: 100));
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);
    await _unmount(tester);
  });

  for (final (description, systemBack, locked) in [
    ('覆盖层实体 Back', false, false),
    ('控件锁开启时的实体 Back', false, true),
    ('系统 Back', true, false),
    ('控件锁开启时的系统 Back', true, true),
  ]) {
    testWidgets('$description 一次退出全屏并留在视频路由', (tester) async {
      realController
        ..playerStatus = locked ? PlayerStatus.playing : PlayerStatus.paused
        ..dataStatus.value = DataStatus.loaded
        ..isFullScreen.value = true
        ..controlsLock.value = locked
        ..showControls.value = locked;
      final host = await _pumpHost(
        tester,
        realController,
        expectStartOnCenter: !locked,
      );
      expect(host.navigator.canPop(), isTrue);
      if (!locked) _expectResumeTriangle(tester);
      if (systemBack) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      } else {
        await _key(tester, _back);
        await tester.pumpAndSettle();
      }
      expect(realController.isFullScreen.value, isFalse);
      expect(realController.playerStatus, PlayerStatus.paused);
      expect(realController.isExitingFullScreenOnBack, isFalse);
      expect(realController.controlsLock.value, isFalse);
      expect(realController.showControls.value, isFalse);
      expect(find.byKey(_videoPageKey), findsOneWidget);
      expect(host.navigator.canPop(), isTrue);
      expect(host.playerFocus.hasPrimaryFocus, isTrue);
      expect(_isHidden(tester), isTrue);
      expect(_control('fullscreen'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(_videoPageKey), findsNothing);
      expect(host.navigator.canPop(), isFalse);
      await _unmount(tester);
    });
  }

  testWidgets('全屏暂停显示居中三角，继续播放后恢复隐藏计时', (tester) async {
    final player = _PlayerControllerProbe(initialStatus: PlayerStatus.playing)
      ..isFullScreen.value = true;
    final host = await _pumpHost(tester, player);
    expect(_isHidden(tester), isTrue);

    player.emitStatus(PlayerStatus.paused);
    await tester.pump();
    _expectFocus(tester, 'center');
    expect(_isHidden(tester), isFalse);
    _expectResumeTriangle(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(_isHidden(tester), isFalse);

    await _key(tester, _enter);
    expect(player.doubleTapCount, 1);
    expect(_centerIcon(Icons.pause_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 4, milliseconds: 100));
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);
    await _unmount(tester);
  });

  testWidgets('首帧已暂停的视频也能用中心三角恢复播放', (tester) async {
    final player = _PlayerControllerProbe()..isFullScreen.value = true;
    await _pumpHost(tester, player, expectStartOnCenter: true);
    _expectResumeTriangle(tester);
    await tester.tap(_control('center'));
    await tester.pump();
    expect(player.playerStatus, PlayerStatus.playing);
    expect(player.doubleTapCount, 1);
    await _unmount(tester);
  });

  testWidgets('未加载的视频暂停时不自动呼出控制层', (tester) async {
    final player = _PlayerControllerProbe()
      ..dataStatus.value = DataStatus.loading
      ..isFullScreen.value = true;
    await _pumpHost(tester, player);
    expect(_isHidden(tester), isTrue);
    player.dataStatus.value = DataStatus.loaded;
    await tester.pumpAndSettle();
    _expectFocus(tester, 'center');
    _expectResumeTriangle(tester);
    await _unmount(tester);
  });

  testWidgets('窗口播放、外部焦点及控件锁下的暂停均不抢焦点', (tester) async {
    final player = _PlayerControllerProbe();
    final host = await _pumpHost(tester, player);
    player.emitStatus(PlayerStatus.playing);
    player.emitStatus(PlayerStatus.paused);
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);

    player.isFullScreen.value = true;
    host.outsideFocus.requestFocus();
    await tester.pump();
    player.emitStatus(PlayerStatus.playing);
    player.emitStatus(PlayerStatus.paused);
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.outsideFocus.hasPrimaryFocus, isTrue);

    host.playerFocus.requestFocus();
    player.controlsLock.value = true;
    await tester.pump();
    player.emitStatus(PlayerStatus.playing);
    player.emitStatus(PlayerStatus.paused);
    await tester.pump();
    expect(_isHidden(tester), isTrue);
    expect(host.playerFocus.hasPrimaryFocus, isTrue);
    await _unmount(tester);
  });

  for (final virtual in [false, true]) {
    testWidgets('${virtual ? '虚拟' : '实体'} OK 暂停后上下键导航覆盖层', (tester) async {
      final player = _PlayerControllerProbe(initialStatus: PlayerStatus.playing)
        ..isFullScreen.value = true;
      await _pumpHost(tester, player, withRemote: virtual);
      Future<void> pressUp() async {
        if (virtual) {
          await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
          await tester.pump();
        } else {
          await _key(tester, _up);
        }
      }

      Future<void> pressDown() async {
        if (virtual) {
          await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
          await tester.pump();
        } else {
          await _key(tester, _down);
        }
      }

      if (virtual) {
        await tester.tap(find.text('OK'));
        await tester.pump();
      } else {
        await _key(tester, LogicalKeyboardKey.select);
      }
      expect(player.doubleTapCount, 1);
      expect(player.playerStatus, PlayerStatus.paused);
      _expectFocus(tester, 'center');
      await pressUp();
      _expectFocus(tester, 'center');
      await pressDown();
      _expectFocus(tester, 'episodes');
      await pressUp();
      _expectFocus(tester, 'center');
      expect(player.volumeCount, 0);
      expect(player.backward, isEmpty);
      expect(player.forward, isEmpty);
      await _unmount(tester);
    });
  }

  testWidgets('覆盖层按住 OK 只缩放，松手调用一次，空格同样有效', (tester) async {
    final player = _PlayerControllerProbe();
    await _pumpHost(tester, player);
    await _open(tester);
    final transform = find.descendant(
      of: _control('center'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Transform && !widget.transformHitTests,
      ),
    );
    double scale() => tester.widget<Transform>(transform).transform.storage[0];
    expect(scale(), 1.0);
    await tester.sendKeyDownEvent(_enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(scale(), lessThan(1.0));
    expect(player.doubleTapCount, 0);
    _expectFocus(tester, 'center');
    await tester.sendKeyUpEvent(_enter);
    await tester.pump();
    expect(player.doubleTapCount, 1);
    await tester.pumpAndSettle();
    expect(scale(), closeTo(1.0, 0.001));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(player.doubleTapCount, 1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(player.doubleTapCount, 2);
    _expectFocus(tester, 'center');
    await _unmount(tester);
  });

  testWidgets('320 窄视窗三个底栏按钮可见且焦点按顺序环绕', (tester) async {
    const size = Size(320, 180);
    final player = _PlayerControllerProbe();
    await _pumpHost(tester, player, size: size);
    await _open(tester);
    await _key(tester, _down);
    for (final id in [
      'episodes',
      'quality',
      'danmaku',
      'episodes',
    ]) {
      _expectFocus(tester, id);
      final rect = tester.getRect(_control(id));
      final screen = Offset.zero & size;
      expect(screen.contains(rect.topLeft), isTrue, reason: id);
      expect(
        screen.contains(rect.bottomRight - const Offset(.01, .01)),
        isTrue,
      );
      await _key(tester, _right);
    }
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  for (final preloaded in [false, true]) {
    testWidgets('OK 起播、Back 退出、OK 重新全屏（已预初始化=$preloaded）', (tester) async {
      final player = _PlayerControllerProbe(hasNativePlayer: false)
        ..emitPlayingOnPlay = false;
      final video = _VideoControllerProbe(player);
      final source = Completer<void>();
      video.onQuery = () async {
        await source.future;
        video.setUrls();
        if (preloaded) video.makePlayerReady();
      };
      var attachments = 0;
      final playback = _bindPlayback(video, onAttach: () => attachments++);
      final initialization = playback.initialize();
      final host = await _pumpHost(tester, player, playback: playback);
      await _key(tester, _enter);
      await tester.sendKeyDownEvent(_enter);
      await tester.pump();
      expect(video.queryFlags, [false]);
      expect(video.autoPlay, isFalse);
      expect(attachments, 0);
      expect(player.doubleTapCount, 0);

      source.complete();
      await tester.pump();
      await initialization;
      expect(video.queryFlags, [false]);
      expect(attachments, 1);
      expect(video.autoPlay, isTrue);
      expect(video.initFlags, preloaded ? isEmpty : [(true, false)]);
      expect(player.playCount, 1);
      expect(player.fullscreenRequests, isEmpty);
      expect(player.isFullScreen.value, isFalse);
      expect(player.doubleTapCount, 0);
      expect(host.playerFocus.hasPrimaryFocus, isTrue);

      player.emitStatus(PlayerStatus.playing);
      await tester.pump();
      expect(player.fullscreenRequests, [true]);
      expect(player.isFullScreen.value, isTrue);
      await tester.sendKeyRepeatEvent(_enter);
      await tester.sendKeyUpEvent(_enter);
      await tester.pump();
      expect(player.doubleTapCount, 0);
      await _key(tester, _enter);
      expect(player.doubleTapCount, 1);
      expect(player.playerStatus, PlayerStatus.paused);
      _expectFocus(tester, 'center');
      _expectResumeTriangle(tester);

      await _key(tester, _back);
      expect(player.isFullScreen.value, isFalse);
      expect(find.byKey(_videoPageKey), findsOneWidget);
      expect(host.playerFocus.hasPrimaryFocus, isTrue);
      await _key(tester, _enter);
      expect(player.playerStatus, PlayerStatus.playing);
      expect(player.fullscreenRequests, [true, false, true]);
      expect(player.isFullScreen.value, isTrue);
      expect(player.playCount, 1);
      expect(video.queryFlags, [false]);
      await _key(tester, _back);
      expect(player.isFullScreen.value, isFalse);
      expect(player.playerStatus, PlayerStatus.paused);
      expect(host.playerFocus.hasPrimaryFocus, isTrue);
      expect(find.byKey(_videoPageKey), findsOneWidget);
      await _unmount(tester);
    });
  }

  testWidgets('初次取源完成前离开页面，旧启播请求不会创建播放器', (tester) async {
    final player = _PlayerControllerProbe(hasNativePlayer: false);
    final video = _VideoControllerProbe(player);
    final source = Completer<void>();
    video.onQuery = () async {
      await source.future;
      video.setUrls();
    };
    var active = true;
    var attachments = 0;
    final playback = _bindPlayback(
      video,
      isActive: () => active,
      onAttach: () => attachments++,
    );
    final initialization = playback.initialize();
    await _pumpHost(tester, player, playback: playback, withRemote: true);
    await tester.tap(find.text('OK'));
    active = false;
    await _unmount(tester);
    source.complete();
    await tester.pump();
    await initialization;
    expect(video.initFlags, isEmpty);
    expect(video.autoPlay, isFalse);
    expect(attachments, 0);
  });

  testWidgets('取源失败后，下一次 Enter 重试并无需再按一次', (tester) async {
    final player = _PlayerControllerProbe(hasNativePlayer: false);
    final video = _VideoControllerProbe(player);
    final source = Completer<void>();
    video.onQuery = () => source.future;
    final playback = _bindPlayback(video);
    final initialization = playback.initialize();
    await _pumpHost(tester, player, playback: playback);
    await _key(tester, _enter);
    source.complete();
    await tester.pump();
    await initialization;
    expect(video.autoPlay, isFalse);
    expect(video.initFlags, isEmpty);

    video.onQuery = () async => video.setUrls();
    await _key(tester, _enter);
    expect(video.queryFlags, [false, false]);
    expect(video.initFlags, [(true, false)]);
    expect(video.autoPlay, isTrue);
    expect(player.fullscreenRequests, [true]);
    await _unmount(tester);
  });

  for (final direct in [false, true]) {
    testWidgets('自动播放和长按直达共用起播全屏（长按=$direct）', (tester) async {
      final player = _PlayerControllerProbe(hasNativePlayer: false);
      final video = _VideoControllerProbe(player)..autoPlay = !direct;
      final source = Completer<void>();
      late final int requestsForStaleCid;
      video.onQuery = () async {
        await source.future;
        video.setUrls();
        video.makePlayerReady();
        player.cid = video.cid.value + 1;
        player.emitStatus(PlayerStatus.playing);
        requestsForStaleCid = player.fullscreenRequests.length;
        player.cid = video.cid.value;
        await player.play();
      };
      var attachments = 0;
      final playback = _bindPlayback(video, onAttach: () => attachments++);
      final initialization = playback.initialize(directPlayback: direct);
      await _pumpHost(tester, player, playback: playback);
      await _key(tester, _enter);
      expect(player.isFullScreen.value, isFalse);
      source.complete();
      await tester.pump();
      await initialization;
      expect(video.queryFlags, [false]);
      expect(video.initFlags, isEmpty);
      expect(attachments, 1);
      expect(player.playCount, 1);
      expect(player.doubleTapCount, 0);
      expect(player.playerStatus, PlayerStatus.playing);
      expect(requestsForStaleCid, 0, reason: '旧 CID 的播放事件必须忽略');
      expect(player.fullscreenRequests, [true]);
      await _unmount(tester);
    });
  }

  testWidgets('鼠标点击详情封面起播，预加载本身不进全屏', (tester) async {
    final player = _PlayerControllerProbe(hasNativePlayer: false);
    final video = _VideoControllerProbe(player);
    video.onQuery = () async {
      video.setUrls();
      video.makePlayerReady();
    };
    final playback = _bindPlayback(video);
    await playback.initialize();
    await _pumpHost(tester, player, playback: playback);
    expect(player.fullscreenRequests, isEmpty);
    await tester.tap(find.byKey(_coverKey));
    await tester.pump();
    expect(player.fullscreenRequests, [true]);
    expect(player.playCount, 1);
    await _unmount(tester);
  });
}

/// Controls use the production controller interface. The probe supplies media
/// events and records media requests without loading mpv or a network stream.
class _PlayerControllerProbe extends Fake implements PlPlayerController {
  _PlayerControllerProbe({
    PlayerStatus initialStatus = PlayerStatus.paused,
    bool hasNativePlayer = true,
  }) : playerStatus = initialStatus,
       videoPlayerController = hasNativePlayer ? _FakePlayer() : null;

  @override
  PlayerStatus playerStatus;
  @override
  final RxBool isFullScreen = false.obs;
  @override
  final RxBool controlsLock = false.obs;
  @override
  final Rx<DataStatus> dataStatus = Rx(DataStatus.loaded);
  @override
  bool isLive = false;
  @override
  bool get isDesktopPip => false;
  @override
  bool get processing => false;
  @override
  bool isExitingFullScreenOnBack = false;
  @override
  bool autoEnterFullScreen = false;
  @override
  int? cid;
  @override
  Player? videoPlayerController;

  final _listeners = <ValueChanged<PlayerStatus>>{};
  final backward = <Duration>[];
  final forward = <Duration>[];
  final fullscreenRequests = <bool>[];
  int doubleTapCount = 0;
  int volumeCount = 0;
  int playCount = 0;
  bool emitPlayingOnPlay = true;

  @override
  void addStatusLister(ValueChanged<PlayerStatus> listener) {
    _listeners.add(listener);
  }

  @override
  void removeStatusLister(ValueChanged<PlayerStatus> listener) {
    _listeners.remove(listener);
  }

  void emitStatus(PlayerStatus status) {
    playerStatus = status;
    for (final listener in _listeners.toList()) {
      listener(status);
    }
  }

  @override
  Future<void> play({bool repeat = false, bool hideControls = true}) async {
    playCount++;
    if (emitPlayingOnPlay) emitStatus(PlayerStatus.playing);
  }

  @override
  Future<void> onDoubleTapCenter() async {
    doubleTapCount++;
    emitStatus(
      playerStatus.isPlaying ? PlayerStatus.paused : PlayerStatus.playing,
    );
  }

  @override
  void onForward(Duration duration) => forward.add(duration);

  @override
  void onBackward(Duration duration) => backward.add(duration);

  @override
  Future<void> setVolume(double volume, {bool showIndicator = true}) async {
    volumeCount++;
  }

  @override
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    fullscreenRequests.add(status);
    isFullScreen.value = status;
  }

  @override
  bool exitFullScreenOnBack() {
    if (!isFullScreen.value) return false;
    isExitingFullScreenOnBack = true;
    emitStatus(PlayerStatus.paused);
    unawaited(triggerFullScreen(status: false));
    isExitingFullScreenOnBack = false;
    return true;
  }
}

class _FakePlayer extends Fake implements Player {}

class _VideoControllerProbe extends Fake implements VideoDetailController {
  _VideoControllerProbe(this.plPlayerController);

  @override
  final _PlayerControllerProbe plPlayerController;
  @override
  final RxInt cid = 123.obs;
  @override
  final RxBool videoState = false.obs;
  @override
  bool get isFileSource => false;
  @override
  bool isQuerying = false;
  @override
  bool autoPlay = false;
  @override
  String? videoUrl;
  @override
  String? audioUrl;

  final queryFlags = <bool>[];
  final initFlags = <(bool?, bool)>[];
  Future<void> Function()? onQuery;

  void setUrls() {
    videoUrl = 'video';
    audioUrl = '';
  }

  void makePlayerReady() {
    plPlayerController
      ..cid = cid.value
      ..videoPlayerController = _FakePlayer();
    videoState.value = true;
  }

  @override
  Future<void> queryVideoUrl({
    bool fromReset = false,
    bool autoFullScreenFlag = false,
  }) async {
    queryFlags.add(autoFullScreenFlag);
    isQuerying = true;
    try {
      await onQuery?.call();
    } finally {
      isQuerying = false;
    }
  }

  @override
  Future<void> playerInit({
    bool? autoplay,
    bool autoFullScreenFlag = false,
  }) async {
    initFlags.add((autoplay, autoFullScreenFlag));
    makePlayerReady();
    if (autoplay ?? autoPlay) await plPlayerController.play();
  }
}

VideoPlaybackStart _bindPlayback(
  _VideoControllerProbe video, {
  bool Function()? isActive,
  VoidCallback? onAttach,
}) {
  late final VideoPlaybackStart playback;
  playback = VideoPlaybackStart(
    video,
    isActive: isActive ?? () => true,
    attachPlayer: () {
      video.plPlayerController.addStatusLister(playback.onPlayerStatus);
      onAttach?.call();
    },
  );
  addTearDown(
    () => video.plPlayerController.removeStatusLister(playback.onPlayerStatus),
  );
  return playback;
}

const _coverKey = ValueKey('tested-player-cover');
const _videoPageKey = ValueKey('tested-video-page');

class _PlayerHost extends StatefulWidget {
  const _PlayerHost({
    required this.controller,
    this.playback,
    this.withRemote = false,
    this.withPanels = false,
    this.onQuality,
  });

  final PlPlayerController controller;
  final VideoPlaybackStart? playback;
  final bool withRemote;
  final bool withPanels;
  final VoidCallback? onQuality;

  @override
  State<_PlayerHost> createState() => _PlayerHostState();
}

class _PlayerHostState extends State<_PlayerHost> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _controlsKey = GlobalKey<TvPlayerControlsState>();
  final playerFocus = FocusNode(debugLabel: 'testPlayerFocus');
  final outsideFocus = FocusNode(debugLabel: 'outsidePlayerFocus');

  NavigatorState get navigator => _navigatorKey.currentState!;

  @override
  void dispose() {
    playerFocus.dispose();
    outsideFocus.dispose();
    super.dispose();
  }

  void openVideoPage() => navigator.push<void>(
    MaterialPageRoute<void>(builder: _buildVideoPage),
  );

  void _openPanel(String title) => navigator.push<void>(
    MaterialPageRoute<void>(
      builder: (_) =>
          Scaffold(body: Focus(autofocus: true, child: Text(title))),
    ),
  );

  Widget _buildVideoPage(BuildContext context) {
    final player = widget.controller;
    Widget content = Stack(
      fit: StackFit.expand,
      children: [
        PlayerFocus(
          plPlayerController: player,
          onSendDanmaku: () => fail('TV OK must not open the danmaku editor'),
          canPlay: widget.playback?.canToggle,
          onMenu: () => _controlsKey.currentState?.toggleAndFocus(),
          onActivity: () => _controlsKey.currentState?.show(),
          focusNode: playerFocus,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (widget.playback case final playback?)
                Center(
                  child: GestureDetector(
                    key: _coverKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => unawaited(playback.start()),
                    child: const SizedBox(width: 112, height: 112),
                  ),
                ),
              TvPlayerControls(
                key: _controlsKey,
                controller: player,
                onEpisodes: widget.withPanels
                    ? () => _openPanel('测试选集弹层')
                    : null,
                onQuality: widget.onQuality,
                onDanmakuSettings: widget.withPanels
                    ? () => _openPanel('测试弹幕弹层')
                    : null,
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          child: Focus(
            focusNode: outsideFocus,
            child: const SizedBox(width: 1, height: 1),
          ),
        ),
      ],
    );
    if (widget.withRemote) {
      content = TvRemoteTestHost(child: content, onBack: navigator.maybePop);
    }
    return Scaffold(
      key: _videoPageKey,
      body: Obx(
        () => flutter.PopScope<Object?>(
          canPop: !player.isFullScreen.value,
          onPopInvokedWithResult: player.onPopInvokedWithResult,
          child: content,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigatorKey,
    theme: ThemeData(splashFactory: NoSplash.splashFactory),
    home: const Scaffold(),
  );
}

Future<_PlayerHostState> _pumpHost(
  WidgetTester tester,
  PlPlayerController player, {
  Size size = const Size(1280, 720),
  VideoPlaybackStart? playback,
  bool withRemote = false,
  bool withPanels = false,
  bool expectStartOnCenter = false,
  VoidCallback? onQuality,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _PlayerHost(
      controller: player,
      playback: playback,
      withRemote: withRemote,
      withPanels: withPanels,
      onQuality: onQuality,
    ),
  );
  final host = tester.state<_PlayerHostState>(find.byType(_PlayerHost));
  host.openVideoPage();
  await tester.pumpAndSettle();
  if (expectStartOnCenter) {
    _expectFocus(tester, 'center');
  } else {
    expect(host.playerFocus.hasPrimaryFocus, isTrue);
  }
  return host;
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
}

Future<void> _open(WidgetTester tester) async {
  await _key(tester, _menu);
  expect(_isHidden(tester), isFalse);
  _expectFocus(tester, 'center');
}

Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

bool _isHidden(WidgetTester tester) => tester
    .widget<IgnorePointer>(
      find.byKey(const ValueKey('tv-player-controls-root')),
    )
    .ignoring;

Finder _control(String id) => find.byKey(ValueKey('tv-controls-$id'));

Finder _centerIcon(IconData icon) => find.descendant(
  of: _control('center'),
  matching: find.byIcon(icon),
);

void _expectResumeTriangle(WidgetTester tester) {
  final triangle = _centerIcon(Icons.play_arrow_rounded);
  expect(triangle, findsOneWidget);
  expect(
    find.descendant(of: _control('center'), matching: find.byType(Text)),
    findsNothing,
  );
  expect(
    tester.getCenter(triangle),
    tester.getCenter(find.byKey(const ValueKey('tv-player-controls-root'))),
  );
  expect(tester.widget<Icon>(triangle).size, greaterThanOrEqualTo(40));
}

void _expectNoSeekButtons() {
  expect(_control('backward'), findsNothing);
  expect(_control('forward'), findsNothing);
}

void _expectFocus(WidgetTester tester, String id) {
  final root = tester.element(_control(id));
  var inside = false;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
    if (element != root) return true;
    inside = true;
    return false;
  });
  expect(inside, isTrue, reason: 'expected focus in $id');
}
