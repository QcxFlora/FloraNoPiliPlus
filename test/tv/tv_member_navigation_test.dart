import 'dart:io';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/tv/tv_focus_indicator.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/main.dart';
import 'package:PiliPlus/models_new/space/space/data.dart';
import 'package:PiliPlus/models_new/space/space_archive/data.dart';
import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/pages/member/controller.dart';
import 'package:PiliPlus/pages/member/widget/tv_member_layout.dart';
import 'package:PiliPlus/pages/member_video/controller.dart';
import 'package:PiliPlus/pages/member_video/view.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/oh_font.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

const _renderDir = String.fromEnvironment('flora.renderDir');
const _fixtureTag = 'member-offline';
const _profileKey = ValueKey('tv-member-profile');
const _captureKey = ValueKey('tv-member-capture');
const _memberName = '山海影像工作室';
const _signature = '拍摄山野、海岸与日常。也分享旅行中的相机、声音和剪辑笔记。';
const _creatorMid = 4242;

const _titles = [
  '雪线以北 | 冬日山谷的最后一束光',
  '海风来信 | 海岛三日纪行',
  '在无人的公路上等一次日出',
  '旅行影像手记：背包里带了什么？',
  '用三种镜头拍同一片森林',
  '停在蓝调时刻的港口',
  '山里的雨声，十分钟纯享',
  '夜行录 | 城市与星光',
  '剪辑笔记：让声音带我们回到现场',
  '从江边走到最高处，沿途的风景',
  '一支短片的封面怎么拍',
  '落雨时，留一盏灯',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory storageDir;

  setUpAll(() async {
    storageDir = await Directory.systemTemp.createTemp('flora_tv_member_');
    appSupportDirPath = storageDir.path;
    await GStorage.init();
    if (_renderDir.isNotEmpty) await _loadFonts();
  });

  tearDown(Get.reset);

  tearDownAll(() async {
    await Hive.close();
    await storageDir.delete(recursive: true);
  });

  testWidgets('space previews real pages and Back restores the prior menu', (
    tester,
  ) async {
    final controller = await _pump(tester);
    expect(find.text(_memberName), findsOneWidget);
    expect(find.text(_signature), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(_profileKey),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('私信'), findsNothing);
    expect(find.byKey(const ValueKey('tv-search')), findsNothing);
    expect(_focusWithin(_rail('home')), isTrue);

    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusWithin(_rail('contribute')), isTrue);
    expect(controller.tabController!.index, 0);
    expect(find.text('山野短片'), findsOneWidget);
    expect(find.text('全部合集/列表'), findsOneWidget);
    expect(find.text('创作手记'), findsOneWidget);
    expect(find.text('拍摄图文'), findsOneWidget);
    expect(find.text(_titles.first), findsOneWidget);

    await _key(tester, LogicalKeyboardKey.select);
    expect(controller.tabController!.index, 1);
    expect(_rail('contribute'), findsNothing);
    expect(_focusWithin(_tab(0, '视频')), isTrue);

    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(_focusWithin(_tab(1, '山野短片')), isTrue);
    expect(find.text('越过山脊之后'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.select);
    expect(_tab(1, '山野短片'), findsNothing);
    expect(find.text('越过山脊之后'), findsOneWidget);
    expect(_focusWithin(find.byType(MemberVideo)), isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_focusWithin(_tab(1, '山野短片')), isTrue);
    expect(_rail('contribute'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_focusWithin(_rail('contribute')), isTrue);
    expect(find.text('越过山脊之后'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TvMemberLayout), findsNothing);
  });

  testWidgets('the independent follow action toggles only on OK', (
    tester,
  ) async {
    final controller = await _pump(tester);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusWithin(_rail('tv-member-follow')), isTrue);
    expect(controller.followActivations, 0);
    expect(find.text('关注 UP'), findsOneWidget);

    await _key(tester, LogicalKeyboardKey.select);
    expect(controller.followActivations, 1);
    expect(find.text('取消关注'), findsOneWidget);
    expect(_focusWithin(_rail('tv-member-follow')), isTrue);
    await _key(tester, LogicalKeyboardKey.select);
    expect(controller.followActivations, 2);
    expect(find.text('关注 UP'), findsOneWidget);
  });

  testWidgets('own space offers the existing followings route', (tester) async {
    final controller = await _pump(tester, owner: true);
    expect(_rail('tv-member-follow'), findsNothing);
    expect(find.text('关注的 UP'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusWithin(_rail('tv-member-following')), isTrue);
    await _key(tester, LogicalKeyboardKey.select);
    expect(find.text('关注列表：$_creatorMid'), findsOneWidget);
    expect(controller.followActivations, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_focusWithin(_rail('tv-member-following')), isTrue);
  });

  testWidgets('captures the production space at its first two levels', (
    tester,
  ) async {
    await _pump(tester, rendering: true);
    // Both frames show the same video feed. The rail disappears on descent.
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusWithin(_rail('contribute')), isTrue);
    expect(_tab(0, '视频'), findsOneWidget);
    await _capture(tester, 'tv_member_01_rail.png');

    await _key(tester, LogicalKeyboardKey.select);
    expect(_rail('contribute'), findsNothing);
    expect(_focusWithin(_tab(0, '视频')), isTrue);
    await _capture(tester, 'tv_member_02_header.png');
  }, skip: _renderDir.isEmpty);
}

