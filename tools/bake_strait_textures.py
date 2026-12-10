"""Bake the fair-weather cloud bank and tileable wind ripples for Solana Strait."""

from pathlib import Path

import numpy as np
from PIL import Image


DEST = Path(__file__).resolve().parents[1] / "world/tracks/solana_strait"


def sky_from_panorama(source):
    # Kloofendal 48d Partly Cloudy (Pure Sky), Greg Zaal and Jarod Guest, CC0.
    # https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky
    image = Image.open(source).convert("RGB")
    w, h = image.size
    data = np.asarray(image.crop((0, 0, w, h // 2)).resize((4096, 1024), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    red, green, blue = data.transpose(2, 0, 1)
    saturation = (blue - red) / np.maximum(blue, 0.01)
    clear = np.clip((saturation - 0.04) / 0.38, 0, 1)
    clear = clear * clear * (3 - 2 * clear)
    elevation = np.linspace(1, 0, 1024, dtype=np.float32)[:, None, None]
    horizon = np.array([0.65, 0.83, 0.91])
    middle = np.array([0.10, 0.55, 0.90])
    zenith = np.array([0.048, 0.33, 0.72])
    sky = horizon + (middle - horizon) * np.clip(elevation * 4.5, 0, 1)
    sky += (zenith - middle) * np.clip(elevation - 0.16, 0, 1)
    sky = sky * (0.82 + 0.47 * green[:, :, None])
    vapor = 1.0 - (1.0 - data) * 0.66
    result = vapor * (1.0 - clear[:, :, None]) + sky * clear[:, :, None]
    Image.fromarray((np.clip(result, 0, 1) * 255).astype("uint8")).save(DEST / "trade_clouds.png", optimize=True)


def coast_grain(rng):
    # Periodic value noise for canopy clumps, sandbars and small limestone outcrops.
    n = 256
    y, x = np.indices((n, n)) / n
    def noise(cells):
        samples = rng.uniform(-1, 1, (cells, cells))
        ix, iy = (x * cells).astype(int), (y * cells).astype(int)
        fx, fy = x * cells - ix, y * cells - iy
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        a = samples[iy, ix] * (1 - fx) + samples[iy, (ix + 1) % cells] * fx
        b = samples[(iy + 1) % cells, ix] * (1 - fx) + samples[(iy + 1) % cells, (ix + 1) % cells] * fx
        return a * (1 - fy) + b * fy
    grain = noise(12) * 0.47 + noise(24) * 0.31 + noise(54) * 0.15 + noise(121) * 0.07
    crown = np.roll(grain, 2, 1) - np.roll(grain, -2, 0)
    channels = np.stack([0.5 + grain * 0.67, 0.5 + crown * 0.85, 0.5 + noise(5) * 0.48], axis=-1)
    Image.fromarray((np.clip(channels, 0, 1) * 255).astype("uint8")).save(DEST / "coast_grain.png")


def surface_detail(rng):
    n = 256
    x, y = np.meshgrid(np.arange(n) * 2 * np.pi / n, np.arange(n) * 2 * np.pi / n)
    height = np.zeros_like(x)
    for i in range(36):
        kx = int(rng.integers(1, 25))
        ky = int(rng.integers(-9, 12))
        height += np.sin(x * kx + y * ky + rng.uniform(0, 2 * np.pi)) / (kx + abs(ky)) ** 0.86
    dx = np.roll(height, -1, 1) - np.roll(height, 1, 1)
    dy = np.roll(height, -1, 0) - np.roll(height, 1, 0)
    grain = rng.normal(0.50, 0.17, (n, n))
    data = np.stack([0.5 + dx / (6 * dx.std()), 0.5 + dy / (6 * dy.std()), grain], axis=-1)
    Image.fromarray((np.clip(data, 0, 1) * 255).astype("uint8")).save(DEST / "surface_detail.png")


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--panorama", type=Path, help="Poly Haven tonemapped JPG for the sky bake")
    args = parser.parse_args()
    if args.panorama:
        sky_from_panorama(args.panorama)
    coast_grain(np.random.default_rng(163032))
    surface_detail(np.random.default_rng(8262))
