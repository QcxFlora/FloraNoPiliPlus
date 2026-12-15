import 'dart:async';

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_focus_indicator.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart'
    show isPlayerBackKey;
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

/// 电视端覆盖控制层。
///
/// 交互设计：
/// - 遥控器任意有效按键 -> [show]：只呼出、不抢焦点，4 秒无操作自动隐藏；
/// - 菜单键 -> [toggleAndFocus]：呼出并把焦点移入本层（默认中心播放/暂停），
///   中心是纯图标的播放/暂停，底栏固定为选集、清晰度、弹幕设置；
/// - 全屏已加载播放中收到真实 `.paused` 事件（OK/媒体键/鼠标暂停），或挂载时
///   已处于全屏已加载的暂停态 -> 自动呼出并把中心播放/暂停设为焦点；暂停期间
///   常驻，状态回到 playing 后再按 4 秒自动隐藏并把焦点还给播放器；
/// - 中心焦点左右：实际调用 `onBackward` / `onForward` 调整进度；向上留在中心，
///   向下进底栏；底栏向上回中心；区间内左右移动并环绕；
/// - 所有方向键 / OK 都由本层消费，不会漏给祖先 PlayerFocus；
/// - 菜单键收起并把焦点还给呼出前的节点。Back 在全屏时同时退出全屏。
///
/// 真实焦点由每个按钮自己的 [FocusNode] 承载，绝不用假的下标模拟选中态。
/// 视觉按 Rhine 规范：直角、1px 细线、不透明主题面板、小图标 + 中文横排；
/// 品牌强调色只给焦点/状态，不再画大透黑圆角面板或堆叠大图标。
/// 动作键通过 [TvPressWrapper] 按下只做 0.98 缩放，松手才触发一次。
class TvPlayerControls extends StatefulWidget {
  const TvPlayerControls({
    super.key,
    required this.controller,
    this.onEpisodes,
    this.onQuality,
    this.onDanmakuSettings,
  });

  final PlPlayerController controller;

  /// 选集
  final VoidCallback? onEpisodes;

  /// 清晰度
  final VoidCallback? onQuality;

  /// 弹幕设置：由视频页接到原真实入口
  /// `(headerCtrKey.currentState as HeaderControlState?)?.showSetDanmaku()`，
  /// 并在弹层完全关闭后调用 [TvPlayerControlsState.refocusDanmaku] 回到本项。
  final VoidCallback? onDanmakuSettings;

  @override
  State<TvPlayerControls> createState() => TvPlayerControlsState();
}

enum _TvZone { center, bottom }

class TvPlayerControlsState extends State<TvPlayerControls> {
  static const Duration _autoHideAfter = Duration(seconds: 4);
  static const Duration _seekStep = Duration(seconds: 10);
  static const Duration _seekCooldown = Duration(milliseconds: 200);
  // Bottom order: episodes, quality, danmaku.
  static const int _danmakuBottomIndex = 2;

  /// 非聚焦的焦点作用域节点：只用来收拢焦点变化与按键分发。
  final FocusNode _scopeFocus = FocusNode(
    debugLabel: 'tvPlayerControlsScope',
    canRequestFocus: false,
  );
  final FocusNode _centerFocus = TvSelfManagedFocusNode(
    debugLabel: 'tvPlayerControlsCenter',
  )..canRequestFocus = false;
  // Bottom order: episodes, quality, danmaku.
  final List<FocusNode> _bottomFocus = List<FocusNode>.generate(
    3,
    (i) =>
        TvSelfManagedFocusNode(debugLabel: 'tvPlayerControlsBottom$i')
          ..canRequestFocus = false,
  );

  late final List<VoidCallback> _bottomFocusListeners;

  FocusNode? _previousFocus;
  Timer? _hideTimer;
  Timer? _refreshTimer;
  Timer? _backSeekCooldown;
  Timer? _forwardSeekCooldown;
  int _hideToken = 0;
  int _lastBottomIndex = 0;
  bool _visible = false;

