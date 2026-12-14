import 'dart:async';

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

/// 电视端覆盖控制层。
///
/// 交互设计：
/// - 遥控器任意有效按键 -> [show]：只呼出、不抢焦点，4 秒无操作自动隐藏；
/// - 菜单键 -> [toggleAndFocus]：呼出并把焦点移入本层（默认中心播放/暂停），
///   顶区只有「弹幕设置」，中心是播放/暂停，底区是功能区；
/// - 全屏播放中收到真实 `.paused` 事件（OK/媒体键/鼠标暂停）-> 自动呼出并
///   把中心播放/暂停设为焦点；暂停期间常驻，状态回到 playing 后再按 4 秒
///   自动隐藏并把焦点还给播放器；
/// - 中心焦点左右：实际调用 `onBackward` / `onForward` 调整进度，上下进顶/底区；
/// - 顶区 ArrowDown 回中心，底区 ArrowUp 回中心；区内左右移动；
/// - 所有方向键 / OK 都由本层消费，不会漏给祖先 PlayerFocus；
/// - 菜单键 / Back 收起并把焦点还给呼出前的节点。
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
    this.debugOnBackward,
    this.debugOnForward,
    this.debugOnTogglePlay,
    this.debugOnToggleFullScreen,
    this.debugStatusListenable,
  });

  final PlPlayerController controller;

  /// 选集
  final VoidCallback? onEpisodes;

  /// 清晰度
  final VoidCallback? onQuality;

  /// 弹幕设置：由视频页接到原真实入口
  /// `(headerCtrKey.currentState as HeaderControlState?)?.showSetDanmaku()`。
  final VoidCallback? onDanmakuSettings;

  /// 仅测试替身：不传时一律调用 [controller] 的真实方法。
  @visibleForTesting
  final ValueChanged<Duration>? debugOnBackward;

  @visibleForTesting
  final ValueChanged<Duration>? debugOnForward;

  @visibleForTesting
  final VoidCallback? debugOnTogglePlay;

  @visibleForTesting
  final ValueChanged<bool>? debugOnToggleFullScreen;

  /// 仅测试替身：可控的播放状态源。
  ///
  /// 不传时观察 [controller] 的真实 status listener（媒体 `.paused` /
  /// `.playing` 事件）。传了就不再注册 controller listener，测试可以在
  /// 不接触真实媒体硬件的情况下驱动 paused/playing 转换。
  @visibleForTesting
  final ValueListenable<PlayerStatus>? debugStatusListenable;

  @override
  State<TvPlayerControls> createState() => TvPlayerControlsState();
}

enum _TvZone { top, center, bottom }

class TvPlayerControlsState extends State<TvPlayerControls> {
  static const Duration _autoHideAfter = Duration(seconds: 4);
  static const Duration _seekStep = Duration(seconds: 10);
  static const Duration _seekCooldown = Duration(milliseconds: 200);

