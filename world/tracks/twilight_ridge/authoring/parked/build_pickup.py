"""Blender 4.5: one opaque, vertex-coloured roadside prop. Nose +X, ground Z=0."""
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector


# Linear paint values; use the height gradients for dust, occlusion and sky reflection.
PAINT = (0.147, 0.351, 0.315)
CREAM = (0.82, 0.70, 0.49)
TRIM = (0.48, 0.49, 0.44)
DARK = (0.023, 0.024, 0.029)
DUST = (0.12, 0.096, 0.08)
AXLES = (-1.48, 1.56)
points, colors, faces = [], [], []


def face(vertices, tone, outward=None):
    vertices = list(map(Vector, vertices))
    normal = (vertices[1] - vertices[0]).cross(vertices[2] - vertices[0])
    assert normal.length > 1e-7
    if outward and normal.dot(Vector(outward)) < 0:
        vertices.reverse()
    start = len(points)
    for point in vertices:
        points.append(point)
        rgb = tone(point.z) if callable(tone) else tone
        colors.append((*rgb, 1.0))
    faces.append(tuple(range(start, len(points))))


def gradient(bottom, top, low, high):
    return lambda z: Vector(low).lerp(Vector(high), max(0, min(1, (z - bottom) / (top - bottom))))


def outline(x0, x1, radius, z, bevel):
    return [(x0 + bevel, -radius, z), (x1 - bevel, -radius, z), (x1, bevel - radius, z),
            (x1, radius - bevel, z), (x1 - bevel, radius, z), (x0 + bevel, radius, z),
            (x0, radius - bevel, z), (x0, bevel - radius, z)]


def band(a, b, tone):
    for i in range(len(a)):
        face([a[i - 1], a[i], b[i], b[i - 1]], tone)


