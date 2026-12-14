import 'dart:async';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';

/// 配对保活片源的唯一解析目标。
///
/// 该视频只在电脑/电视端由现有登录账号解析出地址，手机端自行在线播放；
/// 本模块只返回 CDN 的临时播放地址。Cookie、access_key 与上游完整响应
/// 都留在配对设备，不调用播放/心跳上报。
const String _keepAliveBvid = 'BV1Pf17zdEZn';

/// 优先传统低码率 MP4，片源无 480P MP4 时再尝试 360P。
const _keepAliveQualities = [32, 16];

/// 旧版 durl MP4 的 H.264 codecid。
const int _avcCodecId = 7;

/// 解析保活片源失败时抛出的类型化异常。
///
/// [code] 只会是 `no_login`、`no_stream` 或 `resolve_failed`；[message]
/// 是可展示的固定说明，不包含上游响应、URL 或任何账号信息。
class KeepAliveStreamException implements Exception {
  const KeepAliveStreamException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'KeepAliveStreamException($code): $message';
}

const String _noLoginMessage = '电脑/电视端尚未登录可用的 B 站账号。';
const String _noStreamMessage = '当前账号没有可直接在线播放的带音频单段 H.264 MP4 流。';
const String _resolveFailedMessage = '解析视频流失败，请稍后重试。';

/// 受信 B 站视频 CDN 后缀。不接受其他域名、用户信息或非 HTTPS 地址。
const Set<String> _trustedCdnSuffixes = <String>{
  'bilivideo.com',
  'bilivideo.cn',
};

/// 可能携带账号或设备信息的查询参数名（小写比较）。
///
/// CDN 的签名可能覆盖 `mid` 等查询值。保留上游地址中的数字 `mid`，
/// 不另取登录资料，也不改写签名。`buvid` 仅允许空的占位值。
const Set<String> _sensitiveQueryKeys = <String>{
  'access_key',
  'accesskey',
  'access_token',
  'refresh_token',
  'token',
  'auth',
  'authorization',
  'cookie',
  'cookies',
  'sessdata',
  'dedeuserid',
  'dedeuserid__ckmd5',
  'bili_jct',
  'csrf',
  'csrf_token',
  'vmid',
  'buvid3',
  'buvid4',
  'b_nut',
  'uid',
  'userid',
  'user_id',
  'sid',
  'session',
  'session_id',
  'appkey',
  'sign',
  'ticket',
  'passport',
  'credential',
  'credentials',
  'login',
  'password',
  'pwd',
  'username',
  'secret',
  'refresh',
};

/// 根代理直接调用的入口；与 [KeepAliveStream.resolveKeepAliveStream] 等价。
Future<Uri> resolveKeepAliveStream() {
  return KeepAliveStream.resolveKeepAliveStream();
}

abstract final class KeepAliveStream {
  /// 用当前已登录的 B 站账号解析固定视频的单段 MP4 地址。
  ///
  /// 账号口径与现有播放一致：优先使用项目里的「视频取流」账号；它未登录
  /// 而主账号已登录时使用主账号。请求始终显式绑定选中的账号，不会退化成
  /// 匿名取流。
  ///
  /// 只做详情（cid）与普通 playurl 解析，不调用任何播放上报接口，也不
  /// 访问返回的 CDN 地址。
  static Future<Uri> resolveKeepAliveStream() async {
    final Account? account = _activeAccount();
    if (account == null) {
      throw const KeepAliveStreamException('no_login', _noLoginMessage);
    }

    final int cid = await _resolveCid();
    for (final quality in _keepAliveQualities) {
      final data = await _requestPlayUrl(account, cid, quality);
      final uri = _pickPlayableUrl(data);
      if (uri != null) return uri;
    }
    throw const KeepAliveStreamException('no_stream', _noStreamMessage);
  }

  static Account? _activeAccount() {
    try {
      final video = Accounts.video;
      if (video.isLogin) return video;
      final main = Accounts.main;
      if (main.isLogin) return main;
    } catch (_) {
      // 账号存储尚未初始化或不可读时，等同没有可用登录态。
      return null;
    }
    return null;
  }

  static Future<int> _resolveCid() async {
    try {
      final result = await VideoHttp.videoIntro(bvid: _keepAliveBvid);
      if (result case Success(:final response)) {
        final cid = response.cid;
        if (cid != null && cid > 0) return cid;
      }
    } catch (_) {
      // 不透传网络/解析细节，避免把上游响应或账号信息带回给调用方。
    }
    throw const KeepAliveStreamException(
      'resolve_failed',
      _resolveFailedMessage,
    );
  }

