import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// 启动过程的可视化记录。
///
/// 电视端的 [main] 在 `runApp` 之前要做很多事（加载 libmpv、打开本地存储、
/// 注册服务、初始化网络…）。以前这些步骤都是「静默」的：哪一步抛异常或者卡住，
/// 用户看到的只是一个**纯黑屏**，既没有日志也没有提示。
///
/// 现在 [main] 第一件事就是 `runApp(const BootShell())`，把进度画到屏幕上，
/// 之后再在 [Boot] 里逐步登记。这样最差的情况也能知道「卡在哪一步」。
abstract final class Boot {
  static final ValueNotifier<BootState> state = ValueNotifier(const BootState());

  static void step(String text) {
    final s = state.value;
    state.value = s.copyWith(
      steps: [...s.steps, text],
      current: text,
      stalled: false,
    );
  }

  static void warn(String text) {
    final s = state.value;
    state.value = s.copyWith(warnings: [...s.warnings, text]);
  }

  static void done() {
    state.value = state.value.copyWith(finished: true);
  }

  static void fail(Object error, StackTrace stack) {
    final s = state.value;
    state.value = s.copyWith(error: error, stack: stack, finished: true);
  }

  static void stalled() {
    final s = state.value;
    if (s.finished) return;
    state.value = s.copyWith(stalled: true);
  }
}

class BootState {
  const BootState({
    this.steps = const [],
    this.warnings = const [],
    this.current,
    this.error,
    this.stack,
    this.stalled = false,
    this.finished = false,
  });

  final List<String> steps;
  final List<String> warnings;
  final String? current;
  final Object? error;
  final StackTrace? stack;
  final bool stalled;
  final bool finished;

  BootState copyWith({
    List<String>? steps,
    List<String>? warnings,
    String? current,
    Object? error,
    StackTrace? stack,
    bool? stalled,
    bool? finished,
  }) {
    return BootState(
      steps: steps ?? this.steps,
      warnings: warnings ?? this.warnings,
      current: current ?? this.current,
      error: error ?? this.error,
      stack: stack ?? this.stack,
      stalled: stalled ?? this.stalled,
      finished: finished ?? this.finished,
    );
  }
}

/// 启动进度屏：深色底、白色大字（电视上一米外也能看清），
/// 出错时把异常和堆栈直接画在屏幕上。
class BootShell extends StatefulWidget {
  const BootShell({super.key});

  @override
  State<BootShell> createState() => _BootShellState();
}

class _BootShellState extends State<BootShell> {
  Timer? _watchdog;

  @override
  void initState() {
    super.initState();
    _watchdog = Timer(const Duration(seconds: 20), Boot.stalled);
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF141414),
      ),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(40, 36, 40, 36),
            child: ValueListenableBuilder<BootState>(
              valueListenable: Boot.state,
              builder: (context, s, _) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'FloraのPiliPlus',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFF06292),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.finished ? '启动结束' : '正在启动…',
                      style: const TextStyle(fontSize: 20, color: Colors.white70),
                    ),
                    const SizedBox(height: 22),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < s.steps.length; i++)
                              Text(
                                '${i == s.steps.length - 1 ? '▸' : '✓'} ${s.steps[i]}',
                                style: TextStyle(
                                  fontSize: 20,
                                  height: 1.6,
                                  color: i == s.steps.length - 1
                                      ? Colors.white
                                      : Colors.white54,
                                ),
                              ),
                            for (final w in s.warnings)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '! $w',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    height: 1.4,
                                    color: Color(0xFFFFC107),
                                  ),
                                ),
                              ),
                            if (s.stalled && s.error == null)
                              const Padding(
                                padding: EdgeInsets.only(top: 18),
                                child: Text(
                                  '已经 20 秒没有进展，可能卡在最后一步了。\n'
                                  '请把这一屏拍照发给开发者。',
                                  style: TextStyle(
                                    fontSize: 18,
                                    height: 1.5,
                                    color: Color(0xFFFFC107),
                                  ),
                                ),
                              ),
                            if (s.error != null) ...[
                              const SizedBox(height: 18),
                              const Text(
                                '启动失败：',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFEF5350),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  '${s.error}',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    height: 1.4,
                                    color: Color(0xFFEF9A9A),
                                  ),
                                ),
                              ),
                              if (s.stack != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text(
                                    '${s.stack}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.35,
                                      color: Colors.white38,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
