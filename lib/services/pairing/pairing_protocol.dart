/// 手机 ↔ 电视 配对协议。
///
/// 电视端实现 HTTP 服务。独立手机 APK 的解析规则见 phone/lib/pairing_protocol.dart。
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
  static const String connectionStatus = '/pairing/status';
  static const String keepAliveStream = '/pairing/keepalive/stream';
  static const String proxy = '/config/proxy';
  static const String backup = '/config/backup';
  static const String backupRun = '/backup/run';
  static const String unpair = '/unpair';

  static final _ipv4Pattern = RegExp(
    r'^(0|[1-9][0-9]{0,2})(\.(0|[1-9][0-9]{0,2})){3}$',
  );
  static final _codePattern = RegExp(r'^[0-9]{6}$');

  /// 只用 RFC 1918 私网地址。与独立手机端的配对解析规则保持一致。
  static bool isLanIpv4(String ip) {
    if (!_ipv4Pattern.hasMatch(ip)) return false;
    final octets = ip.split('.').map(int.parse).toList();
    if (octets.any((octet) => octet > 255)) return false;
    final [a, b, _, _] = octets;
    return a == 10 || a == 192 && b == 168 || a == 172 && b >= 16 && b <= 31;
  }

  static ({String ip, int port, String code})? parseQr(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme != scheme ||
        uri.authority != 'pair' ||
        uri.path.isNotEmpty ||
        uri.hasFragment) {
      return null;
    }
    try {
      final fields = uri.queryParametersAll;
      if (fields.length != 3 ||
          fields.values.any((value) => value.length != 1)) {
        return null;
      }
      final ip = fields['ip']?.single;
      final portText = fields['port']?.single;
      final code = fields['code']?.single;
      if (ip == null ||
          !isLanIpv4(ip) ||
          portText == null ||
          code == null ||
          !_codePattern.hasMatch(code)) {
        return null;
      }
      final port = int.tryParse(portText);
      if (port == null ||
          port < 1 ||
          port > 65535 ||
          port.toString() != portText) {
        return null;
      }
      return (ip: ip, port: port, code: code);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  /// 局域网地址和一次性码就是二维码的全部内容。
  static String qrPayload({
    required String ip,
    required int port,
    required String code,
  }) => '$scheme://pair?ip=$ip&port=$port&code=$code';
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
