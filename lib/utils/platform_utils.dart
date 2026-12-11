import 'dart:io' show Platform;

import 'package:PiliPlus/utils/flora_mode.dart';

abstract final class PlatformUtils {
  /// 电视端形态（手机配对端为 false）。
  ///
  /// 由 [FloraBuild] 统一判定，避免两处环境变量各自为政。
  static const bool isTv = FloraBuild.isTv;

  @pragma("vm:platform-const")
  static final bool isMobile = Platform.isAndroid || Platform.isIOS;

  @pragma("vm:platform-const")
  static final bool isDesktop =
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  @pragma("vm:platform-const")
  static final bool isDarwin = Platform.isIOS || Platform.isMacOS;
}
