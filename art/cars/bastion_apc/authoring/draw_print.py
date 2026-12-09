"""Regenerate the single opaque printed-label sheet with Pillow and the project's Barlow font."""
from pathlib import Path
import math
import random

from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = Path(__file__).resolve().parent
FONT = ROOT.parents[2] / 'fonts/BarlowCondensed-BoldItalic.ttf'
SIZE = (1024, 512)
PLATES = {
    'side': (4, 4, 512, 100), 'bow': (520, 4, 1018, 88),
    'tail': (520, 94, 1018, 164), 'serial': (4, 106, 316, 163),
    'tach': (4, 173, 256, 425), 'speed': (260, 173, 512, 425),
    'console': (522, 173, 1018, 405), 'small': (520, 416, 1018, 503),
    'dash': (4, 437, 511, 505)
}
PARCHMENT, OCHRE, SAGE = '#e5dfbb', '#edac56', '#afc9bc'
BG, EDGE = '#252b28', '#535b4e'
fonts = {}


def font(size):
    if size not in fonts:
        fonts[size] = ImageFont.truetype(str(FONT), size)
    return fonts[size]


def text(d, x, y, s, size, fill=PARCHMENT, anchor='lt'):
    d.text((x, y), s, fill=fill, font=font(size), anchor=anchor, stroke_width=0)


def plate(im, name, base):
    x, y, r, b = PLATES[name]
    tile = Image.new('RGB', (r-x, b-y), base)
    return tile, ImageDraw.Draw(tile)


def paste(im, tile, name):
    im.paste(tile, PLATES[name][:2])


def main():
    im = Image.new('RGB', SIZE, BG)
    for name in ('side', 'bow', 'tail', 'serial', 'small', 'dash'):
        tile, d = plate(im, name, BG)
        w, h = tile.size
        d.rectangle((3, 3, w-4, h-4), outline=EDGE, width=2)
        if name == 'side':
            d.polygon([(12, h-12), (34, 12), (87, 12), (57, h-12)], fill=OCHRE)
            d.polygon([(41, h-26), (50, 41), (59, 33), (68, 23), (56, 48), (56, 53)], fill=BG)
            text(d, 99, 9, 'BASTION', 58)
            text(d, 102, 68, 'DUSK RIDGE   /   OVERLAND DIVISION', 17, SAGE)
            d.line((352, 16, 352, h-16), fill=EDGE, width=3)
            text(d, 385, 6, '06', 75, OCHRE)
        elif name == 'bow':
            text(d, 18, 9, 'B / 06', 62, OCHRE)
            text(d, w-18, 23, 'DUSK RIDGE', 40, anchor='rt')
        elif name == 'tail':
            text(d, 19, 9, 'B6', 48, OCHRE)
            text(d, w-16, 12, 'BASTION  /  RIDGE WORKS', 41, anchor='rt')
        elif name == 'serial':
            text(d, 12, 9, '06   /   SERIES B', 33)
            for i in range(14):
                x = 214 + i*6
                d.line((x, 12, x, h-11), fill=SAGE, width=3 if i % 3 else 1)
        elif name == 'dash':
            text(d, 11, 9, 'BASTION', 49)
            text(d, w-13, 15, 'B6   /   SERIES 06', 34, OCHRE, 'rt')
        else:
            text(d, 15, 9, 'MAIN DRIVE', 38)
            text(d, 17, 55, 'TRANSMISSION   /   LINK STATUS', 16, SAGE)
            for i, color in enumerate(('#acbaab', '#aebd8a', OCHRE)):
                x = 316 + i*55
                d.rounded_rectangle((x, 22, x+32, 62), radius=6, fill=color)
        paste(im, tile, name)
    for name, top in [('tach', 8), ('speed', 240)]:
        tile, d = plate(im, name, '#292e2c')
        w, h = tile.size
        c = w/2
        d.ellipse((6, 6, w-7, h-7), fill='#202723', outline='#89937e', width=3)
        d.arc((16, 16, w-17, h-17), 150, 390, fill='#58685b', width=3)
        for i in range(49):
            angle = math.radians(150 + i*5)
            major = i % 6 == 0
            color = OCHRE if i > 38 else PARCHMENT
            def polar(radius):
                return (c+math.cos(angle)*radius, c+math.sin(angle)*radius)
            d.line((polar(105), polar(89 if major else 98)), fill=color, width=4 if major else 2)
            if major:
                text(d, *polar(73), str(round(i*top/48)), 22, color, 'mm')
        text(d, c, 150, 'x 1000' if name == 'tach' else 'km/h', 20, OCHRE, 'mm')
        text(d, c, 174, 'RPM' if name == 'tach' else 'B / 06', 15, SAGE, 'mm')
        d.ellipse((c-8, c-8, c+8, c+8), fill='#89937e')
        paste(im, tile, name)
    tile, d = plate(im, 'console', '#25302b')
    w, h = tile.size
    d.rectangle((6, 6, w-7, h-7), outline='#758477', width=3)
    text(d, 18, 18, 'CHASSIS', 34, SAGE)
    text(d, w-18, 22, 'B6 / SYS', 23, OCHRE, 'rt')
    d.line((18, 60, w-18, 60), fill='#617467', width=2)
    d.polygon([(95, 72), (155, 72), (169, 91), (169, 189), (154, 203),
               (97, 203), (82, 188), (82, 91)], outline=SAGE, width=3)
    d.line((113, 82, 113, 191), fill='#5e7568', width=3)
    d.line((138, 82, 138, 191), fill='#5e7568', width=3)
    for y in (84, 125, 167):
        for x in (65, 170):
            d.rectangle((x, y, x+16, y+24), fill=SAGE)
    for i, (s, n) in enumerate([('BUS', 8), ('DRIVE', 7), ('AUX', 5)]):
        y = 86+i*40
        text(d, 214, y, s, 22, SAGE)
        for j in range(9):
            x = 310+j*15
            d.rectangle((x, y+2, x+10, y+18), fill=OCHRE if j < n else '#435248')
    paste(im, tile, 'console')
    # Subtle ink grain softens the labels up close without adding transparent surfaces.
    pix = im.load()
    rng = random.Random(601)
    for _ in range(10000):
        x, y = rng.randrange(1024), rng.randrange(512)
        noise = rng.randrange(-7, 6)
        pix[x, y] = tuple(max(0, min(255, p+noise)) for p in pix[x, y])
    im.save(ROOT / 'bastion_print.png', optimize=True)
    # Neutral baked paint variation retains its value when the garage changes hue.
    width=256
    coarse=Image.new('L',(16,16))
    coarse.putdata([rng.randrange(207,255) for _ in range(256)])
    field=coarse.resize((width,width),Image.Resampling.BICUBIC).filter(ImageFilter.GaussianBlur(2))
    values=[]
    for index,n in enumerate(field.getdata()):
        grain=rng.randrange(-6,7)
        values.append(max(0,min(255,n+grain)))
    field.putdata(values)
    brush=ImageDraw.Draw(field)
    for k in range(150):
        x,y=rng.randrange(width),rng.randrange(width)
        brush.line((x,y,x+rng.randrange(1,5),y+rng.randrange(-1,2)),fill=rng.randrange(142,192),width=1)
    field.save(ROOT/'bastion_field.png',optimize=True)


if __name__ == '__main__':
    main()
