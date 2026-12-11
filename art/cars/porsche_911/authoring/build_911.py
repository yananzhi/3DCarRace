"""Build the Porsche 911 Carrera (992) rig with Blender 4.5: blender -b --python build_911.py
All design points are metres in the game's frame: +X right, +Y up, -Z forward.
Cockpit is built in driver-eye frame (eye at origin, -Z forward).
"""
from math import cos, exp, pi, sin, sqrt
from pathlib import Path
import math
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector
OUT = Path(__file__).resolve().parents[1]
SRC = Path(__file__).resolve().parent
AXLE = 1.225  # half wheelbase 2.45m
TIRE_RADIUS = 0.34
TRACK_F = 0.79
TRACK_R = 0.805
FRONT = -2.26
REAR = 2.26
ARCH_R = .372
EYE = Vector((-.36, 1.17, .18))
CABIN_OPEN = (-1.015, 1.39)
SILL_FRACTION = .86
WHEEL_AT = Vector((-.375, .845, -.305))

# Longitudinal sections: half-width, hood/deck centre, fender crown, shoulder.
BODY = [
    (FRONT, .810, .555, .538, .472), (-2.18, .833, .574, .595, .516),
    (-2.04, .856, .599, .710, .598), (-1.85, .889, .627, .808, .690),
    (-1.61, .918, .660, .855, .749), (-1.23, .923, .716, .866, .774),
    (-.97, .901, .768, .857, .775), (-.72, .877, .801, .851, .786),
    (-.30, .873, .837, .858, .803), (.16, .876, .863, .876, .812),
    (.53, .893, .886, .906, .826), (.90, .935, .916, .965, .854),
    (1.24, .951, .933, .988, .864), (1.57, .948, .922, .962, .837),
    (1.86, .932, .886, .902, .800), (2.10, .896, .835, .842, .747),
    (REAR, .853, .785, .784, .705),
]
# Centre height, roof-edge width, gutter width and edge drop.
CABIN = [
    (-1.12, .750, .642, .754, .020), (-.96, .850, .660, .780, .037),
    (-.70, 1.029, .627, .798, .056), (-.41, 1.215, .592, .807, .056),
    (-.19, 1.291, .563, .812, .053), (.09, 1.318, .551, .814, .046),
    (.35, 1.316, .548, .815, .047), (.56, 1.294, .549, .821, .049),
    (.84, 1.233, .547, .836, .055), (1.10, 1.154, .538, .844, .056),
    (1.36, 1.064, .534, .829, .042), (1.60, .991, .536, .796, .031),
    (1.83, .928, .536, .757, .016), (2.01, .847, .543, .703, .006),
]

TAU = 2 * math.pi
V = Vector
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
CONVERT = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def mix(a, b, t):
    return a + (b - a) * t


def clamp(value, low, high):
    return min(high, max(low, value))


def interpolate(table, point):
    if point <= table[0][0]:
        return table[0][1:]
    if point >= table[-1][0]:
        return table[-1][1:]
    left = next(i for i in range(len(table) - 1) if point <= table[i + 1][0])
    a, b = table[left:left + 2]
    previous = table[max(0, left - 1)]
    following = table[min(len(table) - 1, left + 2)]
    span = b[0] - a[0]
    t = (point - a[0]) / span
    result = []
    for column in range(1, len(a)):
        slope = (b[column] - a[column]) / span
        before = (a[column] - previous[column]) / (a[0] - previous[0]) if left else slope
        after = (following[column] - b[column]) / (following[0] - b[0]) if following != b else slope
        ease_in = 2.0 * before * slope / (before + slope) if before * slope > 0.0 else 0.0
        ease_out = 2.0 * after * slope / (after + slope) if after * slope > 0.0 else 0.0
        result.append(
            (2 * t**3 - 3 * t**2 + 1) * a[column] + (t**3 - 2 * t**2 + t) * span * ease_in
            + (-2 * t**3 + 3 * t**2) * b[column] + (t**3 - t**2) * span * ease_out
        )
    return tuple(result)


def vec(point):
    x, y, z = point
    return Vector((x, -z, y))


def pivot(name, parent=None, point=(0.0, 0.0, 0.0)):
    item = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(item)
    item.parent = parent
    item.location = vec(point)
    return item


def make_material(name, rgb, metal, roughness, emission=0.0, alpha=1.0):
    item = bpy.data.materials.new(name)
    item.diffuse_color = (*rgb, 1.0)
    item.use_nodes = True
    shader = item.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1.0)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = roughness
    if "Coat Weight" in shader.inputs:
        shader.inputs["Coat Weight"].default_value = .32 if metal > .25 else 0.0
        shader.inputs["Coat Roughness"].default_value = .19
    shader.inputs["Emission Color"].default_value = (*rgb, 1.0)
    shader.inputs["Emission Strength"].default_value = emission
    if alpha < 1.0:
        item.surface_render_method = 'DITHERED'
        shader.inputs["Alpha"].default_value = alpha
    return item


def palette_exterior():
    definitions = {
        "paint": ("Porsche 911 Carrera Paint", (.53, .56, .60), .62, .245),
        "glass": ("Porsche Deep Glass", (.036, .063, .076), .14, .12, 0, .30),
        "windshield": ("Porsche Windshield Glass", (.040, .063, .073), .12, .12, 0, .26),
        "optic": ("Smoked optical chamber", (.019, .027, .039), .48, .135),
        "beam_lens": ("Porsche Matrix LED Projector", (.47, .64, .78), .35, .13, .20),
        "projector": ("Optical reflector", (.15, .23, .32), .79, .105),
        "crest": ("Crest enamel gold", (.64, .32, .074), .62, .24),
        "lip": ("Basalt satin", (.047, .052, .060), .38, .33),
        "black": ("Porsche Black Trim", (.012, .015, .020), .10, .68),
        "seam": ("Porsche Panel Seam", (.045, .047, .052), .08, .62),
        "chrome": ("Porsche Satin Trim", (.55, .60, .68), .80, .22),
        "exhaust": ("Porsche Exhaust Steel", (.48, .52, .58), .85, .28),
        "head": ("Porsche Matrix LED", (.82, .90, 1.0), .18, .24, .22),
        "drl": ("Porsche Matrix LED DRL", (.88, .94, 1.0), .15, .22, .35),
        "tail": ("Porsche Rear Light Bar", (.78, .035, .045), .25, .28, .30),
        "amber": ("Porsche Amber Marker", (.80, .42, .12), .20, .30, .12),
        "reverse": ("Porsche Reverse Lens", (.75, .78, .72), .25, .25),
        "tire": ("Porsche Tire Rubber", (.020, .022, .027), 0.0, .88),
        "alloy": ("Porsche Carrera Wheel", (.42, .45, .50), .72, .26),
        "alloy_dark": ("Porsche Wheel Pocket", (.16, .17, .19), .55, .42),
        "rotor": ("Porsche Brake Disc", (.17, .19, .22), .65, .40),
        "caliper": ("Porsche Brake Caliper", (.62, .10, .07), .30, .45),
        "plate": ("Porsche Plate Ivory", (.78, .75, .66), .08, .50),
        "mirror_glass": ("Porsche Mirror Glass", (.55, .65, .70), .75, .12),
        "interior": ("Porsche Cabin Trim", (.030, .032, .036), .05, .75),
    }
    definitions.update(cabin_finishes())
    mats = {key: make_material(*args) for key, args in definitions.items()}
    seat_textile(mats["insert"])
    return mats


def cabin_finishes():
    return {
        "hide": ("Truffle saddle leather", (.225, .103, .057), .015, .49),
        "insert": ("Espresso seat centres", (.104, .062, .047), 0, .76),
        "piping": ("Saddle welt", (.34, .174, .096), .01, .54),
        "carpet": ("Anthracite carpet", (.024, .026, .028), 0, .96),
        "graphite": ("Graphite interior molding", (.032, .034, .036), .07, .52),
        "brushed": ("Satin aluminium", (.31, .33, .35), .76, .32),
        "wheel_hide": ("Steering wheel nappa", (.025, .023, .024), .015, .44),
        "emblem": ("Wheel crest gold", (.51, .29, .081), .61, .28),
        "release": ("Belt release red", (.48, .027, .024), .03, .49),
    }


def seat_textile(material):
    # Seamless two-tone twill, painted into a small embedded glTF texture.
    size = 64
    image = bpy.data.images.new("Saddle twill", width=size, height=size, alpha=False)
    pixels = []
    for y in range(size):
        for x in range(size):
            warp, weft = x//8, y//8
            pale = warp < 4 if (warp+weft) % 4 < 2 else weft < 4
            thread = .90 if (x+y) % 4 == 0 else 1
            color = (.475, .400, .344) if pale else (.295, .259, .234)
            pixels.extend([c*thread for c in color] + [1])
    image.pixels.foreach_set(pixels)
    image.pack()
    tree = material.node_tree
    node = tree.nodes.new('ShaderNodeTexImage')
    node.image = image
    tree.links.new(node.outputs['Color'], tree.nodes['Principled BSDF'].inputs['Base Color'])


def palette_cockpit():
    defs = {
        "hood": ("Cockpit Hood Paint", (.62, .64, .67), .42, .30),
        "gold": ("Porsche Enamel", (.58, .30, .078), .55, .28),
        "face": ("Instrument Graphite", (.012, .015, .020), .12, .33),
        "map": ("PCM Urban Slate", (.030, .066, .082), .08, .42, .18),
        "street": ("PCM Cartography", (.17, .24, .26), .1, .45, .26),
        "route": ("PCM Navigation Amber", (.96, .40, .055), .04, .45, .48),
        "dash": ("Porsche Dash Leather", (.035, .037, .042), .02, .68),
        "dash_top": ("Porsche Dash Top", (.028, .030, .034), .02, .72),
        "stitch": ("Porsche Contrast Stitch", (.55, .12, .10), .05, .60),
        "screen": ("Porsche PCM Screen", (.04, .10, .16), .10, .30, .55),
        "dials": ("Porsche Dials Ink", (.82, .84, .80), .05, .55, .35),
        "needle": ("Porsche Needle Red", (.85, .12, .08), .10, .45, .60),
        "wheel_leather": ("Porsche Wheel Leather", (.025, .026, .030), .02, .70),
        "wheel_spoke": ("Porsche Wheel Spoke", (.10, .11, .13), .45, .40),
        "console": ("Porsche Console Trim", (.08, .09, .11), .35, .45),
        "button": ("Porsche Console Button", (.045, .047, .052), .25, .50),
        "seat": ("Porsche Seat Leather", (.040, .042, .048), .02, .72),
        "pillar": ("Porsche Pillar Trim", (.032, .034, .038), .02, .75),
        "liner": ("Porsche Headliner", (.32, .32, .30), .0, .88),
        "glass_film": ("Porsche Cockpit Film", (.60, .68, .72), .05, .40, 0.0, .02),
        "mirror": ("Porsche Cockpit Mirror", (.60, .68, .72), .70, .15),
        "chrome": ("Porsche Cockpit Bright", (.55, .60, .66), .75, .25),
        "black": ("Porsche Cockpit Black", (.012, .014, .018), .08, .70),
        "speaker": ("Porsche Speaker Mesh", (.020, .022, .026), .15, .75),
    }
    defs.update(cabin_finishes())
    mats = {}
    for key, args in defs.items():
        mats[key] = make_material(*args)
    seat_textile(mats["insert"])
    return mats


