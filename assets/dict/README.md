# TV 搜索离线拼音词典

`tv_pinyin_chars.txt` 和 `tv_pinyin_phrases.txt` 是 TV 搜索页拼音键盘使用的离线候选词库，由
[`tools/build_tv_pinyin_dict.py`](../../tools/build_tv_pinyin_dict.py) 从固定提交的公开数据转换生成，
**不要手改生成文件**。它们是搜索辅助词库，不是完整汉语输入法词典，也不保证覆盖所有汉语字词或所有读音。

## 数据来源与许可

| 用途 | 仓库 | 固定提交 | 原文件 | 许可 |
| --- | --- | --- | --- | --- |
| 单字读音 | [mozillazg/pinyin-data](https://github.com/mozillazg/pinyin-data) | `5294a278fbb187bd8fe966b7e83151e0416f22b3` | `pinyin.txt` | MIT，见 [`pinyin-data-MIT.txt`](../licenses/pinyin-data-MIT.txt) |
| 多字词语读音 | [mozillazg/phrase-pinyin-data](https://github.com/mozillazg/phrase-pinyin-data) | `99b9fa87503f6598c94dd7c083c170b71675410b` | `pinyin.txt` | MIT，见 [`phrase-pinyin-data-MIT.txt`](../licenses/phrase-pinyin-data-MIT.txt) |
| 词频排序 | [fxsjy/jieba](https://github.com/fxsjy/jieba) | `67fa2e36e72f69d9134b8a1037b83fbb070b9775` | `jieba/dict.txt` | MIT，见 [`jieba-MIT.txt`](../licenses/jieba-MIT.txt) |

输入文件 SHA-256（构建脚本会强制校验）：

- `pinyin-data/pinyin.txt`: `5242bb4fb1efe352a9eeda8276c00cb6a503560f2c4a579382e9e2691e9846dc`
- `phrase-pinyin-data/pinyin.txt`: `8dc18f4d07772759d8a96ca3a0882d5aa8b5db012fe654c71ed5e48a6a457aa8`
- `jieba/jieba/dict.txt`: `7197c3211ddd98962b036cdf40324d1ea2bfaa12bd028e68faa70111a88e12a8`

## 转换规则

- 拼音统一转成小写 ASCII 无调拼音，`ü` 写作 `v`（`lǜe` → `lve`、`nǚ` → `nv`），
  与键盘 `v` 码一致；单字的一个字多个读音分别建条目，多字词按 `phrase-pinyin-data`
  每个汉字的读音拼接成一个查询键（如 `中国` → `zhongguo`）。
- 汉字/词语的排序权重来自 `jieba/dict.txt` 的词频，数值越大越靠前；未收录词频的条目记为 `0`，
  排在带词频条目之后。同一拼音下先精确命中单字、再精确命中多字词，之后是前缀命中的候选。
- 多字词典只转换了 `phrase-pinyin-data/pinyin.txt` 这一份常用词数据，没有并入体积更大的
  `large_pinyin.txt`；因此长尾成语、专名、网络新词等可能缺失。候选不足时仍保留原始拼音提交搜索，
  在线搜索建议只作为补充。

## 当前生成规模

转换自上述固定提交，`python tools/build_tv_pinyin_dict.py --check` 可校验本地资产是否与脚本输出一致：

- 单字：53,098 条「拼音 → 单字」记录，425 个归一化拼音键（`assets/dict/tv_pinyin_chars.txt`）
- 多字词：47,154 条「拼音 → 词语」记录，41,710 个归一化拼音键（`assets/dict/tv_pinyin_phrases.txt`）

## 重新生成

```bash
# 首次会下载并 SHA-256 校验三个固定提交的源文件到 .dart_tool/tv_pinyin_dict_sources/
python tools/build_tv_pinyin_dict.py
# 校验现有资产无需改动
python tools/build_tv_pinyin_dict.py --check
```

文件格式为 UTF-8 TSV，`#` 开头为注释：

```text
normalized_pinyin<TAB>text<TAB>frequency
```
