import 'dart:async';
import 'dart:io' show exit, Platform;
import 'dart:math' as math;

import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyUpEvent, LogicalKeyboardKey, HardwareKeyboard;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

bool isPlayerBackKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.escape ||
    key == LogicalKeyboardKey.goBack ||
    key == LogicalKeyboardKey.browserBack ||
    (PlatformUtils.isTv && key == LogicalKeyboardKey.gameButtonB);

class PlayerFocus extends StatelessWidget {
  const PlayerFocus({
    super.key,
    required this.child,
    required this.plPlayerController,
    this.introController,
    required this.onSendDanmaku,
    this.canPlay,
    this.onSkipSegment,
    this.onRefresh,
    this.onActivity,
    this.onMenu,
    this.focusNode,
    this.onNavigateRight,
    this.onNavigateDown,
  });

  final Widget child;
  final PlPlayerController plPlayerController;
  final CommonIntroController? introController;
  final VoidCallback onSendDanmaku;
  final ValueGetter<bool>? canPlay;
  final ValueGetter<bool>? onSkipSegment;
  final VoidCallback? onRefresh;

  /// 电视端：任一按键被播放器消费后回调，用于呼出大号覆盖控制层（4 秒无操作自动隐藏）
  final VoidCallback? onActivity;

  /// 电视端：遥控器菜单键回调，用于呼出/隐藏大号覆盖控制层并把焦点移入/移出
  final VoidCallback? onMenu;

  /// 外部传入的焦点节点，便于视频页在进入页面时主动把焦点交给播放器
  final FocusNode? focusNode;

  /// TV 详情页的短按导航。当前方向没有焦点目标时继续原有播控。
  final ValueGetter<bool>? onNavigateRight;
  final ValueGetter<bool>? onNavigateDown;

  static bool _shouldHandle(LogicalKeyboardKey logicalKey) {
    return logicalKey == LogicalKeyboardKey.tab ||
        logicalKey == LogicalKeyboardKey.arrowLeft ||
        logicalKey == LogicalKeyboardKey.arrowRight ||
        logicalKey == LogicalKeyboardKey.arrowUp ||
        logicalKey == LogicalKeyboardKey.arrowDown;
  }

