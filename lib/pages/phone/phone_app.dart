import 'package:fluent_ui/fluent_ui.dart';

import 'package:PiliPlus/pages/phone/pairing_client.dart';

/// 当前会话：配对成功后的客户端与电视名称。
///
/// 手机端只跑一个电视，放在这里比层层传参简单。
abstract final class PhoneSession {
  static PairingClient? client;
  static String tvName = '';
  static bool get paired => client?.hasToken == true;
}

/// 主工程的旧手机入口。相机扫码配对由独立手机 APK 提供。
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
    return NavigationView(
      pane: NavigationPane(
        selected: _index,
        onChanged: (i) => setState(() => _index = i),
        displayMode: PaneDisplayMode.compact,
        items: [
          PaneItem(
            icon: const Icon(FluentIcons.link),
            title: const Text('配对'),
            body: const _PairingNotice(),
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

class _PairingNotice extends StatelessWidget {
  const _PairingNotice();

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: '配对你的电视',
      subtitle: '请使用独立的「Flora 配对」手机应用，扫描电视「设置 → 手机配对」页的二维码。',
      children: [if (PhoneSession.paired) Text('已配对：${PhoneSession.tvName}')],
    );
  }
}

/// 代理页：电视通过手机上的加速通道访问港澳台片源。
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
    final client = PhoneSession.client;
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
      await client.pushProxy(
        host: host,
        port: _port.text.trim(),
        onlyVideo: _onlyVideo,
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
    return _Section(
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

/// 备份页：WebDAV 参数在手机上填，避免电视端弹软键盘。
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
    final client = PhoneSession.client;
    if (client == null) {
      setState(() => _status = '请先完成配对');
      return;
    }
    setState(() => _status = '下发中…');
    try {
      await client.pushBackup(
        url: _url.text.trim(),
        user: _user.text.trim(),
        pass: _pass.text,
        auto: _auto,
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
    return _Section(
      title: '备份设置',
      subtitle: '电视端的备份文件名为 floranopiliplus_*，与原版 PiliPlus 不会互相覆盖。',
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
        if (_status.isNotEmpty) ...[const SizedBox(height: 12), Text(_status)],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage(
      header: PageHeader(title: Text(title)),
      content: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          Text(subtitle, style: const TextStyle(fontSize: 13, height: 1.5)),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    );
  }
}