class Batch:
    def __init__(self, materials):
        self.materials = materials
        self.vertices = []
        self.faces = []
        self.styles = []

    def add(self, vertices, faces, material, smooth=True, reverse=False):
        start = len(self.vertices)
        self.vertices.extend(vec(point) for point in vertices)
        for face in faces:
            indices = reversed(face) if reverse else face
            self.faces.append(tuple(start + i for i in indices))
            self.styles.append((material, smooth))

    def grid(self, rows, material, smooth=True, reverse=False):
        width = len(rows[0])
        faces = []
        for row in range(len(rows) - 1):
            for column in range(width - 1):
                a = row * width + column
                faces.append((a, a + width, a + width + 1, a + 1))
        self.add([point for row in rows for point in row], faces, material, smooth, reverse)

    def write(self, name, parent):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        slots = list(dict.fromkeys(key for key, _ in self.styles))
        for key in slots:
            mesh.materials.append(self.materials[key])
        for face, (key, smooth) in zip(mesh.polygons, self.styles):
            face.material_index = slots.index(key)
            face.use_smooth = smooth
        mesh.validate()
        # Surface patches meet at the same design coordinates. Weld their borders
        # before generating normals so a moving highlight follows the metal.
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.000012)
        bm.to_mesh(mesh)
        bm.free()
        if "insert" in slots:
            uv = mesh.uv_layers.new(name="Seat weave")
            for loop in mesh.loops:
                co = mesh.vertices[loop.vertex_index].co
                uv.data[loop.index].uv = (co.x/.021, (co.z-co.y)/.021)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.parent = parent
        return obj


def span(a, b, steps):
    return [mix(a, b, i / steps) for i in range(steps + 1)]


def end_sweep(z):
    return (.275 * max(0, (FRONT + .63 - z) / .63)**2
            - .270 * max(0, (z - REAR + .66) / .66)**2)


def shoulder_z(z, u):
    return z + end_sweep(z) * abs(u)**3.2


def arch_height(z):
    d = min(abs(z - AXLE), abs(z + AXLE))
    sill = .151 + .043 * clamp((abs(z) - 1.79) / .45, 0, 1)
    if d < ARCH_R:
        return TIRE_RADIUS + ARCH_R * sqrt(max(0, 1 - (d / ARCH_R)**2))
    return mix(TIRE_RADIUS, sill, clamp((d - ARCH_R) / .032, 0, 1))


def top_at(z, u):
    width, center, peak, shoulder = interpolate(BODY, z)
    # Raised outer wings fall away on both sides. Keep the centre of the bonnet shallow.
    t = abs(u)
    section = [(0, center), (.41, center - .007), (.55, mix(center, peak, .11)),
               (.68, mix(center, peak, .73)), (.79, peak), (.86, mix(peak, shoulder, .07)),
               (.94, mix(peak, shoulder, .36)), (.980, mix(peak, shoulder, .66)), (1, shoulder)]
    return V((u * width, interpolate(section, t)[0], shoulder_z(z, u)))


def flank(z, t, side):
    width, _, _, shoulder = interpolate(BODY, z)
    real_z = shoulder_z(z, 1)
    bottom = arch_height(real_z)
    swell = clamp((bottom - .151) / .40, 0, 1)
    # Sill rolls in below the door, but the rolled arch stays out over the tire.
    profile = [(0, -.073 + swell * .067), (.075, -.045 + swell * .055),
               (.18, -.021 + swell * .031), (.36, -.045 + swell * .044),
               (.65, -.017 + swell * .026), (.87, .006), (1, 0)]
    return V((side * (width + interpolate(profile, t)[0]), mix(bottom, shoulder, t), real_z))


def face_at(z, u, t):
    side = flank(z, t, 1)
    lid = top_at(z, u)
    sign = -1 if z < 0 else 1
    # Round the bumper in profile, recess the valance under the painted bridge.
    rake = interpolate([(0, -.104), (.13, -.062), (.34, -.025), (.59, .009),
                        (.78, .020), (1, 0)], t)[0]
    if z > 0:
        well = clamp((.43-abs(u))/.14, 0, 1) * clamp((.59-t)/.08, 0, 1) * clamp((t-.20)/.10, 0, 1)
        exhaust_pocket = clamp((.20-abs(abs(u)-.64))/.07, 0, 1) * clamp((.31-t)/.085, 0, 1)
        rake -= .047*well + .095*exhaust_pocket
    return V((side.x * u, side.y + t * (lid.y - flank(z, 1, 1).y),
              lid.z + sign * rake * (1 - abs(u)**4)))


def fascia(shell, z, detailed):
    front = z < 0
    sign = -1 if front else 1
    # Model the openings into the bumper surface. Shared borders lead into a deep
    # reveal, a dark radiator at the back and horizontal active grille shutters.
    cuts = [0, .49, .554, .924, 1] if front else [0, .90, 1]
    levels = [0, .10, .19, .64, .72, .88, 1] if front else [0, .13, .30, .44, .82, 1]
    for side in (-1, 1):
        for col, (lo, hi) in enumerate(zip(cuts, cuts[1:])):
            for row, (a, b) in enumerate(zip(levels, levels[1:])):
                us = span(lo, hi, max(2, round((hi-lo)*(38 if detailed else 18))))
                ts = span(a, b, max(2, round((b-a)*12)))
                def point(u, t, depth=0):
                    if front:
                        # Side mouths lean outward, with radiused outer corners.
                        u += (.065 * (.55-t) - .045 * ((t-.43)/.24)**4) * sin(pi*t)**2 * sin(pi*u)
                    p = face_at(z, u*side, t)
                    p.z -= sign * depth
                    return p
                hole = front and col in (0, 2) and row == 2
                color = "black" if hole else ("lip" if row == 0 or (not front and row < 3 and col == 0) else "paint")
                shell.grid([[point(u, t, .070 if hole else 0) for u in us] for t in ts],
                           color, reverse=(side == sign))
                if not hole:
                    continue
                rims = [[(u, a) for u in us], [(hi, t) for t in ts],
                        [(u, b) for u in reversed(us)]]
                if lo:
                    rims.append([(lo, t) for t in reversed(ts)])
                for edge in rims:
                    shell.grid([[point(u, t, depth) for u, t in edge] for depth in [0, .012, .070]],
                               "lip", reverse=(side != sign))
                for t in [.29, .42, .55]:
                    shell.grid([[point(u, t+dt, depth) for u in us]
                                for dt, depth in [(-.012, .045), (.001, .016), (.017, .015), (.016, .057)]],
                               "lip", reverse=(side == sign))


def build_body(shell, detailed):
    z_values = set(span(FRONT, REAR, 90 if detailed else 27)) | {p[0] for p in BODY}
    for axle in (-AXLE, AXLE):
        z_values.update(axle + ARCH_R * cos(a) for a in span(0, pi, 38 if detailed else 14))
        for end in (-1, 1):
            z_values.update(axle + end*(ARCH_R + d) for d in [0, .012, .032, .045])
    zs = sorted(z_values | set(CABIN_OPEN))
    bands = [0, .075, .18, .36, .65, .87] if detailed else [0, .18, .36, .78]
    across = sorted(set(span(0, 1, 22 if detailed else 10)) | {.41, .55, .68, .79, .86, .94, .980})
    if not detailed:
        across = [0, .27, .41, .55, .68, .79, .86, .94, .98, 1]
    half = len(bands) + len(across)
    cut = across.index(SILL_FRACTION)
    rows = [[flank(z, t, -1) for t in bands] +
            [top_at(z, -u) for u in reversed(across[1:])] + [top_at(z, u) for u in across] +
            [flank(z, t, 1) for t in reversed(bands)] for z in zs]
    # The bonnet and engine deck terminate at their bulkheads. Between them
    # only the two outer strips continue, forming the rolled door shoulders.
    start, end = [zs.index(z) for z in CABIN_OPEN]
    shell.grid(rows[:start+1], "paint")
    shell.grid(rows[end:], "paint")
    shell.grid([r[:half-cut] for r in rows[start:end+1]], "paint")
    shell.grid([r[half-1+cut:] for r in rows[start:end+1]], "paint")
    for s in (-1, 1):
        rows = []
        for z in zs:
            p = flank(z, 0, s)
            rows.append([p, p + V((-s*.010, -.004, 0)), p + V((-s*.030, .000, 0)),
                         V((s*.61, p.y-.009, p.z)), V((s*.61, .148, p.z))])
        shell.grid([r[:2] for r in rows], "paint", reverse=s < 0)
        shell.grid([r[1:] for r in rows], "black", reverse=s < 0)
    for z in (FRONT, REAR):
        us = span(-1, 1, 36)
        edge = [face_at(z, u, 0) for u in us]
        inner = [V((u*.61, .148, shoulder_z(z, 1))) for u in us]
        shell.grid([edge, inner], "black", reverse=z < 0)
    shell.grid([[(-.61, .148, shoulder_z(z, 1)), (.61, .148, shoulder_z(z, 1))]
                for z in (FRONT, REAR)], "black", reverse=True)
    for z in (FRONT, REAR):
        fascia(shell, z, detailed)


def smooth_outline(points, subdivisions=4):
    def curve(a, b, c, d, t):
        return 0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t**2
                      + (-a + 3 * b - 3 * c + d) * t**3)
    points = [Vector(point) for point in points]
    return [curve(points[(i - 1) % len(points)], points[i], points[(i + 1) % len(points)],
                  points[(i + 2) % len(points)], k / subdivisions)
            for i in range(len(points)) for k in range(subdivisions)]


