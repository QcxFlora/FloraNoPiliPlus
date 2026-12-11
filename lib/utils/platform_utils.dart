import 'dart:io' show Platform;

abstract final class PlatformUtils {
  /// 电视端构建标记。
  ///
  /// 本仓库是 Android TV 专用分支，默认恒为 `true`。
  /// 调试时可用 `--dart-define=flora.tv=false` 临时关掉电视交互。
  static const bool isTv = bool.fromEnvironment(
    'flora.tv',
    defaultValue: true,
  );

  @pragma("vm:platform-const")
  static final bool isMobile = Platform.isAndroid || Platform.isIOS;

  @pragma("vm:platform-const")
  static final bool isDesktop =
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  @pragma("vm:platform-const")
  static final bool isDarwin = Platform.isIOS || Platform.isMacOS;
}
