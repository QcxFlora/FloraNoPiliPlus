import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:hive_ce/hive.dart';

abstract final class Accounts {
  static late final Box<LoginAccount> account;
  static final List<Account> accountMode = List.filled(
    AccountType.values.length,
    AnonymousAccount(),
  );
  static bool get isMainVip => Pref.userInfoCache?.vipStatus == 1;
  static bool get isVideoVip => main == video ? isMainVip : true;
  static Account get main => accountMode[AccountType.main.index];
  static Account get video => accountMode[AccountType.video.index];
  static Account get heartbeat => accountMode[AccountType.heartbeat.index];
  static Account get history {
    final heartbeat = Accounts.heartbeat;
    if (heartbeat is AnonymousAccount) {
      return Accounts.main;
    }
    return heartbeat;
  }
  // static set main(Account account) => set(AccountType.main, account);

  static Future<void> init() async {
    account = await Hive.openBox(
      'account',
      compactionStrategy: (int entries, int deletedEntries) {
        return deletedEntries > 2;
      },
    );
  }

  static Future<void> refresh() {
    for (final a in account.values) {
      for (final t in a.type) {
        accountMode[t.index] = a;
      }
    }
    return Future.wait(
      (accountMode.toSet()..removeWhere((i) => i.activated)).map(
        Request.buvidActive,
      ),
    );
  }

  static Future<void> clear() async {
    await account.clear();
    for (int i = 0; i < AccountType.values.length; i++) {
      accountMode[i] = AnonymousAccount();
    }
    await AnonymousAccount().delete();
    Request.buvidActive(AnonymousAccount());
  }

  /// 持久化一次新登录，并保留该 MID 在 Hive 中已有的账号角色。
  ///
  /// 先把旧记录/旧内存槽标记为 superseded，再写 Hive；只有写入成功后才替换
  /// 内存槽。迟到的旧响应随后调用 `onChange()` 会被拦截，不会把旧
  /// cookie/token 覆盖回新记录。
  static Future<void> saveLogin(LoginAccount login) async {
    final persisted = account.get(login.midStr);
    if (persisted != null) login.type.addAll(persisted.type);
    final superseded = <LoginAccount>[
      ?persisted,
      for (final slot in accountMode)
        if (slot is LoginAccount && slot.midStr == login.midStr) slot,
    ];
    for (final old in superseded) {
      old.markSuperseded();
    }
    try {
      await login.onChange();
    } catch (_) {
      for (final old in superseded) {
        old.markSuperseded(false);
      }
      rethrow;
    }
    for (int i = 0; i < AccountType.values.length; i++) {
      if (accountMode[i].mid == login.mid) {
        accountMode[i] = login;
      }
    }
  }

  static Future<void> deleteAll(Set<Account> accounts) async {
    // 已替换的旧对象不再代表该 MID 的当前记录；删除它不能清掉新登录的槽位，
    // 也不能删掉 Hive 里的新记录。
    accounts = accounts
        .where((a) => a is! LoginAccount || !a.superseded)
        .toSet();
    final isLoginMain = Accounts.main.isLogin;
    for (int i = 0; i < AccountType.values.length; i++) {
      if (accounts.contains(accountMode[i])) {
        accountMode[i] = AnonymousAccount();
      }
    }
    await Future.wait(accounts.map((i) => i.delete()));
    if (isLoginMain && !Accounts.main.isLogin) {
      await LoginUtils.onLogoutMain();
    }
  }

  static Future<void> set(AccountType key, Account account) async {
    final oldAccount = accountMode[key.index]..type.remove(key);
    accountMode[key.index] = account..type.add(key);
    await Future.wait([?account.onChange(), ?oldAccount.onChange()]);
    if (!account.activated) await Request.buvidActive(account);
    switch (key) {
      case AccountType.main:
        await (account.isLogin
            ? LoginUtils.onLoginMain()
            : LoginUtils.onLogoutMain());
        break;
      case AccountType.heartbeat:
        MineController.anonymity.value = !account.isLogin;
        break;
      default:
        break;
    }
  }

  @pragma("vm:prefer-inline")
  static Account get(AccountType key) {
    return accountMode[key.index];
  }

  static Future<void> importJsonAccount(Map<String, dynamic> json) async {
    if (PlatformUtils.isTv) {
      throw UnsupportedError('电视端仅支持扫码登录，无法导入登录信息');
    }
    final res = json.map(
      (key, value) => MapEntry(key, LoginAccount.fromJson(value)),
    );
    await Accounts.account.putAll(res);
    await Accounts.refresh();
    MineController.anonymity.value = !Accounts.heartbeat.isLogin;
    if (Accounts.main.isLogin) {
      await LoginUtils.onLoginMain();
    }
  }
}
