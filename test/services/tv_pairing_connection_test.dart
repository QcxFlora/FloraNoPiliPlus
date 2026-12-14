import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/pages/webdav/webdav.dart';
import 'package:PiliPlus/services/pairing/keepalive_stream.dart';
import 'package:PiliPlus/services/pairing/pairing_backup.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';
import 'package:PiliPlus/services/pairing/tv_pairing_server.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory temp;

  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('flora_pairing_status_');
    Hive.init(temp.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
  });

  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  test('取流与备份只能由已配对手机发起，响应不携带登录或备份配置', () async {
    final url = Uri.parse(
      'https://cdn.bilivideo.com/test.mp4?mid=0&deadline=123',
    );
    var resolutions = 0;
    var loggedIn = true;
    PairingBackupConfig? submitted;
    final server = TvPairingServer.loopbackForTest(
      resolveStream: () async {
        resolutions++;
        if (!loggedIn) throw const KeepAliveStreamException('no_login', '请先登录');
        return url;
      },
      runBackup: (config) async {
        submitted = config;
        await GStorage.setting.put(PairingKeys.lastBackupAt, 1234);
      },
    );
    addTearDown(server.stop);
    final ip = await server.start();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    addTearDown(() => client.close(force: true));

    Future<({int status, String? cache, Object? body})> request(
      String path, {
      String method = 'POST',
      String? token,
      Map<String, String>? data,
    }) async {
      final req = await client.openUrl(
        method,
        Uri.http('$ip:${server.port}', path),
      );
      if (token != null)
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (data != null) req.write(jsonEncode(data));
      final response = await req.close();
      return (
        status: response.statusCode,
        cache: response.headers.value(HttpHeaders.cacheControlHeader),
        body: jsonDecode(await utf8.decoder.bind(response).join()),
      );
    }

    const stream = PairingProtocol.keepAliveStream;
    const backup = PairingProtocol.backupRun;
    const config = {
      'url': 'https://dav.example.test/settings',
      'user': 'example',
      'pass': 'example-only',
    };
    await server.unpair();
    expect((await request(stream)).status, HttpStatus.unauthorized);
    expect(
      (await request(backup, data: config)).status,
      HttpStatus.unauthorized,
    );
    expect(resolutions, 0);
    expect(submitted, isNull);
    final pairing = await request(
      PairingProtocol.pair,
      data: {'code': server.code},
    );
    final token = (pairing.body as Map)['token'] as String;
    expect(
      (await request(stream, token: token, method: 'GET')).status,
      HttpStatus.methodNotAllowed,
    );
    final playable = await request(stream, token: token);
    expect(playable.status, HttpStatus.ok);
    expect(playable.cache, 'no-store');
    expect(playable.body, {'url': url.toString()});
    loggedIn = false;
    expect((await request(stream, token: token)).body, {'code': 'no_login'});

    final badConfig = {...config, 'url': 'file:///confidential'};
    expect(
      (await request(backup, token: token, data: badConfig)).status,
      HttpStatus.badRequest,
    );
    expect(submitted, isNull);
    await GStorage.setting.delete(PairingKeys.backupPass);
    final success = await request(backup, token: token, data: config);
    expect(success.status, HttpStatus.ok);
    expect(success.body, {'ok': true, 'lastBackupAt': 1234});
    expect(submitted?.username, 'example');
    expect(submitted?.password, 'example-only');
    expect(GStorage.setting.get(PairingKeys.backupPass), isNull);
  });

  test('配对生成的 WebDAV 归档保留普通设置，过滤凭证', () async {
    await GStorage.setting.putAll({
      'exampleSetting': true,
      'exampleApiKey': 'excluded',
      PairingKeys.token: 'excluded',
      PairingKeys.backupPass: 'excluded',
    });
    await GStorage.video.put('volume', 55);
    final archive = jsonDecode(buildFilteredSettingsBackup()) as Map;
    expect(archive['setting'], containsPair('exampleSetting', true));
    expect(archive['video'], {'volume': 55});
    expect(archive['setting'], isNot(contains(PairingKeys.token)));
    expect(archive['setting'], isNot(contains(PairingKeys.backupPass)));
    expect(archive['setting'], isNot(contains('exampleApiKey')));
  });

  test('连接检查仅接受有效配对令牌，不返回配置，撤销后拒绝', () async {
    await GStorage.setting.put(PairingKeys.proxyHost, 'test-proxy');
    await GStorage.setting.put(PairingKeys.backupUser, 'test-user');
    final server = TvPairingServer.loopbackForTest();
    addTearDown(server.stop);
    final ip = await server.start();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    addTearDown(() => client.close(force: true));

    Future<({int status, String? cache, String? allow, Object? body})> request(
      String verb,
      String path, {
      String? token,
      Map<String, Object>? body,
    }) async {
      final req = await client.openUrl(
        verb,
        Uri.http('$ip:${server.port}', path),
      );
      if (token != null)
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close();
      return (
        status: res.statusCode,
        cache: res.headers.value(HttpHeaders.cacheControlHeader),
        allow: res.headers.value(HttpHeaders.allowHeader),
        body: jsonDecode(await utf8.decoder.bind(res).join()),
      );
    }

    const path = PairingProtocol.connectionStatus;
    expect((await request('GET', path)).status, HttpStatus.unauthorized);
    final pairing = await request(
      'POST',
      PairingProtocol.pair,
      body: {'code': server.code},
    );
    expect(pairing.status, HttpStatus.ok);
    final token = (pairing.body as Map<String, dynamic>)['token'] as String;
    expect(token, matches(RegExp('^[0-9a-f]{48}\$')));
    expect(
      (await request('GET', path, token: 'invalid')).status,
      HttpStatus.unauthorized,
    );

    final valid = await request('GET', path, token: token);
    expect(valid.status, HttpStatus.ok);
    expect(valid.cache, 'no-store');
    expect(valid.body, {'ok': true});
    final badMethod = await request('POST', path, token: token);
    expect(badMethod.status, HttpStatus.methodNotAllowed);
    expect(badMethod.allow, 'GET');

    final oldStatus = await request(
      'GET',
      PairingProtocol.status,
      token: token,
    );
    expect(oldStatus.status, HttpStatus.ok);
    expect(
      (oldStatus.body as Map<String, dynamic>)['proxy']['host'],
      'test-proxy',
    );
    await server.unpair();
    expect(
      (await request('GET', path, token: token)).status,
      HttpStatus.unauthorized,
    );
  });
}
