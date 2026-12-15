import 'dart:async' show StreamSubscription, unawaited;
import 'dart:io' show Platform;
import 'dart:math';

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart'
    show NoOverscrollIndicator;
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show tabBarView, platformAlwaysClampingPhysics, platformClampingPhysics;
import 'package:PiliPlus/common/widgets/simple_app_bar.dart';
import 'package:PiliPlus/common/widgets/sliver/video_header.dart';
import 'package:PiliPlus/common/widgets/svg/play_icon.dart';
import 'package:PiliPlus/models/common/episode_panel_type.dart';
import 'package:PiliPlus/models/common/pgc_episode_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_tag/data.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/danmaku/view.dart';
import 'package:PiliPlus/pages/episode_panel/view.dart';
import 'package:PiliPlus/pages/video/ai_conclusion/view.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/view.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/view.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/widgets/intro_detail.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/widgets/season.dart'
    as pgc;
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/view.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/page.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/season.dart'
    as ugc;
import 'package:PiliPlus/pages/video/member/controller.dart';
import 'package:PiliPlus/pages/video/member/view.dart';
import 'package:PiliPlus/pages/video/related/controller.dart';
import 'package:PiliPlus/pages/video/related/view.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/pages/video/reply/view.dart';
import 'package:PiliPlus/pages/video/view_point/view.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart';
import 'package:PiliPlus/pages/video/widgets/intro_layout.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/pages/video/widgets/tv_episode_strip.dart';
import 'package:PiliPlus/pages/video/widgets/tv_related_scroll.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_sidebar.dart';
import 'package:PiliPlus/pages/video/widgets/tv_player_controls.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/services/shutdown_timer_service.dart'
    show shutdownTimerService;
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/max_screen_size.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/reply_scheme_helper.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/foundation.dart' show kDebugMode, clampDouble;
import 'package:flutter/widgets.dart' as flutter show PopScope;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';

/// Coordinates the initial source load and an explicit play request for one
/// video detail page. The player controller can be shared with another page.
class VideoPlaybackStart {
  VideoPlaybackStart(
    this.video, {
    required this.isActive,
    required this.attachPlayer,
  });

  final VideoDetailController video;
  final bool Function() isActive;
  final VoidCallback attachPlayer;
  Future<void>? _sourceLoad;
  bool _starting = false;
  bool _enteringTvFullScreen = false;

  PlPlayerController get _player => video.plPlayerController;

  bool get _hasSource =>
      video.isFileSource || (video.videoUrl != null && video.audioUrl != null);

  bool get _hasReadyPlayer =>
      video.videoState.value &&
      _player.cid == video.cid.value &&
      _player.videoPlayerController != null;

  Future<void> initialize({bool directPlayback = false}) {
    if (PlatformUtils.isTv && directPlayback) video.autoPlay = true;
    if (video.autoPlay) attachPlayer();
    return _loadSource(autoFullScreenFlag: !PlatformUtils.isTv);
  }

  Future<void> _loadSource({bool autoFullScreenFlag = false}) =>
      _sourceLoad ??= video
          .queryVideoUrl(autoFullScreenFlag: autoFullScreenFlag)
          .whenComplete(() {
            _sourceLoad = null;
          });

  /// Each start or resume from the detail view enters fullscreen once the
  /// active media reports playback. Ignore late events during Back's pause.
  void onPlayerStatus(PlayerStatus status) {
    if (!PlatformUtils.isTv ||
        !status.isPlaying ||
        _enteringTvFullScreen ||
        !isActive() ||
        !video.autoPlay ||
        !_hasSource ||
        _player.cid != video.cid.value ||
        _player.dataStatus.value != DataStatus.loaded ||
        _player.videoPlayerController == null ||
        _player.isExitingFullScreenOnBack ||
        _player.isDesktopPip ||
        _player.isFullScreen.value) {
      return;
    }
    _enteringTvFullScreen = true;
    unawaited(_enterTvFullScreen());
  }

  Future<void> _enterTvFullScreen() async {
    try {
      await _player.triggerFullScreen(status: true);
    } finally {
      _enteringTvFullScreen = false;
    }
  }

  /// A preloaded source isn't a playing video. Let the first OK start it,
  /// and only let later presses toggle an already started player.
  bool canToggle() {
    if (_player.isExitingFullScreenOnBack) return false;
    if (!_starting &&
        _sourceLoad == null &&
        !video.isQuerying &&
        !_player.processing &&
        video.autoPlay &&
        _hasReadyPlayer) {
      return true;
    }
    unawaited(start());
    return false;
  }

  Future<void> start() async {
    if (_starting || !isActive() || _player.isExitingFullScreenOnBack) return;
    _starting = true;
    final cid = video.cid.value;
    try {
      final pendingLoad = _sourceLoad;
      if (pendingLoad != null) {
        await pendingLoad;
      } else if (!video.isQuerying && !_hasSource) {
        await _loadSource();
      }
      if (!isActive() ||
          cid != video.cid.value ||
          video.isQuerying ||
          _player.processing ||
          _player.isExitingFullScreenOnBack ||
          !_hasSource) {
        return;
      }

      if (video.autoPlay && _hasReadyPlayer) return;
      attachPlayer();
      video.autoPlay = true;
      if (_hasReadyPlayer) {
        if (!PlatformUtils.isTv && _player.autoEnterFullScreen) {
          unawaited(_player.triggerFullScreen());
        }
        await _player.play();
      } else {
        await video.playerInit(
          autoplay: true,
          autoFullScreenFlag: !PlatformUtils.isTv,
        );
      }
    } finally {
      _starting = false;
    }
  }
}

class VideoDetailPageV extends StatefulWidget {
  const VideoDetailPageV({super.key});

  @override
  State<VideoDetailPageV> createState() => _VideoDetailPageVState();
}