def stroke(panel, material, line, projection, radius=.006, lift=.008, closed=False, count=6):
    points = [Vector(projection(*p, lift)) for p in line]
    tube(panel, material, points, radius, closed, count)


def tube(panel, material, points, radius, closed=False, count=6):
    if len(points) < 2:
        return
    rows = []
    for i, point in enumerate(points):
        prior = points[(i-1) % len(points)] if closed or i > 0 else point
        later = points[(i+1) % len(points)] if closed or i + 1 < len(points) else point
        direction = (later - prior)
        if direction.length < 1e-9:
            direction = Vector((0, 0, 1))
        else:
            direction = direction.normalized()
        axis = Vector((0, 1, 0)) if abs(direction.y) < .88 else Vector((0, 0, 1))
        side = direction.cross(axis).normalized()
        up = side.cross(direction).normalized()
        rows.append([point + radius * (side * cos(2*pi*k/count) + up * sin(2*pi*k/count))
                     for k in range(count + 1)])
    if closed:
        rows.append(rows[0])
    panel.grid(rows, material, reverse=False)


def skin(batch, rows, finish, reverse=False):
    """One connected surface, including material boundaries, for continuous normals."""
    n = len(rows[0])
    start = len(batch.vertices)
    batch.vertices.extend(vec(p) for row in rows for p in row)
    for r in range(len(rows)-1):
        for c in range(n-1):
            a = start + r*n+c
            face = (a, a+n, a+n+1, a+1)
            batch.faces.append(face[::-1] if reverse else face)
            batch.styles.append((finish(r, c), True))


def cabin_top(z, u):
    h, w, _, drop = interpolate(CABIN, z)
    return V((w*u, h-drop*(.38*u**2 + .62*u**6), z))


def cabin_side(z, t, s):
    h, w, gutter, drop = interpolate(CABIN, z)
    body_w = interpolate(BODY, z)[0]
    base = top_at(z, gutter/body_w)[1] - .014
    return V((s*(mix(gutter, w, t) + .029*sin(pi*t)), mix(base, h-drop, t), z))


def build_cabin(shell, detailed):
    # Sweep both windscreen edges across the car in plan. Each band includes its
    # own weatherstrip, so the glass cannot intersect a supporting painted skin.
    start, end = CABIN[0][0], CABIN[-1][0]
    boundaries = [start, -1.02, -1.005, -.332, -.316, .546, .563, 1.49, 1.51, end]
    trim = [.0, .40, .70, .88, .935, .951, .978, 1]
    us = sorted(set(trim + [-u for u in trim]))
    def warp(z, u):
        return z + abs(u)**2.8 * interpolate([(start, 0), (-1.02, .079), (-.332, .041),
                                               (.55, -.028), (1.50, -.111), (end, 0)], z)[0]
    lengths = sorted(set(boundaries + span(start, end, 74 if detailed else 35)))
    top_rows = [[cabin_top(warp(z, u), u) for u in us] for z in lengths]
    def roof_finish(r, c):
        z = (lengths[r]+lengths[r+1])*.5
        u = abs((us[c]+us[c+1])*.5)
        for a, b, name in [(-1.02, -.316, "windshield"), (.546, 1.51, "glass")]:
            if a <= z <= b and u <= .951:
                return "black" if u > .935 or z < a+.016 or z > b-.017 else name
        return "paint"
    skin(shell, top_rows, roof_finish)
    outline = [(-.974, .15, .15), (-.92, .055, .49), (-.75, .05, .77),
               (-.53, .045, .881), (-.23, .045, .912), (.20, .052, .913),
               (.52, .076, .898), (.80, .114, .848), (1.02, .18, .711),
               (1.16, .25, .548), (1.237, .355, .355)]
    edge_z = sorted({warp(z, 1) for z in lengths} | {p[0] for p in outline} |
                    {.358, .367, .405, .414})
    for s in (-1, 1):
        rows = []
        for z in edge_z:
            lo, hi = interpolate(outline, z)
            seal = min(.018, (hi-lo)*.24)
            rows.append([cabin_side(z, t, s) for t in
                         (0, lo, lo+seal, mix(lo, hi, .53), hi-seal, hi, 1)])
        def side_finish(r, c):
            z = (edge_z[r]+edge_z[r+1])*.5
            if not outline[0][0] < z < outline[-1][0] or c in (0, 5):
                return "paint"
            if c in (1, 4) or .358 < z < .414:
                return "black"
            return "glass"
        skin(shell, rows, side_finish, reverse=s > 0)
    if detailed:
        for left, right in [(-.84, -.01), (.035, .76)]:
            curve = [cabin_top(warp(-.967 + .016*sin(t*pi), u), u) + Y*.006
                     for t, u in zip(span(0, 1, 14), span(left, right, 14))]
            tube(shell, "black", curve, .007, count=6)


def cabin_tub(batch, detailed):
    front, rear = CABIN_OPEN
    zs = sorted(set(span(front, rear, 32 if detailed else 15) + [0.56, .85, 1.04]))
    sill = [top_at(z, SILL_FRACTION) for z in zs]
    # Footwells and seat rails sit on a 24 cm floor. Above the rear axle the
    # floor steps up to the rear shelf. Close every edge against the body cut.
    floor = [(front, .345), (-.77, .255), (-.53, .236), (.56, .236),
             (.70, .29), (.91, .415), (1.12, .49), (rear, .53)]
    rows = []
    for z, edge in zip(zs, sill):
        h = interpolate(floor, z)[0]
        w = edge.x
        side = [(w, edge.y, z), (w-.004, edge.y-.026, z), (w-.037, edge.y-.052, z),
                (w-.048, mix(h, edge.y, .68), z), (w-.024, mix(h, edge.y, .47), z),
                (w-.052, h+.028, z), (w-.084, h, z)]
        rows.append([(-x, y, v) for x, y, v in side] + list(reversed(side)))
    def door_finish(r, c):
        band = min(c, 12-c)
        return "carpet" if band >= 4 else ("hide" if band == 2 else "graphite")
    skin(batch, rows, door_finish)
    for z, row in [(front, rows[0]), (rear, rows[-1])]:
        w = row[-1][0]
        batch.grid([[V((u*w, interpolate(floor, z)[0], z)) for u in span(-1, 1, 20)],
                    [top_at(z, u*SILL_FRACTION) for u in span(-1, 1, 20)]],
                   "carpet", reverse=z == front)
    # Rear shelf returns to the bottom of the rear glass; the partition below
    # slopes down behind the compact rear seats.
    batch.grid([[(u*(.665+.056*t), mix(.772, .914, t)-.018*u*u, mix(1.09, rear, t))
                 for u in span(-1, 1, 12)] for t in span(0, 1, 5)], "carpet")


def exterior_dashboard(batch):
    batch.grid([[(u*.742, h-.035*u*u, z+.058*u*u) for u in span(-1, 1, 18)]
                for z, h in [(-1.016, .785), (-.88, .837), (-.68, .891), (-.49, .909),
                             (-.447, .888), (-.435, .79), (-.453, .724), (-.607, .64)]],
               "graphite")
    # Instrument binnacle as seen through the windscreen.
    batch.grid([[(-.371+.210*u, .887+h*max(0, 1-u*u), z) for u in span(-1, 1, 22)]
                for z, h in [(-.61, .008), (-.54, .071), (-.445, .096), (-.415, .077)]],
               "graphite")


def upholstered_pad(batch, cx, sections, upright, detailed, insert_range=None):
    # Each transverse section runs over the facing, rolls around the edge, then
    # returns across the back shell. Front face, bolsters and welt share a seam.
    stations = sorted({p[0] for p in sections} | set(span(sections[0][0], sections[-1][0],
                                                            18 if detailed else 7)))
    if insert_range:
        stations = sorted(set(stations) | set(insert_range))
    us = [-1, -.965, -.88, -.76, -.63, -.58, -.46, -.24, 0, .24, .46, .58, .63, .76, .88, .965, 1]
    if not detailed:
        us = [-1, -.88, -.75, -.58, 0, .58, .75, .88, 1]
    def point(width, station, depth):
        return V((cx+width, station, -depth) if upright else (cx+width, depth, station))
    def profile(station, u):
        width, face, bolster, thick = interpolate(sections, station)
        arch = exp(-((abs(u)-.82)/.18)**2)
        return point(u*width, station, face + bolster*arch + .005*(1-u*u) - .016*abs(u)**10)
    rows = []
    for station in stations:
        w, face, bolster, thick = interpolate(sections, station)
        facing = [profile(station, u) for u in us]
        depth = face-thick
        rows.append(facing + [point(w*1.018, station, face-.032),
                              point(w*.987, station, depth+.009), point(w*.91, station, depth),
                              point(0, station, depth-.007), point(-w*.91, station, depth),
                              point(-w*.987, station, depth+.009), point(-w*1.018, station, face-.032), facing[0]])
    def finish(r, c):
        if c >= len(us):
            return "graphite" if upright and c > len(us) and c < len(us)+5 else "hide"
        if c+1 < len(us) and insert_range and insert_range[0] <= stations[r] < insert_range[1]:
            if abs((us[c]+us[c+1])*.5) < .58:
                return "insert"
        return "hide"
    skin(batch, rows, finish)
    batch.add(rows[0][:-1], [tuple(range(len(rows[0])-1))], "hide", smooth=False)
    batch.add(rows[-1][:-1], [tuple(reversed(range(len(rows[-1])-1)))], "hide", smooth=False)
    if detailed and insert_range:
        for s in (-1, 1):
            path = [profile(t, s*.608) + (-Z if upright else Y)*.0009
                    for t in stations if insert_range[0] <= t <= insert_range[1]]
            line_on(batch, "piping", path, .0018, count=5)


