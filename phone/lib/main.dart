// Flora 手机配对端（独立工程）
//
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flora_phone/pairing_protocol.dart';
import 'package:flora_phone/scan_page.dart';
import 'package:flora_phone/video_page.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';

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
  const PhoneApp({super.key, this.initialIndex = 0, this.fontFamily});

  final int initialIndex;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return FluentApp(
      title: 'Flora 配对',
      debugShowCheckedModeBanner: false,
      theme: FluentThemeData(
        accentColor: Colors.blue,
        brightness: Brightness.dark,
        fontFamily: fontFamily,
      ),
      home: PhoneHome(initialIndex: initialIndex),
    );
  }
}

class PhoneHome extends StatefulWidget {
  const PhoneHome({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<PhoneHome> createState() => _PhoneHomeState();
}

class _PhoneHomeState extends State<PhoneHome> {
  late int _index = widget.initialIndex;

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
            body: _PairPage(active: _index == 0),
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
  static String? tvName;
  static bool get paired => client?.hasToken == true;
}

class PhoneClient {
  PhoneClient({required this.ip, required this.port});

  final String ip;
  final int port;
  String? _token;

  bool get hasToken => _token?.isNotEmpty == true;

  Future<void> keepConnection() => _connection.invokeMethod<void>('start', {
    'host': ip,
    'port': port,
    'token': _token,
  });

  Dio get _dio => Dio(
    BaseOptions(
      baseUrl: 'http://$ip:$port',
      followRedirects: false,
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 8),
      headers: {if (hasToken) 'Authorization': 'Bearer $_token'},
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

  Future<void> runBackup(String url, String user, String pass) async {
    final client = _dio;
    try {
      final response = await client.post<Map<String, dynamic>>(
        PairingProtocol.backupRun,
        data: {'url': url, 'user': user, 'pass': pass},
        options: Options(receiveTimeout: const Duration(seconds: 60)),
      );
      if (response.data?['ok'] != true) {
        throw const PhoneException('设备未确认备份完成，请检查设备版本和 WebDAV 配置。');
      }
    } finally {
      client.close();
    }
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
        return '连接超时，请确认手机和电视在同一局域网，并保持电视配对页打开。';
      case DioExceptionType.connectionError:
        return '连不上电视，请确认在同一局域网，并在电视上刷新二维码后重试。';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode;
        if (code == 401) return '配对已失效，请重新扫码。';
        if (code == 403) return '二维码无效或已过期，请在电视上刷新二维码后重试。';
        if (code == 400) return '请检查 WebDAV 地址。';
        if (code == 409) return '设备正在处理，请稍后重试。';
        if (code == 502) return '备份失败，请检查 WebDAV 配置和设备网络。';
        return '设备返回错误（HTTP $code）';
      default:
        return '请求失败：${e.message}';
    }
  }
  return '$e';
}

// ---------------- 页面 ----------------

const _connection = MethodChannel('flora.phone/connection');

class _PairPage extends StatefulWidget {
  const _PairPage({required this.active});

  final bool active;

  @override
  State<_PairPage> createState() => _PairPageState();
}

class _PairPageState extends State<_PairPage> with WidgetsBindingObserver {
  String? _status;
  String? _connectionError;
  var _snapshot = const _KeepAliveSnapshot();
  bool _resumed =
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _busy = false;
  bool _connectionBusy = false;
  bool _refreshing = false;
  int _connectionRevision = 0;
  Timer? _statusTimer;

  bool get _keeping => _snapshot.active;

  // The foreground service reports when playback has actually started.
  bool get _playing => _snapshot.playback == 'playing';
  bool get _showSurface =>
      _playing &&
      _resumed &&
      widget.active &&
      defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _updateStatusTimer();
  }

  @override
  void didUpdateWidget(covariant _PairPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _updateStatusTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() => _resumed = state == AppLifecycleState.resumed);
    _updateStatusTimer();
  }

