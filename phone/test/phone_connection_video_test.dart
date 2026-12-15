import 'dart:async';

import 'package:flora_phone/main.dart';
import 'package:flora_phone/video_page.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _connection = MethodChannel('flora.phone/connection');

void main() {
  testWidgets('空闲不展示视频，开始保活为亮色主按钮，未配对时保持禁用', (
    tester,
  ) async {
    final fake = await _installConnection(tester, paired: false);
    await tester.pumpWidget(const PhoneApp());
    await tester.pumpAndSettle();

    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.byType(AndroidView), findsNothing);
    expect(find.text('《白热》 · 保活视频'), findsNothing);
    expect(find.byType(Image), findsNothing);
    expect(fake.startCalls, 0);

    final startFinder = find.widgetWithText(FilledButton, '开始保活');
    expect(startFinder, findsOneWidget);
    expect(find.text('关闭保活'), findsNothing);
    expect(tester.widget<FilledButton>(startFinder).onPressed, isNull);
    final context = tester.element(startFinder);
    final theme = FluentTheme.of(context);
    final disabled = <WidgetState>{WidgetState.disabled};
    expect(
      _buttonFill(tester, startFinder),
      FilledButton.backgroundColor(theme, disabled),
    );
    expect(
      _buttonInk(tester, startFinder),
      FilledButton.foregroundColor(theme, disabled),
    );

    Session.client = _PairedClient();
    Session.tvName = '评审电视';
    await tester.pumpWidget(PhoneApp(key: UniqueKey()));
    await tester.pumpAndSettle();
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.byType(AndroidView), findsNothing);
    expect(fake.startCalls, 0);

    final enabledStart = find.widgetWithText(FilledButton, '开始保活');
    expect(enabledStart, findsOneWidget);
    expect(tester.widget<FilledButton>(enabledStart).onPressed, isNotNull);
    final enabledContext = tester.element(enabledStart);
    final enabledTheme = FluentTheme.of(enabledContext);
    const rest = <WidgetState>{};
    expect(
      _buttonFill(tester, enabledStart),
      FilledButton.backgroundColor(enabledTheme, rest),
    );
    expect(
      _buttonInk(tester, enabledStart),
      FilledButton.foregroundColor(enabledTheme, rest),
    );
    _expectReadableContrast(
      tester,
      enabledStart,
      enabledTheme.resources.solidBackgroundFillColorBase,
    );
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets('开始只发起一次，成功播放后才出现视频，关闭/失败移除，重新开始默认静音', (
    tester,
  ) async {
    final fake = await _installConnection(tester);
    await tester.pumpWidget(const PhoneApp());
    await tester.pumpAndSettle();
    expect(find.text('已配对：评审电视'), findsOneWidget);
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.byType(AndroidView), findsNothing);
    expect(fake.startCalls, 0);

    // 原生的启动请求失败：保持空闲，不展示视频，也不自动重试。
    fake.failNextStart = true;
    await tester.tap(find.text('开始保活'));
    await tester.pumpAndSettle();
    expect(fake.startCalls, 1);
    expect(find.text('连接保活未能切换，请重试。'), findsOneWidget);
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.byType(AndroidView), findsNothing);
    expect(find.widgetWithText(FilledButton, '开始保活'), findsOneWidget);
    expect(fake.startCalls, 1);

    // 通知权限被拒同样属于启动失败。
    fake
      ..allowNotifications = false
      ..muted = false;
    await tester.tap(find.text('开始保活'));
    await tester.pumpAndSettle();
    expect(fake.startCalls, 2);
    expect(find.textContaining('允许 Flora 配对发送通知'), findsOneWidget);
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.byType(AndroidView), findsNothing);

    // 服务接到请求后可以关闭保活。加载中没有封面或视频。
    fake.allowNotifications = true;
    await tester.tap(find.text('开始保活'));
    await tester.pumpAndSettle();
    expect(fake.startCalls, 3);
    expect(fake.muted, isTrue);
    expect(find.text('正在解析并加载视频…'), findsOneWidget);
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.byType(AndroidView), findsNothing);
    expect(fake.created, 0);
    expect(find.text('取消静音'), findsNothing);

    final closeFinder = find.widgetWithText(Button, '关闭保活');
    expect(closeFinder, findsOneWidget);
    expect(tester.widget<Button>(closeFinder).runtimeType, Button);
    expect(tester.widget<Button>(closeFinder).onPressed, isNotNull);
    final closeContext = tester.element(closeFinder);
    final theme = FluentTheme.of(closeContext);
    const rest = <WidgetState>{};
    expect(_buttonFill(tester, closeFinder), const Color(0xFFE2E7EE));
    expect(_buttonInk(tester, closeFinder), const Color(0xFF1C2533));
    expect(
      _buttonFill(tester, closeFinder),
      isNot(FilledButton.backgroundColor(theme, rest)),
    );
    _expectReadableContrast(
      tester,
      closeFinder,
      theme.resources.solidBackgroundFillColorBase,
    );

    // 收到 playing 后才挂载 AndroidView；新会话默认静音。
    fake
      ..connection = 'connected'
      ..playback = 'playing';
    await _refreshAfter(tester);
    expect(find.text('正在播放并保持连接'), findsOneWidget);
    expect(find.byType(KeepAliveVideo), findsOneWidget);
    expect(find.byType(AndroidView), findsOneWidget);
    expect(fake.created, 1);
    expect(find.text('取消静音'), findsOneWidget);
    expect(fake.muted, isTrue);

    await tester.tap(find.text('取消静音'));
    await tester.pumpAndSettle();
    expect(find.text('静音'), findsOneWidget);
    expect(fake.muted, isFalse);
    expect(fake.disposed, 0);
    expect(fake.stopCalls, 0);
    expect(find.byType(AndroidView), findsOneWidget);

    // 关闭保活：只调用一次 stop，立即移除画面和视频区，不自动重新开始。
    final startsBeforeStop = fake.startCalls;
    await tester.tap(find.text('关闭保活'));
    await tester.pumpAndSettle();
    expect(fake.stopCalls, 1);
    expect(fake.startCalls, startsBeforeStop);
    expect(find.byType(AndroidView), findsNothing);
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.text('《白热》 · 保活视频'), findsNothing);
    expect(find.text('未开启'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '开始保活'), findsOneWidget);

    // 上一段会话曾取消静音，重新开始仍是新会话，默认静音。
    expect(fake.muted, isFalse);
    await tester.tap(find.text('开始保活'));
    await tester.pumpAndSettle();
    expect(fake.startCalls, startsBeforeStop + 1);
    expect(fake.muted, isTrue);
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.byType(AndroidView), findsNothing);
    fake
      ..connection = 'connected'
      ..playback = 'playing';
    await _refreshAfter(tester);
    expect(find.byType(AndroidView), findsOneWidget);
    expect(find.text('取消静音'), findsOneWidget);
    expect(fake.muted, isTrue);

    // 播放失败后移除视频并回到可重新开始的状态。
    fake
      ..connection = 'off'
      ..playback = 'error'
      ..issue = 'playback_failed';
    await _refreshAfter(tester);
    expect(find.textContaining('播放失败'), findsOneWidget);
    expect(find.byType(AndroidView), findsNothing);
    expect(find.byType(KeepAliveVideo), findsNothing);
    expect(find.widgetWithText(FilledButton, '开始保活'), findsOneWidget);
    expect(fake.startCalls, startsBeforeStop + 1);
    final startsBeforeIdle = fake.startCalls;
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(fake.startCalls, startsBeforeIdle);
    expect(find.byType(KeepAliveVideo), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets('恢复上一段主动会话时展示视频，息屏只移除画面不停止', (tester) async {
    final fake = await _installConnection(
      tester,
      connection: 'connected',
      playback: 'playing',
    );
    await tester.pumpWidget(const PhoneApp());
    await tester.pumpAndSettle();

    expect(fake.startCalls, 0);
    expect(fake.stopCalls, 0);
    expect(find.byType(KeepAliveVideo), findsOneWidget);
    expect(find.byType(AndroidView), findsOneWidget);
    expect(fake.created, 1);
    expect(find.text('关闭保活'), findsOneWidget);
    expect(find.text('取消静音'), findsOneWidget);
    expect(fake.muted, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(find.byType(AndroidView), findsNothing);
    expect(find.byType(KeepAliveVideo), findsOneWidget);
    expect(fake.disposed, 1);
    expect(fake.stopCalls, 0);
    expect(fake.startCalls, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(AndroidView), findsOneWidget);
    expect(fake.created, 2);
    expect(fake.stopCalls, 0);
    expect(fake.startCalls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets('手机备份按钮使用本次表单并等待设备成功', (tester) async {
    final client = _PairedClient();
    Session.client = client;
    addTearDown(() => Session.client = null);
    await tester.pumpWidget(const PhoneApp(initialIndex: 2));
    await tester.pumpAndSettle();
    expect(find.text('自动备份'), findsNothing);
    await tester.tap(find.text('立即备份'));
    await tester.pumpAndSettle();
    expect(find.text('请填写有效的 WebDAV 地址'), findsOneWidget);
    expect(client.backupConfig, isNull);

    final inputs = find.byType(EditableText);
    await tester.enterText(inputs.at(0), 'https://dav.example.test/settings');
    await tester.enterText(inputs.at(1), 'test-user');
    await tester.enterText(inputs.at(2), 'test-password');
    await tester.tap(find.text('立即备份'));
    await tester.pumpAndSettle();
    expect(client.backupConfig, (
      'https://dav.example.test/settings',
      'test-user',
      'test-password',
    ));
    expect(find.text('设备正在备份…'), findsOneWidget);
    expect(find.text('已备份到 WebDAV'), findsNothing);
    client.backupCompleted.complete();
    await tester.pumpAndSettle();
    expect(find.text('已备份到 WebDAV'), findsOneWidget);
  });
}

Future<_FakeKeepAlive> _installConnection(
  WidgetTester tester, {
  bool paired = true,
  String connection = 'off',
  String playback = 'idle',
  bool muted = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  Session.client = paired ? _PairedClient() : null;
  Session.tvName = paired ? '评审电视' : null;
  final fake = _FakeKeepAlive(
    connection: connection,
    playback: playback,
    muted: muted,
  );
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(SystemChannels.platform_views, fake.handleView)
    ..setMockMethodCallHandler(_connection, fake.handleConnection);
  addTearDown(() {
    Session.client = null;
    Session.tvName = null;
    messenger
      ..setMockMethodCallHandler(_connection, null)
      ..setMockMethodCallHandler(SystemChannels.platform_views, null);
  });
  return fake;
}

Future<void> _refreshAfter(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

Color _buttonFill(WidgetTester tester, Finder button) {
  final container = tester.widget<AnimatedContainer>(
    find.descendant(of: button, matching: find.byType(AnimatedContainer)).first,
  );
  final decoration = container.decoration! as ShapeDecoration;
  return decoration.color!;
}

Color _buttonInk(WidgetTester tester, Finder button) {
  final text = tester.widget<AnimatedDefaultTextStyle>(
    find
        .descendant(
          of: button,
          matching: find.byType(AnimatedDefaultTextStyle),
        )
        .first,
  );
  return text.style.color!;
}

void _expectReadableContrast(
  WidgetTester tester,
  Finder button,
  Color pageFill,
) {
  final background = Color.alphaBlend(_buttonFill(tester, button), pageFill);
  final foreground = Color.alphaBlend(_buttonInk(tester, button), background);
  final lighter = foreground.computeLuminance() > background.computeLuminance()
      ? foreground.computeLuminance()
      : background.computeLuminance();
  final darker = foreground.computeLuminance() > background.computeLuminance()
      ? background.computeLuminance()
      : foreground.computeLuminance();
  final contrast = (lighter + 0.05) / (darker + 0.05);
  expect(contrast, greaterThanOrEqualTo(4.5));
}

class _FakeKeepAlive {
  _FakeKeepAlive({
    required this.connection,
    required this.playback,
    required this.muted,
  });

  String connection;
  String playback;
  bool muted;
  String? issue;
  bool allowNotifications = true;
  bool failNextStart = false;
  int startCalls = 0;
  int stopCalls = 0;
  int created = 0;
  int disposed = 0;

  Future<Object?> handleView(MethodCall call) async {
    if (call.method == 'create') {
      final args = call.arguments as Map;
      expect(args['viewType'], 'flora.phone/video');
      created++;
      return created;
    }
    if (call.method == 'dispose') disposed++;
    return null;
  }

  Future<Object?> handleConnection(MethodCall call) async {
    switch (call.method) {
      case 'status':
        return {
          'connection': connection,
          'playback': playback,
          'muted': muted,
          'issue': issue,
        };
      case 'start':
        startCalls++;
        if (failNextStart) {
          failNextStart = false;
          throw PlatformException(code: 'start_failed');
        }
        if (!allowNotifications) {
          throw PlatformException(code: 'notification_permission_denied');
        }
        // 原生 launch/onStartCommand 会为每个新会话重置静音状态。
        connection = 'checking';
        playback = 'loading';
        muted = true;
        issue = null;
      case 'stop':
        stopCalls++;
        connection = 'off';
        playback = 'idle';
        issue = null;
      // 原生 stop 不清除 muted，直到下一次 start 才重置；这里保持同样行为。
      case 'setMuted':
        if (playback != 'playing') return false;
        muted = call.arguments as bool;
        return true;
    }
    return null;
  }
}

class _PairedClient extends PhoneClient {
  _PairedClient() : super(ip: '192.168.1.23', port: 8765);

  (String, String, String)? backupConfig;
  final backupCompleted = Completer<void>();

  @override
  bool get hasToken => true;

  @override
  Future<void> runBackup(String url, String user, String pass) {
    backupConfig = (url, user, pass);
    return backupCompleted.future;
  }
}