def cabin_furniture(parent, materials, detailed):
    for side, suffix in [(-1, "L"), (1, "R")]:
        cx = .366*side
        pad = Batch(materials)
        # Cushion stations use fore/aft position, backrest stations use height.
        upholstered_pad(pad, cx, [
            (-.304, .176, .382, .004, .040), (-.286, .219, .411, .011, .080),
            (-.238, .238, .432, .023, .102), (-.154, .244, .426, .047, .103),
            (.045, .237, .393, .077, .080), (.180, .221, .389, .059, .078),
            (.260, .199, .394, .025, .080), (.280, .170, .381, .010, .058)
        ], False, detailed, (-.24, .18))
        upholstered_pad(pad, cx, [
            (.396, .176, -.223, .025, .076), (.425, .210, -.202, .058, .103),
            (.510, .220, -.205, .099, .106), (.625, .216, -.229, .093, .092),
            (.735, .208, -.257, .071, .084), (.847, .227, -.296, .073, .074),
            (.922, .226, -.325, .068, .071), (.970, .202, -.349, .045, .061),
            (1.008, .152, -.372, .015, .053), (1.018, .129, -.382, .006, .044)
        ], True, detailed, (.458, .933))
        # Separate adjustable head restraint on two steel posts.
        for rail in (-.067, .067):
            line_on(pad, "brushed", [(cx+rail, 1.001, .410), (cx+rail, 1.075, .428)], .007,
                    count=8 if detailed else 5)
        upholstered_pad(pad, cx, [
            (1.046, .090, -.385, .001, .048), (1.055, .119, -.369, .002, .068),
            (1.080, .133, -.359, .003, .082), (1.137, .125, -.374, .004, .082),
            (1.173, .102, -.393, .002, .060), (1.185, .072, -.405, .000, .035)
        ], True, detailed)
        pad.write("Sport Seat " + suffix, parent)
        base = CBatch(materials)
        for offset in [-.145, .145]:
            base.box((cx+offset, .256, -.015), (.030, .039, .462), "brushed")
            base.box((cx+offset, .295, .003), (.052, .062, .39), "graphite")
        base.box((cx, .325, -.009), (.414, .059, .428), "graphite")
        x = cx - side*.245
        base.tube([(x, .277, .18), (x-side*.009, .452, .165)], .012, "graphite", 6)
        base.box((x-side*.009, .455, .166), (.034, .061, .043), "graphite")
        base.box((x-side*.009, .487, .166), (.024, .008, .031), "release")
        base.write("Seat Mount " + suffix, parent)
        rear = Batch(materials)
        upholstered_pad(rear, cx, [(.605, .153, .440, .006, .062), (.65, .185, .47, .018, .081),
                                   (.735, .197, .475, .029, .083), (.872, .183, .486, .027, .079),
                                   (.908, .144, .50, .009, .061)], False, False, (.65, .872))
        upholstered_pad(rear, cx, [(.483, .152, -.883, .018, .060), (.542, .181, -.900, .048, .071),
                                   (.670, .182, -.953, .044, .064), (.761, .169, -1.010, .030, .057),
                                   (.815, .133, -1.055, .004, .043)], True, False, (.542, .761))
        rear.write("Rear Seat " + suffix, parent)
    # Narrow central tunnel, continuous from the selector to the stitched armrest.
    console = Batch(materials)
    rows = []
    for z, w, h in [(-.53, .144, .749), (-.44, .142, .717), (-.29, .131, .655),
                    (-.13, .121, .599), (.07, .117, .569), (.29, .107, .551), (.47, .096, .488)]:
        rows.append([(u*w, y, z) for u, y in [(-1, .24), (-1, h-.052), (-.96, h-.015),
                                                 (-.85, h), (.85, h), (.96, h-.015), (1, h-.052), (1, .24)]])
    skin(console, rows, lambda r,c: "graphite" if c in (0,3,6) else "hide")
    console.add(rows[-1], [tuple(reversed(range(8)))], "graphite")
    console.write("Centre Tunnel", parent)
    top = CBatch(materials)
    rest = Batch(materials)
    arm = [(-.044,.073,.582,.004,.026),(-.030,.092,.596,.004,.033),
           (.005,.100,.603,.005,.040),(.205,.100,.597,.004,.045),
           (.291,.092,.580,.003,.039),(.301,.074,.567,.002,.025)]
    upholstered_pad(rest, 0, arm, False, detailed)
    rest.write("Leather Armrest", parent)
    top.box((0, .683, -.322), (.084, .014, .116), "graphite")
    top.box((0, .709, -.322), (.052, .044, .050), "brushed", .008)
    top.box((0, .732, -.322), (.056, .015, .058), "graphite", .006)
    for x in [-.058, .058]:
        for i in range(3):
            top.box((x, .658-i*.012, -.290+i*.033), (.022, .007, .020), "graphite")
    top.write("Selector and Armrest", parent)


def on_lid(x, z, raise_by=0):
    return top_at(z, x/interpolate(BODY, z)[0]) + Y*raise_by


def line_on(batch, mat, points, radius, closed=False, count=6):
    tube(batch, mat, [V(p) for p in points], radius, closed, count)


def lights_and_hood(shell, detailed):
    # Face the optics upward and forward on the leading slope of each wing.
    # Each ring samples the wing surface, including its compound curvature.
    n = 48 if detailed else 20
    for s in (-1, 1):
        def lens(u, v, h):
            x = s * (.656 + .136*u + .025*v)
            z = -2.025 + .189*v - .018*u
            return on_lid(x, z, .005 + h + .015*max(0, 1-u*u-v*v))
        def optic(cx, cy, rx, ry, layers, colors):
            loops = [[lens(cx+rx*rad*cos(a), cy+ry*rad*sin(a), h) for a in span(0, TAU, n)]
                     for rad, h in layers]
            for l, mat in enumerate(colors):
                shell.grid(loops[l:l+2], mat, reverse=s < 0)
        optic(0, 0, 1, 1, [(1.08, .001), (1.04, .005), (1, .007), (.965, .006),
                            (.82, .004), (.55, .005), (.001, .006)],
              ["seam", "lip", "chrome", "optic", "optic", "optic"])
        optic(0, -.06, .338, .31, [(1, .010), (.92, .016), (.77, .012), (.69, .012),
                                    (.40, .019), (.001, .022)],
              ["black", "chrome", "black", "projector", "beam_lens"])
        # Brushed optic carriers bracket the projector, under the four daylights.
        for yy in (-.62, .61):
            line_on(shell, "alloy_dark", [lens(xx, yy-.05*(xx/.52)**2, .009)
                                          for xx in span(-.51, .51, 10)], .004, count=5)
        for xx in (-.51, .51):
            for yy in (-.44, .41):
                line_on(shell, "drl", [lens(xx+k, yy+.028*(k/.14)**2, .014)
                                      for k in span(-.14, .14, 6)], .007, count=6)
        # Narrow bumper signal on the painted bridge above each side inlet.
        curve = [face_at(FRONT, s*u, .78) - Z*.005 for u in span(.595, .921, 16)]
        line_on(shell, "black", curve, .014)
        line_on(shell, "head", [p - Z*.008 for p in curve[1:-1]], .004)
    border = [(-.480, -.989), (-.463, -1.41), (-.425, -1.81), (-.356, -2.117),
              (-.296, -2.155), (0, -2.170), (.296, -2.155), (.356, -2.117),
              (.425, -1.81), (.463, -1.41), (.480, -.989), (0, -1.039)]
    line_on(shell, "seam", [on_lid(x, z, .0023) for x, z in smooth_outline(border, 7)],
            .0022 if detailed else .0027, True, 5)
    shape = [(-.025, .025), (0, .030), (.025, .025), (.022, -.006), (.013, -.026),
             (0, -.037), (-.013, -.026), (-.022, -.006)]
    shell.add([on_lid(x, -2.113+z, .005) for x, z in shape], [tuple(range(len(shape)))], "crest")
    if detailed:
        for off in [-.004, .006, .016]:
            line_on(shell, "black", [on_lid(x, -2.113+off, .007) for x in [-.018, -.005]], .0016)


LETTERS = {
    "P": [[(0, 0), (0, 1), (.52, 1), (.62, .85), (.62, .62), (.50, .52), (0, .52)]],
    "O": [[(0, 0), (0, 1), (.55, 1), (.66, .88), (.66, .12), (.55, 0), (0, 0)]],
    "R": [[(0, 0), (0, 1), (.52, 1), (.66, .85), (.66, .64), (.52, .54), (0, .54)],
          [(.30, .54), (.71, 0)]],
    "S": [[(.62, .88), (.45, 1), (.12, 1), (0, .86), (0, .72), (.12, .60), (.50, .44),
           (.62, .32), (.62, .14), (.50, 0), (.12, 0), (0, .12)]],
    "C": [[(.62, .88), (.45, 1), (.12, 1), (0, .86), (0, .14), (.12, 0), (.45, 0), (.62, .12)]],
    "H": [[(0, 0), (0, 1)], [(0, .52), (.62, .52)], [(.62, 0), (.62, 1)]],
    "E": [[(.66, 1), (0, 1), (0, 0), (.66, 0)], [(0, .55), (.52, .55)]],
    "A": [[(0, 0), (.33, 1), (.66, 0)], [(.12, .38), (.54, .38)]],
    "9": [[(.62, .55), (.55, .95), (.30, 1.05), (.08, .92), (.02, .70), (.12, .52),
           (.35, .48), (.60, .55), (.62, .30), (.50, 0), (.12, 0), (0, .12)]],
    "1": [[(.18, .82), (.36, 1), (.36, 0)], [(0, 0), (.62, 0)]],
    " ": [],
}


def face_text(panel, content, center, y, height, projection, material="chrome", lift=.030):
    width = .95 * height
    gap = width * .35
    total = len(content) * width + (len(content) - 1) * gap
    start = center - total * .5
    for i, char in enumerate(content):
        for line in LETTERS.get(char, []):
            stroke(panel, material, [(start + (width + gap) * i + height * x, y + height * (v - .5))
                                      for x, v in line], projection, height * .070, lift, count=4)


