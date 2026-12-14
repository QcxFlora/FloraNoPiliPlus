import 'package:PiliPlus/common/skeleton/video_card_h.dart';
import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/animated_height.dart';
import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:PiliPlus/common/widgets/color_palette.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/tv/tv_sub_page_shell.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/models/common/theme/theme_type.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/pages/setting/widgets/flora_setting_section.dart';
import 'package:PiliPlus/pages/setting/widgets/popup_item.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 电视端允许的预设基色（colorThemeTypes 的下标）：
/// 品牌粉、红、橙、琥珀、浅绿、青、蓝、深紫。
const List<int> kThemePresetIndexes = [0, 2, 3, 4, 7, 9, 12, 15];

class ColorSelectPage extends StatefulWidget {
  const ColorSelectPage({super.key});

  @override
  State<ColorSelectPage> createState() => _ColorSelectPageState();
}

class Item {
  Item({
    required this.expandedValue,
    required this.headerValue,
    this.isExpanded = false,
  });

  String expandedValue;
  String headerValue;
  bool isExpanded;
}

class _ColorSelectPageState extends State<ColorSelectPage> {
  final ctr = Get.put(_ColorSelectController());
  late FlexSchemeVariant _schemeVariant = Pref.schemeVariant;

  late ThemeData theme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isTv) {
      return _buildTv(context);
    }
    return _buildLegacy(context);
  }

  // ──────────────────────────────────────────────────────────────
  // 电视端主题页使用莫奈色板和可手动选择的预设基色。
  // ──────────────────────────────────────────────────────────────

  Widget _buildTv(BuildContext context) {
    // 应用主题是独立路由：不继承主壳的 TvBrowseScope，所以没有一级 rail /
    // 二级浏览栏；TV 也不画屏幕返回按钮，Back 由路由栈处理
    //（主题 → 设置 → 浏览层原焦点）。
    return TvSubPageShell(
      title: '应用主题',
      footer: const FloraStatusBar(
        label: 'THEME',
        hint: '方向键 移动   OK 确认   返回 上一级',
      ),
      child: _buildTvBody(context),
    );
  }

  Widget _buildTvBody(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return ListView(
      padding: const EdgeInsets.only(
        left: FloraTokens.pageMargin,
        right: FloraTokens.pageMargin,
        bottom: FloraTokens.sp6,
      ),
      children: [
        const FloraSectionLabel(en: 'Theme Color', zh: '莫奈配色'),
        const SizedBox(height: FloraTokens.sp2),
        const FloraStructureLine(),
        const SizedBox(height: FloraTokens.sp3),
        Text(
          '系统动态取色已关闭',
          style: TextStyle(
            fontSize: FloraTokens.fontContentSmall,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: FloraTokens.sp5),
        Obx(() {
          final current = ctr.currentColor.value;
          // 旧版本保存的其它合法基色也要在色块列表中显示为选中。
          final presets = kThemePresetIndexes.contains(current)
              ? kThemePresetIndexes
              : [...kThemePresetIndexes, current];
          return Wrap(
            spacing: FloraTokens.sp6,
            runSpacing: FloraTokens.sp4,
            children: [
              for (final i in presets)
                FloraColorSwatch(
                  key: ValueKey(i),
                  color: colorThemeTypes[i].color,
                  label: colorThemeTypes[i].label,
                  selected: current == i,
                  autofocus: current == i,
                  onTap: () => _selectColor(i),
                ),
            ],
          );
        }),
        const SizedBox(height: FloraTokens.sp6),
        const FloraSectionLabel(en: 'Preview', zh: '效果预览'),
        const SizedBox(height: FloraTokens.sp2),
        const FloraStructureLine(),
        const SizedBox(height: FloraTokens.sp3),
        FloraThemePreview(narrow: narrow),
        const SizedBox(height: FloraTokens.sp6),
        Obx(
          () => FloraSettingGroup(
            en: 'Mode',
            zh: '显示',
            children: [
              FloraSettingRow(
                title: '主题模式',
                trailing: FloraSettingValue(ctr.themeType.value.label),
                onTap: () => _showThemeModeDialog(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _selectColor(int index) {
    ctr.currentColor.value = index;
    GStorage.setting
        .put(SettingBoxKey.customColor, index)
        .whenComplete(Get.updateMyAppTheme);
  }

  Future<void> _showThemeModeDialog(BuildContext context) async {
    final result = await showDialog<ThemeType>(
      context: context,
      builder: (context) => SelectDialog<ThemeType>(
        title: '主题模式',
        value: ctr.themeType.value,
        values: ThemeType.values.map((e) => (e, e.label)).toList(),
      ),
    );
    if (result == null) return;
    try {
      Get.find<MineController>().themeType.value = result;
    } catch (_) {}
    ctr.themeType.value = result;
    GStorage.setting.put(SettingBoxKey.themeMode, result.index);
    Get.changeThemeMode(ThemeUtils.themeMode = result.toThemeMode);
  }

  Widget _buildLegacy(BuildContext context) {
    final titleStyle = theme.textTheme.titleMedium!;
    final subTitleStyle = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.outline,
    );
    final padding = MediaQuery.viewPaddingOf(
      context,
    ).copyWith(top: 0, bottom: 0);
    return SimpleScaffold(
      appBar: FloraAppBar(title: const Text('选择应用主题')),
      body: ListView(
        padding: .only(
          bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
        ),
        children: [
          ListTile(
            onTap: () async {
              final result = await showDialog<ThemeType>(
                context: context,
                builder: (context) => SelectDialog<ThemeType>(
                  title: '主题模式',
                  value: ctr.themeType.value,
                  values: ThemeType.values.map((e) => (e, e.label)).toList(),
                ),
              );
              if (result != null) {
                try {
                  Get.find<MineController>().themeType.value = result;
                } catch (_) {}
                ctr.themeType.value = result;
                GStorage.setting.put(SettingBoxKey.themeMode, result.index);
                Get.changeThemeMode(ThemeUtils.themeMode = result.toThemeMode);
              }
            },
            leading: Icon(
              Icons.flashlight_on_outlined,
              size: 24,
            ),
            title: Text('主题模式', style: titleStyle),
            subtitle: Obx(
              () => Text(
                '当前模式：${ctr.themeType.value.label}',
                style: subTitleStyle,
              ),
            ),
          ),
          Obx(
            () => PopupListTile<FlexSchemeVariant>(
              leading: Icon(
                Icons.palette_outlined,
                size: 24,
              ),
              title: const Text('调色板风格'),
              value: () => (_schemeVariant, _schemeVariant.variantName),
              itemBuilder: (_) => FlexSchemeVariant.values
                  .map(
                    (e) => PopupMenuItem(value: e, child: Text(e.variantName)),
                  )
                  .toList(),
              onSelected: (value, setState) {
                _schemeVariant = value;
                GStorage.setting
                    .put(SettingBoxKey.schemeVariant, value.index)
                    .whenComplete(Get.updateMyAppTheme);
              },
            ),
          ),
          Padding(
            padding: padding + const .all(12),
            child: Obx(_buildColorPanel),
          ),
          Padding(
            padding: padding,
            child: const _Preview(),
          ),
        ],
      ),
    );
  }

  Widget _buildColorPanel() {
    final currentColor = ctr.currentColor.value;
    return AnimatedHeightWidgetExt(
      expand: true,
      duration: const Duration(milliseconds: 200),
      child: Wrap(
        spacing: 22,
        runSpacing: 18,
        alignment: .center,
        children: [
          for (final i in kThemePresetIndexes)
            _PresetColorButton(
              color: colorThemeTypes[i].color,
              variant: _schemeVariant,
              brightness: theme.brightness,
              label: colorThemeTypes[i].label,
              selected: currentColor == i,
              onTap: () => _selectColor(i),
            ),
        ],
      ),
    );
  }
}

/// 电视端预设色块：色块直径 ≥88、可被遥控器聚焦，聚焦时显示明显焦点环。
/// ColorPalette 内部尺寸写死 50，这里用 FittedBox 放大，不改 ColorPalette 本身。
class _PresetColorButton extends StatefulWidget {
  const _PresetColorButton({
    required this.color,
    required this.variant,
    required this.brightness,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final FlexSchemeVariant variant;
  final Brightness brightness;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PresetColorButton> createState() => _PresetColorButtonState();
}

class _PresetColorButtonState extends State<_PresetColorButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const size = 48.0;
    final primary = theme.colorScheme.primary;
    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(16),
      onFocusChange: (value) {
        if (mounted && _focused != value) {
          setState(() => _focused = value);
        }
      },
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          // 焦点环：电视端加粗到 3，并铺一层主题色底，遥控器焦点一眼可见
          border: Border.all(
            color: _focused ? primary : Colors.transparent,
            width: 2,
          ),
          color: _focused
              ? primary.withValues(alpha: 0.12)
              : Colors.transparent,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            SizedBox.square(
              dimension: size,
              child: FittedBox(
                fit: BoxFit.contain,
                child: ColorPalette(
                  colorScheme: widget.color.asColorSchemeSeed(
                    widget.variant,
                    widget.brightness,
                  ),
                  selected: widget.selected,
                ),
              ),
            ),
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: widget.selected || _focused
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: widget.selected ? primary : theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorSelectController extends GetxController {
  final RxInt currentColor = Pref.customColor.obs;
  final Rx<ThemeType> themeType = Pref.themeType.obs;
}

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    const cardH = SizedBox(
      height: 110,
      child: VideoCardHSkeleton(skeleton: false),
    );
    const cardV = Expanded(
      child: SizedBox(
        height: 200,
        child: Card(child: VideoCardVSkeleton(skeleton: false)),
      ),
    );
    final child = Column(
      crossAxisAlignment: .start,
      children: [
        Padding(
          padding: const .fromLTRB(14, 8, 14, 0),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const .all(.circular(25)),
                      color: colorScheme.onSecondaryContainer.withValues(
                        alpha: 0.05,
                      ),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 14),
                        Icon(
                          Icons.search_outlined,
                          color: colorScheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: 10),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.notifications_none),
              ),
              const SizedBox(width: 8),
              IconButton(
                style: IconButton.styleFrom(
                  padding: .zero,
                  backgroundColor: colorScheme.onInverseSurface,
                ),
                onPressed: () {},
                icon: Icon(
                  Icons.person_rounded,
                  size: 22,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
        DefaultTabController(
          initialIndex: 1,
          length: HomeTabType.values.length,
          child: SizedBox(
            height: 42,
            child: TabBar(
              dividerHeight: 0,
              tabs: HomeTabType.values.map((e) => Tab(text: e.label)).toList(),
            ),
          ),
        ),
        const Padding(
          padding: .symmetric(horizontal: Style.safeSpace, vertical: 5),
          child: Row(
            spacing: 8,
            children: [cardV, cardV],
          ),
        ),
        cardH,
        cardH,
        const SizedBox(height: 5),
        NavigationBar(
          destinations: NavigationBarType.values
              .map(
                (item) => NavigationDestination(
                  icon: item.icon,
                  label: item.label,
                ),
              )
              .toList(),
        ),
      ],
    );

    return ExcludeFocus(
      child: IgnorePointer(
        child: Center(
          child: ConstrainedBox(
            constraints: const .new(maxWidth: 380),
            child: child,
          ),
        ),
      ),
    );
  }
}
