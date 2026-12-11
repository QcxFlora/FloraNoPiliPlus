/// 电视端 UI 的手机测试开关。
///
/// 编译时用 `--dart-define=flora.remoteTest=true` 打开，产物装到手机上即可：
/// 界面仍是电视布局，但触控被屏蔽，只能通过屏幕上的虚拟遥控器操作，
/// 用来在没有电视机的情况下验证焦点体系和按键映射。
abstract final class TvTestMode {
  static const bool enabled = bool.fromEnvironment(
    'flora.remoteTest',
    defaultValue: false,
  );
}
