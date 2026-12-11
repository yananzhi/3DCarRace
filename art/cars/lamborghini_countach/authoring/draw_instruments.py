"""Draw the original dial faces, factory markings and Italian rear plate (requires Pillow)."""
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
FONT = HERE.parents[3] / 'art/fonts/BarlowCondensed-BoldItalic.ttf'
image = Image.new('RGB', (1024, 1024), '#18191a')
pen = ImageDraw.Draw(image)
ivory, orange, gold = '#ede5c8', '#f0793b', '#e7b957'


def label(at, s, px, fill=ivory):
    pen.text(at, s, font=ImageFont.truetype(str(FONT), px), fill=fill, anchor='mm')


def dial(cx, cy, radius, maximum, divisions, unit, small=False, reading=None):
    def radial(angle, fraction):
        return (cx + math.sin(angle) * radius * fraction, cy - math.cos(angle) * radius * fraction)

    pen.ellipse((cx-radius, cy-radius, cx+radius, cy+radius), fill='#191a19', outline='#928573', width=3)
    for i in range(divisions * 5 + 1):
        fraction = i / (divisions * 5)
        angle = math.radians(-120 + 240 * fraction)
        major = i % 5 == 0
        ink = orange if unit.startswith('GIRI') and fraction >= .8125 else ivory
        pen.line((radial(angle, .78 if major else .866), radial(angle, .95)), fill=ink, width=5 if major else 2)
        if major:
            label(radial(angle, .65), str(round(maximum * fraction)), int(radius*(.23 if small else .17)))
    label((cx, cy+radius*.31), unit, round(radius*.14), '#ccbe9e')
    if not small:
        label((cx, cy+radius*.50), 'VEGLIA', 21, '#b09f7d')
        label((cx, cy+radius*.62), 'BORLETTI', 13, '#b09f7d')
    if reading:
        angle = math.radians(-120 + 240 * reading)
        pen.line(((cx, cy), radial(angle, .84)), fill=orange, width=4)
        pen.ellipse((cx-5, cy-5, cx+5, cy+5), fill='#afa48c')


dial(256, 256, 247, 8, 8, 'GIRI x 1000')
dial(768, 256, 247, 240, 12, 'km/h')
for i, (unit, maximum, value) in enumerate([('OLIO', 10, .48), ('ACQUA', 120, .68), ('BENZ.', 100, .78)]):
    dial(90+i*180, 602, 80, maximum, 4, unit, True, value)

# Gold and black shield, with a hand-drawn silhouette of a charging bull.
shield = [(543, 531), (571, 519), (605, 520), (636, 531), (631, 582), (617, 610), (590, 631), (560, 610), (547, 583)]
pen.polygon(shield, fill=gold)
pen.polygon([(590+(x-590)*.89, 575+(y-575)*.90) for x,y in shield], fill='#1b1c19')
label((590, 540), 'LAMBORGHINI', 12, gold)
bull = [(557,564),(561,560),(565,565),(571,562),(578,554),(587,554),(593,557),(604,559),(612,557),(615,560),
        (622,554),(621,561),(623,563),(628,560),(625,566),(619,569),(615,576),(609,574),(605,571),
        (600,579),(602,588),(612,592),(611,595),(598,590),(594,583),(590,576),(580,577),(575,584),
        (567,589),(566,597),(561,597),(563,585),(569,578),(567,570),(565,568),(560,569),(554,565)]
pen.polygon(bull, fill=gold)
pen.rectangle((660, 522, 1007, 608), fill='#171a18', outline='#b7b2a3', width=4)
label((834, 565), 'MO  •  5000', 58)
pen.rectangle((10, 702, 506, 772), fill='#191b1c')
label((258, 735), 'Lamborghini', 62, '#e3d7bb')
pen.rectangle((10, 788, 502, 863), fill='#1b1c1c')
label((256, 826), 'countach  5000 QV', 50, '#d5caba')
# Small console legend and period switchgear.
pen.rectangle((540, 660, 1010, 880), fill='#262522')
label((775, 695), 'QUATTROVALVOLE', 42, ivory)
pen.line((563, 729, 988, 729), fill='#bc8850', width=3)
for i, text in enumerate(['VENT.', 'TEMP.', 'LUC I']):
    label((618 + 149*i, 751), text, 23)
    for j in range(8):
        pen.line((567+149*i+j*13, 794, 567+149*i+j*13, 802+j), fill='#aa9b84', width=2)
    pen.rounded_rectangle((566+149*i, 821, 674+149*i, 834), radius=5, fill='#0c0e0d')
    pen.rectangle((603+149*i, 812, 614+149*i, 844), fill='#b0a18c')
label((265, 931), 'DISEGNO   BERTONE', 45, '#d2c5a5')
image.save(HERE/'qv_print.png', optimize=True)
