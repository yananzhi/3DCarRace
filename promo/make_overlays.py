"""Generates every text overlay used by the Dusk Ridge promo.

All artwork is written to promo/build/overlays as transparent PNGs (the end
card is opaque). Keeping this separate from the ffmpeg assembly makes it easy
to tweak typography without re-rendering any 3D footage.
"""

from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os
import math
import random

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "build", "overlays")
W, H = 1920, 1080

WHITE = (244, 239, 230)
AMBER = (232, 160, 92)
DIM = (196, 184, 174)
INK = (14, 11, 16)

CN = "C:/Windows/Fonts/msyhbd.ttc"
CN_LIGHT = "C:/Windows/Fonts/msyh.ttc"
LATIN = os.path.join(ROOT, "..", "art", "fonts", "BarlowCondensed-BoldItalic.ttf")


def font(path, size):
    return ImageFont.truetype(path, size)


def text(draw, xy, s, fnt, fill, spacing=0, anchor="la", stroke=0, stroke_fill=None):
    """Draws text with optional letter spacing."""
    if spacing == 0:
        draw.text(xy, s, font=fnt, fill=fill, anchor=anchor,
                  stroke_width=stroke, stroke_fill=stroke_fill)
        return draw.textbbox(xy, s, font=fnt, anchor=anchor)
    x, y = xy
    total = 0
    widths = []
    for ch in s:
        w = draw.textlength(ch, font=fnt)
        widths.append(w)
        total += w + spacing
    total -= spacing
    if anchor[0] == "m":
        x -= total / 2
    elif anchor[0] == "r":
        x -= total
    for ch, w in zip(s, widths):
        draw.text((x, y), ch, font=fnt, fill=fill, anchor="l" + anchor[1],
                  stroke_width=stroke, stroke_fill=stroke_fill)
        x += w + spacing
    return (xy[0], xy[1], total)


