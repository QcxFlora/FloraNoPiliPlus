import 'dart:async';

import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/tv/tv_sub_page_shell.dart';
import 'package:PiliPlus/pages/setting/widgets/flora_setting_section.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';
import 'package:PiliPlus/services/pairing/tv_pairing_server.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

/// 电视端「手机配对」页，具体配置由扫码后的手机下发。
class PairingPage extends StatefulWidget {
  const PairingPage({super.key, this.server});

  /// 测试可注入替身；生产环境使用全局真实配对服务。
  final TvPairingServer? server;

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage> {
  late final TvPairingServer _server =
      widget.server ?? TvPairingServer.instance;
  String? _ip;
  String? _error;
  bool _starting = false;
  Timer? _ticker;

  static const _tvActionTitle = '显示二维码';
  static const _tvRefreshTitle = '刷新二维码';
  static const _tvRetryTitle = '重试显示二维码';
  static const _legendCopy = '配对后请在手机 App 上操作。';
  static const _pairedHint = '已配对。手机端操作时请保持此页打开。';
  static const _pairedHintServiceOff = '已配对。请先显示二维码以开启连接，然后保持此页打开。';

  @override
  void initState() {
    super.initState();
    // 电视端打开二维码时才启动配对服务。
    // 非电视端保留原来的自动启动行为。
    if (!PlatformUtils.isTv) {
      unawaited(_start());
    }
  }

  void _ensureTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _start() async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final ip = await _server.start();
      if (mounted) {
        setState(() => _ip = ip);
        _ensureTicker();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '配对服务启动失败：$e';
          _ip = null;
        });
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _refreshCode() {
    if (!_server.running) {
      unawaited(_start());
      return;
    }
    setState(_server.regenerateCode);
  }