def rear_details(shell, detailed):
    # A recessed smoked carrier wraps into the hips. Its red blade thickens at
    # the ends, where the molded housing continues forward along each fender.
    for s in (-1, 1):
        def lamp(u, t):
            if u <= 1:
                p = face_at(REAR, s*u, t)
                return p + V((s*.002*u, 0, .007))
            z = REAR - (u-1)*.68
            p = flank(z, t, s)
            return p + V((s*.005, 0, .006*max(0, 1-(u-1)*6)))
        us = span(0, 1, 30 if detailed else 15) + span(1, 1.44, 14 if detailed else 7)[1:]
        rows = []
        for u in us:
            tip = clamp((1.44-u)/.32, 0, 1)
            approach = clamp((u-.49)/.51, 0, 1)
            # Compensate for shoulder roll-off before wrapping around the corner.
            top = .891 + .094*approach**1.65 - .15*max(u-1, 0)
            height = (.066 + .035*exp(-((u-.99)/.28)**2))*tip + .002
            rows.append([lamp(u, top-height*k) for k in (1, .72, .57, .23, .15, 0)])
        cols = ["optic", "tail", "tail", "tail", "optic"]
        skin(shell, rows, lambda r, c: cols[c], reverse=s < 0)
    # Lettering on the curved panel below the light strip.
    def script_point(x, y, lift):
        p = face_at(REAR, x/.853, .735 + (y-.65)/.58)
        return p + Z*lift
    face_text(shell, "PORSCHE", 0, .65, .038, script_point, "lip", .010)
    if detailed:
        face_text(shell, "911", 0, .605, .022, script_point, "chrome", .010)
    # The engine breathes through a black inset between the rear glass and spoiler.
    def deck(x, z, h):
        w = interpolate(CABIN, z)[1]
        p = cabin_top(z, x/w)
        return V((x, max(p.y, on_lid(x, z).y)+h, z))
    xs = span(-1, 1, 26 if detailed else 16)
    def vent(u, t, h):
        a = 1.518 - .099*u*u
        b = 1.838 - .091*u*u
        return deck(.46*u*(1-.040*t), mix(a, b, t), h)
    shell.grid([[vent(u, t, .006) for u in xs] for t in span(0, 1, 10)], "black")
    for u in span(-.965, .965, 23 if detailed else 17):
        shell.grid([[vent(u+v, t, h) for v, h in [(-.012, .007), (-.006, .016),
                                                     (.006, .017), (.012, .007)]]
                    for t in span(.035, .965, 6)], "lip" if abs(u) > .085 else "tail")
    # Trailing edge of the retractable deck spoiler.
    edge = [on_lid(x, 2.118-.118*(abs(x)/.72)**2, .0025) for x in span(-.72, .72, 42)]
    line_on(shell, "seam", edge, .003, count=5)
    # Stamped plate recess. Set the rigid plate against the deepest point of the well.
    def plate(x, y, h):
        return V((x, y, 2.209+h))
    def plaque(w, h, y, depth, mat):
        points = [(w, y+h-.010), (w-.010, y+h), (-w+.010, y+h), (-w, y+h-.010),
                  (-w, y-h+.010), (-w+.010, y-h), (w-.010, y-h), (w, y-h+.010)]
        shell.add([plate(x, v, depth) for x, v in points], [tuple(range(8))], mat)
    plaque(.218, .063, .433, .003, "black")
    plaque(.212, .057, .433, .006, "plate")
    face_text(shell, "911", 0, .433, .061, plate, "black", .008)
    # Oval rolled exhaust tips with a hollow return and a dark baffle.
    for s in (-1, 1):
        x = .518*s
        rows = [[V((x+.079*r*cos(a), .291+.049*r*sin(a), 2.145+dz)) for a in span(0, TAU, 32 if detailed else 18)]
                for r, dz in [(1, -.079), (1, .014), (.94, .024), (.79, .024), (.75, .012), (.72, -.062), (.001, -.063)]]
        for j in range(len(rows)-1):
            shell.grid(rows[j:j+2], "exhaust" if j < 4 else "black", reverse=True)
        line_on(shell, "tail", [face_at(REAR, s*u, .38) + Z*.005 for u in span(.72, .90, 8)], .007)


def ellipse_mesh(batch, material, center, extent, longitudinal=16, vertical=9):
    rows = []
    for j in range(vertical + 1):
        y = -cos(pi*j/vertical)
        rim = sin(pi*j/vertical)
        rows.append([(center[0] + extent[0]*rim*cos(2*pi*i/longitudinal),
                      center[1] + extent[1]*y, center[2] + extent[2]*rim*sin(2*pi*i/longitudinal))
                     for i in range(longitudinal+1)])
    batch.grid(rows, material)


def side_details(shell, detailed):
    for s in (-1, 1):
        def door(z, y, outset=.002):
            # Follow the crown above the belt and roll into the lower door skin.
            shoulder = interpolate(BODY, z)[3]
            low = arch_height(z)
            if y <= shoulder:
                p = flank(z, clamp((y-low)/(shoulder-low), 0, 1), s)
                return p + X*(s*outset)
            lo, hi = .79, 1.
            for _ in range(12):
                u = (lo+hi)*.5
                if top_at(z, u)[1] < y:
                    hi = u
                else:
                    lo = u
            return top_at(z, s*u) + V((s*outset, outset, 0))
        outline = [(-.912, .835), (-.811, .785), (-.745, .686), (-.707, .389),
                   (-.650, .245), (-.525, .215), (.331, .216), (.487, .264),
                   (.604, .480), (.637, .715), (.613, .885)]
        curve = smooth_outline([outline[0], *outline, outline[-1]], 7)
        line_on(shell, "seam", [door(z, y) for z, y in curve[7:len(outline)*7+1]],
                .0026, count=5)
        # Rocker blade grows out of the door skin and returns into both wheel wells.
        rows = []
        for t in span(0, 1, 30 if detailed else 14):
            z = mix(-.812, .814, t)
            bulge = sin(pi*t)**.65
            rows.append([door(z, y, offset*bulge) for y, offset in [
                (.156, .000), (.162, .019), (.178, .024), (.201, .009), (.222, .001)]])
        skin(shell, rows, lambda r, c: "lip" if c < 2 else "paint", reverse=s > 0)
        # Slim, flush body-coloured handle, a dark reveal underneath.
        line_on(shell, "black", [door(z, .779+.003*cos(t*pi), .004)
                                for t, z in zip(span(0, 1, 10), span(.379, .514, 10))], .009)
        line_on(shell, "paint", [door(z, .783, .008) for z in span(.384, .509, 8)], .006)
        if s > 0 and detailed:
            line_on(shell, "seam", [top_at(-1.22+.100*v, .852+.077*u) + Y*.002
                                    for u, v in [(cos(a), sin(a)) for a in span(0, TAU, 32)[:-1]]],
                    .0022, True, 5)
        # Quarter-window joint, painted upper mirror cap and black lower bowl.
        line_on(shell, "black", [(s*.818, .855, -.643), (s*.876, .878, -.622),
                                (s*.925, .931, -.619)], .026, count=9)
        n = 28 if detailed else 14
        loops = []
        for z, w, h, y in [(-.755, .012, .010, .961), (-.735, .075, .041, .962),
                            (-.698, .109, .055, .961), (-.632, .117, .055, .959),
                            (-.591, .110, .046, .957), (-.585, .099, .039, .958)]:
            loops.append([V((s*(.971+w*cos(a)), y+h*sin(a), z+.025*cos(a))) for a in span(0, TAU, n)])
        skin(shell, loops, lambda r, c: "black" if r == 4 or sin(TAU*(c+.5)/n)<-.30 else "paint",
             reverse=s > 0)
        shell.add(loops[-1][:-1], [tuple(range(n))], "mirror_glass", reverse=s < 0)


def turned(batch, material, rings, side, segments):
    rows = [[(side * offset, radius * cos(2*pi*i/segments), radius * sin(2*pi*i/segments))
             for i in range(segments + 1)] for offset, radius in rings]
    batch.grid(rows, material, reverse=side > 0)


def build_wheel(materials, steering, suffix, side, detailed, rear=False):
    parent = pivot("Wheel_" + suffix, steering)
    road = Batch(materials)
    segments = 56 if detailed else 28
    half_w = .139 if rear else .122
    # Low-profile 911 tires: short sidewalls, wide tread.
    turned(road, "tire", [
        (-half_w, .252), (-half_w, .292), (-half_w+.012, .318), (-half_w+.030, .333),
        (-.060, TIRE_RADIUS), (.060, TIRE_RADIUS), (half_w-.030, .333), (half_w-.012, .318),
        (half_w, .292), (half_w, .252),
    ], side, segments)
    # Rim barrel + face.
    turned(road, "alloy_dark", [(0.015, .245), (.095, .245), (half_w-.008, .248)], side, segments)
    turned(road, "alloy", [(half_w-.020, .248), (half_w-.002, .250), (half_w+.004, .242),
                          (half_w-.002, .228)], side, segments)
    turned(road, "black", [(.012, .001), (.012, .225), (.090, .224)], side, segments)
    # Brake disc + hub.
    turned(road, "rotor", [(.055, .001), (.055, .168), (.063, .168), (.063, .001)], side, segments)
    turned(road, "alloy", [(.095, .001), (.095, .048), (half_w+.006, .050), (half_w+.012, .040),
                          (half_w+.012, .001)], side, segments)
    # Five forked spokes with a recessed root, chamfered faces and machined shoulders.
    for i in range(5):
        angle = TAU*i/5+.14
        for branch in (-1, 1):
            rings = []
            for r, spread, w, axial in [(.036, .002, .010, -.024), (.070, .009, .013, -.019),
                                         (.110, .019, .011, -.013), (.181, .035, .009, -.004),
                                         (.241, .054, .012, -.009)]:
                center = spread*branch + .010*sin(pi*(r-.036)/.205)
                rings.append([(side*(half_w+axial+depth),
                               r*cos(angle)-(center+off)*sin(angle),
                               r*sin(angle)+(center+off)*cos(angle))
                              for off, depth in [(-w, -.020), (-w, -.003), (-w+.004, .001),
                                                 (w-.004, .001), (w, -.003), (w, -.020)]])
            skin(road, rings, lambda row, col: "alloy" if col in (1, 2, 3) else "alloy_dark",
                 reverse=side < 0)
    if detailed:
        for row, radius in enumerate((.136, .157)):
            for angle in span(0, TAU, 24)[:-1]:
                angle += row*.068
                hole = [(side*.064, radius*cos(angle)+.0033*cos(a),
                         radius*sin(angle)+.0033*sin(a)) for a in span(0, TAU, 8)[:-1]]
                road.add(hole, [tuple(range(8))], "black", reverse=side < 0)
    if detailed:
        # Tread grooves.
        for row in (-.070, -.023, .023, .070):
            w = half_w - .015
            if abs(row) < w:
                turned(road, "black", [(row - .0025, .3392), (row + .0025, .3395)], side, segments)
        # Center lock + bolts.
        ellipse_mesh(road, "chrome", (side*(half_w+.013), 0, 0), (.008, .018, .018), 12, 6)
        for bolt in range(5):
            angle = 2.0 * pi * bolt / 5 + .31
            ellipse_mesh(road, "alloy_dark", (side*(half_w+.008), .030*cos(angle), .030*sin(angle)),
                         (.006, .005, .005), 8, 5)
    # Caliper (fixed, not rotating): parent to steering, not wheel.
    rotor = Batch(materials)
    caliper_x = side * .066
    ellipse_mesh(rotor, "caliper", (caliper_x, .020, .150), (.034, .068, .028), 16 if detailed else 10, 7)
    if detailed:
        # Caliper lettering hint: white stripe.
        rotor.add([(caliper_x + side*.035, .045, .135), (caliper_x + side*.035, -.005, .135),
                   (caliper_x + side*.035, -.005, .165), (caliper_x + side*.035, .045, .165)],
                  [(0, 1, 2, 3)], "plate", False)
    rotor.write("Caliper_" + suffix, steering)
    road.write("Tire_" + suffix, parent)


