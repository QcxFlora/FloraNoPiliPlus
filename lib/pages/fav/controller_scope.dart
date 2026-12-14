import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 每个收藏页独立持有列表，标签切换时复用，离开时统一释放。
class FavControllers {
  static int _nextId = 0;
  final String _prefix = 'fav-page-${_nextId++}';
  final List<VoidCallback> _dispose = [];

  /// 组合页（笔记 / 追番追剧）当前选中的内层筛选，由组合页和它自己的
  /// TabController 同步。null 表示对应组合页尚未挂载，外层重按时不刷新，
  /// 避免刷到没有在看的那个内层列表。
  bool? noteIsPublish;
  final Map<int, int> pgcFollowStatus = {};

  String _tag(String list) => '$_prefix/$list';

  T put<T extends GetxController>(T Function() create, {String list = ''}) {
    final tag = _tag(list);
    if (Get.isRegistered<T>(tag: tag)) return Get.find<T>(tag: tag);
    // 嵌入收藏和独立路由都由对应的 widget 管理生命周期。
    final controller = Get.put<T>(create(), tag: tag, permanent: true);
    _dispose.add(() => Get.delete<T>(tag: tag, force: true));
    return controller;
  }

  T? find<T extends GetxController>({String list = ''}) {
    final tag = _tag(list);
    return Get.isRegistered<T>(tag: tag) ? Get.find<T>(tag: tag) : null;
  }

  void dispose() {
    for (final dispose in _dispose.reversed) {
      dispose();
    }
    _dispose.clear();
  }
}

class FavControllerScope extends InheritedWidget {
  const FavControllerScope({
    super.key,
    required this.controllers,
    required super.child,
  });

  final FavControllers controllers;

  static FavControllers of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FavControllerScope>()!.controllers;

  @override
  bool updateShouldNotify(FavControllerScope oldWidget) =>
      controllers != oldWidget.controllers;
}
