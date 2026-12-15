import 'package:PiliPlus/utils/extension/box_ext.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

/// Places the same-height danmaku band within the video picture.
enum TvDanmakuPosition {
  top('上方', 0),
  middle('中间', 0.5),
  bottom('下方', 1);

  const TvDanmakuPosition(this.label, this._alignment);

  final String label;
  final double _alignment;
  static const _topInset = 4.0;
  static const _bottomInset = 16.0;

  static double viewportHeight(double playerHeight) => playerHeight * 0.5;

  double topOffset(double playerHeight) {
    final remaining =
        playerHeight - viewportHeight(playerHeight) - _topInset - _bottomInset;
    return _topInset + (remaining > 0 ? remaining * _alignment : 0);
  }
}

abstract final class DanmakuOptions {
  static final Set<int> blockTypes = Pref.danmakuBlockType;
  static bool blockColorful = blockTypes.contains(6);

  static int danmakuWeight = Pref.danmakuWeight;
  static double danmakuFontScaleFS = Pref.danmakuFontScaleFS;
  static double danmakuFontScale = Pref.danmakuFontScale;
  static int danmakuFontWeight = Pref.danmakuFontWeight;
  static double danmakuDuration = Pref.danmakuDuration;
  static double danmakuStaticDuration = Pref.danmakuStaticDuration;
  static double danmakuStrokeWidth = Pref.danmakuStrokeWidth;
  static bool danmakuFixedV = Pref.danmakuFixedV;
  static bool danmakuStatic2Scroll = Pref.danmakuStatic2Scroll;
  static bool danmakuMassiveMode = Pref.danmakuMassiveMode;
  static double danmakuLineHeight = Pref.danmakuLineHeight;

  static final _position = ValueNotifier(switch (Pref.tvDanmakuPosition) {
    'middle' => TvDanmakuPosition.middle,
    'bottom' => TvDanmakuPosition.bottom,
    _ => TvDanmakuPosition.top,
  });

  static ValueListenable<TvDanmakuPosition> get tvDanmakuPositionListenable =>
      _position;
  static TvDanmakuPosition get tvDanmakuPosition => _position.value;
  static void setTvDanmakuPosition(TvDanmakuPosition value) {
    _position.value = value;
  }

  static bool get sameFontScale => danmakuFontScale == danmakuFontScaleFS;

  static DanmakuOption get({
    required bool notFullscreen,
    double speed = 1.0,
  }) {
    return DanmakuOption(
      fontSize: 15 * (notFullscreen ? danmakuFontScale : danmakuFontScaleFS),
      fontWeight: danmakuFontWeight,
      duration: danmakuDuration / speed,
      staticDuration: danmakuStaticDuration / speed,
      hideBottom: blockTypes.contains(4),
      hideScroll: blockTypes.contains(2),
      hideTop: blockTypes.contains(5),
      hideSpecial: blockTypes.contains(7),
      strokeWidth: danmakuStrokeWidth,
      scrollFixedVelocity: danmakuFixedV,
      massiveMode: danmakuMassiveMode,
      static2Scroll: danmakuStatic2Scroll,
      // The player already bounds and positions the danmaku viewport.
      safeArea: false,
      lineHeight: danmakuLineHeight,
    );
  }

  static Future<void>? savePresentation() => GStorage.setting.putAllNE({
    SettingBoxKey.tvDanmakuPosition: tvDanmakuPosition.name,
    SettingBoxKey.danmakuFontScale: danmakuFontScale,
    SettingBoxKey.danmakuFontScaleFS: danmakuFontScaleFS,
  });
}
