import 'dart:async';

import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';
import 'package:PiliPlus/services/pairing/tv_pairing_server.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

/// 电视端「手机配对」页。
///
/// 电视没有键盘，这里只负责展示二维码和一次性码，具体配置由手机端填写后推送过来。
class PairingPage extends StatefulWidget {
  const PairingPage({super.key});

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage> {
  final _server = TvPairingServer.instance;
  String _ip = '...';
  String _error = '';
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _start();
    // 每秒刷新配对码倒计时
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _start() async {
    try {
      final ip = await _server.start();
      if (!mounted) return;
      setState(() {
        _ip = ip;
        _error = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    // 离开页面就停服务，减少待机功耗
    _server.stop();
    super.dispose();
  }

  String get _remaining {
    final left = _server.codeExpiresAt.difference(DateTime.now()).inSeconds;
    return left <= 0 ? '已过期' : '${left}s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final code = _server.code;
    final payload = PairingProtocol.qrPayload(
      ip: _ip,
      port: _server.port,
      code: code,
    );

    return SimpleScaffold(
      appBar: AppBar(title: const Text('手机配对')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        children: [
          Text(
            '用手机上的「Flora 配对」扫描下面的二维码，或手动输入地址和配对码。',
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
          ),
          const SizedBox(height: 20),
          if (_error.isNotEmpty)
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '配对服务启动失败：$_error\n（请确认电视与手机在同一局域网）',
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            )
          else ...[
            Center(
              child: Container(
                width: 220,
                height: 220,
                padding: const EdgeInsets.all(10),
                color: Colors.white,
                child: code.isEmpty
                    ? const Center(child: Text('配对码已过期'))
                    : PrettyQrView.data(
                        data: payload,
                        decoration: const PrettyQrDecoration(
                          shape: PrettyQrSquaresSymbol(color: Colors.black87),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 20),
            _row('电视地址', '$_ip:${_server.port}'),
            _row('配对码', code.isEmpty ? '已过期，请刷新' : code, big: true),
            _row('有效期', _remaining),
            _row('连接状态', _server.paired ? '已配对' : '未配对'),
            const SizedBox(height: 20),
            Row(
              children: [
                FilledButton.tonal(
                  onPressed: () => setState(_server.regenerateCode),
                  child: const Text('刷新配对码'),
                ),
                const SizedBox(width: 12),
                if (_server.paired)
                  FilledButton.tonal(
                    onPressed: () async {
                      await _server.unpair();
                      if (!mounted) return;
                      setState(() {});
                      SmartDialog.showToast('已解除配对');
                    },
                    child: const Text('解除配对'),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: '重新启动服务',
                  onPressed: _start,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool big = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
          Text(
            value,
            style: big
                ? Theme.of(context).textTheme.headlineSmall?.copyWith(
                    letterSpacing: 6,
                    fontWeight: FontWeight.bold,
                  )
                : Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}