  void _updateStatusTimer() {
    _statusTimer?.cancel();
    if (!widget.active || !_resumed) {
      return;
    }
    unawaited(_refreshStatus());
    _statusTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _refreshStatus(),
    );
  }

  Future<void> _refreshStatus() async {
    if (!mounted ||
        !widget.active ||
        !_resumed ||
        _busy ||
        _connectionBusy ||
        _refreshing) {
      return;
    }
    _refreshing = true;
    final revision = _connectionRevision;
    final session = Session.client;
    try {
      final raw = await _connection.invokeMethod<Object?>('status');
      final snapshot = _KeepAliveSnapshot.fromMessage(raw);
      if (!mounted ||
          !widget.active ||
          !_resumed ||
          _connectionBusy ||
          _busy ||
          revision != _connectionRevision ||
          session != Session.client) {
        return;
      }
      setState(() {
        _snapshot = snapshot;
        if (snapshot.connection == 'unpaired') {
          Session.client = null;
          Session.tvName = null;
        }
      });
    } on MissingPluginException {
      // Render tests and unsupported hosts can still use the rest of the page.
    } on PlatformException {
      // Preserve the last received status on a failed status check.
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _toggleConnection() async {
    if (_busy || _connectionBusy) return;
    final client = Session.client;
    final stop = _keeping;
    if (!stop && client?.hasToken != true) return;
    _connectionRevision++;
    setState(() {
      _connectionBusy = true;
      _connectionError = null;
    });
    try {
      if (stop) {
        await _connection.invokeMethod<void>('stop');
      } else {
        await client!.keepConnection();
      }
      if (mounted) {
        setState(
          () => _snapshot = stop
              ? const _KeepAliveSnapshot()
              : const _KeepAliveSnapshot(
                  connection: 'checking',
                  playback: 'loading',
                ),
        );
      }
    } on MissingPluginException {
      if (mounted) setState(() => _connectionError = '连接保活需要 Android 手机。');
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _connectionError = switch (error.code) {
          'notification_permission_denied' => '请在系统设置允许 Flora 配对发送通知。',
          _ => '连接保活未能切换，请重试。',
        };
      });
    } finally {
      if (mounted) {
        setState(() => _connectionBusy = false);
        unawaited(_refreshStatus());
      }
    }
  }

  Future<void> _toggleMute() async {
    if (_connectionBusy || _snapshot.playback != 'playing') return;
    final muted = !_snapshot.muted;
    _connectionRevision++;
    setState(() {
      _connectionBusy = true;
      _connectionError = null;
    });
    var applied = false;
    try {
      applied = await _connection.invokeMethod<bool>('setMuted', muted) == true;
    } on PlatformException {
      // Let the status refresh settle any concurrent service shutdown.
    } on MissingPluginException {
      // Non-Android widgets can still render the rest of the UI.
    }
    if (!mounted) return;
    setState(() {
      _connectionBusy = false;
      _connectionError = applied ? null : '未能切换静音，请重试。';
    });
    unawaited(_refreshStatus());
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _scanAndPair() async {
    if (_busy || _connectionBusy || _keeping) return;
    setState(() => _busy = true);
    try {
      final target = await Navigator.of(context).push<PairingTarget>(
        FluentPageRoute<PairingTarget>(builder: (_) => const ScanPage()),
      );
      if (!mounted || target == null) return;
      setState(() => _status = '正在连接电视…');
      final client = PhoneClient(ip: target.ip, port: target.port);
      final tv = await client.pair(target.code);
      _connectionRevision++;
      try {
        // Reset any expired connection status before exposing the new pairing.
        await _connection.invokeMethod<void>('stop');
      } on MissingPluginException {
        // The rest of the pairing flow can run without the Android service.
      }
      Session.client = client;
      Session.tvName = tv;
      if (mounted) {
        setState(() {
          _status = null;
          _connectionError = null;
          _snapshot = const _KeepAliveSnapshot();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _status = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final typography = FluentTheme.of(context).typography;
    final connectionText = switch ((_snapshot.connection, _snapshot.playback)) {
      ('unpaired', _) => '配对已失效，请重新扫码',
      ('unreachable', _) => '配对设备暂不可达',
      (_, 'loading') => '正在解析并加载视频…',
      (_, 'playing') => '正在播放并保持连接',
      (_, 'ended') => '视频播完，保活已停止',
      _ => Session.paired ? '未开启' : '扫码配对后可开启',
    };
    final error = _connectionError ?? _snapshot.message;
    return Section(
      title: '配对你的电视',
      subtitle: '手机和电视或电脑连到同一局域网，再扫描「设置 → 手机配对」页的二维码。',
      children: [
        Text(_status ?? (Session.paired ? '已配对：${Session.tvName}' : '未配对')),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _busy || _connectionBusy || _keeping
                ? null
                : _scanAndPair,
            child: const Text('扫码配对'),
          ),
        ),
        const SizedBox(height: 22),
        const Divider(),
        const SizedBox(height: 14),
        Text('连接保活', style: typography.subtitle),
        const SizedBox(height: 5),
        Text(connectionText, style: typography.bodyStrong),
        const SizedBox(height: 8),
        Text(
          '请保持电视或电脑的配对页打开。',
          style: typography.caption,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_keeping)
              Button(
                key: const ValueKey('keepalive-stop'),
                style: ButtonStyle(
                  backgroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.disabled)) return null;
                    if (states.contains(WidgetState.pressed)) {
                      return const Color(0xFFCCD3DE);
                    }
                    if (states.contains(WidgetState.hovered)) {
                      return const Color(0xFFECF0F5);
                    }
                    return const Color(0xFFE2E7EE);
                  }),
                  foregroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.disabled)) return null;
                    return const Color(0xFF1C2533);
                  }),
                ),
                onPressed: !_busy && !_connectionBusy
                    ? _toggleConnection
                    : null,
                child: const Text('关闭保活'),
              )
            else
              FilledButton(
                key: const ValueKey('keepalive-start'),
                onPressed: !_busy && !_connectionBusy && Session.paired
                    ? _toggleConnection
                    : null,
                child: const Text('开始保活'),
              ),
            if (_playing)
              Button(
                onPressed: _connectionBusy ? null : _toggleMute,
                child: Text(_snapshot.muted ? '取消静音' : '静音'),
              ),
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error, style: typography.caption),
        ],
        if (_playing) ...[
          const SizedBox(height: 16),
          KeepAliveVideo(showSurface: _showSurface),
          const SizedBox(height: 8),
          Text('《白热》 · 保活视频', style: typography.bodyStrong),
          const SizedBox(height: 6),
        ] else
          const SizedBox(height: 12),
        Text(
          '开始保活后，电脑或电视用当前 B 站账号解析《白热》链接。息屏时，Android 前台媒体服务继续在线播放，让配对连接在后台运行。保活期间默认静音循环播放，可在这里或系统通知中停止。',
          style: typography.caption,
        ),
      ],
    );
  }
}

