import 'package:PiliPlus/common/widgets/flutter/vertical_tabs.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/models/common/rank_type.dart';
import 'package:PiliPlus/pages/rank/controller.dart';
import 'package:PiliPlus/pages/rank/zone/view.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RankPage extends StatefulWidget {
  const RankPage({super.key});

  @override
  State<RankPage> createState() => _RankPageState();
}

class _RankPageState extends State<RankPage>
    with AutomaticKeepAliveClientMixin {
  late final RankController _rankController;
  int? _tvSelected;
  static final _tabIds = RankType.values.map((type) => type.name).toList();
  static final _tabLabels = RankType.values
      .map((type) => type.label)
      .toList(growable: false);

  /// 每个榜单一个 key：再次确认当前选项时直接调用该页真实的刷新入口，
  /// 不去全局 GetX 里找 controller —— 页面销毁后 key 自然变空，不会刷到
  /// 已经卸载的列表。
  final _zoneKeys = [
    for (final _ in RankType.values) GlobalKey<ZonePageState>(),
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scope = TvBrowseScope.maybeOf(context);
    if (scope != null) {
      final selected = _tvSelected ??= scope.initialTabIndex(_tabIds);
      return TvBrowsePane(
        header: TvBrowseBar(
          tabs: _tabLabels,
          tabIds: _tabIds,
          selectedIndex: selected,
          onSelected: (index) {
            if (index != selected) setState(() => _tvSelected = index);
          },
          onReselected: (index) =>
              _zoneKeys[index].currentState?.refreshFromTvTab(),
        ),
        child: TvBrowseStack(
          index: selected,
          children: [
            for (final (index, item) in RankType.values.indexed)
              ZonePage(
                key: _zoneKeys[index],
                rid: item.rid,
                seasonType: item.seasonType,
                controllerNamespace: 'tv-rank',
              ),
          ],
        ),
      );
    }
    return _buildStandalone();
  }

  bool _hasRankController = false;

  Widget _buildStandalone() {
    if (!_hasRankController) {
      _rankController = Get.put(RankController());
      _hasRankController = true;
    }
    final tabController = _rankController.tabController;
    final content = Expanded(
      child: TabBarView(
        physics: const NeverScrollableScrollPhysics(),
        controller: tabController,
        children: RankType.values
            .map((item) => ZonePage(rid: item.rid, seasonType: item.seasonType))
            .toList(),
      ),
    );
    return Row(children: [_buildTab(), content]);
  }

  Widget _buildTab() {
    return VerticalTabBar(
      dividerWidth: 0,
      isScrollable: true,
      indicatorWeight: 3,
      indicatorSize: .tab,
      controller: _rankController.tabController,
      padding: .only(bottom: MediaQuery.paddingOf(context).bottom + 105),
      tabs: RankType.values.map((e) => VerticalTab(text: e.label)).toList(),
      onTap: (index) {
        if (!_rankController.tabController.indexIsChanging) {
          _rankController.animateToTop();
        } else {
          _rankController
            ..tabIndex.value = index
            ..tabController.animateTo(index);
        }
      },
    );
  }
}