Finder _rail(String id) => find.byKey(ValueKey<Object>(id));
Finder _tab(int index, String title) => find.byKey(ValueKey((index, title)));

bool _focusWithin(Finder finder) {
  final context = FocusManager.instance.primaryFocus?.context;
  final targets = finder.evaluate().toSet();
  if (context == null) return false;
  if (targets.contains(context)) return true;
  var found = false;
  context.visitAncestorElements((element) {
    found = targets.contains(element);
    return !found;
  });
  return found;
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Future<_OfflineMemberController> _pump(
  WidgetTester tester, {
  bool owner = false,
  bool rendering = false,
}) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = _OfflineMemberController(
    owner: owner,
    fullRail: rendering,
  );
  final theme = rendering ? MyApp.getAllTheme().$2 : ThemeData();
  await tester.pumpWidget(
    RepaintBoundary(
      key: _captureKey,
      child: GetMaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme.copyWith(
          splashFactory: NoSplash.splashFactory,
          textTheme: rendering
              ? theme.textTheme.apply(fontFamily: OhFont.family)
              : null,
        ),
        builder: (_, child) => TvFocusIndicator(
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.select, includeRepeats: false):
                  ActivateIntent(),
            },
            child: child!,
          ),
        ),
        getPages: [
          GetPage(
            name: '/',
            page: () => const Scaffold(body: Text('entry')),
          ),
          GetPage(
            name: '/member-fixture',
            page: () => _OfflineSpace(controller: controller),
          ),
          GetPage(
            name: '/follow',
            page: () => Scaffold(body: Text('关注列表：${Get.arguments['mid']}')),
          ),
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
  Get.toNamed<void>('/member-fixture');
  await tester.pumpAndSettle();
  return controller;
}

class _OfflineSpace extends StatefulWidget {
  const _OfflineSpace({required this.controller});

  final _OfflineMemberController controller;

  @override
  State<_OfflineSpace> createState() => _OfflineSpaceState();
}

class _OfflineSpaceState extends State<_OfflineSpace> {
  @override
  void initState() {
    super.initState();
    Get
      ..put<MemberController>(widget.controller, tag: _fixtureTag)
      ..put<MemberVideoCtr>(
        _OfflineArchiveController(type: .video, titles: _titles),
        tag: '${_fixtureTag}videonullnull',
      )
      ..put<MemberVideoCtr>(
        _OfflineArchiveController(
          type: .season,
          seasonId: 510,
          titles: const ['越过山脊之后'],
        ),
        tag: '${_fixtureTag}season510null',
      );
  }

