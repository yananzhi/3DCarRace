"""Draw the original factory print, dial faces, trim labels, and Fujiwara livery.
Requires Pillow. Optional arguments are a Mincho CJK font and a condensed Latin font.
The resulting PNGs are embedded in the GLBs by build_ae86.py.
"""
import random
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).parent
SUP = Path('/System/Library/Fonts/Supplemental')
jp_path = Path(sys.argv[1]) if len(sys.argv) > 1 else next(Path('/System/Library/Fonts').glob('*明朝*'))
latin_path = Path(sys.argv[2]) if len(sys.argv) > 2 else SUP / 'DIN Condensed Bold.ttf'


def latin(size):
    return ImageFont.truetype(str(latin_path), size)


def jp(size):
    try:
        return ImageFont.truetype(str(jp_path), size, index=2)
    except OSError:
        return ImageFont.truetype(str(jp_path), size)


def center(draw, pos, string, font, fill):
    bounds = draw.textbbox((0, 0), string, font=font)
    draw.text((pos[0] - (bounds[0] + bounds[2]) / 2, pos[1] - (bounds[1] + bounds[3]) / 2),
              string, font=font, fill=fill)


# A single masked layer keeps the handbill's white background repaintable.
art = Image.new('RGBA', (1728, 224), (18, 19, 18, 0))
draw = ImageDraw.Draw(art)
main, small = '藤原とうふ店', '（自家用）'
f, g = jp(194), jp(97)
x = 12
y = 185
draw.text((x, y), main, font=f, anchor='ls', fill=(15, 16, 15, 255), stroke_width=1, stroke_fill=(15, 16, 15, 255))
x += draw.textlength(main, font=f) - 16
draw.text((x, y - 7), small, font=g, anchor='ls', fill=(15, 16, 15, 255))
box = art.getchannel('A').getbbox()
art = art.crop((max(0, box[0]-4), max(0, box[1]-4), min(art.width, box[2]+4), min(art.height, box[3]+4)))
art.resize((1536, 188), Image.Resampling.LANCZOS).save(OUT/'ae86_fujiwara.png', optimize=True)

# Pixel rectangles are shared with the Blender script; UVs are inset from each cell edge.
im = Image.new('RGB', (1024, 1024), '#17191b')
d = ImageDraw.Draw(im)
d.rounded_rectangle((5, 5, 505, 251), 12, fill='#e7e6d9', outline='#747c6f', width=6)
d.rounded_rectangle((15, 14, 495, 239), 5, outline='#b9bbab', width=2)
center(d, (253, 64), '群馬 55', jp(66), '#29412f')
center(d, (66, 169), 'お', jp(55), '#304933')
center(d, (299, 164), '13-954', latin(128), '#263e31')
for x in (48, 465):
    d.ellipse((x-6, 40, x+6, 52), fill='#6a746c')
    d.line((x-3, 46, x+3, 46), fill='#bcc1b6', width=2)
d.rectangle((512, 0, 1023, 78), fill='#1d2224')
center(d, (768, 40), 'T R U E N O', latin(58), '#e0e0d8')
d.rectangle((512, 80, 1023, 150), fill='#202426')
center(d, (768, 113), 'TOYOTA   SPRINTER', latin(43), '#dbddd6')
d.rectangle((512, 152, 1023, 222), fill='#23272a')
center(d, (766, 188), 'GT  APEX   TWIN CAM 16', latin(37), '#dedfd8')
d.rectangle((512, 224, 1023, 321), fill='#252a2d')
center(d, (768, 255), 'TWIN CAM 16', latin(45), '#e4e6e0')
center(d, (767, 299), 'T O Y O T A', latin(22), '#aaa9a1')


