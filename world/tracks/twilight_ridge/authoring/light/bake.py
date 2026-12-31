"""Run after collect.gd, from the repository root. Requires NumPy and Pillow."""
from pathlib import Path
import struct

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


# Same bounds as twilight_contact.gdshaderinc. Rasterize at 3x to retain fine poles.
SIZE = (2048, 1024)
SCALE = 8
BOUNDS = np.array([-384, -352])
OUTPUT = Path(__file__).resolve().parents[2] / "assets/light/ground.png"


def canvas():
    return Image.new("L", tuple(3 * n for n in SIZE))


def stamp(layer, triangles):
    draw = ImageDraw.Draw(layer)
    pixels = ((triangles - BOUNDS) * SCALE).reshape(-1, 6)
    for triangle in pixels.tolist():
        draw.polygon(triangle, fill=255)


def lamps(layer, triangles):
    # Only the warm, low windows and the undersides of the street luminaires.
    draw = ImageDraw.Draw(layer)
    for tri in triangles:
        x, y, z = tri.mean(axis=0)
        if abs(y - 5.598) < 0.012:
            radius = 2.3
        elif 0.8 < y < 3.4 and np.ptp(tri[:, 1]) > 0.75:
            radius = 1.45
        else:
            continue
        u, v = (np.array([x, z]) - BOUNDS) * SCALE
        r = radius * SCALE
        draw.ellipse((u - r, v - r, u + r, v + r), fill=255)


def bake():
    sun, contact, light = canvas(), canvas(), canvas()
    with open("builds/Temp/twilight/sun.bin", "rb") as source:
        x, y, z = struct.unpack("<fff", source.read(12))
        slope = np.array([x, z]) / y
        while header := source.read(8):
            glow, size = struct.unpack("<II", header)
            geom = np.frombuffer(source.read(size), "<f4").reshape(-1, 3, 3)
            if glow:
                lamps(light, geom)
                continue
            # Discard horizontal pavement. Project onto the flat racing surface;
            # clamp below-ground foundations so they don't extend towards the sun.
            geom = geom[geom[:, :, 1].max(axis=1) > 0.06]
            height = geom[:, :, 1:2]
            ground = geom[:, :, ::2]
            stamp(sun, ground - np.maximum(height, 0) * slope)
            stamp(contact, ground[height.min(axis=(1, 2)) < 0.55])

    def soften(channel, metres):
        image = channel.resize(SIZE, Image.Resampling.BOX)
        return image.filter(ImageFilter.GaussianBlur(metres * SCALE / 3))

    result = Image.merge("RGB", (soften(sun, 0.29), soften(contact, 0.62), soften(light, 1.5)))
    assert all(low == 0 and high > 120 for low, high in result.getextrema())
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    result.save(OUTPUT, optimize=True)
    print(OUTPUT, result.getextrema(), OUTPUT.stat().st_size)


if __name__ == "__main__":
    bake()
