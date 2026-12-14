import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 水平布局
class VideoCardH extends StatelessWidget {
  const VideoCardH({
    super.key,
    required this.videoItem,
    this.onTap,
    this.onViewLater,
    this.onRemove,
  });
  final HorizontalVideoModel videoItem;
  final VoidCallback? onTap;
  final ValueChanged<int>? onViewLater;
  final VoidCallback? onRemove;

  void onLongPress() => imageSaveDialog(
    bvid: videoItem.bvid,
    title: videoItem.title,
    cover: videoItem.cover,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 电视端：封面按 16:9 展示，并隐藏遮挡遥控器焦点遍历的悬浮小按钮
    const bool isTv = PlatformUtils.isTv;
    final Widget card = Material(
      type: .transparency,
      child: Stack(
        clipBehavior: .none,
        children: [
          InkWell(
            // 仅非 TV 保留旧的封面长按/右键菜单；TV 下长按 OK 由 TvPressWrapper 直接播放。
            onLongPress: isTv ? null : onLongPress,
            onSecondaryTap: isTv || PlatformUtils.isMobile ? null : onLongPress,
            onTap: onTap ?? () => pushVideoH(videoItem),
            child: Container(
              // 横卡在档案终端视觉里是「一行记录」：靠一条底部细线分隔，
              // 不用边框、不用阴影，避免堆成一摞卡片。
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: FloraTokens.line(theme.colorScheme),
                    width: FloraTokens.hairline,
                  ),
                ),
              ),
              padding: const .symmetric(
                horizontal: Style.safeSpace,
                vertical: FloraTokens.sp2,
              ),
              child: Row(
                crossAxisAlignment: .start,
                children: [
                  AspectRatio(
                    // 电视端封面用 16:9（B 站封面源比例），大屏下不拉伸不裁切
                    aspectRatio: isTv
                        ? Style.aspectRatio16x9
                        : Style.aspectRatio,
                    child: LayoutBuilder(
                      builder: (context, boxConstraints) {
                        final double maxWidth = boxConstraints.maxWidth;
                        final double maxHeight = boxConstraints.maxHeight;

                        final progress = videoItem.progress;

                        return Stack(
                          clipBehavior: .none,
                          children: [
                            NetworkImgLayer(
                              src: videoItem.cover,
                              width: maxWidth,
                              height: maxHeight,
                            ),
                            if (videoItem.badge case final badge?)
                              PBadge(
                                text: badge,
                                top: 6.0,
                                right: 6.0,
                                type: switch (badge) {
                                  '充电专属' => .error,
                                  _ => .primary,
                                },
                              ),
                            if (progress != null && progress != 0) ...[
                              PBadge(
                                text: progress == -1
                                    ? '已看完'
                                    : '${DurationUtils.formatDuration(progress)}/${DurationUtils.formatDuration(videoItem.duration)}',
                                right: 6,
                                bottom: 8,
                                type: .gray,
                              ),
                              Positioned(
                                left: 0,
                                bottom: 0,
                                right: 0,
                                child: VideoProgressIndicator(
                                  color: theme.colorScheme.primary,
                                  backgroundColor:
                                      theme.colorScheme.secondaryContainer,
                                  progress: progress == -1
                                      ? 1
                                      : progress / videoItem.duration,
                                ),
                              ),
                            ] else if (videoItem.duration > 0)
                              PBadge(
                                text: DurationUtils.formatDuration(
                                  videoItem.duration,
                                ),
                                right: 6.0,
                                bottom: 6.0,
                                type: .gray,
                                fontSize: 11,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  content(theme),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    // 遥控器：短按 OK 进视频页，长按 OK 直接开始播放
    return TvPressWrapper(
      onShortPress: onTap ?? () => pushVideoH(videoItem),
      onLongPress: () => pushVideoH(videoItem, autoPlay: true),
      child: card,
    );
  }

  Widget content(ThemeData theme) {
    String pubdate = DateFormatUtils.dateFormat(videoItem.pubdate!);
    if (pubdate != '') pubdate += '  ';
    final double titleFontSize = theme.textTheme.bodyMedium?.fontSize ?? 14;
    final double titleHeight = 1.42;
    return Expanded(
      child: Column(
        crossAxisAlignment: .start,
        children: [
          if (videoItem.titleList?.isNotEmpty == true)
            Expanded(
              child: Text.rich(
                overflow: .ellipsis,
                maxLines: 2,
                TextSpan(
                  children: videoItem.titleList!
                      .map(
                        (e) => TextSpan(
                          text: e.text,
                          style: TextStyle(
                            fontSize: titleFontSize,
                            height: titleHeight,
                            letterSpacing: 0.3,
                            color: e.isEm
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            )
          else
            Expanded(
              child: Text(
                videoItem.title,
                textAlign: .start,
                style: TextStyle(
                  fontSize: titleFontSize,
                  height: titleHeight,
                  letterSpacing: 0.3,
                ),
                maxLines: 2,
                overflow: .ellipsis,
              ),
            ),
          Text(
            "$pubdate${videoItem.owner.name}",
            maxLines: 1,
            style: TextStyle(
              // 电视端 UP 主/发布时间字号加大，行距略放松
              fontSize: 12,
              height: 1,
              color: theme.colorScheme.outline,
              overflow: .ellipsis,
            ),
          ),
          if (videoItem.isLive != true) ...[
            const SizedBox(height: 3),
            Row(
              spacing: 8,
              children: [
                StatWidget(
                  type: .play,
                  value: videoItem.stat.view,
                  // 电视端加大播放/弹幕图标
                  iconSize: 13,
                ),
                StatWidget(
                  type: .danmaku,
                  value: videoItem.stat.danmu,
                  iconSize: 13,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// [autoPlay] 为 true 时直接进全屏播放（长按 OK）
Future<void> pushVideoH(
  HorizontalVideoModel videoItem, {
  bool autoPlay = false,
}) async {
  if (videoItem.isPugv ?? false) {
    PageUtils.viewPugv(
      seasonId: videoItem.seasonId,
      autoFullScreen: autoPlay,
    );
    return;
  }

  if (videoItem.isLive ?? false) {
    if (videoItem.roomId case final roomId?) {
      PageUtils.toLiveRoom(roomId);
    }
    return;
  }

  if (videoItem.redirectUrl?.isNotEmpty == true &&
      PageUtils.viewPgcFromUri(
        videoItem.redirectUrl!,
        autoFullScreen: autoPlay,
      )) {
    return;
  }

  int? cid = videoItem.cid;
  Dimension? dimension = videoItem.dimension;
  if (cid == null) {
    if (await SearchHttp.ab2cWithDimension(
          aid: videoItem.aid,
          bvid: videoItem.bvid,
        )
        case final res?) {
      cid = res.cid;
      dimension = res.dimension;
    }
  }
  if (cid != null) {
    PageUtils.toVideoPage(
      bvid: videoItem.bvid,
      cid: cid,
      cover: videoItem.cover,
      title: videoItem.title,
      dimension: dimension,
      extraArguments: autoPlay ? const {'autoFullScreen': true} : null,
    );
  }
}
