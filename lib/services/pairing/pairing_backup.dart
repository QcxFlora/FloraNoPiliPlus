import 'package:PiliPlus/pages/webdav/webdav.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';
import 'package:PiliPlus/utils/storage.dart';

typedef PairingBackupConfig = ({Uri uri, String username, String password});

/// 配对备份失败时抛出的安全错误。
///
/// [message] 可直接展示给手机端，不包含 WebDAV 地址、账号、密码、配对令牌
/// 或底层网络/服务端返回内容。
class PairingBackupException implements Exception {
  const PairingBackupException([
    this.message = '备份失败，请检查网络和 WebDAV 配置后重试',
  ]);

  final String message;

  @override
  String toString() => message;
}

final _invalidUrlChars = RegExp(r'[\s\x00-\x1F\x7F]');

PairingBackupConfig? parsePairingBackupConfig(Map<String, dynamic>? body) {
  final address = body?['url'];
  final username = body?['user'];
  final password = body?['pass'];
  if (address is! String || username is! String || password is! String) {
    return null;
  }
  final text = address.trim();
  final uri = Uri.tryParse(text);
  if (uri == null ||
      _invalidUrlChars.hasMatch(text) ||
      !{'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.authority.contains('@') ||
      uri.hasFragment ||
      uri.hasQuery ||
      uri.port < 1 ||
      uri.port > 65535) {
    return null;
  }
  return (uri: uri, username: username.trim(), password: password);
}

/// 使用手机本次提供的 WebDAV 配置备份配对设备的设置。
///
/// 归档沿用原有 WebDAV 备份格式（setting + video 两个 box），并在写入前
/// 剔除配对令牌、配对下发的 WebDAV/备份凭据以及常见的密码/令牌类设置。
/// 成功后才写入 [PairingKeys.lastBackupAt]（Unix 毫秒）；失败抛出
/// [PairingBackupException]，不弹 Toast 或对话框。
Future<void> runPairingBackup(PairingBackupConfig config) async {
  final String data;
  try {
    data = buildFilteredSettingsBackup();
  } catch (_) {
    throw const PairingBackupException('读取电视设置失败，请稍后重试');
  }
  try {
    await WebDav().backupTo(
      uri: config.uri.toString(),
      username: config.username,
      password: config.password,
      directory: '/',
      data: data,
    );
  } catch (_) {
    throw const PairingBackupException();
  }
  try {
    await GStorage.setting.put(
      PairingKeys.lastBackupAt,
      DateTime.now().millisecondsSinceEpoch,
    );
  } catch (_) {
    throw const PairingBackupException(
      '设置已备份，但保存备份时间失败；请检查电视存储后重试',
    );
  }
}
