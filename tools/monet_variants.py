# -*- coding: utf-8 -*-
"""莫奈粉调底色的几组候选项，出一张对比图让用户挑。

不改仓库资源，只写到 work/_variant_sheet.png。
用法: python tools/monet_variants.py
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_icons as G  # noqa: E402

VARIANTS = {
    "H 莫奈粉(推荐)": ((58, 24, 40), [
        (0.24, 0.24, 1.15, (240, 98, 146)),
        (0.80, 0.16, 1.05, (255, 150, 184)),
        (0.14, 0.86, 1.00, (183, 28, 92)),
        (0.86, 0.84, 0.95, (110, 26, 58)),
        (0.50, 0.52, 0.90, (212, 74, 124)),
    ]),
    "I 亮粉主导": ((70, 26, 46), [
        (0.30, 0.26, 1.20, (247, 120, 165)),
        (0.78, 0.22, 1.15, (255, 170, 200)),
        (0.20, 0.82, 1.05, (215, 60, 120)),
        (0.84, 0.78, 1.00, (150, 40, 88)),
        (0.52, 0.55, 0.95, (233, 100, 150)),
    ]),
    "J 莫奈容器色": ((96, 40, 66), [
        (0.26, 0.24, 1.20, (168, 62, 100)),
        (0.78, 0.20, 1.10, (226, 120, 156)),
        (0.18, 0.84, 1.05, (124, 44, 78)),
        (0.84, 0.80, 1.00, (72, 22, 42)),
        (0.52, 0.54, 0.95, (196, 88, 130)),
    ]),
    "K 夜色粉(更暗)": ((34, 16, 26), [
        (0.26, 0.26, 1.10, (198, 62, 112)),
        (0.80, 0.20, 1.00, (244, 120, 160)),
        (0.16, 0.84, 0.95, (140, 24, 70)),
        (0.86, 0.80, 0.90, (74, 16, 38)),
        (0.52, 0.52, 0.85, (168, 52, 96)),
    ]),
    "E 莫奈容器(30调)": ((122, 42, 71), [
        (0.24, 0.26, 1.05, (166, 58, 94)),
        (0.80, 0.18, 0.95, (214, 106, 140)),
        (0.74, 0.86, 0.95, (74, 14, 36)),
        (0.18, 0.84, 0.90, (150, 40, 76)),
        (0.50, 0.50, 0.75, (190, 80, 118)),
    ]),
    "F 深底亮粉": ((42, 17, 28), [
        (0.26, 0.24, 1.10, (240, 98, 146)),
        (0.82, 0.20, 1.00, (255, 128, 171)),
        (0.16, 0.86, 0.95, (173, 20, 87)),
        (0.86, 0.82, 0.90, (120, 30, 66)),
        (0.52, 0.54, 0.80, (216, 80, 130)),
    ]),
    "G 粉雾(亮调)": ((200, 132, 158), [
        (0.24, 0.24, 1.05, (255, 178, 202)),
        (0.80, 0.20, 0.95, (240, 98, 146)),
        (0.78, 0.84, 0.95, (150, 50, 86)),
        (0.20, 0.84, 0.90, (222, 120, 152)),
        (0.50, 0.52, 0.75, (196, 96, 130)),
    ]),
    # 名字: (底色, 光团列表)
    "A 深玫红(当前)": (G.BASE, [
        (0.26, 0.22, 0.72, (240, 98, 146)),
        (0.80, 0.16, 0.60, (255, 143, 177)),
        (0.18, 0.86, 0.62, (179, 36, 92)),
        (0.88, 0.82, 0.58, (74, 14, 36)),
        (0.52, 0.52, 0.46, (126, 34, 74)),
    ]),
    "B 亮粉更浓": ((32, 18, 26), [
        (0.28, 0.24, 0.95, (244, 114, 182)),
        (0.82, 0.18, 0.85, (255, 158, 190)),
        (0.16, 0.84, 0.80, (216, 27, 96)),
        (0.86, 0.80, 0.75, (136, 19, 60)),
        (0.50, 0.55, 0.70, (190, 24, 93)),
    ]),
    "C 莫奈三色粉": ((24, 16, 24), [
        (0.22, 0.26, 1.00, (247, 143, 179)),   # pastel pink
        (0.78, 0.20, 0.95, (240, 98, 146)),    # brand pink
        (0.72, 0.84, 0.95, (149, 24, 82)),     # deep berry
        (0.20, 0.82, 0.85, (206, 60, 120)),
        (0.50, 0.50, 0.60, (110, 20, 60)),
    ]),
    "D 雾面粉(低饱和)": ((38, 26, 32), [
        (0.30, 0.24, 0.95, (214, 138, 168)),
        (0.80, 0.26, 0.85, (236, 154, 182)),
        (0.22, 0.80, 0.85, (146, 62, 96)),
        (0.82, 0.78, 0.80, (92, 40, 62)),
        (0.52, 0.52, 0.65, (168, 96, 128)),
    ]),
}


def plate(size, base, blobs, mode="max"):
    work = min(224, max(96, size // 2))
    img = Image.new("RGB", (work, work), base)
    px = img.load()
    pts = [(cx * work, cy * work, r * work, c) for cx, cy, r, c in blobs]
    for y in range(work):
        for x in range(work):
            if mode == "seq":
                r, g, b = float(base[0]), float(base[1]), float(base[2])
                for cx, cy, rad, (br, bg, bb) in pts:
                    d = math.hypot(x - cx, y - cy) / max(rad, 1e-6)
                    if d >= 1.0:
                        continue
                    w = (1.0 - d) ** 1.9 * 0.92
                    r += (br - r) * w
                    g += (bg - g) * w
                    b += (bb - b) * w
            else:
                # 归一化软混合：W>=1 时按权重比例插值（团心颜色纯正、交界平滑无接缝），
                # W<1 时向底色插值，保证边缘自然收暗。
                acc = [0.0, 0.0, 0.0]
                W = 0.0
                for cx, cy, rad, (br, bg, bb) in pts:
                    d = math.hypot(x - cx, y - cy) / max(rad, 1e-6)
                    if d >= 1.0:
                        continue
                    w = (1.0 - d) ** 1.8
                    W += w
                    acc[0] += br * w
                    acc[1] += bg * w
                    acc[2] += bb * w
                if W <= 1e-6:
                    r, g, b = base
                else:
                    k = min(1.0, W)
                    r = acc[0] / W * k + base[0] * (1 - k)
                    g = acc[1] / W * k + base[1] * (1 - k)
                    b = acc[2] / W * k + base[2] * (1 - k)
            px[x, y] = (int(max(0, min(255, r))), int(max(0, min(255, g))), int(max(0, min(255, b))))
    out = img.resize((size, size), Image.LANCZOS).filter(ImageFilter.GaussianBlur(max(1, size // 100)))
    return out.convert("RGBA")


def icon(size, base, blobs):
    p = G.vignette(plate(size, base, blobs), 0.22)
    glyph = G.render_glyph(int(size * 0.40), max(1, size // 110))
    img = G.with_glow(p, glyph)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), G.rounded_mask(size))
    return out


def main():
    cell = 220
    cols = len(VARIANTS)
    sheet = Image.new("RGBA", (60 + cols * (cell + 20), 330), (243, 243, 246, 255))
    d = ImageDraw.Draw(sheet)
    f = ImageFont.truetype(G.FONT_CN, 17)
    for i, (name, (base, blobs)) in enumerate(VARIANTS.items()):
        x = 40 + i * (cell + 20)
        sheet.alpha_composite(icon(cell, base, blobs), (x, 40))
        d.text((x, 275), name, font=f, fill=(30, 30, 34))
    out = os.path.join(G.ROOT, "work", "_variant_sheet.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print(out)


if __name__ == "__main__":
    main()
