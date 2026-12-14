// 02_video / 06_video_light：TV 视频详情页（真 TvVideoLayout 两栏）截图夹具。
//
// 跑法（在 `work/FloraNoPiliPlus-main` 下，由外部 runner 带绝对目录）：
//   flutter test test/tv/flora_video_render_test.dart \
//     --dart-define=flora.renderDir=E:/some/abs/dir
//
// 没传 `flora.renderDir` 时两个用例都 skip，默认 CI 不产出图片。
//
// 这张图只做「页面内容」：TvVideoLayout 的播放器栏 + 简介栏 + 右侧边栏，
// 不含主壳的左侧 rail / 顶部导航 / 底部状态条 —— 那部分由壳层截图负责。
// 右栏顺序照生产 `view.dart::_tvSidebar()`：TvVideoSidebar 里选集在上、
// 相关推荐在下，选集条用生产 TvEpisodeStrip；这里不手写旧顺序、也没有屏幕返回条。
//
// 夹具里只有版式是真的：
//   * TvVideoLayout / TvVideoActions / TvVideoAction / TvVideoSection /
//     FloraSectionLabel / FloraStructureLine 全部是生产组件；
//   * 播放器是**占位块**，不是视频帧，画面上直接写着「未接入真实视频源」；
//     底部那条进度/按钮只是静态示意（真实控件是播放时才叠加的
//     TvPlayerControls），不要把它当成真实播放状态；
//   * 标题、UP 主、播放量、简介、相关推荐都是常量，同一份输入永远同一张图。
//
// 和真机不一样、必须在这里补齐的两件事：
//   1. 字体：flutter_tester 没有系统字体，中文和图标都会画成方块。
//      加载随包分发的 HarmonyOS Sans SC（Regular 400 + Bold 700，见
//      lib/utils/oh_font.dart）与 $FLUTTER_ROOT 下的 MaterialIcons ——
//      和真机是同一套字库，不再借 C:/Windows/Fonts/simhei.ttf。
//   2. 主题：用临时 Hive 初始化 Pref 后取 `MyApp.getAllTheme()` 的当前
//      TV 亮/暗生产主题（含 Rhine 中性色与当前 token），只把字形换成
//      随包分发的 HarmonyOS Sans SC。
//
// 1080p 逻辑视口、DPR 8 直接输出 15360×8640（不后置放大）。
//
// 生产 UgcIntroPanel 把简介直接排在按钮下面；参考图用档案式小标题分隔，
// 夹具沿用参考图的分节，方便和 release/ui/02_video.png 对读。
//
// 旧图不能动：本文件只往 `flora.renderDir` 里写，并显式拒绝写到
// `release/ui`（那是发布用的历史截图目录，由人工/runner 决定是否替换）。

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/main.dart';
import 'package:PiliPlus/pages/video/widgets/tv_episode_strip.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_sidebar.dart';
import 'package:PiliPlus/utils/oh_font.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// 由 runner 传入的绝对输出目录；为空表示这次不截图。
const String _renderDir = String.fromEnvironment('flora.renderDir');

/// 逻辑尺寸 1920x1080，DPR 8 直接落盘 = 15360x8640。
const double _logicalWidth = 1920;
const double _logicalHeight = 1080;
const int _pixelRatio = 8;
const int _expectedPixelWidth = 15360;
const int _expectedPixelHeight = 8640;

const Key _captureKey = ValueKey('flora-video-capture');
const Key _playerKey = ValueKey('flora-video-player');
const PageStorageKey<String> _sidebarKey = PageStorageKey('tvVideoSidebar');

/// 加载进测试引擎的中文字族名（同时兼任 Roboto 兜底）。
const String _cjkFont = OhFont.family;

/// 品牌粉：`colorThemeTypes[0]`，也是 `MyApp.getAllTheme()` 的默认种子色。
const Color _brand = Color(0xFFF06292);

