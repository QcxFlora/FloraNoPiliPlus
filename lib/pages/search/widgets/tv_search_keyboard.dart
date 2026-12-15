import 'dart:async' show Timer;

import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:PiliPlus/pages/search/widgets/tv_pinyin_ime.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// TV 搜索页使用的页面内输入键盘。
///
/// 设计约束：
/// * 不唤起宿主软键盘；所有输入都来自页面内可见的网格按键。
/// * 拼音采用两步选择：初始步只展示声母（含「无声母」）；选定声母后才
///   替换为韵母网格，选完合法韵母拼成规范音节并回到声母步。
/// * 拼音、英文 QWERTY、数字/符号共用同一个「键盘切换」按键，单次 OK
///   按 拼音 -> 英文 QWERTY -> 数字/符号 -> 拼音 顺序循环，显示当前模式。
/// * 每个网格单元由同一个 `_TvUniformGrid` 用固定宽高生成，所有按键矩形
///   等大、按列对齐（最后一行不会拉伸）。
/// * 拼音模式只做“声母 + 韵母合法音节”组合并维护 composition；汉字候选
///   来自随应用打包的离线单字/多字词典（assets/dict/，加载前不阻塞输入）
///   和当前搜索接口返回的在线搜索建议（由调用方传入）。本地候选按词频
///   排序并支持分页展开，不依赖在线建议也能选字；两者都没有命中时保留
///   拼音原文，按现有 submit 提交，不声称具备完整中文转换能力。
class TvSearchKeyboard extends StatefulWidget {
  const TvSearchKeyboard({
    super.key,
    required this.controller,
    this.onChanged,
    this.onSubmitted,
    this.remoteCandidates = const <String>[],
    this.remoteCandidatesQuery,
    this.autofocus = true,
    this.clearToken = 0,
  });

  /// 原搜索页的 TextEditingController（直接读写，不另建查询状态）。
  final TextEditingController controller;

  /// 透传给原搜索 controller 的 onChange。
  final ValueChanged<String>? onChanged;

  /// 真实提交回调（SearchPage 传 _searchController.submit）。
  final VoidCallback? onSubmitted;

  /// 现有搜索建议接口返回的候选词（在线，可能为空）。
  final List<String> remoteCandidates;

  /// [remoteCandidates]（唯一来源是原 `SearchHttp.searchSuggest`）对应的
  /// 查询词；不为 null 时只在该词仍等于当前输入时展示，避免 composition
  /// 变化后旧建议短暂回流（TV 组合候选）。
  final String? remoteCandidatesQuery;

  final bool autofocus;

  /// 外部工具栏「清空」的世代标记：即使 controller 文本已经为空，也要让
  /// 键盘取消待选声母/韵母步（清掉半个音节），不依赖写入假文本或占位符。
  final int clearToken;

  @override
  State<TvSearchKeyboard> createState() => _TvSearchKeyboardState();
}

enum TvSearchKeyboardMode { pinyin, english, symbols }

class _TvSearchKeyboardState extends State<TvSearchKeyboard> {
  static const double _cellHeight = FloraTokens.buttonHeight;
  static const double _spacing = FloraTokens.sp1;
  static const int _columns = 10;
  static const int _localPageSize = 8;

  static const String _modeSwitchKeyId = 'tv-ime-mode-switch';

  static final RegExp _hanRegExp = RegExp(r'[\u4e00-\u9fff]');

  TvSearchKeyboardMode _mode = TvSearchKeyboardMode.pinyin;
  final List<String> _syllables = <String>[];

  /// 已选声母：普通声母为对应的 code；null 在 [_finalStep] 为 true 时表示
  /// 「无声母」，拼写时必须原样调用 [TvPinyinIme.spell] 的 null 入口。
  String? _pendingInitial;
  bool _finalStep = false;
  int _localPage = 0;
  TvPinyinDictionary? _dictionary;
  String? _feedback;
  int _compositionStart = 0;
  int _compositionLength = 0;
  bool _syncingController = false;
  String _lastControllerText = '';
  int _focusRequestSeq = 0;
  Timer? _feedbackTimer;
  final Map<String, FocusNode> _focusNodes = <String, FocusNode>{};

