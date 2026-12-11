"""Build the Porsche 911 Carrera (992) rig with Blender 4.5: blender -b --python build_911.py
All design points are metres in the game's frame: +X right, +Y up, -Z forward.
Cockpit is built in driver-eye frame (eye at origin, -Z forward).
"""
from math import cos, exp, pi, sin, sqrt
from pathlib import Path
import math
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon


OUT = Path(__file__).resolve().parents[1]
SRC = Path(__file__).resolve().parent
AXLE = 1.225  # half wheelbase 2.45m
TIRE_RADIUS = 0.34
TRACK_F = 0.79
TRACK_R = 0.805
FRONT = -2.26
REAR = 2.26
ARCH_R = 0.398
EYE = Vector((-0.36, 1.17, 0.18))  # LHD driver eye in car frame

# Length, shoulder half width, shoulder height, center crown (metres).
# Front has crown < shoulder to form 911 fender humps with dipped hood.
BODY = [
    (FRONT, .600, .620, .600), (-2.20, .700, .650, .630),
    (-2.10, .780, .690, .660), (-1.95, .840, .740, .700),
    (-1.75, .880, .780, .720), (-1.50, .900, .800, .750),
    (-1.20, .905, .820, .800), (-0.90, .900, .840, .860),
    (-0.50, .895, .860, .880), (0.00, .900, .880, .900),
    (0.40, .915, .900, .920), (0.80, .930, .920, .940),
    (1.20, .935, .930, .950), (1.60, .930, .920, .940),
    (1.90, .910, .900, .920), (2.10, .870, .880, .900),
    (REAR, .800, .850, .870),
]
# Length, roof center height, roof half width, cabin base half width.
CABIN = [
    (-1.05, .860, .700, .780), (-0.90, .960, .680, .775),
    (-0.70, 1.100, .640, .770), (-0.50, 1.220, .600, .765),
    (-0.30, 1.290, .585, .760), (0.00, 1.310, .580, .760),
    (0.30, 1.290, .585, .765), (0.60, 1.220, .600, .775),
    (0.85, 1.100, .640, .785), (1.05, .970, .690, .800),
    (1.20, .920, .720, .810),
]
SIDE = [
    (0.00, .933), (.08, .960), (.18, .962), (.34, .954),
    (.54, .974), (.69, .991), (.83, 1.002), (.92, 1.002), (1.0, .994),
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
        "paint": ("Porsche 911 Carrera Paint", (.62, .64, .67), .42, .30),
        "glass": ("Porsche Deep Glass", (.030, .050, .066), .30, .18),
        "windshield": ("Porsche Windshield Glass", (.10, .16, .19), .28, .15),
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
    return {key: make_material(*args) for key, args in definitions.items()}


def palette_cockpit():
    defs = {
        "hood": ("Cockpit Hood Paint", (.62, .64, .67), .42, .30),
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
    mats = {}
    for key, args in defs.items():
        mats[key] = make_material(*args)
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
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.parent = parent
        return obj


def bottom_at(z):
    sill = .178 + .032 * clamp((abs(z) - 1.85) / .41, 0.0, 1.0)
    near = min(abs(z - AXLE), abs(z + AXLE))
    if near < ARCH_R:
        return sill + (TIRE_RADIUS + .058) * sqrt(max(0.0, 1.0 - (near / ARCH_R)**2))
    return sill


def top_at(z, u):
    width, shoulder, crown = interpolate(BODY, z)
    # Front fender humps: extra lift at |u|~0.72 in the nose zone.
    nose = clamp((z + 2.26) / .30, 0.0, 1.0) * clamp((-1.35 - z) / .45, 0.0, 1.0)
    fender = .028 * nose * exp(-((abs(u) - .72) / .17)**2)
    # Hood dip between humps.
    dip = -.018 * nose * exp(-(abs(u) / .38)**2)
    # Rear deck: slight center spine for engine cover.
    deck = clamp((z - .60) / .60, 0.0, 1.0) * clamp((1.95 - z) / .35, 0.0, 1.0)
    spine = .010 * deck * exp(-(abs(u) / .30)**2)
    base = mix(crown, shoulder, abs(u)**2.35)
    return (width * SIDE[-1][1] * u, base + fender + dip + spine, z)


def side_at(z, v, side):
    width, shoulder, _ = interpolate(BODY, z)
    profile = interpolate(SIDE, v)[0]
    arch = clamp((bottom_at(z) - .21) * 2.0, 0.0, 1.0)
    x = width * (profile + arch * .016 * (1.0 - v)**2) * side
    return (x, mix(bottom_at(z), shoulder, v), z)


def cap_at(z, u, v):
    x_bound, y_side, _ = side_at(z, v, 1)
    _, y_top, _ = top_at(z, u)
    y = y_side + (y_top - top_at(z, 1)[1]) * (v**3)
    length_bias = (.028 * abs(u)**2 * (1.0 - v) + .060 * (1.0 - v)**3) * (1.0 - abs(u))
    return (u * x_bound, y, z + (length_bias if z < 0.0 else -length_bias))


def build_body(body, detailed):
    samples = 121 if detailed else 45
    arch_steps = 38 if detailed else 22
    z_values = {mix(FRONT, REAR, k / samples) for k in range(samples + 1)}
    z_values.update(row[0] for row in BODY)
    for axle in (-AXLE, AXLE):
        z_values.update(axle + ARCH_R * cos(pi * k / arch_steps) for k in range(arch_steps + 1))
    z_values = sorted(z_values)
    across = 14 if detailed else 7
    columns = [i / across for i in range(-across, across + 1)]
    bands = [row[0] for row in SIDE] if detailed else [0.0, .18, .54, .83, 1.0]
    body.grid([[top_at(z, u) for u in columns] for z in z_values], "paint")
    for side in (-1, 1):
        body.grid([[side_at(z, v, side) for v in bands] for z in z_values], "paint", reverse=side > 0)
        for axle in (-AXLE, AXLE):
            arc = sorted(axle + ARCH_R * cos(pi * k / arch_steps) for k in range(arch_steps + 1))
            rows = []
            for z in arc:
                x, y, _ = side_at(z, 0.0, side)
                rows.append([(x, y, z), (x - side * .015, y - .006, z),
                             (x - side * .068, y - .018, z), (side * .600, y - .024, z)])
            body.grid([row[:2] for row in rows], "paint", reverse=side > 0)
            body.grid([row[1:] for row in rows], "black", reverse=side > 0)
            body.grid([[(side * .600, bottom_at(z) - .022, z), (side * .600, .175, z)]
                       for z in arc], "black", reverse=side > 0)
    for z in (FRONT, REAR):
        body.grid([[cap_at(z, u, v) for u in columns] for v in [row[0] for row in SIDE]], "paint", reverse=z > 0)
    body.grid([[(-.60, .168, z), (.60, .168, z)] for z in z_values], "black", reverse=True)


def smooth_outline(points, subdivisions=4):
    def curve(a, b, c, d, t):
        return 0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t**2
                      + (-a + 3 * b - 3 * c + d) * t**3)
    points = [Vector(point) for point in points]
    return [curve(points[(i - 1) % len(points)], points[i], points[(i + 1) % len(points)],
                  points[(i + 2) % len(points)], k / subdivisions)
            for i in range(len(points)) for k in range(subdivisions)]


def projected(panel, material, outline, projection, lift=.004, detail=1, rounded=True):
    outline = smooth_outline(outline, 3 if detail > 1 else 2) if rounded else [Vector(p) for p in outline]
    positions = {tuple(p): index for index, p in enumerate(outline)}
    vertices = []
    faces = []
    triangles = tessellate_polygon([outline])
    for triangle in triangles:
        a, b, c = [outline[index] if isinstance(index, int) else outline[positions[tuple(index)]] for index in triangle]
        longest = max((a-b).length, (b-c).length, (c-a).length)
        if (b-a).cross(c-a) < 0:
            b, c = c, b
        steps = clamp(int(longest * (16 if detail > 1 else 8)) + 1, 1, 8)
        rows = []
        for i in range(steps + 1):
            rows.append([])
            for j in range(steps + 1 - i):
                point = a + (b - a) * (i / steps) + (c - a) * (j / steps)
                rows[-1].append(len(vertices))
                vertices.append(projection(*point, lift))
        for i in range(steps):
            for j in range(steps - i):
                faces.append((rows[i][j], rows[i + 1][j], rows[i][j + 1]))
                if j + i < steps - 1:
                    faces.append((rows[i][j + 1], rows[i + 1][j], rows[i + 1][j + 1]))
    if projection.flip:
        faces = [tuple(reversed(face)) for face in faces]
    panel.add(vertices, faces, material)


def face_projection(tree, direction, rear=False):
    def project(x, y, offset):
        end = 3.8 if rear else -3.8
        hit, _, _, _ = tree.ray_cast(vec((x, y, end)), vec((0.0, 0.0, direction)), 7.6)
        if hit is None:
            raise ValueError(f"Fascia feature outside body at ({x:.4f}, {y:.4f}); rear={rear}")
        return x, y, -hit.y - direction * offset
    project.flip = not rear
    return project


def side_projection(tree, side):
    def project(z, y, offset):
        hit, _, _, _ = tree.ray_cast(vec((1.6 * side, y, z)), vec((-side, 0.0, 0.0)), 2.2)
        if hit is None:
            raise ValueError(f"Side feature outside body at ({z:.4f}, {y:.4f})")
        return hit.x + side * offset, y, z
    project.flip = side > 0
    return project


def ring_outline(x, y, rx, ry, n=24):
    return [(x + rx * cos(2 * pi * i / n), y + ry * sin(2 * pi * i / n)) for i in range(n)]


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


def on_side(outline, side):
    return [(side * x, y) for x, y in outline] if side > 0 else [(-x, y) for x, y in reversed(outline)]


def smooth_path(points, steps=8):
    return [(mix(a[0], b[0], j/steps), mix(a[1], b[1], j/steps))
            for a, b in zip(points, points[1:]) for j in range(steps)] + [points[-1]]


def front_details(shell, project, detailed):
    detail = 2 if detailed else 1
    # 992 front: low center intake with active slats, large side intakes.
    center_intake = [(-.36, .42), (-.30, .46), (0, .47), (.30, .46), (.36, .42),
                     (.33, .33), (.28, .28), (0, .27), (-.28, .28), (-.33, .33)]
    projected(shell, "black", center_intake, project, .009, detail)
    stroke(shell, "seam", smooth_outline(center_intake), project, .005, .012, True)
    if detailed:
        for row in range(3):
            y = .31 + row * .045
            stroke(shell, "black", [(-.30, y), (0, y + .006), (.30, y)], project, .004, .018, count=4)
    # Side intakes with vertical DRL fins.
    side_intake = [(.42, .46), (.58, .48), (.72, .44), (.76, .36), (.70, .28), (.55, .27), (.44, .30)]
    for side in (-1, 1):
        projected(shell, "black", on_side(side_intake, side), project, .009, detail)
        stroke(shell, "seam", smooth_outline(on_side(side_intake, side)), project, .005, .012, True)
        # Vertical LED fin inside each intake.
        fin = [(.60 * side, .30), (.62 * side, .44)] if side > 0 else [(-.60, .30), (-.62, .44)]
        stroke(shell, "drl", smooth_path(fin, 4), project, .006, .022, count=5)
        if detailed:
            for k in range(3):
                x = (.50 + k * .06) * side
                stroke(shell, "black", [(x, .30), (x + side * .01, .44)], project, .0025, .016, count=4)
    # Frog-eye headlights: 3D lenses sitting on the fender humps (992).
    # Projected decals stretch on the sloping nose, so build real volumes.
    for side in (-1, 1):
        # Fender peak from the lofted top surface.
        fx, fy, fz = top_at(-1.86, .72 * side)
        # Main lens: teardrop ellipsoid, nose-down toward the bumper.
        ellipse_mesh(shell, "head", (fx, fy + .012, fz - .06),
                     (.088, .052, .118), 24 if detailed else 14, 12 if detailed else 8)
        # Dark bezel under the lens edge.
        ellipse_mesh(shell, "black", (fx, fy + .004, fz - .055),
                     (.096, .040, .126), 20 if detailed else 12, 8)
        # Re-add lens slightly higher to sit above bezel (z-fight safe).
        ellipse_mesh(shell, "head", (fx, fy + .016, fz - .06),
                     (.082, .048, .110), 22 if detailed else 12, 10 if detailed else 7)
        # 4-point DRL: four small lenses across the top of the lamp.
        for i, dz in enumerate([-.105, -.075, -.045, -.015]):
            dx = (i - 1.5) * .012
            ellipse_mesh(shell, "drl", (fx + dx, fy + .052, fz - .06 + dz * .35),
                         (.013, .012, .018), 10 if detailed else 8, 6)
        # Projector barrel inside.
        ellipse_mesh(shell, "black", (fx, fy + .030, fz - .095),
                     (.034, .026, .030), 16 if detailed else 10, 8)
        ellipse_mesh(shell, "head", (fx, fy + .038, fz - .100),
                     (.022, .018, .018), 14 if detailed else 10, 7)
        if detailed:
            # Indicator strip at the outer shoulder.
            ellipse_mesh(shell, "amber", (fx + side * .075, fy - .005, fz - .02),
                         (.018, .014, .045), 12, 6)
    # Front trunk shut line handled separately; Porsche badge on nose.
    badge(shell, project, .585, detailed)
    number_plate(shell, project, .50, detailed, front=True)


def rear_details(shell, project, detailed):
    detail = 2 if detailed else 1
    # Full-width light bar (992 signature).
    bar = [(-.70, .845), (-.55, .855), (0, .860), (.55, .855), (.70, .845),
           (.70, .805), (.55, .815), (0, .820), (-.55, .815), (-.70, .805)]
    projected(shell, "black", bar, project, .008, detail)
    # Light strip inside.
    strip = [(-.66, .840), (0, .848), (.66, .840), (.66, .824), (0, .832), (-.66, .824)]
    projected(shell, "tail", strip, project, .018, detail)
    if detailed:
        # PORSCHE lettering across the bar (simplified strokes).
        face_text(shell, "PORSCHE", 0, .838, .022, project, material="chrome", lift=.026)
    else:
        face_text(shell, "PORSCHE", 0, .838, .022, project, material="chrome", lift=.026)
    # Rear grille above bar (engine cover vents).
    if detailed:
        for k in range(-6, 7):
            x = k * .075
            stroke(shell, "black", [(x - .028, .880), (x + .028, .880)], project, .003, .012, count=4)
    # Lower bumper: black diffuser with twin exhausts.
    diffuser = [(-.72, .340), (-.60, .380), (0, .385), (.60, .380), (.72, .340),
                (.66, .285), (0, .280), (-.66, .285)]
    projected(shell, "black", diffuser, project, .009, detail)
    # Reflectors.
    for side in (-1, 1):
        refl = [(.52 * side, .420), (.68 * side, .420), (.68 * side, .445), (.52 * side, .445)] if side > 0 else [(-.68, .420), (-.52, .420), (-.52, .445), (-.68, .445)]
        projected(shell, "tail", refl, project, .016, 1, False)
        # Exhaust: oval tips, Carrera S dual single pipes left/right.
        muffler = Vector((.42 * side, .330, 2.20))
        circles = []
        for size, depth in [(1.0, -.075), (1.0, .040), (.80, .048), (.78, -.085)]:
            circles.append([muffler + Vector((.062 * size * cos(2*pi*i/22), .042 * size * sin(2*pi*i/22), depth))
                            for i in range(23)])
        shell.grid(circles[:3], "exhaust", reverse=True)
        shell.grid(circles[2:], "black", reverse=True)
        shell.add([muffler + Vector((0, 0, -.080)), *circles[-1]],
                  [(0, i + 1, i + 2) for i in range(22)], "black")
        if detailed:
            # Exhaust surround.
            surround = ring_outline(.42 * side, .330, .085, .062, 22)
            stroke(shell, "seam", surround, project, .004, .014, True, count=5)
    # Rear badge + model script.
    badge(shell, project, .885, detailed, .8)
    if detailed:
        face_text(shell, "911", -.52, .800, .030, project, material="chrome", lift=.028)
        face_text(shell, "CARRERA S", .45, .800, .020, project, material="chrome", lift=.028)
    number_plate(shell, project, .560, detailed, front=False)


def badge(shell, project, y, detailed, scale=1.0):
    # Simplified Porsche crest: gold shield outline + bars.
    for rx, ry in [(.045, .032), (.028, .020)] if detailed else [(.045, .032)]:
        stroke(shell, "chrome", ring_outline(0, y, rx*scale, ry*scale, 26 if detailed else 14),
               project, .0038, .026, True)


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


def number_plate(panel, project, y, detailed, front=True):
    w = .190 if front else .200
    h = .048 if front else .100
    border = [(-w, y-h), (w, y-h), (w, y+h), (-w, y+h)]
    outline = [(-w+.010, y-h+.008), (w-.010, y-h+.008), (w-.010, y+h-.008), (-w+.010, y+h-.008)]
    projected(panel, "black", border, project, .026, 2, False)
    projected(panel, "plate", outline, project, .031, 2, False)
    # Rear reads correctly; front would mirror (camera looks +Z), so keep front blank.
    if not front:
        face_text(panel, "911", 0, y, .040 if detailed else .036, project, "black", .039)


def cabin_point(z, t, side):
    height, roof, base = interpolate(CABIN, z)
    width = interpolate(BODY, z)[0] * SIDE[-1][1]
    lower_y = top_at(z, base / width)[1] - .006
    rise = max(lower_y + .002, height - .032)
    return side * (mix(base, roof, t) + sin(pi * t) * .012), mix(lower_y, rise, t), z


def cabin_top(z, t):
    height, width, _ = interpolate(CABIN, z)
    floor = cabin_point(z, 1.0, 1)[1]
    return width * t, mix(max(height, floor), floor, abs(t)**2.1), z


def hood_shutline(shell):
    # 992 front trunk: rounded rectangle from nose to cowl.
    border = [(-.92, -.62), (-1.70, -.60), (-2.02, -.48), (-2.16, -.25), (-2.18, 0.0),
              (-2.16, .25), (-2.02, .48), (-1.70, .60), (-.92, .62), (-.90, 0.0)]
    points = []
    for z, lateral in smooth_outline(border, 8):
        x, y, _ = top_at(z, lateral)
        points.append(Vector((x, y + .0026, z)))
    tube(shell, "seam", points, .0028, True, 5)
    # Rear engine cover shut line.
    rear = [(1.10, -.55), (1.55, -.58), (1.88, -.45), (1.95, 0.0),
            (1.88, .45), (1.55, .58), (1.10, .55), (1.08, 0.0)]
    pts2 = []
    for z, lateral in smooth_outline(rear, 6):
        x, y, _ = top_at(z, lateral)
        pts2.append(Vector((x, y + .0026, z)))
    tube(shell, "seam", pts2, .0028, True, 5)


def build_cabin(shell, detailed):
    boundaries = [-1.05, -.88, -.30, .35, 1.05, 1.20]
    resolution = 33 if detailed else 16
    z_values = sorted({mix(boundaries[0], boundaries[-1], i / resolution)
                       for i in range(resolution + 1)}.union(boundaries))
    strip = [-1, -.965, -.92, -.75, -.5, -.25, 0, .25, .5, .75, .92, .965, 1]
    for start, finish, glass in zip(boundaries, boundaries[1:], (False, True, False, True, False)):
        z_local = [z for z in z_values if start <= z <= finish]
        if glass:
            shell.grid([[cabin_top(z, t) for t in strip[2:-2]] for z in z_local], "windshield" if start < 0 else "glass")
            for band in (strip[:3], strip[-3:]):
                shell.grid([[cabin_top(z, t) for t in band] for z in z_local], "paint")
        else:
            shell.grid([[cabin_top(z, t) for t in strip] for z in z_local], "paint")
    # 992 side glass: long front window + small rear quarter.
    front_window = [(-.78, .098), (-.62, .55), (-.42, .86), (-.10, .905), (.14, .90), (.20, .101)]
    rear_quarter = [(.26, .103), (.26, .86), (.45, .80), (.62, .58), (.70, .28), (.68, .108)]
    for side in (-1, 1):
        shell.grid([[cabin_point(z, t, side) for t in (0.0, .22, .45, .68, .89, 1.0)]
                    for z in z_values], "paint", reverse=side > 0)

        def side_glass(z, t, offset):
            x, y, z = cabin_point(z, clamp(t, 0, .985), side)
            return x + side * offset, y, z
        side_glass.flip = side > 0
        for window in (front_window, rear_quarter):
            projected(shell, "glass", window, side_glass, .007, 2, False)
            surround = smooth_path(window + [window[0]], 6)
            stroke(shell, "seam", surround, side_glass, .007, .008)
            stroke(shell, "chrome", smooth_path([window[0], window[-1]], 9),
                   side_glass, .0038, .013)
        seal = [(-.82, .073), (-.40, .080), (.10, .080), (.50, .082), (.72, .085)]
        stroke(shell, "chrome", smooth_path(seal, 9), side_glass, .0032, .009)
    if detailed:
        # Windshield wipers parked at base.
        for side in (-1, 1):
            points = []
            for i in range(10):
                t = .10 + side * i * .055 + (.30 if side > 0 else -.10)
                # Clamp t to [-1,1]
                tt = max(-.95, min(.95, t))
                x, y, z = cabin_top(-.84 + i*.004, tt)
                points.append(Vector((x, y+.007, z)))
            tube(shell, "black", points, .007, count=5)
        # Third brake light on engine cover? Rear glass antenna? Skip.


def ellipse_mesh(batch, material, center, extent, longitudinal=16, vertical=9):
    rows = []
    for j in range(vertical + 1):
        y = -cos(pi*j/vertical)
        rim = sin(pi*j/vertical)
        rows.append([(center[0] + extent[0]*rim*cos(2*pi*i/longitudinal),
                      center[1] + extent[1]*y, center[2] + extent[2]*rim*sin(2*pi*i/longitudinal))
                     for i in range(longitudinal+1)])
    batch.grid(rows, material)


def side_details(shell, tree, detailed):
    for side in (-1, 1):
        project = side_projection(tree, side)
        # 992 door shut lines: frameless 2-door, long door.
        for path in [
            [(-.72, .855), (-.68, .70), (-.64, .50), (-.60, .30), (-.55, .245)],
            [(.42, .885), (.40, .75), (.36, .55), (.30, .35), (.24, .248)],
            [(-.55, .245), (-.20, .238), (.10, .240), (.24, .248)],
        ]:
            stroke(shell, "seam", smooth_path(path, 8 if detailed else 4), project, .0026, .003, count=5)
        # Flush pop-out handle (992).
        hx, hy = (.18, .795)
        handle = [(hx-.075, hy), (hx-.060, hy-.020), (hx+.060, hy-.020), (hx+.075, hy),
                  (hx+.060, hy+.008), (hx-.060, hy+.008)]
        projected(shell, "seam", handle, project, .006, 1)
        stroke(shell, "paint", smooth_path([(hx-.058, hy+.001), (hx, hy-.002), (hx+.058, hy+.001)], 5),
               project, .007, .014)
        # Side intake behind door (engine cooling, 992 in rear fender).
        intake = [(.58, .82), (.78, .84), (.88, .80), (.86, .62), (.78, .55), (.60, .56), (.55, .65)]
        try:
            projected(shell, "black", intake, project, .007, 2 if detailed else 1)
        except ValueError:
            pass
        if detailed:
            try:
                stroke(shell, "seam", smooth_path([(.60, .70), (.84, .70)], 4), project, .003, .012, count=4)
            except ValueError:
                    pass
        if side > 0:
            # Fuel door on right front fender (992).
            fuel = [(-1.45, .800), (-1.28, .805), (-1.24, .785), (-1.28, .710), (-1.45, .705), (-1.49, .725)]
            try:
                stroke(shell, "seam", smooth_outline(fuel), project, .0025, .004, True)
            except ValueError:
                pass
        # Side skirt.
        try:
            stroke(shell, "black", smooth_path([(-.55, .238), (-.20, .228), (.10, .230), (.45, .238)]),
                   project, .006, .005, count=5)
        except ValueError:
            pass
        # Exterior mirrors: stem + housing + glass.
        ellipse_mesh(shell, "black", (side*.88, .920, -.62), (.070, .045, .095), 12, 6)
        ellipse_mesh(shell, "paint", (side*.985, .965, -.66), (.115, .060, .095), 18 if detailed else 12, 8)
        ellipse_mesh(shell, "mirror_glass", (side*.988, .963, -.585), (.088, .045, .018), 14 if detailed else 10, 7)


def turned(batch, material, rings, side, segments):
    rows = [[(side * offset, radius * cos(2*pi*i/segments), radius * sin(2*pi*i/segments))
             for i in range(segments + 1)] for offset, radius in rings]
    batch.grid(rows, material, reverse=side < 0)


def build_wheel(materials, steering, suffix, side, detailed, rear=False):
    parent = pivot("Wheel_" + suffix, steering)
    road = Batch(materials)
    segments = 56 if detailed else 28
    half_w = .152 if rear else .122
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
    # 5 twin-spokes (10 spokes): Carrera S design.
    for i in range(5):
        base_angle = 2.0 * pi * i / 5
        for split in (-.045, .045) if detailed else (0,):
            ang = base_angle + split
            # Spoke from hub to rim, slightly twisted.
            coords = [
                (.030, -.016, .100), (.030, .016, .101), (.085, .017, .098),
                (.195, .014, .095), (.238, .009, .098), (.236, -.009, .098),
                (.190, -.012, .095), (.080, -.013, .099),
            ]
            pts = [(side * depth, radius * cos(ang) - width * sin(ang),
                    radius * sin(ang) + width * cos(ang)) for radius, width, depth in coords]
            backs = [(x - side * .016, y, z) for x, y, z in pts]
            faces = [tuple(range(len(pts)))]
            faces.extend((j, j + len(pts), (j + 1) % len(pts) + len(pts), (j + 1) % len(pts))
                         for j in range(len(pts)))
            road.add(pts + backs, faces, "alloy", False, reverse=side < 0)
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

    def box(self, at, size, material, bevel=0.0):
        at = V(at)
        hx, hy, hz = (s / 2 for s in size)
        # Simple box (bevel ignored for cockpit small parts, keep quads).
        pts = [
            at + V((-hx, -hy, -hz)), at + V((hx, -hy, -hz)),
            at + V((hx, hy, -hz)), at + V((-hx, hy, -hz)),
            at + V((-hx, -hy, hz)), at + V((hx, -hy, hz)),
            at + V((hx, hy, hz)), at + V((-hx, hy, hz)),
        ]
        faces = [(0, 1, 2, 3), (4, 6, 5), (4, 7, 6), (1, 5, 6, 2), (0, 3, 7, 4), (3, 2, 6, 7), (0, 4, 5, 1)]
        # Fix second face (was triangle): make quads.
        faces = [(0, 1, 2, 3), (4, 5, 6, 7), (1, 5, 6, 2), (0, 3, 7, 4), (3, 2, 6, 7), (0, 4, 5, 1)]
        self.add([tuple(p) for p in pts], faces, material, False)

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
    # Car hood: x -0.6..0.6 (rel -0.24..0.96), y 0.72..0.60 (rel -0.45..-0.57), z -1.5..-2.2 (rel -1.68..-2.38).
    # Eye-rel rows: (z, y, x_left, x_right)
    rows = [
        (-0.95, -.245, -.45, .75),
        (-1.30, -.290, -.42, .78),
        (-1.70, -.350, -.36, .80),
        (-2.10, -.430, -.28, .72),
        (-2.38, -.500, -.20, .60),
    ]
    for (z0, y0, l0, r0), (z1, y1, l1, r1) in zip(rows, rows[1:]):
        for u0, u1 in [(.0, .25), (.25, .5), (.5, .75), (.75, 1.0)]:
            def pt(row, u):
                z, y, l, r = row
                x = l + (r - l) * u
                # Fender humps: lift at u~0.15 and 0.85.
                hump = .022 * (exp(-((u-.15)/.10)**2) + exp(-((u-.85)/.10)**2))
                return (x, y + hump, z)
            hood.face([pt((z0, y0, l0, r0), u0), pt((z0, y0, l0, r0), u1),
                       pt((z1, y1, l1, r1), u1), pt((z1, y1, l1, r1), u0)], "hood", Y, True)
    # Hood shut lines + washer nozzles hint.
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
    # Instrument shroud behind wheel (curved).
    dash.face([(-.20, -.300, -.60), (-.20, -.210, -.66), (-.16, -.180, -.68),
               (.14, -.180, -.68), (.18, -.210, -.66), (.18, -.300, -.60)], "dash")
    # Cluster: 5 round dials (center tach largest).
    # Dials as flat decals facing driver (+Z).
    dial_x = [-.135, -.065, -.010, .045, .100]
    dial_r = [.032, [.040], [.048], [.040], [.032]]
    # Flatten.
    dial_r = [.032, .040, .048, .040, .032]
    for x, r in zip(dial_x, dial_r):
        # Bezel.
        bez = []
        for j in range(24):
            a = TAU * j / 24
            bez.append((x + cos(a)*r, -.225 + sin(a)*r*.95, -.645))
        dash.face(bez, "black")
        inner = []
        for j in range(24):
            a = TAU * j / 24
            inner.append((x + cos(a)*(r-.006), -.225 + sin(a)*(r-.006)*.95, -.642))
        dash.face(inner, "dials")
        # Tick marks: 13 ticks, major at cardinal.
        for ti in range(13):
            ang = math.radians(135 - ti * 20)  # 135° to -105° (240° sweep)
            rr0 = (r-.008) if ti % 3 == 0 else (r-.010)
            rr1 = (r-.014) if ti % 3 == 0 else (r-.013)
            w = .0016 if ti % 3 == 0 else .0010
            cx = cos(ang); sx = sin(ang)
            # Small quad for tick.
            px0, py0 = x + cx*rr0, -.225 + sx*rr0*.95
            px1, py1 = x + cx*rr1, -.225 + sx*rr1*.95
            # Perpendicular width.
            perp_x, perp_y = -sx*w, cx*w
            dash.face([(px0-perp_x, py0-perp_y, -.641), (px0+perp_x, py0+perp_y, -.641),
                       (px1+perp_x, py1+perp_y, -.641), (px1-perp_x, py1-perp_y, -.641)], "dials")
        # Redline arc on center tach.
        if abs(x - (-.010)) < 1e-6:
            for ti in range(6):
                ang = math.radians(-45 - ti*8)
                rr = r-.009
                dash.box((x + cos(ang)*rr, -.225 + sin(ang)*rr*.95, -.640), (.004, .004, .002), "needle")
    # Sport Chrono dash-top stopwatch (992 signature).
    dash.box((.13, -.185, -.735), (.070, .028, .060), "black")
    dash.face([(.100, -.170, -.710), (.160, -.170, -.710), (.160, -.170, -.760), (.100, -.170, -.760)], "dials")
    trim.tube([(.100, -.170, -.735), (.160, -.170, -.735)], .0015, "needle", 5)
    # Round air vents: outer + center (992 horizontal blade style simplified as round).
    for vx in [-.48, -.02, .28, 1.15]:
        vy, vz = (-.285, -.630) if vx < .5 else (-.290, -.635)
        # Bezel ring.
        ring = []
        for j in range(18):
            a = TAU*j/18
            ring.append((vx + cos(a)*.032, vy + sin(a)*.032, vz))
        dash.face(ring, "black")
        inner_ring = []
        for j in range(18):
            a = TAU*j/18
            inner_ring.append((vx + cos(a)*.026, vy + sin(a)*.026, vz+.004))
        dash.face(inner_ring, "speaker")
        # 3 horizontal blades.
        for k in [-1, 0, 1]:
            dash.box((vx, vy + k*.009, vz+.005), (.048, .003, .004), "chrome")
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
    dash.face([(.315, -.325, -.644), (.525, -.325, -.644), (.525, -.215, -.644), (.315, -.215, -.644)], "screen")
    # Center console: rising from dash to armrest.
    dash.face([(.20, -.360, -.64), (.64, -.360, -.64), (.60, -.520, -.10), (.24, -.520, -.10)], "console", Y)
    # Shifter (small nub, 992).
    dash.box((.40, -.380, -.480), (.060, .035, .090), "black")
    dash.box((.40, -.360, -.480), (.045, .020, .060), "chrome")
    # Mode dial on wheel handled in wheel; console buttons.
    for i, z in enumerate([-.38, -.33, -.28]):
        for j, x in enumerate([.30, .40, .50]):
            dash.box((x, -.360 - i*.005, z), (.032, .012, .022), "button")
            # Button icons (tiny light bars).
            dash.box((x, -.353 - i*.005, z), (.018, .002, .003), "dials")
    # Hazard + defrost row.
    for x in [.30, .36, .44, .50]:
        dash.box((x, -.345, -.60), (.028, .010, .018), "button")
    dash.box((.30, -.339, -.60), (.012, .002, .004), "needle")  # hazard red
    # Cupholder + armrest.
    dash.box((.42, -.500, -.18), (.180, .030, .220), "dash")
    dash.box((.36, -.483, -.18), (.060, .006, .060), "black")  # cup wells
    dash.box((.48, -.483, -.18), (.060, .006, .060), "black")
    trim.tube([(.33, -.484, -.28), (.33, -.484, -.08)], .0015, "stitch", 4)
    trim.tube([(.51, -.484, -.28), (.51, -.484, -.08)], .0015, "stitch", 4)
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
    # Door tops (both sides) to frame mirrors.
    for s, x0 in [(-1, -.55), (1, 1.25)]:
        # Door cap running back from A-pillar.
        trim.face([(x0, -.245, -.75), (x0 + s*.10, -.260, -.30), (x0 + s*.10, -.300, -.30), (x0, -.285, -.75)], "dash")
        trim.tube([(x0, -.243, -.75), (x0 + s*.10, -.258, -.30)], .016, "dash", 7)
        # Speaker grille + tweeter.
        dash.box((x0 + s*.05, -.320, -.45), (.060, .080, .180), "speaker")
        dash.box((x0 + s*.02, -.260, -.68), (.030, .030, .030), "speaker")
        # Inner handle + window switches.
        dash.box((x0 + s*.06, -.295, -.38), (.025, .018, .090), "chrome")
        for k in range(2):
            dash.box((x0 + s*.06, -.285, -.42 + k*.035), (.018, .010, .022), "button")
        # Door stitching.
        trim.tube([(x0 + s*.04, -.300, -.70), (x0 + s*.08, -.310, -.30)], .0015, "stitch", 4)
    # Dome light + sunglasses holder on headliner.
    liner.box((.10, .318, -.10), (.160, .014, .060), "black")
    liner.face([(.040, .310, -.10), (.080, .310, -.10), (.080, .310, -.06), (.040, .310, -.06)], "dials")
    liner.face([(.120, .310, -.10), (.160, .310, -.10), (.160, .310, -.06), (.120, .310, -.06)], "dials")
    # Visor mirrors (flipped up, hint of reflective strip).
    liner.face([(-.280, .292, -.52), (-.080, .292, -.52), (-.080, .292, -.48), (-.280, .292, -.48)], "chrome")
    # Grab handles above doors.
    for x in [-.45, .65]:
        trim.tube([(x, .310, .05), (x, .310, -.25)], .009, "dash", 6)

    # --- Steering wheel (992 GT sport, 3-spoke) ---
    wheel_pivot = cnode("SteeringWheel", root, (-.015, -.315, -.485), rot_x_deg=-18)
    rim = CBatch(mats)
    # Rim: torus in wheel local XY.
    R, T = .175, .017
    steps, cross = 48, 10
    rings = []
    for k in range(steps):
        ang = TAU * k / steps
        radial = V((cos(ang), sin(ang), 0))
        rings.append([tuple(V((R*cos(ang), R*sin(ang), 0)) + T*(cos(TAU*j/cross)*radial + sin(TAU*j/cross)*Z)) for j in range(cross+1)])
    rings.append(rings[0])
    rim.grid(rings, "wheel_leather", True)
    # 12-o'clock marker.
    rim.box((0, R-.002, 0), (.024, .012, .036), "stitch")
    # Spokes: left/right + lower.
    for ang_deg in [195, 345, 270]:
        ang = math.radians(ang_deg)
        # Spoke from hub to rim.
        hub_pt = V((.045*cos(ang), .045*sin(ang), .005))
        rim_pt = V(((R-.015)*cos(ang), (R-.015)*sin(ang), -.005))
        # Width perpendicular.
        perp = V((-sin(ang), cos(ang), 0)) * .028
        rim.face([tuple(hub_pt-perp), tuple(hub_pt+perp), tuple(rim_pt+perp*.7), tuple(rim_pt-perp*.7)], "wheel_spoke")
        # Back.
        rim.face([tuple(hub_pt-perp+Z*.018), tuple(rim_pt-perp*.7+Z*.010),
                  tuple(rim_pt+perp*.7+Z*.010), tuple(hub_pt+perp+Z*.018)], "black")
    # Hub + crest.
    rim.box((0, -.005, .012), (.110, .085, .045), "wheel_leather")
    rim.face([(-.022, -.020, .036), (.022, -.020, .036), (.022, .010, .036), (-.022, .010, .036)], "chrome")
    # Spoke buttons: left (phone/voice), right (mode + chrono).
    for sx, sy in [(-.062, -.032), (-.062, -.008), (.062, -.008)]:
        rim.box((sx, sy, .022), (.020, .016, .010), "button")
    # Mode dial (right spoke, knurled).
    rim.box((.075, -.035, .020), (.028, .028, .018), "button")
    rim.box((.075, -.035, .030), (.020, .020, .006), "chrome")
    # Thumb rests (thicker grips at 10-2).
    for s in (-1, 1):
        ang = math.radians(55 if s > 0 else 125)
        rim.box(( (R-.008)*cos(ang), (R-.008)*sin(ang), .002), (.030, .045, .040), "wheel_leather")
    # Paddles behind + screws.
    for s in (-1, 1):
        rim.box((s*.085, .020, -.025), (.018, .055, .008), "chrome")
        rim.box((s*.085, .038, -.020), (.008, .008, .010), "black")
    # Horn ring stitching.
    rim.write("Wheel Rim", wheel_pivot)
    # Column + stalks.
    dash.tube([(-.015, -.315, -.485), (-.010, -.270, -.620)], .042, "black", 12)
    dash.tube([(-.060, -.290, -.540), (-.095, -.285, -.520)], .007, "black", 7)  # turn
    dash.box((-.100, -.285, -.518), (.020, .014, .030), "black")
    dash.tube([(.030, -.290, -.540), (.065, -.285, -.520)], .007, "black", 7)  # wiper
    dash.box((.070, -.285, -.518), (.020, .014, .030), "black")
    # Column adjustment lever.
    dash.box((-.015, -.350, -.560), (.015, .040, .015), "black")

    # --- Speed display + needles ---
    cnode("SpeedDisplay", root, (-.010, -.170, -.640))
    # Needles: pivot at dial centers, needle pointing down-left (210°) at zero.
    for name, x in [("TachNeedle", -.010), ("SpeedNeedle", .045)]:
        piv = cnode(name, root, (x, -.225, -.638))
        nd = CBatch(mats)
        a = V((-.866, -.500, 0))
        b = V((.500, -.866, 0))
        tip = a * .042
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
    live_mirror(root, mats, "MirrorRight", (.845, -.045, -.790), (.43, -.087, 1), .155, .082)
    # Mirror arms.
    arm = CBatch(mats)
    arm.tube([(.30, .30, -.60), (.30, .175, -.72)], .010, "black", 6)
    arm.tube([(-.52, -.20, -.72), (-.60, -.080, -.705)], .013, "black", 6)
    arm.tube([(.78, -.20, -.76), (.815, -.080, -.785)], .013, "black", 6)
    arm.write("Mirror Arms", root)

    return root


def assemble(detailed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = palette_exterior()
    root = pivot("Porsche_911")
    shell = Batch(materials)
    shell_pivot = pivot("Shell", root)
    build_body(shell, detailed)
    tree = BVHTree.FromPolygons(shell.vertices, shell.faces)
    front_details(shell, face_projection(tree, 1), detailed)
    rear_details(shell, face_projection(tree, -1, True), detailed)
    build_cabin(shell, detailed)
    # Rebuild tree after cabin for side projection (sides reference body only, but cabin adds glass; use original tree for sides to avoid glass hits).
    # Side details use body tree (without cabin) to stay on fenders/doors.
    side_details(shell, tree, detailed)
    if detailed:
        hood_shutline(shell)
    shell.write("911 Body", shell_pivot)
    # Headlamp sockets for night beams (at 3D frog-eye lenses).
    for suffix, x in [("L", -.615), ("R", .615)]:
        pivot("Headlamp_" + suffix, shell_pivot, (x, .78, -2.00))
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
    bpy.ops.wm.save_as_mainfile(filepath=str(SRC / "Porsche 911 Cockpit.blend"), compress=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["body", "race", "cockpit"]
    if "body" in args:
        export_exterior("body.glb", True, "Porsche 911.blend")
    if "race" in args:
        export_exterior("body_race.glb", False, "Porsche 911 Race.blend")
    if "cockpit" in args:
        export_cockpit()
