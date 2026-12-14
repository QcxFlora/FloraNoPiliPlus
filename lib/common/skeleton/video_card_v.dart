import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:material_ui/material_ui.dart';

class VideoCardVSkeleton extends StatelessWidget {
  const VideoCardVSkeleton({
    super.key,
    this.skeleton = true,
    this.aspectRatio = Style.aspectRatio,
  });

  final bool skeleton;

  /// 封面比例。默认 16:10，配合既有的非 TV 网格
  /// （childAspectRatio = [Style.aspectRatio] + mainAxisExtent 90）。
  ///
  /// TV 推荐网格按「16:9 封面 + 固定文字区」分配格子高度：
  /// `mainAxisExtent = cellW*9/16 + textScale(78)`，那种网格必须显式传
  /// [Style.aspectRatio16x9]。否则 16:10 封面比 16:9 多占
  /// `cellW*(1/16 - 1/18)`，会从文字区里扣，内层固定 58 高的占位条
  /// 被压到 47.8 就会 RenderFlex bottom overflow。
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context).onInverseSurface;
    final child = Column(
      crossAxisAlignment: .start,
      children: [
        AspectRatio(
          aspectRatio: aspectRatio,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: const .vertical(top: Style.imgRadius),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const .fromLTRB(4, 5, 6, 6),
            child: Column(
              crossAxisAlignment: .start,
              mainAxisAlignment: .spaceBetween,
              children: [
                Container(width: 200, height: 13, color: color),
                Container(
                  height: 13,
                  width: 140,
                  color: color,
                  margin: const .only(top: 5),
                ),
                const Spacer(),
                Row(
                  spacing: 8,
                  children: [
                    Container(
                      height: 11,
                      color: color,
                      width: 40,
                    ),
                    Container(
                      height: 11,
                      color: color,
                      width: 40,
                    ),
                  ],
                ),
                Container(
                  height: 11,
                  width: 75,
                  color: color,
                  margin: const .only(top: 5),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    if (skeleton) return Skeleton(child: child);
    return child;
  }
}