# ---------------- Cockpit (eye at origin) ----------------

def cnode(name, parent=None, at=(0, 0, 0), rot_x_deg=0.0):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.empty_display_size = .05
    o.parent = parent
    o.location = CONVERT @ V(at)
    if rot_x_deg:
        basis = Matrix.Rotation(math.radians(rot_x_deg), 3, 'X')
        o.rotation_euler = (CONVERT @ basis @ CONVERT.transposed()).to_euler()
    return o


class CBatch:
    """Cockpit batch: points already in eye-relative game coords."""
    def __init__(self, materials):
        self.materials = materials
        self.vertices = []
        self.faces = []
        self.styles = []

    def add(self, vertices, faces, material, smooth=True, reverse=False):
        start = len(self.vertices)
        self.vertices.extend(CONVERT @ V(p) for p in vertices)
        for face in faces:
            idx = tuple(reversed(face)) if reverse else tuple(face)
            self.faces.append(tuple(start + i for i in idx))
            self.styles.append((material, smooth))

    def grid(self, rows, material, smooth=True, reverse=False):
        w = len(rows[0])
        faces = []
        for r in range(len(rows) - 1):
            for c in range(w - 1):
                a = r * w + c
                faces.append((a, a + w, a + w + 1, a + 1))
        self.add([p for row in rows for p in row], faces, material, smooth, reverse)

    def face(self, pts, material, normal=None, smooth=False):
        pts = [V(p) for p in pts]
        if normal is not None:
            n = sum((a.cross(b) for a, b in zip(pts, pts[1:] + pts[:1])), V((0, 0, 0)))
            if n.dot(V(normal)) < 0:
                pts = list(reversed(pts))
        self.add([tuple(p) for p in pts], [tuple(range(len(pts)))], material, smooth)

    def box(self, at, size, material, bevel=.002):
        at = V(at)
        w, h, d = (s*.5 for s in size)
        b = min(bevel, w*.4, h*.4, d*.4)
        rows = []
        for z, cut in [(-d, b), (-d+b, 0), (d-b, 0), (d, b)]:
            x, y = w-cut, h-cut
            corner = min(w, h)*.13
            ring = [(-x+corner, -y), (x-corner, -y), (x, -y+corner), (x, y-corner),
                    (x-corner, y), (-x+corner, y), (-x, y-corner), (-x, -y+corner)]
            rows.append([at+V((a, v, z)) for a, v in ring])
        self.face(rows[0], material, -Z)
        self.grid([r+[r[0]] for r in rows], material, False, True)
        self.face(rows[-1], material, Z)

    def tube(self, path, radius, material, sides=7, closed=False):
        points = [V(p) for p in path]
        if len(points) < 2:
            return
        tangents = []
        for i, p in enumerate(points):
            prev = points[i-1] if i or closed else p
            nxt = points[(i+1) % len(points)] if i < len(points)-1 or closed else p
            d = (nxt - prev)
            tangents.append(d.normalized() if d.length > 1e-9 else V((0, 0, 1)))
        rings = []
        for p, t in zip(points, tangents):
            trial = X if abs(t.x) < .86 else Z
            n = (trial - t * trial.dot(t)).normalized()
            vv = t.cross(n).normalized()
            rings.append([p + radius * (cos(j*TAU/sides)*n + sin(j*TAU/sides)*vv) for j in range(sides)])
        # Close ring loop by duplicating first point.
        rings = [[*ring, ring[0]] for ring in rings]
        if closed:
            rings.append(rings[0])
        self.grid([[tuple(p) for p in ring] for ring in rings], material, True)

    def write(self, name, parent):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        slots = list(dict.fromkeys(k for k, _ in self.styles))
        for k in slots:
            mesh.materials.append(self.materials[k])
        for poly, (k, sm) in zip(mesh.polygons, self.styles):
            poly.material_index = slots.index(k)
            poly.use_smooth = sm
        # Mirror UVs: ensure UV layer for mirror meshes.
        if name.startswith("Mirror"):
            uv_layer = mesh.uv_layers.new(name="UVMap")
            # Planar 0-1 from local XY bounds.
            xs = [c[0] for c in self.vertices]
            ys = [c[1] for c in self.vertices]
            # Note: vertices are in Blender coords; but mirror built in game XY plane -> Blender XZ? 
            # Instead compute from loop positions: use per-face planar from game coords stored? 
            # Simpler: assign based on loop index order (assumes quad/octagon fan from center? No).
            # We built mirror faces with explicit UV intent via grid? For live mirrors we use face() with octagon.
            # Here just map each loop by its vertex position normalized.
            # Since Blender converted (x,y,z)->(x,-z,y), game XY plane -> Blender XZ plane? 
            # Game (x,y,0) -> Blender (x,0,y). So use Blender x,z as U,V.
            min_x, max_x = min(xs), max(xs)
            min_z, max_z = min(c[2] for c in self.vertices), max(c[2] for c in self.vertices)
            sx = max(1e-6, max_x - min_x)
            sz = max(1e-6, max_z - min_z)
            for poly in mesh.polygons:
                for li in poly.loop_indices:
                    vi = mesh.loops[li].vertex_index
                    co = self.vertices[vi]
                    uv_layer.data[li].uv = ((co[0]-min_x)/sx, (co[2]-min_z)/sz)
        mesh.validate()
        mesh.update()
        o = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(o)
        o.parent = parent
        return o


def basis_for(normal):
    n = V(normal).normalized()
    u = Y.cross(n)
    if u.length < 1e-6:
        u = X.cross(n)
    u = u.normalized()
    v = n.cross(u).normalized()
    return Matrix((u, v, n)).transposed()


def live_mirror(root, mats, label, at, direction, w, h):
    at = V(at)
    normal = (V(direction).normalized() - at.normalized()).normalized()
    basis = basis_for(normal)
    mount = bpy.data.objects.new(label + " Mount", None)
    bpy.context.collection.objects.link(mount)
    mount.parent = root
    mount.location = CONVERT @ at
    mount.rotation_euler = (CONVERT @ basis @ CONVERT.transposed()).to_euler()
    # Frame.
    frame = CBatch(mats)
    # Octagon frame in mount local coords (facing +Z).
    def octagon(hw, hh, c):
        return [(-hw+c, -hh), (hw-c, -hh), (hw, -hh+c), (hw, hh-c),
                (hw-c, hh), (-hw+c, hh), (-hw, hh-c), (-hw, -hh+c)]
    outer = octagon(w/2+.022, h/2+.018, .028)
    # Frame as flat ring: outer minus inner? Simplify: 4 boxes around.
    # Back plate.
    frame.face([(x, y, -.035) for x, y in outer], "black")
    # Sides (extrude .030).
    for (x1, y1), (x2, y2) in zip(outer, outer[1:] + outer[:1]):
        frame.face([(x1, y1, -.035), (x2, y2, -.035), (x2, y2, -.005), (x1, y1, -.005)], "dash")
    # Write frame as child of mount (need local coords -> mount local? Our CBatch writes in parent coords with CONVERT.
    # But mount has rotation; children coords are in mount local. Our face coords are mount-local, good.
    # However CBatch.write parents to mount and converts with CONVERT (game->Blender) without mount rotation?
    # Blender handles parent rotation automatically (child local coords). Our CONVERT converts game-local to Blender-local.
    # Since mount's rotation already includes CONVERT, child local should be CONVERT of game-local. Good.
    frame_obj = frame.write(label + " Frame", mount)
    # Glass: separate mesh named exactly label.
    glass = CBatch(mats)
    inner = octagon(w/2, h/2, .014)
    glass.face([(x, y, 0.0) for x, y in inner], "mirror")
    glass.write(label, mount)
    return at


def instrument_text(parent, entries, material):
    # Bake the static dial and PCM labels into one mesh. The two needles and
    # digital speed keep their independently addressable runtime nodes.
    objects = []
    for content, x, y, z, height in entries:
        font = bpy.data.curves.new("Instrument type", "FONT")
        font.body, font.size, font.align_x, font.align_y = content, height, 'CENTER', 'CENTER'
        font.resolution_u = 2
        obj = bpy.data.objects.new("Legend", font)
        bpy.context.collection.objects.link(obj)
        obj.parent = parent
        obj.location = vec((x, y, z))
        obj.rotation_euler.x = pi/2
        obj.data.materials.append(material)
        objects.append(obj)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.join()
    bpy.context.object.name = "Instrument Legends"


