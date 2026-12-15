/// TV 搜索页的本地拼音输入引擎。
///
/// 边界说明（务必与调用方口径一致）：
/// * 这里不是完整的汉语拼音输入法，也不声称覆盖所有汉语字词。单字与多字候选
///   来自 `assets/dict/` 下的离线词典资产（由 `tools/build_tv_pinyin_dict.py`
///   从固定提交的 mozillazg/pinyin-data、mozillazg/phrase-pinyin-data 与
///   fxsjy/jieba 词频数据生成，均为 MIT 许可），只作为搜索辅助词库。
/// * 声母 + 韵母按普通话音节表校验，不是把所有声母和韵母做笛卡尔积；
///   不合法组合返回 null，键盘上会提示并拒绝。
/// * 没有命中本地离线词典时不会编造汉字，查询保持拼音原文（例如 `zhongguo`
///   在未选候选时就是 `zhongguo`），由原有搜索逻辑直接提交。
/// * 拼音使用 `v` 码表示 ü（lü -> lv，lüe -> lve），`üe/ün/üan` 的按键
///   展示为规范拼音，内部编码分别为 ue/vn/van。候选键统一把 ü 归一化为 v。
/// * 声母键补齐常用教学表（含 w，共 23 个），再追加「无声母」零声母键。
///   w 声母自身可拼 wa/wo/wai/wei/wan/wen/wang/weng/wu，不接受 w+uo；
///   不设置额外韵母键，也不做内部别名映射。
library;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

class TvImeKeySpec {
  final String code;
  final String label;

  const TvImeKeySpec({required this.code, required this.label});
}

abstract final class TvPinyinIme {
  /// 声母键：补齐常用教学表的 23 个声母（含 w），再追加「无声母」零声母键。
  /// 零声母键的 code 为空串，拼写时按 null 传给 [spell]，走原零声母规范表。
  static const List<TvImeKeySpec> initialKeys = [
    TvImeKeySpec(code: 'b', label: 'b'),
    TvImeKeySpec(code: 'p', label: 'p'),
    TvImeKeySpec(code: 'm', label: 'm'),
    TvImeKeySpec(code: 'f', label: 'f'),
    TvImeKeySpec(code: 'd', label: 'd'),
    TvImeKeySpec(code: 't', label: 't'),
    TvImeKeySpec(code: 'n', label: 'n'),
    TvImeKeySpec(code: 'l', label: 'l'),
    TvImeKeySpec(code: 'g', label: 'g'),
    TvImeKeySpec(code: 'k', label: 'k'),
    TvImeKeySpec(code: 'h', label: 'h'),
    TvImeKeySpec(code: 'j', label: 'j'),
    TvImeKeySpec(code: 'q', label: 'q'),
    TvImeKeySpec(code: 'x', label: 'x'),
    TvImeKeySpec(code: 'zh', label: 'zh'),
    TvImeKeySpec(code: 'ch', label: 'ch'),
    TvImeKeySpec(code: 'sh', label: 'sh'),
    TvImeKeySpec(code: 'r', label: 'r'),
    TvImeKeySpec(code: 'z', label: 'z'),
    TvImeKeySpec(code: 'c', label: 'c'),
    TvImeKeySpec(code: 's', label: 's'),
    TvImeKeySpec(code: 'y', label: 'y'),
    TvImeKeySpec(code: 'w', label: 'w'),
    TvImeKeySpec(code: '', label: '无声母'),
  ];

