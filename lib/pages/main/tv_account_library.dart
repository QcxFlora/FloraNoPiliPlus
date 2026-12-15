import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_centered_grid.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/common/later_view_type.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/history/tab.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/pages/fav/view.dart';
import 'package:PiliPlus/pages/history/base_controller.dart';
import 'package:PiliPlus/pages/history/controller.dart';
import 'package:PiliPlus/pages/history/widgets/item.dart' show onPushHistory;
import 'package:PiliPlus/pages/later/base_controller.dart';
import 'package:PiliPlus/pages/later/controller.dart';
import 'package:PiliPlus/pages/later/widgets/video_card_h_later.dart'
    show onPushLater;
import 'package:PiliPlus/pages/subscription/controller.dart';
import 'package:PiliPlus/pages/subscription/widgets/item.dart' show onPushSub;
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

int _tvAccountLibraryInstance = 0;

enum TvAccountLibraryKind {
  history('观看记录'),
  subscriptions('个人订阅'),
  later('稍后再看'),
  favorites('收藏');

  const TvAccountLibraryKind(this.title);

  final String title;
}

/// TV first-level personal content entries.
///
/// Mount this inside the main shell's [TvBrowseScope]. Each kind owns its
/// [TvBrowsePane] (header + content) and keeps the real controllers, paging
/// and navigation routes of the mobile pages. Use `ValueKey(Accounts.main.mid)`
/// at the call site when switching accounts.
class TvAccountLibrary extends StatelessWidget {
  const TvAccountLibrary({
    super.key,
    required this.kind,
    this.onLogin,
  });

  final TvAccountLibraryKind kind;

  /// Defaults to opening the real `/loginPage` route.
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    final accountService = Get.isRegistered<AccountService>()
        ? Get.find<AccountService>()
        : null;
    if (accountService == null) {
      return _signedIn(context, Accounts.main.isLogin);
    }
    return Obx(() => _signedIn(context, accountService.isLogin.value));
  }

  Widget _signedIn(BuildContext context, bool isLogin) {
    if (!isLogin) {
      return _TvLoginPane(
        kind: kind,
        onLogin: onLogin ?? () => Get.toNamed('/loginPage'),
      );
    }
    // A different account must never reuse another account's controllers.
    final key = ValueKey(Accounts.main.mid);
    return switch (kind) {
      TvAccountLibraryKind.history => _TvHistoryLibrary(key: key),
      TvAccountLibraryKind.subscriptions => _TvSubLibrary(key: key),
      TvAccountLibraryKind.later => _TvLaterLibrary(key: key),
      TvAccountLibraryKind.favorites => FavPage.embedded(key: key),
    };
  }
}

class _TvLoginPane extends StatelessWidget {
  const _TvLoginPane({required this.kind, required this.onLogin});

  final TvAccountLibraryKind kind;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return TvBrowsePane(
      header: TvBrowseBar(title: kind.title),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: FloraTokens.sp4,
          children: [
            Icon(
              Icons.account_circle_outlined,
              size: 48,
              color: FloraTokens.muted(ColorScheme.of(context)),
            ),
            Text(
              '登录后查看${kind.title}',
              style: const TextStyle(
                fontSize: FloraTokens.fontContent,
                fontWeight: FontWeight.w600,
              ),
            ),
            FilledButton.icon(
              onPressed: onLogin,
              icon: const Icon(Icons.qr_code),
              label: Text('扫码登录以查看${kind.title}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TvLoading extends StatelessWidget {
  const _TvLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}

class _TvNotice extends StatelessWidget {
  const _TvNotice({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FloraTokens.sp5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: FloraTokens.sp3,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 44,
              color: FloraTokens.muted(scheme),
            ),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: FloraTokens.fontContent,
                color: FloraTokens.muted(scheme),
              ),
            ),
            FilledButton.tonal(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

/// 16:9 cover with stack-positioned badges. Keep [overlays] as direct Stack
/// children because [PBadge] renders a [Positioned].
class _TvCover extends StatelessWidget {
  const _TvCover({required this.src, this.overlays = const []});

  final String? src;
  final List<Widget> overlays;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.hardEdge,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => NetworkImgLayer(
              src: src,
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              borderRadius: BorderRadius.zero,
            ),
          ),
          ...overlays,
        ],
      ),
    );
  }
}

