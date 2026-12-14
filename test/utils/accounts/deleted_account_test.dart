import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

LoginAccount _account([String accessKey = 'access-key']) => LoginAccount(
  BiliCookieJar.fromJson({
    'DedeUserID': '123',
    'bili_jct': 'csrf',
  }),
  accessKey,
  'refresh-token',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-account-test-');
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    // LoginAccount serialization reads Pref.buvid through these boxes.
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');
    Accounts.account = await Hive.openBox<LoginAccount>('account');
  });

  setUp(() async {
    await Accounts.account.clear();
    for (var i = 0; i < AccountType.values.length; i++) {
      Accounts.accountMode[i] = AnonymousAccount();
    }
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('late account changes cannot recreate a deleted account', () async {
    final account = _account();
    await account.onChange();
    expect(Accounts.account.containsKey('123'), isTrue);

    final lateResponse = Completer<void>();
    final persistLateResponse = lateResponse.future.then((_) {
      account.cookieJar.saveFromResponse(
        Uri.parse('https://www.bilibili.com'),
        [Cookie('SESSDATA', 'late-cookie')..setBiliDomain()],
      );
      return account.onChange();
    });

    await account.delete();
    lateResponse.complete();
    await persistLateResponse;

    expect(Accounts.account.containsKey('123'), isFalse);
  });

  test(
    'delete tombstone is active before asynchronous deletion completes',
    () async {
      final account = _account();
      await account.onChange();

      final deletion = account.delete();
      await account.onChange();
      await deletion;

      expect(Accounts.account.containsKey('123'), isFalse);
    },
  );

  test('same MID re-scan keeps persisted account roles', () async {
    final old = _account('old-access');
    old.type.addAll({AccountType.main, AccountType.heartbeat});
    await old.onChange();
    Accounts.accountMode[AccountType.main.index] = old;
    Accounts.accountMode[AccountType.heartbeat.index] = old;

    final fresh = _account('new-access');
    await Accounts.saveLogin(fresh);

    final stored = Accounts.account.get('123');
    expect(stored, same(fresh));
    expect(stored!.accessKey, 'new-access');
    expect(stored.type, {AccountType.main, AccountType.heartbeat});
    expect(Accounts.accountMode[AccountType.main.index], same(fresh));
    expect(Accounts.accountMode[AccountType.heartbeat.index], same(fresh));
  });

  test(
    'late response of a superseded object cannot overwrite the fresh record',
    () async {
      final old = _account('old-access');
      old.type.add(AccountType.main);
      await old.onChange();
      Accounts.accountMode[AccountType.main.index] = old;

      final fresh = _account('new-access');
      await Accounts.saveLogin(fresh);

      // AccountManager._saveCookies() finishes with account.onChange().
      await old.onChange();

      final stored = Accounts.account.get('123');
      expect(stored, same(fresh));
      expect(stored!.accessKey, 'new-access');
      expect(stored.type, {AccountType.main});
    },
  );

  test('deleting a superseded object keeps the fresh record', () async {
    final old = _account('old-access');
    old.type.add(AccountType.main);
    await old.onChange();
    Accounts.accountMode[AccountType.main.index] = old;

    final fresh = _account('new-access');
    await Accounts.saveLogin(fresh);

    await Accounts.deleteAll({old});

    expect(Accounts.account.get('123'), same(fresh));
    expect(Accounts.accountMode[AccountType.main.index], same(fresh));

    await old.delete();
    expect(Accounts.account.get('123'), same(fresh));
  });
}
