#!/usr/bin/env python3
"""Build the Windows tray/launcher ICO from Flora's committed TV artwork.

Run from any directory with Python and Pillow. No system font is needed.
"""

from io import BytesIO
from pathlib import Path
import struct

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
MASTER = ROOT / 'android/app/src/main/res/drawable-xxxhdpi/splash.png'
ICO = ROOT / 'assets/images/logo/ico/app_icon.ico'
ABOUT = ROOT / 'assets/images/logo/flora.png'
SIZES = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)


def main():
    with Image.open(MASTER) as image:
        master = image.convert('RGBA')
    if master.size != (512, 512) or master.getpixel((0, 0))[3] != 0:
        raise ValueError('Expected the 512px Flora artwork with transparent corners')
    colors = master.getcolors(512 * 512)
    palette = {color for _, color in colors}
    if not {(74, 29, 46, 255), (255, 217, 228, 255)} <= palette:
        raise ValueError('The source must use the dark Flora palette')

    records = []
    frames = []
    offset = 6 + 16 * len(SIZES)
    for size in SIZES:
        frame = master.resize((size, size), Image.Resampling.LANCZOS)
        if size == 256:
            stream = BytesIO()
            frame.save(stream, format='PNG', optimize=True)
            payload = stream.getvalue()
        else:
            # Native BGRA DIBs for the small Explorer/Win32 tray sizes, with a
            # 1-bit AND mask as a fallback for older Windows rendering APIs.
            pixels = frame.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
            color = pixels.tobytes('raw', 'BGRA')
            stride = (size + 31) // 32 * 4
            mask = bytearray(stride * size)
            alpha = pixels.getchannel('A').tobytes()
            for i, value in enumerate(alpha):
                if value < 128:
                    y, x = divmod(i, size)
                    mask[y * stride + x // 8] |= 0x80 >> (x % 8)
            payload = struct.pack('<IiiHHIIiiII', 40, size, size * 2, 1, 32, 0,
                                  len(color), 0, 0, 0, 0) + color + mask
        records.append(struct.pack('<BBBBHHII', size % 256, size % 256, 0, 0,
                                   1, 32, len(payload), offset))
        frames.append(payload)
        offset += len(payload)
    icon = struct.pack('<HHH', 0, 1, len(frames)) + b''.join(records + frames)
    with Image.open(BytesIO(icon)) as probe:
        assert probe.ico.sizes() == {(size, size) for size in SIZES}
        for size in SIZES:
            assert probe.ico.getimage((size, size)).size == (size, size)
    ICO.write_bytes(icon)
    ABOUT.write_bytes(MASTER.read_bytes())
    print('Flora Windows icon: ' + ', '.join(map(str, SIZES)) + ' px; About artwork matches TV')


if __name__ == '__main__':
    main()
