/// 运行形态。
///
/// 同一个 Flutter 工程编译出三种产物，靠 `--dart-define=flora.mode=...` 区分：
///
/// | 值 | 产物 | 说明 |
/// |---|---|---|
/// | `tv`（默认） | FloraNoPiliPlus_TV_*.apk | 电视端，左侧导航 + 遥控器焦点 |
/// | `phone` | FloraNoPiliPlus_Phone_universal.apk | 手机配对端，Fluent 风格 |
///
/// 手机上的电视测试端仍然是 `tv` 形态，额外打开 `flora.remoteTest` 即可。
enum FloraMode { tv, phone }

abstract final class FloraBuild {
  static const String modeName = String.fromEnvironment(
    'flora.mode',
    defaultValue: 'tv',
  );

  /// Windows 免安装测试端：保留鼠标，不启用手机虚拟遥控器。
  static const bool windowsTest = bool.fromEnvironment('flora.windowsTest');

  /// 手机配对端
  static const bool isPhone = modeName == 'phone';

  /// 电视端（含手机上的电视测试端）
  static const bool isTv = !isPhone;
}
