import 'dart:async';

import 'package:flora_phone/main.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _connection = MethodChannel('flora.phone/connection');

void main() {
  testWidgets('开始保活后在配对页显示视频，息屏只移除画面，静音不停止', (
    tester,
  ) async {
    final client = _PairedClient();
    Session.client = client;
    Session.tvName = '评审电视';
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final messenger = tester.binding.defaultBinaryMessenger;
    const views = SystemChannels.platform_views;
    var connection = 'off';
    var playback = 'idle';
    var muted = true;
    String? issue;
    var allowNotifications = false;
    var created = 0;
    var disposed = 0;
    final calls = <String>[];
    messenger
      ..setMockMethodCallHandler(views, (call) async {
        if (call.method == 'create') {
          final args = call.arguments as Map;
          expect(args['viewType'], 'flora.phone/video');
          created++;
          return created;
        }
        if (call.method == 'dispose') disposed++;
        return null;
      })
      ..setMockMethodCallHandler(_connection, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'status':
            return {
              'connection': connection,
              'playback': playback,
              'muted': muted,
              'issue': issue,
            };
          case 'start':
            if (!allowNotifications) {
              throw PlatformException(code: 'notification_permission_denied');
            }
            connection = 'checking';
            playback = 'loading';
            issue = null;
          case 'stop':
            connection = 'off';
            playback = 'idle';
          case 'setMuted':
            expect(playback, 'playing');
            muted = call.arguments as bool;
            return true;
        }
        return null;
      });
    addTearDown(() {
      Session.client = null;
      Session.tvName = null;
      messenger
        ..setMockMethodCallHandler(_connection, null)
        ..setMockMethodCallHandler(views, null);
    });

    await tester.pumpWidget(const PhoneApp());
    await tester.pumpAndSettle();
    expect(find.text('已配对：评审电视'), findsOneWidget);
    expect(find.byIcon(FluentIcons.video), findsNothing);
    expect(find.byType(AndroidView), findsNothing);
    expect(calls, isNot(contains('start')));

    await tester.tap(find.text('开启保活'));
    await tester.pumpAndSettle();
    expect(find.textContaining('允许 Flora 配对发送通知'), findsOneWidget);
    allowNotifications = true;
    await tester.tap(find.text('开启保活'));
    await tester.pumpAndSettle();
    expect(find.text('正在解析并加载视频…'), findsOneWidget);
    expect(find.byType(AndroidView), findsNothing);
    connection = 'connected';
    playback = 'playing';
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('正在播放并保持连接'), findsOneWidget);
    expect(find.text('《白热》 · 保活视频'), findsOneWidget);
    expect(find.byType(AndroidView), findsOneWidget);
    expect(created, 1);

    await tester.tap(find.text('取消静音'));
    await tester.pumpAndSettle();
    expect(find.text('静音'), findsOneWidget);
    expect(disposed, 0);
    expect(calls.where((c) => c == 'setMuted'), hasLength(1));
    expect(calls, isNot(contains('stop')));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(find.byType(AndroidView), findsNothing);
    expect(disposed, 1);
    expect(calls, isNot(contains('stop')));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(AndroidView), findsOneWidget);
    expect(created, 2);
    expect(find.text('静音'), findsOneWidget);

    await tester.tap(find.text('停止保活'));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call == 'stop'), hasLength(1));
    expect(find.byType(AndroidView), findsNothing);
    expect(find.text('未开启'), findsOneWidget);

    await tester.tap(find.text('开启保活'));
    await tester.pumpAndSettle();
    connection = 'off';
    playback = 'error';
    issue = 'no_login';
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('扫码登录 B 站'), findsOneWidget);
    expect(find.byType(AndroidView), findsNothing);

    await tester.tap(find.text('开启保活'));
    await tester.pumpAndSettle();
    connection = 'unpaired';
    playback = 'idle';
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('配对已失效，请重新扫码'), findsOneWidget);
    expect(Session.client, isNull);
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
