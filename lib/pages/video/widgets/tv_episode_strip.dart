import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart';
import 'package:material_ui/material_ui.dart';

/// 选集横条里的一项。
class TvEpisodeEntry {
  const TvEpisodeEntry({
    required this.label,
    required this.onSelected,
    this.selected = false,
  });

  /// 短标签：分P 用 `P1`，番剧用 `第1话` 这类短标题，避免横条被长标题撑开。
  final String label;
  final bool selected;
  final VoidCallback onSelected;
}

/// 电视端「可直接选择」的选集横条。
///
/// 只做一件事：把当前视频可用的分P/分集铺成一条横向、可聚焦、可确认的
/// 按钮带，焦点在带内左右移动，OK 直接切集。竖向滚动仍归页面唯一的
/// 那个滚动视图，横条自己不占纵向多行。
///
/// 复刻 `TvVideoAction` 的按钮外观（直角、1px 线、40 高），字族/字重
/// 继续从主题 `labelLarge` 继承，不写死 const TextStyle。
class TvEpisodeStrip extends StatefulWidget {
  const TvEpisodeStrip({
    super.key,
    required this.entries,
    this.initialIndex = 0,
  });

  final List<TvEpisodeEntry> entries;

  /// 首次出现时把当前集滚进可视区（不抢焦点）。
  final int initialIndex;

  @override
  State<TvEpisodeStrip> createState() => _TvEpisodeStripState();
}

class _TvEpisodeStripState extends State<TvEpisodeStrip> {
  static const double _itemWidth = 104;
  static const double _itemExtent = _itemWidth + FloraTokens.sp2;

  late final ScrollController _scrollController = ScrollController(
    initialScrollOffset: math.max(
      0,
      widget.initialIndex * _itemExtent - _itemWidth,
    ),
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.entries.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: FloraTokens.buttonHeight,
      child: ListView.builder(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        itemExtent: _itemExtent,
        padding: EdgeInsets.zero,
        itemCount: widget.entries.length,
        itemBuilder: (context, index) {
          final entry = widget.entries[index];
          return Padding(
            padding: const EdgeInsets.only(right: FloraTokens.sp2),
            child: SizedBox(
              width: _itemWidth,
              child: TvVideoAction(
                key: ValueKey('tv-episode-$index'),
                label: entry.label,
                selected: entry.selected,
                onPressed: entry.onSelected,
              ),
            ),
          );
        },
      ),
    );
  }
}