  static Future<Map<dynamic, dynamic>> _requestPlayUrl(
    Account account,
    int cid,
    int quality,
  ) async {
    try {
      final params = await WbiSign.makSign(<String, Object>{
        'bvid': _keepAliveBvid,
        'cid': cid,
        'qn': quality,
        // 1 = durl（MP4/FLV 单段流），不请求 DASH。
        'fnval': 1,
        'fnver': 0,
        'fourk': 0,
      });
      final response = await Request().get<dynamic>(
        Api.ugcUrl,
        queryParameters: params,
        options: Options(
          responseType: ResponseType.json,
          // 显式使用上面确认已登录的那个账号，而不是依赖路径映射或默认值。
          extra: <String, dynamic>{'account': account},
        ),
      );
      final body = response.data;
      if (body is! Map) {
        throw const KeepAliveStreamException(
          'resolve_failed',
          _resolveFailedMessage,
        );
      }
      if (body['code'] != 0) {
        throw const KeepAliveStreamException(
          'resolve_failed',
          _resolveFailedMessage,
        );
      }
      final data = body['data'];
      if (data is! Map) {
        throw const KeepAliveStreamException(
          'resolve_failed',
          _resolveFailedMessage,
        );
      }
      return data;
    } on KeepAliveStreamException {
      rethrow;
    } catch (_) {
      throw const KeepAliveStreamException(
        'resolve_failed',
        _resolveFailedMessage,
      );
    }
  }

  /// 从 playurl 的 durl 中选出唯一一段、带音频的 MP4 候选地址。
  ///
  /// 多段、DASH、非 MP4 或非 H.264 都视为 `no_stream`，不拼接也不自行
  /// 合并音视频轨。同一段的备用镜像按顺序作为候选交给安全校验。
  static Uri? _pickPlayableUrl(Map<dynamic, dynamic> data) {
    final format = data['format'];
    if (format is! String || !format.toLowerCase().startsWith('mp4')) return null;

    final codecId = data['video_codecid'];
    if (codecId != null && codecId != _avcCodecId) return null;

    final durl = data['durl'];
    if (durl is! List || durl.length != 1) return null;
    final segment = durl.single;
    if (segment is! Map) return null;

    final candidates = <String>[];
    final primary = segment['url'];
    if (primary is String && primary.isNotEmpty) candidates.add(primary);
    final backups = segment['backup_url'];
    if (backups is List) {
      for (final backup in backups) {
        if (backup is String && backup.isNotEmpty) candidates.add(backup);
      }
    }
    for (final raw in candidates) {
      final uri = _safeStreamUri(raw);
      if (uri != null) return uri;
    }
    return null;
  }

  /// 只接受 HTTPS、无用户信息、受信 B 站视频 CDN 后缀、MP4 路径，且不带
  /// 账号/认证查询参数的地址。返回值的查询串保持原样，避免破坏 CDN 签名。
  static Uri? _safeStreamUri(String raw) {
    if (raw.length > 8192 || RegExp(r'[\s\\]').hasMatch(raw)) return null;
    final Uri uri;
    try {
      uri = Uri.parse(raw);
    } on FormatException {
      return null;
    }
    if (uri.scheme != 'https') return null;
    if (!uri.hasAuthority || uri.authority.contains('@') || uri.hasFragment) {
      return null;
    }
    if (uri.host.isEmpty || !_isTrustedCdnHost(uri.host)) return null;
    if (uri.port != 443) return null;
    if (!uri.path.toLowerCase().endsWith('.mp4')) return null;

    final query = uri.queryParametersAll;
    for (final entry in query.entries) {
      final name = entry.key.toLowerCase();
      final values = entry.value;
      if (name == 'mid') {
        if (values.any((value) => !RegExp(r'^[0-9]{1,20}$').hasMatch(value))) {
          return null;
        }
        continue;
      }
      if (name == 'buvid') {
        // 只允许空值；实际设备/账号 buvid 一律拒绝。
        if (values.any((value) => value.isNotEmpty)) return null;
        continue;
      }
      if (_sensitiveQueryKeys.contains(name)) return null;
    }
    return uri;
  }

  static bool _isTrustedCdnHost(String host) {
    final normalized = host.toLowerCase();
    if (normalized.isEmpty ||
        normalized.startsWith('.') ||
        normalized.endsWith('.') ||
        normalized.contains('..')) {
      return false;
    }
    for (final suffix in _trustedCdnSuffixes) {
      if (normalized == suffix || normalized.endsWith('.$suffix')) {
        return true;
      }
    }
    return false;
  }
}