class _VideoDetailPageVState extends State<VideoDetailPageV>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  final heroTag = Get.arguments['heroTag'];

  late final VideoDetailController videoDetailController;
  late final VideoReplyController _videoReplyController;
  PlPlayerController? plPlayerController;
  late final _playbackStart = VideoPlaybackStart(
    videoDetailController,
    isActive: _isCurrentVideoPage,
    attachPlayer: _attachPlayer,
  );
  StreamSubscription<bool>? _tvFullScreenSub;

  bool _isCurrentVideoPage() =>
      mounted && isShowing && ModalRoute.isCurrentOf(context) == true;

  /// 电视端大号覆盖控制层：播放器按键时由 PlayerFocus 回调驱动显隐
  final GlobalKey<TvPlayerControlsState> tvControlsKey =
      GlobalKey<TvPlayerControlsState>();

  /// 电视端播放器焦点节点：进入页面后主动聚焦，遥控器方向键不会落到页面小控件上
  final FocusNode tvPlayerFocusNode = FocusNode(debugLabel: 'tvPlayerFocus');
  final GlobalKey _tvPlayerFocusKey = GlobalKey();

  final FocusNode _tvCommentFocus = FocusNode(debugLabel: 'tvVideoComments');
  bool _tvCommentsOpen = false;
  bool _tvDanmakuOpen = false;

  /// 触底续批：判定/帧后调度集中在 [TvRelatedScrollTrigger]，
  /// 生产与测试共用同一段逻辑。
  late final TvRelatedScrollTrigger _tvRelatedScrollTrigger =
      TvRelatedScrollTrigger(onLoadMore: _loadMoreTvRelated);

  // intro ctr
  late final CommonIntroController introController;
  late final UgcIntroController ugcIntroController;
  late final PgcIntroController pgcIntroController;
  late final LocalIntroController localIntroController;

  // dart format off
  CommonIntroController _initIntroCtr() {
    if (videoDetailController.isFileSource) {
      return localIntroController = Get.put(LocalIntroController(), tag: heroTag);
    } else if (videoDetailController.isUgc) {
      return ugcIntroController = Get.put(UgcIntroController(), tag: heroTag);
    } else {
      return pgcIntroController = Get.put(PgcIntroController(), tag: heroTag);
    }
  }
  // dart format on

  bool get autoExitFullscreen =>
      videoDetailController.plPlayerController.autoExitFullscreen;

  bool get autoPlayEnable =>
      videoDetailController.plPlayerController.autoPlayEnable;

  bool get enableVerticalExpand =>
      videoDetailController.plPlayerController.enableVerticalExpand;

  bool get pipNoDanmaku =>
      videoDetailController.plPlayerController.pipNoDanmaku;

  bool isShowing = true;

  bool get isFullScreen =>
      videoDetailController.plPlayerController.isFullScreen.value;

  bool get _shouldShowSeasonPanel {
    if (videoDetailController.isFileSource ||
        isPortrait ||
        !videoDetailController.plPlayerController.horizontalSeasonPanel) {
      return false;
    }
    if (videoDetailController.isUgc) {
      return ugcIntroController.videoDetail.value.hasSeasonOrParts;
    }
    return pgcIntroController.pgcItem.hasEpisodesOrSeasons;
  }

  final videoReplyPanelKey = GlobalKey();
  final videoRelatedKey = GlobalKey();
  final videoIntroKey = GlobalKey();

  @override
  void initState() {
    super.initState();

    videoDetailController = Get.put(VideoDetailController(), tag: heroTag);

    introController = _initIntroCtr();

    _setPlayCallBack();

    if (videoDetailController.removeSafeArea) {
      hideSystemBar();
    }

    if (videoDetailController.showReply) {
      _videoReplyController = Get.put(
        VideoReplyController(heroTag: heroTag),
        tag: heroTag,
      );
    }

    if (PlatformUtils.isTv) {
      _tvFullScreenSub = videoDetailController.plPlayerController.isFullScreen
          .listen(_restoreTvPlayerFocus);
    }
    videoSourceInit();

    addObserverMobile(this);

    if (PlatformUtils.isTv) {
      // 电视端：进页面后主动把焦点交给播放器，避免遥控器方向键落在页面里的小控件上
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        tvFocusPlayer();
        if (videoDetailController.args.containsKey(rootRpIdKey)) {
          _showTvComments();
        }
      });
    }
  }

  // 获取视频资源，初始化播放器
  void videoSourceInit() {
    unawaited(
      _playbackStart.initialize(
        directPlayback: videoDetailController.args['autoFullScreen'] == true,
      ),
    );
  }

  void positionListener(Duration position) {
    videoDetailController.playedTime = position;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isResume = state == .resumed;
    final ctr = videoDetailController.plPlayerController..visible = isResume;
    if (isResume) {
      if (!ctr.showDanmaku) {
        introController.startTimer();
        ctr.showDanmaku = true;
      }
    } else if (state == .paused) {
      introController.cancelTimer();
      ctr.showDanmaku = false;
    }
  }

  void _setPlayCallBack() {
    PlPlayerController.setPlayCallBack(
      playCallBack,
      playOwner: (tag: heroTag, type: introController.runtimeType),
    );
  }

  Future<void>? playCallBack() {
    if (!isShowing) {
      plPlayerController
        ?..addStatusLister(playerListener)
        ..addPositionListener(positionListener);
    }
    return plPlayerController?.play();
  }

  // 播放器状态监听
  Future<void> playerListener(PlayerStatus status) async {
    _playbackStart.onPlayerStatus(status);
    final isPlaying = status.isPlaying;
    try {
      if (videoDetailController.scrollCtr.hasClients) {
        if (isPlaying) {
          if (!videoDetailController.isExpanding &&
              videoDetailController.scrollCtr.offset != 0 &&
              !videoDetailController.animationController.isAnimating) {
            videoDetailController.isExpanding = true;
            videoDetailController.animationController.forward(
              from:
                  1 -
                  videoDetailController.scrollCtr.offset /
                      videoDetailController.videoHeight,
            );
          } else {
            videoDetailController.refreshPage();
          }
        } else {
          videoDetailController.refreshPage();
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('handle player status: $e');
    }

    if (status.isCompleted) {
      try {
        if (videoDetailController
                .steinEdgeInfo
                ?.edges
                ?.questions
                ?.firstOrNull
                ?.choices
                ?.isNotEmpty ==
            true) {
          videoDetailController.showSteinEdgeInfo.value = true;
          return;
        }
      } catch (_) {}

      bool exitFlag = true;

      /// 顺序播放 列表循环
      if (shutdownTimerService.isWaiting) {
        shutdownTimerService.handleWaiting();
      } else {
        switch (plPlayerController!.playRepeat) {
          case PlayRepeat.singleCycle:
            exitFlag = false;
            plPlayerController!.play(repeat: true);
          case PlayRepeat.listOrder:
          case PlayRepeat.listCycle:
          case PlayRepeat.autoPlayRelated:
            exitFlag = !introController.nextPlay();
          case PlayRepeat.pause:
        }
      }

      if (exitFlag) {
        if (autoExitFullscreen) {
          plPlayerController!.triggerFullScreen(status: false);
          if (plPlayerController!.controlsLock.value) {
            plPlayerController!.onLockControl(false);
          }
        } else {
          if (plPlayerController!.controlsLock.value &&
              (!Platform.isAndroid || !AndroidHelper.isPipMode)) {
            plPlayerController!.onLockControl(false);
          }
        }
      }
    }
  }

  // 继续播放或重新播放
  void continuePlay() {
    plPlayerController!.play();
  }

  void handlePlay() => unawaited(_playbackStart.start());

  void _attachPlayer() {
    plPlayerController = videoDetailController.plPlayerController
      ..addStatusLister(playerListener)
      ..addPositionListener(positionListener);
  }

  @override
  void dispose() {
    _tvFullScreenSub?.cancel();
    plPlayerController
      ?..removeStatusLister(playerListener)
      ..removePositionListener(positionListener);
    tvPlayerFocusNode.dispose();
    _tvCommentFocus.dispose();

    Get.delete<HorizontalMemberPageController>(
      tag: videoDetailController.heroTag,
    );

    if (!videoDetailController.isFileSource) {
      if (videoDetailController.isUgc) {
        ugcIntroController
          ..cancelTimer()
          ..videoDetail.close();
      } else {
        pgcIntroController.cancelTimer();
      }
    }

    if (!videoDetailController.removeSafeArea) {
      showSystemBar();
    }

    if (!videoDetailController.plPlayerController.isCloseAll) {
      videoPlayerServiceHandler?.onVideoDetailDispose(heroTag);
      if (plPlayerController != null) {
        videoDetailController.makeHeartBeat();
        plPlayerController!.dispose();
      } else {
        PlPlayerController.updatePlayCount();
      }
    }
    removeObserverMobile(this);

    super.dispose();
  }

  @override
  // 离开当前页面时
  void didPushNext() {
    super.didPushNext();
    isShowing = false;

    removeObserverMobile(this);

    if (Platform.isAndroid && !videoDetailController.setSystemBrightness) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }

    introController.cancelTimer();

    videoDetailController
      ..videoState.value = false
      ..cancelBlockListener()
      ..playerStatus = plPlayerController?.playerStatus
      ..brightness = plPlayerController?.brightness.value;
    if (plPlayerController != null) {
      videoDetailController.makeHeartBeat();
      plPlayerController!
        ..removeStatusLister(playerListener)
        ..removePositionListener(positionListener)
        ..pause();
    }
  }

  @override
  // 返回当前页面时
  void didPopNext() {
    super.didPopNext();

    if (videoDetailController.plPlayerController.isCloseAll) {
      return;
    }

    isShowing = true;

    addObserverMobile(this);

    plPlayerController?.isLive = false;
    if (videoDetailController.plPlayerController.playerStatus.isPlaying &&
        videoDetailController.playerStatus != PlayerStatus.playing) {
      videoDetailController.plPlayerController.pause();
    }

    _setPlayCallBack();

    introController.startTimer();

    if (mounted &&
        Platform.isAndroid &&
        !videoDetailController.setSystemBrightness) {
      if (videoDetailController.brightness != null) {
        plPlayerController?.brightness.value =
            videoDetailController.brightness!;
        if (videoDetailController.brightness != -1.0) {
          ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(
            videoDetailController.brightness!,
          );
        } else {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      } else {
        ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
      }
    }

    plPlayerController
      ?..addStatusLister(playerListener)
      ..addPositionListener(positionListener);
    if (videoDetailController.autoPlay) {
      videoDetailController.playerInit(
        autoplay: videoDetailController.playerStatus?.isPlaying ?? false,
      );
    } else if (videoDetailController.plPlayerController.preInitPlayer &&
        !videoDetailController.isQuerying &&
        videoDetailController.videoUrl != null) {
      videoDetailController.playerInit();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (videoDetailController.removeSafeArea) {
      padding = .zero;
    } else {
      padding = MediaQuery.viewPaddingOf(context);
    }

    final size = MediaQuery.sizeOf(context);
    maxWidth = size.width;
    maxHeight = size.height;
    isWindowMode = MaxScreenSize.isWindowMode(
      width: maxWidth * videoDetailController.uiScale,
      height: maxHeight * videoDetailController.uiScale,
    );
    videoDetailController.plPlayerController.screenRatio = maxHeight / maxWidth;

    final shortestSide = size.shortestSide;
    final minVideoHeight = shortestSide / Style.aspectRatio16x9;
    final maxVideoHeight = max(size.longestSide * 0.65, shortestSide);
    videoDetailController
      ..isPortrait = isPortrait = maxHeight >= maxWidth
      ..minVideoHeight = minVideoHeight
      ..maxVideoHeight = maxVideoHeight
      ..videoHeight = videoDetailController.isVertical.value
          ? maxVideoHeight
          : minVideoHeight;

    theme = videoDetailController.plPlayerController.darkVideoPage
        ? ThemeUtils.darkTheme
        : Theme.of(context);
  }

  bool removeAppBar(bool isFullScreen) =>
      PlatformUtils.isDesktop ||
      videoDetailController.removeSafeArea ||
      (isWindowMode && isFullScreen && !isPortrait);

  Widget get childWhenDisabled {
    return Obx(
      () {
        final isFullScreen = this.isFullScreen;
        return SimpleScaffold(
          appBar: removeAppBar(isFullScreen)
              ? null
              : Obx(
                  () {
                    final scrollRatio = videoDetailController.scrollRatio.value;
                    final brightness = colorScheme.brightness;
                    final Brightness statusBarBrightness;
                    final Brightness statusBarIconBrightness;
                    final backgroundColor = isPortrait && scrollRatio > 0
                        ? Color.lerp(
                            Colors.black,
                            colorScheme.surface,
                            scrollRatio,
                          )!
                        : Colors.black;
                    if (isPortrait && scrollRatio >= 0.5) {
                      statusBarBrightness = brightness;
                      statusBarIconBrightness = brightness.reverse;
                    } else {
                      statusBarBrightness = .dark;
                      statusBarIconBrightness = .light;
                    }
                    return SimpleAppBar(
                      height: padding.top,
                      backgroundColor: backgroundColor,
                      brightness: brightness,
                      statusBarBrightness: statusBarBrightness,
                      statusBarIconBrightness: statusBarIconBrightness,
                    );
                  },
                ),
          body: ExtendedNestedScrollView(
            onlyOneScrollInBody: true,
            physics: platformClampingPhysics,
            key: videoDetailController.scrollKey,
            controller: videoDetailController.scrollCtr,
            scrollBehavior: const NoOverscrollIndicator(),
            pinnedHeaderSliverHeightBuilder: () {
              double pinnedHeight = this.isFullScreen || !isPortrait
                  ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
                  : videoDetailController.isExpanding ||
                        videoDetailController.isCollapsing
                  ? videoDetailController.animHeight
                  : videoDetailController.isCollapsing ||
                        (plPlayerController?.playerStatus.isPlaying ?? false)
                  ? videoDetailController.minVideoHeight
                  : kToolbarHeight;
              if (videoDetailController.isExpanding &&
                  videoDetailController.animationController.value == 1) {
                videoDetailController.isExpanding = false;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  videoDetailController.scrollRatio.value = 0;
                  videoDetailController.refreshPage();
                });
              } else if (videoDetailController.isCollapsing &&
                  videoDetailController.animationController.value == 1) {
                videoDetailController.isCollapsing = false;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  videoDetailController.refreshPage();
                });
              }
              return pinnedHeight;
            },
            headerSliverBuilder: (context, innerBoxIsScrolled) {
              final height = isFullScreen || !isPortrait
                  ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
                  : videoDetailController.isExpanding ||
                        videoDetailController.isCollapsing
                  ? videoDetailController.animHeight
                  : videoDetailController.videoHeight;
              return [
                VideoHeader(
                  minExtent: kToolbarHeight,
                  maxExtent: height,
                  minVideoHeight: videoDetailController.minVideoHeight,
                  onScrollRatioChanged: videoDetailController.scrollRatio.call,
                  child: Stack(
                    clipBehavior: .none,
                    children: [
                      SizedBox(
                        width: maxWidth,
                        height: height,
                        child: videoPlayer(width: maxWidth, height: height),
                      ),
                      _buildHeaderOverlay(),
                    ],
                  ),
                ),
              ];
            },
            body: MiniScaffold(
              key: videoDetailController.childKey,
              body: Column(
                children: [
                  buildTabBar(onTap: videoDetailController.animToTop),
                  Expanded(
                    child: tabBarView(
                      hitTestBehavior: .translucent,
                      controller: videoDetailController.tabCtr,
                      children: [
                        videoIntro(isHorizontal: false, needCtr: false),
                        if (videoDetailController.showReply)
                          videoReplyPanel(isNested: true),
                        if (_shouldShowSeasonPanel) seasonPanel,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOverlayToolBar(double scrollRatio) {
    final IconData icon;
    final String playStat;
    if (videoDetailController.playedTime == null) {
      icon = Icons.play_arrow_rounded;
      playStat = '立即';
    } else if (plPlayerController!.isCompleted) {
      icon = CustomIcons.replay_rounded;
      playStat = '重新';
    } else {
      icon = Icons.play_arrow_rounded;
      playStat = '继续';
    }
    final playBtn = Row(
      spacing: 2,
      mainAxisSize: .min,
      children: [
        Icon(icon, color: colorScheme.primary),
        Text(
          '$playStat播放',
          style: TextStyle(color: colorScheme.primary),
        ),
      ],
    );
    return Opacity(
      opacity: videoDetailController.scrollRatio.value,
      child: Container(
        color: colorScheme.surface,
        alignment: .topCenter,
        child: SizedBox(
          height: kToolbarHeight,
          child: Stack(
            clipBehavior: .none,
            children: [
              Align(
                alignment: .centerLeft,
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    SizedBox(
                      width: 42,
                      height: 34,
                      child: IconButton(
                        tooltip: '返回',
                        icon: Icon(
                          FontAwesomeIcons.arrowLeft,
                          size: 15,
                          color: colorScheme.onSurface,
                        ),
                        onPressed: Get.back,
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      height: 34,
                      child: IconButton(
                        tooltip: '返回主页',
                        icon: Icon(
                          FontAwesomeIcons.house,
                          size: 15,
                          color: colorScheme.onSurface,
                        ),
                        onPressed:
                            videoDetailController.plPlayerController.onCloseAll,
                      ),
                    ),
                  ],
                ),
              ),
              Center(child: playBtn),
              Align(
                alignment: .centerRight,
                child: videoDetailController.playedTime == null
                    ? _moreBtn(colorScheme.onSurface)
                    : SizedBox(
                        width: 42,
                        height: 34,
                        child: IconButton(
                          tooltip: "更多设置",
                          style: const ButtonStyle(
                            padding: WidgetStatePropertyAll(EdgeInsets.zero),
                          ),
                          onPressed: () =>
                              (videoDetailController.headerCtrKey.currentState
                                      as HeaderControlState?)
                                  ?.showSettingSheet(),
                          icon: Icon(
                            Icons.more_vert_outlined,
                            size: 19,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderOverlay() {
    return Obx(
      () {
        final scrollRatio = videoDetailController.scrollRatio.value;
        if (scrollRatio == 0) {
          return const SizedBox.shrink();
        }
        return Positioned.fill(
          bottom: -1,
          child: GestureDetector(
            onTap: () {
              if (!_playbackStart.canToggle()) return;
              final player = videoDetailController.plPlayerController;
              if (videoDetailController.playedTime == null) {
                unawaited(player.play());
              } else {
                unawaited(player.onDoubleTapCenter());
              }
            },
            behavior: .opaque,
            child: _buildOverlayToolBar(scrollRatio),
          ),
        );
      },
    );
  }

  Widget get childWhenDisabledLandscape => Obx(
    () {
      final isFullScreen = this.isFullScreen;
      return SimpleScaffold(
        appBar: removeAppBar(isFullScreen)
            ? null
            : SimpleAppBar(
                height: padding.top,
                brightness: colorScheme.brightness,
              ),
        body: Padding(
          padding: isFullScreen
              ? EdgeInsets.zero
              : padding.copyWith(top: 0, bottom: 0),
          child: childWhenDisabledLandscapeInner(isFullScreen),
        ),
      );
    },
  );

  Widget childSplit(double ratio) {
    final double videoHeight = maxHeight - padding.vertical;
    final double width = videoHeight * ratio;
    final videoWidth = isFullScreen ? maxWidth : width;
    final introWidth = maxWidth - width - padding.horizontal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: videoWidth,
          height: videoHeight,
          child: videoPlayer(
            width: videoWidth,
            height: videoHeight,
          ),
        ),
        Offstage(
          offstage: isFullScreen,
          child: SizedBox(
            width: introWidth,
            height: maxHeight - padding.top,
            child: MiniScaffold(
              key: videoDetailController.childKey,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildTabBar(),
                  Expanded(
                    child: tabBarView(
                      controller: videoDetailController.tabCtr,
                      children: [
                        videoIntro(
                          width: introWidth,
                          height: maxHeight,
                        ),
                        if (videoDetailController.showReply) videoReplyPanel(),
                        if (_shouldShowSeasonPanel) seasonPanel,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget get childWhenTv => Obx(() {
    final fullScreen = isFullScreen;
    final appBar = removeAppBar(fullScreen)
        ? null
        : SimpleAppBar(height: padding.top, brightness: colorScheme.brightness);

    return SimpleScaffold(
      appBar: appBar,
      body: MiniScaffold(
        key: videoDetailController.childKey,
        body: LayoutBuilder(
          builder: (context, constraints) {
            if (fullScreen) {
              return _tvPlayer(constraints.maxWidth, constraints.maxHeight);
            }
            return Padding(
              padding: padding.copyWith(top: 0),
              child: TvVideoLayout(
                playerBuilder: _tvPlayer,
                details: [_tvIntro()],
                sidebar: _tvSidebar(),
                onRelatedScroll: _tvRelatedScrollTrigger.handle,
              ),
            );
          },
        ),
      ),
    );
  });

  Widget _tvPlayer(double width, double height) =>
      _withPlayerFocus(videoPlayer(width: width, height: height), tvPage: true);

  Widget _tvIntro() {
    if (videoDetailController.isFileSource) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: FloraTokens.sp4),
          child: Obx(
            () => Text(
              localIntroController.videoDetail.value.title ?? '离线视频',
              style: const TextStyle(fontSize: FloraTokens.fontSection),
            ),
          ),
        ),
      );
    }
    if (videoDetailController.isUgc) {
      return UgcIntroPanel(
        key: videoIntroKey,
        heroTag: heroTag,
        showAiBottomSheet: showAiBottomSheet,
        showEpisodes: showEpisodes,
        onShowMemberPage: onShowMemberPage,
        isPortrait: isPortrait,
        isHorizontal: !isPortrait,
        tvLayout: true,
        tvComment: _tvCommentButton,
      );
    }
    return PgcIntroPage(
      key: videoIntroKey,
      heroTag: heroTag,
      showEpisodes: showEpisodes,
      showIntroDetail: showIntroDetail,
      maxWidth: maxWidth,
      isPortrait: isPortrait,
      tvLayout: true,
      tvComment: _tvCommentButton,
    );
  }

  /// TV 详情右栏（窄屏则是同一条自然滚动）的内容顺序：
  /// 可直接选择的选集在上，相关推荐在下，保持一条单列流。
  List<Widget> _tvSidebar() {
    if (videoDetailController.isFileSource) {
      return [
        const TvVideoSection(en: 'OFFLINE', zh: '离线视频'),
        LocalIntroPanel(key: videoRelatedKey, heroTag: heroTag),
      ];
    }
    if (videoDetailController.isUgc) {
      return [
        TvVideoSidebar(
          episodes: _tvUgcEpisodeSection(),
          related: videoDetailController.showRelatedVideo
              ? [
                  const TvVideoSection(en: 'RELATED', zh: '相关推荐'),
                  RelatedVideoPanel(
                    key: videoRelatedKey,
                    heroTag: heroTag,
                    tvLayout: true,
                  ),
                ]
              : const [],
        ),
      ];
    }
    // PGC：现有数据路径没有可用的相关推荐，只保留真实选集，不伪造。
    return [TvVideoSidebar(episodes: _tvPgcEpisodeSection())];
  }

  /// 分P / 合集当前节的「可直接选择」选集条。
  ///
  /// 竖条只占一行高度，横向可聚焦；按 OK 直接切集，不再先弹窗。
  /// 完整列表（倒序、花絮等）仍可从右侧「全部」进入原来的真实弹层。
  Widget _tvUgcEpisodeSection() => Obx(() {
    final detail = ugcIntroController.videoDetail.value;
    if (!detail.hasSeasonOrParts && !videoDetailController.isPlayAll) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final currentCid = videoDetailController.cid.value;
    final entries = <TvEpisodeEntry>[];
    var initialIndex = 0;
    final bool fromSeason = detail.hasSeason;
    if (fromSeason) {
      final sections = detail.ugcSeason?.sections;
      if (sections != null && sections.isNotEmpty) {
        final sectionIndex = ugcIntroController.sectionIndex
            .clamp(0, sections.length - 1)
            .toInt();
        final episodes = sections[sectionIndex].episodes ?? const [];
        final found = episodes.indexWhere((e) => e.cid == currentCid);
        if (found > 0) initialIndex = found;
        for (var i = 0; i < episodes.length; i++) {
          final episode = episodes[i];
          entries.add(
            TvEpisodeEntry(
              label: '${i + 1}',
              selected: episode.cid == currentCid,
              onSelected: () => ugcIntroController.onChangeEpisode(episode),
            ),
          );
        }
      }
    } else if (detail.hasParts) {
      final pages = detail.pages!;
      initialIndex = ugcIntroController.partIndex
          .clamp(0, pages.length - 1)
          .toInt();
      for (var i = 0; i < pages.length; i++) {
        final part = pages[i];
        entries.add(
          TvEpisodeEntry(
            label: 'P${i + 1}',
            selected: part.cid == currentCid,
            onSelected: () => ugcIntroController.onChangeEpisode(part),
          ),
        );
      }
    }
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(bottom: FloraTokens.sp4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: FloraTokens.sp2,
          children: [
            FloraSectionLabel(
              en: 'EPISODES',
              zh: '选集',
              trailing: TvVideoAction(
                label: '全部',
                onPressed: entries.isEmpty
                    ? null
                    : () => showEpisodes(
                        type: fromSeason ? .season : .part,
                      ),
              ),
            ),
            const FloraStructureLine(),
            if (fromSeason)
              ugc.SeasonPanel(
                showEpisodes: showEpisodes,
                ugcIntroController: ugcIntroController,
              ),
            if (entries.isNotEmpty)
              TvEpisodeStrip(entries: entries, initialIndex: initialIndex),
            if (videoDetailController.isPlayAll)
              TvVideoAction(
                label: videoDetailController.watchLaterTitle,
                onPressed: showEpisodes,
              ),
          ],
        ),
      ),
    );
  });

  /// 番剧/影视的「可直接选择」选集条。
  Widget _tvPgcEpisodeSection() => Obx(() {
    final item = pgcIntroController.pgcItem;
    if (!item.hasEpisodesOrSeasons && !item.hasSections) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final currentCid = videoDetailController.cid.value;
    final bool useSection =
        pgcIntroController.episodeType == .section && item.hasSections;
    final episodes = useSection
        ? (item.sections![pgcIntroController.sectionIndex].episodes ?? const [])
        : (item.episodes ?? const []);
    final entries = <TvEpisodeEntry>[];
    var initialIndex = 0;
    for (var i = 0; i < episodes.length; i++) {
      final episode = episodes[i];
      final selected = episode.cid == currentCid;
      if (selected) initialIndex = i;
      entries.add(
        TvEpisodeEntry(
          label: episode.title ?? episode.longTitle ?? '${i + 1}',
          selected: selected,
          onSelected: () => pgcIntroController.onChangeEpisode(
            episode,
            episodeType: useSection ? .section : .episode,
          ),
        ),
      );
    }
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(bottom: FloraTokens.sp4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: FloraTokens.sp2,
          children: [
            FloraSectionLabel(
              en: 'EPISODES',
              zh: '选集',
              trailing: TvVideoAction(
                label: '全部',
                onPressed: () => showEpisodes(
                  type: .pgc,
                  episodeType: useSection ? .section : .episode,
                ),
              ),
            ),
            const FloraStructureLine(),
            if (item.hasSeasons)
              pgc.SeasonPanel(
                pgcController: pgcIntroController,
                onSeasonChanged: () {
                  if (mounted) setState(() {});
                },
              ),
            if (entries.isNotEmpty)
              TvEpisodeStrip(entries: entries, initialIndex: initialIndex),
          ],
        ),
      ),
    );
  });

  /// 真正取下一批：首批没成功、上次续批失败、已到底都由
  /// [RelatedController.loadMore] 的显式 guard 挡掉，滚动不会自动重试。
  void _loadMoreTvRelated() {
    if (!mounted || !videoDetailController.showRelatedVideo) return;
    if (Get.isRegistered<RelatedController>(tag: heroTag)) {
      Get.find<RelatedController>(tag: heroTag).loadMore();
    }
  }

  bool _tvNavigateRight() =>
      !isFullScreen &&
      (tvPlayerFocusNode.focusInDirection(TraversalDirection.right) ||
          _tvNavigateDown());

  bool _tvNavigateDown() =>
      !isFullScreen &&
      tvPlayerFocusNode.focusInDirection(TraversalDirection.down);

  void _restoreTvPlayerFocus(bool fullScreen) {
    // Keep the same player across the layout change. Reclaim its focus only
    // after the fullscreen or detail subtree has moved into place.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isCurrentVideoPage() || isFullScreen != fullScreen) return;
      if (!fullScreen || !tvPlayerFocusNode.hasFocus) tvFocusPlayer();
    });
  }

  void tvFocusPlayer() {
    if (mounted && tvPlayerFocusNode.context != null) {
      tvPlayerFocusNode.requestFocus();
    }
  }

  Widget childWhenDisabledLandscapeInner(bool isFullScreen) {
    if (enableVerticalExpand) {
      return Obx(() {
        if (videoDetailController.isVertical.value && !isPortrait) {
          final double videoHeight = maxHeight - padding.vertical;
          final double width = videoHeight / Style.aspectRatio16x9;
          final videoWidth = isFullScreen ? maxWidth : width;
          final introWidth = (maxWidth - padding.horizontal - width) / 2;
          final introHeight = maxHeight - padding.top;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Offstage(
                offstage: isFullScreen,
                child: SizedBox(
                  width: introWidth,
                  height: introHeight,
                  child: videoIntro(
                    width: introWidth,
                    height: introHeight,
                  ),
                ),
              ),
              SizedBox(
                width: videoWidth,
                height: videoHeight,
                child: videoPlayer(
                  width: videoWidth,
                  height: videoHeight,
                ),
              ),
              Offstage(
                offstage: isFullScreen,
                child: SizedBox(
                  width: introWidth,
                  height: introHeight,
                  child: MiniScaffold(
                    key: videoDetailController.childKey,
                    body: Column(
                      children: [
                        buildTabBar(showIntro: false),
                        Expanded(
                          child: tabBarView(
                            controller: videoDetailController.tabCtr,
                            children: [
                              if (videoDetailController.showReply)
                                videoReplyPanel(),
                              if (_shouldShowSeasonPanel) seasonPanel,
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        return _childWhenDisabledLandscapeInner(isFullScreen);
      });
    }
    return _childWhenDisabledLandscapeInner(isFullScreen);
  }

  Widget _childWhenDisabledLandscapeInner(bool isFullScreen) {
    double width =
        clampDouble(maxHeight / maxWidth * 1.08, 0.5, 0.7) * maxWidth;
    if (maxWidth >= 560) {
      width = maxWidth - clampDouble(maxWidth - width, 280, 425);
    }
    final videoWidth = isFullScreen ? maxWidth : width;
    final double height = width / Style.aspectRatio16x9;
    final videoHeight = isFullScreen
        ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
        : height;
    if (height > maxHeight) {
      return childSplit(Style.aspectRatio16x9);
    }
    final introHeight = maxHeight - height - padding.top;
    final showIntro =
        videoDetailController.isUgc && videoDetailController.showRelatedVideo;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: videoWidth,
              height: videoHeight,
              child: videoPlayer(
                width: videoWidth,
                height: videoHeight,
              ),
            ),
            if (!videoDetailController.isFileSource)
              Offstage(
                offstage: isFullScreen,
                child: SizedBox(
                  width: width,
                  height: introHeight,
                  child: videoIntro(
                    width: width,
                    height: introHeight,
                    needRelated: false,
                    needCtr: false,
                  ),
                ),
              ),
          ],
        ),
        Offstage(
          offstage: isFullScreen,
          child: SizedBox(
            width: maxWidth - width - padding.horizontal,
            height: maxHeight - padding.top,
            child: MiniScaffold(
              key: videoDetailController.childKey,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildTabBar(
                    introText: '相关视频',
                    showIntro: videoDetailController.isFileSource
                        ? true
                        : showIntro,
                  ),
                  Expanded(
                    child: tabBarView(
                      controller: videoDetailController.tabCtr,
                      children: [
                        if (videoDetailController.isFileSource)
                          localIntroPanel()
                        else if (showIntro)
                          KeepAliveWrapper(
                            child: CustomScrollView(
                              key: const PageStorageKey(CommonIntroController),
                              controller:
                                  videoDetailController.effectiveIntroScrollCtr,
                              slivers: [
                                RelatedVideoPanel(
                                  key: videoRelatedKey,
                                  heroTag: heroTag,
                                ),
                              ],
                            ),
                          ),
                        if (videoDetailController.showReply) videoReplyPanel(),
                        if (_shouldShowSeasonPanel) seasonPanel,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget get childWhenDisabledAlmostSquare => Obx(() {
    final isFullScreen = this.isFullScreen;
    return SimpleScaffold(
      appBar: removeAppBar(isFullScreen)
          ? null
          : SimpleAppBar(
              height: padding.top,
              brightness: colorScheme.brightness,
            ),
      body: Padding(
        padding: isFullScreen
            ? EdgeInsets.zero
            : padding.copyWith(top: 0, bottom: 0),
        child: childWhenDisabledAlmostSquareInner(isFullScreen),
      ),
    );
  });

  Widget childWhenDisabledAlmostSquareInner(bool isFullScreen) {
    if (enableVerticalExpand) {
      return Obx(
        () {
          if (videoDetailController.isVertical.value && !isPortrait) {
            return childSplit(9 / 16);
          }

          return _childWhenDisabledAlmostSquareInner(isFullScreen);
        },
      );
    }

    return _childWhenDisabledAlmostSquareInner(isFullScreen);
  }

  Widget _childWhenDisabledAlmostSquareInner(bool isFullScreen) {
    final shouldShowSeasonPanel = _shouldShowSeasonPanel;
    final double height = maxHeight / 2.5;
    final videoHeight = isFullScreen
        ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
        : height;
    final bottomHeight = maxHeight - height - padding.top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: maxWidth,
          height: videoHeight,
          child: videoPlayer(
            width: maxWidth,
            height: videoHeight,
          ),
        ),
        Offstage(
          offstage: isFullScreen,
          child: SizedBox(
            width: maxWidth - padding.horizontal,
            height: bottomHeight,
            child: MiniScaffold(
              key: videoDetailController.childKey,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildTabBar(needIndicator: false),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: videoIntro(
                            width: () {
                              double flex = 1;
                              if (videoDetailController.showReply) flex++;
                              if (shouldShowSeasonPanel) flex++;
                              return maxWidth / flex;
                            }(),
                            height: bottomHeight,
                          ),
                        ),
                        if (videoDetailController.showReply)
                          Expanded(child: videoReplyPanel()),
                        if (shouldShowSeasonPanel) Expanded(child: seasonPanel),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget manualPlayerWidget(double height) => Obx(() {
    if (!videoDetailController.autoPlay) {
      return Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: kToolbarHeight,
            child: Row(
              children: [
                // 电视端不出现屏幕返回/返回主页箭头：Back 走遥控器，
                // 全屏缩退仍由播放器控制层 / onPopInvokedWithResult 负责。
                if (!PlatformUtils.isTv) ...[
                  SizedBox(
                    width: 42,
                    height: 34,
                    child: IconButton(
                      tooltip: '返回',
                      icon: const Icon(
                        FontAwesomeIcons.arrowLeft,
                        size: 15,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            blurRadius: 1.5,
                            color: Colors.black,
                          ),
                        ],
                      ),
                      onPressed: Get.back,
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    height: 34,
                    child: IconButton(
                      tooltip: '返回主页',
                      icon: const Icon(
                        FontAwesomeIcons.house,
                        size: 15,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            blurRadius: 1.5,
                            color: Colors.black,
                          ),
                        ],
                      ),
                      onPressed:
                          videoDetailController.plPlayerController.onCloseAll,
                    ),
                  ),
                ],
                const Spacer(),
                _moreBtn(
                  Colors.white,
                  shadows: const [
                    Shadow(
                      blurRadius: 1.5,
                      color: Colors.black,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            right: 12,
            top: height - 70,
            child: const PlayIcon(),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  });

  Widget _moreBtn(Color color, {List<Shadow>? shadows}) => PopupMenuButton(
    icon: Icon(
      size: 22,
      Icons.more_vert,
      color: color,
      shadows: shadows,
    ),
    itemBuilder: (BuildContext context) => <PopupMenuEntry>[
      PopupMenuItem(
        onTap: introController.viewLater,
        child: const Text('稍后再看'),
      ),
      if (videoDetailController.epId == null)
        PopupMenuItem(
          onTap: () => videoDetailController.showNoteList(context),
          child: const Text('查看笔记'),
        ),
      if (!videoDetailController.isFileSource)
        PopupMenuItem(
          onTap: () => videoDetailController.onDownload(this.context),
          child: const Text('缓存视频'),
        ),
      if (videoDetailController.cover.value.isNotEmpty)
        PopupMenuItem(
          onTap: () =>
              ImageUtils.downloadImg([videoDetailController.cover.value]),
          child: const Text('保存封面'),
        ),
      if (!videoDetailController.isFileSource && videoDetailController.isUgc)
        PopupMenuItem(
          onTap: videoDetailController.toAudioPage,
          child: const Text('听音频'),
        ),
      PopupMenuItem(
        onTap: () {
          if (!Accounts.main.isLogin) {
            SmartDialog.showToast('账号未登录');
          } else {
            PageUtils.reportVideo(videoDetailController.aid);
          }
        },
        child: const Text('举报'),
      ),
    ],
  );

  Widget plPlayer({
    required double width,
    required double height,
    bool isPipMode = false,
  }) {
    final playerController = videoDetailController.plPlayerController;
    final key = videoDetailController.videoPlayerKey;
    final child = Obx(
      () =>
          !videoDetailController.videoState.value ||
              !videoDetailController.autoPlay ||
              plPlayerController?.videoController == null
          ? const SizedBox.shrink()
          : PLVideoPlayer(
              maxWidth: width,
              maxHeight: height,
              plPlayerController: plPlayerController!,
              videoDetailController: videoDetailController,
              introController: introController,
              headerControl: HeaderControl(
                key: videoDetailController.headerCtrKey,
                isPortrait: isPortrait,
                controller: videoDetailController.plPlayerController,
                videoDetailCtr: videoDetailController,
                heroTag: heroTag,
              ),
              danmuWidget: isPipMode && pipNoDanmaku
                  ? null
                  : Obx(
                      () => PlDanmaku(
                        key: ValueKey(videoDetailController.cid.value),
                        isPipMode: isPipMode,
                        cid: videoDetailController.cid.value,
                        playerController: plPlayerController!,
                        isFullScreen: plPlayerController!.isFullScreen.value,
                        isFileSource: videoDetailController.isFileSource,
                        size: Size(width, height),
                      ),
                    ),
              showEpisodes: showEpisodes,
              showViewPoints: showViewPoints,
              // 电视端：大号覆盖控制层（遥控器按键呼出，按钮 >=56x56）
              tvOverlay: PlatformUtils.isTv
                  ? TvPlayerControls(
                      key: tvControlsKey,
                      controller: videoDetailController.plPlayerController,
                      onEpisodes: showEpisodes,
                      onQuality: tvOnQuality,
                      onDanmakuSettings: _showTvDanmakuSettings,
                    )
                  : null,
            ),
    );
    final canPop = !isFullScreen && !playerController.isDesktopPip;
    if (PlatformUtils.isTv) {
      return flutter.PopScope<Object?>(
        key: key,
        canPop: canPop,
        onPopInvokedWithResult: playerController.onPopInvokedWithResult,
        child: child,
      );
    }
    return popScope(
      key: key,
      canPop: canPop && (videoDetailController.horizontalScreen || isPortrait),
      onPopInvokedWithResult: playerController.onPopInvokedWithResult,
      child: child,
    );
  }

  /// 电视端：遥控器任意有效按键 -> 呼出大号覆盖控制层（4 秒无操作自动隐藏）
  void tvOnActivity() => tvControlsKey.currentState?.show();

  /// 电视端：遥控器菜单键 -> 展开/收起大号覆盖控制层，并把焦点移入/移出
  void tvOnMenu() => tvControlsKey.currentState?.toggleAndFocus();

  /// 电视端：控制层「清晰度」-> 在可用清晰度之间循环切换。
  /// 原 BottomSheet 里的列表项在电视上无法用遥控器点击，所以改成一键切下一档。
  void tvOnQuality() {
    final ctr = videoDetailController;
    final data = ctr.data;
    final formats = data.supportFormats;
    // 不用 BaseItemExt.availableVideoQualities，避免依赖 extension 的 import
    final available = data.dash?.video?.map((e) => e.id).toSet();
    final currentQa = ctr.currentVideoQa.value;
    if (formats == null || available == null || currentQa == null) {
      SmartDialog.showToast('当前视频不支持切换清晰度');
      return;
    }
    final candidates = formats
        .where((e) => e.quality != null && available.contains(e.quality))
        .toList();
    if (candidates.length < 2) {
      SmartDialog.showToast('当前视频只有一个可用清晰度');
      return;
    }
    final idx = candidates.indexWhere((e) => e.quality == currentQa.code);
    final next = candidates[(idx + 1) % candidates.length];
    final newQa = VideoQuality.fromCode(next.quality!);
    ctr
      ..plPlayerController.cacheVideoQa = newQa.code
      ..currentVideoQa.value = newQa
      ..updatePlayer();
    SmartDialog.showToast('画质已切换为 ${newQa.desc}');
  }

  late ThemeData theme;
  ColorScheme get colorScheme => theme.colorScheme;
  late bool isPortrait;
  late double maxWidth;
  late double maxHeight;
  bool isWindowMode = false;
  late EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    Widget child;
    final isPipMode = videoDetailController.plPlayerController.isPipMode;
    if (isPipMode) {
      child = plPlayer(width: maxWidth, height: maxHeight, isPipMode: true);
    } else if (PlatformUtils.isTv) {
      child = childWhenTv;
    } else if (!videoDetailController.horizontalScreen) {
      child = childWhenDisabled;
    } else if (maxWidth / maxHeight >= kScreenRatio) {
      child = childWhenDisabledLandscape;
    } else if (maxWidth / Style.aspectRatio16x9 < 0.4 * maxHeight) {
      child = childWhenDisabled;
    } else {
      child = childWhenDisabledAlmostSquare;
    }
    if (PlatformUtils.isTv
        ? isPipMode
        : videoDetailController.plPlayerController.keyboardControl) {
      child = _withPlayerFocus(child);
    }
    return videoDetailController.plPlayerController.darkVideoPage
        ? Theme(data: theme, child: child)
        : child;
  }

  Widget _withPlayerFocus(Widget child, {bool tvPage = false}) => PlayerFocus(
    // 全屏切换时同一播放器在详情布局和全屏布局之间移动，保留焦点子树。
    key: PlatformUtils.isTv ? _tvPlayerFocusKey : null,
    plPlayerController: videoDetailController.plPlayerController,
    introController: introController,
    onSendDanmaku: videoDetailController.showShootDanmakuSheet,
    canPlay: _playbackStart.canToggle,
    onSkipSegment: videoDetailController.onSkipSegment,
    // 电视端：播放器吃掉按键后呼出大号控制层；菜单键切换控制层并移交焦点
    onActivity: PlatformUtils.isTv ? tvOnActivity : null,
    onMenu: PlatformUtils.isTv ? tvOnMenu : null,
    focusNode: PlatformUtils.isTv ? tvPlayerFocusNode : null,
    onNavigateRight: tvPage ? _tvNavigateRight : null,
    onNavigateDown: tvPage ? _tvNavigateDown : null,
    child: child,
  );

  Widget buildTabBar({
    bool needIndicator = true,
    String? introText,
    bool showIntro = true,
    VoidCallback? onTap,
    // 电视端：右侧 Tab 栏不显示「发弹幕」输入入口和弹幕开关等小 IconButton，
    // 遥控器既没有输入法也不好点小图标（尺寸不变，只减控件）。
    bool showActions = true,
  }) {
    final tabs = [
      if (showIntro)
        videoDetailController.isFileSource ? '离线视频' : introText ?? '简介',
      if (videoDetailController.showReply) '评论',
      if (_shouldShowSeasonPanel) '播放列表',
    ];
    if (videoDetailController.tabCtr.length != tabs.length) {
      videoDetailController.tabCtr.dispose();
      videoDetailController.tabCtr = TabController(
        vsync: videoDetailController,
        length: tabs.length,
        initialIndex: tabs.isEmpty
            ? 0
            : videoDetailController.tabCtr.index.clamp(0, tabs.length - 1),
      );
    }

    Widget tabBar() {
      final flag = !needIndicator || tabs.length == 1;
      return TabBar(
        padding: .zero,
        dividerHeight: 0,
        labelPadding: .zero,
        dividerColor: Colors.transparent,
        controller: videoDetailController.tabCtr,
        indicator: flag ? const BoxDecoration() : null,
        labelColor: flag ? colorScheme.onSurface : null,
        labelStyle:
            TabBarTheme.of(context).labelStyle?.copyWith(fontSize: 13) ??
            const TextStyle(fontSize: 13),
        onTap: (value) {
          void animToTop() {
            if (onTap != null) {
              onTap();
              return;
            }
            String text = tabs[value];
            if (videoDetailController.isFileSource ||
                text == '简介' ||
                text == '相关视频') {
              videoDetailController.introScrollCtr?.animToTop();
            } else if (text.startsWith('评论')) {
              _videoReplyController.animateToTop();
            }
          }

          if (flag) {
            animToTop();
          } else if (!videoDetailController.tabCtr.indexIsChanging) {
            animToTop();
          }
        },
        tabs: tabs.map((text) {
          if (text == '评论') {
            return Obx(() {
              final count = _videoReplyController.count.value;
              return Tab(
                child: Text(
                  '评论${count == -1 ? '' : ' ${NumUtils.numFormat(count)}'}',
                  softWrap: false,
                  overflow: .visible,
                ),
              );
            });
          } else {
            return Tab(
              child: Text(text, softWrap: false, overflow: .visible),
            );
          }
        }).toList(),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.dividerColor.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: SizedBox(
        height: 45,
        child: Row(
          children: [
            if (tabs.isEmpty)
              const Spacer()
            else
              Expanded(
                child: Align(
                  alignment: .centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 96.0 * tabs.length),
                    child: tabBar(),
                  ),
                ),
              ),
            if (showActions)
              SizedBox(
                height: 32,
                child: TextButton(
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(.zero),
                  ),
                  onPressed: videoDetailController.showShootDanmakuSheet,
                  child: Text(
                    '发弹幕',
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            if (showActions)
              SizedBox.square(
                dimension: 38,
                child: Obx(
                  () {
                    final ctr = videoDetailController.plPlayerController;
                    final enableShowDanmaku = ctr.enableShowDanmaku.value;
                    return IconButton(
                      onPressed: () {
                        final newVal = !enableShowDanmaku;
                        ctr.enableShowDanmaku.value = newVal;
                        if (!ctr.tempPlayerConf) {
                          GStorage.setting.put(
                            SettingBoxKey.enableShowDanmaku,
                            newVal,
                          );
                        }
                      },
                      icon: Icon(
                        size: 22,
                        enableShowDanmaku
                            ? CustomIcons.dm_on
                            : CustomIcons.dm_off,
                        color: enableShowDanmaku
                            ? colorScheme.secondary
                            : colorScheme.outline,
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }

  Widget videoPlayer({required double width, required double height}) {
    final isFullScreen = this.isFullScreen;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned.fill(
          child: ColoredBox(
            color: Colors.black,
            isAntiAlias: false,
          ),
        ),

        plPlayer(width: width, height: height),

        Obx(() {
          if (!videoDetailController.autoPlay) {
            return Positioned.fill(
              child: GestureDetector(
                onTap: handlePlay,
                behavior: .opaque,
                child: Obx(
                  () => NetworkImgLayer(
                    type: .emote,
                    quality: 60,
                    src: videoDetailController.cover.value,
                    width: width,
                    height: height,
                    cacheWidth: true,
                    getPlaceHolder: () => Center(
                      child: Image.asset(Assets.loading),
                    ),
                  ),
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        }),
        manualPlayerWidget(height),

        if (videoDetailController.plPlayerController.enableBlock ||
            videoDetailController.continuePlayingPart)
          Positioned(
            left: 16,
            bottom: isFullScreen ? max(75, maxHeight * 0.25) : 75,
            width: MediaQuery.textScalerOf(context).scale(120),
            child: AnimatedList(
              padding: EdgeInsets.zero,
              key: videoDetailController.listKey,
              reverse: true,
              shrinkWrap: true,
              initialItemCount: videoDetailController.listData.length,
              itemBuilder: (context, index, animation) {
                return videoDetailController.buildItem(
                  videoDetailController.listData[index],
                  animation,
                );
              },
            ),
          ),

        // for debug
        // Positioned(
        //   right: 16,
        //   bottom: 75,
        //   child: FilledButton.tonal(
        //     onPressed: () {
        //       videoDetailController.onAddItem(
        //         SegmentModel(
        //           UUID: '',
        //           segmentType:
        //               SegmentType.values[Utils.random.nextInt(
        //                 SegmentType.values.length,
        //               )],
        //           segment: Pair(first: 0, second: 0),
        //           skipType: SkipType.alwaysSkip,
        //         ),
        //       );
        //     },
        //     child: const Text('skip'),
        //   ),
        // ),
        // Positioned(
        //   right: 16,
        //   bottom: 120,
        //   child: FilledButton.tonal(
        //     onPressed: () {
        //       videoDetailController.onAddItem(2);
        //     },
        //     child: const Text('index'),
        //   ),
        // ),
        Obx(
          () {
            if (videoDetailController.showSteinEdgeInfo.value) {
              try {
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: 16,
                      right: 16,
                      bottom: plPlayerController?.showControls.value == true
                          ? 75
                          : 16,
                    ),
                    child: Wrap(
                      spacing: 25,
                      runSpacing: 10,
                      children: videoDetailController
                          .steinEdgeInfo!
                          .edges!
                          .questions!
                          .first
                          .choices!
                          .map((item) {
                            return FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                shape: const RoundedRectangleBorder(
                                  borderRadius: .all(.circular(6)),
                                ),
                                backgroundColor: theme
                                    .colorScheme
                                    .secondaryContainer
                                    .withValues(alpha: 0.8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                  vertical: 10,
                                ),
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                ugcIntroController.onChangeEpisode(
                                  item,
                                  isStein: true,
                                );
                                videoDetailController.getSteinEdgeInfo(item.id);
                              },
                              child: Text(item.option!),
                            );
                          })
                          .toList(),
                    ),
                  ),
                );
              } catch (e) {
                if (kDebugMode) debugPrint('build stein edges: $e');
                return const SizedBox.shrink();
              }
            }
            return const SizedBox.shrink();
          },
        ),
      ],
    );
  }

  Widget localIntroPanel({
    bool needCtr = true,
  }) {
    return CustomScrollView(
      controller: needCtr
          ? videoDetailController.effectiveIntroScrollCtr
          : null,
      physics: !needCtr ? platformAlwaysClampingPhysics : null,
      key: const PageStorageKey(CommonIntroController),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.only(top: 7, bottom: padding.bottom + 100),
          sliver: LocalIntroPanel(
            key: videoRelatedKey,
            heroTag: heroTag,
          ),
        ),
      ],
    );
  }

  Widget videoIntro({
    double? width,
    double? height,
    bool? isHorizontal,
    bool needRelated = true,
    bool needCtr = true,
  }) {
    if (videoDetailController.isFileSource) {
      return localIntroPanel(needCtr: needCtr);
    }

    Widget child = CustomScrollView(
      key: const PageStorageKey(CommonIntroController),
      controller: needCtr
          ? videoDetailController.effectiveIntroScrollCtr
          : null,
      physics: !needCtr ? platformAlwaysClampingPhysics : null,
      slivers: [
        if (videoDetailController.isUgc) ...[
          UgcIntroPanel(
            key: videoIntroKey,
            heroTag: heroTag,
            showAiBottomSheet: showAiBottomSheet,
            showEpisodes: showEpisodes,
            onShowMemberPage: onShowMemberPage,
            isPortrait: isPortrait,
            isHorizontal: isHorizontal ?? width! / height! >= kScreenRatio,
          ),
          if (needRelated && videoDetailController.showRelatedVideo) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(
                  top: Style.safeSpace,
                ),
                child: Divider(
                  height: 1,
                  indent: 12,
                  endIndent: 12,
                  color: colorScheme.outline.withValues(alpha: .08),
                ),
              ),
            ),
            RelatedVideoPanel(key: videoRelatedKey, heroTag: heroTag),
          ],
        ] else
          PgcIntroPage(
            key: videoIntroKey,
            heroTag: heroTag,
            showEpisodes: showEpisodes,
            showIntroDetail: showIntroDetail,
            maxWidth: width ?? maxWidth,
            isPortrait: isPortrait,
          ),
        SliverToBoxAdapter(
          child: SizedBox(
            height:
                (videoDetailController.isPlayAll && !isPortrait
                    ? 80
                    : Style.safeSpace) +
                padding.bottom,
          ),
        ),
      ],
    );

    if (videoDetailController.isPlayAll) {
      child = IntroLayout(
        body: child,
        playlist: Padding(
          padding: .only(left: 12, right: 12, bottom: 12 + padding.bottom),
          child: Material(
            type: .transparency,
            child: InkWell(
              onTap: () => videoDetailController.showMediaListPanel(context),
              borderRadius: const .all(.circular(14)),
              child: Container(
                height: 54,
                padding: const .symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer.withValues(alpha: 0.95),
                  borderRadius: const .all(.circular(14)),
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    const Icon(Icons.playlist_play, size: 24),
                    Expanded(
                      child: Text(
                        videoDetailController.watchLaterTitle,
                        style: TextStyle(
                          color: colorScheme.onSecondaryContainer,
                          fontWeight: .bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_up_rounded, size: 26),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return KeepAliveWrapper(child: child);
  }

  Widget get seasonPanel {
    if (videoDetailController.isUgc) return ugcSeasonPanel;
    return pgcSeasonPanel;
  }

  Widget get pgcSeasonPanel {
    Widget child = EpisodePanel(
      type: .pgc,
      isSidePanel: true,
      enableSlide: false,
      introController: introController,
    );
    if (pgcIntroController.pgcItem.hasSeasons) {
      child = Column(
        children: [
          Padding(
            padding: const .only(left: 12, top: 8, right: 12),
            child: Builder(
              builder: (context) {
                return pgc.SeasonPanel(
                  pgcController: pgcIntroController,
                  onSeasonChanged: () {
                    if (context.mounted) (context as Element).markNeedsBuild();
                    final introState = videoIntroKey.currentState;
                    if (introState != null && introState.mounted) {
                      introState.setState(() {});
                    }
                  },
                );
              },
            ),
          ),
          Expanded(child: child),
        ],
      );
    }
    return KeepAliveWrapper(child: child);
  }

  Widget get ugcSeasonPanel {
    final videoDetail = ugcIntroController.videoDetail.rawValue;
    return KeepAliveWrapper(
      child: Column(
        children: [
          if (videoDetail.hasParts)
            if (videoDetail.ugcSeason != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: PagePanel(
                  showList: false,
                  showEpisodes: showEpisodes,
                  ugcIntroController: ugcIntroController,
                ),
              )
            else
              Expanded(
                child: EpisodePanel(
                  type: .part,
                  isSidePanel: true,
                  enableSlide: false,
                  onReverse: () => onReversePlay(isSeason: false),
                  introController: introController,
                ),
              ),
          if (videoDetail.ugcSeason != null) ...[
            if (videoDetail.hasParts) ...[
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.1),
              ),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ugc.SeasonPanel(
                canTap: false,
                showEpisodes: showEpisodes,
                ugcIntroController: ugcIntroController,
              ),
            ),
            Expanded(
              child: EpisodePanel(
                type: .season,
                isSidePanel: true,
                enableSlide: false,
                onReverse: () => onReversePlay(isSeason: true),
                introController: introController,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget videoReplyPanel({bool isNested = false}) => VideoReplyPanel(
    key: videoReplyPanelKey,
    isNested: isNested,
    heroTag: heroTag,
  );

  Future<void> _showTvDanmakuSettings() async {
    if (!mounted || _tvDanmakuOpen) return;
    final header = videoDetailController.headerCtrKey.currentState;
    if (header is! HeaderControlState) {
      tvFocusPlayer();
      return;
    }
    _tvDanmakuOpen = true;
    // 与评论弹层相同：等退场完成再清标志/回焦，避免退场期间重复打开；
    // 弹层是独立路由，返回只关弹层，不会触发全屏 PopScope。
    final pageRoute = ModalRoute.of(context);
    try {
      final route = header.showSetDanmaku(waitForTransition: true);
      if (route != null) await route;
    } catch (e) {
      if (kDebugMode) debugPrint('show tv danmaku settings failed: $e');
    } finally {
      _tvDanmakuOpen = false;
      if (mounted && (pageRoute == null || pageRoute.isCurrent)) {
        final controls = tvControlsKey.currentState;
        if (controls == null || !controls.refocusDanmaku()) {
          tvFocusPlayer();
        }
      }
    }
  }

  Future<void> _showTvComments() async {
    if (!mounted || !videoDetailController.showReply || _tvCommentsOpen) return;
    _tvCommentsOpen = true;
    // 先保存本页路由，await 回来后不再用可能已失效的 context 去查路由。
    // 评论弹层等退场动画真正结束才清标志、回焦；默认的 popped 在 didPop 就完成，
    // 若立刻重开会复用同一个 VideoReplyController.scrollController 并叠出第二个列表。
    final pageRoute = ModalRoute.of(context);
    try {
      final panel = TvVideoReplyPanel(child: videoReplyPanel());
      final route = PageUtils.showVideoBottomSheet(
        context,
        waitForTransition: true,
        child: Theme(data: theme, child: panel),
      );
      if (route != null) await route;
    } finally {
      _tvCommentsOpen = false;
      if (mounted && pageRoute?.isCurrent == true) {
        final button = _tvCommentFocus.context;
        if (button == null || !button.mounted) {
          tvFocusPlayer();
        } else {
          _tvCommentFocus.requestFocus();
          Scrollable.ensureVisible(button);
        }
      }
    }
  }

  Widget? get _tvCommentButton => videoDetailController.showReply
      ? Obx(() {
          final count = _videoReplyController.count.value;
          return TvVideoAction(
            focusNode: _tvCommentFocus,
            label: '评论',
            detail: count < 0 ? null : NumUtils.numFormat(count),
            onPressed: _showTvComments,
          );
        })
      : null;

  // ai总结
  void showAiBottomSheet() {
    videoDetailController.childKey.currentState?.showBottomSheet(
      constraints: const BoxConstraints(),
      (context) =>
          AiConclusionPanel(item: ugcIntroController.aiConclusionResult!),
    );
  }

  void showIntroDetail(
    PgcInfoModel videoDetail,
    List<VideoTagItem>? videoTags,
  ) {
    videoDetailController.childKey.currentState?.showBottomSheet(
      constraints: const BoxConstraints(),
      (context) => PgcIntroPanel(
        item: videoDetail,
        videoTags: videoTags,
      ),
    );
  }

  void showEpisodes({EpisodeType? type, PgcEpisodeType? episodeType}) {
    if (type == null) {
      videoDetailController.showMediaListPanel(context);
      return;
    }
    // 电视端统一走模态弹层：返回键能原生关闭，也便于 TvPanelFocusShell 接管按键
    final isModal =
        isFullScreen ||
        videoDetailController.showVideoSheet ||
        PlatformUtils.isTv;
    final panel = EpisodePanel(
      type: type,
      episodeType: episodeType,
      isSidePanel: false,
      enableSlide: !isModal,
      onReverse: () => onReversePlay(isSeason: type == .season),
      introController: introController,
    );
    // 电视端：包一层遥控器外壳 —— 打开后焦点收进弹层、方向键翻动、返回键关闭
    final child = PlatformUtils.isTv
        ? TvPanelFocusShell(
            onClose: () => Navigator.of(context).maybePop(),
            child: panel,
          )
        : panel;
    if (isModal) {
      PageUtils.showVideoBottomSheet(context, child: child);
    } else {
      videoDetailController.childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => child,
      );
    }
  }

  void onReversePlay({required bool isSeason}) {
    if (isSeason && videoDetailController.isPlayAll) {
      SmartDialog.showToast('当前为播放全部，合集不支持倒序');
      return;
    }

    final videoDetail = ugcIntroController.videoDetail.value;

    void updateIndex() {
      ugcIntroController.updateIndex(data: videoDetail, force: true);
    }

    if (isSeason) {
      if (!videoDetail.hasSeason) return;
      // reverse season
      final section =
          videoDetail.ugcSeason!.sections![ugcIntroController.sectionIndex];
      section
        ..isReversed = !section.isReversed
        ..episodes = section.episodes!.reversed.toList();

      if (!videoDetailController.plPlayerController.reverseFromFirst) {
        // keep current episode
        updateIndex();
      } else {
        // switch to first episode
        final episode = section.episodes!.first;
        if (episode.cid != videoDetailController.cid.value) {
          ugcIntroController.onChangeEpisode(episode);
        } else {
          updateIndex();
        }
      }
    } else {
      if (!videoDetail.hasParts) return;
      // reverse part
      videoDetail
        ..isPageReversed = !videoDetail.isPageReversed
        ..pages = videoDetail.pages!.reversed.toList();
      if (!videoDetailController.plPlayerController.reverseFromFirst) {
        // keep current episode
        updateIndex();
      } else {
        // switch to first episode
        final episode = videoDetail.pages!.first;
        if (episode.cid != videoDetailController.cid.value) {
          ugcIntroController.onChangeEpisode(episode);
        } else {
          updateIndex();
        }
      }
    }
  }

  void showViewPoints() {
    if (isFullScreen || videoDetailController.showVideoSheet) {
      final child = ViewPointsPage(
        enableSlide: false,
        videoDetailController: videoDetailController,
        plPlayerController: plPlayerController,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: videoDetailController.plPlayerController.darkVideoPage
            ? Theme(data: theme, child: child)
            : child,
      );
    } else {
      videoDetailController.childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => ViewPointsPage(
          videoDetailController: videoDetailController,
          plPlayerController: plPlayerController,
        ),
      );
    }
  }

  void onShowMemberPage(int? mid) {
    videoDetailController.childKey.currentState?.showBottomSheet(
      constraints: const BoxConstraints(),
      dragHeight: 100,
      (context) {
        return HorizontalMemberPage(
          mid: mid,
          videoDetailController: videoDetailController,
          ugcIntroController: ugcIntroController,
        );
      },
    );
  }
}
