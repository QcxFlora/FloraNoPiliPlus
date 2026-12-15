#!/usr/bin/env python3
"""Build the offline TV search pinyin dictionaries.

Sources are pinned by commit and verified by SHA-256 before conversion:

* mozillazg/pinyin-data      (MIT) -> single-character readings
* mozillazg/phrase-pinyin-data (MIT) -> multi-character phrase readings
* fxsjy/jieba                (MIT) -> word/character frequencies for ranking

The generated assets are plain UTF-8 TSV files:

    normalized_pinyin<TAB>text<TAB>frequency

`normalized_pinyin` is lowercase ASCII (ü written as v, tone marks removed).
This is a search helper dictionary, not a complete Chinese IME lexicon.

Usage:
    python tools/build_tv_pinyin_dict.py
    python tools/build_tv_pinyin_dict.py --check
    python tools/build_tv_pinyin_dict.py --out-dir assets/dict
"""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
import unicodedata
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

PINYIN_DATA_COMMIT = "5294a278fbb187bd8fe966b7e83151e0416f22b3"
PINYIN_DATA_FILE = "pinyin.txt"
PINYIN_DATA_SHA256 = "5242bb4fb1efe352a9eeda8276c00cb6a503560f2c4a579382e9e2691e9846dc"

PHRASE_DATA_COMMIT = "99b9fa87503f6598c94dd7c083c170b71675410b"
PHRASE_DATA_FILE = "pinyin.txt"
PHRASE_DATA_SHA256 = "8dc18f4d07772759d8a96ca3a0882d5aa8b5db012fe654c71ed5e48a6a457aa8"

JIEBA_COMMIT = "67fa2e36e72f69d9134b8a1037b83fbb070b9775"
JIEBA_FILE = "jieba/dict.txt"
JIEBA_SHA256 = "7197c3211ddd98962b036cdf40324d1ea2bfaa12bd028e68faa70111a88e12a8"

SOURCES = {
    "pinyin_chars": (
        f"https://raw.githubusercontent.com/mozillazg/pinyin-data/{PINYIN_DATA_COMMIT}/{PINYIN_DATA_FILE}",
        PINYIN_DATA_SHA256,
        "pinyin-data-pinyin.txt",
    ),
    "phrases": (
        f"https://raw.githubusercontent.com/mozillazg/phrase-pinyin-data/{PHRASE_DATA_COMMIT}/{PHRASE_DATA_FILE}",
        PHRASE_DATA_SHA256,
        "phrase-pinyin-data-pinyin.txt",
    ),
    "frequencies": (
        f"https://raw.githubusercontent.com/fxsjy/jieba/{JIEBA_COMMIT}/{JIEBA_FILE}",
        JIEBA_SHA256,
        "jieba-dict.txt",
    ),
}

# ü with tone marks must become v before NFD stripping, otherwise the
# diaeresis is removed and lǜ would become lu instead of lv.
_U_TO_V = str.maketrans(
    {
        "ü": "v",
        "ǖ": "v",
        "ǘ": "v",
        "ǚ": "v",
        "ǜ": "v",
        "Ü": "v",
        "Ǖ": "v",
        "Ǘ": "v",
        "Ǚ": "v",
        "Ǜ": "v",
    }
)
_NON_ASCII_LETTER = re.compile(r"[^a-z]")


def normalize_pinyin(raw: str) -> str:
    """Return lowercase ASCII pinyin with v for ü and no tone marks."""
    value = raw.strip().lower().translate(_U_TO_V)
    chars: list[str] = []
    for ch in value:
        if ch == "v":
            chars.append("v")
            continue
        decomposed = unicodedata.normalize("NFD", ch)
        base = "".join(
            part for part in decomposed if not unicodedata.combining(part)
        )
        chars.append(base)
    return _NON_ASCII_LETTER.sub("", "".join(chars))


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def ensure_source(cache_dir: Path, key: str) -> Path:
    url, expected_sha, filename = SOURCES[key]
    cache_dir.mkdir(parents=True, exist_ok=True)
    path = cache_dir / filename
    if not path.exists():
        print(f"downloading {key}: {url}")
        with urllib.request.urlopen(url, timeout=120) as response:
            data = response.read()
        path.write_bytes(data)
    actual = sha256(path)
    if actual != expected_sha:
        raise SystemExit(
            f"SHA-256 mismatch for {path}\n  expected {expected_sha}\n  actual   {actual}"
        )
    print(f"verified {key}: {actual[:16]}…")
    return path


def load_frequencies(path: Path) -> dict[str, int]:
    frequencies: dict[str, int] = {}
    with path.open("r", encoding="utf-8") as handle:
        for raw_line in handle:
            parts = raw_line.split()
            if len(parts) < 2:
                continue
            try:
                value = int(parts[1])
            except ValueError:
                continue
            word = parts[0]
            if value > frequencies.get(word, 0):
                frequencies[word] = value
    return frequencies


def parse_characters(path: Path, frequencies: dict[str, int]):
    """Parse pinyin-data `U+4E2D: zhōng,zhòng  # 中` lines."""
    entries: dict[str, dict[str, int]] = {}
    discarded = 0
    with path.open("r", encoding="utf-8") as handle:
        for raw_line in handle:
            line = raw_line.split("#", 1)[0].strip()
            if not line:
                continue
            match = re.match(r"^U\+([0-9A-Fa-f]+)\s*:\s*(.+)$", line)
            if not match:
                discarded += 1
                continue
            char = chr(int(match.group(1), 16))
            for reading in match.group(2).split(","):
                key = normalize_pinyin(reading)
                if not key:
                    discarded += 1
                    continue
                cell = entries.setdefault(key, {})
                cell[char] = max(cell.get(char, 0), frequencies.get(char, 0))
    rows: list[tuple[str, str, int]] = []
    for key, candidates in entries.items():
        for char, freq in candidates.items():
            rows.append((key, char, freq))
    rows.sort(key=lambda row: (row[0], -row[2], row[1]))
    return rows, discarded


