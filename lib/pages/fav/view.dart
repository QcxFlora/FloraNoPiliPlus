import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/fav_type.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/common/common_controller.dart'
    show CommonController, ScrollOrRefreshMixin;
import 'package:PiliPlus/pages/fav/article/controller.dart';
import 'package:PiliPlus/pages/fav/cheese/controller.dart';
import 'package:PiliPlus/pages/fav/controller_scope.dart';
import 'package:PiliPlus/pages/fav/note/controller.dart';
import 'package:PiliPlus/pages/fav/pgc/controller.dart';
import 'package:PiliPlus/pages/fav/topic/controller.dart';
import 'package:PiliPlus/pages/fav/video/controller.dart';
import 'package:PiliPlus/pages/fav_folder_sort/view.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:PiliPlus/common/widgets/appbar/flora_app_bar.dart';
import 'package:material_ui/material_ui.dart';

class FavPage extends StatefulWidget {
  const FavPage({super.key}) : _embedded = false;
  const FavPage.embedded({super.key}) : _embedded = true;

  final bool _embedded;

  @override
  State<FavPage> createState() => _FavPageState();
}

enum _VideoAction {
  create('新建收藏夹', Icons.add),
  sort('收藏夹排序', Icons.sort),
  search('搜索收藏夹', Icons.search_outlined);