  /// 韵母键：在用户列出的韵母基础上补齐 uo/uai/iao/iong/er 与可编码
  /// ün/üan。普通拼音 39 韵母表里的 ê、-i（舌尖元音）是语音学概念，不设
  /// 无意义输入键。üe 展示为规范拼音，内部 code 仍保留 `ue`（兼容 `ue`
  /// 快捷映射）。
  static const List<TvImeKeySpec> finalKeys = [
    TvImeKeySpec(code: 'a', label: 'a'),
    TvImeKeySpec(code: 'o', label: 'o'),
    TvImeKeySpec(code: 'e', label: 'e'),
    TvImeKeySpec(code: 'i', label: 'i'),
    TvImeKeySpec(code: 'u', label: 'u'),
    TvImeKeySpec(code: 'v', label: 'ü'),
    TvImeKeySpec(code: 'ao', label: 'ao'),
    TvImeKeySpec(code: 'ou', label: 'ou'),
    TvImeKeySpec(code: 'iu', label: 'iu'),
    TvImeKeySpec(code: 'ie', label: 'ie'),
    TvImeKeySpec(code: 'ia', label: 'ia'),
    TvImeKeySpec(code: 'ian', label: 'ian'),
    TvImeKeySpec(code: 'iang', label: 'iang'),
    TvImeKeySpec(code: 'ue', label: 'üe'),
    TvImeKeySpec(code: 'ua', label: 'ua'),
    TvImeKeySpec(code: 'uan', label: 'uan'),
    TvImeKeySpec(code: 'uang', label: 'uang'),
    TvImeKeySpec(code: 'ai', label: 'ai'),
    TvImeKeySpec(code: 'ei', label: 'ei'),
    TvImeKeySpec(code: 'ui', label: 'ui'),
    TvImeKeySpec(code: 'an', label: 'an'),
    TvImeKeySpec(code: 'en', label: 'en'),
    TvImeKeySpec(code: 'in', label: 'in'),
    TvImeKeySpec(code: 'un', label: 'un'),
    TvImeKeySpec(code: 'ang', label: 'ang'),
    TvImeKeySpec(code: 'eng', label: 'eng'),
    TvImeKeySpec(code: 'ing', label: 'ing'),
    TvImeKeySpec(code: 'ong', label: 'ong'),
    // 用户清单里漏掉的常用复韵母与 ü 系列可编码韵母。
    TvImeKeySpec(code: 'uo', label: 'uo'),
    TvImeKeySpec(code: 'uai', label: 'uai'),
    TvImeKeySpec(code: 'iao', label: 'iao'),
    TvImeKeySpec(code: 'iong', label: 'iong'),
    TvImeKeySpec(code: 'er', label: 'er'),
    TvImeKeySpec(code: 'vn', label: 'ün'),
    TvImeKeySpec(code: 'van', label: 'üan'),
  ];