def steering_wheel(parent, mats, position, detailed):
    joint = cnode("SteeringWheel", parent, position, rot_x_deg=-18)
    wheel = CBatch(mats)
    segments, sides = (80, 12) if detailed else (40, 8)
    radius = .170
    def grip(a, b):
        # The inner thumb saddles merge into the rim at ten and two o'clock.
        palm = exp(-((abs(cos(a))-.918)/.126)**2)*clamp(sin(a)*3, 0, 1)
        thickness = .0155 + .004*palm
        r = radius - .003*palm + thickness*cos(b) - .005*palm*max(0, -cos(b))
        return V((r*cos(a), r*sin(a), .007*palm + (.019+.002*palm)*sin(b)))
    angles = span(0, TAU, segments)
    shape = [[grip(a, b) for b in span(0, TAU, sides)] for a in angles]
    skin(wheel, shape, lambda r,c: "hide" if abs((r+.5)/segments-.25)<.008 else "wheel_hide")
    if detailed:
        for a, b in [(.10, .82), (2.32, 3.04), (3.44, 4.42), (5.01, 5.97)]:
            wheel.tube([grip(t, 2.61)+Z*.0007 for t in span(a, b, 25)], .00105, "piping", 5)
    def casting(points, material, z, depth, bevel):
        # Closed softly edged casting, front face looks toward the driver.
        curve = smooth_outline(points, 3 if detailed else 2)
        center = sum(curve, V((0,0)))/len(curve)
        loops = []
        for dz, inset in [(-depth, .75*bevel), (-depth+.002, 0), (-.002, 0), (0, bevel)]:
            pts = []
            for p in curve:
                at = p + (center-p).normalized()*inset
                pts.append(V((at.x, at.y, z+dz)))
            loops.append(pts)
        wheel.grid([row+[row[0]] for row in loops], material)
        wheel.face(loops[0], material, -Z)
        wheel.face(loops[-1], material, Z)
    # Two swept aluminium spokes carry the switch pods. The split lower spoke
    # has a real opening, visible through to the driver's footwell.
    for s in (-1,1):
        def mirrored(xys):
            return [(s*x,y) for x,y in xys]
        casting(mirrored([(.046,.017),(.076,.022),(.121,.008),(.155,.017),(.163,.004),
                          (.156,-.016),(.121,-.030),(.069,-.034),(.050,-.022)]),
                "brushed", .003, .017, .002)
        casting(mirrored([(.055,.017),(.080,.019),(.120,.005),(.138,.003),(.133,-.011),
                          (.109,-.019),(.070,-.018)]), "graphite", .009, .009, .002)
        casting(mirrored([(.021,-.035),(.046,-.043),(.056,-.064),(.023,-.142),
                          (.017,-.161),(.004,-.161),(.011,-.125),(.029,-.072)]),
                "brushed", -.002, .013, .002)
        casting(mirrored([(.095,.007),(.095,.045),(.108,.068),(.120,.072),(.124,.065),
                          (.113,.010),(.110,-.008)]), "brushed", -.027, .008, .002)
        for i in range(2):
            wheel.box((s*(.084+i*.017), .001-i*.004, .012), (.010, .005, .003), "brushed")
    # Dished airbag boss and a narrow satin bezel.
    rings = []
    for z, r in [(-.024,.038),(-.018,.053),(.001,.061),(.017,.058),(.024,.055),
                 (.026,.053),(.028,.051),(.032,.042),(.034,.024),(.0345,.001)]:
        rings.append([(.001+r*cos(t), -.002+r*sin(t)*.96, z) for t in span(0, TAU, 48 if detailed else 24)])
    for i in range(len(rings)-1):
        wheel.grid(rings[i:i+2], "brushed" if i==4 else "wheel_hide", reverse=True)
    shield = [(-.013,.012),(0,.016),(.013,.012),(.012,-.001),(.009,-.009),(0,-.016),(-.009,-.009),(-.012,-.001)]
    casting(shield, "emblem", .036, .003, .0007)
    for s in (-1,1):
        for dy in (.002,.007):
            wheel.tube([(s*.004, dy, .0365), (s*.009, dy, .0365)], .00125,
                       "graphite" if s<0 else "release", 5)
    wheel.write("GT Sport Wheel", joint)