  const _VideoAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _FavPageState extends State<FavPage> with SingleTickerProviderStateMixin {
  static final _tabs = [for (final tab in FavTabType.values) tab.title];
  // 这些 ID 由主壳持久化，文案和显示顺序可独立调整。
  static final _tabIds = [
    for (final tab in FavTabType.values)
      switch (tab) {
        FavTabType.video => 'video',
        FavTabType.bangumi => 'bangumi',
        FavTabType.cinema => 'cinema',
        FavTabType.article => 'article',
        FavTabType.note => 'note',
        FavTabType.topic => 'topic',
        FavTabType.cheese => 'cheese',
      },
  ];

  final _controllers = FavControllers();
  TabController? _tabController;
  int? _embeddedIndex;
  final _visitedTabs = <int>{};

  FavController get _favController => _controllers.put(FavController.new);

  @override
  void initState() {
    super.initState();
    if (!widget._embedded) {
      final arguments = Get.arguments;
      final initialIndex =
          arguments is int &&
              arguments >= 0 &&
              arguments < FavTabType.values.length
          ? arguments
          : 0;
      _tabController = TabController(
        length: FavTabType.values.length,
        vsync: this,
        initialIndex: initialIndex,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget._embedded && _embeddedIndex == null) {
      final index =
          TvBrowseScope.maybeOf(context)
              ?.initialTabIndex(_tabIds, fallback: 0) ??
          0;
      _embeddedIndex = index;
      _visitedTabs.add(index);
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _controllers.dispose();
    super.dispose();
  }

  Future<void> _createFolder() async {
    final folder = await Get.toNamed('/createFav');
    if (!mounted || folder is! FavFolderInfo) return;
    final state = _favController.loadingState;
    final list = state.value.dataOrNull;
    if (list != null && list.isNotEmpty) {
      list.insert(1, folder);
      state.refresh();
    } else {
      state.value = Success([folder]);
    }
  }

  void _handleVideoAction(_VideoAction action) {
    switch (action) {
      case _VideoAction.create:
        _createFolder();
      case _VideoAction.sort:
        if (_favController.loadingState.value.dataOrNull?.isEmpty != false) {
          return;
        }
        if (!_favController.isEnd) {
          SmartDialog.showToast('加载全部收藏夹再排序');
          return;
        }
        Get.to(FavFolderSortPage(favController: _favController));
      case _VideoAction.search:
        final folder =
            _favController.loadingState.value.dataOrNull?.firstOrNull;
        if (folder == null) return;
        Get.toNamed(
          '/favSearch',
          arguments: {
            'type': 1,
            'mediaId': folder.id,
            'title': folder.title,
            'count': folder.mediaCount,
            'isOwner': true,
          },
        );
    }
  }

  /// 顶栏重按当前收藏分类：只刷新本页作用域内已经挂载的 controller。
  ///
  /// [FavControllers.find] 按本页实例和页签名查找，不会顺手创建没看过的
  /// 页签，也不会串到其它账号的收藏页；请求在途时直接跳过，避免
  /// `onRefresh` 先把分页重置到第一页、却被 `isLoading` 拦下。
  void _refreshCurrentTab(int index) {
    switch (FavTabType.values[index]) {
      case FavTabType.video:
        _refreshMounted(_controllers.find<FavController>());
      case FavTabType.article:
        _refreshMounted(_controllers.find<FavArticleController>());
      case FavTabType.topic:
        _refreshMounted(_controllers.find<FavTopicController>());
      case FavTabType.cheese:
        _refreshMounted(_controllers.find<FavCheeseController>());
      case FavTabType.bangumi:
        _refreshPgc(1);
      case FavTabType.cinema:
        _refreshPgc(2);
      case FavTabType.note:
        _refreshNote();
    }
  }

  /// 追番 / 追剧的 type 与各自组合页的内层 followStatus 一起定位 controller。
  void _refreshPgc(int type) {
    final followStatus = _controllers.pgcFollowStatus[type];
    if (followStatus == null) return;
    _refreshMounted(
      FavPgcController.lookup(_controllers, type, followStatus),
    );
  }

  /// 笔记组合页的未发布 / 公开两个内层列表各有独立 list tag。
  void _refreshNote() {
    final isPublish = _controllers.noteIsPublish;
    if (isPublish == null) return;
    _refreshMounted(
      _controllers.find<FavNoteController>(list: isPublish.toString()),
    );
  }

  /// 收藏子页的刷新指示器没把 key 交给 controller，`showRefresh()` 会直接
  /// 落到 `onRefresh()`；先挡住请求在途的情况，避免分页被重置到第一页。
  void _refreshMounted(CommonController<dynamic, dynamic>? controller) {
    if (controller == null || controller.isLoading) return;
    final scroll = controller.scrollController;
    if (scroll.hasClients) scroll.jumpTo(0);
    controller.showRefresh();
  }

  @override
  Widget build(BuildContext context) => FavControllerScope(
    controllers: _controllers,
    child: widget._embedded ? _buildEmbedded() : _buildStandalone(),
  );

  Widget _buildEmbedded() {
    final selectedIndex = _embeddedIndex!;
    return TvBrowsePane(
      header: TvBrowseBar(
        title: '我的收藏',
        tabs: _tabs,
        tabIds: _tabIds,
        selectedIndex: selectedIndex,
        onSelected: (index) {
          if (index == selectedIndex) return;
          setState(() {
            _embeddedIndex = index;
            _visitedTabs.add(index);
          });
        },
        onReselected: _refreshCurrentTab,
        actions: selectedIndex == FavTabType.video.index
            ? PopupMenuButton<_VideoAction>(
                tooltip: '收藏夹操作',
                onSelected: _handleVideoAction,
                itemBuilder: (context) => [
                  for (final action in _VideoAction.values)
                    PopupMenuItem(value: action, child: Text(action.label)),
                ],
              )
            : null,
      ),
      child: IndexedStack(
        index: selectedIndex,
        children: [
          for (final tab in FavTabType.values)
            if (_visitedTabs.contains(tab.index))
              ExcludeFocus(
                excluding: tab.index != selectedIndex,
                child: TickerMode(
                  enabled: tab.index == selectedIndex,
                  child: tab.page,
                ),
              )
            else
              const SizedBox.shrink(),
        ],
      ),
    );
  }

  Widget _buildStandalone() {
    final tabController = _tabController!;
    return SimpleScaffold(
      appBar: FloraAppBar(
        title: const Text('我的收藏'),
        actions: [
          ListenableBuilder(
            listenable: tabController,
            builder: (context, child) =>
                tabController.index == FavTabType.video.index
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final action in _VideoAction.values)
                        IconButton(
                          onPressed: () => _handleVideoAction(action),
                          icon: Icon(action.icon),
                          tooltip: action == _VideoAction.search
                              ? '搜索'
                              : action.label,
                        ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ViewSafeArea(
        child: Column(
          children: [
            TabBar(
              controller: tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final label in _tabs) Tab(text: label)],
              onTap: (index) {
                if (tabController.indexIsChanging) return;
                final ScrollOrRefreshMixin? controller = switch (FavTabType
                    .values[index]) {
                  FavTabType.video => _controllers.find<FavController>(),
                  FavTabType.article =>
                    _controllers.find<FavArticleController>(),
                  FavTabType.topic => _controllers.find<FavTopicController>(),
                  FavTabType.cheese => _controllers.find<FavCheeseController>(),
                  _ => null,
                };
                controller?.scrollController.animToTop();
              },
            ),
            Expanded(
              child: tabBarView(
                controller: tabController,
                children: [for (final tab in FavTabType.values) tab.page],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
