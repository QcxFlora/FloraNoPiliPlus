// Flora 手机配对端（独立工程）
//
// 只做三件事：配对、下发代理配置、下发备份配置。不播放、不加载播放器插件，
// 因此包体小、启动快，也不会被电视端的原生库拖累。
//
// 与电视端共享的只有协议常量（下面 PairingProtocol），字段名必须和服务端一致。

import 'package:fluent_ui/fluent_ui.dart';
import 'package:dio/dio.dart';

/// 协议常量：与电视端 `lib/services/pairing/pairing_protocol.dart` 保持一致
abstract final class PairingProtocol {
  static const int defaultPort = 8765;
  static const String pair = '/pair';
  static const String status = '/status';
  static const String proxy = '/config/proxy';
  static const String backup = '/config/backup';
  static const String unpair = '/unpair';
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // release 下构建异常默认只留黑屏，这里把异常画到屏幕上
  ErrorWidget.builder = (details) => Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xFF1F1F1F),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Text(
            '界面异常：\n${details.exceptionAsString()}',
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      ),
    ),
  );
  runApp(const PhoneApp());
}

class PhoneApp extends StatelessWidget {
  const PhoneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return FluentApp(
      title: 'Flora 配对',
      debugShowCheckedModeBanner: false,
      theme: FluentThemeData(
        accentColor: Colors.blue,
        brightness: Brightness.dark,
      ),
      home: const PhoneHome(),
    );
  }
}

class PhoneHome extends StatefulWidget {
  const PhoneHome({super.key});

  @override
  State<PhoneHome> createState() => _PhoneHomeState();
}

class _PhoneHomeState extends State<PhoneHome> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    // fluent_ui 4.18 的 NavigationView 只接受 pane 或 content **二选一**：
    // 两个都给会踩断言；release 下断言失效，content 被静默忽略，正文区就是一片黑。
    // 4.18 里正文来自 PaneItem.body（没有 NavigationBody 这个类）。
    return NavigationView(
      pane: NavigationPane(
        selected: _index,
        onChanged: (i) => setState(() => _index = i),
        displayMode: PaneDisplayMode.compact,
        items: [
          // PaneItem 没有 const 构造函数，这里不能加 const
          PaneItem(
            icon: const Icon(FluentIcons.link),
            title: const Text('配对'),
            body: const _PairPage(),
          ),
          PaneItem(
            icon: const Icon(FluentIcons.globe),
            title: const Text('代理'),
            body: const _ProxyPage(),
          ),
          PaneItem(
            icon: const Icon(FluentIcons.cloud),
            title: const Text('备份'),
            body: const _BackupPage(),
          ),
        ],
      ),
    );
  }
}

// ---------------- 通信 ----------------

abstract final class Session {
  static PhoneClient? client;
  static bool get paired => client?.hasToken == true;
}

class PhoneClient {
  PhoneClient({required this.ip, required this.port});

  final String ip;
  final int port;
  String? _token;

  bool get hasToken => (_token ?? '').isNotEmpty;

  Dio get _dio => Dio(
    BaseOptions(
      baseUrl: 'http://$ip:$port',
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 8),
      headers: {
        if (hasToken) 'Authorization': 'Bearer $_token',
      },
    ),
  );

  Future<String> pair(String code) async {
    final res = await _dio.post<Map<String, dynamic>>(
      PairingProtocol.pair,
      data: {'code': code, 'name': '手机'},
    );
    final token = '${res.data?['token'] ?? ''}';
    if (token.isEmpty) throw const PhoneException('电视没有返回 token');
    _token = token;
    return '${res.data?['tv'] ?? '电视'}';
  }

  Future<void> pushProxy(String host, String port, bool onlyVideo) async {
    await _dio.post<Map<String, dynamic>>(
      PairingProtocol.proxy,
      data: {'host': host, 'port': port, 'onlyVideo': onlyVideo},
    );
  }

  Future<void> pushBackup(
    String url,
    String user,
    String pass,
    bool auto,
  ) async {
    await _dio.post<Map<String, dynamic>>(
      PairingProtocol.backup,
      data: {'url': url, 'user': user, 'pass': pass, 'auto': auto},
    );
  }
}

class PhoneException implements Exception {
  const PhoneException(this.message);
  final String message;
  @override
  String toString() => message;
}

String describeError(Object e) {
  if (e is PhoneException) return e.message;
  if (e is DioException) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return '连接超时，确认手机和电视在同一个 WiFi';
      case DioExceptionType.connectionError:
        return '连不上电视，检查 IP 和端口';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode;
        if (code == 401) return '配对已失效，请重新配对';
        if (code == 403) return '配对码无效或已过期';
        return '电视返回错误（HTTP $code）';
      default:
        return '请求失败：${e.message}';
    }
  }
  return '$e';
}

