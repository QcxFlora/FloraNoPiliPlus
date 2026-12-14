import 'dart:convert';

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

typedef _WebDavConfig = ({
  String uri,
  String username,
  String password,
  String directory,
});

const _sensitiveSettingKeys = <String>{
  SettingBoxKey.webdavUri,
  SettingBoxKey.webdavUsername,
  SettingBoxKey.webdavPassword,
  SettingBoxKey.webdavDirectory,
};

bool _isSensitiveBackupKey(String key) {
  final normalized = key.toLowerCase();
  return _sensitiveSettingKeys.contains(key) ||
      normalized.startsWith('pairing') ||
      normalized.startsWith('webdav') ||
      normalized.contains('password') ||
      normalized.contains('passwd') ||
      normalized.contains('token') ||
      normalized.contains('secret') ||
      normalized.contains('cookie') ||
      normalized.contains('credential') ||
      normalized.contains('authorization') ||
      normalized.contains('apikey') ||
      normalized.contains('accesskey') ||
      normalized.contains('privatekey');
}

Map<String, dynamic> _filterBackupBox(Map<dynamic, dynamic> data) {
  final clean = <String, dynamic>{};
  data.forEach((key, value) {
    final keyName = '$key';
    if (!_isSensitiveBackupKey(keyName)) {
      clean[keyName] = value;
    }
  });
  return clean;
}

/// 生成 WebDAV 设置备份内容。
///
/// 沿用原有 `setting` + `video` 两个 box 的结构，但在写入前剔除配对令牌、
/// 配对下发的 WebDAV/备份凭据、WebDAV 设置本身以及常见的密码/令牌类设置；
/// 敏感项不会先被完整序列化再过滤。
String buildFilteredSettingsBackup() {
  final payload = <String, dynamic>{
    GStorage.setting.name: _filterBackupBox(GStorage.setting.toMap()),
    GStorage.video.name: _filterBackupBox(GStorage.video.toMap()),
  };
  return const JsonEncoder.withIndent('    ').convert(payload);
}

class WebDav {
  _WebDavConfig? _clientConfig;
  webdav.Client? _client;

  WebDav._internal();
  static final WebDav _instance = WebDav._internal();
  factory WebDav() => _instance;

  _WebDavConfig _getConfig() {
    String directory = Pref.webdavDirectory;
    if (!directory.endsWith('/')) {
      directory += '/';
    }
    return (
      uri: Pref.webdavUri,
      username: Pref.webdavUsername,
      password: Pref.webdavPassword,
      directory: '$directory${Constants.appName}',
    );
  }

  webdav.Client _createClient(_WebDavConfig config) {
    return webdav.newClient(
        config.uri,
        user: config.username,
        password: config.password,
      )
      ..setHeaders({'accept-charset': 'utf-8'})
      ..setConnectTimeout(12000)
      ..setReceiveTimeout(12000)
      ..setSendTimeout(12000);
  }

  Future<webdav.Client> _connect(
    _WebDavConfig config, {
    bool force = false,
  }) async {
    final cachedClient = _client;
    if (!force && cachedClient != null && _clientConfig == config) {
      return cachedClient;
    }

    final client = _createClient(config);

    await client.mkdirAll(config.directory);
    _clientConfig = config;
    _client = client;
    return client;
  }

  Future<Pair<bool, String?>> init() async {
    try {
      await _connect(_getConfig(), force: true);

      return Pair(first: true, second: null);
    } catch (e) {
      return Pair(first: false, second: e.toString());
    }
  }

  String _getFileName() {
    return 'floranopiliplus_settings_${DeviceUtils.platformName}.json';
  }

  Future<void> backup() async {
    // Keep the payload bound to the same settings snapshot as the connection.
    final config = _getConfig();
    final data = GStorage.exportAllSettings();
    final webdav.Client client;
    try {
      client = await _connect(config);
    } catch (e) {
      SmartDialog.showToast('备份失败，请检查配置: $e');
      return;
    }
    try {
      final path = '${config.directory}/${_getFileName()}';
      await client.write(path, utf8.encode(data));
      SmartDialog.showToast('备份成功');
    } catch (e) {
      SmartDialog.showToast('备份失败: $e');
    }
  }

  /// 使用给定配置写入设置备份，不弹任何界面提示。
  ///
  /// 与 [backup] 复用同一客户端参数、目录和文件名，但不读取界面上的
  /// WebDAV 配置，也不缓存配对下发的凭据。失败时抛出异常，由调用方
  /// 转换成不含凭据的安全错误。
  Future<void> backupTo({
    required String uri,
    required String username,
    required String password,
    required String directory,
    required String data,
  }) async {
    var normalizedDirectory = directory;
    if (!normalizedDirectory.endsWith('/')) {
      normalizedDirectory += '/';
    }
    final config = (
      uri: uri,
      username: username,
      password: password,
      directory: '$normalizedDirectory${Constants.appName}',
    );
    final client = _createClient(config);
    await client.mkdirAll(config.directory);
    final path = '${config.directory}/${_getFileName()}';
    // 直接 PUT 覆盖目标文件；写成功前保留旧版备份。
    await client.write(path, utf8.encode(data));
  }

  Future<void> restore() async {
    final config = _getConfig();
    final webdav.Client client;
    try {
      client = await _connect(config);
    } catch (e) {
      SmartDialog.showToast('恢复失败，请检查配置: $e');
      return;
    }
    try {
      final path = '${config.directory}/${_getFileName()}';
      final data = await client.read(path);
      await GStorage.importAllSettings(utf8.decode(data));
      SmartDialog.showToast('恢复成功');
    } catch (e) {
      SmartDialog.showToast('恢复失败: $e');
    }
  }
}