  /// 已观察到的最后一个播放状态。只把 playing -> paused 视为一次新的
  /// 暂停事件，避免面板/菜单收起后因状态刷新反复抢焦点。
  PlayerStatus? _lastStatus;

  PlPlayerController? _attachedStatusController;
  StreamSubscription<bool>? _fullScreenSub;
  StreamSubscription<bool>? _controlsLockSub;
  StreamSubscription<DataStatus>? _dataStatusSub;

  bool get _isFullScreen => widget.controller.isFullScreen.value;

  PlayerStatus get _status => widget.controller.playerStatus;

  @override
  void initState() {
    super.initState();
    _scopeFocus.addListener(_onScopeFocusChange);
    _bottomFocusListeners = [
      for (var i = 0; i < _bottomFocus.length; i++)
        () {
          if (_bottomFocus[i].hasFocus) {
            _lastBottomIndex = i;
          }
        },
    ];
    for (var i = 0; i < _bottomFocus.length; i++) {
      _bottomFocus[i].addListener(_bottomFocusListeners[i]);
    }
    _bindPlayerState();
  }

  @override
  void didUpdateWidget(TvPlayerControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _unbindPlayerState();
      _bindPlayerState();
    }
  }

  @override
  void dispose() {
    _cancelTimers();
    _unbindPlayerState();
    _scopeFocus.removeListener(_onScopeFocusChange);
    for (var i = 0; i < _bottomFocus.length; i++) {
      _bottomFocus[i].removeListener(_bottomFocusListeners[i]);
      _bottomFocus[i].dispose();
    }
    _centerFocus.dispose();
    _scopeFocus.dispose();
    super.dispose();
  }

  void _bindPlayerState() {
    _lastStatus = _status;
    _attachedStatusController = widget.controller;
    widget.controller.addStatusLister(_handleStatus);
    _fullScreenSub = widget.controller.isFullScreen.listen(
      (_) => _onFullScreenChanged(),
    );
    _controlsLockSub = widget.controller.controlsLock.listen(
      (_) => _onControlsLockChanged(),
    );
    // controller teardown 会清空 status listener；同一 controller 重建媒体后
    // 重新挂一次（Set 语义，重复注册无副作用）。
    _dataStatusSub = widget.controller.dataStatus.listen(_onDataStatusChanged);
    _showPausedAfterFocusSettles();
  }

  void _unbindPlayerState() {
    _attachedStatusController?.removeStatusLister(_handleStatus);
    _attachedStatusController = null;
    _fullScreenSub?.cancel();
    _fullScreenSub = null;
    _controlsLockSub?.cancel();
    _controlsLockSub = null;
    _dataStatusSub?.cancel();
    _dataStatusSub = null;
  }

  void _readdStatusListener() {
    final controller = _attachedStatusController;
    if (controller == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_attachedStatusController, controller)) return;
      controller.addStatusLister(_handleStatus);
    });
  }

  void _showPausedAfterFocusSettles() {
    final controller = _attachedStatusController;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_attachedStatusController, controller)) return;
      FocusManager.instance.applyFocusChangesIfNeeded();
      if (mounted) _autoEnterOnPause(_status);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _onDataStatusChanged(DataStatus status) {
    if (!mounted) return;
    _readdStatusListener();
    if (status == DataStatus.loaded) {
      if (_visible) {
        _restartTimers();
      } else {
        _showPausedAfterFocusSettles();
      }
      return;
    }
    if (!_visible) return;
    if (_isFullScreen && _status.isPaused) {
      // 媒体未加载（重新打开/切换中）的暂停态不保留暂停覆盖层。
      _collapse();
    } else {
      _restartTimers();
    }
  }

  void _handleStatus(PlayerStatus status) {
    if (!mounted) return;
    final previous = _lastStatus;
    _lastStatus = status;
    if (_visible && previous != status) setState(() {});
    if (status.isPlaying) {
      // 暂停时自动呼出的覆盖层恢复播放后回到正常的 4 秒隐藏节奏。
      if (_visible) _restartTimers(status: status);
      return;
    }
    if (!status.isPaused) return;
    if (previous == null || !previous.isPlaying) return;
    _autoEnterOnPause(status);
  }

  void _onFullScreenChanged() {
    if (!mounted) return;
    if (!_isFullScreen && _visible) {
      _collapse();
      return;
    }
    if (_isFullScreen && _visible) {
      _setFocusable(true);
      _restartTimers();
    }
    setState(() {});
    if (_isFullScreen && !_visible) _showPausedAfterFocusSettles();
  }

  void _onControlsLockChanged() {
    if (!mounted) return;
    if (widget.controller.controlsLock.value) {
      if (_visible) {
        // 控件锁打开时不保留覆盖层，也不参与后续自动呼出。
        _collapse();
      }
      return;
    }
    if (!_visible) _showPausedAfterFocusSettles();
  }

  /// 全屏已加载播放真正进入暂停后，自动呼出覆盖层并把焦点放到中心。
  ///
  /// 仅在页面仍是当前路由、当前焦点属于本播放器局部时执行；弹幕/选集/
  /// 对话框等弹层持有焦点，或焦点在右栏/评论列表时不抢。
  void _autoEnterOnPause(PlayerStatus status) {
    if (!_shouldAutoPresentPause(status)) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    if (!_isFocusLocalToPlayer()) return;
    if (_visible && _scopeFocus.hasFocus) {
      // 用户已经在本层内，只保证暂停期间不被 4 秒定时器收起。
      _restartTimers(status: status);
      return;
    }
    focusFirst();
  }

  bool get _isVideoLoaded =>
      widget.controller.dataStatus.value == DataStatus.loaded;

  bool _shouldAutoPresentPause(PlayerStatus status) {
    final controller = widget.controller;
    return controller.isFullScreen.value &&
        !controller.isExitingFullScreenOnBack &&
        !controller.controlsLock.value &&
        status.isPaused &&
        _isVideoLoaded;
  }

  /// 当前焦点是否在本播放器局部：焦点节点是覆盖层的祖先（PlayerFocus），
  /// 或就在覆盖层内部。右栏、弹层、别的页面都不满足。
  bool _isFocusLocalToPlayer() {
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null ||
        identical(primary, FocusManager.instance.rootScope)) {
      // 尚无明确焦点时（挂载首帧）允许接管到中心。
      return true;
    }
    final focusContext = primary.context;
    if (focusContext == null) return true;
    if (identical(focusContext, context)) return true;
    var focusIsAncestor = false;
    (context as Element).visitAncestorElements((element) {
      if (identical(element, focusContext)) {
        focusIsAncestor = true;
        return false;
      }
      return true;
    });
    if (focusIsAncestor) return true;
    var focusIsInside = false;
    focusContext.visitAncestorElements((element) {
      if (identical(element, context)) {
        focusIsInside = true;
        return false;
      }
      return true;
    });
    return focusIsInside;
  }

  void _onScopeFocusChange() {
    if (!mounted) return;
    if (_visible && !_scopeFocus.hasFocus) {
      // 焦点被别处抢走（弹出面板等），直接收起，但不要回抢焦点
      _collapse(restoreFocus: false);
    }
  }

  /// 呼出控制层（不抢焦点）
  void show() {
    if (!mounted || widget.controller.controlsLock.value) return;
    if (!_visible) {
      setState(() => _visible = true);
      _setFocusable(true);
    }
    _restartTimers();
  }

  /// 呼出并让焦点进入控制层中心（菜单键）
  void focusFirst() {
    if (!mounted || widget.controller.controlsLock.value) return;
    final currentFocus = FocusManager.instance.primaryFocus;
    if (currentFocus != null &&
        !_scopeFocus.hasFocus &&
        !_isControlNode(currentFocus)) {
      _previousFocus = currentFocus;
    }
    if (!_visible) {
      setState(() => _visible = true);
      _setFocusable(true);
    }
    _restartTimers();
    _requestFocus(_centerFocus);
  }

  /// 菜单键：展开/收起控制层
  void toggleAndFocus() {
    if (_visible && _scopeFocus.hasFocus) {
      _collapse();
    } else {
      focusFirst();
    }
  }

  /// 弹幕设置弹层关闭后回焦底栏同一项「弹幕设置」。
  ///
  /// 返回 false 表示控制层不可用（已挂载但控件锁打开/当前不是视频页路由），
  /// 调用方应回退到播放器焦点，避免焦点悬空。
  bool refocusDanmaku() {
    if (!mounted || widget.controller.controlsLock.value) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (!_visible) {
      setState(() => _visible = true);
      _setFocusable(true);
    }
    _lastBottomIndex = _danmakuBottomIndex;
    _restartTimers();
    _requestFocus(_bottomFocus[_danmakuBottomIndex]);
    return true;
  }

  bool _isControlNode(FocusNode node) =>
      node == _centerFocus || _bottomFocus.contains(node);

  void _setFocusable(bool value) {
    _centerFocus.canRequestFocus = value;
    for (var i = 0; i < _bottomFocus.length; i++) {
      _bottomFocus[i].canRequestFocus = value;
    }
  }

  void _restartTimers({PlayerStatus? status}) {
    if (!mounted || !_visible) return;
    _hideToken++;
    final token = _hideToken;
    _hideTimer?.cancel();
    _hideTimer = null;
    // 全屏暂停时覆盖层常驻：用户正是通过这里恢复播放，
    // 不能 4 秒后自己消失。恢复 playing 后会再次走到这里重新计时。
    if (!_isPausedFullScreen(status ?? _status)) {
      _hideTimer = Timer(_autoHideAfter, () {
        if (!mounted || !_visible || token != _hideToken) return;
        _collapse();
      });
    }
    // playerStatus 不是可监听对象，展示期间定时刷新，保证播放/暂停图标正确
    _refreshTimer ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted || !_visible) return;
      setState(() {});
    });
  }

  bool _isPausedFullScreen(PlayerStatus status) =>
      widget.controller.isFullScreen.value &&
      status.isPaused &&
      !widget.controller.controlsLock.value &&
      _isVideoLoaded;

  void _cancelTimers() {
    _hideToken++;
    _hideTimer?.cancel();
    _hideTimer = null;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _backSeekCooldown?.cancel();
    _backSeekCooldown = null;
    _forwardSeekCooldown?.cancel();
    _forwardSeekCooldown = null;
  }

  void _collapse({bool restoreFocus = true}) {
    if (!mounted) return;
    _cancelTimers();
    final wasVisible = _visible;
    final hadFocus = _scopeFocus.hasFocus;
    if (wasVisible) {
      _lastBottomIndex = 0;
      setState(() => _visible = false);
    }
    _setFocusable(false);
    if (hadFocus) {
      final primary = FocusManager.instance.primaryFocus;
      if (primary != null && _isControlNode(primary)) {
        primary.unfocus();
      }
    }
    if (restoreFocus && hadFocus) {
      final previous = _previousFocus;
      _previousFocus = null;
      // 把焦点还给播放器，否则方向键/OK 会落到页面上的其它控件
      if (previous != null && previous.context != null) {
        previous.requestFocus();
      }
    }
  }

  bool _isActivateKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.space ||
      key == LogicalKeyboardKey.gameButtonA;

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final isDown = event is KeyDownEvent;

    if (_isActivateKey(key)) {
      // 动作键由按钮外层的短按 TvPressWrapper 在松手时触发；这里只统一消费
      // 按下/重复/松开，避免重复触发，也绝不让它漏给祖先 PlayerFocus。
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (isDown) _moveAndTouch(TraversalDirection.left);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (isDown) _moveAndTouch(TraversalDirection.right);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (isDown) _moveAndTouch(TraversalDirection.up);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (isDown) _moveAndTouch(TraversalDirection.down);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.contextMenu) {
      if (isDown) _collapse();
      return KeyEventResult.handled;
    }
    if (isPlayerBackKey(key)) {
      if (isDown) {
        _collapse();
        widget.controller.exitFullScreenOnBack();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      if (isDown) {
        _togglePlayPause();
        _restartTimers();
      }
      return KeyEventResult.handled;
    }
    // 其余按键不消费，交给祖先节点 PlayerFocus 继续处理
    return KeyEventResult.ignored;
  }

  void _moveAndTouch(TraversalDirection direction) {
    _handleDirection(direction);
    _restartTimers();
  }

  void _activateAndTouch() {
    _activateFocused();
    if (_visible) _restartTimers();
  }

  void _handleDirection(TraversalDirection direction) {
    final zone = _zoneOf(FocusManager.instance.primaryFocus);
    if (direction == TraversalDirection.left) {
      _handleHorizontal(zone, -1);
    } else if (direction == TraversalDirection.right) {
      _handleHorizontal(zone, 1);
    } else if (direction == TraversalDirection.up) {
      _handleUp(zone);
    } else if (direction == TraversalDirection.down) {
      _handleDown(zone);
    }
  }

  _TvZone _zoneOf(FocusNode? node) {
    if (node != null && _bottomFocus.contains(node)) return _TvZone.bottom;
    return _TvZone.center;
  }

  void _handleHorizontal(_TvZone zone, int delta) {
    switch (zone) {
      case _TvZone.center:
        // 中心左右真正调进度；节流避免连发/抖动造成多次 seek。
        _seekBy(forward: delta > 0);
      case _TvZone.bottom:
        final length = _bottomFocus.length;
        var index = _bottomFocus.indexWhere((node) => node.hasFocus);
        if (index < 0 || index >= length) {
          index = _lastBottomIndex.clamp(0, length - 1);
        }
        final next = (index + delta) % length;
        _lastBottomIndex = next;
        _requestFocus(_bottomFocus[next]);
    }
  }

  void _handleUp(_TvZone zone) {
    switch (zone) {
      case _TvZone.center:
        // 顶区已移除；中心向上留在中心，不漏给 PlayerFocus。
        _requestFocus(_centerFocus);
      case _TvZone.bottom:
        _requestFocus(_centerFocus);
    }
  }

  void _handleDown(_TvZone zone) {
    switch (zone) {
      case _TvZone.center:
        final index = _lastBottomIndex.clamp(0, _bottomFocus.length - 1);
        _requestFocus(_bottomFocus[index]);
      case _TvZone.bottom:
        // 已在底栏，消费按键保持焦点不动。
        break;
    }
  }

  void _requestFocus(FocusNode node) {
    if (!mounted || !_visible) return;
    if (!_scopeFocus.hasFocus) {
      // 从播放器/页面进入控制层时记住来源，收起后把焦点还回去。
      final current = FocusManager.instance.primaryFocus;
      if (current != null && !_isControlNode(current)) {
        _previousFocus = current;
      }
    }
    final bottomIndex = _bottomFocus.indexOf(node);
    if (bottomIndex >= 0) _lastBottomIndex = bottomIndex;
    if (!node.canRequestFocus) node.canRequestFocus = true;
    node.requestFocus();
  }

  void _seekBy({required bool forward}) {
    final ctr = widget.controller;
    if (ctr.isLive) return;
    if (forward) {
      if (_forwardSeekCooldown != null) return;
      _forwardSeekCooldown = Timer(_seekCooldown, () {
        _forwardSeekCooldown = null;
      });
      ctr.onForward(_seekStep);
    } else {
      if (_backSeekCooldown != null) return;
      _backSeekCooldown = Timer(_seekCooldown, () {
        _backSeekCooldown = null;
      });
      ctr.onBackward(_seekStep);
    }
  }

  void _togglePlayPause() {
    unawaited(widget.controller.onDoubleTapCenter());
    if (mounted) setState(() {});
  }

  void _activateFocused() {
    final node = FocusManager.instance.primaryFocus;
    if (node == null || !_isControlNode(node)) return;
    _activateNode(node);
  }

  void _activateNode(FocusNode node) {
    if (!_visible) return;
    if (node == _centerFocus) {
      _togglePlayPause();
    } else {
      final index = _bottomFocus.indexOf(node);
      if (index < 0) return;
      final actions = _buildBottomActions();
      if (index < actions.length) actions[index].onTap();
    }
  }

  _TvAction _buildCenterAction() {
    final isPlaying = _status.isPlaying;
    return _TvAction(
      id: 'center',
      icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
      label: isPlaying ? '暂停' : '继续播放',
      onTap: _togglePlayPause,
    );
  }

  List<_TvAction> _buildBottomActions() {
    return <_TvAction>[
      _TvAction(
        id: 'episodes',
        icon: Icons.video_library_rounded,
        label: '选集',
        onTap: () {
          // 选集可能打开模态弹层，也可能只是切换；两种情况都先回焦播放器。
          _collapse();
          widget.onEpisodes?.call();
        },
      ),
      _TvAction(
        id: 'quality',
        icon: Icons.high_quality_rounded,
        label: '清晰度',
        onTap: () {
          // 电视端的清晰度是一键循环，不弹层：收起后必须把焦点还给播放器，
          // 否则下一次 OK/方向键没有落点。
          _collapse();
          widget.onQuality?.call();
        },
      ),
      _TvAction(
        id: 'danmaku',
        icon: Icons.tune_rounded,
        label: '弹幕设置',
        onTap: () {
          // 先收起控制层并让出焦点，再由视频页打开真实弹幕设置弹层；
          // 弹层关闭后视频页会调用 [refocusDanmaku] 把焦点还给本项。
          _collapse();
          widget.onDanmakuSettings?.call();
        },
      ),
    ];
  }

  void _handleTap(FocusNode node) {
    if (!_visible) return;
    _requestFocus(node);
    _activateNode(node);
    if (_visible) _restartTimers();
  }

  @override
  Widget build(BuildContext context) {
    final centerAction = _buildCenterAction();
    final bottomActions = _buildBottomActions();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return IgnorePointer(
      key: const ValueKey('tv-player-controls-root'),
      ignoring: !_visible,
      child: AnimatedOpacity(
        key: const ValueKey('tv-player-controls-opacity'),
        opacity: _visible ? 1 : 0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
        child: Focus(
          focusNode: _scopeFocus,
          canRequestFocus: false,
          onKeyEvent: _onKeyEvent,
          child: Actions(
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  _activateAndTouch();
                  return null;
                },
              ),
              ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                onInvoke: (_) {
                  _activateAndTouch();
                  return null;
                },
              ),
              DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
                onInvoke: (intent) {
                  _moveAndTouch(intent.direction);
                  return null;
                },
              ),
            },
            child: LayoutBuilder(
              builder: (context, constraints) {
                final dense = constraints.maxHeight < 300;
                final compact = dense || constraints.maxWidth < 480;
                final bottomInset = dense ? FloraTokens.sp1 : FloraTokens.sp5;
                final sideInset = compact ? FloraTokens.sp2 : FloraTokens.sp5;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Align(
                      alignment: Alignment.center,
                      child: _TvActionButton(
                        key: ValueKey('tv-controls-${centerAction.id}'),
                        action: centerAction,
                        focusNode: _centerFocus,
                        visible: _visible,
                        compact: compact,
                        variant: _TvActionVariant.center,
                        onTap: () => _handleTap(_centerFocus),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: sideInset,
                          right: sideInset,
                          bottom: bottomInset,
                        ),
                        child: _TvHudSurface(
                          key: const ValueKey('tv-controls-bottom-hud'),
                          compact: compact,
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: compact ? 2 : FloraTokens.sp1,
                            runSpacing: compact ? 2 : FloraTokens.sp1,
                            children: [
                              for (var i = 0; i < bottomActions.length; i++)
                                _TvActionButton(
                                  key: ValueKey(
                                    'tv-controls-${bottomActions[i].id}',
                                  ),
                                  action: bottomActions[i],
                                  focusNode: _bottomFocus[i],
                                  visible: _visible,
                                  compact: compact,
                                  variant: _TvActionVariant.bottom,
                                  onTap: () => _handleTap(_bottomFocus[i]),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

enum _TvActionVariant { center, bottom }

class _TvHudSurface extends StatelessWidget {
  const _TvHudSurface({super.key, required this.compact, required this.child});

  final bool compact;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Container(
      padding: EdgeInsets.all(compact ? 2 : FloraTokens.sp1),
      decoration: BoxDecoration(
        color: FloraTokens.panel(scheme),
        border: Border.all(
          color: FloraTokens.line(scheme),
          width: FloraTokens.hairline,
        ),
      ),
      child: child,
    );
  }
}

class _TvAction {
  const _TvAction({
    required this.id,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String id;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _TvActionButton extends StatelessWidget {
  const _TvActionButton({
    super.key,
    required this.action,
    required this.focusNode,
    required this.visible,
    required this.compact,
    required this.variant,
    required this.onTap,
  });

  final _TvAction action;
  final FocusNode focusNode;
  final bool visible;
  final bool compact;
  final _TvActionVariant variant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final panel = FloraTokens.panel(scheme);
    final accent = FloraTokens.accent(scheme);
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final isCenter = variant == _TvActionVariant.center;
    final minHeight = compact ? 28.0 : 40.0;
    final horizontal = compact ? 6.0 : FloraTokens.sp3;
    final vertical = compact ? FloraTokens.sp1 : FloraTokens.sp2;
    final iconSize = compact ? 14.0 : FloraTokens.iconSize;
    final fontSize = compact
        ? FloraTokens.fontLabel
        : FloraTokens.fontContentSmall;
    final gap = compact ? FloraTokens.sp1 : FloraTokens.sp2;

    return TvPressWrapper(
      onShortPress: onTap,
      child: Focus(
        focusNode: focusNode,
        canRequestFocus: visible,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedBuilder(
            animation: focusNode,
            builder: (context, _) {
              final focused = visible && focusNode.hasFocus;
              if (isCenter) {
                // 中心只画图标：暂停态为醒目的白色/主题色三角，不放面板或文字。
                return Semantics(
                  button: true,
                  focused: focused,
                  label: action.label,
                  child: ExcludeSemantics(
                    child: SizedBox(
                      width: compact ? 64.0 : 112.0,
                      height: compact ? 64.0 : 112.0,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: focused ? accent : Colors.transparent,
                              width: FloraTokens.focusWidth,
                            ),
                          ),
                          child: Icon(
                            action.icon,
                            size: compact ? 40.0 : 64.0,
                            color: focused ? accent : Colors.white,
                            shadows: const [
                              Shadow(
                                color: Color(0x99000000),
                                blurRadius: 12,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }
              final background = focused
                  ? Color.alphaBlend(accent.withValues(alpha: 0.14), panel)
                  : panel;
              final foreground = focused ? accent : scheme.onSurface;
              final iconColor = focused ? accent : FloraTokens.muted(scheme);
              final borderColor = focused ? accent : Colors.transparent;
              final labelStyle = Theme.of(context).textTheme.labelMedium
                  ?.copyWith(
                    fontSize: fontSize,
                    color: foreground,
                    fontWeight: focused ? FontWeight.w600 : FontWeight.w500,
                  );
              return Semantics(
                button: true,
                focused: focused,
                label: action.label,
                child: AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : FloraTokens.fast,
                  constraints: BoxConstraints(minHeight: minHeight),
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontal,
                    vertical: vertical,
                  ),
                  decoration: BoxDecoration(
                    color: background,
                    border: Border.all(
                      color: borderColor,
                      width: FloraTokens.focusWidth,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(action.icon, size: iconSize, color: iconColor),
                      SizedBox(width: gap),
                      Text(
                        action.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
