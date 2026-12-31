"""Rebuild Dry Lake Fuel with Blender 4.5 in background mode; +Y faces the highway."""
from math import cos, sin, tau, exp
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "assets" / "fuel" / "dry_lake.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = Random(714)

PLASTER = "e1c39c"
CREAM = "ffe4b4"
RED = "ac4334"
PINE = "39605e"
DARK = "27232b"
BRASS = "e29b48"
STEEL = "91877e"
WARM = "ffdfb2"
UP = Vector((0, 0, 1))
FRONT = Vector((0, 1, 0))
WEST = Vector((-1, 0, 0))


def tint(code):
    if not isinstance(code, str):
        return code
    return tuple((n / 255) ** 2.2 for n in bytes.fromhex(code))


class Batch:
    """One glTF mesh, batched by surface finish, with per-corner baked color."""

    def __init__(self):
        self.points = []
        self.polys = []
        self.colors = []
        self.finishes = []

    def face(self, points, color, finish=0):
        start = len(self.points)
        self.points.extend(points)
        self.polys.append(range(start, start + len(points)))
        self.colors.extend(color if isinstance(color, list) else [tint(color)] * len(points))
        self.finishes.append(finish)

    def emit(self, name, materials):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.polys)
        for mat in materials:
            mesh.materials.append(mat)
        mesh.polygons.foreach_set("material_index", self.finishes)
        layer = mesh.color_attributes.new("Baked", "BYTE_COLOR", "POINT")
        layer.data.foreach_set("color", [f for col in self.colors for f in (*col, 1.0)])
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))


main = Batch()
trim = Batch()


def extrusion(path, delta, color, finish=0, batch=main):
    top = [point + delta for point in path]
    batch.face(path[::-1], color, finish)
    batch.face(top, color, finish)
    for i in range(len(path)):
        batch.face([path[i - 1], path[i], top[i], top[i - 1]], color, finish)


def box(pos, size, color, finish=0, bevel=0, normal=FRONT, batch=main):
    x, y, z = (v / 2 for v in size)
    c = Vector(pos) - UP * z
    # local X cross local Y = up
    axis = normal.cross(UP)
    b = min(bevel, x * .98, y * .98)
    if b:
        path = [(-x+b,-y), (x-b,-y), (x,-y+b), (x,y-b),
                (x-b,y), (-x+b,y), (-x,y-b), (-x,-y+b)]
    else:
        path = [(-x,-y), (x,-y), (x,y), (-x,y)]
    extrusion([c + axis*u + normal*v for u, v in path], UP*z*2, color, finish, batch)


def rod(a, b, radius, color, finish=0, sides=8, batch=main):
    delta = Vector(b) - Vector(a)
    x = delta.orthogonal().normalized() * radius
    y = delta.normalized().cross(x)
    path = [Vector(a) + cos(i*tau/sides)*x + sin(i*tau/sides)*y for i in range(sides)]
    extrusion(path, delta, color, finish, batch)


def lettering(words, center, normal, width, height):
    # Use Blender's embedded Bfont; outlines become real geometry, no external font at runtime.
    curve = bpy.data.curves.new("Lettering", "FONT")
    curve.body = words
    curve.space_character = 1.1
    curve.resolution_u = 3
    curve.fill_mode = 'FRONT'
    text = bpy.data.objects.new("Type", curve)
    bpy.context.collection.objects.link(text)
    bpy.context.view_layer.update()
    mesh = text.to_mesh()
    bounds = [Vector(corner) for corner in text.bound_box]
    extent = bounds[6] - bounds[0]
    pivot = (bounds[6] + bounds[0]) / 2
    points = []
    for vertex in mesh.vertices:
        offset = vertex.co - pivot
        points.append(Vector(center) + UP.cross(normal) * (offset.x * width / extent.x)
                      + UP * (offset.y * height / extent.y))
    for poly in mesh.polygons:
        if poly.area < 1e-8:
            continue  # Drop collinear triangles at glyph joins before rotating the text.
        indices = list(poly.vertices)
        if poly.normal.z < 0:
            indices.reverse()
        main.face([points[i] for i in indices], WARM, 2)
    text.to_mesh_clear()
    bpy.data.objects.remove(text, do_unlink=True)


