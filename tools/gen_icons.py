# -*- coding: utf-8 -*-
"""重新生成 FloraのPiliPlus 的图标 / banner / 启动图。

设计约束（2026-12-12 用户反馈，第 3 版）：
- 「の」要小一点、居中（按**墨迹包围盒**居中，不按 em 框）；
- 风格是**动态取色（Material You / 莫奈）风**：柔和的多色晕染背景，
  但**色相范围只准是粉色**（从品牌粉 #F06292 派生的整套粉调）；
- **暗底亮字**：底色是粉调的深色表面，字是亮粉白；
- 旧版 ic_launcher.png 四角是黑的（RGB 图，圆角外没透明），这里改成透明圆角；
- banner 640x360（= 320x180dp，Android TV 规范尺寸），同一套莫奈底；
- 自适应图标的前景图**自带整块底**，因为国内部分启动器只画 foreground，
  不认 @color 背景，只画前景会导致「白字 + 黑底」的黑白图标。

依赖：Pillow + Windows 自带字体（Yu Gothic Bold / Segoe UI Semibold / 微软雅黑 Bold）。
用法：python tools/gen_icons.py [--preview]
"""
from __future__ import annotations

import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# —— 莫奈粉调调色板（全部从 #F06292 派生，色相只走粉，不掺其它色）——
BASE = (40, 16, 28)             # 暗底：#28101C（粉调深表面，接近 Material 的 tone 17）
GLYPH = (255, 232, 240)         # 亮字：#FFE8F0
GLOW = (240, 98, 146)           # 字后柔光：#F06292
BLOBS = [                       # (中心 x%, 中心 y%, 半径%, 颜色)
    (0.20, 0.18, 1.70, (226, 86, 136)),    # 品牌粉（左上）
    (0.86, 0.10, 1.55, (250, 140, 178)),   # 亮粉高光（右上）
    (0.10, 0.92, 1.50, (168, 26, 86)),     # 深玫红（左下）
    (0.92, 0.92, 1.60, (96, 22, 50)),      # 暗酒红（右下，压出暗底）
    (0.55, 0.55, 1.35, (198, 66, 116)),    # 中间过渡
]

# banner 是长条，用另一组光团：不压暗角，右侧留给文字，左下角给一块亮粉
BANNER_BLOBS = [
    (0.08, 0.95, 1.45, (238, 96, 144)),
    (0.28, 0.05, 1.40, (252, 146, 182)),
    (0.62, 0.95, 1.30, (198, 64, 114)),
    (0.92, 0.08, 1.45, (170, 42, 86)),
    (0.50, 0.50, 1.10, (214, 84, 132)),
]

FONT_JP = r"C:\Windows\Fonts\YuGothB.ttc"        # の
FONT_LATIN = r"C:\Windows\Fonts\seguisb.ttf"     # Flora / PiliPlus
FONT_CN = r"C:\Windows\Fonts\msyhbd.ttc"         # 中文

# 各密度：目录 -> (legacy 尺寸, 自适应前景尺寸)
DENSITIES = {
    "mdpi": (48, 108),
    "hdpi": (72, 162),
    "xhdpi": (96, 216),
    "xxhdpi": (144, 324),
    "xxxhdpi": (192, 432),
}

ANDROID_RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
PHONE_RES = os.path.join(ROOT, "phone", "assets", "icon", "res")


# --------------------------------------------------------------------------
# 莫奈底：低分辨率逐像素算多团径向晕染，再放大 —— 天然得到柔和渐变
# --------------------------------------------------------------------------
def _lerp(a, b, k):
    return tuple(int(a[i] + (b[i] - a[i]) * k) for i in range(3))


def gradient(size: int, stops, angle: float = 140.0) -> Image.Image:
    """对角线性渐变。stops = [(位置0~1, 颜色), ...]，色相全部走粉。"""
    img = Image.new("RGB", (size, size))
    px = img.load()
    rad = math.radians(angle)
    dx, dy = math.cos(rad), math.sin(rad)
    proj = [x * dx + y * dy for x, y in ((0, 0), (size, 0), (0, size), (size, size))]
    lo, hi = min(proj), max(proj)
    span = hi - lo
    for y in range(size):
        for x in range(size):
            pos = ((x * dx + y * dy) - lo) / span
            for i in range(len(stops) - 1):
                t0, c0 = stops[i]
                t1, c1 = stops[i + 1]
                if pos <= t1 or i == len(stops) - 2:
                    k = 0.0 if t1 == t0 else min(1.0, max(0.0, (pos - t0) / (t1 - t0)))
                    px[x, y] = _lerp(c0, c1, k)
                    break
    return img.convert("RGBA")