  /// 每个声母实际可拼的韵母（普通话合法音节表，故意不是全排列）。
  static const Map<String, Set<String>> _allowedFinals = {
    'b': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'ei',
      'en',
      'eng',
      'i',
      'ian',
      'iao',
      'ie',
      'in',
      'ing',
      'o',
      'u',
    },
    'p': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'ei',
      'en',
      'eng',
      'i',
      'ian',
      'iao',
      'ie',
      'in',
      'ing',
      'o',
      'ou',
      'u',
    },
    'm': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'en',
      'eng',
      'i',
      'ian',
      'iao',
      'ie',
      'in',
      'ing',
      'o',
      'ou',
      'u',
    },
    'f': {'a', 'an', 'ang', 'ei', 'en', 'eng', 'o', 'u'},
    'd': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'eng',
      'i',
      'ia',
      'ian',
      'iao',
      'ie',
      'ing',
      'iu',
      'ong',
      'ou',
      'u',
      'uan',
      'ui',
      'un',
      'uo',
    },
    't': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'eng',
      'i',
      'ian',
      'iao',
      'ie',
      'ing',
      'ong',
      'ou',
      'u',
      'uan',
      'ui',
      'un',
      'uo',
    },
    'n': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'en',
      'eng',
      'i',
      'ian',
      'iang',
      'iao',
      'ie',
      'in',
      'ing',
      'iu',
      'ong',
      'ou',
      'u',
      'uan',
      'uo',
      'v',
      'ue',
    },
    'l': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'eng',
      'i',
      'ia',
      'ian',
      'iang',
      'iao',
      'ie',
      'in',
      'ing',
      'iu',
      'ong',
      'ou',
      'u',
      'uan',
      'un',
      'uo',
      'v',
      'ue',
    },
    'g': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'en',
      'eng',
      'ong',
      'ou',
      'u',
      'ua',
      'uai',
      'uan',
      'uang',
      'ui',
      'un',
      'uo',
    },
    'k': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'en',
      'eng',
      'ong',
      'ou',
      'u',
      'ua',
      'uai',
      'uan',
      'uang',
      'ui',
      'un',
      'uo',
    },
    'h': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'en',
      'eng',
      'ong',
      'ou',
      'u',
      'ua',
      'uai',
      'uan',
      'uang',
      'ui',
      'un',
      'uo',
    },
    'j': {
      'i',
      'ia',
      'ian',
      'iang',
      'iao',
      'ie',
      'in',
      'ing',
      'iong',
      'iu',
      'u',
      'ue',
      'uan',
      'un',
      'v',
      'van',
      'vn',
    },
    'q': {
      'i',
      'ia',
      'ian',
      'iang',
      'iao',
      'ie',
      'in',
      'ing',
      'iong',
      'iu',
      'u',
      'ue',
      'uan',
      'un',
      'v',
      'van',
      'vn',
    },
    'x': {
      'i',
      'ia',
      'ian',
      'iang',
      'iao',
      'ie',
      'in',
      'ing',
      'iong',
      'iu',
      'u',
      'ue',
      'uan',
      'un',
      'v',
      'van',
      'vn',
    },
    'zh': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'en',
      'eng',
      'i',
      'ong',
      'ou',
      'u',
      'ua',
      'uai',
      'uan',
      'uang',
      'ui',
      'un',
      'uo',
    },
    'ch': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'en',
      'eng',
      'i',
      'ong',
      'ou',
      'u',
      'ua',
      'uai',
      'uan',
      'uang',
      'ui',
      'un',
      'uo',
    },
    'sh': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'en',
      'eng',
      'i',
      'ou',
      'u',
      'ua',
      'uai',
      'uan',
      'uang',
      'ui',
      'un',
      'uo',
    },
    'r': {
      'an',
      'ang',
      'ao',
      'e',
      'en',
      'eng',
      'i',
      'ong',
      'ou',
      'u',
      'ua',
      'uan',
      'ui',
      'un',
      'uo',
    },
    'z': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'ei',
      'en',
      'eng',
      'i',
      'ong',
      'ou',
      'u',
      'uan',
      'ui',
      'un',
      'uo',
    },
    'c': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'en',
      'eng',
      'i',
      'ong',
      'ou',
      'u',
      'uan',
      'ui',
      'un',
      'uo',
    },
    's': {
      'a',
      'ai',
      'an',
      'ang',
      'ao',
      'e',
      'en',
      'eng',
      'i',
      'ong',
      'ou',
      'u',
      'uan',
      'ui',
      'un',
      'uo',
    },
    'y': {
      'a',
      'an',
      'ang',
      'ao',
      'e',
      'i',
      'ia',
      'ian',
      'iang',
      'iao',
      'ie',
      'in',
      'ing',
      'iong',
      'iu',
      'o',
      'ong',
      'ou',
      'u',
      'ue',
      'uan',
      'un',
      'v',
      'van',
      'vn',
    },
    // w 声母按教学音节拼写；w+uo 会拼出 wuo，必须留给零声母 uo -> wo。
    'w': {'a', 'o', 'ai', 'ei', 'an', 'en', 'ang', 'eng', 'u'},
  };

  /// 零声母（直接按韵母键）在普通话拼写中的规范写法。
  static const Map<String, String> _zeroInitialSpelling = {
    'a': 'a',
    'o': 'o',
    'e': 'e',
    'ai': 'ai',
    'ei': 'ei',
    'ao': 'ao',
    'ou': 'ou',
    'an': 'an',
    'en': 'en',
    'ang': 'ang',
    'eng': 'eng',
    'er': 'er',
    'i': 'yi',
    'ia': 'ya',
    'ie': 'ye',
    'iao': 'yao',
    'iu': 'you',
    'ian': 'yan',
    'in': 'yin',
    'iang': 'yang',
    'ing': 'ying',
    'iong': 'yong',
    'u': 'wu',
    'ua': 'wa',
    'uo': 'wo',
    'uai': 'wai',
    'ui': 'wei',
    'uan': 'wan',
    'un': 'wen',
    'uang': 'wang',
    'v': 'yu',
    'ue': 'yue',
    'van': 'yuan',
    'vn': 'yun',
  };

  /// y 之后各韵母的规范写法（去掉与 y 重复的 i/ü 介音）。
  static const Map<String, String> _ySpelling = {
    'a': 'a',
    'an': 'an',
    'ang': 'ang',
    'ao': 'ao',
    'e': 'e',
    'i': 'i',
    'ia': 'a',
    'ian': 'an',
    'iang': 'ang',
    'iao': 'ao',
    'ie': 'e',
    'in': 'in',
    'ing': 'ing',
    'iong': 'ong',
    'iu': 'ou',
    'o': 'o',
    'ong': 'ong',
    'ou': 'ou',
    'u': 'u',
    'ue': 'ue',
    'uan': 'uan',
    'un': 'un',
    'v': 'u',
    'van': 'uan',
    'vn': 'un',
  };

  /// 把拼音归一化：去掉空白/分隔符、小写、ü -> v。
  static String normalize(String pinyin) {
    return pinyin
        .trim()
        .toLowerCase()
        .replaceAll('ü', 'v')
        .replaceAll("'", '')
        .replaceAll(' ', '');
  }

  /// 返回声母 + 韵母能拼出的规范音节；不合法组合返回 null。
  static String? spell(String? initial, String finalCode) {
    final fin = finalCode.trim().toLowerCase();
    final init = (initial ?? '').trim().toLowerCase();

    if (init.isEmpty) return _zeroInitialSpelling[fin];

    final allowed = _allowedFinals[init];
    if (allowed == null || !allowed.contains(fin)) return null;

    // j/q/x 后的 ü 省写为 u（ju/qu/xu/jue/que/xue/juan/...）。
    if (init == 'j' || init == 'q' || init == 'x') {
      return switch (fin) {
        'u' || 'v' => '${init}u',
        'ue' => '${init}ue',
        'uan' || 'van' => '${init}uan',
        'un' || 'vn' => '${init}un',
        _ => '$init$fin',
      };
    }

    if (init == 'y') {
      final rest = _ySpelling[fin];
      if (rest == null) return null;
      return 'y$rest';
    }

    // n/l 后保留 ü 的 v 码写法（nv/lv/nve/lve）。
    if (init == 'n' || init == 'l') {
      if (fin == 'v') return '${init}v';
      if (fin == 'ue') return '${init}ve';
      return '$init$fin';
    }

    return '$init$fin';
  }

  static bool isValidCombination(String? initial, String finalCode) =>
      spell(initial, finalCode) != null;

  /// 离线词典资产路径（pubspec.yaml 的 assets/dict/）。
  static const String charsAssetPath = 'assets/dict/tv_pinyin_chars.txt';
  static const String phrasesAssetPath = 'assets/dict/tv_pinyin_phrases.txt';

  static TvPinyinDictionary? _loadedDictionary;
  static Future<TvPinyinDictionary>? _rootBundleLoad;

  /// 已通过 [loadDictionary] 加载到内存的词典；未加载时为 null。
  static TvPinyinDictionary? get loadedDictionary => _loadedDictionary;

  /// 从资产异步加载离线词典。默认使用 rootBundle 并缓存 future；
  /// 传入自定义 [bundle] 时直接解析该 bundle。
  static Future<TvPinyinDictionary> loadDictionary({
    AssetBundle? bundle,
    bool reload = false,
  }) {
    if (bundle != null) return _load(bundle);
    if (!reload && _rootBundleLoad != null) return _rootBundleLoad!;
    final future = _load(rootBundle);
    _rootBundleLoad = future;
    future.then(
      (dictionary) {
        _loadedDictionary = dictionary;
      },
      onError: (_) {
        if (identical(_rootBundleLoad, future)) _rootBundleLoad = null;
      },
    );
    return future;
  }

  static Future<TvPinyinDictionary> _load(AssetBundle bundle) async {
    final contents = await Future.wait<String>([
      bundle.loadString(charsAssetPath),
      bundle.loadString(phrasesAssetPath),
    ]);
    return TvPinyinDictionary.parse(
      charData: contents[0],
      phraseData: contents[1],
    );
  }

  /// 本地词条总数（单字 + 多字，测试/诊断用），不代表完整词典。
  static int get localEntryCount =>
      (_loadedDictionary?.charEntryCount ?? 0) +
      (_loadedDictionary?.phraseEntryCount ?? 0);

  /// 兼容入口：查询已加载词典的候选（同步）。新代码请直接持有
  /// [TvPinyinDictionary] 并使用分页 API。
  static List<String> candidates(
    String composition, {
    int limit = 12,
    int offset = 0,
  }) =>
      _loadedDictionary?.candidates(
        composition,
        limit: limit,
        offset: offset,
      ) ??
      const <String>[];

  /// 查询是否存在某个拼音的本地候选（测试与诊断用）。
  static bool hasLocalEntry(String composition) =>
      _loadedDictionary?.hasCandidate(composition) ?? false;
}