/// 常量内容：不联网、不取时间，保证每次渲染像素一致。
const String _videoTitle = '3 小时讲透傅里叶变换，从零开始到能动手用';
const String _videoMeta = '233.1 万播放   ·   1284 弹幕   ·   2026-12-08';
const String _upName = '李永乐老师官方';
const String _upFans = '128.4 万粉丝';
const String _introText =
    '这期我们从最直观的「一圈一圈转」讲起，不写公式也能看懂傅里叶变换在做什么。'
    '后半段会动手写代码，把一段声音拆成频谱，再把它拼回去。适合完全没接触过的同学。';

/// 相关推荐：`(标题, 时长, 播放量)`，顺序固定。
const List<({String title, String duration, String views})> _related = [
  (title: '傅里叶变换到底在干什么？用动画讲明白', duration: '4:00', views: '12.0 万播放'),
  (title: '从零开始学信号处理 第一讲', duration: '5:13', views: '19.1 万播放'),
  (title: '数学之美：为什么要有频域', duration: '6:26', views: '26.2 万播放'),
  (title: '5 分钟看懂傅里叶级数', duration: '7:39', views: '33.3 万播放'),
  (title: '我用了 10 年才真正理解这个公式', duration: '8:52', views: '40.4 万播放'),
  (title: '声音是怎么变成一串数字的', duration: '9:05', views: '47.5 万播放'),
  (title: '线性代数 + 傅里叶：一套自家的工具', duration: '10:18', views: '54.6 万播放'),
  (title: '为什么降噪要用到频域', duration: '11:31', views: '61.7 万播放'),
];