  Future<void> _unpair() async {
    await _server.unpair();
    if (!mounted) return;
    setState(() {
      if (_server.running) _server.regenerateCode();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_server.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isTv) {
      return _buildTv(context);
    }
    return _buildLegacy(context);
  }

  // ──────────────────────────────────────────────────────────────
  // 电视端：独立路由 + TvSubPageShell；不画屏幕返回键，Back 由路由处理。
  // 首个焦点落在「显示二维码」。
  // ──────────────────────────────────────────────────────────────

  Widget _buildTv(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final ip = _ip;
    final error = _error;
    final code = _server.code;
    final paired = _server.paired;
    final peer = GStorage.setting.get(PairingKeys.peerName) as String?;
    final payload = ip != null && code.isNotEmpty
        ? PairingProtocol.qrPayload(ip: ip, port: _server.port, code: code)
        : null;
    final remaining = _server.codeExpiresAt.difference(DateTime.now());
    final serviceStarted = ip != null || _server.running;

    final String actionTitle;
    final String actionSubtitle;
    if (error != null) {
      actionTitle = _tvRetryTitle;
      actionSubtitle = '配对服务未启动，按 OK 重试';
    } else if (serviceStarted) {
      actionTitle = _tvRefreshTitle;
      actionSubtitle = '更新二维码，上一张立即失效';
    } else if (_starting) {
      actionTitle = _tvActionTitle;
      actionSubtitle = '正在启动配对服务…';
    } else {
      actionTitle = _tvActionTitle;
      actionSubtitle = '用手机 App「Flora 配对」扫码';
    }

    return TvSubPageShell(
      title: '手机配对',
      footer: const FloraStatusBar(
        label: 'PAIRING',
        note: '二维码仅限使用一次，有效期 2 分钟',
        hint: '↑↓ 移动   OK 确认   返回 上一级',
      ),
      child: ListView(
        padding: const EdgeInsets.only(
          left: FloraTokens.pageMargin,
          right: FloraTokens.pageMargin,
          bottom: FloraTokens.sp6,
        ),
        children: [
          FloraSettingGroup(
            en: 'Pair Device',
            zh: '配对操作',
            children: [
              FloraSettingRow(
                title: actionTitle,
                subtitle: actionSubtitle,
                trailing: const FloraSettingChevron(),
                autofocus: true,
                onTap: error != null
                    ? _start
                    : serviceStarted
                    ? _refreshCode
                    : _start,
              ),
              FloraSettingRow(
                title: '配对状态',
                subtitle: paired ? '已与「${peer ?? '手机'}」配对' : '未配对',
                trailing: FloraSettingValue(
                  paired ? '已配对' : '未配对',
                  trailing: null,
                ),
              ),
              if (paired)
                FloraSettingRow(
                  title: '解除配对',
                  subtitle: '清除本机配对令牌，手机端需重新扫码',
                  trailing: const FloraSettingChevron(),
                  onTap: _unpair,
                ),
            ],
          ),
          const SizedBox(height: FloraTokens.sp4),
          if (_starting)
            Padding(
              padding: const EdgeInsets.only(bottom: FloraTokens.sp3),
              child: Text(
                '正在启动配对服务…',
                style: TextStyle(
                  fontSize: FloraTokens.fontContentSmall,
                  color: FloraTokens.muted(scheme),
                ),
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: FloraTokens.sp3),
              child: Text(
                error,
                style: TextStyle(
                  fontSize: FloraTokens.fontContentSmall,
                  color: scheme.error,
                ),
              ),
            ),
          if (payload != null) ...[
            Center(
              child: Container(
                width: 220,
                padding: const EdgeInsets.all(24),
                color: Colors.white,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: PrettyQrView.data(
                    key: ValueKey(payload),
                    data: payload,
                    decoration: const PrettyQrDecoration(
                      shape: PrettyQrSquaresSymbol(color: Colors.black87),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: FloraTokens.sp3),
            Center(
              child: Text(
                '二维码有效期：${remaining.inSeconds + 1} 秒',
                style: TextStyle(
                  fontSize: FloraTokens.fontContentSmall,
                  color: FloraTokens.muted(scheme),
                ),
              ),
            ),
            const SizedBox(height: FloraTokens.sp3),
            Text(
              '请将手机和电视连到同一局域网，再扫描二维码。',
              style: TextStyle(
                fontSize: FloraTokens.fontContentSmall,
                color: FloraTokens.muted(scheme),
              ),
            ),
          ] else if (serviceStarted && !paired && !_starting)
            Padding(
              padding: const EdgeInsets.only(bottom: FloraTokens.sp3),
              child: Text(
                '二维码已过期，请刷新后重新扫码。',
                style: TextStyle(
                  fontSize: FloraTokens.fontContentSmall,
                  color: FloraTokens.muted(scheme),
                ),
              ),
            ),
          if (paired)
            Padding(
              padding: const EdgeInsets.only(bottom: FloraTokens.sp3),
              child: Text(
                serviceStarted ? _pairedHint : _pairedHintServiceOff,
                style: TextStyle(
                  fontSize: FloraTokens.fontContentSmall,
                  color: FloraTokens.muted(scheme),
                ),
              ),
            ),
          const SizedBox(height: FloraTokens.sp2),
          Text(
            _legendCopy,
            style: TextStyle(
              fontSize: FloraTokens.fontLabel,
              height: 1.5,
              color: FloraTokens.muted(scheme),
            ),
          ),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────
  // 非电视端保留原布局与自动启动配对服务的行为。
  // ──────────────────────────────────────────────────────────────

  Widget _buildLegacy(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final ip = _ip;
    final error = _error;
    final code = _server.code;
    final paired = _server.paired;
    final payload = ip != null && code.isNotEmpty
        ? PairingProtocol.qrPayload(ip: ip, port: _server.port, code: code)
        : null;
    final remaining = _server.codeExpiresAt.difference(DateTime.now());

    return SimpleScaffold(
      appBar: FloraAppBar(title: const Text('手机配对')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        children: [
          const Text('请将手机和电视连接到同一局域网，用「Flora 配对」扫描下方二维码。'),
          const SizedBox(height: 20),
          if (_starting)
            const Text('正在启动配对服务…')
          else if (error != null) ...[
            Text(error),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                autofocus: true,
                onPressed: _start,
                child: const Text(_tvRetryTitle),
              ),
            ),
          ] else ...[
            if (payload != null) ...[
              Center(
                child: Container(
                  width: 220,
                  padding: const EdgeInsets.all(24),
                  color: Colors.white,
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: PrettyQrView.data(
                      key: ValueKey(payload),
                      data: payload,
                      decoration: const PrettyQrDecoration(
                        shape: PrettyQrSquaresSymbol(color: Colors.black87),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text('二维码有效期：${remaining.inSeconds + 1} 秒'),
            ] else if (!paired)
              const Text('二维码已过期，请刷新后重新扫码。'),
            const SizedBox(height: 12),
            Text(paired ? '已配对。手机端操作时请保持此页打开。' : '未配对'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.tonal(
                  autofocus: true,
                  onPressed: _refreshCode,
                  child: const Text(_tvRefreshTitle),
                ),
                if (paired)
                  FilledButton.tonal(
                    onPressed: _unpair,
                    child: const Text('解除配对'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          Text(
            _legendCopy,
            style: TextStyle(
              fontSize: FloraTokens.fontLabel,
              height: 1.5,
              color: FloraTokens.muted(scheme),
            ),
          ),
        ],
      ),
    );
  }
}
