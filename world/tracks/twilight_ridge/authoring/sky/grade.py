"""Grade Poly Haven's Evening Road 01 (Pure Sky), 4K Radiance, for Twilight Ridge.

Input, CC0: https://polyhaven.com/a/evening_road_01_puresky
Photography: Sergej Majboroda. Sky edits: Jarod Guest.
Run from the project root with NumPy and Pillow. No network needed.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter


def read_sky(path):
    """Read the upper half of a Radiance -Y +X panorama (scanline RLE)."""
    with path.open("rb") as stream:
        assert stream.readline().strip() == b"#?RADIANCE"
        while stream.readline().strip():
            pass
        assert stream.readline().strip() == b"-Y 2048 +X 4096"
        rgb = np.empty((1024, 4096, 3), np.float32)
        for row in rgb:
            assert stream.read(4) == b"\x02\x02\x10\x00"
            planes = bytearray()
            while len(planes) < 4096 * 4:
                count = stream.read(1)[0]
                if count == 0:
                    raise ValueError("Invalid Radiance run")
                if count > 128:
                    planes.extend(stream.read(1) * (count - 128))
                else:
                    planes.extend(stream.read(count))
            pixels = np.frombuffer(planes, np.uint8).reshape(4, -1).T
            row[:] = np.ldexp(pixels[:, :3].astype(np.float32), pixels[:, 3:4].astype(np.int16) - 136)
    return rgb


def grade(sky):
    # Keep a single sun. The brightest break in the clouds is centred on the
    # direction of the game's disk; the shader adds the core and aureole.
    y, x = np.unravel_index(sky[:, :, 1].argmax(), sky.shape[:2])
    sky = np.roll(sky, 2048 - x, axis=1)
    alt = (1023.5 - np.arange(1024, dtype=np.float32)) / 1024
    source_sun = alt[y]
    sun = np.arcsin(0.127 / np.linalg.norm([0.817, 0.127, -0.562])) * 2 / np.pi
    # Stretch only the lower sky; preserve the horizon, zenith and smooth slope.
    src = alt + (source_sun - sun) * alt * (1 - alt) / (sun * (1 - sun))
    rows = np.clip(1023.5 - 1024 * src, 0, 1022.999)
    start = rows.astype(int)
    t = (rows - start).astype(np.float32)[:, None, None]
    sky = sky[start] * (1 - t) + sky[start + 1] * t
    angle = (np.arange(4096, dtype=np.float32) - 2048) * np.pi / 2048
    forward = np.maximum(0, np.cos(angle))[None, :, None]
    height = alt[:, None, None]
    warmth = forward ** 3 * np.exp(-height * 3.3)
    # Mild shoulder keeps bright cloud rims distinct. Warm the lower layer
    # towards the setting sun, retain the blue-grey shadows on the other side.
    gain = np.array([1.19, 0.85, 0.97], np.float32) + warmth * np.array([2.1, -0.17, -0.68], np.float32)
    sky *= gain
    sky = (sky / (2.60 + sky)) ** 0.65
    # Restore local contrast lost to the shoulder, especially on the bright
    # side of the cloud deck. Wrap the blur so it doesn't introduce a seam.
    luma = sky @ np.array([0.30, 0.59, 0.11], np.float32)
    padded = np.pad(luma, ((0, 0), (96, 96)), mode="wrap")
    blurred = Image.fromarray(np.rint(255 * padded).astype(np.uint8)).filter(ImageFilter.GaussianBlur(26))
    detail = luma - np.asarray(blurred, np.float32)[:, 96:-96] / 255
    sky = np.clip(sky + detail[:, :, None] * 0.58, 0, 1)
    return Image.fromarray(np.rint(255 * sky).astype(np.uint8))


if __name__ == "__main__":
    source = Path("builds/Temp/twilight/evening_road_01_puresky_4k.hdr")
    output = Path(__file__).resolve().parents[2] / "assets/sky/evening.jpg"
    output.parent.mkdir(parents=True, exist_ok=True)
    grade(read_sky(source)).save(output, quality=95, subsampling=0, optimize=True)
    print(output, output.stat().st_size)
