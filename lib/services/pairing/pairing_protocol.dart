/// 手机 ↔ 电视 配对协议。
///
/// 两端共用这一份定义：电视端起 HTTP 服务实现，手机端按它调用。
/// 只依赖 `dart:core`，方便两边复用。
abstract final class PairingProtocol {
  /// 电视端监听端口，冲突时会退到随机端口并在二维码里体现
  static const int defaultPort = 8765;

  /// 一次性配对码有效期
  static const Duration codeTtl = Duration(minutes: 2);

  /// 二维码 scheme
  static const String scheme = 'floranopili';

  // ---- 路径 ----
  static const String ping = '/ping';
  static const String pair = '/pair';
  static const String status = '/status';
  static const String proxy = '/config/proxy';
  static const String backup = '/config/backup';
  static const String backupRun = '/backup/run';
  static const String unpair = '/unpair';

  /// 二维码内容，手机扫码后解析出三要素
  static String qrPayload({
    required String ip,
    required int port,
    required String code,
  }) => '$scheme://pair?ip=$ip&port=$port&code=$code';

  /// 从二维码文本还原 `(ip, port, code)`，格式不对返回 null
  static ({String ip, int port, String code})? parseQr(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != scheme) return null;
    final ip = uri.queryParameters['ip'];
    final port = int.tryParse(uri.queryParameters['port'] ?? '');
    final code = uri.queryParameters['code'];
    if (ip == null || port == null || code == null) return null;
    return (ip: ip, port: port, code: code);
  }
}

/// 配对相关配置在电视端 Hive 里的键。
///
/// 统一用 `pairing` 前缀，避免和原有设置项冲突。
abstract final class PairingKeys {
  static const String token = 'pairingToken';
  static const String deviceName = 'pairingDeviceName';
  static const String peerName = 'pairingPeerName';

  static const String proxyHost = 'pairingProxyHost';
  static const String proxyPort = 'pairingProxyPort';
  static const String proxyOnlyVideo = 'pairingProxyOnlyVideo';

  static const String backupUrl = 'pairingBackupUrl';
  static const String backupUser = 'pairingBackupUser';
  static const String backupPass = 'pairingBackupPass';
  static const String backupAuto = 'pairingBackupAuto';
  static const String lastBackupAt = 'pairingLastBackupAt';
}
