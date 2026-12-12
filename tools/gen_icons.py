# -*- coding: utf-8 -*-
"""重新生成 FloraのPiliPlus 的图标 / banner。

设计约束（2026-12-12 用户反馈）：
- 「の」太细、不居中 → 用 Yu Gothic Bold，按**墨迹包围盒**居中，不再按 em 框；
- 图标颜色固定粉色 #F06292，不跟随动态取色（动态取色只影响 App 内主题）；
- 旧版 ic_launcher.png 四角是黑的（RGB 图，圆角外没透明），这里改成透明圆角；
- banner 原来是 320x180 px 塞在 drawable-xhdpi（= 160x90dp，电视上被放大发虚），
  这里改成 640x360 px（= 320x180dp，Android TV 规范尺寸）。

依赖：Pillow + Windows 自带字体（Yu Gothic Bold / Segoe UI Semibold / 微软雅黑 Bold）。
用法：python tools/gen_icons.py [--preview]
"""
from __future__ import annotations

import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

PINK = (240, 98, 146, 255)      # #F06292
WHITE = (255, 255, 255, 255)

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


def render_glyph(ink_height: int, boldness: int) -> Image.Image:
    """把「の」渲染成指定墨迹高度、裁剪到墨迹的 RGBA 图。"""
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
    # 缩放到目标墨迹高度（宽按比例）
    scale = ink_height / glyph.height
    w = max(1, round(glyph.width * scale))
    return glyph.resize((w, ink_height), Image.LANCZOS)


def rounded_mask(size: int, radius_ratio: float = 0.22) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    r = int(size * radius_ratio)
    d.rounded_rectangle((0, 0, size - 1, size - 1), radius=r, fill=255)
    return mask


def make_square(size: int, glyph: Image.Image) -> Image.Image:
    """粉色圆角方块 + 居中的白色「の」（墨迹居中）。"""
    bg = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    plate = Image.new("RGBA", (size, size), PINK)
    bg.paste(plate, (0, 0), rounded_mask(size))
    x = (size - glyph.width) // 2
    y = (size - glyph.height) // 2
    bg.alpha_composite(glyph, (x, y))
    return bg


def make_foreground(size: int, glyph: Image.Image) -> Image.Image:
    """自适应图标前景：**整块粉底** + 白色「の」（限制在安全区内）。

    为什么前景也铺满粉底：国内一些启动器（小米/华为主题）对 adaptive-icon 的
    `@color` 背景支持不好，只画 foreground，结果图标就成了「白の + 黑底」的黑白图标。
    把粉底画进前景图，任何只画 foreground 的启动器也能看到粉色。
    """
    fg = Image.new("RGBA", (size, size), PINK)
    x = (size - glyph.width) // 2
    y = (size - glyph.height) // 2
    fg.alpha_composite(glyph, (x, y))
    return fg


def text_size(draw: ImageDraw.ImageDraw, text: str, font) -> tuple[int, int, int, int]:
    return draw.textbbox((0, 0), text, font=font)


def make_banner(w: int = 640, h: int = 360) -> Image.Image:
    img = Image.new("RGBA", (w, h), PINK)

    # 左侧「の」：墨迹高度 0.44h，中心放在 x=0.20w
    glyph = render_glyph(int(h * 0.44), boldness=max(1, h // 180))
    gx = int(w * 0.20) - glyph.width // 2
    gy = (h - glyph.height) // 2
    img.alpha_composite(glyph, (gx, gy))

    # 右侧文字先画在透明条上，按墨迹裁剪后再整体居中，避免行距/基线算歪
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
    d.text((0, baseline + int(h * 0.115)), "B站电视端", font=f_cn, fill=WHITE, anchor="ls")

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
    img.save(path)
    print("  %-72s %s" % (os.path.relpath(path, ROOT), img.size))


def main() -> None:
    preview = "--preview" in sys.argv
    print("生成图标：")
    for density, (legacy, foreground) in DENSITIES.items():
        for base in (ANDROID_RES, PHONE_RES):
            g_legacy = render_glyph(int(legacy * 0.42), boldness=max(1, legacy // 96))
            save(make_square(legacy, g_legacy), os.path.join(base, f"mipmap-{density}", "ic_launcher.png"))
            g_fg = render_glyph(int(foreground * 0.40), boldness=max(1, foreground // 160))
            save(make_foreground(foreground, g_fg), os.path.join(base, f"mipmap-{density}", "ic_launcher_fg.png"))

    print("生成 banner / 商店图：")
    banner = make_banner()
    save(banner, os.path.join(ANDROID_RES, "drawable-xhdpi", "app_banner.png"))
    save(banner, os.path.join(ANDROID_RES, "drawable-xxhdpi", "app_banner.png"))
    store = make_square(512, render_glyph(int(512 * 0.44), boldness=10))
    save(store, os.path.join(ROOT, "phone", "assets", "icon", "playstore.png"))

    # 启动图：原来那张是上游 PiliPlus 的绿色 logo，深色模式下衬在黑底上，
    # 启动稍慢就像「黑屏」。换成同一套粉色 の。
    print("生成启动图：")
    for density, size in {
        "mdpi": 128,
        "hdpi": 192,
        "xhdpi": 256,
        "xxhdpi": 384,
        "xxxhdpi": 512,
    }.items():
        splash = make_square(size, render_glyph(int(size * 0.46), boldness=max(1, size // 120)))
        for night in (False, True):
            base = "drawable-night" if night else "drawable"
            save(splash, os.path.join(ANDROID_RES, f"{base}-{density}", "splash.png"))

    if preview:
        sheet = Image.new("RGBA", (1080, 360), (250, 250, 250, 255))
        sheet.alpha_composite(make_square(320, render_glyph(160, 6)).resize((320, 320)), (10, 20))
        sheet.alpha_composite(banner.resize((540, 304)), (360, 28))
        sheet.alpha_composite(make_square(256, render_glyph(128, 5)), (410, 60))
        out = os.path.join(ROOT, "work", "_icons_preview.png")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        sheet.save(out)
        print("预览:", out)


if __name__ == "__main__":
    main()
