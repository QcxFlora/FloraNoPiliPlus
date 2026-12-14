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

class _TvRecommendationsState extends State<TvRecommendations> {
  static const _categories = [
    RankType.douga,
    RankType.music,
    RankType.game,
    RankType.knowledge,
    RankType.tech,
    RankType.cinephile,
    RankType.food,
  ];
  static final _tabIds = [
    'feed',
    for (final category in _categories) category.name,
  ];

  /// 每个选项一个 key：再次确认当前选项时直接调对应页面的真实刷新入口，
  /// 不去全局 GetX 里找 controller —— 页面销毁后 key 自然变空，不会刷到
  /// 上一个已经卸载的列表。
  final _rcmdKey = GlobalKey<RcmdPageState>();
  late final _zoneKeys = {
    for (final category in _categories) category: GlobalKey<ZonePageState>(),
  };

  int? _selected;

  int _currentIndex(TvBrowseScope? scope) =>
      _selected ??= scope?.initialTabIndex(_tabIds) ?? 0;

  /// 切到别的选项：只切换，不刷新。
  void _onTabSelected(int index) {
    if (index != _currentIndex(TvBrowseScope.maybeOf(context))) {
      setState(() => _selected = index);
      return;
    }
    // 未绑定 [TvBrowseBar.onReselected] 时的老路径：当前项重按会走 onSelected，
    // 这里兜住，别让它变成"点了同一项却没反应"。
    _refreshCurrent(index);
  }

  /// 当前选项被再次确认（遥控器 OK / 鼠标点击）：刷新它对应的真实列表。
  ///
  /// 方向键只移动焦点、不确认，所以游走不会触发刷新。
  void _onTabReselected(int index) => _refreshCurrent(index);

  void _refreshCurrent(int index) {
    if (index == 0) {
      _rcmdKey.currentState?.refreshFromTvTab();
      return;
    }
    if (index <= _categories.length) {
      _zoneKeys[_categories[index - 1]]?.currentState?.refreshFromTvTab();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = TvBrowseScope.maybeOf(context);
    final selected = _currentIndex(scope);
    return TvBrowsePane(
      header: TvBrowseBar(
        tabs: ['推荐', for (final category in _categories) '${category.label}榜'],
        tabIds: _tabIds,
        selectedIndex: selected,
        onSelected: _onTabSelected,
        onReselected: _onTabReselected,
      ),
      child: TvBrowseStack(
        index: selected,
        children: [
          RcmdPage(key: _rcmdKey),
          for (final category in _categories)
            ZonePage(
              key: _zoneKeys[category],
              rid: category.rid,
              controllerNamespace: 'tv-recommendations',
            ),
        ],
      ),
    );
  }
}
