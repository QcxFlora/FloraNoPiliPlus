import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/pages/video/reply/view.dart';
import 'package:PiliPlus/pages/video/widgets/tv_video_layout.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 视频详情评论入口的组件级回归。
///
/// 范围：真实的 [TvVideoActions] / [TvVideoReplyPanel] / [TvPanelFocusShell]
/// 与真实的 Navigator、焦点系统。宿主按 [VideoDetailPageV._showTvComments]
/// 的同一份契约弹层并回焦（等 route future 完成后再把焦点交回评论按钮）；
/// 楼中楼入口按 `VideoReplyController.replyReply` 的同一份契约记录
/// previousFocus、压一层 TvPanelFocusShell、退出后回焦。
///
/// **不是**真机/生产入口证据：没有 GetX 控制器、真实评论接口和播放器，
/// 也不覆盖 `_showTvComments` 里 `_tvCommentsOpen` 在退出动画期间的抑制窗口。
void main() {
  // 默认材料主题的 tap splash 会加载 `packages/material_ui/shaders/ink_sparkle.frag`，
  // 测试运行时没有这个 shader；本组只验焦点/关闭，不需要水波纹。
  Widget app(Widget home) => MaterialApp(
    theme: ThemeData(splashFactory: NoSplash.splashFactory),
    home: home,
  );

  testWidgets('操作行保持 收藏 → 评论 → 稍后再看 的相邻顺序', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      app(
        Scaffold(
          body: Center(
            child: TvVideoActions(
              favorite: TvVideoAction(label: '收藏', onPressed: () {}),
              comment: TvVideoAction(label: '评论', onPressed: () {}),
              watchLater: TvVideoAction(label: '稍后再看', onPressed: () {}),
            ),
          ),
        ),
      ),
    );

    final favorite = tester.getCenter(find.text('收藏'));
    final comment = tester.getCenter(find.text('评论'));
    final watchLater = tester.getCenter(find.text('稍后再看'));

    expect(favorite.dx, lessThan(comment.dx));
    expect(comment.dx, lessThan(watchLater.dx));
    expect(comment.dy, moreOrLessEquals(favorite.dy));
    expect(comment.dy, moreOrLessEquals(watchLater.dy));
  });

  testWidgets('评论面板打开后 OK 直接关闭，并把焦点交回评论按钮', (tester) async {
    final commentButton = FocusNode(debugLabel: 'testTvCommentButton');
    final firstComment = FocusNode(debugLabel: 'testFirstComment');
    final nestedTrigger = FocusNode(debugLabel: 'testNestedTrigger');
    final nestedReply = FocusNode(debugLabel: 'testNestedReply');
    addTearDown(commentButton.dispose);
    addTearDown(firstComment.dispose);
    addTearDown(nestedTrigger.dispose);
    addTearDown(nestedReply.dispose);

    await tester.pumpWidget(
      app(
        _CommentHost(
          commentButton: commentButton,
          content: _FakeComments(
            firstComment: firstComment,
            nestedTrigger: nestedTrigger,
            onOpenNested: (context) => () {
              _openNested(
                context,
                previousFocus: nestedTrigger,
                nestedReply: nestedReply,
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('评论'));
    await tester.pumpAndSettle();

    expect(find.text('关闭'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.context,
      isNotNull,
      reason: '面板打开后必须有一个可激活的默认焦点',
    );

    // 面板默认焦点在「关闭」；TvPanelFocusShell 把 OK 翻译成 ActivateIntent。
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('关闭'), findsNothing);
    expect(commentButton.hasFocus, isTrue);
  });

  testWidgets('方向键进入评论列表，楼中楼只退一层并回焦原触发项', (tester) async {
    final commentButton = FocusNode(debugLabel: 'testTvCommentButton');
    final firstComment = FocusNode(debugLabel: 'testFirstComment');
    final nestedTrigger = FocusNode(debugLabel: 'testNestedTrigger');
    final nestedReply = FocusNode(debugLabel: 'testNestedReply');
    addTearDown(commentButton.dispose);
    addTearDown(firstComment.dispose);
    addTearDown(nestedTrigger.dispose);
    addTearDown(nestedReply.dispose);

    await tester.pumpWidget(
      app(
        _CommentHost(
          commentButton: commentButton,
          content: _FakeComments(
            firstComment: firstComment,
            nestedTrigger: nestedTrigger,
            onOpenNested: (context) => () {
              _openNested(
                context,
                previousFocus: nestedTrigger,
                nestedReply: nestedReply,
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('评论'));
    await tester.pumpAndSettle();

    // 从顶部「关闭」按两次下进入「楼中楼」入口。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(nestedTrigger.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('楼中楼回复'), findsOneWidget);
    expect(nestedReply.hasFocus, isTrue);

    // 第一次返回只弹楼中楼，评论面板仍在。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('楼中楼回复'), findsNothing);
    expect(find.text('关闭'), findsOneWidget);
    expect(nestedTrigger.hasFocus, isTrue);

    // 第二次返回才退出评论面板，焦点回详情页评论按钮。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('关闭'), findsNothing);
    expect(commentButton.hasFocus, isTrue);
  });

  testWidgets('真实 PageUtils/PublishRoute：popped 早于 completed，退场结束前不重开', (
    tester,
  ) async {
    final observer = _PublishRouteObserver();
    late BuildContext pageContext;
    await tester.pumpWidget(
      GetMaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        navigatorObservers: [observer],
        home: Scaffold(
          body: Builder(
            builder: (context) {
              pageContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    var guard = false;
    Future<void> open({required bool waitForTransition}) async {
      if (guard) return;
      guard = true;
      try {
        final future = PageUtils.showVideoBottomSheet(
          pageContext,
          waitForTransition: waitForTransition,
          child: const SizedBox(
            width: 120,
            height: 80,
            child: Text('评论面板'),
          ),
        );
        if (future != null) await future;
      } finally {
        guard = false;
      }
    }

    // 1) 默认 popped 语义：pop 当帧就完成，面板仍在退场。
    // 这正是旧 `_showTvComments` 会过早清标志、允许叠第二层的窗口。
    final poppedOpen = open(waitForTransition: false);
    await tester.pumpAndSettle();
    expect(observer.pushes, 1);
    expect(find.text('评论面板'), findsOneWidget);

    Navigator.of(pageContext).pop();
    await tester.pump();
    expect(guard, isFalse, reason: '默认 popped 在 didPop 已完成');
    expect(find.text('评论面板'), findsOneWidget, reason: '此时退场动画还没结束');
    await tester.pumpAndSettle();
    await poppedOpen;

    // 2) waitForTransition: true —— completed 要等退场结束，期间 guard 仍为 true。
    final guardedOpen = open(waitForTransition: true);
    await tester.pumpAndSettle();
    expect(observer.pushes, 2);
    expect(find.text('评论面板'), findsOneWidget);

    Navigator.of(pageContext).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(guard, isTrue, reason: '退场动画未结束');
    expect(find.text('评论面板'), findsOneWidget);

    // 退场期间重开被页面守卫拒绝，不压第二层 PublishRoute。
    await open(waitForTransition: true);
    expect(observer.pushes, 2);

    await tester.pumpAndSettle();
    await guardedOpen;
    expect(guard, isFalse);
    expect(find.text('评论面板'), findsNothing);

    // 3) 真正关闭完成后才能重开；默认调用方的 popped 语义未被改变。
    final reopened = open(waitForTransition: true);
    await tester.pumpAndSettle();
    expect(observer.pushes, 3);
    expect(find.text('评论面板'), findsOneWidget);

    Navigator.of(pageContext).pop();
    await tester.pumpAndSettle();
    await reopened;
    expect(guard, isFalse);
  });
}

class _PublishRouteObserver extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PublishRoute) pushes++;
    super.didPush(route, previousRoute);
  }
}

Future<void> _openNested(
  BuildContext context, {
  required FocusNode previousFocus,
  required FocusNode nestedReply,
}) async {
  final previous = FocusManager.instance.primaryFocus ?? previousFocus;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (nestedContext) => TvPanelFocusShell(
        onClose: () => Navigator.of(context).maybePop(),
        child: Material(
          color: ColorScheme.of(nestedContext).surface,
          child: Center(
            child: TextButton(
              focusNode: nestedReply,
              onPressed: () {},
              child: const Text('楼中楼回复'),
            ),
          ),
        ),
      ),
    ),
  );
  if (previous.context != null) previous.requestFocus();
}

/// 模拟详情页：评论按钮保留自己的 FocusNode，弹层 future 结束后回焦。
class _CommentHost extends StatefulWidget {
  const _CommentHost({required this.commentButton, required this.content});

  final FocusNode commentButton;
  final Widget content;

  @override
  State<_CommentHost> createState() => _CommentHostState();
}

class _CommentHostState extends State<_CommentHost> {
  bool _open = false;

  Future<void> _openComments() async {
    // 与 `_showTvComments` 相同的抑制语义：退出动画未结束时忽略再次打开。
    if (_open) return;
    _open = true;
    final pageRoute = ModalRoute.of(context);
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TvVideoReplyPanel(child: widget.content),
        ),
      );
    } finally {
      _open = false;
      if (mounted && pageRoute?.isCurrent == true) {
        widget.commentButton.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: OutlinedButton(
        focusNode: widget.commentButton,
        onPressed: _openComments,
        child: const Text('评论'),
      ),
    ),
  );
}

class _FakeComments extends StatelessWidget {
  const _FakeComments({
    required this.firstComment,
    required this.nestedTrigger,
    required this.onOpenNested,
  });

  final FocusNode firstComment;
  final FocusNode nestedTrigger;
  final VoidCallback Function(BuildContext context) onOpenNested;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      TextButton(
        focusNode: firstComment,
        onPressed: () {},
        child: const Text('首条评论'),
      ),
      Builder(
        builder: (context) => TextButton(
          focusNode: nestedTrigger,
          onPressed: onOpenNested(context),
          child: const Text('楼中楼'),
        ),
      ),
    ],
  );
}
