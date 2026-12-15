import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/bottom_control.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart'
    show Player, PlayerState, PlayerStream, Subtitle;
import 'package:media_kit_video/media_kit_video.dart';

const _tvOverlayKey = ValueKey('tv-overlay');
const _legacyBottomKey = ValueKey('legacy-bottom-marker');
const _headerKeyText = 'header-marker';

/// 原版 PiliPlus 播控在 TV 首帧/全屏切换帧不得挂载或渲染。
///
/// 直接挂载真实 [PLVideoPlayer]，用只会回放媒体状态的探针代替 mpv；
/// 覆盖 TV overlay 激活时的首帧（showControls 已为 true）、控制条显隐以及
/// 进入/退出全屏，并确认 HeaderControl 仍以 Offstage 挂载、Flora TV
/// 控制层仍在；另确认非 TV 路径仍保留原版底栏/进度条/全屏按钮。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TV 首帧与全屏切换帧不挂载原版底栏/进度条/全屏控件，HeaderControl 保留挂载', (
    tester,
  ) async {
    final player = _PlayerProbe(showControls: true, isFullScreen: true);
    final headerKey = GlobalKey<TimeBatteryMixin>();
    await _pump(
      tester,
      player,
      headerKey: headerKey,
      withTvOverlay: true,
      withLegacyBottom: false,
    );

    _expectNoLegacyPlayerChrome(tester);
    expect(find.byKey(_tvOverlayKey), findsOneWidget);
    expect(find.text(_headerKeyText, skipOffstage: false), findsOneWidget);
    expect(_headerOffstage(tester), isTrue);
    expect(player.adaptiveReads, 0, reason: 'TV 接管时不挂载原版点击弹幕交互');

    // 控制条显隐切换不把原版底栏/进度条带回来，也不卸载 HeaderControl。
    player.showControls.value = false;
    await tester.pump();
    _expectNoLegacyPlayerChrome(tester);
    player.showControls.value = true;
    await tester.pump(const Duration(milliseconds: 200));
    _expectNoLegacyPlayerChrome(tester);
    expect(find.text(_headerKeyText, skipOffstage: false), findsOneWidget);
    expect(_headerOffstage(tester), isTrue);
    expect(player.showControls.value, isTrue);

    // 进入/退出全屏各帧同样不出现原版播控。
    player.isFullScreen.value = false;
    await tester.pump();
    _expectNoLegacyPlayerChrome(tester);
    player.isFullScreen.value = true;
    await tester.pump();
    _expectNoLegacyPlayerChrome(tester);
    expect(find.byKey(_tvOverlayKey), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TV 接管时共用 Loading 仍显示，不被原版播控移除连带删掉', (tester) async {
    final player = _PlayerProbe(showControls: true, isFullScreen: true);
    await _pump(
      tester,
      player,
      headerKey: GlobalKey<TimeBatteryMixin>(),
      withTvOverlay: true,
      withLegacyBottom: false,
    );
    player
      ..dataStatus.value = DataStatus.loading
      ..isBuffering.value = true;
    await tester.pump();
    expect(find.text('加载中...'), findsOneWidget);
    _expectNoLegacyPlayerChrome(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('上中下三个位置会移动真实弹幕画布，轨道高度保持一致', (tester) async {
    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('flora_danmaku_position_'),
    );
    appSupportDirPath = tempDir!.path;
    await tester.runAsync(GStorage.init);
    addTearDown(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final previousPosition = DanmakuOptions.tvDanmakuPosition;
    addTearDown(() => DanmakuOptions.setTvDanmakuPosition(previousPosition));
    DanmakuOptions.setTvDanmakuPosition(TvDanmakuPosition.top);
    const screenKey = ValueKey('tv-danmaku-screen');
    late DanmakuController<void> renderer;
    var controllerCount = 0;
    await _pump(
      tester,
      _PlayerProbe(isFullScreen: true),
      headerKey: GlobalKey<TimeBatteryMixin>(),
      withTvOverlay: true,
      withLegacyBottom: false,
      danmaku: DanmakuScreen<void>(
        key: screenKey,
        option: DanmakuOptions.get(notFullscreen: false),
        size: const Size(1280, 360),
        createdController: (value) {
          controllerCount++;
          renderer = value;
        },
      ),
    );

    final screen = find.byKey(screenKey);
    final top = tester.getTopLeft(screen).dy;
    final tracks = renderer.trackCount;
    expect(top, 4);
    expect(tester.getSize(screen), const Size(1280, 360));
    expect(tracks, greaterThan(0));

    DanmakuOptions.setTvDanmakuPosition(TvDanmakuPosition.middle);
    await tester.pump();
    final middle = tester.getTopLeft(screen).dy;
    DanmakuOptions.setTvDanmakuPosition(TvDanmakuPosition.bottom);
    await tester.pump();
    final bottom = tester.getBottomRight(screen).dy;
    expect(middle, greaterThan(top));
    expect(bottom, 704);
    expect(tester.getTopLeft(screen).dy, greaterThan(middle));
    expect(tester.getSize(screen).height, 360);
    expect(renderer.trackCount, tracks);
    expect(controllerCount, 1, reason: '移动位置无需重建弹幕画布');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('非 TV 路径仍渲染原版底栏标记、进度条与全屏锁/截图按钮', (tester) async {
    final player = _PlayerProbe(showControls: false, isFullScreen: true);
    await _pump(
      tester,
      player,
      headerKey: GlobalKey<TimeBatteryMixin>(),
      withTvOverlay: false,
      withLegacyBottom: true,
    );

    expect(find.byKey(_legacyBottomKey), findsOneWidget);
    expect(find.byType(ProgressBar), findsOneWidget);
    expect(find.text(_headerKeyText), findsOneWidget);
    expect(_headerOffstage(tester), isFalse);

    player.showControls.value = true;
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(_legacyBottomKey), findsOneWidget);
    expect(find.byType(ProgressBar, skipOffstage: false), findsOneWidget);
    expect(find.byTooltip('锁定'), findsOneWidget);
    expect(find.byTooltip('截图'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _pump(
  WidgetTester tester,
  _PlayerProbe player, {
  required GlobalKey<TimeBatteryMixin> headerKey,
  required bool withTvOverlay,
  required bool withLegacyBottom,
  Widget? danmaku,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Obx(
          () {
            // 生产页面的 Obx 监听 isFullScreen 后重建播放器子树；测试同样保留
            // PLVideoPlayer 的 State（不换 key），只让父级跟随全屏状态刷新。
            final _ = player.isFullScreen.value;
            return SizedBox(
              width: 1280,
              height: 720,
              child: PLVideoPlayer(
                maxWidth: 1280,
                maxHeight: 720,
                plPlayerController: player,
                videoDetailController: _VideoDetailProbe(),
                danmuWidget: danmaku,
                headerControl: SizedBox(
                  key: headerKey,
                  width: 40,
                  height: 40,
                  child: const Text(_headerKeyText),
                ),
                bottomControl: withLegacyBottom
                    ? const SizedBox(
                        key: _legacyBottomKey,
                        width: 100,
                        height: 40,
                        child: Text('legacy-bottom'),
                      )
                    : null,
                tvOverlay: withTvOverlay
                    ? const ColoredBox(
                        key: _tvOverlayKey,
                        color: Colors.transparent,
                      )
                    : null,
              ),
            );
          },
        ),
      ),
    ),
  );
}

void _expectNoLegacyPlayerChrome(WidgetTester tester) {
  expect(find.byType(BottomControl, skipOffstage: false), findsNothing);
  expect(find.byKey(_legacyBottomKey, skipOffstage: false), findsNothing);
  expect(find.byType(ProgressBar, skipOffstage: false), findsNothing);
  expect(find.byType(SegmentProgressBar, skipOffstage: false), findsNothing);
  expect(find.byTooltip('锁定', skipOffstage: false), findsNothing);
  expect(find.byTooltip('解锁', skipOffstage: false), findsNothing);
  expect(find.byTooltip('截图', skipOffstage: false), findsNothing);
  expect(find.byIcon(Icons.photo_camera, skipOffstage: false), findsNothing);
  expect(find.text('还原屏幕', skipOffstage: false), findsNothing);
}

bool _headerOffstage(WidgetTester tester) {
  final offstage = tester.widget<Offstage>(
    find
        .ancestor(
          of: find.text(_headerKeyText, skipOffstage: false),
          matching: find.byType(Offstage, skipOffstage: false),
        )
        .first,
  );
  return offstage.offstage;
}

class _VideoDetailProbe extends Fake implements VideoDetailController {
  @override
  final RxInt vttSubtitlesIndex = 0.obs;
  @override
  final RxList<Segment> segmentProgressList = <Segment>[].obs;
  @override
  final RxList<ViewPointSegment> viewPointList = <ViewPointSegment>[].obs;
  @override
  final RxBool showVP = true.obs;
  @override
  final RxBool showDmTrendChart = false.obs;
  @override
  final Rx<LoadingState<List<double>>?> dmTrend = Rx(null);
  @override
  final RxBool showSteinEdgeInfo = false.obs;
}

class _PlayerProbe extends Fake implements PlPlayerController {
  _PlayerProbe({bool showControls = false, bool isFullScreen = false}) {
    this.showControls.value = showControls;
    this.isFullScreen.value = isFullScreen;
  }

  final _videoController = _FakeVideoController();

  @override
  final RxBool showControls = false.obs;
  @override
  final RxBool isFullScreen = false.obs;
  @override
  final RxBool controlsLock = false.obs;
  @override
  final Rx<DataStatus> dataStatus = Rx(DataStatus.loaded);
  @override
  final RxBool isBuffering = false.obs;
  @override
  final RxInt buffered = 0.obs;
  @override
  final RxInt duration = 0.obs;
  @override
  final RxInt position = 0.obs;
  @override
  final RxInt seekPosition = 0.obs;
  @override
  final RxDouble volume = 1.0.obs;
  @override
  final RxBool volumeIndicator = false.obs;
  @override
  final RxBool longPressStatus = false.obs;
  @override
  final RxBool isSeeking = false.obs;
  @override
  final RxBool mountSeekBackwardButton = false.obs;
  @override
  final RxBool mountSeekForwardButton = false.obs;
  @override
  final Rx<VideoFitType> videoFit = Rx(VideoFitType.contain);
  @override
  final RxBool flipX = false.obs;
  @override
  final RxBool flipY = false.obs;
  @override
  final Rx<SubtitleViewConfiguration> subtitleConfig =
      const SubtitleViewConfiguration().obs;
  @override
  int? tmpSubtitlePaddingB;
  @override
  int subtitlePaddingB = 0;

  @override
  PlayerStatus get playerStatus => PlayerStatus.paused;
  @override
  VideoController? get videoController => _videoController;
  @override
  Player? get videoPlayerController => _videoController.player;
  @override
  bool isLive = false;
  @override
  bool get isDesktopPip => false;
  @override
  bool get isFileSource => false;
  @override
  bool get enableTapDm => true;
  final RxBool _enableShowDanmaku = true.obs;
  int adaptiveReads = 0;
  @override
  RxBool get enableShowDanmakuAdaptive {
    adaptiveReads++;
    return _enableShowDanmaku;
  }

  @override
  bool get enableDragSubtitle => false;
  @override
  bool get enableScrollVolume => false;
  @override
  bool get enableShrinkVideoSize => false;
  @override
  bool get enableAutoLongPressSpeed => true;
  @override
  double get longPressSpeed => 2.0;
  @override
  double get playbackSpeed => 1.0;
  @override
  double get lastPlaybackSpeed => 1.0;
  @override
  double? get hoverDx => null;
  @override
  double get maxVolume => 1.0;
  @override
  bool get showSeekPreview => false;
  @override
  bool get showFsLockBtn => true;
  @override
  bool get showFsScreenshotBtn => true;
  @override
  bool get removeSafeArea => false;
  @override
  bool get enableBlock => false;
  @override
  bool get showViewPoints => false;
  @override
  bool get showDmChart => false;
  @override
  bool get tempPlayerConf => false;
  @override
  BtmProgressBehavior get progressType => BtmProgressBehavior.alwaysShow;
  @override
  int get progress => position.value;
  @override
  Duration get fastForBackwardDuration => const Duration(seconds: 10);

  @override
  set controls(bool visible) => showControls.value = visible;

  @override
  void onUpdatePadding(EdgeInsets padding) {}
  @override
  Future<void> refreshPlayer() async {}
  @override
  Future<void> pause({bool notify = true, bool isInterrupt = false}) async {}
  @override
  Future<void> play({bool repeat = false, bool hideControls = true}) async {}
  @override
  void onSeekStart(int seekFrom) {}
  @override
  void onSeekEnd() {}
  @override
  void onForward(Duration duration) {}
  @override
  void onBackward(Duration duration) {}
  @override
  Future<void> onDoubleTapCenter() async {}
  @override
  Future<void> setVolume(double volume, {bool showIndicator = true}) async {}
  @override
  void hidePreviewIfNeeded() {}
  @override
  void updatePreviewIndex(int seconds) {}
  @override
  void onLockControl(bool val) {}
  @override
  Future<void> takeScreenshot() async {}
}

class _FakePlayer extends Fake implements Player {
  final PlayerState _state = PlayerState(width: 0, height: 0);
  final PlayerStream _stream = _FakeStream();

  @override
  PlayerState get state => _state;
  @override
  PlayerStream get stream => _stream;
}

class _FakeStream extends Fake implements PlayerStream {
  @override
  Stream<(int, int)> get size => const Stream<(int, int)>.empty();
  @override
  Stream<Subtitle> get subtitle => const Stream<Subtitle>.empty();
}

class _FakeVideoController extends PlatformVideoController {
  _FakeVideoController()
    : super(_FakePlayer(), const VideoControllerConfiguration());

  @override
  Future<void>? setSize({int? width, int? height}) => Future<void>.value();
}
