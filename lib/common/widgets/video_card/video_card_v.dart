import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/home/rcmd/result.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/dimension_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 垂直布局
class VideoCardV extends StatelessWidget {
  final BaseRcmdVideoItemModel videoItem;
  final VoidCallback? onRemove;

  const VideoCardV({
    super.key,
    required this.videoItem,
    this.onRemove,
  });

  Future<void> onPushDetail({bool autoPlay = false}) =>
      openVideo(videoItem, autoPlay: autoPlay);

  /// 鼠标和 TV 网格共用入口。长按 OK 时 [autoPlay] 请求直接全屏播放。
  static Future<void> openVideo(
    BaseRcmdVideoItemModel videoItem, {
    bool autoPlay = false,
  }) async {
    switch (videoItem.goto) {
      case 'bangumi':
        // 推荐番剧/影视：param 是真实 epId；web 源没有 param 时只认真实 uri，
        // 解析不到就不构造假 ID。
        if (videoItem.param case final epId?) {
          PageUtils.viewPgc(epId: epId, autoFullScreen: autoPlay);
        } else if (videoItem.uri?.isNotEmpty == true) {
          PageUtils.viewPgcFromUri(videoItem.uri!, autoFullScreen: autoPlay);
        }
        break;
      case 'av':
        var bvid = videoItem.bvid ?? IdUtils.av2bv(videoItem.aid!);
        var cid = videoItem.cid;
        bool isVertical = false;
        Dimension? dimension;
        if (videoItem is RcmdVideoItemAppModel) {
          if (videoItem.uri case final uri?) {
            isVertical = uri.isVerticalFromUri;
          }
        }
        if (cid == null) {
          if (await SearchHttp.ab2cWithDimension(aid: videoItem.aid, bvid: bvid)
              case final res?) {
            cid = res.cid;
            dimension = res.dimension;
          }
        }
        if (cid != null) {
          PageUtils.toVideoPage(
            aid: videoItem.aid,
            bvid: bvid,
            cid: cid,
            cover: videoItem.cover,
            title: videoItem.title,
            isVertical: isVertical,
            dimension: dimension,
            extraArguments: autoPlay ? const {'autoFullScreen': true} : null,
          );
        }
        break;
      // 动态
      case 'picture':
        try {
          PiliScheme.routePushFromUrl(videoItem.uri!);
        } catch (err) {
          SmartDialog.showToast(err.toString());
        }
        break;
      default:
        if (videoItem.uri?.isNotEmpty == true) {
          PiliScheme.routePushFromUrl(videoItem.uri!);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 电视端专用排版与焦点策略：大屏放大封面/字号，并隐藏遮挡遥控器焦点的小按钮
    const bool isTv = PlatformUtils.isTv;
    // 仅非 TV 保留旧的封面长按/右键菜单；TV 下长按 OK 由 TvPressWrapper 直接播放。
    void onLongPress() => imageSaveDialog(
      title: videoItem.title,
      cover: videoItem.cover,
      bvid: videoItem.bvid,
    );
    final Widget card = Stack(
      clipBehavior: Clip.none,
      children: [
        Card(
          // 档案终端视觉：直角平面 + 细线，无阴影、无大圆角。
          // 代价是封面四角也是直的——这正是那套设计要的效果（避免"卡片感"）。
          elevation: 0,
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FloraTokens.radiusTiny),
            side: BorderSide(
              color: FloraTokens.line(Theme.of(context).colorScheme),
              width: FloraTokens.hairline,
            ),
          ),
          child: InkWell(
            onTap: onPushDetail,
            onLongPress: isTv ? null : onLongPress,
            onSecondaryTap: isTv || PlatformUtils.isMobile ? null : onLongPress,
            borderRadius: const .all(.circular(FloraTokens.radiusTiny)),
            child: Column(
              crossAxisAlignment: .start,
              children: [
                AspectRatio(
                  aspectRatio: isTv ? Style.aspectRatio16x9 : Style.aspectRatio,
                  child: LayoutBuilder(
                    builder: (context, boxConstraints) {
                      double maxWidth = boxConstraints.maxWidth;
                      double maxHeight = boxConstraints.maxHeight;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          NetworkImgLayer(
                            src: videoItem.cover,
                            width: maxWidth,
                            height: maxHeight,
                            borderRadius: BorderRadius.zero,
                          ),
                          if (videoItem.duration > 0)
                            PBadge(
                              bottom: 6,
                              right: 7,
                              size: .small,
                              type: .gray,
                              fontSize: 11,
                              text: DurationUtils.formatDuration(
                                videoItem.duration,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                content(context),
              ],
            ),
          ),
        ),
      ],
    );
    // 遥控器：短按 OK 进视频页，长按 OK 直接开始播放
    return TvPressWrapper(
      onShortPress: onPushDetail,
      onLongPress: () => onPushDetail(autoPlay: true),
      child: card,
    );
  }

  Widget content(BuildContext context) {
    final theme = Theme.of(context);
    // 桌面端式密度：字号与手机端一致，不做设备自适应放大（电视靠界面缩放调）
    final double ownerFontSize = theme.textTheme.labelMedium?.fontSize ?? 12;
    return Expanded(
      child: Padding(
        // 档案终端是「紧凑行」：卡片内边距 8/6，信息密度优先
        padding: const .fromLTRB(
          FloraTokens.sp2,
          FloraTokens.sp1 + 2,
          FloraTokens.sp2,
          FloraTokens.sp1 + 2,
        ),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Expanded(
              child: Text(
                videoItem.title,
                maxLines: 2,
                overflow: .ellipsis,
                style: const TextStyle(
                  fontSize: FloraTokens.fontCardTitle,
                  height: 1.35,
                ),
              ),
            ),
            videoStat(theme),
            Row(
              spacing: 2,
              children: [
                if (videoItem.goto == 'bangumi')
                  PBadge(
                    text: videoItem.pgcBadge,
                    isStack: false,
                    size: .small,
                    type: .line_primary,
                    fontSize: 9,
                  ),
                if (videoItem.rcmdReason != null)
                  PBadge(
                    text: videoItem.rcmdReason,
                    isStack: false,
                    size: .small,
                    type: .secondary,
                  ),
                if (videoItem.goto == 'picture')
                  const PBadge(
                    text: '动态',
                    isStack: false,
                    size: .small,
                    type: .line_primary,
                    fontSize: 9,
                  ),
                if (videoItem.isFollowed)
                  const PBadge(
                    text: '已关注',
                    isStack: false,
                    size: .small,
                    type: .secondary,
                  ),
                Expanded(
                  flex: 1,
                  child: Text(
                    videoItem.owner.name.toString(),
                    maxLines: 1,
                    overflow: .ellipsis,
                    semanticsLabel: 'UP：${videoItem.owner.name}',
                    style: TextStyle(
                      height: 1.5,
                      fontSize: ownerFontSize,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static final shortFormat = DateFormat('M-d');
  static final longFormat = DateFormat('yy-M-d');

  Widget videoStat(ThemeData theme) {
    return Row(
      children: [
        StatWidget(
          type: .play,
          value: videoItem.stat.view,
          // 电视端加大播放/弹幕图标，配合放大后的标题
          iconSize: 13,
        ),
        if (videoItem.goto != 'picture') ...[
          const SizedBox(width: 4),
          StatWidget(
            type: .danmaku,
            value: videoItem.stat.danmu,
            iconSize: 13,
          ),
        ],
        if (videoItem is RcmdVideoItemModel) ...[
          const Spacer(),
          Text.rich(
            maxLines: 1,
            TextSpan(
              style: TextStyle(
                fontSize: theme.textTheme.labelSmall!.fontSize,
                color: theme.colorScheme.outline.withValues(alpha: 0.8),
              ),
              text: DateFormatUtils.dateFormat(
                videoItem.pubdate,
                short: shortFormat,
                long: longFormat,
              ),
            ),
          ),
          const SizedBox(width: 2),
        ],
      ],
    );
  }
}
