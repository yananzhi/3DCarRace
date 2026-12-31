"""Bake Panamint ridges, Monument Valley buttes and the apron. See README.md."""
from pathlib import Path

import numpy as np
from PIL import Image
from pydelatin import Delatin


WORK = Path("builds/Temp/twilight/relief")
SUN = np.array([0.817, 0.127, -0.562])
TAU = 2 * np.pi


def elevation(name, source, box):
    """Use the cached float crop, or extract it from a full USGS GeoTIFF."""
    cache = WORK / (name + ".npy")
    if not cache.exists():
        with Image.open(WORK / source) as dem:
            if dem.mode != "F" or dem.size != ((3612, 3612) if name == "range" else (10812, 10812)):
                raise ValueError(f"Unexpected 3DEP tile: {source} {dem.mode} {dem.size}")
            np.save(cache, np.asarray(dem.crop(box)))
    data = np.load(cache)
    if data.shape != (box[3] - box[1], box[2] - box[0]) or not np.isfinite(data).all():
        raise ValueError(f"Invalid elevation crop: {cache}")
    return data


def smooth(lo, hi, a):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def sample(image, x, y):
    """Bilinear interpolation in DEM pixel coordinates."""
    x = np.clip(x, 0, image.shape[1] - 1.001)
    y = np.clip(y, 0, image.shape[0] - 1.001)
    i, j = x.astype(int), y.astype(int)
    u, v = x - i, y - j
    return ((image[j, i] * (1 - u) + image[j, i + 1] * u) * (1 - v)
            + (image[j + 1, i] * (1 - u) + image[j + 1, i + 1] * u) * v)


