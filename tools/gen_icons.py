# -*- coding: utf-8 -*-
"""生成 FloraのPiliPlus 的图标 / banner / 启动图。

就是原版 PiliPlus 的图标（深色圆盘 + 居中字形），只改两件事：
1. 字形：P -> の
2. 颜色：固定成深色模式下的粉
   - 圆盘 = #4A1D2E（Material 3 粉主题的暗色表面容器色）
   - 字形 = #FFD9E4（同一个主题的 onContainer 亮粉）
没有渐变、没有光晕、没有明暗层次。平涂。

用法：python tools/gen_icons.py [--preview | --startup-only]
手机亮色资源由 phone/tools/recolor_phone_icons.py 生成，不覆盖。
"""
from __future__ import annotations

import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

PLATE = (74, 29, 46, 255)       # #4A1D2E 深色模式粉底
GLYPH = (255, 217, 228, 255)    # #FFD9E4 亮粉字

FONT_JP = r"C:\Windows\Fonts\YuGothB.ttc"        # の
FONT_LATIN = r"C:\Windows\Fonts\seguisb.ttf"     # Flora / PiliPlus
FONT_CN = r"C:\Windows\Fonts\msyhbd.ttc"         # 中文

DENSITIES = {
    "mdpi": (48, 108),
    "hdpi": (72, 162),
    "xhdpi": (96, 216),
    "xxhdpi": (144, 324),
    "xxxhdpi": (192, 432),
}

ANDROID_RES = os.path.join(ROOT, "android", "app", "src", "main", "res")

# 「の」的墨迹高度 / 图标边长。参考的原版 P 是 0.62，但「の」比 P 宽，
# 同比例下会显得挤，收到 0.54。
GLYPH_RATIO = 0.54
# 图标占画布比例（顶满）
DISC_RATIO = 0.965
# 圆角半径 / 边长
CORNER_RATIO = 0.235


def render_glyph(ink_height: int) -> Image.Image:
    """渲染「の」，裁到墨迹，返回亮粉色 RGBA。"""
    font = ImageFont.truetype(FONT_JP, int(ink_height * 1.5))
    canvas = Image.new("RGBA", (ink_height * 3, ink_height * 3), (0, 0, 0, 0))
    ImageDraw.Draw(canvas).text(
        (ink_height, ink_height), "の", font=font, fill=GLYPH
    )
    bbox = canvas.getbbox()
    if bbox is None:
        raise RuntimeError("の 渲染失败")
    glyph = canvas.crop(bbox)
    w = max(1, round(glyph.width * ink_height / glyph.height))
    return glyph.resize((w, ink_height), Image.LANCZOS)


