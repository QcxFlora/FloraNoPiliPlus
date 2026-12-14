import 'dart:io';

import 'package:PiliPlus/models/common/setting_type.dart';
import 'package:PiliPlus/pages/setting/common_setting.dart';
import 'package:PiliPlus/pages/setting/models/extra_settings.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/models/play_settings.dart';
import 'package:PiliPlus/pages/setting/models/style_settings.dart';
import 'package:PiliPlus/pages/settings_search/view.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const isTv = PlatformUtils.isTv;
  final isDesktop = PlatformUtils.isDesktop;
  const seekStep = isTv ? '方向键快进/快退时长' : '双击快进/快退时长';
  const preview = isTv ? '进度缩略图预览' : '滑动跳转预览视频缩略图';
  const legacyLayout = [
    '横屏适配',
    '改用侧边栏',
    '隐藏侧边栏文字',
    '首页切换页面动画',
    '优化平板导航栏',
    'MD3样式底栏',
    '悬浮底栏',
    '顶/底栏收起类型',
    '首页顶栏收起',
    '首页底栏收起',
    'Navbar编辑',
  ];
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flora_tv_touch_settings_');
    appSupportDirPath = tempDir.path;
    downloadPath = defDownloadPath;
    await GStorage.init();
    Get.testMode = true;
    // 在真实异步区初始化，避免首次在 widget 测试里读偏好时发起 Hive 写入。
    await GStorage.setting.put(SettingBoxKey.horizontalScreen, true);
    await GStorage.setting.put(
      SettingBoxKey.fullScreenMode,
      FullScreenMode.auto.index,
    );
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  Iterable<String> titlesOf(List<SettingsModel> models) =>
      models.map((item) => item.effectiveTitle);

  Iterable<String> visibleTitles(List<SettingsModel> models) =>
      titlesOf(filterSettingsForPlatform(models, isTv: isTv));

  test('播放器选择按输入设备保留，原设置键仍在', () {
    final doubleTap = playSettings.whereType<SwitchModel>().singleWhere(
      (item) => item.title == '双击快退/快进',
    );
    expect(doubleTap.setKey, SettingBoxKey.enableQuickDouble);
    expect(
      titlesOf(filterSettingsForPlatform(playSettings, isTv: false)),
      orderedEquals(titlesOf(playSettings)),
    );

    final titles = visibleTitles(playSettings);
    expect(
      titles,
      isTv ? isNot(contains(doubleTap.title)) : contains(doubleTap.title),
    );
    expect(
      titles,
      containsAll([
        '倍速设置',
        '滚轮调节音量',
        '启用键盘控制',
        '自动启用字幕',
        seekStep,
      ]),
    );
    final pointerSettings = [
      preview,
      '启用拖拽字幕调整底部边距',
      if (isTv) ...[
        '拖动调节音量',
        '中间拖动进入/退出全屏',
        '拖动快进/快退时长',
        '反转拖动全屏方向',
      ],
    ];
    for (final title in pointerSettings) {
      expect(
        titles,
        isTv && !isDesktop ? isNot(contains(title)) : contains(title),
      );
    }
    if (isTv) {
      for (final title in ['后台播放', '后台画中画', '画中画不加载弹幕', '后台音频服务']) {
        expect(titles, isNot(contains(title)));
      }
    }
  });

  test('TV 外观排除旧导航项，保留实际生效的外观和桌面窗口选项', () {
    final titles = visibleTitles(styleSettings);
    for (final title in legacyLayout) {
      expect(
        titles,
        isTv ? isNot(contains(title)) : contains(title),
        reason: title,
      );
    }
    expect(titles, containsAll(['应用主题', '界面缩放', '首页标签页', '默认启动页']));
    if (isDesktop) {
      expect(titles, containsAll(['显示窗口标题栏', '显示托盘图标']));
      expect(titles, isTv ? isNot(contains('首页显示刷新按钮')) : contains('首页显示刷新按钮'));
    }
  });

  test('其它设置区分手机震动与可用的鼠标手势', () {
    final titles = visibleTitles(extraSettings);
    expect(titles, isTv ? isNot(contains('震动反馈')) : contains('震动反馈'));
    expect(titles, containsAll(['搜索建议', '记录搜索历史', '长按/右键显示图片菜单']));
    for (final title in ['横向滑动阈值', '侧滑关闭二级页面']) {
      expect(
        titles,
        isTv && !isDesktop ? isNot(contains(title)) : contains(title),
      );
    }
  });

  Future<void> pumpPage(WidgetTester tester, Widget page, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('分类页渲染当前形态的播放器入口', (tester) async {
    await pumpPage(
      tester,
      const CommonSetting(settingType: SettingType.playSetting),
      const Size(1280, 5000),
    );
    expect(find.text('双击快退/快进'), isTv ? findsNothing : findsOneWidget);
    expect(
      find.text(preview),
      isTv && !isDesktop ? findsNothing : findsOneWidget,
    );
    for (final title in ['倍速设置', '滚轮调节音量', seekStep, '播放顺序']) {
      expect(find.text(title), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('设置搜索使用同样的过滤规则并保留可用项目', (tester) async {
    await pumpPage(tester, const SettingsSearchPage(), const Size(1280, 720));
    final input = find.byType(TextField);

    Future<void> search(String query) async {
      await tester.enterText(input, query);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
    }

    Finder result(String title) => find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.text(title),
    );

    await search('倍速设置');
    expect(result('倍速设置'), findsOneWidget);
    for (final title in ['双击快退/快进', '震动反馈', 'Navbar编辑']) {
      await search(title);
      expect(result(title), isTv ? findsNothing : findsOneWidget);
    }
    await search(preview);
    expect(result(preview), isTv && !isDesktop ? findsNothing : findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