class _TvCardText extends StatelessWidget {
  const _TvCardText({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: FloraTokens.fontContentSmall,
              fontWeight: FontWeight.w500,
              height: 1.32,
            ),
          ),
        ),
        if (subtitle?.isNotEmpty == true)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: FloraTokens.fontMicro,
              color: FloraTokens.muted(scheme),
            ),
          ),
      ],
    );
  }
}

class _TvHistoryLibrary extends StatefulWidget {
  const _TvHistoryLibrary({super.key});

  @override
  State<_TvHistoryLibrary> createState() => _TvHistoryLibraryState();
}

class _TvHistoryLibraryState extends State<_TvHistoryLibrary> {
  late final String _scope = 'tv-history-${_tvAccountLibraryInstance++}';
  late final HistoryBaseController _base;
  late final HistoryController _all;
  final Map<String, HistoryController> _controllers = {};
  final Set<String> _visited = {'all'};
  String _selectedId = 'all';
  bool _selectionReady = false;

  @override
  void initState() {
    super.initState();
    _base = Get.put(HistoryBaseController(), tag: '$_scope/base');
    _all = _createController('all', loadStatus: true);
  }

  HistoryController _createController(String id, {bool loadStatus = false}) {
    final controller = Get.put(
      HistoryController(
        id == 'all' ? null : id,
        baseController: _base,
        loadStatus: loadStatus,
      ),
      tag: '$_scope/$id',
    );
    _controllers[id] = controller;
    return controller;
  }

  HistoryController _ensureController(String id) =>
      _controllers[id] ?? _createController(id);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_selectionReady) return;
    _selectionReady = true;
    final saved = TvBrowseScope.maybeOf(context)?.savedTabId;
    if (saved != null && saved.isNotEmpty) _selectedId = saved;
  }

  @override
  void dispose() {
    for (final id in _controllers.keys.toList()) {
      Get.delete<HistoryController>(tag: '$_scope/$id', force: true);
    }
    Get.delete<HistoryBaseController>(tag: '$_scope/base', force: true);
    super.dispose();
  }

  List<String> _uniqueTabIds(Iterable<HistoryTab> tabs) {
    final ids = <String>['all'];
    for (final tab in tabs) {
      final type = tab.type;
      if (type == null || type.isEmpty || ids.contains(type)) continue;
      ids.add(type);
    }
    return ids;
  }

  List<String> _tabLabels(Iterable<HistoryTab> tabs, List<String> ids) {
    final names = <String, String>{};
    for (final tab in tabs) {
      final type = tab.type;
      if (type == null || type.isEmpty) continue;
      names[type] = tab.name?.isNotEmpty == true ? tab.name! : type;
    }
    return [
      '全部',
      for (final id in ids.skip(1)) names[id] ?? id,
    ];
  }

  void _selectTab(int index) {
    final ids = _uniqueTabIds(_all.tabs);
    if (index < 0 || index >= ids.length) return;
    final id = ids[index];
    _visited.add(id);
    _ensureController(id);
    if (id != _selectedId) {
      setState(() => _selectedId = id);
    }
  }

  void _reselectTab(int index) {
    final ids = _uniqueTabIds(_all.tabs);
    if (index < 0 || index >= ids.length) return;
    final id = ids[index];
    _visited.add(id);
    if (_selectedId != id) {
      setState(() => _selectedId = id);
    }
    final controller = _ensureController(id);
    if (controller.isLoading) return;
    final scroll = controller.scrollController;
    if (scroll.hasClients) scroll.jumpTo(0);
    controller.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final tabs = _all.tabs;
      final ids = _uniqueTabIds(tabs);
      final labels = _tabLabels(tabs, ids);
      final selectedId = ids.contains(_selectedId) ? _selectedId : 'all';
      final selectedIndex = ids.indexOf(selectedId);
      _visited.add(selectedId);
      return TvBrowsePane(
        header: TvBrowseBar(
          tabs: labels,
          tabIds: ids,
          selectedIndex: selectedIndex,
          onSelected: _selectTab,
          onReselected: _reselectTab,
        ),
        child: TvBrowseStack(
          index: selectedIndex,
          children: [
            for (final id in ids)
              if (_visited.contains(id))
                _TvHistoryTabView(
                  key: ValueKey(id),
                  controller: _ensureController(id),
                )
              else
                const SizedBox.shrink(),
          ],
        ),
      );
    });
  }
}

class _TvHistoryTabView extends StatelessWidget {
  const _TvHistoryTabView({super.key, required this.controller});