def box(x, y, z, dx, dy, dz, tone):
    lower = [(x + u * dx / 2, y + v * dy / 2, z - dz / 2)
             for u, v in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
    upper = [(u, v, w + dz) for u, v, w in lower]
    face(reversed(lower), tone)
    band(lower, upper, tone)
    face(upper, tone)


def wheel(x, side):
    # One continuous turned profile: tyre, rolled rim, dark dish, hubcap.
    previous = None
    for y, radius, color in [(0.665, 0.315, DARK), (0.70, 0.36, DARK), (0.897, 0.36, DARK),
                             (0.94, 0.316, (0.052, 0.046, 0.044)), (0.942, 0.203, DARK),
                             (0.947, 0.161, CREAM), (0.919, 0.102, DUST), (0.96, 0.077, TRIM)]:
        ring = [(x + radius * cos(i * tau / 16), side * y,
                 0.36 - side * radius * sin(i * tau / 16)) for i in range(16)]
        if previous:
            band(previous, ring, color)
        else:
            face(reversed(ring), DARK)
        previous = ring
    face(previous, TRIM)


def fender(x, side, start, end):
    # Keep the wheel wells open. Roll a lip over each arch and darken the inside.
    edge = [(x + 0.43 * cos(i * pi / 10), 0.36 + 0.43 * sin(i * pi / 10))
            for i in range(11)]
    edge = [(end, 0.36)] + edge + [(start, 0.36)]
    out = (0, side, 0)
    paint = gradient(0.36, 0.77, (0.105, 0.18, 0.16), PAINT)
    for (a, h), (b, k) in zip(edge, edge[1:]):
        p, q = (a, 0.953 * side, h), (b, 0.953 * side, k)
        face([p, q, (b, side * 0.966, 0.85), (a, side * 0.966, 0.85)], paint, out)
        face([p, q, (b, side * 0.655, k), (a, side * 0.655, h)], DARK, (x - a, 0, -1))


def body():
    box(0, 0, 0.51, 4.94, 1.32, 0.54, DARK)
    box(0, 0, 0.816, 4.94, 1.902, 0.069, DUST)
    # Cargo bed, worn rails and pressed ribs.
    box(-1.52, 0, 0.852, 1.85, 1.8, 0.035, (0.068, 0.066, 0.063))
    for rib in range(-4, 5):
        box(-1.52, rib * 0.18, 0.876, 1.76, 0.048, 0.021, DUST)
    box(-2.416, 0, 0.935, 0.115, 1.84, 0.42, PAINT)
    box(-2.48, 0, 0.94, 0.018, 1.39, 0.125, CREAM)
    box(-2.5, 0, 1.047, 0.04, 0.3, 0.047, DARK)
    for side in (-1, 1):
        # Close off the nose and tail under the lamps without filling the arches.
        box(2.413 * side, 0, 0.581, 0.114, 1.899, 0.433, PAINT)
        for x in AXLES:
            wheel(x, side)
        fender(AXLES[0], side, -2.47, -0.56)
        fender(AXLES[1], side, -0.56, 2.47)
        box(-1.534, side * 0.902, 0.995, 1.872, 0.128, 0.29, PAINT)
        box(-1.534, side * 0.902, 1.144, 1.89, 0.158, 0.041, TRIM)
        box(-1.48, side * 0.74, 0.912, 0.94, 0.21, 0.144, DUST)
        box(0, side * 0.971, 0.907, 4.92, 0.022, 0.102, CREAM)
        box(-2.479, side * 0.824, 0.884, 0.061, 0.161, 0.363, (0.63, 0.032, 0.01))
        box(-2.512, side * 0.824, 0.815, 0.015, 0.145, 0.076, TRIM)
        box(0.258, side * 0.941, 0.342, 1.39, 0.127, 0.067, TRIM)
    # The shoulder of the hood narrows into the cab.
    lower = outline(-0.56, 2.47, 0.966, 0.85, 0.044)
    belt = outline(-0.56, 2.47, 0.955, 1.059, 0.058)
    hood = outline(-0.54, 2.392, 0.869, 1.14, 0.081)
    band(lower, belt, PAINT)
    band(belt, hood, (0.208, 0.425, 0.371))
    face(hood, PAINT)


def cab():
    # The chamfered corners of the glass form the A and B pillars.
    low = outline(-0.54, 1.06, 0.869, 1.14, 0.101)
    high = outline(-0.48, 0.744, 0.78, 1.719, 0.105)
    glass = gradient(1.14, 1.719, (0.025, 0.035, 0.055), (0.17, 0.207, 0.282))
    for i in range(8):
        face([low[i - 1], low[i], high[i], high[i - 1]], glass if i % 2 else PAINT)
    brim = outline(-0.55, 0.812, 0.845, 1.719, 0.11)
    roof = outline(-0.484, 0.756, 0.77, 1.806, 0.122)
    face(reversed(brim), DUST)
    band(brim, roof, CREAM)
    face(roof, CREAM)
    for side in (-1, 1):
        for x in (-0.423, 0.965):
            box(x, side * 0.961, 0.721, 0.021, 0.018, 0.667, DARK)
        box(-0.241, side * 0.979, 1.015, 0.211, 0.054, 0.042, TRIM)
        box(0.777, side * 0.99, 1.168, 0.038, 0.29, 0.073, DARK)
        box(0.777, side * 1.105, 1.257, 0.08, 0.164, 0.18, TRIM)
        face([(0.61, side * 0.88, 1.14), (0.65, side * 0.88, 1.14),
              (0.46, side * 0.79, 1.719), (0.42, side * 0.79, 1.719)], TRIM, (0, side, 0))


def chrome():
    for side in (-1, 1):
        box(side * 2.486, 0, 0.484, 0.188, 1.946, 0.171, TRIM)
        box(side * 2.58, 0, 0.49, 0.021, 0.323, 0.151, (0.87, 0.52, 0.124))
    box(2.467, 0, 0.808, 0.049, 1.89, 0.476, TRIM)
    box(2.495, 0, 0.8, 0.025, 1.765, 0.368, DARK)
    for j in range(4):
        box(2.514, 0, 0.674 + j * 0.079, 0.026, 1.101, 0.026, TRIM)
    for side in (-1, 1):
        box(2.525, side * 0.722, 0.68, 0.046, 0.227, 0.067, (0.87, 0.28, 0.043))
        rim = [(2.523, side * 0.722 + 0.124 * cos(i * tau / 12),
                0.848 + 0.124 * sin(i * tau / 12)) for i in range(12)]
        lens = [(2.553, side * 0.722 + 0.096 * cos(i * tau / 12),
                 0.848 + 0.096 * sin(i * tau / 12)) for i in range(12)]
        band(rim, lens, TRIM)
        face(lens, gradient(0.75, 0.95, (0.91, 0.81, 0.63), (0.34, 0.35, 0.38)))


bpy.ops.wm.read_factory_settings(use_empty=True)
body()
cab()
chrome()
mesh = bpy.data.meshes.new("Pickup")
mesh.from_pydata(points, [], faces)
assert not mesh.validate()
attr = mesh.color_attributes.new(name="Enamel", type="BYTE_COLOR", domain="POINT")
for item, color in zip(attr.data, colors):
    item.color = color
mesh.color_attributes.active_color = attr
mesh.update()
obj = bpy.data.objects.new("Pickup", mesh)
bpy.context.collection.objects.link(obj)
print("Pickup:", len(mesh.loop_triangles), "triangles;", obj.dimensions, "m")
output = Path(__file__).resolve().parents[2] / "assets" / "parked" / "pickup.glb"
output.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", export_yup=True,
                          export_vertex_color="ACTIVE", export_materials="NONE")