def parse_phrases(path: Path, frequencies: dict[str, int]):
    """Parse phrase-pinyin-data `中国: zhōng guó` lines."""
    entries: dict[str, dict[str, int]] = {}
    discarded = 0
    with path.open("r", encoding="utf-8") as handle:
        for raw_line in handle:
            line = raw_line.split("#", 1)[0].strip()
            if not line or ":" not in line:
                continue
            phrase, pinyin = line.split(":", 1)
            phrase = phrase.strip()
            syllables = pinyin.split()
            if len(phrase) < 2 or len(phrase) != len(syllables):
                discarded += 1
                continue
            normalized = [normalize_pinyin(item) for item in syllables]
            if any(not item for item in normalized):
                discarded += 1
                continue
            key = "".join(normalized)
            cell = entries.setdefault(key, {})
            cell[phrase] = max(cell.get(phrase, 0), frequencies.get(phrase, 0))
    rows: list[tuple[str, str, int]] = []
    for key, candidates in entries.items():
        for phrase, freq in candidates.items():
            rows.append((key, phrase, freq))
    rows.sort(key=lambda row: (row[0], -row[2], row[1]))
    return rows, discarded


def render_asset(
    header: list[str], rows: list[tuple[str, str, int]]
) -> str:
    body = "\n".join(f"{key}\t{text}\t{freq}" for key, text, freq in rows)
    return "\n".join(header) + "\n" + body + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=REPO_ROOT / "assets" / "dict",
        help="output directory (default: assets/dict)",
    )
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=REPO_ROOT / ".dart_tool" / "tv_pinyin_dict_sources",
        help="verified source download cache",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="verify the generated assets match without writing",
    )
    args = parser.parse_args()

    cache_dir = args.cache_dir.resolve()
    out_dir = args.out_dir.resolve()
    char_source = ensure_source(cache_dir, "pinyin_chars")
    phrase_source = ensure_source(cache_dir, "phrases")
    freq_source = ensure_source(cache_dir, "frequencies")

    frequencies = load_frequencies(freq_source)
    char_rows, char_discarded = parse_characters(char_source, frequencies)
    phrase_rows, phrase_discarded = parse_phrases(phrase_source, frequencies)

    char_asset = render_asset(
        [
            "# TV search offline character pinyin dictionary (generated; do not edit).",
            "# source: mozillazg/pinyin-data pinyin.txt @ "
            + PINYIN_DATA_COMMIT,
            f"# source-sha256: {PINYIN_DATA_SHA256}",
            "# license: MIT (assets/licenses/pinyin-data-MIT.txt)",
            "# frequency: fxsjy/jieba jieba/dict.txt @ " + JIEBA_COMMIT,
            f"# frequency-sha256: {JIEBA_SHA256}",
            "# license: MIT (assets/licenses/jieba-MIT.txt)",
            "# columns: normalized_pinyin<TAB>character<TAB>frequency",
            "# note: search helper lexicon, not a complete Chinese dictionary.",
        ],
        char_rows,
    )
    phrase_asset = render_asset(
        [
            "# TV search offline phrase pinyin dictionary (generated; do not edit).",
            "# source: mozillazg/phrase-pinyin-data pinyin.txt @ "
            + PHRASE_DATA_COMMIT,
            f"# source-sha256: {PHRASE_DATA_SHA256}",
            "# license: MIT (assets/licenses/phrase-pinyin-data-MIT.txt)",
            "# frequency: fxsjy/jieba jieba/dict.txt @ " + JIEBA_COMMIT,
            f"# frequency-sha256: {JIEBA_SHA256}",
            "# license: MIT (assets/licenses/jieba-MIT.txt)",
            "# columns: normalized_pinyin<TAB>phrase<TAB>frequency",
            "# note: search helper lexicon, not a complete Chinese dictionary.",
        ],
        phrase_rows,
    )

    char_lines = len({row[0] for row in char_rows})
    phrase_lines = len({row[0] for row in phrase_rows})
    print(
        f"characters: {len(char_rows)} entries / {char_lines} pinyin keys "
        f"({char_discarded} discarded)"
    )
    print(
        f"phrases: {len(phrase_rows)} entries / {phrase_lines} pinyin keys "
        f"({phrase_discarded} discarded)"
    )

    outputs = {
        out_dir / "tv_pinyin_chars.txt": char_asset,
        out_dir / "tv_pinyin_phrases.txt": phrase_asset,
    }
    if args.check:
        failed = False
        for path, expected in outputs.items():
            if not path.exists():
                print(f"missing: {path}", file=sys.stderr)
                failed = True
            elif path.read_text(encoding="utf-8") != expected:
                print(f"out of date: {path}", file=sys.stderr)
                failed = True
            else:
                print(f"up to date: {path}")
        return 1 if failed else 0

    out_dir.mkdir(parents=True, exist_ok=True)
    for path, content in outputs.items():
        path.write_text(content, encoding="utf-8", newline="\n")
        print(f"wrote {path} ({path.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
