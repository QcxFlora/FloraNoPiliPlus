import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/services/pairing/keepalive_stream.dart';
import 'package:PiliPlus/services/pairing/pairing_backup.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// 电视端的局域网配对服务。
///
/// 设计原则：
/// - 通过局域网地址配对；
/// - 除 `/pair` 与 `/ping` 外全部要求 `Authorization: Bearer <token>`；
/// - 配对码一次性、两分钟过期，防重放；
/// - 只对已配对的手机开放备份操作和指定视频的取流。
class TvPairingServer {
  TvPairingServer._()
    : _loopbackOnly = false,
      _resolveStream = resolveKeepAliveStream,
      _runBackup = runPairingBackup;

  @visibleForTesting
  TvPairingServer.loopbackForTest({
    Future<Uri> Function() resolveStream = resolveKeepAliveStream,
    Future<void> Function(PairingBackupConfig) runBackup = runPairingBackup,
  }) : _loopbackOnly = true,
       _resolveStream = resolveStream,
       _runBackup = runBackup;

  static final TvPairingServer instance = TvPairingServer._();

  final bool _loopbackOnly;
  final Future<Uri> Function() _resolveStream;
  final Future<void> Function(PairingBackupConfig) _runBackup;
  bool _resolvingStream = false;
  bool _backingUp = false;
  HttpServer? _server;
  int _generation = 0;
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
    final generation = _generation;
    final ip = _loopbackOnly
        ? InternetAddress.loopbackIPv4.address
        : await localIp();
    if (generation != _generation) throw StateError('配对页已关闭');
    if (_server == null) {
      final address = _loopbackOnly
          ? InternetAddress.loopbackIPv4
          : InternetAddress.anyIPv4;
      final port = _loopbackOnly ? 0 : PairingProtocol.defaultPort;
      HttpServer server;
      try {
        server = await HttpServer.bind(address, port);
      } on SocketException {
        if (port == 0) rethrow;
        // 端口被占时改用系统分配的端口，并在二维码里带上实际值。
        server = await HttpServer.bind(address, 0);
      }
      if (generation != _generation) {
        await server.close(force: true);
        throw StateError('配对页已关闭');
      }
      _server = server;
      _port = server.port;
      server.listen(_handle, onError: (Object _) {});
    }
    regenerateCode();
    return ip;
  }

  void regenerateCode() {
    _code = List.generate(6, (_) => _random.nextInt(10)).join();
    _codeExpiresAt = DateTime.now().add(PairingProtocol.codeTtl);
  }

  Future<void> stop() async {
    _generation++;
    _codeExpiresAt = DateTime.fromMillisecondsSinceEpoch(0);
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }

  Future<void> unpair() async {
    await GStorage.setting.delete(PairingKeys.token);
    await GStorage.setting.delete(PairingKeys.peerName);
  }

  /// 返回手机扫码解析器可接受的局域网 IPv4。
  Future<String> localIp() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final nic in interfaces) {
      for (final addr in nic.addresses) {
        if (PairingProtocol.isLanIpv4(addr.address)) return addr.address;
      }
    }
    throw StateError('未找到局域网地址，请连接 Wi-Fi 或网线后重试。');
  }

  // ---------------- HTTP ----------------

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.headers.contentType = ContentType.json;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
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
        // 在异步保存前用掉一次性码，避免重复请求换出不同的 token。
        _codeExpiresAt = DateTime.fromMillisecondsSinceEpoch(0);
        final newToken = _newToken();
        await GStorage.setting.put(PairingKeys.token, newToken);
        await GStorage.setting.put(
          PairingKeys.peerName,
          '${body['name'] ?? '手机'}',
        );
        _write(response, HttpStatus.ok, {
          'token': newToken,
          'tv': tvName,
          'port': _port,
        });
        return;
      }

      final auth = request.headers.value(HttpHeaders.authorizationHeader);
      final pairingToken = token;
      if (pairingToken == null ||
          pairingToken.isEmpty ||
          auth != 'Bearer $pairingToken') {
        _write(response, HttpStatus.unauthorized, {'error': 'unauthorized'});
        return;
      }

      switch (path) {
        case PairingProtocol.connectionStatus:
          if (request.method != 'GET') {
            response.headers.set(HttpHeaders.allowHeader, 'GET');
            _write(response, HttpStatus.methodNotAllowed, {
              'error': 'method not allowed',
            });
            return;
          }
          _write(response, HttpStatus.ok, {'ok': true});
        case PairingProtocol.keepAliveStream:
          if (!_requirePost(request)) return;
          await _sendStream(response, pairingToken);
        case PairingProtocol.status:
          _write(response, HttpStatus.ok, {
            'tv': tvName,
            'paired': paired,
            'proxy': _proxyConfig(),
            'backup': _backupConfig(),
            'lastBackupAt': GStorage.setting.get(PairingKeys.lastBackupAt) ?? 0,
          });
        case PairingProtocol.proxy:
          await _applyProxy(await _readJson(request));
          _write(response, HttpStatus.ok, {
            'ok': true,
            'proxy': _proxyConfig(),
          });
        case PairingProtocol.backup:
          if (!_requirePost(request)) return;
          final config = parsePairingBackupConfig(await _readJson(request));
          if (config == null) {
            _write(response, HttpStatus.badRequest, {
              'error': '请填写有效的 WebDAV 地址',
            });
            return;
          }
          if (pairingToken != token) {
            _write(response, HttpStatus.unauthorized, {
              'error': 'unauthorized',
            });
            return;
          }
          await _applyBackup(config);
          _write(response, HttpStatus.ok, {
            'ok': true,
            'backup': _backupConfig(),
          });
        case PairingProtocol.backupRun:
          if (!_requirePost(request)) return;
          final config = parsePairingBackupConfig(await _readJson(request));
          if (config == null) {
            _write(response, HttpStatus.badRequest, {
              'error': '请填写有效的 WebDAV 地址',
            });
            return;
          }
          if (pairingToken != token) {
            _write(response, HttpStatus.unauthorized, {
              'error': 'unauthorized',
            });
            return;
          }
          await _performBackup(response, config);
        case PairingProtocol.unpair:
          await unpair();
          _write(response, HttpStatus.ok, {'ok': true});
        default:
          _write(response, HttpStatus.notFound, {'error': 'not found'});
      }
    } catch (_) {
      _write(response, HttpStatus.internalServerError, {'error': '配对设备操作失败'});
    } finally {
      await response.close();
    }
  }

  bool _requirePost(HttpRequest request) {
    if (request.method == 'POST') return true;
    request.response.headers.set(HttpHeaders.allowHeader, 'POST');
    _write(request.response, HttpStatus.methodNotAllowed, {
      'error': 'method not allowed',
    });
    return false;
  }

  Future<void> _sendStream(HttpResponse response, String pairingToken) async {
    if (_resolvingStream) {
      _write(response, HttpStatus.conflict, {'code': 'busy'});
      return;
    }
    _resolvingStream = true;
    try {
      final url = await _resolveStream().timeout(const Duration(seconds: 16));
      if (token != pairingToken) {
        _write(response, HttpStatus.unauthorized, {'error': 'unauthorized'});
        return;
      }
      _write(response, HttpStatus.ok, {'url': url.toString()});
    } on KeepAliveStreamException catch (error) {
      _write(response, HttpStatus.unprocessableEntity, {'code': error.code});
    } on TimeoutException {
      _write(response, HttpStatus.gatewayTimeout, {'code': 'resolve_failed'});
    } finally {
      _resolvingStream = false;
    }
  }

  Future<void> _performBackup(
    HttpResponse response,
    PairingBackupConfig config,
  ) async {
    if (_backingUp) {
      _write(response, HttpStatus.conflict, {'error': '设备正在备份，请稍后重试'});
      return;
    }
    _backingUp = true;
    try {
      await _runBackup(config);
      _write(response, HttpStatus.ok, {
        'ok': true,
        'lastBackupAt': GStorage.setting.get(PairingKeys.lastBackupAt),
      });
    } on PairingBackupException catch (error) {
      _write(response, HttpStatus.badGateway, {'error': error.message});
    } finally {
      _backingUp = false;
    }
  }

  String _newToken() {
    final bytes = List.generate(24, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Map<String, dynamic> _proxyConfig() => {
    'host': GStorage.setting.get(PairingKeys.proxyHost) ?? '',
    'port': GStorage.setting.get(PairingKeys.proxyPort) ?? '',
    'onlyVideo': GStorage.setting.get(PairingKeys.proxyOnlyVideo) ?? true,
  };

  Map<String, dynamic> _backupConfig() => {
    'url': GStorage.setting.get(PairingKeys.backupUrl) ?? '',
    'user': GStorage.setting.get(PairingKeys.backupUser) ?? '',
    // 密码不回传给手机，只告诉它有没有设置过
    'hasPass': ((GStorage.setting.get(PairingKeys.backupPass) as String?) ?? '')
        .isNotEmpty,
    'auto': GStorage.setting.get(PairingKeys.backupAuto) ?? false,
  };

  Future<void> _applyProxy(Map<String, dynamic>? body) async {
    if (body == null) return;
    await GStorage.setting.put(PairingKeys.proxyHost, '${body['host'] ?? ''}');
    await GStorage.setting.put(PairingKeys.proxyPort, '${body['port'] ?? ''}');
    await GStorage.setting.put(
      PairingKeys.proxyOnlyVideo,
      body['onlyVideo'] == true,
    );
    // 立即重建连接池，让新代理生效
    Request.refreshProxy();
  }

  Future<void> _applyBackup(PairingBackupConfig config) async {
    await GStorage.setting.putAll({
      PairingKeys.backupUrl: config.uri.toString(),
      PairingKeys.backupUser: config.username,
      PairingKeys.backupPass: config.password,
      PairingKeys.backupAuto: false,
    });
  }

  Future<Map<String, dynamic>?> _readJson(HttpRequest request) async {
    try {
      final body = BytesBuilder(copy: false);
      await for (final chunk in request) {
        if (body.length + chunk.length > 8192) return null;
        body.add(chunk);
      }
      final text = utf8.decode(body.takeBytes());
      if (text.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  void _write(HttpResponse response, int status, Object body) {
    response
      ..statusCode = status
      ..write(jsonEncode(body));
  }
}