  /// 非聚焦的焦点作用域节点：只用来收拢焦点变化与按键分发。
  final FocusNode _scopeFocus = FocusNode(
    debugLabel: 'tvPlayerControlsScope',
    canRequestFocus: false,
  );
  final FocusNode _danmakuFocus = FocusNode(
    debugLabel: 'tvPlayerControlsDanmaku',
    canRequestFocus: false,
  );
  final FocusNode _centerFocus = FocusNode(
    debugLabel: 'tvPlayerControlsCenter',
    canRequestFocus: false,
  );
  final List<FocusNode> _bottomFocus = List<FocusNode>.generate(
    5,
    (i) => FocusNode(
      debugLabel: 'tvPlayerControlsBottom$i',
      canRequestFocus: false,
    ),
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

  ValueListenable<PlayerStatus>? _attachedStatusListenable;
  PlPlayerController? _attachedStatusController;
  StreamSubscription<bool>? _fullScreenSub;
  StreamSubscription<bool>? _controlsLockSub;
  StreamSubscription<DataStatus>? _dataStatusSub;

  PlayerStatus get _status =>
      widget.debugStatusListenable?.value ?? widget.controller.playerStatus;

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
    if (oldWidget.controller != widget.controller ||
        oldWidget.debugStatusListenable != widget.debugStatusListenable) {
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
    _danmakuFocus.dispose();
    _centerFocus.dispose();
    _scopeFocus.dispose();
    super.dispose();
  }

  /// 观察真实播放状态：controller 的 status listener + isFullScreen /
  /// controlsLock。Teardown、换 controller、换测试状态源都必须解绑。
  void _bindPlayerState() {
    _lastStatus = _status;
    final statusListenable = widget.debugStatusListenable;
    if (statusListenable != null) {
      _attachedStatusListenable = statusListenable;
      statusListenable.addListener(_onStatusSourceChanged);
    } else {
      _attachedStatusController = widget.controller;
      widget.controller.addStatusLister(_onControllerStatusChanged);
    }
    _fullScreenSub = widget.controller.isFullScreen.listen(
      (_) => _onFullScreenChanged(),
    );
    _controlsLockSub = widget.controller.controlsLock.listen(
      (_) => _onControlsLockChanged(),
    );
    // controller teardown 会清空 status listener；同一 controller 重建媒体后
    // 重新挂一次（Set 语义，重复注册无副作用）。
    _dataStatusSub = widget.controller.dataStatus.listen(
      (_) => _readdStatusListener(),
    );
  }

  void _unbindPlayerState() {
    _attachedStatusListenable?.removeListener(_onStatusSourceChanged);
    _attachedStatusListenable = null;
    _attachedStatusController?.removeStatusLister(_onControllerStatusChanged);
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
      controller.addStatusLister(_onControllerStatusChanged);
    });
  }

  void _onStatusSourceChanged() => _handleStatus(_status);

  void _onControllerStatusChanged(PlayerStatus status) => _handleStatus(status);

  void _handleStatus(PlayerStatus status) {
    if (!mounted) return;
    final previous = _lastStatus;
    _lastStatus = status;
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
    if (!widget.controller.isFullScreen.value) {
      // 退出全屏后布局会 reparent；把覆盖层收起并回焦播放器，避免留下
      // 一个没有焦点的全屏覆盖层。
      if (_visible) _collapse();
    } else if (_visible) {
      _restartTimers();
    }
  }

  void _onControlsLockChanged() {
    if (!mounted) return;
    if (widget.controller.controlsLock.value && _visible) {
      // 控件锁打开时不保留覆盖层，也不参与后续自动呼出。
      _collapse();
    }
  }

  /// 全屏播放真正进入暂停后，自动呼出覆盖层并把焦点放到中心。
  ///
  /// 仅在页面仍是当前路由、当前焦点属于本播放器局部时执行；弹幕/选集/
  /// 对话框等弹层持有焦点，或焦点在右栏/评论列表时不抢。
  void _autoEnterOnPause(PlayerStatus status) {
    final controller = widget.controller;
    if (!controller.isFullScreen.value) return;
    if (controller.controlsLock.value) return;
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

  /// 当前焦点是否在本播放器局部：焦点节点是覆盖层的祖先（PlayerFocus），
  /// 或就在覆盖层内部。右栏、弹层、别的页面都不满足。
  bool _isFocusLocalToPlayer() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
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

  bool _isControlNode(FocusNode node) =>
      node == _danmakuFocus ||
      node == _centerFocus ||
      _bottomFocus.contains(node);

  void _setFocusable(bool value) {
    _danmakuFocus.canRequestFocus = value;
    _centerFocus.canRequestFocus = value;
    for (final node in _bottomFocus) {
      node.canRequestFocus = value;
    }
  }

  void _restartTimers({PlayerStatus? status}) {
    if (!mounted || !_visible) return;
    _hideToken++;
    final token = _hideToken;
    _hideTimer?.cancel();
    _hideTimer = null;
    // 全屏暂停时覆盖层常驻：用户正是通过这里的三分区来恢复播放，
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
      widget.controller.isFullScreen.value && status.isPaused;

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
    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.browserBack) {
      if (isDown) _collapse();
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
    if (node == _danmakuFocus) return _TvZone.top;
    if (node != null && _bottomFocus.contains(node)) return _TvZone.bottom;
    return _TvZone.center;
  }

  void _handleHorizontal(_TvZone zone, int delta) {
    switch (zone) {
      case _TvZone.center:
        // 中心左右真正调进度；节流避免连发/抖动造成多次 seek。
        _seekBy(forward: delta > 0);
      case _TvZone.top:
        // 顶区当前只有一个动作，保持在顶区，不让按键漏给 PlayerFocus。
        _requestFocus(_danmakuFocus);
      case _TvZone.bottom:
        final length = _bottomFocus.length;
        var index = _bottomFocus.indexWhere((node) => node.hasFocus);
        if (index < 0) index = _lastBottomIndex;
        var next = (index + delta) % length;
        if (next < 0) next += length;
        _lastBottomIndex = next;
        _requestFocus(_bottomFocus[next]);
    }
  }

  void _handleUp(_TvZone zone) {
    switch (zone) {
      case _TvZone.center:
        _requestFocus(_danmakuFocus);
      case _TvZone.top:
        // 已在顶区，消费按键保持焦点不动。
        break;
      case _TvZone.bottom:
        _requestFocus(_centerFocus);
    }
  }

  void _handleDown(_TvZone zone) {
    switch (zone) {
      case _TvZone.center:
        final index = _lastBottomIndex.clamp(0, _bottomFocus.length - 1);
        _requestFocus(_bottomFocus[index]);
      case _TvZone.top:
        _requestFocus(_centerFocus);
      case _TvZone.bottom:
        // 已在底区，消费按键保持焦点不动。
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
      (widget.debugOnForward ?? ctr.onForward)(_seekStep);
    } else {
      if (_backSeekCooldown != null) return;
      _backSeekCooldown = Timer(_seekCooldown, () {
        _backSeekCooldown = null;
      });
      (widget.debugOnBackward ?? ctr.onBackward)(_seekStep);
    }
  }

  void _togglePlayPause() {
    final debugToggle = widget.debugOnTogglePlay;
    if (debugToggle != null) {
      debugToggle();
    } else {
      unawaited(widget.controller.onDoubleTapCenter());
    }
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
    } else if (node == _danmakuFocus) {
      _buildTopActions().first.onTap();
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
      label: isPlaying ? '暂停' : '播放',
      onTap: _togglePlayPause,
    );
  }

  List<_TvAction> _buildTopActions() {
    return <_TvAction>[
      _TvAction(
        id: 'danmaku',
        icon: Icons.tune_rounded,
        label: '弹幕设置',
        onTap: () {
          // 先把焦点还给播放器再打开弹层：page route 会记住这个焦点，
          // 弹层关闭后 Flutter 的 route focus 恢复会回到播放器。
          // 若当前环境没有弹层（入口不可用），也保证焦点不丢。
          _collapse();
          widget.onDanmakuSettings?.call();
        },
      ),
    ];
  }

  List<_TvAction> _buildBottomActions() {
    final ctr = widget.controller;
    final isFullScreen = ctr.isFullScreen.value;
    return <_TvAction>[
      _TvAction(
        id: 'backward',
        icon: Icons.replay_10_rounded,
        label: '后退10秒',
        onTap: () => _seekBy(forward: false),
      ),
      _TvAction(
        id: 'forward',
        icon: Icons.forward_10_rounded,
        label: '前进10秒',
        onTap: () => _seekBy(forward: true),
      ),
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
        id: 'fullscreen',
        icon: isFullScreen
            ? Icons.fullscreen_exit_rounded
            : Icons.fullscreen_rounded,
        label: isFullScreen ? '退出全屏' : '全屏',
        onTap: () {
          final debugToggle = widget.debugOnToggleFullScreen;
          if (debugToggle != null) {
            debugToggle(!isFullScreen);
          } else {
            unawaited(ctr.triggerFullScreen(status: !isFullScreen));
          }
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
    final topActions = _buildTopActions();
    final bottomActions = _buildBottomActions();
    final reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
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
                final topInset = dense ? FloraTokens.sp1 : FloraTokens.sp5;
                final bottomInset = dense ? FloraTokens.sp1 : FloraTokens.sp5;
                final sideInset = compact
                    ? FloraTokens.sp2
                    : FloraTokens.sp5;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: EdgeInsets.only(top: topInset),
                        child: _TvActionButton(
                          key: ValueKey(
                            'tv-controls-${topActions.first.id}',
                          ),
                          action: topActions.first,
                          focusNode: _danmakuFocus,
                          visible: _visible,
                          compact: compact,
                          variant: _TvActionVariant.top,
                          onTap: () => _handleTap(_danmakuFocus),
                        ),
                      ),
                    ),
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

enum _TvActionVariant { top, center, bottom }

class _TvHudSurface extends StatelessWidget {
  const _TvHudSurface({required this.compact, required this.child});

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
    final line = FloraTokens.line(scheme);
    final accent = FloraTokens.accent(scheme);
    final reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final isCenter = variant == _TvActionVariant.center;
    final isTop = variant == _TvActionVariant.top;
    final minHeight = switch (variant) {
      _TvActionVariant.center => compact ? 36.0 : 48.0,
      _TvActionVariant.top => compact ? 28.0 : 36.0,
      _TvActionVariant.bottom => compact ? 28.0 : 40.0,
    };
    final horizontal = switch (variant) {
      _TvActionVariant.center => compact ? FloraTokens.sp3 : 20.0,
      _TvActionVariant.top => compact ? FloraTokens.sp2 : FloraTokens.sp3,
      _TvActionVariant.bottom => compact ? 6.0 : FloraTokens.sp3,
    };
    final vertical = compact ? FloraTokens.sp1 : FloraTokens.sp2;
    final iconSize = isCenter
        ? (compact ? 18.0 : 22.0)
        : (compact ? 14.0 : FloraTokens.iconSize);
    final fontSize = isCenter
        ? (compact ? FloraTokens.fontContentSmall : 15.0)
        : (compact ? FloraTokens.fontLabel : FloraTokens.fontContentSmall);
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
              final Color background;
              final Color foreground;
              final Color iconColor;
              final Color borderColor;
              if (isCenter) {
                background = focused ? accent : scheme.onSurface;
                foreground = focused ? scheme.onPrimary : scheme.surface;
                iconColor = foreground;
                borderColor = focused ? accent : Colors.transparent;
              } else {
                background = focused
                    ? Color.alphaBlend(accent.withValues(alpha: 0.14), panel)
                    : panel;
                foreground = focused ? accent : scheme.onSurface;
                iconColor = focused ? accent : FloraTokens.muted(scheme);
                borderColor = focused
                    ? accent
                    : (isTop ? line : Colors.transparent);
              }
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
                      if (isTop) ...[
                        SizedBox(
                          width: compact ? FloraTokens.sp2 : FloraTokens.sp3,
                        ),
                        Container(
                          width: compact ? 14.0 : 20.0,
                          height: FloraTokens.hairline,
                          color: focused ? accent : line,
                        ),
                      ],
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