def blur(a, width):
    h, w = a.shape
    small = Image.fromarray(a.astype("f")).resize((max(1, w // width), max(1, h // width)))
    return np.asarray(small.resize((w, h)))


def save(name, vertices, faces, rgb):
    print(name, len(vertices), len(faces), rgb.shape)
    vertices.astype("<f4").tofile(WORK / (name + ".vertices"))
    faces.astype("<i4").tofile(WORK / (name + ".faces"))
    Image.fromarray(np.uint8(np.clip(rgb, 0, 255))).save(WORK / (name + ".png"))


def relief_mesh(parts, name):
    """Pack the individual landforms into one indexed surface and light atlas."""
    vertices, faces, atlas = [], [], []
    offset = 0
    for x, y, z, rgb, budget in parts:
        rows, cols = y.shape
        # A curvature term keeps large triangles from cutting across a bend.
        surface = y + 0.0007 * (np.arange(cols) - cols / 2) ** 2 if name == "Ridges" else y
        tin = Delatin(surface, max_error=0.12, max_triangles=budget)
        col, row = tin.vertices[:, :2].T.astype(int)
        row = rows - 1 - row
        u = (col + 0.5) / cols
        v = (row + 0.5 + len(atlas) * rows) / (rows * len(parts))
        points = np.column_stack((x[row, col], y[row, col], z[row, col], u, v))
        vertices.append(points)
        faces.append(tin.triangles + offset)
        offset += len(points)
        atlas.append(rgb)
    save(name, np.vstack(vertices), np.vstack(faces), np.vstack(atlas))


def sunlight(height, du, dv, su, sv):
    """Grazing sun, terrain self-shadow and soft local occlusion."""
    dy, dx = np.gradient(height)
    dx, dy = dx / du, dy / dv
    inv = 1 / np.sqrt(1 + dx * dx + dy * dy)
    facing = np.maximum(0, (SUN[1] - dx * su - dy * sv) * inv)
    row, col = np.indices(height.shape, dtype="f")
    shadow = np.zeros_like(height)
    for step in np.geomspace(1.6, 135, 18):
        other = sample(height, col + su * step / du, row + sv * step / dv)
        shadow = np.maximum(shadow, (other - height) / step)
    light = facing * (1 - smooth(0.09, 0.19, shadow))
    concave = np.clip((blur(height, 16) - height) / (9 * dv), -0.38, 0.55)
    return light, concave, inv


def mountains(dem, far):
    # Two different traverses. Blend over the seam, away from the setting sun.
    row, col = np.indices((256, 3072), dtype="f")
    t = col / 3071
    r = row / 255
    theta = t * (TAU + 0.018) + 1.34
    radius = (690 + 362 * r) if far else (394 + 276 * r)
    x, z = np.cos(theta), np.sin(theta)
    along = SUN[0] * x + SUN[2] * z
    across = SUN[2] * x - SUN[0] * z
    # Traverse both sides of the divide and join at the head of each valley.
    v = 0.19 + 0.81 * r if far else r
    east = sample(dem, 1000 - 452 * v, t * 3060 - 28)
    west = sample(dem, 120 + 511 * v, (1 - t) * 3060 - 28)
    field = east * (1 - smooth(0.49, 0.51, t)) + west * smooth(0.49, 0.51, t)
    # Crossfade the ends of the traverse before rotating the second layer.
    seam = smooth(0, 0.026, np.minimum(t, 1 - t))
    field = field * seam + 0.5 * (field + field[:, ::-1]) * (1 - seam)
    if far:
        field = np.roll(field, 1193, axis=1)
    detail = field - blur(field, 60)
    mass = (field - 1150) / 1600
    saddle = smooth(0.85, 0.989, along)
    crest = 27 + 40 * mass + 0.058 * detail
    if far:
        crest = crest * 1.50 + 21
    floor = -11
    crest *= 1 - saddle * 0.75
    y = floor + (np.maximum(9, crest) - floor) * smooth(0, 0.86, r) * (1 - smooth(0.90, 1, r))
    # Match elevations across the narrow overlap behind the town.
    y[:, -1] = y[:, 0]
    du = radius * TAU / 3071
    light, ao, up = sunlight(y, du, (362 if far else 276) / 255, across, along)
    shade = np.array([79, 62, 83]) if far else np.array([59, 46, 66])
    rock = shade + (np.clip(light * 1.4, 0, 1)[..., None] * [99, 61, 40])
    rock += ((up - 0.8) * 26 - 45 * ao)[..., None]
    dust = (1 - smooth(0, 84 if far else 50, y)) * 0.33
    rgb = rock * (1 - dust[..., None]) + dust[..., None] * [170, 127, 121]
    return x * radius, y, z * radius - 155, rgb, 5100 if far else 9500


def buttes(dem, east):
    row, col = np.indices((384, 1024), dtype="f")
    if east:
        # Leave the sunset visible in the saddle on the way out of town.
        x, z = 436 + 0.68 * row, -289 + 0.435 * col
        raw = sample(dem, 689 - 1.6 * row, 351 + 0.44 * col)
        bed = 1539 + 0.16 * row
        du, dv, su, sv = 0.435, 0.68, SUN[2], SUN[0]
    else:
        x, z = -491 + 0.99 * col, -442 - 0.79 * row
        raw = sample(dem, 35 + col, 15 + 1.15 * row)
        bed = 1664 - 0.14 * col
        du, dv, su, sv = 0.99, 0.79, SUN[0], -SUN[2]
    edge = np.minimum(np.minimum(row, 383 - row), np.minimum(col, 1023 - col))
    relief = np.maximum(-32, raw - bed) * 0.192
    # Accumulate scree below the steep faces without rounding off their caps.
    talus = np.maximum(0, blur(relief, 48) - relief)
    y = -9 + (21 + relief + 0.68 * talus) * smooth(0, 62, edge)
    light, ao, up = sunlight(y, du, dv, su, sv)
    cap = smooth(0.5, 0.94, up)
    rock = np.array([92, 58, 65]) + cap[..., None] * [25, 18, 12]
    rock += (np.clip(light * 1.35, 0, 1)[..., None] * [103, 71, 42])
    rock -= (ao * 55)[..., None]
    return x, y, z, rock, 3700


def apron(dem):
    # 6 m collision-free scenery grid, with an eight-times finer erosion map.
    row, col = np.indices((913, 1225), dtype="f")
    x, z = -465 + col * 0.75, -542 + row * 0.75
    # Compute the road reserve just once on the geometry grid.
    line = np.fromfile(WORK / "line.bin", "<f4").reshape(-1, 3)
    gap = np.full(x[::8, ::8].shape, np.inf)
    for px, _, pz in line[::16]:
        gap = np.minimum(gap, (x[::8, ::8] - px) ** 2 + (z[::8, ::8] - pz) ** 2)
    distance = sample(np.sqrt(gap), col / 8, row / 8)
    town = np.maximum(smooth(-125, -11, z), (1 - smooth(-254, -156, x)) * smooth(-180, -65, z))
    exposure = smooth(29, 78, distance) * (1 - town * 0.90)
    # Fan out washes from the foothills. Remove the continental slope, keeping
    # the gullies, small ridgelines and sediment lobes of the source.
    raw = sample(dem, 210 + 0.62 * col, 48 + row * 1.51)
    ribs = raw - blur(raw, 102)
    gullies = raw - blur(raw, 19)
    # Keep the branching drainage between the broad fans and the small cuts.
    spurs = blur(raw, 5) - blur(raw, 38)
    hill = 17 * smooth(222, 455, x) + 19 * (1 - smooth(-464, -324, z))
    wash = np.sin(z * 0.042 + x * 0.021 + 1.6 * np.sin(x / 68))
    rolling = 4 + 2 * np.sin(x * 0.035 + z * 0.017) + 2.3 * np.abs(wash)
    grade = rolling + hill + 10 * np.tanh(ribs / 415)
    grade += 3.6 * np.tanh(spurs / 93) + 1.25 * np.tanh(gullies / 120)
    y = -0.28 + exposure * np.maximum(grade, 0.45 + 0.15 * grade)
    light, ao, up = sunlight(y, 0.75, 0.75, SUN[0], SUN[2])
    # Encode the fine slope and a combined sky/sun occlusion mask.
    dz, dx = np.gradient(y)
    shade = 0.79 + 0.17 * (up - 1) - 0.56 * ao + 0.36 * (light - SUN[1])
    shade += np.clip(gullies * 0.005, -0.11, 0.1) * exposure
    rgb = np.stack((128 - dx * 112, 128 - dz * 112, shade * 255), axis=-1)
    points = np.stack((x, y, z, town), axis=-1)[::8, ::8]
    w = points.shape[1]
    i = np.arange(points.shape[0] * w).reshape(-1, w)[:-1, :-1].ravel()
    faces = i[:, None] + np.array([0, 1, w, w, 1, w + 1])
    save("Floor", points.reshape(-1, 4), faces.reshape(-1, 3), rgb)


if __name__ == "__main__":
    ranges = elevation("range", "USGS_1_n37w118.tif", (2560, 1536, 3584, 3072))
    valley = elevation("valley", "USGS_13_n37w111.tif", (9728, 0, 10752, 1024))
    mittens = elevation("mittens", "USGS_13_n37w111.tif", (9216, 0, 10752, 512))
    relief_mesh([mountains(ranges, far) for far in (False, True)], "Ridges")
    relief_mesh([buttes(valley, True), buttes(mittens, False)], "Mesas")
    apron(ranges)