def build_cockpit_model():
    mats = palette_cockpit()
    root = cnode("Porsche 911 Cabin")
    dash = CBatch(mats)
    trim = CBatch(mats)
    liner = CBatch(mats)

    # --- Windshield frame + roof + A-pillars ---
    # Eye at origin, forward -Z. Windshield base ~0.75 ahead, header ~0.65 ahead & 0.35 up.
    # Left A-pillar (driver side, x negative).
    left_base = V((-.52, -.20, -.78))
    left_top = V((-.30, .30, -.62))
    right_base = V((.78, -.20, -.82))
    right_top = V((.44, .30, -.66))
    mid_base = V((.13, -.205, -.80))
    mid_top = V((.07, .305, -.64))
    furniture = pivot("Cabin Furniture", root, -EYE)
    cabin_furniture(furniture, mats, True)
    tub = Batch(mats)
    cabin_tub(tub, True)
    tub.write("Carpet and Door Cards", furniture)
    # The fascia overlaps the forward bulkhead when viewed down from the eye.
    dash.face([(-.52,-.65,-.77),(1.19,-.65,-.77),(1.19,-.337,-.66),(-.52,-.337,-.66)], "dash", Z)
    # Headliner.
    liner.face([(-.95, .33, .55), (.95, .33, .55), (.88, .345, -.60),
                tuple(right_top), tuple(mid_top), tuple(left_top), (-.88, .335, -.58)], "liner")
    # Header trim across windshield top.
    trim.tube([tuple(left_top), tuple(mid_top), tuple(right_top)], .020, "pillar", 8)
    # A-pillars.
    for base, top in [(left_base, left_top), (right_base, right_top)]:
        # Tapered pillar: quad strip.
        w0, w1 = .045, .035
        # Build as two faces (front + inner) + tube seal.
        trim.face([(base.x-w0, base.y, base.z), (base.x+w0, base.y, base.z),
                   (top.x+w1, top.y, top.z), (top.x-w1, top.y, top.z)], "pillar")
        trim.tube([tuple(base + V((0, 0, .015))), tuple(top + V((0, 0, .015)))], .009, "black", 6)
    # Center divider? No (single windshield).
    # Windshield glass film (nearly transparent, keeps reflections subtle).
    film = CBatch(mats)
    film.face([tuple(left_base), tuple(mid_base), tuple(mid_top), tuple(left_top)], "glass_film")
    film.face([tuple(mid_base), tuple(right_base), tuple(right_top), tuple(mid_top)], "glass_film")
    film.write("Windshield Film", root)
    # Sun visors.
    liner.box((-.18, .305, -.52), (.30, .022, .10), "liner")
    liner.box((.38, .305, -.55), (.32, .022, .10), "liner")
    # Rear-view mirror stem (center mirror mount arm).
    trim.tube([(.30, .30, -.60), (.30, .22, -.68)], .011, "black", 6)

    # --- Hood glimpse (painted) ---
    hood = CBatch(mats)
    hood.grid([[top_at(z, u) - EYE for u in span(-1, 1, 32)]
               for z in span(FRONT, -.94, 32)], "hood")
    hood.write("Visible Hood", root)

    # --- Dashboard (992: wide, low, with PCM screen) ---
    # Dash spans x -0.55..1.25 (rel), y -0.18..-0.38, z -0.62..-0.85.
    # Top pad.
    for x0, x1 in [(-.55, -.15), (-.15, .25), (.25, .65), (.65, 1.25)]:
        dash.face([(x0, -.205, -.80), (x1, -.205, -.80), (x1, -.235, -.68), (x0, -.235, -.68)], "dash_top", Y)
        dash.face([(x0, -.235, -.68), (x1, -.235, -.68), (x1, -.360, -.64), (x0, -.360, -.64)], "dash", Z)
    # Defroster vents.
    for x in [-.40, -.25, -.10, .05, .55, .75, .95, 1.10]:
        dash.box((x, -.212, -.76), (.11, .012, .030), "black")
    # Scalloped leather brow above five graduated black gauges.
    labels = []
    gauges = [(-.157, .032), (-.087, .038), (-.010, .049), (.068, .038), (.136, .030)]
    cy, dial_z = -.214, -.604
    def circle(x, y, z, rx, ry):
        return [(x+rx*cos(a), y+ry*sin(a), z) for a in span(0, TAU, 40)[:-1]]
    brow = []
    for x in span(-.209, .193, 30):
        t = (x+.008)/.201
        y = cy + .073 - .044*abs(t)**2.6
        brow.append([(x, -.302, -.663), (x, y-.013, -.701), (x, y, -.660),
                     (x, y+.002, -.614), (x, y-.005, -.591), (x, y-.013, -.596)])
    dash.grid(brow, "dash_top", True)
    dash.face([(-.21, -.294, -.620), (.193, -.294, -.620)] +
              [(r[4][0], r[4][1]-.006, -.620) for r in reversed(brow)], "face", Z)
    for index, (x, r) in enumerate(gauges):
        dash.face(circle(x, cy, dial_z, r, r), "chrome", Z)
        dash.face(circle(x, cy, dial_z+.0008, r-.0017, r-.0017), "face", Z)
        for tick in range(33):
            a = math.radians(217.5 - tick*7.5)
            e, tangent = V((cos(a), sin(a), 0)), V((-sin(a), cos(a), 0))
            long = tick % 4 == 0
            center = V((x, cy, dial_z+.0016))
            top = center + e*(r-.0034)
            foot = top-e*(.0055 if long else .0026)
            v = tangent*(.00095 if long else .00052)
            dash.face([top-v, top+v, foot+v, foot-v], "needle" if index == 2 and tick >= 28 else "dials", Z)
            if long and index in (1, 2, 3):
                p = center+e*(r-.012)
                labels.append((str(tick//4 if index != 3 else tick//4*30), p.x, p.y, dial_z+.002, .0076))
        if index not in (2, 3):
            a = math.radians(112-index*15)
            dash.tube([(x, cy, dial_z+.003), (x+cos(a)*r*.66, cy+sin(a)*r*.66, dial_z+.003)],
                      .0012, "needle", 5)
    # Sport Chrono stopwatch, domed housing with a face toward the occupants.
    ellipse_mesh(dash, "dash", (.273, -.186, -.744), (.044, .044, .050), 24, 12)
    dash.face(circle(.273, -.184, -.706, .033, .032), "chrome", Z)
    dash.face(circle(.273, -.184, -.705, .030, .029), "face", Z)
    for a in span(0, TAU, 12)[:-1]:
        dash.tube([(.273+r*cos(a), -.184+r*sin(a), -.703) for r in [.023, .027]], .0011, "dials", 4)
    dash.tube([(.263, -.190, -.701), (.273, -.184, -.701), (.278, -.164, -.701)], .0012, "needle", 5)
    # The 992 uses narrow horizontal vents below the display band.
    for x, w in [(-.418, .164), (.39, .215), (.83, .235)]:
        dash.box((x, -.333, -.626), (w, .037, .016), "black")
        for dy in (-.008, .002, .011):
            dash.box((x, -.333+dy, -.615), (w-.012, .0026, .005), "console")
        dash.box((x+.008, -.331, -.613), (.023, .005, .007), "chrome")
    # Porsche left-side twist key (tradition).
    dash.box((-.225, -.300, -.615), (.030, .030, .025), "black")
    dash.face([(-.238, -.300, -.602), (-.212, -.300, -.602), (-.212, -.288, -.602), (-.238, -.288, -.602)], "dials")
    # Dash stitching seams.
    for y_st, z_st in [(-.240, -.678), (-.355, -.642)]:
        trim.tube([(-.52, y_st, z_st), (1.22, y_st, z_st)], .0018, "stitch", 5)
    # Glovebox + airbag seams (passenger).
    trim.tube([(.78, -.350, -.625), (1.12, -.350, -.625), (1.12, -.280, -.630), (.78, -.280, -.630), (.78, -.350, -.625)], .0022, "black", 5)
    # Windshield ceramic frit border.
    trim.tube([tuple(left_base), tuple(left_top), tuple(mid_top), tuple(right_top), tuple(right_base)], .008, "black", 6)
    # PCM center screen (10.9").
    dash.box((.42, -.270, -.655), (.220, .130, .018), "black")
    dash.face([(.315, -.316, -.644), (.525, -.316, -.644), (.525, -.218, -.644), (.315, -.218, -.644)], "map", Z)
    def mapline(points, mat, radius):
        trim.tube([(x, y, -.640) for x, y in points], radius, mat, 5)
    for k in range(5):
        x = .348+k*.027
        mapline([(x, -.310), (x+.014, -.287), (x+.006, -.267), (x+.021, -.240)], "street", .0009)
    for k in range(4):
        y = -.303+k*.014
        mapline([(.341, y), (.395, y+.003), (.450, y-.005), (.518, y+.008)], "street", .0008)
    mapline([(.412, -.302), (.421, -.288), (.415, -.278), (.458, -.280), (.470, -.262),
             (.492, -.258), (.505, -.243)], "route", .0021)
    dash.face([(.412, -.297, -.636), (.406, -.305, -.636), (.419, -.303, -.636)], "dials", Z)
    for j in range(4):
        y = -.242 - .020*j
        trim.box((.327, y, -.639), (.009, .007, .002), "route" if j==1 else "street")
    labels.extend([("NAVIGATION", .376, -.228, -.638, .009), ("911", .505, -.228, -.638, .008)])
    instrument_text(root, labels, mats["dials"])
    # Footwell: pedals + rest (visible at bottom edge).
    dash.face([(-.18, -.520, -.55), (.10, -.520, -.55), (.10, -.380, -.62), (-.18, -.380, -.62)], "black", Y)
    # Brake + throttle.
    dash.box((-.055, -.470, -.560), (.055, .090, .012), "black")
    dash.box((.025, -.475, -.555), (.045, .110, .012), "black")
    for k in range(4):
        dash.box((-.055, -.500 + k*.022, -.553), (.045, .004, .003), "chrome")
        dash.box((.025, -.510 + k*.025, -.548), (.035, .004, .003), "chrome")
    # Dead pedal.
    dash.box((-.135, -.480, -.550), (.050, .100, .010), "speaker")
    # Passenger grab + glovebox seam.
    trim.tube([(.70, -.340, -.62), (1.10, -.340, -.62)], .004, "black", 5)
    # Connect the eye-framed A-pillars to the same inner sill as the two seats.
    # Keeping these as continuous door cards avoids a floating ledge at 4:3.
    for s, base in [(-1, left_base), (1, right_base)]:
        rows = []
        for z in [-.97, -.82, -.70, -.40, -.15, .12, .34, .56]:
            world_z = z+EYE.z
            sill = top_at(world_z, s*SILL_FRACTION)-EYE
            crown_y = base.y-.028-.025*clamp((z+.82)/.6, 0, 1)
            x = sill.x+s*.030
            rows.append([sill - Y*.040, V((sill.x-s*.013, crown_y-.032, z)),
                         V((sill.x, crown_y-.008, z)), V((x, crown_y, z)),
                         V((x+s*.043, crown_y-.012, z)), V((x+s*.050, sill.y-.025, z))])
        trim.grid(rows, "dash_top", reverse=s < 0)
        trim.tube([r[1]-X*s*.001 for r in rows], .002, "stitch", 5)
        edge = rows[1][3]
        dash.face([base+V((0,-.035,0)), base, edge+V((0,0,.055)), edge-V((0,.035,0))],
                  "pillar", Y)
        trim.tube([rows[2][1]-X*s*.019-Y*.045, rows[3][1]-X*s*.029-Y*.060],
                  .010, "console", 7)
    # Dome light + sunglasses holder on headliner.
    liner.box((.10, .318, -.10), (.160, .014, .060), "black")
    liner.face([(.040, .310, -.10), (.080, .310, -.10), (.080, .310, -.06), (.040, .310, -.06)], "dials")
    liner.face([(.120, .310, -.10), (.160, .310, -.10), (.160, .310, -.06), (.120, .310, -.06)], "dials")
    # Visor mirrors (flipped up, hint of reflective strip).
    liner.face([(-.280, .292, -.52), (-.080, .292, -.52), (-.080, .292, -.48), (-.280, .292, -.48)], "chrome")
    # Grab handles above doors.
    for x in [-.45, .65]:
        trim.tube([(x, .310, .05), (x, .310, -.25)], .009, "dash", 6)

    steering_wheel(root, mats, WHEEL_AT-EYE, True)
    # Column + stalks.
    dash.tube([(-.015, -.315, -.485), (-.010, -.270, -.620)], .042, "black", 12)
    dash.tube([(-.060, -.290, -.540), (-.095, -.285, -.520)], .007, "black", 7)  # turn
    dash.box((-.100, -.285, -.518), (.020, .014, .030), "black")
    dash.tube([(.030, -.290, -.540), (.065, -.285, -.520)], .007, "black", 7)  # wiper
    dash.box((.070, -.285, -.518), (.020, .014, .030), "black")
    # Column adjustment lever.
    dash.box((-.015, -.350, -.560), (.015, .040, .015), "black")

    # --- Speed display + needles ---
    cnode("SpeedDisplay", root, (-.010, -.217, -.598))
    # Needles: pivot at dial centers, needle pointing down-left (210°) at zero.
    for name, x in [("TachNeedle", -.010), ("SpeedNeedle", .068)]:
        piv = cnode(name, root, (x, cy, dial_z+.0035))
        nd = CBatch(mats)
        a = V((-.866, -.500, 0))
        b = V((.500, -.866, 0))
        tip = a * (.041 if name == "TachNeedle" else .031)
        nd.face([tuple(tip - b*.0016), tuple(tip + b*.0016),
                 tuple(-a*.008 + b*.0032), tuple(-a*.008 - b*.0032)], "needle")
        # Hub cap.
        hub = []
        for j in range(12):
            ang = TAU*j/12
            hub.append((cos(ang)*.006, sin(ang)*.006, .002))
        nd.face(hub, "black")
        nd.write(name + " Graphic", piv)

    dash.write("Dash Assembly", root)
    trim.write("Trim Assembly", root)
    liner.write("Roof Liner", root)

    # --- Mirrors (inward-seated to fit 98° HFOV) ---
    live_mirror(root, mats, "MirrorCenter", (.30, .135, -.735), (.01, -.10, 1), .235, .068)
    live_mirror(root, mats, "MirrorLeft", (-.635, -.045, -.700), (-.40, -.095, 1), .175, .092)
    live_mirror(root, mats, "MirrorRight", (1.395, -.068, -1.37), (.45, -.100, 1), .213, .124)
    # Mirror arms.
    arm = CBatch(mats)
    arm.tube([(.30, .30, -.60), (.30, .175, -.72)], .010, "black", 6)
    arm.tube([(-.52, -.20, -.72), (-.60, -.080, -.705)], .013, "black", 6)
    arm.tube([(1.235, -.242, -1.29), (1.326, -.127, -1.314), (1.375, -.104, -1.36)], .019, "black", 7)
    arm.write("Mirror Arms", root)

    return root


def assemble(detailed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = palette_exterior()
    root = pivot("Porsche_911")
    shell = Batch(materials)
    shell_pivot = pivot("Shell", root)
    build_body(shell, detailed)
    lights_and_hood(shell, detailed)
    rear_details(shell, detailed)
    build_cabin(shell, detailed)
    side_details(shell, detailed)
    cabin_tub(shell, detailed)
    exterior_dashboard(shell)
    shell.write("911 Body", shell_pivot)
    cabin_furniture(shell_pivot, materials, detailed)
    steering_wheel(shell_pivot, materials, WHEEL_AT, detailed)
    for suffix, s in [("L", -1), ("R", 1)]:
        p = on_lid(s*.656, -2.025, .035)
        pivot("Headlamp_" + suffix, shell_pivot, p)
    for end, axle, track in [("F", -AXLE, TRACK_F), ("R", AXLE, TRACK_R)]:
        for side, flank in [(-1, "L"), (1, "R")]:
            suffix = end + flank
            steer = pivot("Steer_" + suffix, root, (track * side, TIRE_RADIUS, axle))
            build_wheel(materials, steer, suffix, side, detailed, rear=(end == "R"))
    bpy.context.view_layer.update()
    for item in bpy.context.scene.objects:
        if item.type == "MESH":
            item.data.calc_loop_triangles()
    return sum(len(item.data.loop_triangles) for item in bpy.context.scene.objects if item.type == "MESH")


def export_exterior(filename, detailed, blendname):
    triangles = assemble(detailed)
    bpy.ops.export_scene.gltf(filepath=str(OUT / filename), export_format="GLB", export_animations=False,
                              export_cameras=False, export_lights=False)
    print(f"{filename}: {triangles:,} triangles", flush=True)
    # Open the editable file on the whole car at a useful scale.
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            view = area.spaces.active
            view.overlay.show_overlays = False
            view.shading.color_type = 'MATERIAL'
            view.region_3d.view_location = vec((0, .65, 0))
            view.region_3d.view_rotation = vec((4.4, -1.5, 5.1)).to_track_quat('-Z', 'Y')
            view.region_3d.view_distance = 6.1
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SRC / blendname), compress=True)


def export_cockpit():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_cockpit_model()
    bpy.context.view_layer.update()
    for item in bpy.context.scene.objects:
        if item.type == "MESH":
            item.data.calc_loop_triangles()
    tris = sum(len(item.data.loop_triangles) for item in bpy.context.scene.objects if item.type == "MESH")
    bpy.ops.export_scene.gltf(filepath=str(OUT / "cockpit.glb"), export_format="GLB", export_animations=False,
                              export_cameras=False, export_lights=False)
    print(f"cockpit.glb: {tris:,} triangles", flush=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SRC / "Porsche 911 Cockpit.blend"), compress=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["body", "race", "cockpit"]
    if "body" in args:
        export_exterior("body.glb", True, "Porsche 911.blend")
    if "race" in args:
        export_exterior("body_race.glb", False, "Porsche 911 Race.blend")
    if "cockpit" in args:
        export_cockpit()
