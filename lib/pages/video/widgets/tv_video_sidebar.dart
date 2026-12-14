import 'package:material_ui/material_ui.dart';

/// 视频详情右栏（窄屏则是同一条自然滚动）的统一单列组合。
///
/// 顺序固定：选集在上，相关推荐在下。两个部分都必须是 sliver，
/// 外层只有一个 [CustomScrollView]，不做嵌套滚动、不 shrinkWrap 全量构建。
class TvVideoSidebar extends StatelessWidget {
  const TvVideoSidebar({
    super.key,
    required this.episodes,
    this.related = const [],
  });

  /// 选集区（分P/合集当前节/番剧集的直接选择条），可以是空 sliver。
  final Widget episodes;

  /// 相关推荐区：标题 + 真实列表（含「更多推荐」续批）。
  final List<Widget> related;

  @override
  Widget build(BuildContext context) {
    return SliverMainAxisGroup(
      slivers: [
        episodes,
        ...related,
      ],
    );
  }
}