/// 封面占位用的确定性色对（不引用任何网络图）。
const List<(Color, Color)> _thumbTints = [
  (Color(0xFF3B2E5A), Color(0xFF6E4B7A)),
  (Color(0xFF1F4E4A), Color(0xFF2F7A63)),
  (Color(0xFF4A4A1F), Color(0xFF7A7A2F)),
  (Color(0xFF4A3020), Color(0xFF7A5230)),
  (Color(0xFF4A1F2A), Color(0xFF7A2F3A)),
  (Color(0xFF2F1F4A), Color(0xFF52307A)),
  (Color(0xFF1F2F4A), Color(0xFF30527A)),
  (Color(0xFF1F4A3A), Color(0xFF2F7A52)),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final String? skipReason = _renderDir.isEmpty
      ? '未传 --dart-define=flora.renderDir=<绝对目录>，跳过截图'
      : null;

  late Directory tempDir;

  setUpAll(() async {
    if (skipReason != null) return;
    final outDir = Directory(_renderDir);
    if (!outDir.isAbsolute) {
      throw StateError('flora.renderDir 必须是绝对路径，收到：$_renderDir');
    }
    final normalized = p.normalize(outDir.absolute.path).replaceAll('\\', '/');
    if (normalized.endsWith('/release/ui')) {
      throw StateError(
        '拒绝写入 $normalized：release/ui 是历史发布截图，旧图不能动。'
        '请把 flora.renderDir 指到一个独立输出目录。',
      );
    }
    await outDir.create(recursive: true);
    await _loadFonts();
    tempDir = await Directory.systemTemp.createTemp('flora_video_render_');
    appSupportDirPath = tempDir.path;
    await GStorage.init();
    Get.testMode = true;
    final (light, dark) = MyApp.getAllTheme();
    _darkTheme = _withCjkFont(dark);
    _lightTheme = _withCjkFont(light);
  });

  tearDownAll(() async {
    if (skipReason != null) return;
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('02 视频详情（深色 · 播放器占位，非真实视频）', (tester) async {
    final focuses = _Focuses();
    addTearDown(focuses.dispose);

    await _pump(tester, _themeData(Brightness.dark), focuses);
    _expectLayout(tester);

    await _capturePng(tester, '02_video.png');
  }, skip: skipReason != null);

  testWidgets('06 视频详情（浅色 · 播放器占位，非真实视频）', (tester) async {
    final focuses = _Focuses();
    addTearDown(focuses.dispose);

    await _pump(tester, _themeData(Brightness.light), focuses);
    _expectLayout(tester);

    await _capturePng(tester, '06_video_light.png');
  }, skip: skipReason != null);
}

// ── 版式断言 ────────────────────────────────────────────────────────

/// 截图之外的低成本体检：确认这一帧真的是 16:9 播放器 + 右侧边栏，
/// 而不是某个断点塌成了单栏。
void _expectLayout(WidgetTester tester) {
  expect(find.text(_videoTitle), findsOneWidget);
  expect(find.text(_upName), findsOneWidget);
  expect(find.text(_introText), findsOneWidget);
  expect(find.text('相关推荐'), findsOneWidget);
  // 生产 TvVideoSidebar：选集在上、相关推荐在下，且选集条是 TvEpisodeStrip。
  expect(find.text('EPISODES'), findsOneWidget);
  expect(find.text('RELATED'), findsOneWidget);
  expect(
    tester.getRect(find.text('EPISODES')).top,
    lessThan(tester.getRect(find.text('RELATED')).top),
    reason: '选集必须排在相关推荐上面（TvVideoSidebar 的固定顺序）',
  );
  expect(find.byKey(const ValueKey('tv-episode-0')), findsOneWidget);
  expect(tester.takeException(), isNull);

  final player = tester.getRect(find.byKey(_playerKey));
  final sidebarRect = tester.getRect(find.byKey(_sidebarKey));
  expect(
    sidebarRect.left,
    greaterThan(player.right),
    reason: '1920 宽必须走 TvVideoLayout 的两栏：相关推荐在右侧独立滚动',
  );
  expect(
    player.width / player.height,
    closeTo(16 / 9, 0.01),
    reason: '播放器保持 16:9',
  );
}

// ── 夹具 ────────────────────────────────────────────────────────────

/// 页面里所有可聚焦目标的宿主。和 tv_video_layout_test.dart 一样，
/// 玩家/操作按钮各有一个 FocusNode，避免测试里的焦点顺序漂移。
class _Focuses {
  final player = FocusNode(debugLabel: 'tvVideoPlayer');
  final coin = FocusNode(debugLabel: 'tvVideoCoin');
  final favorite = FocusNode(debugLabel: 'tvVideoFavorite');
  final comment = FocusNode(debugLabel: 'tvVideoComment');
  final watchLater = FocusNode(debugLabel: 'tvVideoWatchLater');
  final follow = FocusNode(debugLabel: 'tvVideoFollow');

  void dispose() {
    player.dispose();
    coin.dispose();
    favorite.dispose();
    comment.dispose();
    watchLater.dispose();
    follow.dispose();
  }
}

/// 分P：`P1`…`P12`，当前集是 P1。夹具里不切集，只为验证选集条的版面与顺序。
List<TvEpisodeEntry> _episodes() => [
  for (var i = 0; i < 12; i++)
    TvEpisodeEntry(
      label: 'P${i + 1}',
      selected: i == 0,
      onSelected: () {},
    ),
];

class _VideoDetailFixture extends StatelessWidget {
  const _VideoDetailFixture({required this.focuses});

  final _Focuses focuses;

  @override
  Widget build(BuildContext context) {
    return TvVideoLayout(
      playerBuilder: (width, height) => _PlayerPlaceholder(
        width: width,
        height: height,
        focusNode: focuses.player,
      ),
      details: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: FloraTokens.sp4),
            child: _VideoIntro(focuses: focuses),
          ),
        ),
      ],
      // 顺序与生产 `view.dart::_tvSidebar()` 一致：选集在上、相关推荐在下。
      sidebar: [
        TvVideoSidebar(
          episodes: SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: FloraTokens.sp4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: FloraTokens.sp2,
                children: [
                  const FloraSectionLabel(en: 'EPISODES', zh: '选集'),
                  const FloraStructureLine(),
                  TvEpisodeStrip(entries: _episodes()),
                ],
              ),
            ),
          ),
          related: const [
            TvVideoSection(en: 'RELATED', zh: '相关推荐'),
            SliverToBoxAdapter(child: _RelatedList()),
          ],
        ),
      ],
    );
  }
}

