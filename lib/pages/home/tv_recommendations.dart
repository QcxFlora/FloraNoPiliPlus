import 'package:PiliPlus/common/widgets/tv/tv_browse_chrome.dart';
import 'package:PiliPlus/models/common/rank_type.dart';
import 'package:PiliPlus/pages/rank/zone/view.dart';
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:material_ui/material_ui.dart';

class TvRecommendations extends StatefulWidget {
  const TvRecommendations({super.key});

  @override
  State<TvRecommendations> createState() => _TvRecommendationsState();
}

class _TvRecommendationsState extends State<TvRecommendations>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  static const _categories = [
    RankType.douga,
    RankType.music,
    RankType.game,
    RankType.knowledge,
    RankType.tech,
    RankType.cinephile,
    RankType.food,
  ];
  late final _tabs = TabController(length: _categories.length + 1, vsync: this);

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        ListenableBuilder(
          listenable: _tabs,
          builder: (context, _) => TvBrowseBar(
            tabs: [
              '推荐',
              for (final category in _categories) '${category.label}榜',
            ],
            selectedIndex: _tabs.index,
            onSelected: (index) => _tabs.animateTo(index),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final (index, child) in <Widget>[
                const RcmdPage(),
                for (final category in _categories)
                  ZonePage(
                    rid: category.rid,
                    controllerNamespace: 'tv-recommendations',
                  ),
              ].indexed)
                ListenableBuilder(
                  listenable: _tabs,
                  child: child,
                  builder: (context, child) => ExcludeFocus(
                    excluding: _tabs.index != index,
                    child: child!,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