def soft_blobs(img: Image.Image, blobs, blur_div: float = 15.0, alpha: int = 140) -> Image.Image:
    """在渐变上叠几团高斯模糊的色斑：做出莫奈那种「一块亮一块深」的层次。"""
    size = img.size[0]
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for cx, cy, r, col in blobs:
        d.ellipse(
            (
                cx * size - r * size,
                cy * size - r * size,
                cx * size + r * size,
                cy * size + r * size,
            ),
            fill=col + (alpha,),
        )
    layer = layer.filter(ImageFilter.GaussianBlur(size / blur_div))
    out = img.copy()
    out.alpha_composite(layer)
    return out


def monet_plate(size: int, wide: bool = False) -> Image.Image:
    """莫奈（Material You）粉调暗底：亮粉 -> 品牌粉 -> 深莓 的对角渐变 + 柔光。

    不用「径向聚光灯」的原因是那会让四角发灰发脏，粉色相保不住。
    """
    plate = gradient(
        size,
        [(0.0, (226, 104, 150)), (0.40, (196, 66, 116)), (1.0, (78, 18, 46))],
        angle=140 if not wide else 120,
    )
    blobs = (
        [
            (0.16, 0.20, 0.55, (255, 168, 200)),
            (0.55, 0.90, 0.50, (52, 14, 34)),
            (0.92, 0.40, 0.45, (150, 36, 84)),
        ]
        if wide
        else [
            (0.20, 0.14, 0.42, (255, 172, 200)),
            (0.90, 0.92, 0.46, (44, 12, 30)),
        ]
    )
    return soft_blobs(plate, blobs, blur_div=15, alpha=140)