/// 一条本地候选及其词频（越大越靠前；0 表示词频表未收录）。
class TvPinyinCandidate {
  final String text;
  final int frequency;

  const TvPinyinCandidate(this.text, this.frequency);

  @override
  String toString() => '$text($frequency)';
}

/// 单次候选分页结果。
class TvPinyinCandidatePage {
  final List<String> items;
  final int total;
  final int offset;

  const TvPinyinCandidatePage({
    required this.items,
    required this.total,
    required this.offset,
  });

  bool get hasMore => offset + items.length < total;
}

/// 离线单字 + 多字词典的内存索引，支持精确命中与按前缀命中、词频排序和分页。
class TvPinyinDictionary {
  TvPinyinDictionary._({
    required this._chars,
    required this._phrases,
    required this._sortedKeys,
    required this.charEntryCount,
    required this.phraseEntryCount,
  });

  static const int _maxRankedCacheEntries = 64;

  final Map<String, List<TvPinyinCandidate>> _chars;
  final Map<String, List<TvPinyinCandidate>> _phrases;
  final List<String> _sortedKeys;
  final Map<String, List<String>> _rankedCache = <String, List<String>>{};

  /// 单字「读音 -> 字」记录数。
  final int charEntryCount;

  /// 多字「读音 -> 词」记录数。
  final int phraseEntryCount;