def make_icon(size: int) -> Image.Image:
    """深粉**圆角方形** + 亮粉の（按墨迹居中）。圆角外透明。

    不是圆盘：圆盘在自适应遮罩下无论系统给什么形状，看到的都是圆的。
    用圆角方形，桌面（老系统）看到的就是圆角方形，有辨识度。
    """
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    inset = size * (1 - DISC_RATIO) / 2
    radius = size * CORNER_RATIO
    ImageDraw.Draw(img).rounded_rectangle(
        (inset, inset, size - inset, size - inset), radius=radius, fill=PLATE
    )
    glyph = render_glyph(max(1, round(size * GLYPH_RATIO)))
    img.alpha_composite(
        glyph, ((size - glyph.width) // 2, (size - glyph.height) // 2)
    )
    return img


def make_foreground(size: int) -> Image.Image:
    """自适应前景：**满铺纯粉** + 安全区里的の。

    - 必须满铺（不留圆角/圆形）：最终形状交给系统遮罩，方形启动器就是方形，
      圆形启动器就是圆形，不会"怎么都是圆的"。
    - 必须自己带底色：国内一些启动器只画 foreground、不画 @color 背景，
      只画前景会变成"白字 + 黑底"的黑白图标。
    """
    out = Image.new("RGBA", (size, size), PLATE)
    glyph = render_glyph(max(1, round(size * GLYPH_RATIO * 0.72)))
    out.alpha_composite(
        glyph, ((size - glyph.width) // 2, (size - glyph.height) // 2)
    )
    return out


def make_banner(w: int = 640, h: int = 360) -> Image.Image:
    """左侧圆盘（完整可见）+ 右侧标题，标题按可用宽度自动缩字号，绝不裁切。"""
    img = Image.new("RGBA", (w, h), PLATE)
    margin = int(h * 0.06)

    # 左：圆盘完整放进画布（之前中心按 0.185w 放，309px 的盘会溢出左边，
    # 所以改成"左边距 + 半径"定位）
    dsize = int(h * 0.66)
    left = margin
    img.alpha_composite(make_icon(dsize), (left, (h - dsize) // 2))

    # 右：标题区 = 圆盘右边到画布右边
    text_left = left + dsize + int(h * 0.07)
    avail = w - text_left - margin

    def build(size_k: float, sub_k: float):
        strip = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(strip)
        f_latin = ImageFont.truetype(FONT_LATIN, max(8, int(h * size_k)))
        f_jp = ImageFont.truetype(FONT_JP, max(8, int(h * size_k * 0.86)))
        f_cn = ImageFont.truetype(FONT_CN, max(8, int(h * sub_k)))
        baseline = int(h * 0.46)
        x = 0
        # 分段画：Segoe UI 没有「の」，整串画会出豆腐块
        for text, font in (("Flora", f_latin), ("の", f_jp), ("PiliPlus", f_latin)):
            d.text((x, baseline), text, font=font, fill=GLYPH, anchor="ls")
            x += d.textlength(text, font=font)
        d.text(
            (0, baseline + int(h * 0.115)), "B站电视端",
            font=f_cn, fill=GLYPH, anchor="ls",
        )
        bbox = strip.getbbox()
        return strip.crop(bbox) if bbox else None

    # 从目标字号往下试，直到宽度放得下
    block = None
    k = 0.150
    while k > 0.06:
        block = build(k, k * 0.47)
        if block and block.width <= avail:
            break
        k -= 0.006
    if block is None:
        raise RuntimeError("banner 文字渲染失败")
    img.alpha_composite(block, (text_left, (h - block.height) // 2))
    return img


def save(img: Image.Image, path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("  %-70s %s" % (os.path.relpath(path, ROOT), img.size))


def save_startup_banner() -> None:
    banner = make_banner(2560, 1440).convert("RGB")
    save(banner, os.path.join(ROOT, "assets", "images", "logo", "flora_tv_banner.png"))


def main() -> None:
    if "--startup-only" in sys.argv:
        save_startup_banner()
        return
    preview = "--preview" in sys.argv
    print("图标（深粉圆盘 + 亮粉の）：")
    for density, (legacy, foreground) in DENSITIES.items():
        base = os.path.join(ANDROID_RES, f"mipmap-{density}")
        save(make_icon(legacy), os.path.join(base, "ic_launcher.png"))
        save(make_foreground(foreground), os.path.join(base, "ic_launcher_fg.png"))

    print("banner / 商店图：")
    banner = make_banner()
    for dpi in ("xhdpi", "xxhdpi"):
        save(banner, os.path.join(ANDROID_RES, f"drawable-{dpi}", "app_banner.png"))
    save_startup_banner()

    print("启动图：")
    for density, size in {
        "mdpi": 128, "hdpi": 192, "xhdpi": 256, "xxhdpi": 384, "xxxhdpi": 512,
    }.items():
        splash = make_icon(size)
        for night in (False, True):
            save(
                splash,
                os.path.join(
                    ANDROID_RES,
                    f"{'drawable-night' if night else 'drawable'}-{density}",
                    "splash.png",
                ),
            )

    if preview:
        out = os.path.join(ROOT, "work", "_icons_preview.png")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        sheet = Image.new("RGBA", (960, 420), (244, 244, 247, 255))
        sheet.alpha_composite(make_icon(200), (36, 40))
        sheet.alpha_composite(make_icon(96), (60, 268))
        sheet.alpha_composite(make_icon(48), (180, 300))
        fg = make_foreground(200)
        circle = Image.new("L", (200, 200), 0)
        ImageDraw.Draw(circle).ellipse((0, 0, 199, 199), fill=255)
        masked = Image.new("RGBA", (200, 200), (0, 0, 0, 0))
        masked.paste(fg, (0, 0), circle)
        sheet.alpha_composite(masked, (270, 40))
        sheet.alpha_composite(make_banner().resize((533, 300), Image.LANCZOS), (530, 50))
        sheet.save(out)
        print("预览:", out)


if __name__ == "__main__":
    main()