def forecourt():
    # A single opaque forecourt. Cool occlusion, warm practical lights and stains are
    # sampled on a shared grid to avoid decals or extra light passes on mobile.
    def slab_color(x, y):
        value = rng.uniform(.96, 1.04)
        value -= .19 * exp(-((x / 9)**6 + ((y - 5) / 4)**4))
        value -= .42 * exp(-(((x - 3) / 8.5)**8 + ((y + 6) / 3.7)**4))
        light = 0
        for p in (-5, 0, 5):
            dx = x - p
            dy = y - 5
            light += exp(-(dx*dx + (abs(dy)-2)**2) / 4)
            value -= .56 * exp(-((dx/1.7)**4 + (dy/.9)**2))
            value -= .29 * exp(-((dx-.5)**2 + (dy-2.3)**2) / 1.1)
        value -= .42 * exp(-((x+11)**2 + (y-9)**2) / 1.5)
        return tuple(a*value + b*light for a, b in zip(tint("a09487"), (.34, .19, .075)))

    ys = [-12, -9, -6, -4, -3, -2, -1, 0, *[.5*i for i in range(2, 25)]]
    for i in range(57):
        x = i*.5 - 14
        column = [((x, y, 0), slab_color(x, y)) for y in ys]
        if i:
            for j in range(1, len(ys)):
                corners = [previous[j-1], column[j-1], column[j], previous[j]]
                main.face([p for p, _ in corners], [col for _, col in corners])
        previous = column
    # Vertical edges meet the shaded top exactly, with no overlapping top face.
    rim = [Vector((x, y, 0)) for x, y in [(-14, -12), (14, -12), (14, 12), (-14, 12)]]
    for i, point in enumerate(rim):
        a = rim[i - 1]
        main.face([a - UP*.43, point - UP*.43, point, a], "807572")
    for x in range(-12, 13, 4):
        box((x, 0, .003), (.025, 24, .004), "706862", batch=trim)
    for y in (-8, -4, 0, 4, 8):
        box((0, y, .004), (28, .023, .004), "706862", batch=trim)
    for x in (-10, -7, -4):
        box((x, -5, .01), (.11, 5.3, .016), "c5aa7b")
        box((x-1.5, -7.25, .08), (1.55, .22, .16), PLASTER, bevel=.06)


def roadside_sign():
    # Turn the trapezoidal pylon toward cars arriving from the starting grid.
    front = Vector((-.8, .6, 0))
    def plate(z, width, depth, h, color, finish=0, lift=0):
        box(Vector((-11, 9, z)) + front*lift, (width, depth, h), color,
            finish, bevel=.09, normal=front)
    plate(.21, 2.85, .98, .42, STEEL)
    plate(2.74, 1.14, .48, 5.1, PINE, 1)
    plate(4.95, 4.14, .44, 2.11, CREAM)
    plate(4.95, 4.04, .46, 1.99, RED)
    plate(3.24, 3.38, .41, 1.22, PINE)
    plate(3.25, 3.16, .43, .034, BRASS)
    plate(2.5, 3.42, .45, .16, RED)
    plate(1.41, .17, .048, 1.93, WARM, 2, .25)
    for z, label, width, height in [(5.31, "DRY LAKE", 3.54, .55), (4.47, "FUEL", 2.55, .72),
                                    (3.52, "GAS    3.79", 2.57, .3), (2.95, "DIESEL  4.19", 2.57, .29)]:
        lettering(label, Vector((-11, 9, z)) + front*.26, front, width, height)
    # Sunrise roundel behind the crown and three illuminated horizon bars.
    center = Vector((-11, 9, 5.96))
    rod(center - front*.18, center + front*.18, 1.23, RED, sides=24)
    rod(center + front*.18, center + front*.20, 1.05, WARM, 2, 24)
    for h, width in ((6.16, 2.05), (6.36, 1.95), (6.56, 1.7)):
        plate(h, width, .025, .08, RED, lift=.218)


def canopy():
    box((0, 5, 4.34), (16.8, 8, .32), "77665a", bevel=.42)
    box((0, 5, 4.73), (17, 8.22, .75), RED, bevel=.5)
    box((0, 5, 5.16), (17.15, 8.37, .12), PLASTER, 1, .5)
    box((0, 5, 4.44), (17.06, 8.28, .07), WARM, 2, .5)
    box((0, 5, 4.31), (17, 8.22, .09), PINE, bevel=.5)
    lettering("DRY LAKE", (0, 9.14, 4.79), FRONT, 4.8, .4)
    lettering("FUEL", (-8.53, 5, 4.79), WEST, 2.53, .4)
    for x in (-6.9, -2.6, 2.6, 6.9):
        box((x, 5, 4.14), (.21, 7.34, .15), "b8a996", 1)
    for x in (-5, 0, 5):
        box((x, 5, .094), (3.6, 1.28, .19), "968471", bevel=.28)
        box((x, 5, .153), (3.62, 1.30, .066), BRASS, bevel=.28)
        box((x, 4.68, 2.18), (.38, .4, 4.04), PINE, 1, .04)
        box((x, 4.68, 3.93), (.57, .55, .51), "54766a", 1, .04)
        for y in (3, 7):
            box((x, y, 4.145), (1.52, .74, .11), PINE)
            box((x, y, 4.07), (1.4, .62, .06), WARM, 2)
        for side in (-1, 1):
            p = Vector((x + side*1.43, 5, .184))
            rod(p, p+UP*.86, .089, BRASS)
            rod(p+UP*.6, p+UP*.71, .093, DARK)
        pump(x)


