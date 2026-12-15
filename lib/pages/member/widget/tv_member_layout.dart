import 'dart:async';

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/common/widgets/tv/tv_account_avatar.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/member/contribute_type.dart';
import 'package:PiliPlus/models/common/member/tab_type.dart';
import 'package:PiliPlus/models_new/space/space/card.dart';
import 'package:PiliPlus/models_new/space/space/tab2.dart';
import 'package:PiliPlus/pages/follow/view.dart';
import 'package:PiliPlus/pages/member/controller.dart';
import 'package:PiliPlus/pages/member_article/view.dart';
import 'package:PiliPlus/pages/member_audio/view.dart';
import 'package:PiliPlus/pages/member_cheese/view.dart';
import 'package:PiliPlus/pages/member_comic/view.dart';
import 'package:PiliPlus/pages/member_dynamics/view.dart';
import 'package:PiliPlus/pages/member_favorite/view.dart';
import 'package:PiliPlus/pages/member_home/view.dart';
import 'package:PiliPlus/pages/member_opus/controller.dart';
import 'package:PiliPlus/pages/member_opus/view.dart';
import 'package:PiliPlus/pages/member_pgc/view.dart';
import 'package:PiliPlus/pages/member_season_series/view.dart';
import 'package:PiliPlus/pages/member_shop/view.dart';
import 'package:PiliPlus/pages/member_video/view.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class TvMemberLayout extends StatefulWidget {
  const TvMemberLayout({
    super.key,
    required this.controller,
    required this.heroTag,
  });

  final MemberController controller;
  final String heroTag;

  @override
  State<TvMemberLayout> createState() => _TvMemberLayoutState();
}

class _TvMemberLayoutState extends State<TvMemberLayout> {
  final _flow = TvBrowseFlow(collapseMenus: true);

  @override
  void initState() {
    super.initState();
    _flow.moveTo(.rail);
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _flow,
    builder: (context, child) => PopScope(
      canPop: _flow.level == .rail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _flow.back();
      },
      child: child!,
    ),
    child: Material(
      color: ColorScheme.of(context).surface,
      child: SafeArea(
        child: Obx(() {
          final controller = widget.controller;
          return switch (controller.loadingState.value) {
            Loading() => m3eLoading,
            Error(:final errMsg) => scrollErrorWidget(
              errMsg: errMsg,
              onReload: controller.onReload,
            ),
            Success(:final response) => _TvMemberSpace(
              flow: _flow,
              controller: controller,
              heroTag: widget.heroTag,
              card: response?.card,
            ),
          };
        }),
      ),
    ),
  );
}

class _TvMemberSpace extends StatefulWidget {
  const _TvMemberSpace({
    required this.flow,
    required this.controller,
    required this.heroTag,
    required this.card,
  });

  final TvBrowseFlow flow;
  final MemberController controller;
  final String heroTag;
  final SpaceCard? card;

  @override
  State<_TvMemberSpace> createState() => _TvMemberSpaceState();
}

class _TvMemberSpaceState extends State<_TvMemberSpace> {
  static const _followId = 'tv-member-follow';
  static const _followingId = 'tv-member-following';
  static const _reloadId = 'tv-member-reload';
  final _selectionBySection = <String, String>{};
  final _scrollKeys =
      <(String, String), GlobalKey<ExtendedNestedScrollViewState>>{};
  TabController? _tabs;
  String? _previewSection;

  MemberController get _controller => widget.controller;
  List<SpaceTab2> get _sections => _controller.tab2 ?? const [];

  @override
  void initState() {
    super.initState();
    _listenToTabs();
  }

  @override
  void didUpdateWidget(_TvMemberSpace oldWidget) {
    super.didUpdateWidget(oldWidget);
    _listenToTabs();
  }