  final HistoryController controller;

  void _reload() {
    if (controller.isLoading) return;
    controller.onReload();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final state = controller.loadingState.value;
      return switch (state) {
        Loading() => const _TvLoading(),
        Success(:final response) =>
          response == null || response.isEmpty
              ? _TvNotice(
                  message: '暂无观看记录',
                  actionLabel: '刷新',
                  onAction: _reload,
                )
              : TvCenteredGrid(
                  controller: controller.scrollController,
                  itemCount: response.length,
                  itemBuilder: (context, index) =>
                      _TvHistoryCard(item: response[index]),
                  onActivate: (index) {
                    onPushHistory(response[index]);
                  },
                  onLoadMore: controller.onLoadMore,
                  hasMore: () => !controller.isEnd,
                ),
        Error(:final errMsg) => _TvNotice(
          message: errMsg ?? '观看记录加载失败',
          actionLabel: '重试',
          onAction: _reload,
        ),
      };
    });
  }
}

class _TvHistoryCard extends StatelessWidget {
  const _TvHistoryCard({required this.item});

  final HistoryItemModel item;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final cover = item.cover?.isNotEmpty == true
        ? item.cover
        : item.covers?.isNotEmpty == true
        ? item.covers!.first
        : '';
    final meta = [
      if (item.authorName?.isNotEmpty == true) item.authorName!,
      DateFormatUtils.chatFormat(item.viewAt, isHistory: true),
    ].where((text) => text.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TvCover(
          src: cover,
          overlays: [
            ?item.label,
            if (item.hasDuration) ...item.progressIndicator(scheme),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _TvCardText(title: item.title ?? '', subtitle: meta),
          ),
        ),
      ],
    );
  }
}

class _TvSubLibrary extends StatefulWidget {
  const _TvSubLibrary({super.key});

  @override
  State<_TvSubLibrary> createState() => _TvSubLibraryState();
}

class _TvSubLibraryState extends State<_TvSubLibrary> {
  late final String _scope = 'tv-sub-${_tvAccountLibraryInstance++}';
  late final SubController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(SubController(), tag: _scope);
  }

  @override
  void dispose() {
    Get.delete<SubController>(tag: _scope, force: true);
    super.dispose();
  }

  void _reload() {
    if (_controller.isLoading) return;
    _controller.onReload();
  }

  void _open(SubItemModel item) {
    final label = item.type2Label;
    final heroTag = Utils.makeHeroTag(item.id);
    onPushSub(label, heroTag, item);
  }

  @override
  Widget build(BuildContext context) {
    return TvBrowsePane(
      header: const TvBrowseBar(title: '个人订阅'),
      child: Obx(() {
        final state = _controller.loadingState.value;
        return switch (state) {
          Loading() => const _TvLoading(),
          Success(:final response) =>
            response == null || response.isEmpty
                ? _TvNotice(
                    message: '暂无订阅内容',
                    actionLabel: '刷新',
                    onAction: _reload,
                  )
                : TvCenteredGrid(
                    controller: _controller.scrollController,
                    itemCount: response.length,
                    itemBuilder: (context, index) =>
                        _TvSubCard(item: response[index]),
                    onActivate: (index) => _open(response[index]),
                    onLoadMore: _controller.onLoadMore,
                    hasMore: () => !_controller.isEnd,
                  ),
          Error(:final errMsg) => _TvNotice(
            message: errMsg ?? '订阅加载失败',
            actionLabel: '重试',
            onAction: _reload,
          ),
        };
      }),
    );
  }
}

class _TvSubCard extends StatelessWidget {
  const _TvSubCard({required this.item});

  final SubItemModel item;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      if (item.upper?.name?.isNotEmpty == true) item.upper!.name!,
      '${item.mediaCount ?? 0}个视频',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TvCover(
          src: item.cover,
          overlays: [
            PBadge(text: item.type2Label, top: 6, right: 6),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _TvCardText(title: item.title ?? '', subtitle: subtitle),
          ),
        ),
      ],
    );
  }
}

class _TvLaterLibrary extends StatefulWidget {
  const _TvLaterLibrary({super.key});

  @override
  State<_TvLaterLibrary> createState() => _TvLaterLibraryState();
}

class _TvLaterLibraryState extends State<_TvLaterLibrary> {
  static const _types = LaterViewType.values;
  static final _labels = [for (final type in _types) type.title];
  static final _tabIds = [for (final type in _types) type.name];

