#!/usr/bin/env python3
"""Build the light Flora phone launcher icons from the production TV icons.

The production Android TV icon is a flat two-colour mark:

* plate ``#4A1D2E`` (dark plum)
* glyph ``#FFD9E4`` (light pink)

The phone pairing app uses the same mark on a light plate: ``#FFD9E4`` plate
with the ``#4A1D2E`` glyph.  This script never redraws the glyph.  It reads the
existing TV PNGs, projects every opaque pixel onto the line between the two
palette colours, and swaps the two colours while keeping the exact same
anti-aliasing coverage and alpha mask.  The adaptive-icon XML is left alone;
only its colours and the PNG layers are regenerated.

Inputs (defaults, resolved from the repository root):
  android/app/src/main/res/mipmap-*/ic_launcher{,_fg}.png  read-only TV source
  android/app/src/main/res/drawable-xxxhdpi/splash.png    dark 512px Flora icon

Outputs (defaults):
  phone/assets/icon/res/mipmap-*/ic_launcher{,_fg}.png
  phone/assets/icon/res/values/colors.xml
  phone/assets/icon/playstore.png

The command preserves the TV sources. ``--check`` verifies the checked-in
phone outputs without writing anything.
"""

from __future__ import annotations

import argparse
from io import BytesIO
import os
from pathlib import Path
import sys

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]

DARK_PLATE = (74, 29, 46)       # #4A1D2E: TV plate, light-theme glyph
LIGHT_GLYPH = (255, 217, 228)   # #FFD9E4: TV glyph, light-theme plate

# density -> (legacy fallback px, adaptive foreground px)
DENSITIES = {
    'mdpi': (48, 108),
    'hdpi': (72, 162),
    'xhdpi': (96, 216),
    'xxhdpi': (144, 324),
    'xxxhdpi': (192, 432),
}
PLAYSTORE_SIZE = (512, 512)
COLORS_XML = (
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<resources>\n'
    '    <color name="ic_launcher_foreground">#FF4A1D2E</color>\n'
    '    <color name="ic_launcher_background">#FFFFD9E4</color>\n'
    '</resources>\n'
)

_DELTA = tuple(glyph - plate for plate, glyph in zip(DARK_PLATE, LIGHT_GLYPH))
_DELTA_NORM2 = sum(value * value for value in _DELTA)


def _pixels(image: Image.Image):
    if hasattr(image, 'get_flattened_data'):
        return list(image.get_flattened_data())
    return list(image.getdata())


def recolor_pixel(rgb: tuple[int, int, int], alpha: int) -> tuple[int, int, int, int]:
    """Swap plate/glyph colours, preserving glyph coverage and alpha."""
    if alpha == 0:
        return (0, 0, 0, 0)
    # Coverage of the light glyph over the dark TV plate (0 = plate, 1 = glyph).
    coverage = sum(
        (channel - plate) * delta
        for channel, plate, delta in zip(rgb, DARK_PLATE, _DELTA)
    ) / _DELTA_NORM2
    coverage = max(0.0, min(1.0, coverage))
    # On the light icon the old glyph colour becomes the plate and vice versa.
    out = tuple(
        int(round(glyph + coverage * (plate - glyph)))
        for plate, glyph in zip(DARK_PLATE, LIGHT_GLYPH)
    )
    return (out[0], out[1], out[2], alpha)


def recolor_image(source: Path, expected_size: tuple[int, int]) -> Image.Image:
    if not source.is_file():
        raise FileNotFoundError(f'Missing dark icon source: {source}')
    with Image.open(source) as opened:
        if opened.size != expected_size:
            raise ValueError(
                f'{source}: expected {expected_size[0]}x{expected_size[1]}, '
                f'got {opened.size[0]}x{opened.size[1]}'
            )
        image = opened.convert('RGBA')
        pixels = _pixels(image)
    converted = [recolor_pixel(px[:3], px[3]) for px in pixels]
    result = Image.new('RGBA', image.size)
    result.putdata(converted)
    return result


def _png_bytes(image: Image.Image) -> bytes:
    buffer = BytesIO()
    image.save(buffer, format='PNG', optimize=False, compress_level=9)
    return buffer.getvalue()


