#!/usr/bin/env python3
"""Remakes the store art from the icon's drawing and the name in data/ui/product.json:
assets/product/icon_*.png and splash.png. Needs Pillow. The drawing below is icon.svg (keep the two alike).
Run it after the icon or the name changes, then commit the PNGs:  python3 tools/product_art.py"""
import json, os
from PIL import Image, ImageDraw, ImageFont

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
out = os.path.join(root, "assets", "product")
os.makedirs(out, exist_ok=True)
prod = json.load(open(os.path.join(root, "data", "ui", "product.json")))
BG, GOLD, PALE = (20, 18, 28), (224, 179, 65), (232, 228, 240)
SS = 4  # supersampling


def tree(d, k, ox, oy):
    """The family tree of icon.svg, drawn at scale k (1.0 = 512 px) with an offset."""
    def P(x, y): return (ox + x * k, oy + y * k)
    w = int(18 * k)
    for a, b in [((256, 420), (256, 250)), ((256, 300), (170, 220)), ((256, 300), (342, 220)), ((256, 250), (256, 150)),
                 ((170, 220), (130, 160)), ((170, 220), (190, 140)), ((342, 220), (322, 140)), ((342, 220), (382, 160)),
                 ((196, 420), (316, 420))]:
        d.line([P(*a), P(*b)], fill=GOLD, width=w)
        for e in (a, b):  # round caps
            x, y = P(*e)
            d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=GOLD)
    for cx, cy, r in [(256, 130, 26), (124, 146, 20), (194, 124, 20), (318, 124, 20), (388, 146, 20)]:
        x, y = P(cx, cy)
        d.ellipse([x - r * k, y - r * k, x + r * k, y + r * k], fill=PALE)


def icon(size, rounded=True, frame=True):
    s = size * SS
    k = s / 512
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, s - 1, s - 1], radius=int(96 * k), fill=BG + (255,))
    if frame:
        d.rounded_rectangle([24 * k, 24 * k, 488 * k, 488 * k], radius=int(80 * k), outline=GOLD, width=int(12 * k))
    tree(d, k, 0, 0)
    return im.resize((size, size), Image.LANCZOS)


icon(1024).save(os.path.join(out, "icon_1024.png"))
icon(512).save(os.path.join(out, "icon_512.png"))

# Android adaptive icon: 432 px layers; the artwork stays inside the central 66% so any mask keeps it.
Image.new("RGBA", (432, 432), BG + (255,)).save(os.path.join(out, "icon_background_432.png"))
fg = Image.new("RGBA", (432 * SS, 432 * SS), (0, 0, 0, 0))
fd = ImageDraw.Draw(fg)
k = 285 * SS / 512
tree(fd, k, (432 * SS - 285 * SS) / 2, (432 * SS - 285 * SS) / 2)
fg = fg.resize((432, 432), Image.LANCZOS)
fg.save(os.path.join(out, "icon_foreground_432.png"))
mono = Image.new("RGBA", (432, 432), (255, 255, 255, 0))
mono.putalpha(fg.getchannel("A"))
mono.save(os.path.join(out, "icon_monochrome_432.png"))

# The splash: the icon, the name and the tagline on the dark background.
W, H = 1920, 1080
sp = Image.new("RGB", (W, H), BG)
mark = icon(360)
sp.paste(mark, ((W - 360) // 2, 170), mark)
d = ImageDraw.Draw(sp)
font_path = os.path.join(root, "assets", "fonts", "Silkscreen-Bold.ttf")
name = prod["name"].upper()
for text, size, y, col in [(name, 84, 580, GOLD), (prod["tagline"], 30, 720, PALE)]:
    f = ImageFont.truetype(font_path, size)
    while d.textlength(text, font=f) > W - 160 and size > 12:
        size -= 2
        f = ImageFont.truetype(font_path, size)
    d.text(((W - d.textlength(text, font=f)) / 2, y), text, font=f, fill=col)
sp.save(os.path.join(out, "splash.png"))
print("made the art in", out)