  @override
  Widget build(BuildContext context) =>
      TvMemberLayout(controller: widget.controller, heroTag: _fixtureTag);
}

class _OfflineMemberController extends MemberController {
  _OfflineMemberController({required bool owner, required this.fullRail})
    : _account = LoginAccount(
        BiliCookieJar.fromJson({'DedeUserID': owner ? '$_creatorMid' : '1100'}),
        null,
        null,
      ),
      super(mid: _creatorMid);

  final Account _account;
  @override
  Account get account => _account;

  final bool fullRail;
  int followActivations = 0;

  @override
  Future<LoadingState<SpaceData>> customGetData() async => Success(
    SpaceData.fromJson({
      'default_tab': 'home',
      'card': {'name': _memberName, 'sign': _signature},
      'tab2': [
        {'title': '主页', 'param': 'home'},
        {
          'title': '投稿',
          'param': 'contribute',
          'items': [
            {'title': '视频', 'param': 'video'},
            {'title': '山野短片', 'param': 'season_video', 'season_id': 510},
            {
              'title': '图文',
              'param': 'opus',
              'filter': [
                {'text': '创作手记', 'meta': 'all'},
                {'text': '拍摄图文', 'meta': 'article'},
              ],
            },
          ],
        },
        if (fullRail) ...[
          {'title': '动态', 'param': 'dynamic'},
          {'title': '收藏', 'param': 'favorite'},
          {'title': '追番', 'param': 'bangumi'},
          {'title': '课堂', 'param': 'cheese'},
        ],
      ],
      'archive': {'count': _titles.length, 'item': _archiveData(_titles)},
      'ugc_season': {'count': 1},
    }),
  );

  @override
  Future<void> onTvFollow() async {
    followActivations++;
    relation.value = isFollow ? 0 : 2;
  }
}

class _OfflineArchiveController extends MemberVideoCtr {
  _OfflineArchiveController({
    required super.type,
    super.seasonId,
    required this.titles,
  }) : super(
         heroTag: _fixtureTag,
         mid: _creatorMid,
         seriesId: null,
       );

  final List<String> titles;

  @override
  Future<LoadingState<SpaceArchiveData>> customGetData() async => Success(
    SpaceArchiveData(
      count: titles.length,
      hasNext: false,
      next: 0,
      item: _archiveData(titles).map(SpaceArchiveItem.fromJson).toList(),
    ),
  );
}

List<Map<String, Object>> _archiveData(List<String> titles) => [
  for (final (index, title) in titles.indexed)
    {
      'title': title,
      'param': '${4100 + index}',
      'goto': 'av',
      'duration': 180 + 43 * index,
      'play': 28000 + 6200 * index,
      'danmaku': 32 + 18 * index,
    },
];

Future<void> _loadFonts() async {
  final regular = rootBundle.load(OhFont.assetRegular);
  await (FontLoader(OhFont.family)
        ..addFont(regular)
        ..addFont(rootBundle.load(OhFont.assetBold)))
      .load();
  await (FontLoader('Roboto')..addFont(regular)).load();

  final envRoot = Platform.environment['FLUTTER_ROOT'];
  final roots = [?envRoot];
  var current = File(Platform.resolvedExecutable).parent;
  while (current.parent.path != current.path) {
    roots.add(current.path);
    current = current.parent;
  }
  final iconFile = roots
      .map(
        (root) => File(
          p.join(
            root,
            'bin',
            'cache',
            'artifacts',
            'material_fonts',
            'materialicons-regular.otf',
          ),
        ),
      )
      .firstWhere((file) => file.existsSync());
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(ByteData.sublistView(await iconFile.readAsBytes())),
      ))
      .load();
}

Future<void> _capture(WidgetTester tester, String fileName) async {
  final imageBoundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  expect(imageBoundary.size, const Size(1920, 1080));
  await tester.runAsync(() async {
    final directory = Directory(_renderDir);
    await directory.create(recursive: true);
    final image = await imageBoundary.toImage(pixelRatio: 2);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File(p.join(directory.path, fileName)).writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}