class _KeepAliveSnapshot {
  const _KeepAliveSnapshot({
    this.connection = 'off',
    this.playback = 'idle',
    this.muted = true,
    this.issue,
  });

  factory _KeepAliveSnapshot.fromMessage(Object? message) {
    if (message is! Map) return const _KeepAliveSnapshot();
    return _KeepAliveSnapshot(
      connection: message['connection'] as String? ?? 'off',
      playback: message['playback'] as String? ?? 'idle',
      muted: message['muted'] != false,
      issue: message['issue'] as String?,
    );
  }

  final String connection;
  final String playback;
  final bool muted;
  final String? issue;

  bool get active => playback == 'loading' || playback == 'playing';

  String? get message => switch (issue) {
    'no_login' => '请先在电脑或电视上扫码登录 B 站。',
    'no_stream' => 'B 站没有返回可在线播放的单段视频，请稍后再试。',
    'update_tv' => '请更新配对设备上的 Flora 后再试。',
    'tv_unreachable' => '连不上配对设备，请检查局域网并打开配对页。',
    'busy' => '配对设备正在解析，请稍后再试。',
    'playback_failed' => '播放失败，保活已停止。请检查网络后重试。',
    'start_failed' => '无法启动前台服务，请检查通知权限后重试。',
    'resolve_failed' => '未能解析《白热》的播放地址，请稍后重试。',
    _ => null,
  };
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
        if (_status.isNotEmpty) ...[const SizedBox(height: 12), Text(_status)],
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
  bool _backingUp = false;
  String _status = '';

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _backup() async {
    if (_backingUp) return;
    final client = Session.client;
    if (client == null) {
      setState(() => _status = '请先完成配对');
      return;
    }
    final address = _url.text.trim();
    final uri = Uri.tryParse(address);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.hasQuery) {
      setState(() => _status = '请填写有效的 WebDAV 地址');
      return;
    }
    setState(() {
      _backingUp = true;
      _status = '设备正在备份…';
    });
    try {
      await client.runBackup(address, _user.text.trim(), _pass.text);
      if (!mounted) return;
      setState(() => _status = '已备份到 WebDAV');
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = describeError(e));
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Section(
      title: '备份设置',
      subtitle: '在手机填写 WebDAV，点击立即备份。配对设备会将设置上传到 WebDAV。',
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
        FilledButton(
          onPressed: _backingUp ? null : _backup,
          child: const Text('立即备份'),
        ),
        if (_status.isNotEmpty) ...[const SizedBox(height: 12), Text(_status)],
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
    return ColoredBox(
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
