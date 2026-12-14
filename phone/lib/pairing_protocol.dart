typedef PairingTarget = ({String ip, int port, String code});

/// 与电视端 lib/services/pairing/pairing_protocol.dart 保持一致。
/// 手机 APK 独立于电视工程，不导入播放器或账号模块。
abstract final class PairingProtocol {
  static const String scheme = 'floranopili';
  static const String pair = '/pair';
  static const String proxy = '/config/proxy';
  static const String backup = '/config/backup';
  static const String backupRun = '/backup/run';

  static final _ipv4Pattern = RegExp(
    r'^(0|[1-9][0-9]{0,2})(\.(0|[1-9][0-9]{0,2})){3}$',
  );
  static final _codePattern = RegExp(r'^[0-9]{6}$');

  static bool isLanIpv4(String ip) {
    if (!_ipv4Pattern.hasMatch(ip)) return false;
    final octets = ip.split('.').map(int.parse).toList();
    if (octets.any((octet) => octet > 255)) return false;
    final [a, b, _, _] = octets;
    return a == 10 || a == 192 && b == 168 || a == 172 && b >= 16 && b <= 31;
  }

  static PairingTarget? parseQr(String raw) {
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
}