  int get charPinyinKeyCount => _chars.length;
  int get phrasePinyinKeyCount => _phrases.length;
  int get pinyinKeyCount => _sortedKeys.length;

  /// 从生成的 TSV 文本解析（`#` 注释、三列：拼音、候选、词频）。
  static TvPinyinDictionary parse({
    required String charData,
    required String phraseData,
  }) {
    final chars = _parseRows(charData);
    final phrases = _parseRows(phraseData);
    final keys = <String>{...chars.keys, ...phrases.keys}.toList()..sort();
    final charCount = chars.values.fold<int>(
      0,
      (sum, list) => sum + list.length,
    );
    final phraseCount = phrases.values.fold<int>(
      0,
      (sum, list) => sum + list.length,
    );
    return TvPinyinDictionary._(
      chars: chars,
      phrases: phrases,
      sortedKeys: List<String>.unmodifiable(keys),
      charEntryCount: charCount,
      phraseEntryCount: phraseCount,
    );
  }

  static Map<String, List<TvPinyinCandidate>> _parseRows(String data) {
    final grouped = <String, Map<String, int>>{};
    for (final rawLine in data.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final columns = line.split('\t');
      if (columns.length < 3) continue;
      final key = TvPinyinIme.normalize(columns[0]);
      final text = columns[1].trim();
      if (key.isEmpty || text.isEmpty) continue;
      final frequency = int.tryParse(columns[2].trim()) ?? 0;
      final cell = grouped.putIfAbsent(key, () => <String, int>{});
      final previous = cell[text];
      if (previous == null || frequency > previous) {
        cell[text] = frequency;
      }
    }
    final result = <String, List<TvPinyinCandidate>>{};
    for (final entry in grouped.entries) {
      final list =
          entry.value.entries
              .map((row) => TvPinyinCandidate(row.key, row.value))
              .toList()
            ..sort((a, b) {
              final byFrequency = b.frequency.compareTo(a.frequency);
              if (byFrequency != 0) return byFrequency;
              return a.text.compareTo(b.text);
            });
      result[entry.key] = List<TvPinyinCandidate>.unmodifiable(list);
    }
    return result;
  }

