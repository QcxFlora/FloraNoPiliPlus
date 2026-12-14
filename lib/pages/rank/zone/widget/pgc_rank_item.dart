import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/models/common/stat_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/pgc_rank_item_model.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class PgcRankItem extends StatelessWidget {
  const PgcRankItem({super.key, required this.item});

  final PgcRankItemModel item;

  void onLongPress() => showPgcCover(title: item.title, cover: item.cover);

  /// 榜单 url 是真实的 /bangumi/play/ss… 链接：优先按真实路径解析进
  /// PageUtils.viewPgc；解析不到才退回原 URL 路由，绝不拼装假 season ID。
  void open({bool autoFullScreen = false}) {
    final url = item.url;
    if (url == null || url.isEmpty) {
      return;
    }
    if (PageUtils.viewPgcFromUri(url, autoFullScreen: autoFullScreen)) {
      return;
    }
    PiliScheme.routePushFromUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    const bool isTv = PlatformUtils.isTv;
    return TvPressWrapper(
      onShortPress: open,
      onLongPress: () => open(autoFullScreen: true),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: open,
          // TV 下移除旧封面长按/右键菜单，保留非 TV 行为。
          onLongPress: isTv ? null : onLongPress,
          onSecondaryTap: isTv || PlatformUtils.isMobile ? null : onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Style.safeSpace,
              vertical: 5,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: Style.aspectRatio3x4,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return NetworkImgLayer(
                        width: constraints.maxWidth,
                        height: constraints.maxHeight,
                        src: item.cover,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(6),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(item.title!),
                      ),
                      if (item.newEp?.indexShow?.isNotEmpty == true) ...[
                        Text(
                          item.newEp!.indexShow!,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1,
                            color: Theme.of(context).colorScheme.outline,
                            overflow: TextOverflow.clip,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Row(
                        children: [
                          StatWidget(
                            type: StatType.play,
                            value: item.stat!.view,
                          ),
                          const SizedBox(width: 8),
                          StatWidget(
                            type: StatType.follow,
                            value: item.stat!.follow,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
