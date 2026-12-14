import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;

/// 电视端界面字体：OpenHarmony 系统自带的 HarmonyOS Sans SC。
///
/// 这里是**唯一**的字库接入点：字体族名、资产路径、上游出处、校验值、许可见
/// [registerLicense]。主题（`ThemeUtils`）与设置页都只读这里，不要另开字体源。
///
/// ## 为什么是两个静态字重，而不是一个可变字体
///
/// OpenHarmony master 从 "HarmonyOS Sans V2.0 更新" 起只发一个可变字体
/// `HarmonyOS_Sans_SC.ttf`（wght 40–900）。但 Flutter 不会用 `fontWeight` 去驱动
/// 可变字体的 wght 轴：引擎 `FontCollection::RegisterFonts` 里对 pubspec 的
/// weight/style 仍是 TODO，资产字体由 `AssetManagerFontProvider::matchStyle` →
/// Skia `matchStyleCSS3` 按字形自带 OS/2 字重匹配。单发 VF 时所有粗体会退回默认
/// 实例 400（本工程里 `FontWeight.bold` 61 处、`w600` 11 处会全部失效）。
///
/// 所以取 OpenHarmony 4.1 Release 分支里同一官方仓的静态字重原件：OS/2 400 与
/// 700 两张，family 名相同，Flutter 的字重匹配才能真的落到 Bold。
///
/// ## 许可（不是开源许可）
///
/// 字库按仓内 `LICENSE_Fonts`（HarmonyOS Sans Fonts License Agreement）分发：
/// 允许把**未修改**的副本嵌进应用一起分发，条件是软件内有显著标注、保留版权声明
/// 与完整协议、不得修改字库、不得单独分发或售卖字库本身。
/// 因此这里既不子集化也不转格式，只做逐字节拷贝。
abstract final class OhFont {
  /// Flutter 侧的字体族名，与两张字库 name 表里的 family 一致。
  static const String family = 'HarmonyOS Sans SC';

  static const String assetRegular =
      'assets/fonts/HarmonyOS_Sans_SC_Regular.ttf';
  static const String assetBold = 'assets/fonts/HarmonyOS_Sans_SC_Bold.ttf';

  /// 上游许可原文（与仓内 `LICENSE_Fonts` 逐字节相同）。
  static const String licenseAsset =
      'assets/licenses/HarmonyOS_Sans_Fonts_License.txt';

  /// 字库自述信息（name 表）。
  static const String fontVersion = 'Version 1.9';
  static const String copyright =
      'Copyright 2021-2023 Huawei Device Co., Ltd. All Rights Reserved.';

  /// 上游出处：OpenHarmony 官方仓，4.1 Release 分支。
  static const String upstreamRepo =
      'https://gitee.com/openharmony/global_system_resources';
  static const String upstreamBranch = 'OpenHarmony-4.1-Release';
  static const String upstreamCommit =
      'd84ffdf27adebf374c1e50744f5e15dcc9dd3aff';
  static const String upstreamPath =
      'fonts/HarmonyOS_Sans_SC_{Regular,Bold}.ttf';

  /// 资产文件的 SHA-256（字节级校验，可用来复现/替换）。
  static const String sha256Regular =
      '8b193c486e7fd959598d209e3974b5f3838f07384239a9f4d05d45d06e6116ae';
  static const String sha256Bold =
      '705136d8e45591b6451da444f1c926b12b77536158f0bff744529b87010df3ee';

  /// 软件里必须出现的显著标注（许可条款 2.1）。
  static const String notice =
      '本应用使用 HarmonyOS Sans SC 字体（OpenHarmony 系统字体）。'
      '字体版权归华为终端有限公司所有，按 HarmonyOS Sans Fonts License Agreement 随应用分发。';

  /// 电视端/桌面电视测试模式默认用这套字；用户手动选过系统字体则不覆盖。
  static String? get defaultFamily => PlatformUtils.isTv ? family : null;

  static bool _registered = false;

  /// 把字库版权与协议注册进 Flutter 的许可登记表。
  ///
  /// 许可全文在 `assets/licenses/`，界面入口是「关于 → 字体与许可」。
  static void registerLicense() {
    if (_registered) return;
    _registered = true;
    LicenseRegistry.addLicense(() async* {
      final license = await rootBundle.loadString(licenseAsset);
      yield LicenseEntryWithLineBreaks(<String>[family], license);
    });
  }
}
