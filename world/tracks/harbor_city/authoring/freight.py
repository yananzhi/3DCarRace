"""Grayscale masks: coating, surface rust, stencil. Bake with Pillow + NumPy."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

TRACK = Path(__file__).resolve().parents[1]
FONT = TRACK.parents[2] / "art/fonts/BarlowCondensed-BoldItalic.ttf"
rng = np.random.default_rng(407)
sheet = Image.new("RGB", (2048, 2048))

# Four liveries. Each strip contains a 6 m side and a 2.44 m pair of doors.
for i, (line, serial) in enumerate([
    ("ESTUARY", "ESRU  301764 3"), ("NORTH PIER", "NPRU  820451 6"),
    ("", "DSKU  042271 0"), ("SEAFORTH", "SFTU  611405 8"),
]):
    mask = Image.new("L", (2048, 512))
    d = ImageDraw.Draw(mask)

    def stencil(x, y, text, size):
        d.text((x, y), text, font=ImageFont.truetype(str(FONT), size), fill=246, anchor="lt")

    stencil(100 if i == 0 else 320, 146, line, 118)
    stencil(63, 52, serial, 26)
    stencil(63, 88, "22G1", 23)
    # Door leaves and their capacity plate, clear of locking rods.
    stencil(1524, 58, serial, 18)
    stencil(1524, 82, "22G1", 21)
    for j, label in enumerate(["MAX GR   30 480 KG", "TARE       2 250 KG", "NET        28 230 KG", "CU CAP       33.2 M3"]):
        stencil(1528, 166 + j * 21, label, 14)
    stencil(1280, 362, line, 20)
    d.rectangle((1287, 405, 1387, 452), outline=208, width=3)
    for y in range(413, 448, 7):
        d.line((1296, y, 1370, y), fill=204, width=2)
    for x in [44, 1120, 1238, 1658]:
        for j in range(3):
            d.polygon([(x + j * 13, 16), (x + j * 13 + 8, 16),
                       (x + j * 13, 31), (x + j * 13 - 8, 31)], fill=233)
    y = np.arange(512)[:, None]
    # Coating wear follows water draining from the top rail and dirt kicked up at the sill.
    edge = np.exp(-np.minimum(y, 511 - y) / 29)
    grain = rng.standard_normal(mask.size[::-1])
    streak = np.asarray(Image.fromarray(rng.integers(0, 256, (7, 440), dtype=np.uint8))
                        .resize(mask.size, Image.Resampling.BILINEAR)) / 255
    coating = 220 + 7 * grain + 40 * (streak - 0.5) - 90 * edge
    rust = np.clip((streak + edge * 0.55 + grain * 0.045 - 0.87) * 390, 0, 200)
    ink = np.maximum(0, np.asarray(mask) - rust - np.abs(grain) * 12)
    data = np.stack((coating.clip(0, 255), rust, ink), axis=-1).astype(np.uint8)
    sheet.paste(Image.fromarray(data), (0, i * 512))

sheet.resize((1024, 1024), Image.Resampling.LANCZOS).save(TRACK / "freight_masks.png", optimize=True)