  late final String _scope = 'tv-later-${_tvAccountLibraryInstance++}';
  late final LaterBaseController _base;
  final Map<LaterViewType, LaterController> _controllers = {};
  final Set<int> _visited = {};
  int? _selected;
  bool _selectionReady = false;

  @override
  void initState() {
    super.initState();
    _base = Get.put(LaterBaseController(), tag: '$_scope/base');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_selectionReady) return;
    _selectionReady = true;
    _selected =
        TvBrowseScope.maybeOf(context)?.initialTabIndex(
          _tabIds,
          fallback: 0,
        ) ??
        0;
    _visited.add(_selected!);
  }

  LaterController _controllerFor(LaterViewType type) {
    return _controllers[type] ??= Get.put(
      LaterController(type, baseController: _base),
      tag: '$_scope/${type.type}',
    );
  }

  @override
  void dispose() {
    for (final type in _controllers.keys.toList()) {
      Get.delete<LaterController>(tag: '$_scope/${type.type}', force: true);
    }
    Get.delete<LaterBaseController>(tag: '$_scope/base', force: true);
    super.dispose();
  }

  void _selectTab(int index) {
    if (index < 0 || index >= _types.length) return;
    _visited.add(index);
    _controllerFor(_types[index]);
    if (index != _selected) {
      setState(() => _selected = index);
    }
  }

  void _reselectTab(int index) {
    if (index < 0 || index >= _types.length) return;
    _visited.add(index);
    if (index != _selected) {
      setState(() => _selected = index);
    }
    final controller = _controllerFor(_types[index]);
    if (controller.isLoading) return;
    final scroll = controller.scrollController;
    if (scroll.hasClients) scroll.jumpTo(0);
    controller.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected ?? 0;
    _visited.add(selected);
    return TvBrowsePane(
      header: TvBrowseBar(
        tabs: _labels,
        tabIds: _tabIds,
        selectedIndex: selected,
        onSelected: _selectTab,
        onReselected: _reselectTab,
      ),
      child: TvBrowseStack(
        index: selected,
        children: [
          for (final (index, type) in _types.indexed)
            if (_visited.contains(index))
              _TvLaterTabView(
                key: ValueKey(type),
                controller: _controllerFor(type),
              )
            else
              const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _TvLaterTabView extends StatelessWidget {
  const _TvLaterTabView({super.key, required this.controller});

  final LaterController controller;

  void _reload() {
    if (controller.isLoading) return;
    controller.onReload();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final state = controller.loadingState.value;
      return switch (state) {
        Loading() => const _TvLoading(),
        Success(:final response) =>
          response == null || response.isEmpty
              ? _TvNotice(
                  message: '暂无稍后再看内容',
                  actionLabel: '刷新',
                  onAction: _reload,
                )
              : TvCenteredGrid(
                  controller: controller.scrollController,
                  itemCount: response.length,
                  itemBuilder: (context, index) =>
                      _TvLaterCard(item: response[index]),
                  onActivate: (index) {
                    onPushLater(response[index]);
                  },
                  onLoadMore: controller.onLoadMore,
                  hasMore: () => !controller.isEnd,
                ),
        Error(:final errMsg) => _TvNotice(
          message: errMsg ?? '稍后再看加载失败',
          actionLabel: '重试',
          onAction: _reload,
        ),
      };
    });
  }
}

class _TvLaterCard extends StatelessWidget {
  const _TvLaterCard({required this.item});

  final LaterItemModel item;

  @override
  Widget build(BuildContext context) {
    final isPgc = item.isPgc == true && item.bangumi != null;
    final title = isPgc && item.bangumi?.season?.title?.isNotEmpty == true
        ? item.bangumi!.season!.title!
        : item.title ?? '';
    final subtitle = isPgc ? item.subtitle ?? '' : item.owner?.name ?? '';
    final duration = item.duration;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TvCover(
          src: item.pic,
          overlays: [
            ?item.label,
            if (duration != null && duration > 0)
              PBadge(
                text: item.progress == -1
                    ? '已看完'
                    : item.progress != null && item.progress != 0
                    ? '${DurationUtils.formatDuration(item.progress)}/${DurationUtils.formatDuration(duration)}'
                    : DurationUtils.formatDuration(duration),
                right: 6,
                bottom: 6,
                type: PBadgeType.gray,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _TvCardText(title: title, subtitle: subtitle),
          ),
        ),
      ],
    );
  }
}
