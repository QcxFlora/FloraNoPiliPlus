import 'dart:io';

import 'package:dio/dio.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';

/// 手机端与电视通信的客户端。
///
/// 只做三件事：配对换 token、下发代理配置、下发备份配置。
/// 所有请求都直连局域网 IP，不经过任何中转服务器。
class PairingClient {
  PairingClient({required this.ip, required this.port, String? token})
    : _token = token;

  final String ip;
  final int port;
  String? _token;

  bool get hasToken => (_token ?? '').isNotEmpty;

  String get baseUrl => 'http://$ip:$port';

  Dio get _dio => Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 8),
      sendTimeout: const Duration(seconds: 6),
      headers: {
        if (hasToken) HttpHeaders.authorizationHeader: 'Bearer $_token',
      },
    ),
  );

  /// 用一次性码换长期 token
  Future<({String token, String tv})> pair({
    required String code,
    required String deviceName,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      PairingProtocol.pair,
      data: {'code': code, 'name': deviceName},
    );
    final token = '${res.data?['token'] ?? ''}';
    if (token.isEmpty) throw const PairingException('电视没有返回 token');
    _token = token;
    return (token: token, tv: '${res.data?['tv'] ?? '电视'}');
  }

  Future<Map<String, dynamic>> status() async {
    final res = await _dio.get<Map<String, dynamic>>(PairingProtocol.status);
    return res.data ?? const {};
  }

  Future<void> pushProxy({
    required String host,
    required String port,
    required bool onlyVideo,
  }) async {
    await _dio.post<Map<String, dynamic>>(
      PairingProtocol.proxy,
      data: {'host': host, 'port': port, 'onlyVideo': onlyVideo},
    );
  }

  Future<void> pushBackup({
    required String url,
    required String user,
    required String pass,
    required bool auto,
  }) async {
    await _dio.post<Map<String, dynamic>>(
      PairingProtocol.backup,
      data: {'url': url, 'user': user, 'pass': pass, 'auto': auto},
    );
  }

  Future<void> unpair() async {
    await _dio.post<Map<String, dynamic>>(PairingProtocol.unpair);
    _token = null;
  }
}

class PairingException implements Exception {
  const PairingException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 把 Dio 的异常翻译成人话，避免界面直接甩一串英文堆栈
String describeError(Object error) {
  if (error is PairingException) return error.message;
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return '连接超时，确认手机和电视在同一个 WiFi';
      case DioExceptionType.connectionError:
        return '连不上电视，检查 IP 和端口是否正确';
      case DioExceptionType.badResponse:
        final code = error.response?.statusCode;
        if (code == 401) return '配对已失效，请重新配对';
        if (code == 403) return '配对码无效或已过期';
        return '电视返回错误（HTTP $code）';
      default:
        return '请求失败：${error.message}';
    }
  }
  return '$error';
}
