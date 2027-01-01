"""Run after collect.gd. Optional argument: path to the lab's sun.bin."""
from pathlib import Path
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


# Match harbor_ground.gdshaderinc. Supersample slender piers and light poles.
SIZE = (1536, 1024)
ORIGIN = np.array([-384, -416])
SCALE = 6
OUTPUT = Path(__file__).resolve().parents[2] / "harbor_light.png"


def raster(triangles, blur):
    image = Image.new("L", tuple(3 * n for n in SIZE))
    draw = ImageDraw.Draw(image)
    for points in ((triangles - ORIGIN) * SCALE).reshape(-1, 6).tolist():
        draw.polygon(points, fill=255)
    return image.resize(SIZE, Image.Resampling.BOX).filter(ImageFilter.GaussianBlur(blur * 2))


def bake(source):
    with source.open("rb") as stream:
        x, y, z, count = struct.unpack("<fffI", stream.read(16))
        lamps = np.frombuffer(stream.read(12 * count), "<f4").reshape(-1, 3)
        mesh = np.frombuffer(stream.read(), "<f4").reshape(-1, 3, 3)
    height = mesh[:, :, 1:2]
    footprint = mesh[:, :, ::2]
    projection = footprint - np.maximum(height, 0) * np.array([x, z]) / y
    shadow = raster(projection[height.max(axis=(1, 2)) > 0.3], 0.38)
    contact = raster(footprint[height.min(axis=(1, 2)) < 0.55], 0.75)
    glow = Image.new("L", SIZE)
    draw = ImageDraw.Draw(glow)
    for lx, ly, lz in lamps:
        u, v = (np.array([lx, lz]) - ORIGIN) * 2
        # The higher soffit lamps form a dim strip, not a second line of suns.
        draw.ellipse((u - 5, v - 5, u + 5, v + 5), fill=255 if ly < 8 else 94)
    glow = glow.filter(ImageFilter.GaussianBlur(3.7))
    image = Image.merge("RGB", (shadow, contact, glow))
    if not all(low == 0 and high > 100 for low, high in image.getextrema()):
        raise ValueError("Missing ground-light channel")
    image.save(OUTPUT, optimize=True)
    print(OUTPUT.name, image.getextrema(), OUTPUT.stat().st_size)


if __name__ == "__main__":
    bake(Path(sys.argv[1] if len(sys.argv) > 1 else "builds/Temp/harbor/sun.bin"))