def gauge(x0, tach):
    x, y, r = x0 + 249, 575, 207
    d.ellipse((x-r-12, y-r-12, x+r+12, y+r+12), fill='#0c1012', outline='#484c49', width=4)
    d.ellipse((x-r-3, y-r-3, x+r+3, y+r+3), fill='#191e20', outline='#282e2e', width=3)
    sectors = 8 if tach else 12
    for idx in range(sectors*5+1):
        frac = idx/(sectors*5)
        a = math.radians(210 - 240*frac)
        direct = (math.cos(a), -math.sin(a))
        major = idx % 5 == 0
        col = '#f07547' if tach and frac >= .85 else '#e4ddc2' if major else '#b4b29e'
        inner = r-(25 if major else 12)
        d.line((x+inner*direct[0], y+inner*direct[1], x+r*direct[0],
               y+r*direct[1]), fill=col, width=5 if major else 2)
        if major:
            n = idx//5
            num = str(n if tach else n*20)
            center(d, (x+(r-50)*direct[0], y+(r-50)*direct[1]), num, latin(39 if tach else 28), col)
    center(d, (x, y+(54 if tach else 40)), '×1000 r/min' if tach else 'km/h', latin(25), '#d1ccb8')
    if tach:
        center(d, (x, y+108), 'TOYOTA', latin(19), '#87918a')
    else:
        d.rounded_rectangle((x-54, y+80, x+54, y+110), 4, fill='#0d1011', outline='#4a514b', width=2)
        center(d, (x, y+95), '0 8 6 5 1 2', latin(18), '#cec9b7')


gauge(0, True)
gauge(511, False)
for row, words in enumerate(('FM   76.0   80   84   88   92 MHz', 'COLD     •    •    •     HOT', 'OFF    LO    II    III    HI', 'VENT      HEAT      DEF', 'T O Y O T A    E T R')):
    cy = 815+row*43
    d.rectangle((0, cy, 700, cy+41), fill='#252c2d')
    center(d, (350, cy+20), words, latin(29), '#c3c7af')
d.rectangle((703, 815, 1023, 1023), fill='#272d30')
center(d, (862, 875), 'T R U E N O', latin(43), '#d5d6cf')
center(d, (864, 934), 'GT  APEX', latin(33), '#c49462')
im.save(OUT/'ae86_markings.png', optimize=True)

# A repeatable unwrapped touring-tire tread, with circumferential rain channels,
# staggered shoulder cuts and much finer concentric mould marks on the sidewalls.
rng = random.Random(1983)
tw, th = 512, 256
rubber = Image.new('RGB', (tw, th))
heights = [[0.0]*tw for _ in range(th)]
pixels = rubber.load()
for y in range(th):
    v = y/(th-1)
    transverse = abs(v-.5)
    for x in range(tw):
        phase = (x/tw*48 + transverse*5.1 + (.45 if v > .5 else 0)) % 1.0
        wear = rng.randrange(-5, 6)
        channel = min(abs(transverse-c) for c in (.044, .139, .240))
        ring = (transverse*116) % 1
        on_tread = transverse < .245
        groove = 0.0
        if on_tread:
            groove = max(max(0, 1-channel/.007), max(0, 1-min(phase, 1-phase)/.105))
        elif transverse < .306:
            groove = max(0, 1-min(phase, 1-phase)/.105) * (1-(transverse-.245)/.061)
        else:
            groove = .19 if ring < .17 else 0
        value = int((43 if on_tread else 40) + wear*.56 - groove*13)
        pixels[x, y] = (value, value+1, value+1)
        heights[y][x] = -groove*.76 + wear*.006
rubber.save(OUT/'ae86_rubber.png', optimize=True)
normal = Image.new('RGB', (tw, th))
norm = normal.load()
for y in range(th):
    for x in range(tw):
        dx = (heights[y][(x-1) % tw] - heights[y][(x+1) % tw])*.56
        dy = (heights[min(th-1, y+1)][x] - heights[max(0, y-1)][x])*.62
        length = math.sqrt(dx*dx+dy*dy+1)
        norm[x, y] = tuple(round(127.5*(1+t/length)) for t in (dx, dy, 1))
normal.save(OUT/'ae86_rubber_normal.png', optimize=True)