def soft_shadow(text_layer, blur=18, opacity=150):
    alpha = text_layer.split()[3]
    shadow = Image.new("RGBA", text_layer.size, (0, 0, 0, 0))
    shadow.putalpha(alpha.point(lambda v: int(v * opacity / 255)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(blur))
    return shadow


def base_layer():
    return Image.new("RGBA", (W, H), (0, 0, 0, 0))


def compose_shadowed(layer):
    """Returns a copy of layer with a soft black shadow beneath its ink."""
    out = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    out.alpha_composite(soft_shadow(layer))
    out.alpha_composite(layer)
    return out


def title_card():
    layer = base_layer()
    # Scrim: darkens the top half so the type stays readable over the hero car.
    scrim = Image.new("L", (W, 560), 0)
    sd = ImageDraw.Draw(scrim)
    for yy in range(560):
        sd.line([(0, yy), (W, yy)], fill=int(185 * (1.0 - (yy / 560.0)) ** 1.35))
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shade.paste((6, 4, 9, 255), (0, 0), scrim)
    layer.alpha_composite(shade)
    d = ImageDraw.Draw(layer)
    y = 42
    text(d, (W // 2, y), "A LAN RACING FILM", font(LATIN, 28), AMBER + (225,),
         spacing=8, anchor="ma")
    text(d, (W // 2, y + 42), "暮光公路", font(CN, 122), WHITE + (255,), anchor="ma")
    text(d, (W // 2, y + 200), "DUSK RIDGE", font(LATIN, 58), AMBER + (255,),
         spacing=14, anchor="ma")
    d.line([(W // 2 - 200, y + 286), (W // 2 + 200, y + 286)], fill=AMBER + (170,), width=2)
    text(d, (W // 2, y + 306), "九款车型 · 两条赛道 · 一个夜晚",
         font(CN_LIGHT, 30), WHITE + (210,), anchor="ma")
    return compose_shadowed(layer)


CARS = [
    ("LUCE SPIDER", "V8 · 300 KM/H", "01"),
    ("COUNTACH", "V12 · 310 KM/H", "02"),
    ("911", "水平对置六缸 · 306 KM/H", "03"),
    ("GT-R NISMO", "双涡轮 V6 · 300 KM/H", "04"),
    ("AE86 TRUENO", "4A-GE · 204 KM/H", "05"),
    ("MUSTANG BOSS 429", "7.0 L V8 · 305 KM/H", "06"),
    ("TOYOTA REIZ", "V6 后驱 · 298 KM/H", "07"),
    ("YANGWANG U9X", "四电机 · 305 KM/H", "08"),
    ("BASTION B6 APC", "重型装甲 · 212 KM/H · 320 耐久", "09"),
]


def lower_third(index, name, spec):
    layer = base_layer()
    d = ImageDraw.Draw(layer)
    # Soft dark gradient behind the type so it reads over any backdrop.
    grad = Image.new("L", (W, 360), 0)
    gd = ImageDraw.Draw(grad)
    for yy in range(360):
        gd.line([(0, yy), (W, yy)], fill=int(150 * (yy / 360) ** 1.6))
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shade.paste((5, 4, 8, 255), (0, H - 360), grad)
    layer.alpha_composite(shade)

    x = 108
    y = 856
    d.rectangle([x, y + 6, x + 5, y + 132], fill=AMBER + (255,))
    x += 30
    text(d, (x, y), "%s / %02d" % (index, len(CARS)), font(LATIN, 28), AMBER + (240,), spacing=5)
    text(d, (x, y + 38), name, font(LATIN, 86), WHITE + (255,), spacing=1)
    text(d, (x, y + 140), spec, font(CN_LIGHT, 30), DIM + (240,))
    return layer


def section_card(cn, en, meta):
    layer = base_layer()
    d = ImageDraw.Draw(layer)
    x, y = 96, 92
    d.line([(x, y), (x + 46, y)], fill=AMBER + (255,), width=4)
    text(d, (x + 66, y - 13), "RACE 01 · 6 CARS", font(LATIN, 24), AMBER + (235,), spacing=5)
    text(d, (x, y + 18), cn, font(CN, 92), WHITE + (255,))
    text(d, (x + 4, y + 128), en, font(LATIN, 34), DIM + (235,), spacing=7)
    text(d, (x + 4, y + 192), meta, font(CN_LIGHT, 24), DIM + (210,))
    return compose_shadowed(layer)


def section_card_coast():
    layer = base_layer()
    d = ImageDraw.Draw(layer)
    x, y = 96, 92
    d.line([(x, y), (x + 46, y)], fill=AMBER + (255,), width=4)
    text(d, (x + 66, y - 13), "RACE 02 · 6 CARS", font(LATIN, 24), AMBER + (235,), spacing=5)
    text(d, (x, y + 18), "晨风海岸", font(CN, 92), WHITE + (255,))
    text(d, (x + 4, y + 128), "DAWN COAST", font(LATIN, 34), DIM + (235,), spacing=7)
    text(d, (x + 4, y + 192), "8.7 KM · 海风与长弯", font(CN_LIGHT, 24), DIM + (210,))
    return compose_shadowed(layer)


def end_card():
    layer = Image.new("RGBA", (W, H), INK + (255,))
    px = layer.load()
    # Vertical ember gradient with a warm glow low on the frame.
    for y in range(H):
        t = y / (H - 1)
        r = int(12 + 26 * t ** 1.7)
        g = int(10 + 13 * t ** 1.9)
        b = int(16 + 13 * t ** 1.6)
        for x in range(0, W, 4):
            px[x, y] = (r, g, b, 255)
            if x + 1 < W:
                px[x + 1, y] = (r, g, b, 255)
            if x + 2 < W:
                px[x + 2, y] = (r, g, b, 255)
            if x + 3 < W:
                px[x + 3, y] = (r, g, b, 255)
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([W // 2 - 620, H - 330, W // 2 + 620, H + 330], fill=(196, 88, 40, 90))
    glow = glow.filter(ImageFilter.GaussianBlur(150))
    layer.alpha_composite(glow)

    # Sparse embers.
    rng = random.Random(7)
    spark = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(spark)
    for _ in range(90):
        x = rng.uniform(0, W)
        y = rng.uniform(H * 0.45, H)
        r = rng.uniform(0.6, 2.2)
        a = int(rng.uniform(20, 80))
        sd.ellipse([x - r, y - r, x + r, y + r], fill=(255, 170, 110, a))
    layer.alpha_composite(spark)

    d = ImageDraw.Draw(layer)
    text(d, (W // 2, 268), "A LAN RACING FILM", font(LATIN, 30), AMBER + (225,),
         spacing=9, anchor="ma")
    text(d, (W // 2, 330), "暮光公路", font(CN, 132), WHITE + (255,), anchor="ma")
    text(d, (W // 2, 492), "DUSK RIDGE", font(LATIN, 62), AMBER + (255,),
         spacing=16, anchor="ma")
    d.line([(W // 2 - 230, 600), (W // 2 + 230, 600)], fill=AMBER + (140,), width=2)
    text(d, (W // 2, 632), "LOCAL NETWORK RACING · 6 PLAYERS",
         font(LATIN, 34), DIM + (235,), spacing=5, anchor="ma")
    text(d, (W // 2, 700), "九款车型，两条赛道，一个夜晚。",
         font(CN_LIGHT, 34), WHITE + (220,), anchor="ma")
    text(d, (W // 2, 790), "带上朋友，现在发车。",
         font(CN, 46), AMBER + (255,), anchor="ma")
    text(d, (W // 2, 930), "LUCE SPIDER   ·   COUNTACH   ·   911   ·   GT-R NISMO   ·   AE86 TRUENO",
         font(LATIN, 25), (150, 138, 132, 255), spacing=2, anchor="ma")
    text(d, (W // 2, 966), "FORD MUSTANG BOSS 429   ·   TOYOTA REIZ   ·   YANGWANG U9X   ·   BASTION B6 APC",
         font(LATIN, 25), (150, 138, 132, 255), spacing=2, anchor="ma")
    text(d, (W // 2, 1018), "GODOT 4.6 · 2026", font(LATIN, 22),
         (110, 100, 96, 255), spacing=4, anchor="ma")
    return layer


def main():
    os.makedirs(OUT, exist_ok=True)
    title_card().save(os.path.join(OUT, "title.png"))
    for i, (name, spec, idx) in enumerate(CARS):
        lower_third(idx, name, spec).save(os.path.join(OUT, "car_%d.png" % (i + 1)))
    section_card("暮光公路", "TWILIGHT RIDGE", "1.8 KM · 落日与峡谷").save(
        os.path.join(OUT, "sec_sunset.png"))
    section_card_coast().save(os.path.join(OUT, "sec_coast.png"))
    end_card().save(os.path.join(OUT, "end.png"))
    print("overlays written to", OUT)


if __name__ == "__main__":
    main()