def build_outputs(
    tv_res: Path,
    phone_res: Path,
    playstore_source: Path,
    playstore_out: Path,
) -> dict[Path, bytes]:
    outputs: dict[Path, bytes] = {}
    for density, (legacy_px, foreground_px) in DENSITIES.items():
        for name, size in (
            ('ic_launcher.png', (legacy_px, legacy_px)),
            ('ic_launcher_fg.png', (foreground_px, foreground_px)),
        ):
            source = tv_res / f'mipmap-{density}' / name
            image = recolor_image(source, size)
            outputs[phone_res / f'mipmap-{density}' / name] = _png_bytes(image)
    playstore = recolor_image(playstore_source, PLAYSTORE_SIZE)
    outputs[playstore_out] = _png_bytes(playstore)
    outputs[phone_res / 'values' / 'colors.xml'] = COLORS_XML.encode('utf-8')
    return outputs


def validate_adaptive(phone_res: Path) -> None:
    adaptive = phone_res / 'mipmap-anydpi-v26' / 'ic_launcher.xml'
    if not adaptive.is_file():
        raise FileNotFoundError(f'Missing adaptive icon descriptor: {adaptive}')
    text = adaptive.read_text(encoding='utf-8')
    for needle in (
        '<adaptive-icon',
        '@color/ic_launcher_background',
        '@mipmap/ic_launcher_fg',
    ):
        if needle not in text:
            raise ValueError(f'{adaptive}: missing {needle!r}')


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--tv-res', type=Path, default=REPO_ROOT / 'android/app/src/main/res')
    parser.add_argument('--phone-res', type=Path, default=REPO_ROOT / 'phone/assets/icon/res')
    parser.add_argument(
        '--playstore-source',
        type=Path,
        default=REPO_ROOT / 'android/app/src/main/res/drawable-xxxhdpi/splash.png',
    )
    parser.add_argument(
        '--playstore-out',
        type=Path,
        default=REPO_ROOT / 'phone/assets/icon/playstore.png',
    )
    parser.add_argument('--check', action='store_true', help='verify outputs without writing')
    args = parser.parse_args()

    # Do not let an accidental invocation read from the files it is about to
    # overwrite: the TV source must stay the dark production tree.
    if args.tv_res.resolve() == args.phone_res.resolve():
        parser.error('--tv-res and --phone-res must be different directories')

    outputs = build_outputs(
        args.tv_res, args.phone_res, args.playstore_source, args.playstore_out
    )

    validate_adaptive(args.phone_res)

    if args.check:
        failures = []
        for path, data in outputs.items():
            if not path.is_file():
                failures.append(f'missing: {path}')
                continue
            if data == path.read_bytes():
                print(f'OK   {path.relative_to(REPO_ROOT)}')
                continue
            # Byte differences can come from a different Pillow/PNG encoder;
            # compare RGBA pixels for images and exact text for XML.
            if path.suffix.lower() == '.png':
                with Image.open(BytesIO(data)) as expected, Image.open(path) as actual:
                    same = (
                        expected.size == actual.size
                        and expected.convert('RGBA').tobytes()
                        == actual.convert('RGBA').tobytes()
                    )
                if same:
                    print(f'OK   {path.relative_to(REPO_ROOT)} (pixels match, PNG bytes differ)')
                    continue
            failures.append(f'different: {path}')
        if failures:
            for failure in failures:
                print(f'FAIL {failure}', file=sys.stderr)
            return 1
        print(
            f'Checked {len(outputs)} files: light phone icons match '
            f'#{LIGHT_GLYPH[0]:02X}{LIGHT_GLYPH[1]:02X}{LIGHT_GLYPH[2]:02X} plate / '
            f'#{DARK_PLATE[0]:02X}{DARK_PLATE[1]:02X}{DARK_PLATE[2]:02X} glyph.'
        )
        return 0

    for path, data in outputs.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        temp = path.with_name(path.name + '.tmp')
        temp.write_bytes(data)
        os.replace(temp, path)
        print(f'WROTE {path.relative_to(REPO_ROOT)} ({len(data)} bytes)')
    print(
        f'Generated {len(outputs)} files: light phone icons with '
        f'#{LIGHT_GLYPH[0]:02X}{LIGHT_GLYPH[1]:02X}{LIGHT_GLYPH[2]:02X} plate / '
        f'#{DARK_PLATE[0]:02X}{DARK_PLATE[1]:02X}{DARK_PLATE[2]:02X} glyph.'
    )
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
