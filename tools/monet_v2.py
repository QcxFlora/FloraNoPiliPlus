# -*- coding: utf-8 -*-
"""莫奈粉调图标的 3 组做法对比：给用户挑，不改仓库资源。

用法: python tools/monet_v2.py
输出: work/_monet_v2.png
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_icons as G  # noqa: E402

PINK = (240, 98, 146)
PINK_L = (255, 158, 186)
BERRY = (118, 26, 66)
PLUM = (58, 20, 40)
GLYPH = (255, 236, 243)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def grad_plate(size, stops, angle=135):
    """对角线性渐变。stops = [(t, color), ...]"""
    w = h = size
    img = Image.new("RGB", (w, h))
    px = img.load()
    rad = math.radians(angle)
    dx, dy = math.cos(rad), math.sin(rad)
    # 投影范围
    proj = [x * dx + y * dy for x, y in ((0, 0), (w, 0), (0, h), (w, h))]
    lo, hi = min(proj), max(proj)
    for y in range(h):
        for x in range(w):
            t = ((x * dx + y * dy) - lo) / (hi - lo)
            for i in range(len(stops) - 1):
                t0, c0 = stops[i]
                t1, c1 = stops[i + 1]
                if t <= t1 or i == len(stops) - 2:
                    k = 0 if t1 == t0 else min(1, max(0, (t - t0) / (t1 - t0)))
                    px[x, y] = lerp(c0, c1, k)
                    break
    return img.convert("RGBA")


def blobs_over(img, blobs, blur_div=22, alpha=255):
    size = img.size[0]
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for cx, cy, r, col in blobs:
        d.ellipse(
            (cx * size - r * size, cy * size - r * size,
             cx * size + r * size, cy * size + r * size),
            fill=col + (alpha,),
        )
    layer = layer.filter(ImageFilter.GaussianBlur(size / blur_div))
    out = img.copy()
    out.alpha_composite(layer)
    return out


def glyph_on(plate, size, ratio=0.37, bold=None, color=GLYPH):
    glyph = G.render_glyph(int(size * ratio), bold or max(1, size // 130), color)
    return G.with_glow(plate, glyph, alpha=150)


def finish(img, size, radius=0.22):
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), G.rounded_mask(size, radius))
    return out


# —— 方案 1：对角渐变 + 两个柔光（最"设计感"，色相全是粉）
def v1(size=240):
    p = grad_plate(size, [(0.0, PINK_L), (0.42, PINK), (1.0, BERRY)], 135)
    p = blobs_over(p, [(0.15, 0.12, 0.36, (255, 178, 202)),
                       (0.88, 0.90, 0.40, (86, 18, 48))], blur_div=16, alpha=150)
    return finish(glyph_on(p, size), size)


# —— 方案 2：纯莫奈容器色（Material tone 30→10 的粉阶，最"官方"）
def v2(size=240):
    p = grad_plate(size, [(0.0, (214, 106, 140)), (0.5, (146, 52, 82)), (1.0, (58, 20, 40))], 160)
    p = blobs_over(p, [(0.30, 0.20, 0.45, (240, 98, 146)),
                       (0.85, 0.85, 0.42, (40, 12, 26))], blur_div=18, alpha=130)
    return finish(glyph_on(p, size), size)


# —— 方案 3：当前的多团晕染（保留）
def v3(size=240):
    return G.make_square(size, G.render_glyph(int(size * 0.37), max(1, size // 120)))


def main():
    cands = [("1 对角渐变+柔光", v1), ("2 莫奈粉阶容器", v2), ("3 多团晕染(当前)", v3)]
    cell, pad, gap = 240, 44, 28
    W = pad * 2 + len(cands) * (cell + gap) - gap
    H = cell + 118
    sheet = Image.new("RGBA", (W, H), (241, 241, 245, 255))
    d = ImageDraw.Draw(sheet)
    f = ImageFont.truetype(G.FONT_CN, 17)
    x = pad
    for name, fn in cands:
        sheet.alpha_composite(fn(cell), (x, 36))
        d.text((x, cell + 60), name, font=f, fill=(45, 45, 50))
        x += cell + gap
    out = os.path.join(G.ROOT, "work", "_monet_v2.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print(out)


if __name__ == "__main__":
    main()
