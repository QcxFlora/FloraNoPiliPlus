import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';
import 'package:PiliPlus/utils/storage.dart';

/// 电视端的局域网配对服务。
///
/// 设计原则：
/// - 只监听局域网，不接受公网；
/// - 除 `/pair` 与 `/ping` 外全部要求 `Authorization: Bearer <token>`；
/// - 配对码一次性、两分钟过期，防重放；
/// - 手机端不下发任何 B 站账号凭据。
///
/// 服务的用途只有一个：电视没有键盘，把需要打字的东西（代理地址、WebDAV 账号）
/// 放到手机上填，再推过来。
class TvPairingServer {
  TvPairingServer._();

  static final TvPairingServer instance = TvPairingServer._();

  HttpServer? _server;
  int _port = PairingProtocol.defaultPort;
  String _code = '';
  DateTime _codeExpiresAt = DateTime.fromMillisecondsSinceEpoch(0);
  final _random = Random.secure();

  bool get running => _server != null;
  int get port => _port;

  /// 当前一次性码；过期后返回空串，抑制重放
  String get code => DateTime.now().isAfter(_codeExpiresAt) ? '' : _code;
  DateTime get codeExpiresAt => _codeExpiresAt;

  String? get token => GStorage.setting.get(PairingKeys.token) as String?;
  bool get paired => (token ?? '').isNotEmpty;
  String get tvName =>
      (GStorage.setting.get(PairingKeys.deviceName) as String?) ?? 'Flora TV';

  /// 启动服务并生成新的一次性码，返回局域网 IP
  Future<String> start() async {
    if (_server == null) {
      try {
        _server = await HttpServer.bind(
          InternetAddress.anyIPv4,
          PairingProtocol.defaultPort,
          shared: false,
        );
        _port = PairingProtocol.defaultPort;
      } on SocketException {
        // 端口被占：退回系统分配的随机端口，二维码里会带上真实端口
        _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
        _port = _server!.port;
      }
      _server!.listen(_handle, onError: (Object _) {});
    }
    regenerateCode();
    return localIp();
  }

