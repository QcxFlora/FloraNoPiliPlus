# -*- coding: utf-8 -*-
"""生成 FloraのPiliPlus 图标 / banner / 启动图。

**就是原版 PiliPlus 的图标，只把颜色固定成品牌粉 #F06292。**

原版长这样（见 work/_icon_backup/）：
- 纯色平涂圆角方块，底色 #F06292
- 白色「の」，细笔画，视觉居中
- 没有任何渐变、没有任何光晕、没有任何明暗

所以这里也只做三件事：
1. 纯粉平涂 + 白色の；
2. 圆角外**透明**（原版那版的四角是不透明白色/黑色，装到桌面上会出黑角）；
3. 「の」按**墨迹包围盒**居中（原版按字体框排，视觉偏左上）。

自适应图标的前景图也铺满同样的粉（国内部分启动器只画 foreground，
不画 @color 背景，只画前景会变成"白字 + 黑底"）。

用法：python tools/gen_icons.py [--preview]
"""
from __future__ import annotations

import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 唯一颜色：品牌粉 + 白。不引入第三个颜色。
PINK = (240, 98, 146, 255)      # #F06292
WHITE = (255, 255, 255, 255)

FONT_JP = r"C:\Windows\Fonts\YuGothB.ttc"        # の（原版用的也是细的日文字形）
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

# 「の」占方块的比例。0.38 比原版（约 0.50）小一点，但不像上版那样缩得过小。
GLYPH_RATIO = 0.38


def render_glyph(ink_height: int, boldness: int) -> Image.Image:
    """把「の」渲染成指定墨迹高度、裁剪到墨迹的白色 RGBA 图。"""
    font = ImageFont.truetype(FONT_JP, int(ink_height * 1.6))
    canvas = Image.new("RGBA", (ink_height * 3, ink_height * 3), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    draw.text(
        (ink_height, ink_height),
        "の",
        font=font,
        fill=WHITE,
        stroke_width=boldness,
        stroke_fill=WHITE,
    )
    bbox = canvas.getbbox()
    if bbox is None:
        raise RuntimeError("の 渲染失败")
    glyph = canvas.crop(bbox)
    scale = ink_height / glyph.height
    w = max(1, round(glyph.width * scale))
    return glyph.resize((w, ink_height), Image.LANCZOS)


def rounded_mask(size: int, radius_ratio: float = 0.22) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=int(size * radius_ratio), fill=255
    )
    return mask


def flat_square(size: int, glyph: Image.Image) -> Image.Image:
    """纯粉圆角方块 + 居中的白色の，圆角外透明。"""
    plate = Image.new("RGBA", (size, size), PINK)
    x = (size - glyph.width) // 2
    y = (size - glyph.height) // 2
    plate.alpha_composite(glyph, (x, y))
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(plate, (0, 0), rounded_mask(size))
    return out


def flat_foreground(size: int, glyph: Image.Image) -> Image.Image:
    """自适应前景：同样铺满纯粉，只画前景的启动器也能看到粉色。"""
    plate = Image.new("RGBA", (size, size), PINK)
    x = (size - glyph.width) // 2
    y = (size - glyph.height) // 2
    plate.alpha_composite(glyph, (x, y))
    return plate


def make_banner(w: int = 640, h: int = 360) -> Image.Image:
    img = Image.new("RGBA", (w, h), PINK)

    glyph = render_glyph(int(h * 0.42), boldness=max(1, h // 150))
    img.alpha_composite(glyph, (int(w * 0.20) - glyph.width // 2, (h - glyph.height) // 2))

    strip = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(strip)
    f_latin = ImageFont.truetype(FONT_LATIN, int(h * 0.150))
    f_jp = ImageFont.truetype(FONT_JP, int(h * 0.128))
    f_cn = ImageFont.truetype(FONT_CN, int(h * 0.070))

    baseline = int(h * 0.46)
    x = 0
    for t, f in (("Flora", f_latin), ("の", f_jp), ("PiliPlus", f_latin)):
        d.text((x, baseline), t, font=f, fill=WHITE, anchor="ls")
        x += d.textlength(t, font=f)
    d.text((0, baseline + int(h * 0.115)), "B站电视端",
           font=f_cn, fill=WHITE, anchor="ls")

    bbox = strip.getbbox()
    if bbox is None:
        raise RuntimeError("banner 文字渲染失败")
    text_block = strip.crop(bbox)
    img.alpha_composite(
        text_block, (int(w * 0.395), (h - text_block.height) // 2)
    )
    return img


def save(img: Image.Image, path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("  %-70s %s" % (os.path.relpath(path, ROOT), img.size))


def main() -> None:
    preview = "--preview" in sys.argv
    print("图标（纯粉 + 白の）：")
    for density, (legacy, foreground) in DENSITIES.items():
        for base in (ANDROID_RES, PHONE_RES):
            save(
                flat_square(legacy, render_glyph(int(legacy * GLYPH_RATIO), max(1, legacy // 130))),
                os.path.join(base, f"mipmap-{density}", "ic_launcher.png"),
            )
            save(
                flat_foreground(
                    foreground,
                    render_glyph(int(foreground * GLYPH_RATIO), max(1, foreground // 210)),
                ),
                os.path.join(base, f"mipmap-{density}", "ic_launcher_fg.png"),
            )

    print("banner / 商店图：")
    banner = make_banner()
    for dpi in ("xhdpi", "xxhdpi"):
        save(banner, os.path.join(ANDROID_RES, f"drawable-{dpi}", "app_banner.png"))
    save(
        flat_square(512, render_glyph(int(512 * GLYPH_RATIO), 3)),
        os.path.join(ROOT, "phone", "assets", "icon", "playstore.png"),
    )

    print("启动图：")
    for density, size in {
        "mdpi": 128, "hdpi": 192, "xhdpi": 256, "xxhdpi": 384, "xxxhdpi": 512,
    }.items():
        splash = flat_square(size, render_glyph(int(size * GLYPH_RATIO), max(1, size // 175)))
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
        sheet = Image.new("RGBA", (940, 400), (244, 244, 247, 255))
        sheet.alpha_composite(flat_square(200, render_glyph(int(200 * GLYPH_RATIO), 2)), (36, 40))
        sheet.alpha_composite(flat_square(96, render_glyph(int(96 * GLYPH_RATIO), 1)), (60, 268))
        fg = flat_foreground(200, render_glyph(int(200 * GLYPH_RATIO), 2))
        circle = Image.new("L", (200, 200), 0)
        ImageDraw.Draw(circle).ellipse((0, 0, 199, 199), fill=255)
        masked = Image.new("RGBA", (200, 200), (0, 0, 0, 0))
        masked.paste(fg, (0, 0), circle)
        sheet.alpha_composite(masked, (270, 40))
        sheet.alpha_composite(banner.resize((533, 300), Image.LANCZOS), (530, 50))
        sheet.save(out)
        print("预览:", out)


if __name__ == "__main__":
    main()
