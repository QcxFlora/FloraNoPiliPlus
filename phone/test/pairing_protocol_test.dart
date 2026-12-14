import 'dart:convert';
import 'dart:io';

import 'package:flora_phone/main.dart';
import 'package:flora_phone/pairing_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

// The TV is a separate Flutter project. Read its actual QR encoder in this test.
// ignore: avoid_relative_lib_imports
import '../../lib/services/pairing/pairing_protocol.dart' as tv;

void main() {
  test('手机接受电视生成的私网二维码，保留端口和配对码前导零', () {
    for (final ip in [
      '10.0.0.10',
      '172.16.0.10',
      '172.31.0.10',
      '192.168.1.23',
    ]) {
      final raw = tv.PairingProtocol.qrPayload(
        ip: ip,
        port: 54321,
        code: '001234',
      );
      expect(PairingProtocol.parseQr(raw), (
        ip: ip,
        port: 54321,
        code: '001234',
      ));
    }
  });

  test('拒绝登录二维码、非私网目标和不符合配对协议的内容', () {
    const raw = 'floranopili://pair?ip=192.168.1.23&port=8765&code=001234';
    for (final invalid in [
      'https://passport.bilibili.com/',
      raw.replaceFirst('pair?', 'pair/path?'),
      raw.replaceFirst('pair?', 'other@pair?'),
      raw.replaceFirst('192.168.1.23', '127.0.0.1'),
      raw.replaceFirst('192.168.1.23', '172.32.0.1'),
      raw.replaceFirst('192.168.1.23', '192.168.1.256'),
      raw.replaceFirst('192.168.1.23', '8.8.8.8'),
      raw.replaceFirst('8765', '65536'),
      raw.replaceFirst('8765', '0'),
      raw.replaceFirst('001234', '12345'),
      raw.replaceFirst('001234', '001234%0A'),
      raw.replaceFirst('001234', '%FF'),
      '$raw&code=123456',
      '$raw&other=1',
      '$raw#fragment',
    ]) {
      expect(PairingProtocol.parseQr(invalid), isNull, reason: invalid);
    }
  });

  test('原有配对接口发放令牌，后续代理和备份请求携带令牌', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final requests = <Map<String, Object?>>[];
    server.listen((request) async {
      requests.add({
        'method': request.method,
        'path': request.uri.path,
        'auth': request.headers.value(HttpHeaders.authorizationHeader),
        'body': jsonDecode(await utf8.decoder.bind(request).join()),
      });
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == tv.PairingProtocol.pair) {
        request.response.write(
          jsonEncode({'token': 'test-token', 'tv': '测试电视'}),
        );
      } else {
        request.response.write(jsonEncode({'ok': true}));
      }
      await request.response.close();
    });

    final client = PhoneClient(ip: server.address.address, port: server.port);
    expect(await client.pair('001234'), '测试电视');
    await client.pushProxy('192.168.1.2', '7890', true);
    await client.runBackup('https://dav.example.com', 'test', 'test-pass');

    expect(requests, [
      {
        'method': 'POST',
        'path': tv.PairingProtocol.pair,
        'auth': null,
        'body': {'code': '001234', 'name': '手机'},
      },
      {
        'method': 'POST',
        'path': tv.PairingProtocol.proxy,
        'auth': 'Bearer test-token',
        'body': {'host': '192.168.1.2', 'port': '7890', 'onlyVideo': true},
      },
      {
        'method': 'POST',
        'path': tv.PairingProtocol.backupRun,
        'auth': 'Bearer test-token',
        'body': {
          'url': 'https://dav.example.com',
          'user': 'test',
          'pass': 'test-pass',
        },
      },
    ]);
  });
}
