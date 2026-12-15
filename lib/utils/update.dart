import 'dart:io' show Platform;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/flora_mode.dart';
import 'package:PiliPlus/utils/flora_update.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/tv_test_mode.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

abstract final class Update {
  // 检查更新
  static Future<void> checkUpdate([bool isAuto = true]) async {
    if (kDebugMode) return;
    try {
      final res = await Request().get(
        Api.latestApp,
        options: Options(
          headers: {'user-agent': BrowserUa.mob},
          extra: {'account': const NoAccount()},
        ),
      );
      if (res.data is! List) {
        if (!isAuto) {
          SmartDialog.showToast('检查更新失败，GitHub接口未返回数据，请检查网络');
        }
        return;
      }
      final target = await _currentTarget();
      final release = FloraUpdate.latestReleaseForTarget(
        res.data,
        target: target.target,
        androidAbis: target.androidAbis,
      );
      if (release == null) {
        if (!isAuto) {
          if (FloraUpdate.latestRelease(res.data) != null) {
            SmartDialog.showToast(
              '当前平台暂无适用安装包，请前往 ${Constants.sourceCodeUrl}/releases 查看',
            );
          } else {
            SmartDialog.showToast('检查更新失败，GitHub接口未返回数据，请检查网络');
          }
        }
        return;
      }
      final status = FloraUpdate.compareRelease(
        release,
        localVersionName: BuildConfig.versionName,
        localBuildTime: BuildConfig.buildTime,
      );
      if (status == FloraUpdateStatus.notComparable) {
        if (!isAuto) {
          SmartDialog.showToast('当前版本无法自动比较更新，请前往 Release 页面查看');
        }
        return;
      }
      if (status == FloraUpdateStatus.upToDate) {
        if (!isAuto) {
          SmartDialog.showToast('已是最新版本');
        }
        return;
      }

      final asset = FloraUpdate.selectAsset(
        release,
        target: target.target,
        androidAbis: target.androidAbis,
      );
      if (asset == null) {
        if (!isAuto) {
          SmartDialog.showToast(
            '当前平台暂无适用安装包，请前往 ${Constants.sourceCodeUrl}/releases 查看',
          );
        }
        return;
      }
      final selectedAsset = asset;
      SmartDialog.show(
        animationType: SmartAnimationType.centerFade_otherSlide,
        builder: (context) {
          final colorScheme = ColorScheme.of(context);
          final releasePage = FloraUpdate.releasePageUrl(release);
          return AlertDialog(
            title: const Text('🎉 发现新版本 '),
            content: SizedBox(
              height: 280,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      release.tagName,
                      style: const TextStyle(fontSize: 20),
                    ),
                    const SizedBox(height: 8),
                    Text(release.body),
                    TextButton(
                      onPressed: () => PageUtils.launchURL(releasePage),
                      child: Text(
                        '点此查看完整更新内容',
                        style: TextStyle(color: colorScheme.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if (isAuto)
                TextButton(
                  onPressed: () {
                    SmartDialog.dismiss();
                    GStorage.setting.put(SettingBoxKey.autoUpdate, false);
                  },
                  child: Text(
                    '不再提醒',
                    style: TextStyle(color: colorScheme.outline),
                  ),
                ),
              TextButton(
                onPressed: SmartDialog.dismiss,
                child: Text(
                  '取消',
                  style: TextStyle(color: colorScheme.outline),
                ),
              ),
              TextButton(
                onPressed: () =>
                    onDownload(selectedAsset, fallbackUrl: releasePage),
                child: const Text('下载'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      if (kDebugMode) debugPrint('failed to check update: $e');
      if (!isAuto) {
        SmartDialog.showToast('检查更新失败，请检查网络后重试');
      }
    }
  }

  // 下载适用于当前系统的安装包（仅允许本项目 Release 的下载链接）
  static Future<void> onDownload(
    FloraReleaseAsset asset, {
    String? fallbackUrl,
  }) async {
    SmartDialog.dismiss();
    final fallback = FloraUpdate.isFloraReleaseUrl(fallbackUrl)
        ? fallbackUrl!
        : '${Constants.sourceCodeUrl}/releases/latest';
    try {
      if (!FloraUpdate.isFloraDownloadUrl(asset.downloadUrl)) {
        await PageUtils.launchURL(fallback);
        return;
      }
      await PageUtils.launchURL(asset.downloadUrl);
    } catch (e) {
      if (kDebugMode) debugPrint('download error: $e');
      await PageUtils.launchURL(fallback);
    }
  }

  static Future<_FloraTargetInfo> _currentTarget() async {
    if (Platform.isAndroid) {
      if (FloraBuild.isPhone) {
        return const _FloraTargetInfo(FloraUpdateTarget.androidPhone, []);
      }
      if (TvTestMode.enabled) {
        return const _FloraTargetInfo(FloraUpdateTarget.androidTvTest, []);
      }
      try {
        final AndroidDeviceInfo androidInfo =
            await DeviceInfoPlugin().androidInfo;
        return _FloraTargetInfo(
          FloraUpdateTarget.androidTv,
          androidInfo.supportedAbis,
        );
      } catch (e) {
        if (kDebugMode) debugPrint('failed to read android abi: $e');
        return const _FloraTargetInfo(FloraUpdateTarget.androidTv, []);
      }
    }
    if (Platform.isWindows) {
      return const _FloraTargetInfo(FloraUpdateTarget.windowsX64, []);
    }
    return const _FloraTargetInfo(FloraUpdateTarget.unsupported, []);
  }
}

class _FloraTargetInfo {
  const _FloraTargetInfo(this.target, this.androidAbis);

  final FloraUpdateTarget target;
  final List<String> androidAbis;
}