/// 播放器**占位**：深色画布 + 居中说明 + 一条静态控制条示意。
///
/// 这里故意不放任何视频帧或模糊截图：图要能自证「不是真视频」。
class _PlayerPlaceholder extends StatelessWidget {
  const _PlayerPlaceholder({
    required this.width,
    required this.height,
    required this.focusNode,
  });

  final double width;
  final double height;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: focusNode,
      child: SizedBox(
        key: _playerKey,
        width: width,
        height: height,
        child: ColoredBox(
          // 播放器在亮色主题里也是深底，和真机一致。
          color: const Color(0xFF141013),
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_circle_outline,
                      size: 56,
                      color: Colors.white.withValues(alpha: 0.28),
                    ),
                    const SizedBox(height: FloraTokens.sp3),
                    Text(
                      '播放器占位',
                      style: TextStyle(
                        fontSize: FloraTokens.fontSection,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                    const SizedBox(height: FloraTokens.sp2),
                    Text(
                      'PLAYER PLACEHOLDER · 未接入真实视频源',
                      style: TextStyle(
                        fontSize: FloraTokens.fontMicro,
                        letterSpacing: 1.2,
                        color: Colors.white.withValues(alpha: 0.34),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: const _PlayerChromePreview(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 播放器底部的控制条示意。真实控件是播放时叠加的 TvPlayerControls，
/// 这里只画位置、字号和强调色，静态、不可交互。
class _PlayerChromePreview extends StatelessWidget {
  const _PlayerChromePreview();

  @override
  Widget build(BuildContext context) {
    final muted = Colors.white.withValues(alpha: 0.62);
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          FloraTokens.sp3,
          FloraTokens.sp3,
          FloraTokens.sp3,
          FloraTokens.sp2,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('12:41', style: TextStyle(fontSize: 11, color: muted)),
                const SizedBox(width: FloraTokens.sp2),
                Expanded(
                  child: SizedBox(
                    height: 2,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 33,
                          child: Container(color: _brand),
                        ),
                        Expanded(
                          flex: 67,
                          child: ColoredBox(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: FloraTokens.sp2),
                Text('38:12', style: TextStyle(fontSize: 11, color: muted)),
              ],
            ),
            const SizedBox(height: FloraTokens.sp2),
            Row(
              spacing: FloraTokens.sp5,
              children: [
                Icon(Icons.play_arrow, size: 18, color: muted),
                for (final label in const [
                  '-10 秒',
                  '+10 秒',
                  '选集',
                  '1080P',
                  '弹幕',
                  '全屏',
                ])
                  Text(label, style: TextStyle(fontSize: 12, color: muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoIntro extends StatelessWidget {
  const _VideoIntro({required this.focuses});

  final _Focuses focuses;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = FloraTokens.muted(scheme);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: FloraTokens.sp2,
      children: [
        const Text(
          _videoTitle,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        // UP 主：头像用首字圆牌占位，不加载任何网络头像。
        Row(
          children: [
            _AvatarPlaceholder(name: _upName),
            const SizedBox(width: FloraTokens.sp3),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: FloraTokens.sp1,
              children: [
                Text(
                  _upName,
                  style: const TextStyle(
                    fontSize: FloraTokens.fontContent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _upFans,
                  style: TextStyle(
                    fontSize: FloraTokens.fontMicro,
                    color: muted,
                  ),
                ),
              ],
            ),
            const SizedBox(width: FloraTokens.sp3),
            TvVideoAction(
              label: '关注',
              selected: true,
              focusNode: focuses.follow,
              onPressed: () {},
            ),
          ],
        ),
        Text(
          _videoMeta,
          style: TextStyle(fontSize: FloraTokens.fontLabel, color: muted),
        ),
        TvVideoActions(
          leading: [
            TvVideoAction(
              label: '投币',
              detail: '8.1 万',
              focusNode: focuses.coin,
              onPressed: () {},
            ),
          ],
          favorite: TvVideoAction(
            label: '点赞',
            detail: '12.4 万',
            selected: true,
            focusNode: focuses.favorite,
            onPressed: () {},
          ),
          comment: TvVideoAction(
            label: '评论',
            detail: '1284',
            focusNode: focuses.comment,
            onPressed: () {},
          ),
          watchLater: TvVideoAction(
            label: '稍后再看',
            focusNode: focuses.watchLater,
            onPressed: () {},
          ),
          trailing: [TvVideoAction(label: '缓存', onPressed: () {})],
        ),
        const SizedBox(height: FloraTokens.sp3),
        const FloraSectionLabel(en: 'DESCRIPTION', zh: '简介'),
        const FloraStructureLine(),
        Text(
          _introText,
          style: TextStyle(
            fontSize: FloraTokens.fontContentSmall,
            height: 1.6,
            color: muted,
          ),
        ),
      ],
    );
  }
}

/// UP 主头像占位：品牌粉细边 + 首字，确定性、不联网。
class _AvatarPlaceholder extends StatelessWidget {
  const _AvatarPlaceholder({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: FloraTokens.panel(scheme),
        border: Border.all(color: FloraTokens.line(scheme)),
      ),
      child: Text(
        name.substring(0, 1),
        style: TextStyle(
          fontSize: FloraTokens.fontLabel,
          fontWeight: FontWeight.w600,
          color: FloraTokens.accent(scheme),
        ),
      ),
    );
  }
}

/// 右侧相关推荐：生产 TvVideoSection 标题 + 8 行常量条目。
///
/// 第二行画上 1px 焦点框（和参考图一致），模拟遥控器停在它上面；
/// 焦点框画在行内部，不改变行高，避免整列跟着抖。
class _RelatedList extends StatelessWidget {
  const _RelatedList();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FloraTokens.sp2,
      children: [
        for (final (index, item) in _related.indexed)
          _RelatedRow(index: index, item: item, scheme: scheme),
      ],
    );
  }
}

class _RelatedRow extends StatelessWidget {
  const _RelatedRow({
    required this.index,
    required this.item,
    required this.scheme,
  });

  final int index;
  final ({String title, String duration, String views}) item;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final focused = index == 1;
    final (top, bottom) = _thumbTints[index % _thumbTints.length];
    return Container(
      // 外高 66 = 63 内容 + 焦点框上下各 1.5，框不挤内容、不改变行高。
      height: 66,
      decoration: BoxDecoration(
        border: focused
            ? Border.all(
                color: FloraTokens.accent(scheme),
                width: FloraTokens.focusWidth,
              )
            : null,
      ),
      padding: const EdgeInsets.only(right: FloraTokens.sp2),
      child: Row(
        children: [
          SizedBox(
            width: 112,
            height: 63,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [top, bottom],
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.62),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      child: Text(
                        item.duration,
                        style: const TextStyle(
                          fontSize: FloraTokens.fontMicro,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: FloraTokens.sp3),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: FloraTokens.sp1,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: FloraTokens.fontContentSmall,
                    height: 1.3,
                  ),
                ),
                Text(
                  item.views,
                  style: TextStyle(
                    fontSize: FloraTokens.fontMicro,
                    color: FloraTokens.muted(scheme),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── 主题 ────────────────────────────────────────────────────────────

/// `setUpAll` 中由当前 TV 生产主题算出的亮/暗色板（叠中文字族）。
late ThemeData _darkTheme;
late ThemeData _lightTheme;

ThemeData _withCjkFont(ThemeData base) => base.copyWith(
  textTheme: base.textTheme.apply(fontFamily: _cjkFont),
  primaryTextTheme: base.primaryTextTheme.apply(fontFamily: _cjkFont),
);

ThemeData _themeData(Brightness brightness) =>
    brightness == Brightness.dark ? _darkTheme : _lightTheme;

// ── 字体 ────────────────────────────────────────────────────────────

Future<void> _loadFonts() async {
  final regular = await _bundledFont(OhFont.assetRegular);
  final bold = await _bundledFont(OhFont.assetBold);

  // HarmonyOS Sans SC：主题显式指定的族（Regular 400 + Bold 700 两张静态字重）；
  // Roboto：Material Typography 的默认族，防止某些 Text 没走主题字体。
  await (FontLoader(_cjkFont)
        ..addFont(Future.value(regular))
        ..addFont(Future.value(bold)))
      .load();
  await (FontLoader('Roboto')..addFont(Future.value(regular))).load();

  final icons = _findMaterialIcons();
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(ByteData.sublistView(await icons.readAsBytes())),
      ))
      .load();
}

/// 读随包分发的字库：先走资产 bundle，bundle 里没有就直接读工程内的文件
/// （`flutter test` 的 cwd 是包根目录）。
Future<ByteData> _bundledFont(String asset) async {
  try {
    return await rootBundle.load(asset);
  } catch (_) {
    final file = File(asset);
    if (!file.existsSync()) rethrow;
    return ByteData.sublistView(await file.readAsBytes());
  }
}

/// MaterialIcons 的常规位置是 `<flutter-root>/bin/cache/artifacts/material_fonts/`。
///
/// 优先 `FLUTTER_ROOT`；拿不到时从 `flutter_tester` 的可执行路径往上找
/// （它在 `<root>/bin/cache/artifacts/engine/<platform>/`），这样 runner
/// 忘了导环境变量也能跑。
File _findMaterialIcons() {
  const relative =
      'bin/cache/artifacts/material_fonts/materialicons-regular.otf';

  final roots = <String>[];
  final envRoot = Platform.environment['FLUTTER_ROOT']?.trim();
  if (envRoot != null && envRoot.isNotEmpty) roots.add(envRoot);

  Directory? dir = File(Platform.resolvedExecutable).parent;
  while (dir != null) {
    roots.add(dir.path);
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }

  for (final root in roots) {
    final candidate = File(p.join(root, relative));
    if (candidate.existsSync()) return candidate;
  }

  throw StateError(
    '找不到 MaterialIcons（图标会画成方块）。'
    '请把 FLUTTER_ROOT 指向 Flutter SDK；已尝试：$roots',
  );
}

// ── 渲染与落盘 ──────────────────────────────────────────────────────

Future<void> _pump(
  WidgetTester tester,
  ThemeData theme,
  _Focuses focuses,
) async {
  tester.view.physicalSize = const Size(
    _logicalWidth * _pixelRatio,
    _logicalHeight * _pixelRatio,
  );
  tester.view.devicePixelRatio = _pixelRatio.toDouble();
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    // RepaintBoundary 包住整个 App：截图含 Scaffold 底色，逻辑尺寸 1920x1080。
    RepaintBoundary(
      key: _captureKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(body: _VideoDetailFixture(focuses: focuses)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// `toImage` 与 `dart:io` 都是真实异步，必须放在 `tester.runAsync` 里，
/// 否则 fake async 时钟不会推进，测试会挂死。
Future<void> _capturePng(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  expect(
    boundary.size,
    const Size(_logicalWidth, _logicalHeight),
    reason: 'RepaintBoundary 的逻辑尺寸必须是 1920x1080',
  );

  final file = File(p.join(_renderDir, name));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio.toDouble());
    try {
      expect(
        image.width,
        _expectedPixelWidth,
        reason: '实际像素宽必须是 $_expectedPixelWidth（1920×$_pixelRatio）',
      );
      expect(
        image.height,
        _expectedPixelHeight,
        reason: '实际像素高必须是 $_expectedPixelHeight（1080×$_pixelRatio）',
      );

      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      expect(bytes, isNotNull, reason: 'PNG 编码失败');

      await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(0));
    } finally {
      image.dispose();
    }
  });

  // 截图之外的副作用检查：真实文件确实落在传入目录里。
  expect(file.path, p.join(_renderDir, name));
}