def pump(x):
    box((x, 5.15, .36), (1.14, .71, .38), DARK, 1, .09)
    box((x, 5.15, .79), (1.05, .64, .8), RED, 1, .09)
    box((x, 5.15, 1.53), (1.29, .7, .93), CREAM, 1, .1)
    box((x, 5.15, 2.04), (1.35, .77, .18), RED, bevel=.11)
    box((x, 5.5, 1.58), (.88, .046, .56), DARK)
    box((x, 5.54, 1.68), (.64, .04, .19), WARM, 2)
    for offset, color in zip((-.23, 0, .23), (RED, BRASS, PINE)):
        box((x+offset, 5.535, 1.41), (.16, .035, .105), color, batch=trim)
    for side in (-1, 1):
        path = [(x+side*a, 5.25, b) for a, b in [(.56, 1.86), (.83, 1.91), (1, 1.65),
                (1.06, .62), (.94, .39), (.74, .59), (.66, 1.26)]]
        for a, b in zip(path, path[1:]):
            rod(a, b, .04, DARK, sides=5, batch=trim)
        rod(path[-1], (x+side*.57, 5.22, 1.55), .073, PINE, batch=trim)


def market():
    box((4, -6.6, .12), (16, 9.5, .24), STEEL, bevel=.3)
    box((4, -7, 1.99), (14.7, 7, 3.54), PLASTER, bevel=.13)
    box((4, -7, .62), (14.8, 7.14, .75), RED)
    box((4, -7, 3.53), (15.1, 7.45, .46), PINE, 1)
    box((4, -7, 3.83), (15.25, 7.56, .16), CREAM, 1)
    # Wrap-around veranda and tube fixtures above the recessed storefront.
    box((4, -2.84, 2.98), (15.2, 1.84, .28), RED, bevel=.11)
    box((4, -1.92, 2.89), (14.98, .09, .067), WARM, 2)
    for x in (-2.9, 1.8, 6.2, 10.9):
        box((x, -2.21, 1.55), (.14, .14, 2.67), PINE, 1)
    for i in range(9):
        x = 4 + (i-4)*1.54
        box((x, -3.41, 1.72), (1.46, .19, 1.95), DARK)
        box((x, -3.29, 1.71), (1.34, .08, 1.76), "544545", 1)
        box((x, -3.24, 1.74), (1.24, .037, 1.16), "da965e", 3 if i%3 else 0)
        for h in (1.19, 1.97, 2.3):
            box((x, -3.2, h), (1.34, .046, .056), PINE, batch=trim)
    box((4, -3.15, 1.4), (1.55, .16, 2.38), PINE)
    box((4, -3.04, 1.6), (1.28, .11, 1.76), "463c39", 1)
    box((4, -2.94, 1.31), (.94, .08, .09), STEEL, 1)
    box((4, -3.2, 3.7), (6.4, .43, 1.02), PINE, 1, .09)
    lettering("MARKET", (4, -2.955, 3.7), FRONT, 4.1, .56)
    for x in (-1, 8):
        box((x, -7, 4.35), (2.07, 1.55, .91), STEEL, 1)
        for j in range(4):
            box((x, -6.2, 4.08+j*.16), (1.83, .09, .081), DARK, batch=trim)
    for y in (-5, -7.05, -9.1):
        box((-3.38, y, 1.89), (.12, 1.5, 1.47), PINE)
        box((-3.45, y, 1.89), (.06, 1.31, 1.27), "493c3f", 1)
    # Ice cooler and trash bin in front of shop.
    box((-1.22, -2.69, .97), (1.65, .87, 1.47), CREAM, 1, .08)
    box((-1.22, -2.23, 1.14), (1.17, .09, .88), PINE, 1)
    lettering("ICE", (-1.22, -2.168, 1.14), FRONT, .87, .4)
    rod((9, -2.6, .24), (9, -2.6, 1.25), .37, PINE, 1)
    rod((9, -2.6, 1.25), (9, -2.6, 1.4), .41, DARK, 1)


def material(name, roughness, metal=0, emission=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    tree = mat.node_tree
    shader = tree.nodes.get("Principled BSDF")
    shader.inputs['Roughness'].default_value = roughness
    shader.inputs['Metallic'].default_value = metal
    if emission:
        shader.inputs['Emission Color'].default_value = (*emission, 1.0)
        shader.inputs['Emission Strength'].default_value = 1.0
    source = tree.nodes.new('ShaderNodeVertexColor')
    source.layer_name = "Baked"
    tree.links.new(source.outputs['Color'], shader.inputs['Base Color'])
    return mat


forecourt()
roadside_sign()
canopy()
market()
surfaces = [material("Dry Lake masonry", .88), material("Weathered enamel", .44, .27),
            material("Opal tubes", .34, emission=(1, .63, .29)),
            material("Store interior", .31, emission=(.38, .17, .052))]
main.emit("DryLakeFuel", surfaces)
trim.emit("PumpDetails", surfaces)
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', export_yup=True,
                          export_vertex_color='MATERIAL', export_animations=False)