// ---------------- 页面 ----------------

class _PairPage extends StatefulWidget {
  const _PairPage();

  @override
  State<_PairPage> createState() => _PairPageState();
}

class _PairPageState extends State<_PairPage> {
  final _ip = TextEditingController();
  final _port = TextEditingController(text: '${PairingProtocol.defaultPort}');
  final _code = TextEditingController();
  String _status = '未配对';
  bool _busy = false;

  @override
  void dispose() {
    _ip.dispose();
    _port.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    final ip = _ip.text.trim();
    final port = int.tryParse(_port.text.trim());
    final code = _code.text.trim();
    if (ip.isEmpty || port == null || code.length != 6) {
      setState(() => _status = '请填写电视 IP、端口和 6 位配对码');
      return;
    }
    setState(() {
      _busy = true;
      _status = '正在配对…';
    });
    try {
      final client = PhoneClient(ip: ip, port: port);
      final tv = await client.pair(code);
      Session.client = client;
      if (!mounted) return;
      setState(() => _status = '已配对：$tv（$ip:$port）');
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Section(
      title: '配对你的电视',
      subtitle: '电视端打开「设置 → 手机配对」，屏幕上会显示 IP、端口和 6 位配对码。',
      children: [
        TextBox(controller: _ip, placeholder: '电视 IP，例如 192.168.1.23'),
        const SizedBox(height: 10),
        TextBox(controller: _port, placeholder: '端口，默认 8765'),
        const SizedBox(height: 10),
        TextBox(controller: _code, placeholder: '6 位配对码'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _pair,
          child: Text(_busy ? '配对中…' : '配对'),
        ),
        const SizedBox(height: 14),
        Text('状态：$_status'),
      ],
    );
  }
}

class _ProxyPage extends StatefulWidget {
  const _ProxyPage();

  @override
  State<_ProxyPage> createState() => _ProxyPageState();
}

class _ProxyPageState extends State<_ProxyPage> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '7890');
  bool _onlyVideo = true;
  String _status = '';

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _push() async {
    final client = Session.client;
    if (client == null) {
      setState(() => _status = '请先完成配对');
      return;
    }
    final host = _host.text.trim();
    if (host.isEmpty) {
      setState(() => _status = '请填写手机代理地址');
      return;
    }
    setState(() => _status = '下发中…');
    try {
      await client.pushProxy(host, _port.text.trim(), _onlyVideo);
      if (!mounted) return;
      setState(() => _status = '已下发到电视');
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Section(
      title: '代理设置',
      subtitle: '电视只把 B 站视频与港澳台片源请求转发到手机，其余流量直连，避免手机发热耗电。',
      children: [
        TextBox(controller: _host, placeholder: '手机代理地址，例如 192.168.1.10'),
        const SizedBox(height: 10),
        TextBox(controller: _port, placeholder: '端口，默认 7890'),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(child: Text('仅代理视频流量（推荐）')),
            ToggleSwitch(
              checked: _onlyVideo,
              onChanged: (v) => setState(() => _onlyVideo = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _push, child: const Text('下发到电视')),
        if (_status.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(_status),
        ],
      ],
    );
  }
}

class _BackupPage extends StatefulWidget {
  const _BackupPage();

  @override
  State<_BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<_BackupPage> {
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _auto = false;
  String _status = '';

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _push() async {
    final client = Session.client;
    if (client == null) {
      setState(() => _status = '请先完成配对');
      return;
    }
    setState(() => _status = '下发中…');
    try {
      await client.pushBackup(
        _url.text.trim(),
        _user.text.trim(),
        _pass.text,
        _auto,
      );
      if (!mounted) return;
      setState(() => _status = '已下发到电视');
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Section(
      title: '备份设置',
      subtitle: '电视端备份文件名为 floranopiliplus_*，与原版 PiliPlus 不会互相覆盖。',
      children: [
        TextBox(
          controller: _url,
          placeholder: 'WebDAV 地址，例如 https://dav.example.com/bili',
        ),
        const SizedBox(height: 10),
        TextBox(controller: _user, placeholder: '账号'),
        const SizedBox(height: 10),
        TextBox(controller: _pass, placeholder: '密码', obscureText: true),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(child: Text('自动备份')),
            ToggleSwitch(
              checked: _auto,
              onChanged: (v) => setState(() => _auto = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _push, child: const Text('下发到电视')),
        if (_status.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(_status),
        ],
      ],
    );
  }
}

class Section extends StatelessWidget {
  const Section({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF202020),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            child: Text(
              title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text(
              subtitle,
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}