  /// 按完整拼音返回候选：先精确命中单字、再精确命中多字词，最后是前缀命中
  /// （按词频降序）。同一候选去重；结果按顺序分页。
  TvPinyinCandidatePage page(
    String composition, {
    int limit = 12,
    int offset = 0,
  }) {
    final ranked = _ranked(composition);
    final safeOffset = offset < 0
        ? 0
        : (offset > ranked.length ? ranked.length : offset);
    final safeLimit = limit < 0 ? 0 : limit;
    final end = safeOffset + safeLimit < ranked.length
        ? safeOffset + safeLimit
        : ranked.length;
    return TvPinyinCandidatePage(
      items: end <= safeOffset
          ? const <String>[]
          : List<String>.unmodifiable(ranked.sublist(safeOffset, end)),
      total: ranked.length,
      offset: safeOffset,
    );
  }

  /// 分页候选的便捷访问。
  List<String> candidates(
    String composition, {
    int limit = 12,
    int offset = 0,
  }) => page(composition, limit: limit, offset: offset).items;

  /// 当前输入（精确 + 前缀）可命中的候选总数。
  int candidateCount(String composition) => _ranked(composition).length;

  bool hasCandidate(String composition) => _ranked(composition).isNotEmpty;

  List<String> _ranked(String composition) {
    final key = TvPinyinIme.normalize(composition);
    if (key.isEmpty) return const <String>[];
    final cached = _rankedCache[key];
    if (cached != null) return cached;

    final result = <String>[];
    final seen = <String>{};
    void addCandidates(Iterable<TvPinyinCandidate> values) {
      for (final value in values) {
        if (seen.add(value.text)) result.add(value.text);
      }
    }

    addCandidates(_chars[key] ?? const <TvPinyinCandidate>[]);
    addCandidates(_phrases[key] ?? const <TvPinyinCandidate>[]);

    final prefixMatches = <TvPinyinCandidate>[];
    var index = _lowerBound(key);
    while (index < _sortedKeys.length && _sortedKeys[index].startsWith(key)) {
      final candidateKey = _sortedKeys[index];
      if (candidateKey != key) {
        prefixMatches
          ..addAll(_chars[candidateKey] ?? const <TvPinyinCandidate>[])
          ..addAll(_phrases[candidateKey] ?? const <TvPinyinCandidate>[]);
      }
      index++;
    }
    if (prefixMatches.isNotEmpty) {
      prefixMatches.sort((a, b) {
        final byFrequency = b.frequency.compareTo(a.frequency);
        if (byFrequency != 0) return byFrequency;
        final byLength = a.text.length.compareTo(b.text.length);
        if (byLength != 0) return byLength;
        return a.text.compareTo(b.text);
      });
      addCandidates(prefixMatches);
    }

    if (_rankedCache.length >= _maxRankedCacheEntries) {
      _rankedCache.clear();
    }
    final unmodifiable = List<String>.unmodifiable(result);
    _rankedCache[key] = unmodifiable;
    return unmodifiable;
  }

  int _lowerBound(String key) {
    var low = 0;
    var high = _sortedKeys.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_sortedKeys[mid].compareTo(key) < 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }
}
