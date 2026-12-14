/// TV 搜索页的本地拼音输入引擎。
///
/// 边界说明（务必与调用方口径一致）：
/// * 这里不是完整的汉语拼音输入法。仓库本身没有任何拼音/汉字词典依赖，
///   本文件只内置一份很小的常用字词表，用来做候选演示与常用搜索词转换。
/// * 声母 + 韵母按普通话合法音节表校验，不是把所有声母和韵母做笛卡尔积；
///   不合法组合返回 null，键盘上会提示并拒绝。
/// * 没有命中本地词表时不会编造汉字，查询保持拼音原文（例如 `zhongguo`
///   在未选候选时就是 `zhongguo`），由原有搜索逻辑直接提交。
/// * 拼音使用 `v` 码表示 ü（lü -> lv，lüe -> lve），`üe/ün/üan` 的按键
///   展示为规范拼音，内部编码分别为 ue/vn/van。候选键统一把 ü 归一化为 v。
/// * 声母键补齐常用教学表（含 w，共 23 个）；零声母 ueng 映射为 weng，
///   w 声母自身可拼 wa/wo/wai/wei/wan/wen/wang/weng/wu，不接受 w+uo。
library;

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

  /// 韵母键：在用户列出的韵母基础上补齐 uo/uai/iao/iong/er、ueng 与可编码
  /// ün/üan。普通拼音 39 韵母表里的 ê、-i（舌尖元音）是语音学概念，不设
  /// 无意义输入键。üe 展示为规范拼音，内部 code 仍保留 `ue`（兼容 `ue`
  /// 快捷映射）；ueng 仅用于零声母（映射为 weng），不参与普通声母拼写。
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
    // 仅零声母可拼：ueng -> weng；任何普通声母 + ueng 均按非法处理。
    TvImeKeySpec(code: 'ueng', label: 'ueng'),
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
    'ueng': 'weng',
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

  /// 本地小型常用字词表（故意不是完整词典）。
  ///
  /// 单音节行：`拼音 候选字...`（第二个字段里的每个汉字都是一个候选）。
  static const String _charData = '''
a 啊阿
ai 爱哎矮碍艾
an 安按案暗岸
ang 昂
ao 奥澳熬傲袄
ba 吧把八爸巴拔罢
bai 白百摆败拜柏
ban 半办班般版板搬伴
bang 帮棒榜绑傍磅
bao 包报宝抱暴爆薄饱保堡
bei 被北备背杯贝倍悲卑碑
ben 本笨奔
beng 崩绷泵蹦
bi 比必笔币闭避鼻彼逼碧壁毕
bian 边变便编遍辩辨鞭扁
biao 表标彪镖
bie 别憋瘪
bin 宾滨彬斌
bing 并病兵冰饼屏丙柄
bo 波播博伯薄泊玻剥拨脖搏勃
bu 不部步补布捕卜怖簿
ca 擦
cai 才采菜彩猜财裁材踩
can 参餐残惨灿蚕惭
cang 藏仓苍舱
cao 草操槽曹
ce 测策侧册厕
ceng 层曾蹭
cha 查插茶差叉察岔刹
chai 拆柴
chan 产缠蝉禅馋铲颤搀
chang 长常场唱厂尝偿肠畅倡昌
chao 超朝潮炒抄吵巢钞
che 车彻撤扯澈
chen 陈沉晨尘臣趁衬称辰
cheng 成城程称乘承诚盛撑呈惩澄橙
chi 吃持迟池尺赤齿翅斥痴驰耻
chong 重冲充虫崇宠
chou 抽愁丑臭仇筹酬稠绸
chu 出处初除楚础触厨储畜锄雏
chuan 传穿船川串喘
chuang 床窗创闯疮
chui 吹垂锤炊捶
chun 春纯唇蠢醇
chuo 戳绰辍
ci 次此词辞刺磁瓷慈雌赐
cong 从聪葱丛匆
cou 凑
cu 粗醋促簇
cuan 窜篡攒
cui 催脆翠崔摧粹
cun 存村寸忖
cuo 错措挫搓撮磋
da 大打达答搭哒
dai 带代待戴袋贷呆逮歹怠
dan 但单弹蛋担淡丹胆旦诞耽
dang 当党挡档荡铛
dao 到道导倒岛刀盗稻悼蹈捣
de 的得德
dei 得
deng 等灯登邓凳瞪蹬澄
di 地第低底敌弟递帝蒂笛堤滴迪抵缔
dia 嗲
dian 点电店典殿垫颠淀奠惦碘
diao 掉调钓吊雕刁叼碉貂
die 爹跌叠蝶碟谍迭
ding 定顶订丁钉盯鼎叮锭
diu 丢
dong 动东冬懂洞董栋冻咚
dou 都斗豆逗抖陡兜窦痘
du 都读度独毒赌堵杜肚渡督镀妒嘟
duan 段短断端锻缎
dui 对队堆兑
dun 顿盾蹲吨敦墩钝遁炖
duo 多朵躲夺堕舵剁垛惰跺
e 饿恶额鹅俄哦娥峨讹扼遏鄂
ei 诶
en 恩嗯摁
er 二儿而耳尔饵洱贰
fa 发法罚阀乏伐筏
fan 反饭翻烦凡范犯返贩番帆繁
fang 方放房防访仿芳坊妨纺
fei 飞非费肥废肺菲沸匪
fen 分份粉芬吩纷坟奋愤粪氛
feng 风封峰丰疯锋蜂逢缝凤奉讽
fo 佛
fou 否
fu 服复父负付副富夫福幅扶浮符附妇腐辅府俯斧傅缚敷
ga 嘎尬
gai 该改盖概钙丐溉
gan 干感敢赶甘肝杆秆赣尴橄
gang 刚钢岗港缸纲肛杠
gao 高告搞稿糕膏
ge 个各哥歌格隔割革阁葛戈鸽胳搁
gei 给
gen 跟根
geng 更耕梗耿庚羹埂
gong 工公供共功攻宫弓恭躬巩拱贡
gou 狗够沟构购勾钩苟垢
gu 古故鼓股姑孤估骨谷顾固雇菇辜咕
gua 挂瓜刮寡剐褂
guai 怪乖拐
guan 关管官观馆冠惯贯罐灌棺
guang 光广逛
gui 贵鬼归规轨柜桂跪龟硅闺瑰诡
gun 滚棍
guo 国过果锅郭裹
ha 哈蛤
hai 还海害孩嗨骇亥
han 汉喊含寒汗韩函罕翰悍焊憾涵憨
hang 行航杭夯
hao 好号豪毫耗浩嚎壕皓昊郝
he 和合河何核喝贺荷盒呵赫鹤褐禾
hei 黑嘿
hen 很恨痕狠
heng 横恒衡哼亨
hong 红洪宏哄轰虹鸿烘弘
hou 后候厚猴喉吼侯
hu 湖户呼互护虎胡忽壶狐糊沪葫蝴瑚
hua 话花化画华滑划哗猾桦
huai 坏怀淮徊踝
huan 还换欢环缓唤患幻焕痪宦桓
huang 黄皇慌荒谎晃煌凰惶蝗簧恍幌
hui 会回毁慧汇挥灰辉惠绘恢悔贿讳徽
hun 混婚昏魂浑馄荤
huo 或活火货获伙祸惑霍豁
ji 机及级计记技际基集急积极济既继纪鸡击奇激吉籍疾辑忌寂祭寄季剂迹姬讥
jia 家加假价架佳甲夹嘉嫁驾稼贾颊迦
jian 见间建件简减捡检剑健渐监坚尖肩艰兼煎拣荐贱溅践鉴键箭舰涧柬茧碱
jiang 将讲江奖降酱疆姜僵浆匠蒋桨巷
jiao 教叫交角脚觉焦娇骄郊浇胶椒蕉狡饺矫搅缴侥剿
jie 接解节界结街借姐介届戒皆阶揭杰洁截捷劫竭芥诫藉
jin 进近今金尽紧仅禁劲浸锦谨晋津筋斤襟
jing 经京精静境竟井景警镜敬净惊睛晶鲸荆兢径竞靖
jiong 窘炯迥
jiu 就九久酒旧究救纠揪灸韭臼咎疚舅
ju 局举句具剧居据巨拒距聚俱菊橘驹鞠咀沮炬锯踞拘
juan 卷捐倦圈娟绢眷鹃涓
jue 觉决绝掘诀爵嚼倔抉崛厥蕨
jun 军均君俊菌郡峻骏竣钧
ka 卡咖喀咔咯
kai 开凯慨楷揩铠
kan 看刊砍堪勘坎侃瞰
kang 抗康扛炕慷糠亢
kao 考靠烤拷铐犒
ke 可科刻课客颗克咳壳渴柯棵磕苛坷恪嗑瞌蝌
ken 肯啃恳垦
keng 坑吭铿
kong 空控孔恐
kou 口扣抠寇叩蔻
ku 苦哭库酷裤枯窟骷
kua 跨夸垮挎胯
kuai 快块筷脍侩
kuan 款宽髋
kuang 况狂矿框筐眶旷匡
kui 亏愧溃馈窥葵奎魁傀
kun 困昆捆坤鲲琨
kuo 扩阔括廓
la 拉啦辣蜡腊喇垃
lai 来赖莱睐癞
lan 蓝兰懒烂览缆揽栏拦篮岚澜婪滥
lang 浪郎狼朗廊琅榔螂
lao 老劳牢捞唠姥涝烙酪
le 了乐勒肋
lei 类累雷泪蕾磊擂垒儡
leng 冷愣棱楞
li 里理力立利例离李礼丽历励黎粒莉梨犁璃狸厘漓俐痢沥雳栗吏隶砾鲤
lia 俩
lian 连联脸练恋链莲廉怜帘敛炼涟
liang 量两亮良凉梁粮辆谅晾
liao 了料聊疗辽寥僚撩缭燎镣潦廖
lie 列烈裂劣猎咧冽
lin 林临邻淋琳霖鳞麟凛吝赁拎
ling 领令另零灵铃岭龄凌菱陵绫苓伶玲聆羚
liu 流六留刘柳溜琉硫馏榴瘤遛
long 龙隆笼聋拢珑垄咙窿
lou 楼漏露搂喽篓陋瘘
lu 路录陆露鹿炉卢鲁卤碌禄麓泸芦庐鲈撸噜赂
luan 乱卵峦挛孪鸾銮
lun 论轮伦仑沦纶抡
luo 落罗洛络骆锣萝逻裸螺骡摞
lv 绿律旅虑率驴吕铝屡履缕侣
lve 略掠
ma 吗妈马码嘛麻骂玛蚂
mai 买卖迈麦埋脉霾
man 满慢漫曼蛮馒瞒蔓谩
mang 忙盲茫芒莽氓蟒
mao 毛猫冒帽贸矛茅锚茂貌卯铆
me 么
mei 没美每妹梅眉媒煤霉枚玫魅昧媚酶镁
men 们门闷扪
meng 梦猛蒙盟萌孟朦檬懵锰
mi 米密迷秘蜜谜弥眯靡觅幂泌咪糜谧
mian 面棉眠免勉缅冕绵腼娩
miao 秒妙苗描瞄渺庙喵藐缈
mie 灭蔑咩
min 民敏闽皿悯抿泯
ming 名明命鸣铭冥茗溟瞑
miu 谬
mo 摸磨模魔末墨默莫膜漠寞陌沫抹茉摩馍蘑
mou 某谋眸牟哞缪
mu 母木目幕慕牧墓暮穆睦亩姆拇牡募
na 那拿哪纳呐钠娜捺
nai 奶耐乃奈氖萘
nan 难南男楠喃腩
nang 囊囔
nao 闹脑恼挠瑙孬淖
ne 呢哪讷
nei 内哪馁
nen 嫩恁
neng 能
ni 你尼泥逆腻匿拟妮霓倪溺睨
nian 年念粘碾撵捻廿蔫
niang 娘酿
niao 鸟尿袅溺
nie 捏聂孽涅镍啮镊颞
nin 您
ning 宁凝拧佞咛狞柠
niu 牛扭纽钮拗妞忸
nong 农弄浓脓侬哝
nou 耨
nu 怒努奴弩驽
nuan 暖
nuo 诺挪懦糯傩
nv 女钕
nve 虐疟
o 哦喔
ou 欧偶呕殴鸥藕沤怄
pa 怕爬趴帕啪耙
pai 排拍派牌徘湃俳
pan 盘判盼攀潘畔蟠磐
pang 旁胖庞膀螃乓滂
pao 跑泡炮抛袍刨咆疱
pei 配陪培赔佩呸胚沛裴
pen 喷盆
peng 朋碰捧棚蓬膨彭鹏烹砰澎篷抨
pi 批皮匹屁披劈疲脾啤僻譬辟丕毗琵癖媲
pian 片偏篇骗扁翩
piao 票飘漂瓢瞟嫖缥
pie 撇瞥
pin 品贫拼频聘嫔颦
ping 平评瓶凭屏萍苹乒坪
po 破坡婆迫泼颇魄珀粕叵
pou 剖
pu 普铺浦朴谱扑仆葡蒲瀑曝圃璞
qi 起其气期七器奇齐骑妻旗企启弃乞契泣祈棋歧崎脐淇骐鳍麒绮杞憩迄
qia 恰卡掐洽
qian 前钱千签浅欠牵铅谦迁潜歉遣谴嵌纤乾黔虔
qiang 强抢枪墙腔呛羌蔷
qiao 桥巧敲翘悄瞧乔侨峭俏窍撬锹鞘憔樵
qie 且切怯窃茄惬妾挈锲
qin 亲勤琴秦侵寝钦禽芹沁擒噙衾
qing 请情清轻青庆晴倾氢卿擎氰磬罄顷
qiong 穷琼穹邛
qiu 求球秋丘邱囚泅酋裘虬楸鳅
qu 去区取曲趣屈驱躯渠娶趋蛆瞿衢觑祛蛐
quan 全权圈劝泉拳犬券痊诠蜷颧荃铨
que 却确缺雀鹊阙瘸炔榷
qun 群裙逡
ran 然染燃冉苒髯
rang 让嚷壤攘瓤
rao 绕扰饶娆
re 热惹喏
ren 人认任忍仁刃韧妊纫饪稔
reng 仍扔
ri 日
rong 容荣融绒溶熔茸蓉冗榕戎嵘
rou 肉柔揉蹂鞣糅
ru 如入乳儒辱汝茹蠕孺褥濡
ruan 软阮
rui 锐瑞蕊睿芮蚋
run 润闰
ruo 若弱偌
sa 撒洒萨飒卅
sai 赛塞腮鳃
san 三散伞叁
sang 丧桑嗓
sao 扫嫂骚搔臊缫
se 色涩瑟塞啬
sen 森
seng 僧
sha 杀沙啥傻纱砂刹霎煞莎裟鲨
shai 晒筛
shan 山善闪删衫扇珊煽擅膳赡鳝汕讪杉苫姗
shang 上商伤赏尚裳晌墒
shao 少烧稍绍哨勺梢捎芍韶邵
she 社设射舍蛇涉摄舌赦慑奢赊麝
shei 谁
shen 身深神什甚申审伸慎渗肾婶绅呻娠莘蜃
sheng 生声省胜升圣剩盛牲绳笙甥晟
shi 是时事十实市师世试视室失始施识石势适史式士示食诗湿释饰氏尸拾似驶矢屎恃噬逝嗜誓仕柿
shou 手受首收瘦兽寿售授守狩绶
shu 书数树术输属熟叔舒疏蔬梳淑赎孰塾暑署薯曙蜀鼠束述竖恕墅漱戍
shua 刷耍唰
shuai 帅摔甩衰蟀
shuan 栓拴涮
shuang 双爽霜孀
shui 水谁睡税
shun 顺瞬吮舜
shuo 说硕朔烁铄妁
si 四思死丝寺似私司斯撕嘶伺嗣肆饲巳祀泗驷
song 送松宋颂怂耸讼诵淞嵩
sou 搜艘嗖馊叟擞嗽
su 素速苏诉宿俗塑肃酥粟溯夙簌
suan 算酸蒜
sui 岁随虽碎遂髓穗隋绥隧祟睢
sun 孙损笋榫隼
suo 所缩锁索唆梭蓑嗦琐唢
ta 他她它塔踏塌榻蹋遢挞拓嗒
tai 太台态抬胎泰苔汰钛酞肽
tan 谈探坦滩贪摊弹叹碳潭谭痰檀昙袒毯
tang 堂糖汤躺唐烫趟塘膛螳棠搪倘淌
tao 套逃讨桃涛淘陶掏滔萄韬饕
te 特忑忒
teng 疼腾藤誊滕
ti 体提题替梯踢剃剔啼蹄涕屉惕堤缇
tian 天田甜添填舔恬腆畋
tiao 条跳挑调迢眺窕龆蜩
tie 铁贴帖餮
ting 听停庭挺厅亭艇廷蜓霆汀烃町
tong 同通统痛童铜筒桶桐瞳彤捅恸侗佟峒
tou 头投偷透骰
tu 图土突途徒吐涂兔秃凸屠荼
tuan 团湍疃
tui 推退腿颓褪蜕
tun 吞屯臀囤豚饨
tuo 托脱拖驼妥拓唾椭陀驮鸵坨沱
wa 挖瓦娃蛙洼哇袜娲
wai 外歪崴
wan 完万晚玩弯湾碗挽顽婉腕皖宛烷蜿惋
wang 网王望往忘旺亡汪妄枉惘魍
wei 为位未委维微危味卫尾伟围违谓唯威慰胃魏喂苇帷惟萎畏蔚纬尉
wen 问文闻稳温吻纹蚊瘟紊刎雯
weng 翁嗡瓮
wo 我窝握卧沃蜗涡挝斡幄倭
wu 无五物务武舞午误悟屋乌污吴吾雾恶伍侮捂坞晤梧蜈婺骛
xi 西系喜细习戏息希吸洗席稀熄惜溪锡熙牺曦禧嬉隙犀汐徙玺铣
xia 下夏峡虾吓瞎辖匣侠霞暇瑕遐狎黠
xian 现先线县险鲜显限献闲贤弦嫌陷掀仙咸衔腺舷涎娴羡霰
xiang 想向相象项香乡详响享箱湘巷橡翔厢镶襄飨饷
xiao 小笑校消销晓孝效萧肖哮啸宵霄硝逍嚣淆筱骁枭
xie 些写谢鞋斜协携泄卸屑械泻邪胁谐偕挟懈蟹榭邂亵撷
xin 新心信欣辛薪芯锌馨鑫衅忻昕歆
xing 行性形星兴姓型醒幸杏腥刑邢猩惺悻荇
xiong 兄胸雄熊凶匈汹芎
xiu 修秀休袖绣锈羞朽嗅溴馐貅
xu 需许续序须虚徐蓄叙绪恤旭吁嘘墟戌胥婿絮煦酗诩溆
xuan 选宣悬旋玄喧轩眩炫渲萱暄璇漩绚铉
xue 学雪血穴削靴薛鳕谑
xun 寻训迅讯巡询循旬熏勋逊殉汛驯徇巽荀醺
ya 呀压牙鸭亚雅芽崖押哑讶衙蚜伢娅
yan 眼严言演验烟盐研延沿炎颜岩掩厌宴燕艳雁焰咽阉焉嫣檐衍堰砚谚赝胭腌
yang 样阳养洋央扬羊杨仰氧痒漾秧殃鸯佯徉疡烊
yao 要药咬摇腰邀遥谣耀尧姚窑吆妖钥夭曜肴窈鹞
ye 也业夜叶爷野页液冶噎耶椰腋曳揶谒邺
yi 一以已意义易医衣依移仪宜疑遗艺亿忆议异译益溢翼毅抑疫役逸亦裔臆邑怡姨胰沂诒驿绎弈奕熠羿翊贻矣漪
yin 因音印引银饮阴隐姻吟殷尹淫寅茵荫蚓垠氤铟瘾胤
ying 应影英营迎赢硬映盈鹰婴樱蝇莹萤萦楹瀛鹦膺莺瑛缨郢颖
yo 哟唷
yong 用永拥勇涌泳庸佣雍咏蛹甬痈恿慵壅邕镛
you 有又由游油友右优邮犹悠幼诱忧幽鱿釉柚疣铀莜
yu 与于语雨鱼遇玉余预育域欲愈狱御渔娱裕寓喻誉浴宇羽郁吁迂淤盂榆虞愚舆腴逾愉渝瑜芋妤昱煜毓钰鹬鬻
yuan 元原远院员园圆愿源缘援冤鸳渊猿垣袁辕媛怨苑瑗
yue 月越乐约跃阅悦岳粤曰钺樾
yun 云运员允匀孕韵晕陨耘纭昀筠酝蕴熨氲恽
za 杂咋砸匝咂
zai 在再载灾栽宰崽哉
zan 咱赞暂攒簪昝
zang 脏葬藏臧
zao 早造遭糟燥躁噪澡灶皂凿枣蚤藻
ze 则责泽择咋啧仄
zei 贼
zen 怎
zeng 增曾赠憎综锃甑
zha 扎炸渣闸眨榨诈乍札轧铡拃喳
zhai 摘窄债宅斋寨翟
zhan 战站展占沾粘斩盏崭栈绽湛蘸瞻毡辗
zhang 长张章涨掌账仗障丈帐胀彰樟漳蟑獐璋瘴
zhao 找照招着朝罩兆赵召昭沼肇诏钊
zhe 这着者折哲浙遮辙蔗蛰谪褶蜇鹧
zhei 这
zhen 真阵针镇振诊震珍贞侦枕疹帧斟甄榛箴臻圳缜
zheng 正争整证政征蒸挣睁症郑筝铮拯诤峥狰
zhi 只之知直制指治支至质志智致织职值执植殖止纸址旨芝枝肢脂汁侄秩掷窒帜滞痔炙稚峙挚痣咫芷祉栉桎
zhong 中重种众钟终忠肿仲衷盅冢踵
zhou 周州洲舟轴皱昼骤宙粥肘帚咒纣绉胄妯
zhu 主住注助著猪竹筑逐株珠朱诸驻烛嘱祝铸柱煮蛛拄贮蛀伫竺渚楮褚
zhua 抓爪
zhuai 拽
zhuan 转专赚砖传撰篆馔颛
zhuang 装状庄撞壮妆桩幢僮
zhui 追坠缀锥赘椎隹惴缒
zhun 准谆肫
zhuo 桌捉着卓浊啄琢灼拙茁酌镯擢濯倬诼
zi 自字子资紫姿咨滋仔籽梓兹吱孜淄缁恣渍眦姊
zong 总宗纵踪综棕粽鬃偬
zou 走奏揍邹诹陬驺
zu 组足族祖租阻卒诅俎镞
zuan 钻纂攥缵
zui 最嘴醉罪蕞
zun 尊遵樽撙
zuo 做作左座坐昨佐唑柞阼祚酢
''';

  /// 多音节常用搜索词/短语（覆盖有限，仅作本地候选）。
  static const String _wordData = '''
zhongguo 中国
zhongwen 中文
zhongyang 中央
zhongxin 中心
zhongxue 中学
renmin 人民
gongheguo 共和国
beijing 北京
shanghai 上海
guangzhou 广州
shenzhen 深圳
hangzhou 杭州
chengdu 成都
nanjing 南京
wuhan 武汉
chongqing 重庆
tianjin 天津
suzhou 苏州
women 我们
nimen 你们
tamen 他们 她们 它们
ziji 自己
shenme 什么
zenme 怎么
weishenme 为什么
keyi 可以
meiyou 没有
pengyou 朋友
laoshi 老师
xuesheng 学生
xuexiao 学校
tongxue 同学
gongzuo 工作
shenghuo 生活
shijie 世界
guojia 国家
shehui 社会
jingji 经济
keji 科技
wenhua 文化
lishi 历史
dili 地理
huaxue 化学
wuli 物理
shuxue 数学
yuwen 语文
yingyu 英语
yinyue 音乐
dianying 电影
dianshiju 电视剧
dongman 动漫
fanju 番剧
youxi 游戏
zongyi 综艺
meishi 美食
lvyou 旅游
shuma 数码
qiche 汽车
tiyu 体育
lanqiu 篮球
zuqiu 足球
wangqiu 网球
yumaoqiu 羽毛球
pingpangqiu 乒乓球
jiankang 健康
yangsheng 养生
jianfei 减肥
jianshen 健身
wudao 舞蹈
huihua 绘画
sheying 摄影
shouji 手机
diannao 电脑
xiangji 相机
erji 耳机
jianpan 键盘
shubiao 鼠标
xianshiqi 显示器
pingban 平板
pingguo 苹果
huawei 华为
xiaomi 小米
weiruan 微软
guge 谷歌
tesila 特斯拉
biyadi 比亚迪
rexue 热血
donghua 动画
manhua 漫画
xiaoshuo 小说
yingshi 影视
zonghe 综合
zixun 资讯
youmo 幽默
shishang 时尚
lvse 绿色
lvshi 律师
lvxing 旅行
nvhai 女孩
nvsheng 女生
nannv 男女
nver 女儿
nihao 你好
xiexie 谢谢
zaijian 再见
duibuqi 对不起
meiguanxi 没关系
qingwen 请问
zaoshanghao 早上好
wanshanghao 晚上好
shengrikuaile 生日快乐
xinniankuaile 新年快乐
wangzhe 王者
rongyao 荣耀
yuanshen 原神
benghuai 崩坏
xingqiongtiedao 星穹铁道
zhoujielun 周杰伦
linjunjie 林俊杰
dengziqi 邓紫棋
liudehua 刘德华
zhangxueyou 张学友
wanglihong 王力宏
chenyixun 陈奕迅
maobuyi 毛不易
bilibili 哔哩哔哩
rengongzhineng 人工智能
jiqixuexi 机器学习
biancheng 编程
jiaocheng 教程
kaifang 开放
kaoyan 考研
gaokao 高考
zhongkao 中考
xiaoxue 小学
chuzhong 初中
gaozhong 高中
daxue 大学
xuexi 学习
zhishi 知识
kepu 科普
xinwen 新闻
caijing 财经
gupiao 股票
jijin 基金
wodeshijie 我的世界
hepingjingying 和平精英
yingxionglianmeng 英雄联盟
diwurenge 第五人格
danzaipaidui 蛋仔派对
mingrifangzhou 明日方舟
guduyaogun 孤独摇滚
jinjidejuren 进击的巨人
guimiezhiren 鬼灭之刃
jiandieguojiajia 间谍过家家
zhoushuhuizhan 咒术回战
haizeiwang 海贼王
huoyingrenzhe 火影忍者
longzhu 龙珠
mingzhentankenan 名侦探柯南
duolaameng 哆啦A梦
qianyuqianxun 千与千寻
lingyazhilv 铃芽之旅
tianqizhizi 天气之子
nidemingzi 你的名字
santi 三体
liulangdiqiu 流浪地球
nezha 哪吒
xiyouji 西游记
hongloumeng 红楼梦
sanguoyanyi 三国演义
shuihuzhuan 水浒传
libai 李白
dufu 杜甫
sushi 苏轼
luxun 鲁迅
moyan 莫言
''';

  static final Map<String, List<String>> _dictionary = _buildDictionary();

  static Map<String, List<String>> _buildDictionary() {
    final result = <String, List<String>>{};
    void add(String pinyin, Iterable<String> candidates) {
      final key = normalize(pinyin);
      if (key.isEmpty) return;
      final list = result.putIfAbsent(key, () => <String>[]);
      for (final candidate in candidates) {
        if (candidate.isNotEmpty && !list.contains(candidate)) {
          list.add(candidate);
        }
      }
    }

    for (final rawLine in _charData.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tokens = line.split(RegExp(r'\s+'));
      if (tokens.length < 2) continue;
      add(tokens[0], tokens[1].runes.map(String.fromCharCode));
    }
    for (final rawLine in _wordData.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tokens = line.split(RegExp(r'\s+'));
      if (tokens.length < 2) continue;
      add(tokens[0], tokens.skip(1));
    }
    return result;
  }

  /// 本地词表规模，仅用于测试/报告口径，不代表完整词典。
  static int get localEntryCount => _dictionary.length;

  /// 按完整拼音查本地候选：先精确命中，再按前缀命中（便于 zh -> 中国/中文）。
  static List<String> candidates(String composition, {int limit = 12}) {
    final key = normalize(composition);
    if (key.isEmpty) return const <String>[];

    final result = <String>[];
    void addAll(Iterable<String> values) {
      for (final value in values) {
        if (result.length >= limit) return;
        if (!result.contains(value)) result.add(value);
      }
    }

    final exact = _dictionary[key];
    if (exact != null) addAll(exact);

    if (result.length < limit) {
      for (final entry in _dictionary.entries) {
        if (entry.key == key) continue;
        if (entry.key.startsWith(key)) {
          addAll(entry.value);
          if (result.length >= limit) break;
        }
      }
    }
    return result;
  }

  /// 查询是否存在某个拼音的本地候选（测试与诊断用）。
  static bool hasLocalEntry(String composition) =>
      _dictionary.containsKey(normalize(composition));
}