  @override
  void initState() {
    super.initState();
    _lastControllerText = widget.controller.text;
    widget.controller.addListener(_handleControllerChanged);
    _dictionary = TvPinyinIme.loadedDictionary;
    if (_dictionary == null) {
      _loadDictionary();
    }
  }

  Future<void> _loadDictionary() async {
    try {
      final dictionary = await TvPinyinIme.loadDictionary();
      if (!mounted) return;
      setState(() => _dictionary = dictionary);
    } catch (_) {
      // 资产缺失或损坏时保持拼音原文提交，在线建议仍可用。
    }
  }

  @override
  void didUpdateWidget(covariant TvSearchKeyboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      _lastControllerText = widget.controller.text;
      widget.controller.addListener(_handleControllerChanged);
    }
    if (oldWidget.clearToken != widget.clearToken) {
      _resetCompositionState();
      _focusPreferredKey();
    }
  }

  void _resetCompositionState() {
    _syllables.clear();
    _pendingInitial = null;
    _finalStep = false;
    _localPage = 0;
    _feedback = null;
    _compositionStart = 0;
    _compositionLength = 0;
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    widget.controller.removeListener(_handleControllerChanged);
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _nodeFor(String id) =>
      _focusNodes.putIfAbsent(id, () => FocusNode(debugLabel: id));

  String _initialKeyId(String? initial) => initial == null || initial.isEmpty
      ? 'tv-ime-key-pinyin-initial-zero'
      : 'tv-ime-key-pinyin-initial-$initial';

  String get _preferredKeyId => switch (_mode) {
    TvSearchKeyboardMode.pinyin => 'tv-ime-key-pinyin-initial-b',
    TvSearchKeyboardMode.english => 'tv-ime-key-english-q',
    TvSearchKeyboardMode.symbols => 'tv-ime-key-symbol-1',
  };

  String get _modeLabel => switch (_mode) {
    TvSearchKeyboardMode.pinyin => '拼音',
    TvSearchKeyboardMode.english => '英文 QWERTY',
    TvSearchKeyboardMode.symbols => '数字/符号',
  };

  /// 外部（例如标题栏清空、历史词点击）改了 controller 时，放弃旧 composition。
  /// 只比较文本变化；纯 selection 变化不打断待选声母。
  void _handleControllerChanged() {
    if (_syncingController || !mounted) return;
    final text = widget.controller.text;
    if (text == _lastControllerText) return;
    _lastControllerText = text;
    if (_syllables.isEmpty && !_finalStep) return;
    setState(_resetCompositionState);
  }

  int _cursorOffset() {
    final text = widget.controller.text;
    final selection = widget.controller.selection;
    if (!selection.isValid) return text.length;
    return selection.extentOffset.clamp(0, text.length);
  }

  void _replaceCompositionInController(String composition) {
    final text = widget.controller.text;
    final start = _compositionStart.clamp(0, text.length);
    final end = (start + _compositionLength).clamp(start, text.length);
    final next = text.replaceRange(start, end, composition);
    _syncingController = true;
    widget.controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + composition.length),
    );
    _syncingController = false;
    _lastControllerText = next;
    _compositionLength = composition.length;
    widget.onChanged?.call(next);
  }

  void _appendSyllable(String syllable) {
    if (_syllables.isEmpty) {
      _compositionStart = _cursorOffset();
      _compositionLength = 0;
    }
    _syllables.add(syllable);
    _localPage = 0;
    _replaceCompositionInController(_syllables.join());
  }

  void _showFeedback(String message) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = message);
    _feedbackTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (_feedback == message) setState(() => _feedback = null);
    });
  }

  void _onInitialTap(TvImeKeySpec key) {
    // 零声母键使用 null 进入原 spell(null, finalCode) 零声母表；
    // 这里只记录待选声母，不往查询里写任何占位符。
    final initial = key.code.isEmpty ? null : key.code;
    setState(() {
      _feedback = null;
      _pendingInitial = initial;
      _finalStep = true;
    });
    _focusFirstFinalFor(initial);
  }

  void _onFinalTap(String finalCode) {
    final initial = _pendingInitial;
    final syllable = TvPinyinIme.spell(initial, finalCode);
    if (syllable == null) {
      final finalLabel = TvPinyinIme.finalKeys
          .firstWhere(
            (key) => key.code == finalCode,
            orElse: () => TvImeKeySpec(code: finalCode, label: finalCode),
          )
          .label;
      _showFeedback(
        initial == null
            ? '「$finalLabel」不能单独成音'
            : '「$initial」和「$finalLabel」不能相拼',
      );
      return;
    }
    final focusId = _initialKeyId(initial);
    setState(() {
      _feedback = null;
      _pendingInitial = null;
      _finalStep = false;
      _appendSyllable(syllable);
    });
    _focusKeyAfterFrame(focusId);
  }

  void _onBackspace() {
    if (_mode == TvSearchKeyboardMode.pinyin && _finalStep) {
      // 取消待选声母，退回声母步；已经写入 controller 的文本保持不动。
      final focusId = _initialKeyId(_pendingInitial);
      setState(() {
        _finalStep = false;
        _pendingInitial = null;
        _feedback = null;
      });
      _focusKeyAfterFrame(focusId);
      return;
    }
    if (_mode == TvSearchKeyboardMode.pinyin && _syllables.isNotEmpty) {
      setState(() {
        _syllables.removeLast();
        _localPage = 0;
        _feedback = null;
        if (_syllables.isEmpty) {
          _replaceCompositionInController('');
          _compositionStart = 0;
          _compositionLength = 0;
        } else {
          _replaceCompositionInController(_syllables.join());
        }
      });
      return;
    }
    _deleteBeforeCursor();
  }

  void _deleteBeforeCursor() {
    final text = widget.controller.text;
    final selection = widget.controller.selection;
    final start = selection.isValid
        ? selection.start.clamp(0, text.length)
        : text.length;
    final end = selection.isValid
        ? selection.end.clamp(0, text.length)
        : text.length;
    if (start == end) {
      if (start == 0) return;
      final next = text.replaceRange(start - 1, start, '');
      _setControllerText(next, start - 1);
      return;
    }
    final next = text.replaceRange(start, end, '');
    _setControllerText(next, start);
  }

  void _setControllerText(String text, int cursor) {
    _syncingController = true;
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );
    _syncingController = false;
    _lastControllerText = text;
    widget.onChanged?.call(text);
  }

  void _insertText(String value) {
    final text = widget.controller.text;
    final selection = widget.controller.selection;
    final start = selection.isValid
        ? selection.start.clamp(0, text.length)
        : text.length;
    final end = selection.isValid
        ? selection.end.clamp(0, text.length)
        : text.length;
    final next = text.replaceRange(start, end, value);
    _setControllerText(next, start + value.length);
  }

  void _onSpace() {
    if (_mode == TvSearchKeyboardMode.pinyin &&
        (_syllables.isNotEmpty || _finalStep)) {
      // 空格把当前拼音原文当作已上屏内容，结束 composition 再补一个空格。
      setState(_resetCompositionState);
    }
    _insertText(' ');
  }

  void _onClear() {
    _feedbackTimer?.cancel();
    if (widget.controller.text.isNotEmpty) {
      _syncingController = true;
      widget.controller.clear();
      _syncingController = false;
      _lastControllerText = '';
    }
    setState(_resetCompositionState);
    widget.onChanged?.call('');
    _focusPreferredKey();
  }

  void _selectLocalCandidate(String candidate) {
    final text = widget.controller.text;
    final start = _compositionStart.clamp(0, text.length);
    final end = (start + _compositionLength).clamp(start, text.length);
    final next = text.replaceRange(start, end, candidate);
    _syncingController = true;
    widget.controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + candidate.length),
    );
    _syncingController = false;
    _lastControllerText = next;
    setState(_resetCompositionState);
    widget.onChanged?.call(next);
    _focusPreferredKey();
  }

  void _selectRemoteCandidate(String candidate) {
    _syncingController = true;
    widget.controller.value = TextEditingValue(
      text: candidate,
      selection: TextSelection.collapsed(offset: candidate.length),
    );
    _syncingController = false;
    _lastControllerText = candidate;
    setState(_resetCompositionState);
    widget.onChanged?.call(candidate);
    _focusPreferredKey();
  }

  void _changeLocalPage(int delta) {
    final composition = _syllables.join();
    final dictionary = _dictionary;
    if (dictionary == null || composition.isEmpty) return;
    final total = dictionary.candidateCount(composition);
    final pageCount = (total + _localPageSize - 1) ~/ _localPageSize;
    if (pageCount <= 1) return;
    final next = (_localPage + delta).clamp(0, pageCount - 1);
    if (next == _localPage) return;
    setState(() => _localPage = next);
    final String target;
    if (delta > 0) {
      target = next + 1 < pageCount
          ? 'candidate-local-next'
          : 'candidate-local-prev';
    } else {
      target = next > 0 ? 'candidate-local-prev' : 'candidate-local-0';
    }
    _focusKeyAfterFrame(target);
  }

  void _focusPreferredKey() {
    _focusKeyAfterFrame(_preferredKeyId);
  }

  void _focusKeyAfterFrame(String id) {
    final seq = ++_focusRequestSeq;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || seq != _focusRequestSeq) return;
      final node = _focusNodes[id];
      // 只对当前仍挂载的节点移焦；网格切换/快速操作后旧节点可能已移除。
      if (node == null || node.context == null) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      if (node.canRequestFocus && !node.hasFocus) node.requestFocus();
    });
  }

  void _focusFirstFinalFor(String? initial) {
    final target = TvPinyinIme.finalKeys.firstWhere(
      (key) => TvPinyinIme.isValidCombination(initial, key.code),
      orElse: () => TvPinyinIme.finalKeys.first,
    );
    _focusKeyAfterFrame('tv-ime-key-pinyin-final-${target.code}');
  }

  void _cycleMode() {
    final next = switch (_mode) {
      TvSearchKeyboardMode.pinyin => TvSearchKeyboardMode.english,
      TvSearchKeyboardMode.english => TvSearchKeyboardMode.symbols,
      TvSearchKeyboardMode.symbols => TvSearchKeyboardMode.pinyin,
    };
    // 切换模式前保留 controller 中已经写入的拼音原文（不替用户编造汉字）。
    setState(() {
      _mode = next;
      _resetCompositionState();
    });
    // 焦点留在「键盘切换」按键上，遥控器可以连续 OK 循环模式。
    _focusKeyAfterFrame(_modeSwitchKeyId);
  }

  void _onSubmit() {
    widget.onSubmitted?.call();
  }

  List<String> _visibleRemoteCandidates() {
    final query = widget.remoteCandidatesQuery;
    if (query != null && query != widget.controller.text) {
      return const <String>[];
    }
    final result = <String>[];
    for (final term in widget.remoteCandidates) {
      final value = term.trim();
      if (value.isEmpty || !_hanRegExp.hasMatch(value)) continue;
      if (!result.contains(value)) result.add(value);
      if (result.length >= 6) break;
    }
    return result;
  }

  /// 候选分区（在线搜索建议 / 离线词典候选）各自是独立 Wrap。
  /// 默认方向键导航会被全宽「键盘切换」抢走向上的焦点，导致从本地候选
  /// 无法回到上方在线建议；这里在候选区内显式跨分区移焦。
  KeyEventResult _onCandidateKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final current = FocusManager.instance.primaryFocus;
    final label = current?.debugLabel;
    if (label == null) return KeyEventResult.ignored;
    final targetPrefix = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp when label.startsWith('candidate-local-') =>
        'candidate-remote-',
      LogicalKeyboardKey.arrowDown when label.startsWith('candidate-remote-') =>
        'candidate-local-',
      _ => null,
    };
    if (targetPrefix == null) return KeyEventResult.ignored;
    final candidates = _focusNodes.entries
        .where(
          (entry) =>
              entry.key.startsWith(targetPrefix) &&
              entry.value.context != null &&
              entry.value.canRequestFocus,
        )
        .toList();
    if (candidates.isEmpty) return KeyEventResult.ignored;
    final from = current?.rect;
    FocusNode? nearest;
    double? bestDistance;
    for (final entry in candidates) {
      final rect = entry.value.rect;
      final distance = from == null
          ? 0.0
          : (rect.center.dx - from.center.dx).abs();
      if (bestDistance == null || distance < bestDistance) {
        bestDistance = distance;
        nearest = entry.value;
      }
    }
    if (nearest == null) return KeyEventResult.ignored;
    nearest.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final children = <Widget>[
      _buildModeSwitch(colors),
      const SizedBox(height: FloraTokens.sp2),
      if (_mode == TvSearchKeyboardMode.pinyin) ..._buildPinyinArea(colors),
      if (_mode == TvSearchKeyboardMode.english) ..._buildEnglishArea(colors),
      if (_mode == TvSearchKeyboardMode.symbols) ..._buildSymbolArea(colors),
    ];

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onCandidateKeyEvent,
      child: Actions(
        actions: <Type, Action<Intent>>{
          _TvImeBackspaceIntent: CallbackAction<_TvImeBackspaceIntent>(
            onInvoke: (_) {
              _onBackspace();
              return null;
            },
          ),
        },
        child: Shortcuts(
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.select, includeRepeats: false):
                ActivateIntent(),
            SingleActivator(
              LogicalKeyboardKey.gameButtonA,
              includeRepeats: false,
            ): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
                ActivateIntent(),
            SingleActivator(
              LogicalKeyboardKey.numpadEnter,
              includeRepeats: false,
            ): ActivateIntent(),
            SingleActivator(
              LogicalKeyboardKey.backspace,
              includeRepeats: false,
            ): _TvImeBackspaceIntent(),
          },
          child: FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: Material(
              color: FloraTokens.panel(colors),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(FloraTokens.radiusTiny),
                side: BorderSide(
                  color: FloraTokens.line(colors),
                  width: FloraTokens.hairline,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  FloraTokens.sp2,
                  FloraTokens.sp2,
                  FloraTokens.sp2,
                  FloraTokens.sp3,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeSwitch(ColorScheme colors) {
    return TvPressWrapper(
      onShortPress: _cycleMode,
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FloraTokens.radiusTiny),
          side: BorderSide(
            color: colors.primary,
            width: FloraTokens.focusWidth,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey<String>(_modeSwitchKeyId),
          focusNode: _nodeFor(_modeSwitchKeyId),
          onTap: _cycleMode,
          focusColor: colors.primary.withValues(alpha: 0.28),
          hoverColor: colors.primary.withValues(alpha: 0.12),
          child: SizedBox(
            height: FloraTokens.buttonHeight,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: FloraTokens.sp2,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.keyboard_outlined,
                        size: FloraTokens.iconSize,
                        color: colors.primary,
                      ),
                      const SizedBox(width: FloraTokens.sp2),
                      Text(
                        '键盘切换',
                        style: TextStyle(
                          fontSize: FloraTokens.fontContent,
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(width: FloraTokens.sp2),
                      Text(
                        _modeLabel,
                        key: const ValueKey<String>('tv-ime-mode-current'),
                        style: TextStyle(
                          fontSize: FloraTokens.fontContentSmall,
                          fontWeight: FontWeight.w600,
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPinyinArea(ColorScheme colors) {
    final composition = _syllables.join();
    final remote = _visibleRemoteCandidates();
    final dictionary = _dictionary;
    var localTotal = 0;
    var localPageCount = 0;
    var localPage = 0;
    var local = const <String>[];
    if (dictionary != null && composition.isNotEmpty) {
      localTotal = dictionary.candidateCount(composition);
      if (localTotal > 0) {
        localPageCount = (localTotal + _localPageSize - 1) ~/ _localPageSize;
        localPage = _localPage.clamp(0, localPageCount - 1);
        local = dictionary
            .candidates(
              composition,
              limit: _localPageSize,
              offset: localPage * _localPageSize,
            )
            .where((item) => !remote.contains(item))
            .toList();
      }
    }

    return <Widget>[
      _buildCompositionPanel(
        colors,
        composition,
        remote,
        local,
        localPage: localPage,
        localPageCount: localPageCount,
        localTotal: localTotal,
      ),
      const SizedBox(height: FloraTokens.sp2),
      if (!_finalStep) ...<Widget>[
        _sectionLabel('声母', colors),
        const SizedBox(height: FloraTokens.sp1),
        _TvUniformGrid(
          crossAxisCount: _columns,
          cellHeight: _cellHeight,
          spacing: _spacing,
          children: <Widget?>[
            for (var i = 0; i < TvPinyinIme.initialKeys.length; i++)
              _buildInitialKey(TvPinyinIme.initialKeys[i], i),
          ],
        ),
      ] else ...<Widget>[
        _sectionLabel(
          '韵母 · 当前声母：${_pendingInitial ?? '无声母'}',
          colors,
        ),
        const SizedBox(height: FloraTokens.sp1),
        _TvUniformGrid(
          crossAxisCount: _columns,
          cellHeight: _cellHeight,
          spacing: _spacing,
          children: <Widget?>[
            for (final key in TvPinyinIme.finalKeys)
              _buildKey(
                keyId: 'tv-ime-key-pinyin-final-${key.code}',
                label: key.label,
                legal: TvPinyinIme.isValidCombination(
                  _pendingInitial,
                  key.code,
                ),
                onTap: () => _onFinalTap(key.code),
              ),
          ],
        ),
      ],
      const SizedBox(height: FloraTokens.sp1),
      _buildActionGrid(),
    ];
  }

  Widget _buildInitialKey(TvImeKeySpec key, int index) {
    final initial = key.code.isEmpty ? null : key.code;
    return _buildKey(
      keyId: _initialKeyId(initial),
      label: key.label,
      autofocus: widget.autofocus && index == 0,
      onTap: () => _onInitialTap(key),
    );
  }

  Widget _buildCompositionPanel(
    ColorScheme colors,
    String composition,
    List<String> remote,
    List<String> local, {
    required int localPage,
    required int localPageCount,
    required int localTotal,
  }) {
    final pendingLabel = _finalStep ? (_pendingInitial ?? '无声母') : null;
    final hasAny = composition.isNotEmpty || pendingLabel != null;
    final display =
        composition + (pendingLabel == null ? '' : '…$pendingLabel');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        FloraTokens.sp3,
        FloraTokens.sp2,
        FloraTokens.sp3,
        FloraTokens.sp2,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(FloraTokens.radiusTiny),
        border: Border.all(
          color: FloraTokens.line(colors),
          width: FloraTokens.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            hasAny ? display : '先选声母，再选韵母；ü 键用 v 码',
            key: const ValueKey('tv-ime-composition-text'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: FloraTokens.fontContent,
              fontWeight: hasAny ? FontWeight.w700 : FontWeight.w400,
              color: hasAny ? colors.onSurface : colors.onSurfaceVariant,
            ),
          ),
          if (_feedback != null)
            Padding(
              padding: const EdgeInsets.only(top: FloraTokens.sp1),
              child: Text(
                _feedback!,
                key: const ValueKey('tv-ime-feedback'),
                style: TextStyle(
                  color: colors.error,
                  fontSize: FloraTokens.fontLabel,
                ),
              ),
            ),
          if (composition.isNotEmpty) ...<Widget>[
            const SizedBox(height: FloraTokens.sp2),
            if (remote.isNotEmpty)
              _buildCandidateSection(
                title: '搜索建议',
                candidates: remote,
                remote: true,
                colors: colors,
              ),
            if (local.isNotEmpty)
              _buildCandidateSection(
                title: '离线词典候选（非完整词库）',
                candidates: local,
                remote: false,
                colors: colors,
                pageIndex: localPage,
                pageCount: localPageCount,
                totalCount: localTotal,
              ),
            if (remote.isEmpty && local.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '暂无候选，可直接按拼音原文搜索',
                  style: TextStyle(
                    fontSize: FloraTokens.fontLabel,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCandidateSection({
    required String title,
    required List<String> candidates,
    required bool remote,
    required ColorScheme colors,
    int pageIndex = 0,
    int pageCount = 0,
    int totalCount = 0,
  }) {
    final group = remote ? 'remote' : 'local';
    return Padding(
      padding: const EdgeInsets.only(bottom: FloraTokens.sp1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            title,
            style: TextStyle(
              fontSize: FloraTokens.fontMicro,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: FloraTokens.sp1),
          Wrap(
            spacing: FloraTokens.sp1,
            runSpacing: FloraTokens.sp1,
            children: <Widget>[
              for (var i = 0; i < candidates.length; i++)
                _TvImeCandidateChip(
                  keyId: 'tv-ime-candidate-$group-${candidates[i]}',
                  label: candidates[i],
                  colors: colors,
                  // 候选词随输入变化，按词建 FocusNode 会让映射无限膨胀；
                  // 每个分区最多 6/8 个槽位，固定槽位复用即可。
                  focusNode: _nodeFor('candidate-$group-$i'),
                  onTap: () {
                    if (remote) {
                      _selectRemoteCandidate(candidates[i]);
                    } else {
                      _selectLocalCandidate(candidates[i]);
                    }
                  },
                ),
            ],
          ),
          if (!remote && pageCount > 1) ...<Widget>[
            const SizedBox(height: FloraTokens.sp1),
            Wrap(
              spacing: FloraTokens.sp1,
              runSpacing: FloraTokens.sp1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (pageIndex > 0)
                  _TvImeCandidateChip(
                    keyId: 'tv-ime-candidate-local-prev',
                    label: '上一页',
                    colors: colors,
                    focusNode: _nodeFor('candidate-local-prev'),
                    onTap: () => _changeLocalPage(-1),
                  ),
                Text(
                  '第 ${pageIndex + 1}/$pageCount 页 · 共 $totalCount 个',
                  key: const ValueKey<String>('tv-ime-local-page'),
                  style: TextStyle(
                    fontSize: FloraTokens.fontMicro,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (pageIndex + 1 < pageCount)
                  _TvImeCandidateChip(
                    keyId: 'tv-ime-candidate-local-next',
                    label: '下一页',
                    colors: colors,
                    focusNode: _nodeFor('candidate-local-next'),
                    onTap: () => _changeLocalPage(1),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildEnglishArea(ColorScheme colors) {
    const rows = <List<String?>>[
      <String?>['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'],
      <String?>[null, 'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'],
      <String?>[null, null, 'z', 'x', 'c', 'v', 'b', 'n', 'm', null],
    ];
    final cells = <Widget?>[];
    for (final row in rows) {
      for (final key in row) {
        if (key == null) {
          cells.add(null);
        } else {
          cells.add(
            _buildKey(
              keyId: 'tv-ime-key-english-$key',
              label: key,
              onTap: () => _insertText(key),
            ),
          );
        }
      }
    }
    return <Widget>[
      _TvUniformGrid(
        crossAxisCount: _columns,
        cellHeight: _cellHeight,
        spacing: _spacing,
        children: cells,
      ),
      const SizedBox(height: FloraTokens.sp1),
      _buildActionGrid(),
    ];
  }

  List<Widget> _buildSymbolArea(ColorScheme colors) {
    const rows = <List<String>>[
      <String>['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
      <String>['-', '_', '=', '+', '/', '?', '!', '@', '#', '\$'],
      <String>['%', '^', '&', '*', '(', ')', '.', ',', ':', ';'],
      <String>["'", '"', '[', ']', '{', '}', '~', '`', '\\', '|'],
    ];
    final cells = <Widget?>[];
    for (final row in rows) {
      for (final key in row) {
        cells.add(
          _buildKey(
            keyId: 'tv-ime-key-symbol-$key',
            label: key,
            onTap: () => _insertText(key),
          ),
        );
      }
    }
    return <Widget>[
      _TvUniformGrid(
        crossAxisCount: _columns,
        cellHeight: _cellHeight,
        spacing: _spacing,
        children: cells,
      ),
      const SizedBox(height: FloraTokens.sp1),
      _buildActionGrid(),
    ];
  }

  Widget _buildActionGrid() {
    final backspaceLabel = _mode == TvSearchKeyboardMode.pinyin && _finalStep
        ? '退回声母'
        : '退格';
    return _TvUniformGrid(
      crossAxisCount: _columns,
      cellHeight: _cellHeight,
      spacing: _spacing,
      children: <Widget?>[
        _buildKey(
          keyId: 'tv-ime-key-action-backspace',
          label: backspaceLabel,
          onTap: _onBackspace,
        ),
        _buildKey(
          keyId: 'tv-ime-key-action-space',
          label: '空格',
          onTap: _onSpace,
        ),
        _buildKey(
          keyId: 'tv-ime-key-action-clear',
          label: '清空',
          onTap: _onClear,
        ),
        _buildKey(
          keyId: 'tv-ime-key-action-search',
          label: '搜索',
          onTap: _onSubmit,
        ),
      ],
    );
  }

  Widget _sectionLabel(String text, ColorScheme colors) {
    return Text(
      text,
      strutStyle: const StrutStyle(leading: 0, height: 1),
      style: TextStyle(
        fontSize: FloraTokens.fontLabel,
        fontWeight: FontWeight.w700,
        color: colors.onSurfaceVariant,
      ),
    );
  }

  Widget _buildKey({
    required String keyId,
    required String label,
    required VoidCallback onTap,
    bool selected = false,
    bool autofocus = false,
    bool legal = true,
  }) {
    final colors = Theme.of(context).colorScheme;
    final key = Material(
      color: selected ? colors.primary.withValues(alpha: 0.16) : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FloraTokens.radiusTiny),
        side: BorderSide(
          color: selected ? colors.primary : FloraTokens.line(colors),
          width: selected ? FloraTokens.focusWidth : FloraTokens.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey<String>(keyId),
        focusNode: _nodeFor(keyId),
        autofocus: autofocus,
        onTap: onTap,
        focusColor: colors.primary.withValues(alpha: 0.28),
        hoverColor: colors.primary.withValues(alpha: 0.12),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? colors.primary
                      : legal
                      ? colors.onSurface
                      : colors.onSurfaceVariant.withValues(alpha: 0.42),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // 共享 lilt 短按反馈：按下只缩放 paint，松手才触发；鼠标/虚拟遥控
    // 仍走 InkWell.onTap（虚拟遥控直接 ActivateIntent）。
    return TvPressWrapper(onShortPress: onTap, child: key);
  }
}

class _TvImeBackspaceIntent extends Intent {
  const _TvImeBackspaceIntent();
}

class _TvImeCandidateChip extends StatelessWidget {
  const _TvImeCandidateChip({
    required this.keyId,
    required this.label,
    required this.colors,
    required this.focusNode,
    required this.onTap,
  });

  final String keyId;
  final String label;
  final ColorScheme colors;
  final FocusNode focusNode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TvPressWrapper(
      onShortPress: onTap,
      child: Material(
        color: FloraTokens.panelSecondary(colors),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FloraTokens.radiusTiny),
          side: BorderSide(
            color: FloraTokens.line(colors),
            width: FloraTokens.hairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey<String>(keyId),
          focusNode: focusNode,
          onTap: onTap,
          focusColor: colors.primary.withValues(alpha: 0.3),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: FloraTokens.sp3,
              vertical: FloraTokens.sp2,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: FloraTokens.fontContent,
                fontWeight: FontWeight.w600,
                color: colors.onSecondaryContainer,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 固定列数的等尺寸网格：每行使用完全相同的 [cellWidth] 与 [cellHeight]，
/// 最后一行不足列数时也用空白单元补齐宽度，绝不把剩余按键拉宽。
class _TvUniformGrid extends StatelessWidget {
  const _TvUniformGrid({
    required this.crossAxisCount,
    required this.cellHeight,
    required this.children,
    this.spacing = FloraTokens.sp1,
  });

  final int crossAxisCount;
  final double cellHeight;
  final double spacing;
  final List<Widget?> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 640.0;
        final raw =
            (maxWidth - spacing * (crossAxisCount - 1)) / crossAxisCount;
        final floored = raw.floorToDouble();
        final cellWidth = floored < 1 ? 1.0 : floored;
        final rowCount = (children.length / crossAxisCount).ceil();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (var row = 0; row < rowCount; row++) ...<Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var col = 0; col < crossAxisCount; col++) ...<Widget>[
                    if (col > 0) SizedBox(width: spacing),
                    SizedBox(
                      width: cellWidth,
                      height: cellHeight,
                      child: () {
                        final index = row * crossAxisCount + col;
                        if (index >= children.length) {
                          return const SizedBox.shrink();
                        }
                        return children[index] ?? const SizedBox.shrink();
                      }(),
                    ),
                  ],
                ],
              ),
              if (row != rowCount - 1) SizedBox(height: spacing),
            ],
          ],
        );
      },
    );
  }
}
