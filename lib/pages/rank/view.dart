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
  final RankController _rankController = Get.put(RankController());
  static final _tabLabels = RankType.values
      .map((type) => type.label)
      .toList(growable: false);

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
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
    if (TvBrowseScope.maybeOf(context) != null) {
      return Column(
        children: [
          ListenableBuilder(
            listenable: tabController,
            builder: (context, _) => TvBrowseBar(
              tabs: _tabLabels,
              selectedIndex: tabController.index,
              onSelected: _selectTvTab,
            ),
          ),
          content,
        ],
      );
    }
    return Row(children: [_buildTab(), content]);
  }

  void _selectTvTab(int index) {
    final tabController = _rankController.tabController;
    if (index == tabController.index) {
      if (!tabController.indexIsChanging) _rankController.animateToTop();
    } else {
      _rankController.tabIndex.value = index;
      tabController.animateTo(index);
    }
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
