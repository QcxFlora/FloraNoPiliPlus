import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/utils/oh_font.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:material_ui/material_ui.dart';

/// 「字体与许可」：自带字库的来源、校验值与完整许可协议。
///
/// 这里是 HarmonyOS Sans Fonts License Agreement 要求的软件内显著标注入口，
/// 也是用户/审计能核对字库出处的地方。协议正文直接读 `assets/licenses/`，
/// 不在代码里复制一份，避免两份文本各说各话。
class FontLicensePage extends StatelessWidget {
  const FontLicensePage({super.key});

  static const _mono = TextStyle(fontSize: 12);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subTitleStyle = TextStyle(fontSize: 13, color: scheme.outline);
    return SimpleScaffold(
      appBar: FloraAppBar(title: const Text('字体与许可')),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(OhFont.licenseAsset),
        builder: (context, snapshot) {
          final license = snapshot.data;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
            children: [
              Text('界面字体', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                OhFont.notice,
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
              const SizedBox(height: 12),
              _row('字体名', OhFont.family),
              _row('字库版本', OhFont.fontVersion),
              _row('版权', OhFont.copyright),
              _row('字重', 'Regular 400 / Bold 700（静态字重原件，未加可变轴）'),
              _row('许可', 'HarmonyOS Sans Fonts License Agreement'),
              const SizedBox(height: 16),
              Text('来源与校验', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              _row('上游仓', OhFont.upstreamRepo),
              _row('分支 / 提交', '${OhFont.upstreamBranch}\n${OhFont.upstreamCommit}'),
              _row('仓内路径', OhFont.upstreamPath),
              _row('Regular SHA-256', OhFont.sha256Regular),
              _row('Bold SHA-256', OhFont.sha256Bold),
              const SizedBox(height: 12),
              Text(
                '字库按上游许可原样随应用分发：未做子集化、未转格式、未修改。'
                '该许可允许随软件分发未修改副本，但不是 OFL/Apache 等开源许可，'
                '也不得单独分发或售卖字库本身。',
                style: subTitleStyle.copyWith(height: 1.5),
              ),
              Divider(height: 32, color: scheme.outlineVariant),
              Text('许可协议全文', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (license != null)
                Text(license, style: _mono.copyWith(height: 1.5))
              else
                Text(
                  snapshot.hasError
                      ? '读取许可原文失败：${snapshot.error}'
                      : '正在读取许可原文…',
                  style: subTitleStyle,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        Text(value, style: _mono),
      ],
    ),
  );
}