  @override
  Widget build(BuildContext context) {
    // 手机测试包的虚拟遥控器发的是 Intent（Actions），不是按键事件；
    // 真实遥控器的方向键仍走下面的 onKeyEvent。两边都接，视频页才不会「什么键都失效」。
    return Actions(
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _togglePlayPause(allowSkip: PlatformUtils.isTv);
            onActivity?.call();
            return null;
          },
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) {
            _togglePlayPause(allowSkip: PlatformUtils.isTv);
            onActivity?.call();
            return null;
          },
        ),
        DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
          onInvoke: (intent) {
            // 与硬件方向键一致：详情页右/下先把焦点移出播放器，
            // 移走就不呼出覆盖控制层；没有候选时再走原来的播控。
            if (!_tryNavigate(intent.direction)) {
              _moveByIntent(intent.direction);
              onActivity?.call();
            }
            return null;
          },
        ),
      },
      child: Focus(
        focusNode: focusNode,
        autofocus: true,
        onKeyEvent: (node, event) {
          // 电视端详情页：右/下短按先把焦点交给右栏/下方，和虚拟遥控的 Intent 路径一致。
          // 右方向要等 keyup 才能和「长按倍速」区分：keydown 只登记长按计时，
          // 这一下也先不呼出覆盖控制层，免得刚移走的焦点被覆盖层抢回去。
          if (!isFullScreen &&
              onNavigateRight != null &&
              event.logicalKey == LogicalKeyboardKey.arrowRight) {
            if (event is KeyDownEvent) {
              _handleKey(context, event);
              return KeyEventResult.handled;
            }
            if (event is KeyUpEvent) {
              plPlayerController.cancelLongPressTimer();
              if (!plPlayerController.longPressStatus.value &&
                  _tryNavigate(TraversalDirection.right)) {
                return KeyEventResult.handled;
              }
            }
          }
          // 向下短按：候选可用就直接移走焦点，不再调音量，
          // 也就不会留下「keydown 开始、keyup 收尾」的音量长按配对。
          if (!isFullScreen &&
              onNavigateDown != null &&
              event.logicalKey == LogicalKeyboardKey.arrowDown &&
              event is KeyDownEvent &&
              _tryNavigate(TraversalDirection.down)) {
            return KeyEventResult.handled;
          }
          final handled = _handleKey(context, event);
          if (handled || _shouldHandle(event.logicalKey)) {
            if (!isPlayerBackKey(event.logicalKey)) onActivity?.call();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: child,
      ),
    );
  }

  /// canPlay 可以提交启播请求，因此要在检查原生播放器之前调用。
  void _togglePlayPause({bool allowSkip = false}) {
    if (canPlay?.call() == false || !hasPlayer) return;
    if (allowSkip &&
        plPlayerController.playerStatus.isPlaying &&
        (onSkipSegment?.call() ?? false)) {
      return;
    }
    unawaited(plPlayerController.onDoubleTapCenter());
  }

  /// 虚拟遥控器方向键：左右快退/快进 10 秒，上下调音量
  void _moveByIntent(TraversalDirection direction) {
    if (plPlayerController.videoPlayerController == null) return;
    switch (direction) {
      case TraversalDirection.left:
        if (!plPlayerController.isLive) {
          plPlayerController.onBackward(const Duration(seconds: 10));
        }
      case TraversalDirection.right:
        if (!plPlayerController.isLive) {
          plPlayerController.onForward(const Duration(seconds: 10));
        }
      case TraversalDirection.up:
        _setVolume(isIncrease: true);
      case TraversalDirection.down:
        _setVolume(isIncrease: false);
    }
  }

  /// 电视端详情页的方向短按导航：只有「非全屏 + 有对应回调 + 当前方向确有候选」
  /// 才把焦点移出播放器并返回 true；返回 false 时调用方沿用原来的播控。
  bool _tryNavigate(TraversalDirection direction) {
    if (isFullScreen) return false;
    switch (direction) {
      case TraversalDirection.right:
        return onNavigateRight?.call() ?? false;
      case TraversalDirection.down:
        return onNavigateDown?.call() ?? false;
      case TraversalDirection.left:
      case TraversalDirection.up:
        return false;
    }
  }

  bool get isFullScreen => plPlayerController.isFullScreen.value;
  bool get hasPlayer => plPlayerController.videoPlayerController != null;

  void _setVolume({required bool isIncrease}) {
    final volume = isIncrease
        ? math.min(
            plPlayerController.maxVolume,
            plPlayerController.volume.value + 0.1,
          )
        : math.max(0.0, plPlayerController.volume.value - 0.1);
    plPlayerController.setVolume(volume);
  }

  void _stepPlaybackSpeed({required bool isIncrease}) {
    final speed = plPlayerController.playbackSpeed;
    final speedList = plPlayerController.speedList;
    final newSpeed = isIncrease
        ? speedList.where((e) => e > speed).minOrNull
        : speedList.where((e) => e < speed).maxOrNull;
    if (newSpeed != null) {
      plPlayerController.setPlaybackSpeed(newSpeed);
    }
    SmartDialog.showToast('${newSpeed ?? speed}x播放');
  }

  void _updateVolume(KeyEvent event, {required bool isIncrease}) {
    if (event is KeyDownEvent) {
      if (hasPlayer) {
        _setVolume(isIncrease: isIncrease);
        plPlayerController
          ..longPressTimer?.cancel()
          ..longPressTimer = Timer.periodic(
            const Duration(milliseconds: 150),
            (_) => _setVolume(isIncrease: isIncrease),
          );
      }
    } else if (event is KeyUpEvent) {
      plPlayerController.cancelLongPressTimer();
    }
  }

  bool _handleKey(BuildContext context, KeyEvent event) {
    final key = event.logicalKey;

    // 电视端遥控器专用按键（在方向键/OK 之前处理）：
    // 菜单键 -> 呼出/隐藏大号控制层；返回键 -> 全屏时退出全屏，否则返回上一页
    if (event is KeyDownEvent && key == LogicalKeyboardKey.contextMenu) {
      onMenu?.call();
      return true;
    }
    if (isPlayerBackKey(key)) {
      if (event is KeyDownEvent && !plPlayerController.exitFullScreenOnBack()) {
        unawaited(Navigator.of(context).maybePop());
      }
      return true;
    }

    final isKeyQ = key == LogicalKeyboardKey.keyQ;
    if (isKeyQ || key == LogicalKeyboardKey.keyR) {
      if (HardwareKeyboard.instance.isMetaPressed) {
        if (isKeyQ && Platform.isMacOS) {
          exit(0);
        }
        return true;
      }
      if (event is KeyDownEvent) {
        if (plPlayerController.isLive) {
          onRefresh?.call();
        } else {
          introController!.onStartTriple();
        }
      } else if (event is KeyUpEvent && !plPlayerController.isLive) {
        introController!.onCancelTriple(isKeyQ);
      }
      return true;
    } else if (event is KeyDownEvent) {
      if (introController?.isTripling ?? false) {
        introController!.onCancelTriple();
      }
    }

    if (PlatformUtils.isTv) {
      switch (key) {
        case LogicalKeyboardKey.space:
        case LogicalKeyboardKey.enter:
        case LogicalKeyboardKey.numpadEnter:
        case LogicalKeyboardKey.select:
        case LogicalKeyboardKey.gameButtonA:
        case LogicalKeyboardKey.mediaPlayPause:
          if (event is KeyDownEvent) {
            _togglePlayPause(allowSkip: key != LogicalKeyboardKey.space);
          }
          // Stop key repeats reaching Flutter's ActivateIntent shortcut.
          return true;
      }
    }

    final isArrowUp = key == LogicalKeyboardKey.arrowUp;
    if (isArrowUp || key == LogicalKeyboardKey.arrowDown) {
      _updateVolume(event, isIncrease: isArrowUp);
      return true;
    }

    if (key == .arrowLeft) {
      if (!plPlayerController.isLive) {
        if (event is KeyDownEvent) {
          if (hasPlayer) {
            plPlayerController
              ..hidePreviewIfNeeded()
              ..seekPosition.value = plPlayerController.position.value
              ..longPressTimer?.cancel()
              ..longPressTimer = Timer.periodic(
                const Duration(milliseconds: 200),
                plPlayerController.multiBackwardStart,
              );
          }
        } else if (event is KeyUpEvent) {
          plPlayerController.cancelLongPressTimer();
          if (hasPlayer) {
            plPlayerController.multiBackwardEnd();
          }
        }
      }
      return true;
    }

    if (key == LogicalKeyboardKey.arrowRight) {
      if (!plPlayerController.isLive) {
        if (event is KeyDownEvent) {
          if (hasPlayer && !plPlayerController.longPressStatus.value) {
            plPlayerController
              ..longPressTimer?.cancel()
              ..longPressTimer = Timer(
                const Duration(milliseconds: 200),
                () => plPlayerController
                  ..cancelLongPressTimer()
                  ..setLongPressStatus(true),
              );
          }
        } else if (event is KeyUpEvent) {
          plPlayerController.cancelLongPressTimer();
          if (hasPlayer) {
            if (plPlayerController.longPressStatus.value) {
              plPlayerController.setLongPressStatus(false);
            } else {
              // 详情页的「短按进右栏」已在 onKeyEvent 里先行处理；
              // 走到这里说明没有可用候选，沿用原来的快进。
              plPlayerController.onForward(
                plPlayerController.fastForBackwardDuration,
              );
            }
          }
        }
      }
      return true;
    }

    if (event is KeyDownEvent) {
      switch (key) {
        case LogicalKeyboardKey.space:
          _togglePlayPause();
          return true;

        case LogicalKeyboardKey.keyF:
          final isFullScreen = this.isFullScreen;
          if (isFullScreen && plPlayerController.controlsLock.value) {
            plPlayerController
              ..controlsLock.value = false
              ..showControls.value = false;
          }
          plPlayerController.triggerFullScreen(
            status: !isFullScreen,
            inAppFullScreen: HardwareKeyboard.instance.isShiftPressed,
          );
          return true;

        case LogicalKeyboardKey.keyD:
          final newVal = !plPlayerController.enableShowDanmakuAdaptive.value;
          plPlayerController.enableShowDanmakuAdaptive.value = newVal;
          if (!plPlayerController.tempPlayerConf) {
            GStorage.setting.put(
              plPlayerController.isLive
                  ? SettingBoxKey.enableShowLiveDanmaku
                  : SettingBoxKey.enableShowDanmaku,
              newVal,
            );
          }
          return true;

        case LogicalKeyboardKey.keyP:
          if (PlatformUtils.isDesktop && hasPlayer && !isFullScreen) {
            plPlayerController
              ..toggleDesktopPip()
              ..controlsLock.value = false
              ..showControls.value = false;
          }
          return true;

        case LogicalKeyboardKey.keyM:
          if (hasPlayer) {
            final isMuted = !plPlayerController.isMuted;
            plPlayerController.setVolumeCapped(
              plPlayerController.videoPlayerController,
              isMuted ? 0 : plPlayerController.volume.value,
            );
            plPlayerController.isMuted = isMuted;
            SmartDialog.showToast('${isMuted ? '' : '取消'}静音');
          }
          return true;

        case LogicalKeyboardKey.keyS:
          if (hasPlayer && isFullScreen) {
            plPlayerController.takeScreenshot();
          }
          return true;

        case LogicalKeyboardKey.keyL:
          if (isFullScreen || plPlayerController.isDesktopPip) {
            plPlayerController.onLockControl(
              !plPlayerController.controlsLock.value,
            );
          }
          return true;

        case LogicalKeyboardKey.enter:
        case LogicalKeyboardKey.select:
        case LogicalKeyboardKey.gameButtonA:
        case LogicalKeyboardKey.mediaPlayPause:
          if (onSkipSegment?.call() ?? false) return true;
          if (key == LogicalKeyboardKey.enter) {
            onSendDanmaku();
          } else {
            _togglePlayPause();
          }
          return true;
      }

      if (!plPlayerController.isLive) {
        final isDigit1 = key == LogicalKeyboardKey.digit1;
        if (isDigit1 || key == LogicalKeyboardKey.digit2) {
          if (HardwareKeyboard.instance.isShiftPressed && hasPlayer) {
            final speed = isDigit1 ? 1.0 : 2.0;
            if (speed != plPlayerController.playbackSpeed) {
              plPlayerController.setPlaybackSpeed(speed);
            }
            SmartDialog.showToast('${speed}x播放');
          }
          return true;
        }

        switch (key) {
          case LogicalKeyboardKey.keyW:
            if (HardwareKeyboard.instance.isMetaPressed) {
              return true;
            }
            introController?.actionCoinVideo();
            return true;

          case LogicalKeyboardKey.keyE:
            introController?.actionFavVideo(isQuick: true);
            return true;

          case LogicalKeyboardKey.keyT || LogicalKeyboardKey.keyV:
            introController?.viewLater();
            return true;

          case LogicalKeyboardKey.keyG:
            if (introController case final UgcIntroController ugcCtr) {
              ugcCtr.actionRelationMod(context);
            }
            return true;

          case LogicalKeyboardKey.bracketLeft:
            if (introController case final introController?) {
              if (!introController.prevPlay()) {
                SmartDialog.showToast('已经是第一集了');
              }
            }
            return true;

          case LogicalKeyboardKey.bracketRight:
            if (introController case final introController?) {
              if (!introController.nextPlay()) {
                SmartDialog.showToast('已经是最后一集了');
              }
            }
            return true;

          case LogicalKeyboardKey.comma || LogicalKeyboardKey.period:
            if (hasPlayer && !plPlayerController.longPressStatus.value) {
              _stepPlaybackSpeed(isIncrease: key == LogicalKeyboardKey.period);
            }
            return true;
        }
      }
    }

    return false;
  }
}