# --------------------------------------------------------------------------
# 「の」
# --------------------------------------------------------------------------
def vignette(img: Image.Image, strength: float = 0.22) -> Image.Image:
    """四角压暗一点，让中间的字更跳。支持非正方形（banner）。

    压向「暗粉」而不是近黑：边角保持粉色相，不会发灰发脏。
    """
    w, h = img.size
    mask = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(mask)
    inset = min(w, h) * 0.06
    d.ellipse(
        (inset, inset, w - inset, h - inset),
        fill=int(255 * strength),
    )
    mask = mask.filter(ImageFilter.GaussianBlur(min(w, h) // 8))
    dark = Image.new("RGBA", (w, h), (34, 12, 24, 255))
    return Image.composite(img, dark, mask.point(lambda v: 255 - v))


def render_glyph(ink_height: int, boldness: int, color=GLYPH) -> Image.Image:
    """把「の」渲染成指定墨迹高度、裁剪到墨迹的 RGBA 图。"""
    font = ImageFont.truetype(FONT_JP, int(ink_height * 1.6))
    canvas = Image.new("RGBA", (ink_height * 3, ink_height * 3), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    draw.text(
        (ink_height, ink_height),
        "の",
        font=font,
        fill=color,
        stroke_width=boldness,
        stroke_fill=color,
    )
    bbox = canvas.getbbox()
    if bbox is None:
        raise RuntimeError("の 渲染失败")
    glyph = canvas.crop(bbox)
    scale = ink_height / glyph.height
    w = max(1, round(glyph.width * scale))
    return glyph.resize((w, ink_height), Image.LANCZOS)


def with_glow(plate: Image.Image, glyph: Image.Image, alpha: int = 150) -> Image.Image:
    """在底色上叠「の」，字后加一层粉色柔光。"""
    size = plate.size[0]
    x = (size - glyph.width) // 2
    y = (size - glyph.height) // 2

    halo = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    tinted = Image.new("RGBA", glyph.size, GLOW + (255,))
    halo.paste(tinted, (x, y), glyph)
    halo = halo.filter(ImageFilter.GaussianBlur(max(2, size // 12)))

    out = plate.copy()
    if alpha > 0:
        faded = halo.copy()
        faded.putalpha(faded.getchannel("A").point(lambda v: int(v * alpha / 255)))
        out.alpha_composite(faded)
    out.alpha_composite(glyph, (x, y))
    return out


# --------------------------------------------------------------------------
# 圆角 / 方块 / 自适应前景
# --------------------------------------------------------------------------
def rounded_mask(size: int, radius_ratio: float = 0.22) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    r = int(size * radius_ratio)
    d.rounded_rectangle((0, 0, size - 1, size - 1), radius=r, fill=255)
    return mask


def make_square(size: int, glyph: Image.Image) -> Image.Image:
    """圆角方形图标（老系统 / 桌面直接用这张）。"""
    plate = vignette(monet_plate(size))
    img = with_glow(plate, glyph)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), rounded_mask(size))
    return out


def make_foreground(size: int, glyph: Image.Image) -> Image.Image:
    """自适应图标前景：整块莫奈底 + 亮字（只画前景的启动器也能看到正确效果）。"""
    plate = vignette(monet_plate(size))
    return with_glow(plate, glyph)


# --------------------------------------------------------------------------
# Banner
# --------------------------------------------------------------------------
def make_banner(w: int = 640, h: int = 360) -> Image.Image:
    # 长条：按高度算晕染，避免被拉扁
    plate = monet_plate(h, wide=True).resize((w, h), Image.LANCZOS)
    img = vignette(plate, 0.18)

    # 左侧「の」：墨迹高度 0.42h
    glyph = render_glyph(int(h * 0.36), boldness=max(1, h // 160))
    gx = int(w * 0.175) - glyph.width // 2
    gy = (h - glyph.height) // 2

    halo = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    halo.paste(Image.new("RGBA", glyph.size, GLOW + (255,)), (gx, gy), glyph)
    halo = halo.filter(ImageFilter.GaussianBlur(h // 12))
    img.alpha_composite(halo)
    img.alpha_composite(glyph, (gx, gy))

    # 右侧文字：先画在透明条上，按墨迹裁剪后整体居中
    strip = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(strip)
    f_latin = ImageFont.truetype(FONT_LATIN, int(h * 0.150))
    f_jp = ImageFont.truetype(FONT_JP, int(h * 0.128))
    f_cn = ImageFont.truetype(FONT_CN, int(h * 0.070))

    baseline = int(h * 0.46)
    x = 0
    for t, f in (("Flora", f_latin), ("の", f_jp), ("PiliPlus", f_latin)):
        d.text((x, baseline), t, font=f, fill=GLYPH, anchor="ls")
        x += d.textlength(t, font=f)
    d.text((0, baseline + int(h * 0.115)), "B站电视端", font=f_cn, fill=(255, 197, 214), anchor="ls")

    bbox = strip.getbbox()
    if bbox is None:
        raise RuntimeError("banner 文字渲染失败")
    text_block = strip.crop(bbox)
    left = int(w * 0.395)
    top = (h - text_block.height) // 2
    img.alpha_composite(text_block, (left, top))
    return img


def save(img: Image.Image, path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if path.endswith(".png"):
        img.save(path)
    print("  %-72s %s" % (os.path.relpath(path, ROOT), img.size))


def main() -> None:
    preview = "--preview" in sys.argv
    print("生成图标：")
    for density, (legacy, foreground) in DENSITIES.items():
        for base in (ANDROID_RES, PHONE_RES):
            g_legacy = render_glyph(int(legacy * 0.37), boldness=max(1, legacy // 120))
            save(make_square(legacy, g_legacy), os.path.join(base, f"mipmap-{density}", "ic_launcher.png"))
            g_fg = render_glyph(int(foreground * 0.35), boldness=max(1, foreground // 200))
            save(make_foreground(foreground, g_fg), os.path.join(base, f"mipmap-{density}", "ic_launcher_fg.png"))

    print("生成 banner / 商店图：")
    banner = make_banner()
    save(banner, os.path.join(ANDROID_RES, "drawable-xhdpi", "app_banner.png"))
    save(banner, os.path.join(ANDROID_RES, "drawable-xxhdpi", "app_banner.png"))
    store = make_square(512, render_glyph(int(512 * 0.37), boldness=9))
    save(store, os.path.join(ROOT, "phone", "assets", "icon", "playstore.png"))

    print("生成启动图：")
    for density, size in {
        "mdpi": 128,
        "hdpi": 192,
        "xhdpi": 256,
        "xxhdpi": 384,
        "xxxhdpi": 512,
    }.items():
        splash = make_square(size, render_glyph(int(size * 0.40), boldness=max(1, size // 165)))
        for night in (False, True):
            base = "drawable-night" if night else "drawable"
            save(splash, os.path.join(ANDROID_RES, f"{base}-{density}", "splash.png"))

    if preview:
        out = os.path.join(ROOT, "work", "_icons_preview.png")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        sheet = Image.new("RGBA", (1180, 420), (245, 245, 248, 255))
        sheet.alpha_composite(make_square(256, render_glyph(102, 2)), (30, 40))
        sheet.alpha_composite(make_square(160, render_glyph(64, 2)), (30, 316 - 20))
        # 自适应：圆形遮罩预览
        fg = make_foreground(256, render_glyph(97, 2))
        circle = Image.new("L", (256, 256), 0)
        ImageDraw.Draw(circle).ellipse((0, 0, 255, 255), fill=255)
        masked = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        masked.paste(fg, (0, 0), circle)
        sheet.alpha_composite(masked, (320, 40))
        sheet.alpha_composite(banner.resize((533, 300), Image.LANCZOS), (610, 60))
        sheet.save(out)
        print("预览:", out)


if __name__ == "__main__":
    main()
