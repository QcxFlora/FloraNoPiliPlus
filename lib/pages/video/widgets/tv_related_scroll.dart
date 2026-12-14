import 'package:flutter/widgets.dart';

/// 「选集 + 相关推荐」那条滚动视图的触底判定与帧后调度。
///
/// 抽出来是为了让生产页面和测试共用同一段逻辑：
/// - 只认外层纵向滚动（`depth == 0`），横条等嵌套列表不触发；
/// - 只认用户滚动/停稳事件，布局阶段的 `ScrollMetricsNotification` 不触发；
/// - 距底部 [threshold] 像素内才算触底；
/// - 取数放到帧后，避免在 sliver 布局里同步改 Obx 状态；
/// - 同一帧内多次通知只调度一次。
class TvRelatedScrollTrigger {
  TvRelatedScrollTrigger({
    required this.onLoadMore,
    this.threshold = 280,
  });

  final VoidCallback onLoadMore;
  final double threshold;

  bool _scheduled = false;

  bool handle(ScrollNotification notification) {
    if (!shouldLoadMore(notification, threshold: threshold)) return false;
    if (_scheduled) return false;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      onLoadMore();
    });
    return false;
  }

  static bool shouldLoadMore(
    ScrollNotification notification, {
    double threshold = 280,
  }) {
    if (notification.depth != 0) return false;
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification is! ScrollUpdateNotification &&
        notification is! ScrollEndNotification) {
      return false;
    }
    if (!notification.metrics.hasContentDimensions) return false;
    return notification.metrics.extentAfter <= threshold;
  }
}