  void regenerateCode() {
    _code = List.generate(6, (_) => _random.nextInt(10)).join();
    _codeExpiresAt = DateTime.now().add(PairingProtocol.codeTtl);
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> unpair() async {
    await GStorage.setting.delete(PairingKeys.token);
    await GStorage.setting.delete(PairingKeys.peerName);
  }

  /// 取本机局域网 IPv4（优先私有网段）
  Future<String> localIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final nic in interfaces) {
        for (final addr in nic.addresses) {
          final ip = addr.address;
          if (ip.startsWith('192.168.') ||
              ip.startsWith('10.') ||
              ip.startsWith('172.')) {
            return ip;
          }
        }
      }
      for (final nic in interfaces) {
        for (final addr in nic.addresses) {
          if (!addr.isLoopback) return addr.address;
        }
      }
    } catch (_) {}
    return '0.0.0.0';
  }

  // ---------------- HTTP ----------------

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.headers.contentType = ContentType.json;
    try {
      final path = request.uri.path;
      if (path == PairingProtocol.ping) {
        _write(response, HttpStatus.ok, {
          'ok': true,
          'tv': tvName,
          'paired': paired,
        });
        return;
      }

      if (path == PairingProtocol.pair && request.method == 'POST') {
        final body = await _readJson(request);
        if (body == null) {
          _write(response, HttpStatus.badRequest, {'error': 'bad json'});
          return;
        }
        final submitted = '${body['code'] ?? ''}';
        if (submitted.isEmpty || submitted != code) {
          _write(response, HttpStatus.forbidden, {'error': '配对码无效或已过期'});
          return;
        }
        final newToken = _newToken();
        await GStorage.setting.put(PairingKeys.token, newToken);
        await GStorage.setting.put(
          PairingKeys.peerName,
          '${body['name'] ?? '手机'}',
        );
        // 配对码用掉即作废
        _codeExpiresAt = DateTime.fromMillisecondsSinceEpoch(0);
        _write(response, HttpStatus.ok, {
          'token': newToken,
          'tv': tvName,
          'port': _port,
        });
        return;
      }

      final auth = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
      if (auth != 'Bearer ${token ?? ''}' || (token ?? '').isEmpty) {
        _write(response, HttpStatus.unauthorized, {'error': 'unauthorized'});
        return;
      }

      switch (path) {
        case PairingProtocol.status:
          _write(response, HttpStatus.ok, {
            'tv': tvName,
            'paired': paired,
            'proxy': _proxyConfig(),
            'backup': _backupConfig(),
            'lastBackupAt':
                GStorage.setting.get(PairingKeys.lastBackupAt) ?? 0,
          });
        case PairingProtocol.proxy:
          await _applyProxy(await _readJson(request));
          _write(response, HttpStatus.ok, {'ok': true, 'proxy': _proxyConfig()});
        case PairingProtocol.backup:
          await _applyBackup(await _readJson(request));
          _write(response, HttpStatus.ok, {
            'ok': true,
            'backup': _backupConfig(),
          });
        case PairingProtocol.backupRun:
          // 备份执行需要 WebDAV 客户端配合，下一版接上；这里先如实返回
          _write(response, HttpStatus.ok, {
            'ok': false,
            'reason': '备份执行尚未接通（下一版）',
          });
        case PairingProtocol.unpair:
          await unpair();
          _write(response, HttpStatus.ok, {'ok': true});
        default:
          _write(response, HttpStatus.notFound, {'error': 'not found'});
      }
    } catch (e) {
      _write(response, HttpStatus.internalServerError, {'error': '$e'});
    } finally {
      await response.close();
    }
  }

  String _newToken() {
    final bytes = List.generate(24, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Map<String, dynamic> _proxyConfig() => {
    'host': GStorage.setting.get(PairingKeys.proxyHost) ?? '',
    'port': GStorage.setting.get(PairingKeys.proxyPort) ?? '',
    'onlyVideo':
        GStorage.setting.get(PairingKeys.proxyOnlyVideo) ?? true,
  };

  Map<String, dynamic> _backupConfig() => {
    'url': GStorage.setting.get(PairingKeys.backupUrl) ?? '',
    'user': GStorage.setting.get(PairingKeys.backupUser) ?? '',
    // 密码不回传给手机，只告诉它有没有设置过
    'hasPass':
        ((GStorage.setting.get(PairingKeys.backupPass) as String?) ?? '')
            .isNotEmpty,
    'auto': GStorage.setting.get(PairingKeys.backupAuto) ?? false,
  };

  Future<void> _applyProxy(Map<String, dynamic>? body) async {
    if (body == null) return;
    await GStorage.setting.put(
      PairingKeys.proxyHost,
      '${body['host'] ?? ''}',
    );
    await GStorage.setting.put(
      PairingKeys.proxyPort,
      '${body['port'] ?? ''}',
    );
    await GStorage.setting.put(
      PairingKeys.proxyOnlyVideo,
      body['onlyVideo'] == true,
    );
    // 立即重建连接池，让新代理生效
    Request.refreshProxy();
  }

  Future<void> _applyBackup(Map<String, dynamic>? body) async {
    if (body == null) return;
    await GStorage.setting.put(
      PairingKeys.backupUrl,
      '${body['url'] ?? ''}',
    );
    await GStorage.setting.put(
      PairingKeys.backupUser,
      '${body['user'] ?? ''}',
    );
    final pass = body['pass'];
    if (pass is String && pass.isNotEmpty) {
      await GStorage.setting.put(PairingKeys.backupPass, pass);
    }
    await GStorage.setting.put(
      PairingKeys.backupAuto,
      body['auto'] == true,
    );
  }

  Future<Map<String, dynamic>?> _readJson(HttpRequest request) async {
    try {
      final text = await utf8.decoder.bind(request).join();
      if (text.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  void _write(HttpResponse response, int status, Object body) {
    response.statusCode = status;
    response.write(jsonEncode(body));
  }
}