  void _listenToTabs() {
    if (identical(_tabs, _controller.tabController)) return;
    _tabs?.removeListener(_onHomeSectionChanged);
    _tabs = _controller.tabController;
    _tabs?.addListener(_onHomeSectionChanged);
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onHomeSectionChanged);
    _controller.tvContentScrollKey = null;
    super.dispose();
  }

  // MemberHome's «查看更多» links use the existing space TabController.
  void _onHomeSectionChanged() {
    if (widget.flow.level != .content) return;
    final index = _tabs!.index;
    if (index >= _sections.length) return;
    final section = _sections[index];
    if (section.param == _previewSection) return;
    setState(() {
      _previewSection = section.param;
      if (section.param == 'contribute') {
        final items = section.items ?? const [];
        final index = _controller.contributeInitialIndex.value;
        if (index >= 0 && index < items.length) {
          for (final choice in _choices(section)) {
            if (!identical(choice.item, items[index])) continue;
            _selectionBySection[section.param!] = choice.id;
            break;
          }
        }
      }
    });
    widget.flow.moveTo(.content, returnTo: .header);
  }

  void _preview(Object id) {
    if (id == _previewSection || !_sections.any((tab) => tab.param == id)) {
      return;
    }
    setState(() => _previewSection = id as String);
  }

  void _open(Object id) {
    switch (id) {
      case _followId:
        unawaited(_controller.onTvFollow());
      case _followingId:
        FollowPage.toFollowPage(
          mid: _controller.mid,
          name: _controller.username,
        );
      case _reloadId:
        widget.flow.moveTo(.rail);
        unawaited(_controller.onReload());
      default:
        final index = _sections.indexWhere((section) => section.param == id);
        if (index < 0) return;
        _preview(id);
        _tabs?.index = index;
        widget.flow.moveTo(.header);
    }
  }

  GlobalKey<ExtendedNestedScrollViewState> _scrollKey(
    String section,
    String page,
  ) => _scrollKeys.putIfAbsent((section, page), GlobalKey.new);

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    final index = sections.indexWhere((tab) => tab.param == _previewSection);
    final selectedIndex = index < 0 ? (_tabs?.index ?? 0) : index;
    final selected = sections.elementAtOrNull(selectedIndex);
    final username = _controller.username;
    return Row(
      crossAxisAlignment: .stretch,
      children: [
        Obx(() {
          final relation = _controller.relation.value;
          final isFollow = _controller.isFollow;
          return TvBrowseRail(
            flow: widget.flow,
            selectedId: selected?.param ?? _reloadId,
            onPreview: _preview,
            onSelected: _open,
            destinations: [
              for (final section in sections)
                TvRailDestination(
                  id: section.param!,
                  label: _title(section),
                  icon: Icon(_icon(section.param!)),
                ),
              if (sections.isEmpty)
                const TvRailDestination(
                  id: _reloadId,
                  label: '重试',
                  icon: Icon(Icons.refresh),
                ),
            ],
            accountDestinations: [
              if (_controller.mid == _controller.account.mid)
                const TvRailDestination(
                  id: _followingId,
                  label: '关注的 UP',
                  icon: Icon(Icons.people_outline),
                )
              else if (relation != -1)
                TvRailDestination(
                  id: _followId,
                  label: switch (relation) {
                    128 => '移除黑名单',
                    _ when isFollow => '取消关注',
                    _ => '关注 UP',
                  },
                  icon: Icon(
                    isFollow
                        ? Icons.person_remove_alt_1
                        : Icons.person_add_alt_1,
                  ),
                ),
            ],
          );
        }),
        Expanded(
          child: Column(
            crossAxisAlignment: .stretch,
            children: [
              _TvMemberProfile(
                card: widget.card,
                name: username?.isNotEmpty == true
                    ? username!
                    : 'UID ${_controller.mid}',
              ),
              Expanded(
                child: selected == null
                    ? const ExcludeFocus(child: scrollableError)
                    : TvBrowseStack(
                        index: selectedIndex,
                        children: [
                          for (final (index, section) in sections.indexed)
                            _pane(section, active: selectedIndex == index),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pane(SpaceTab2 section, {required bool active}) {
    final id = section.param!;
    final choices = _choices(section);
    final index = choices.indexWhere(
      (choice) => choice.id == _selectionBySection[id],
    );
    final selectedIndex = index < 0 ? 0 : index;
    final selected = choices[selectedIndex];
    final pages = {for (final choice in choices) choice.pageId: choice};
    if (active) {
      _controller.tvContentScrollKey = _scrollKey(id, selected.pageId);
    }
    return TvBrowseScope(
      key: ValueKey(id),
      active: active,
      flow: widget.flow,
      child: TvBrowsePane(
        header: TvBrowseBar(
          title: _title(section),
          tabs: choices.map((choice) => choice.label).toList(),
          selectedIndex: selectedIndex,
          onSelected: (index) {
            final next = choices[index];
            if (next.id != _selectionBySection[id]) {
              setState(() => _selectionBySection[id] = next.id);
            }
          },
        ),
        child: TvBrowseStack(
          index: pages.keys.toList().indexOf(selected.pageId),
          children: [
            for (final entry in pages.entries)
              ExtendedNestedScrollView(
                key: _scrollKey(id, entry.key),
                scrollBehavior: const NoOverscrollIndicator(),
                headerSliverBuilder: (_, _) => const [],
                body: _page(
                  id,
                  entry.value.item,
                  filter: entry.key == selected.pageId
                      ? selected.filter ?? _allOpus
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _page(String section, SpaceTab2Item? item, {SpaceTabFilter? filter}) {
    final mid = _controller.mid;
    final heroTag = widget.heroTag;
    return switch (section) {
      'home' => MemberHome(heroTag: heroTag),
      'dynamic' => MemberDynamicsPage(mid: mid),
      'favorite' => MemberFavorite(heroTag: heroTag, mid: mid),
      'bangumi' => MemberBangumi(heroTag: heroTag, mid: mid),
      'cheese' => MemberCheese(heroTag: heroTag, mid: mid),
      'shop' => MemberShop(heroTag: heroTag, mid: mid),
      'contribute' => switch (item?.param) {
        'video' ||
        'charging_video' ||
        'season_video' ||
        'series' => MemberVideo(
          type: switch (item!.param!) {
            'charging_video' => ContributeType.charging,
            'season_video' => ContributeType.season,
            'series' => ContributeType.series,
            _ => ContributeType.video,
          },
          heroTag: heroTag,
          mid: mid,
          seasonId: item.seasonId,
          seriesId: item.seriesId,
          title: item.title,
        ),
        'article' => MemberArticle(heroTag: heroTag, mid: mid),
        'opus' => _TvMemberOpus(heroTag: heroTag, mid: mid, filter: filter),
        'audio' => MemberAudio(heroTag: heroTag, mid: mid),
        'comic' => MemberComic(heroTag: heroTag, mid: mid),
        'ugcSeason' => SeasonSeriesPage(heroTag: heroTag, mid: mid),
        _ => scrollableError,
      },
      _ => scrollableError,
    };
  }

  List<_MemberChoice> _choices(SpaceTab2 section) {
    if (section.param != 'contribute') {
      return [_MemberChoice(pageId: 'all', label: _title(section))];
    }
    final items = <SpaceTab2Item>[...?section.items];
    if (_controller.hasSeasonOrSeries == true &&
        !items.any((item) => item.param == 'ugcSeason')) {
      items.add(const SpaceTab2Item(param: 'ugcSeason', title: '全部合集/列表'));
    }
    final choices = <_MemberChoice>[
      for (final item in items)
        if (item.param == 'opus' && item.filter?.isNotEmpty == true)
          for (final filter in {
            if (!item.filter!.any((filter) => filter.meta == 'all')) _allOpus,
            ...item.filter!,
          })
            _MemberChoice(
              pageId: _contributionId(item),
              label: filter.text ?? filter.tabName ?? item.title ?? '图文',
              item: item,
              filter: filter,
            )
        else
          _MemberChoice(
            pageId: _contributionId(item),
            label:
                item.title ??
                switch (item.param) {
                  'video' => '视频',
                  'opus' => '图文',
                  _ => '全部',
                },
            item: item,
          ),
    ];
    return choices.isEmpty
        ? const [_MemberChoice(pageId: 'all', label: '全部')]
        : choices;
  }

  String _contributionId(SpaceTab2Item item) =>
      '${item.param}:${item.seasonId}:${item.seriesId}';

  String _title(SpaceTab2 section) =>
      section.title ?? MemberTabType.values.byName(section.param!).title;

  IconData _icon(String id) => switch (id) {
    'home' => Icons.home_outlined,
    'dynamic' => Icons.dynamic_feed_outlined,
    'contribute' => Icons.video_library_outlined,
    'favorite' => Icons.bookmark_border,
    'bangumi' => Icons.animation,
    'cheese' => Icons.school_outlined,
    'shop' => Icons.storefront_outlined,
    _ => Icons.folder_outlined,
  };
}

class _MemberChoice {
  const _MemberChoice({
    required this.pageId,
    required this.label,
    this.item,
    this.filter,
  });

  final String pageId;
  final String label;
  final SpaceTab2Item? item;
  final SpaceTabFilter? filter;

  String get id => filter == null ? pageId : '$pageId:${filter!.meta}';
}

class _TvMemberProfile extends StatelessWidget {
  const _TvMemberProfile({required this.card, required this.name});

  final SpaceCard? card;
  final String name;

  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context);
    final sign = card?.sign?.trim();
    return ExcludeFocus(
      child: DecoratedBox(
        key: const ValueKey('tv-member-profile'),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: FloraTokens.line(color))),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: FloraTokens.sp4,
            vertical: FloraTokens.sp3,
          ),
          child: Row(
            spacing: FloraTokens.sp3,
            children: [
              TvAccountAvatar(face: card?.face ?? ''),
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: FloraTokens.sp1,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: FloraTokens.fontSection,
                        fontWeight: FontWeight.w600,
                        color: color.onSurface,
                      ),
                    ),
                    if (sign != null && sign.isNotEmpty)
                      Text(
                        sign,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: FloraTokens.fontContent,
                          color: FloraTokens.muted(color),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _allOpus = SpaceTabFilter(text: '全部图文', tabName: '图文');

/// Reuses the real feed while moving its filter selector into the TV menu.
class _TvMemberOpus extends StatefulWidget {
  const _TvMemberOpus({required this.heroTag, required this.mid, this.filter});

  final String heroTag;
  final int mid;
  final SpaceTabFilter? filter;

  @override
  State<_TvMemberOpus> createState() => _TvMemberOpusState();
}

class _TvMemberOpusState extends State<_TvMemberOpus> {
  late final MemberOpusController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put<MemberOpusController>(
      _TvMemberOpusController(
        heroTag: widget.heroTag,
        mid: widget.mid,
        initialFilter: widget.filter ?? _allOpus,
      ),
      tag: widget.heroTag,
    );
  }

  @override
  void didUpdateWidget(_TvMemberOpus oldWidget) {
    super.didUpdateWidget(oldWidget);
    final filter = widget.filter;
    // Keep the last result mounted when another contribution is previewed.
    if (filter == null || oldWidget.filter == filter) return;
    if (_controller case final _TvMemberOpusController controller) {
      controller.selectFilter(filter);
    }
  }

  @override
  Widget build(BuildContext context) =>
      MemberOpus(heroTag: widget.heroTag, mid: widget.mid);
}

class _TvMemberOpusController extends MemberOpusController {
  _TvMemberOpusController({
    required super.heroTag,
    required super.mid,
    required SpaceTabFilter initialFilter,
  }) {
    type.value = initialFilter;
  }

  SpaceTabFilter? _pendingFilter;

  @override
  void onInit() {
    super.onInit();
    filter = null;
  }

  void selectFilter(SpaceTabFilter filter) {
    if (filter == (_pendingFilter ?? type.value)) return;
    _pendingFilter = filter;
    if (!isLoading) unawaited(_applyPendingFilter());
  }

  Future<void> _applyPendingFilter() async {
    final pending = _pendingFilter;
    _pendingFilter = null;
    if (isClosed || pending == null || pending == type.value) return;
    type.value = pending;
    await onReload();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    await super.queryData(isRefresh);
    if (!isLoading && _pendingFilter != null) await _applyPendingFilter();
  }
}
