import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/tv/tv_sub_page_shell.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/login.dart';
import 'package:PiliPlus/models/common/setting_type.dart';
import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/pages/about/view.dart';
import 'package:PiliPlus/pages/login/controller.dart';
import 'package:PiliPlus/pages/setting/common_setting.dart';
import 'package:PiliPlus/pages/setting/models/style_settings.dart';
import 'package:PiliPlus/pages/setting/models/video_settings.dart';
import 'package:PiliPlus/pages/setting/widgets/flora_setting_section.dart';
import 'package:PiliPlus/pages/setting/widgets/multi_select_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/pages/webdav/view.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/services/pairing/pairing_protocol.dart';
import 'package:PiliPlus/services/pairing/tv_pairing_server.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;

/// 电视端「外观」子页：主题、主页列数、界面缩放。
class _TvAppearancePage extends StatefulWidget {
  const _TvAppearancePage();

  @override
  State<_TvAppearancePage> createState() => _TvAppearancePageState();
}

class _TvAppearancePageState extends State<_TvAppearancePage> {
  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _openThemePage() async {
    await Get.toNamed('/colorSetting');
    _rebuild();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final preset = colorThemeTypes[Pref.customColor];

    return TvSubPageShell(
      title: '外观',
      footer: const FloraStatusBar(
        label: 'DISPLAY',
        note: '主题 · 主页列数 · 界面缩放',
      ),
      child: ListView(
        padding: const EdgeInsets.only(
          left: FloraTokens.pageMargin,
          right: FloraTokens.pageMargin,
          bottom: FloraTokens.sp6,
        ),
        children: [
          FloraSettingGroup(
            en: 'Appearance',
            zh: '外观设置',
            children: [
              FloraSettingRow(
                title: '应用主题',
                subtitle: '莫奈配色 · ${preset.label} · ${Pref.themeType.label}',
                autofocus: true,
                trailing: FloraSettingSwatchStrip(color: preset.color),
                onTap: _openThemePage,
              ),
              FloraSettingRow(
                title: '主页列数（电视端）',
                subtitle: '当前 ${Pref.tvGridColumns} 列（3~8 可调）。列数越少卡片越大',
                trailing: FloraSettingValue('${Pref.tvGridColumns} 列'),
                onTap: () => showTvColumnsDialog(context, _rebuild),
              ),
              FloraSettingRow(
                title: '界面缩放',
                subtitle: '当前 ${Pref.uiScale.toStringAsFixed(1)}。觉得字小就调大',
                trailing: FloraSettingSlider(
                  fraction: (Pref.uiScale - 0.5) / 1.5,
                  width: narrow ? 120 : 200,
                ),
                onTap: () => showUiScaleDialog(context, _rebuild),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 电视端「播放」子页：默认清晰度、硬解优先、自动连播。
class _TvPlaybackPage extends StatefulWidget {
  const _TvPlaybackPage();

  @override
  State<_TvPlaybackPage> createState() => _TvPlaybackPageState();
}

class _TvPlaybackPageState extends State<_TvPlaybackPage> {
  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _setSetting(String key, bool value) async {
    await GStorage.setting.put(key, value);
    _rebuild();
  }

  /// 「自动连播」对应真实的播放顺序 [PlayRepeat.autoPlayRelated]，
  /// 不是「进入详情页自动播放」的 autoPlayEnable；用原选择器切换，不覆盖其它模式。
  Future<void> _showPlayRepeatDialog() async {
    final result = await showDialog<PlayRepeat>(
      context: context,
      builder: (context) => SelectDialog<PlayRepeat>(
        title: '自动连播',
        value: Pref.playRepeat,
        values: PlayRepeat.values.map((e) => (e, e.label)).toList(),
      ),
    );
    if (result == null) return;
    await GStorage.video.put(VideoBoxKey.playRepeat, result.index);
    _rebuild();
  }

  @override
  Widget build(BuildContext context) {
    final playRepeat = Pref.playRepeat;
    final autoNext = playRepeat == PlayRepeat.autoPlayRelated;
    final quality = VideoQuality.fromCode(Pref.defaultVideoQa).desc;

    return TvSubPageShell(
      title: '播放',
      footer: const FloraStatusBar(
        label: 'MEDIA',
        note: '清晰度 · 硬解 · 自动连播',
      ),
      child: ListView(
        padding: const EdgeInsets.only(
          left: FloraTokens.pageMargin,
          right: FloraTokens.pageMargin,
          bottom: FloraTokens.sp6,
        ),
        children: [
          FloraSettingGroup(
            en: 'Playback',
            zh: '播放设置',
            children: [
              FloraSettingRow(
                title: '默认清晰度',
                subtitle: '当前 $quality',
                trailing: FloraSettingValue(quality),
                autofocus: true,
                onTap: () => showVideoQualityDialog(context, _rebuild),
              ),
              FloraSettingRow(
                title: '硬解优先',
                subtitle: '开启后更省电，部分盒子可能花屏',
                trailing: FloraSettingToggle(value: Pref.enableHA),
                onTap: () =>
                    _setSetting(SettingBoxKey.enableHA, !Pref.enableHA),
              ),
              FloraSettingRow(
                title: '自动连播',
                subtitle: autoNext
                    ? '已开启：播完自动连播相关视频'
                    : '未开启：当前「${playRepeat.label}」',
                trailing: FloraSettingValue(
                  autoNext ? '已开启' : playRepeat.label,
                ),
                onTap: _showPlayRepeatDialog,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsModel {
  final SettingType type;
  final String? subtitle;
  final String? tvSubtitle;
  final Icon icon;

  const _SettingsModel({
    required this.type,
    this.subtitle,
    this.tvSubtitle,
    required this.icon,
  });
}

class SettingPage extends StatefulWidget {
  const SettingPage({super.key});

  @override
  State<SettingPage> createState() => _SettingPageState();
}

class _SettingPageState extends State<SettingPage> {
  late SettingType _type = .privacySetting;
  final RxBool _noAccount = Accounts.account.isEmpty.obs;
  late bool _isPortrait;
  late ThemeData theme;

  static const List<_SettingsModel> _items = [
    _SettingsModel(
      type: .privacySetting,
      subtitle: '账号、黑名单',
      icon: Icon(Icons.privacy_tip_outlined),
    ),
    _SettingsModel(
      type: .recommendSetting,
      subtitle: '推荐来源（web/app）、刷新保留内容、过滤器',
      icon: Icon(Icons.explore_outlined),
    ),
    _SettingsModel(
      type: .videoSetting,
      subtitle: '画质、音质、解码、缓冲、音频输出等',
      tvSubtitle: '编码、缓冲与音频输出',
      icon: Icon(Icons.video_settings_outlined),
    ),
    _SettingsModel(
      type: .playSetting,
      subtitle: '双击/长按、全屏、后台播放、弹幕、字幕、底部进度条等',
      tvSubtitle: '倍速、字幕、进度条和播放顺序',
      icon: Icon(Icons.touch_app_outlined),
    ),
    _SettingsModel(
      type: .dmSetting,
      subtitle: '点击弹幕、弹幕行高、彩色弹幕、合并弹幕',
      tvSubtitle: '弹幕显示与屏蔽',
      icon: Icon(CustomIcons.dm_settings),
    ),
    _SettingsModel(
      type: .replySetting,
      subtitle: '过滤、屏蔽、记录、默认展示等',
      icon: Icon(Icons.comment_outlined),
    ),
    _SettingsModel(
      type: .dynSetting,
      subtitle: '过滤、屏蔽、默认展示等',
      icon: Icon(CustomIcons.motion_photos_on_outlined),
    ),
    _SettingsModel(
      type: .styleSetting,
      subtitle: '横屏适配（平板）、侧栏、列宽、首页、动态红点、主题、字号、图片、帧率等',
      tvSubtitle: '主题、字号、首页栏目和图片清晰度',
      icon: Icon(Icons.style_outlined),
    ),
    _SettingsModel(
      type: .extraSetting,
      subtitle: '震动、搜索、收藏、ai、评论、动态、代理、更新检查等',
      tvSubtitle: '搜索、收藏、代理和更新检查',
      icon: Icon(Icons.extension_outlined),
    ),
    _SettingsModel(
      type: .webdavSetting,
      tvSubtitle: '备份与恢复设置',
      icon: Icon(MdiIcons.databaseCogOutline),
    ),
    _SettingsModel(
      type: .about,
      icon: Icon(Icons.info_outline),
    ),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
    _isPortrait = MediaQuery.isPortraitOf(context);
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isTv) {
      return _buildTv(context);
    }
    return SimpleScaffold(
      appBar: FloraAppBar(
        title: _isPortrait ? const Text('设置') : Text(_type.title),
      ),
      body: ViewSafeArea(
        child: _isPortrait
            ? _buildList(theme)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: _buildList(theme),
                  ),
                  VerticalDivider(
                    width: 1,
                    color: theme.colorScheme.outline.withValues(alpha: 0.1),
                  ),
                  Expanded(
                    flex: 6,
                    child: switch (_type) {
                      .webdavSetting => const WebDavSettingPage(
                        showAppBar: false,
                      ),
                      .about => const AboutPage(showAppBar: false),
                      _ => CommonSetting(settingType: _type, showAppBar: false),
                    },
                  ),
                ],
              ),
      ),
    );
  }

  @override
  void dispose() {
    _noAccount.close();
    super.dispose();
  }

  // ──────────────────────────────────────────────────────────────
  // 电视端设置首页展示常用入口，详细选项放在独立的高级设置页。
  // ──────────────────────────────────────────────────────────────

  Widget _buildTv(BuildContext context) {
    return TvSubPageShell(title: '设置', child: _buildTvBody(context));
  }

  Widget _buildTvBody(BuildContext context) {
    final paired = TvPairingServer.instance.paired;
    final peer = GStorage.setting.get(PairingKeys.peerName) as String?;

    return ListView(
      padding: const EdgeInsets.only(
        left: FloraTokens.pageMargin,
        right: FloraTokens.pageMargin,
        bottom: FloraTokens.sp6,
      ),
      children: [
        FloraSettingGroup(
          en: 'General',
          zh: '常用',
          children: [
            FloraSettingRow(
              title: '外观',
              subtitle: '主题、主页列数、界面缩放',
              trailing: const FloraSettingChevron(),
              autofocus: true,
              onTap: _openAppearance,
            ),
            FloraSettingRow(
              title: '播放',
              subtitle: '默认清晰度、硬解优先、自动连播',
              trailing: const FloraSettingChevron(),
              onTap: _openPlayback,
            ),
            FloraSettingRow(
              key: const ValueKey<String>('tv-setting-builtin-keyboard'),
              title: '内置搜索键盘',
              subtitle: Pref.tvSearchBuiltinKeyboard
                  ? '搜索时使用 Flora 键盘'
                  : '搜索时使用系统输入法',
              trailing: FloraSettingToggle(value: Pref.tvSearchBuiltinKeyboard),
              onTap: _toggleBuiltinKeyboard,
            ),
          ],
        ),
        Obx(() {
          final hasAccount = !_noAccount.value;
          return FloraSettingGroup(
            en: 'Account',
            zh: '账号与配对',
            children: [
              FloraSettingRow(
                title: '手机配对',
                subtitle: paired
                    ? '已与「${peer ?? '手机'}」配对'
                    : '用 Flora 配对 App 扫描二维码',
                trailing: FloraSettingValue(paired ? '已配对' : '未配对'),
                onTap: _openPairing,
              ),
              FloraSettingRow(
                title: '切换账号',
                trailing: const FloraSettingChevron(),
                onTap: () => LoginPageController.switchAccountDialog(context),
              ),
              if (hasAccount)
                FloraSettingRow(
                  title: '退出登录',
                  trailing: const FloraSettingChevron(),
                  onTap: () => _logoutDialog(context),
                ),
            ],
          );
        }),
        FloraSettingGroup(
          en: 'More',
          zh: '更多',
          children: [
            FloraSettingRow(
              title: '高级设置',
              subtitle: '内容过滤、详细播控、网络设置',
              trailing: const FloraSettingChevron(),
              onTap: _openAdvanced,
            ),
            FloraSettingRow(
              title: '关于',
              subtitle: '版本、更新与缓存清理',
              trailing: const FloraSettingChevron(),
              onTap: () => _openType(.about),
            ),
          ],
        ),
      ],
    );
  }

  /// 对话框在写盘后回调，这里只负责刷新本页显示的值。
  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _toggleBuiltinKeyboard() async {
    await GStorage.setting.put(
      SettingBoxKey.tvSearchBuiltinKeyboard,
      !Pref.tvSearchBuiltinKeyboard,
    );
    _rebuild();
  }

  Future<void> _openAppearance() async {
    await Get.to(
      () => const _TvAppearancePage(),
      routeName: '/setting/appearance',
    );
    _rebuild();
  }

  Future<void> _openPlayback() async {
    await Get.to(
      () => const _TvPlaybackPage(),
      routeName: '/setting/playback',
    );
    _rebuild();
  }

  Future<void> _openPairing() async {
    await Get.toNamed('/pairing');
    _rebuild();
  }

  void _openAdvanced() {
    Get.to(
      () => TvSubPageShell(
        title: '高级设置',
        child: ListView(
          padding: const EdgeInsets.only(
            left: FloraTokens.pageMargin,
            right: FloraTokens.pageMargin,
            bottom: FloraTokens.sp6,
          ),
          children: [
            FloraSettingRow(
              title: '搜索设置',
              trailing: const FloraSettingChevron(),
              autofocus: true,
              onTap: () => Get.toNamed('/settingsSearch'),
            ),
            const SizedBox(height: FloraTokens.sp4),
            _advancedGroup('Playback', '播放与声音', [
              .videoSetting,
              .playSetting,
            ]),
            _advancedGroup('Content', '内容与过滤', [
              .recommendSetting,
              .dmSetting,
              .replySetting,
              .dynSetting,
              .privacySetting,
            ]),
            _advancedGroup('System', '界面与网络', [
              .styleSetting,
              .extraSetting,
            ]),
          ],
        ),
      ),
      routeName: '/setting/advanced',
    );
  }

  Widget _advancedGroup(String en, String title, List<SettingType> types) =>
      FloraSettingGroup(
        en: en,
        zh: title,
        children: [
          for (final item in _items)
            if (types.contains(item.type))
              FloraSettingRow(
                title: item.type.title,
                subtitle: item.tvSubtitle ?? item.subtitle,
                trailing: const FloraSettingChevron(),
                onTap: () => _openType(item.type),
              ),
        ],
      );

  void _openType(SettingType type) {
    Get.to(
      () =>
          type == .about ? const AboutPage() : CommonSetting(settingType: type),
      routeName: '/setting/${type.name}',
    );
  }

  void _toPage(SettingType type) {
    if (_isPortrait) {
      Get.to(
        () => switch (type) {
          .webdavSetting => const WebDavSettingPage(),
          .about => const AboutPage(),
          _ => CommonSetting(settingType: type),
        },
      );
    } else {
      _type = type;
      setState(() {});
    }
  }

  Color? _getTileColor(ThemeData theme, SettingType type) {
    if (_isPortrait) {
      return null;
    } else {
      return type == _type ? theme.colorScheme.onInverseSurface : null;
    }
  }

  Widget _buildList(ThemeData theme) {
    final padding = MediaQuery.viewPaddingOf(context);
    TextStyle titleStyle = theme.textTheme.titleMedium!;
    TextStyle subTitleStyle = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.outline,
    );
    return ListView(
      padding: EdgeInsets.only(bottom: padding.bottom + 100),
      children: [
        _buildSearchItem(theme),
        ..._items
            .take(_items.length - 1)
            .map(
              (item) => ListTile(
                tileColor: _getTileColor(theme, item.type),
                onTap: () => _toPage(item.type),
                leading: item.icon,
                title: Text(item.type.title, style: titleStyle),
                subtitle: item.subtitle == null
                    ? null
                    : Text(item.subtitle!, style: subTitleStyle),
              ),
            ),
        ListTile(
          onTap: () => LoginPageController.switchAccountDialog(context),
          leading: const Icon(Icons.switch_account_outlined),
          title: Text('切换账号', style: titleStyle),
        ),
        Obx(
          () => _noAccount.value
              ? const SizedBox.shrink()
              : ListTile(
                  leading: const Icon(Icons.logout_outlined),
                  onTap: () => _logoutDialog(context),
                  title: Text('退出登录', style: titleStyle),
                ),
        ),
        ListTile(
          tileColor: _getTileColor(theme, _items.last.type),
          onTap: () => _toPage(_items.last.type),
          leading: _items.last.icon,
          title: Text(_items.last.type.title, style: titleStyle),
        ),
      ],
    );
  }

  Future<void> _removeAccounts(Set<LoginAccount> accounts) async {
    await Accounts.deleteAll(accounts);
    if (mounted) _noAccount.value = Accounts.account.isEmpty;
  }

  static Future<LoginAccount?> _logoutWrapper(LoginAccount account) async {
    try {
      final res = await LoginHttp.logout(account);
      return res.isSuccess ? account : null;
    } catch (e, s) {
      Utils.reportError(e, s);
      return null;
    }
  }

  Future<void> _logoutDialog(BuildContext context) async {
    final result = await showDialog<Set<LoginAccount>>(
      context: context,
      builder: (context) => MultiSelectDialog<LoginAccount>(
        title: '选择要登出的账号uid',
        initValues: const Iterable.empty(),
        values: {
          for (final i in Accounts.account.values) i: i.mid.toString(),
        },
      ),
    );
    if (!context.mounted || result == null || result.isEmpty) return;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('提示'),
          content: Text(
            "确认要退出以下账号登录吗\n\n${result.map((i) => i.mid).join('\n')}",
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                '点错了',
                style: TextStyle(color: theme.colorScheme.outline),
              ),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                _removeAccounts(result);
              },
              child: Text(
                '仅登出',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
            TextButton(
              onPressed: () async {
                SmartDialog.showLoading();
                final res = await Future.wait(result.map(_logoutWrapper));
                SmartDialog.dismiss();
                final logoutAccounts = res.nonNulls.toSet();
                if (logoutAccounts.isEmpty) {
                  SmartDialog.showToast('所选账号均退出登录失败');
                } else {
                  Get.back();
                  _removeAccounts(logoutAccounts);
                  if (logoutAccounts.length != result.length) {
                    result.removeWhere(logoutAccounts.contains);
                    SmartDialog.showToast(
                      '账号 ${result.map((i) => i.mid).join(",")} 退出登录失败',
                    );
                  }
                }
              },
              child: const Text('确认'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSearchItem(ThemeData theme) => Padding(
    padding: const EdgeInsets.only(
      left: 16,
      right: 16,
      bottom: 8,
    ),
    child: Material(
      color: theme.colorScheme.onInverseSurface,
      borderRadius: const BorderRadius.all(Radius.circular(50)),
      child: InkWell(
        onTap: () => Get.toNamed('/settingsSearch'),
        borderRadius: const BorderRadius.all(Radius.circular(50)),
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  size: 18,
                  applyTextScaling: true,
                  Icons.search,
                ),
                Text(
                  ' 搜索',
                  style: TextStyle(height: 1),
                  strutStyle: StrutStyle(height: 1, leading: 0),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
