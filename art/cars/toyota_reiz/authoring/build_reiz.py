"""Build the 2013 Reiz rig with Blender 4.5: blender -b --python build_reiz.py"""
from math import cos, exp, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon


OUT = Path(__file__).resolve().parents[1]
AXLE = 1.425
TIRE_RADIUS = 0.334
TRACK_HALF = 0.773
FRONT = -2.340
REAR = 2.435

# Length, shoulder half width, shoulder height, and center crown, in meters.
BODY = [
    (FRONT, .640, .662, .711), (-2.307, .714, .700, .754),
    (-2.246, .800, .741, .790), (-2.147, .852, .776, .825),
    (-1.999, .879, .807, .850), (-1.769, .892, .828, .873),
    (-1.449, .896, .846, .899), (-1.158, .885, .855, .931),
    (-.838, .876, .865, .952), (-.400, .870, .877, .945),
    (.273, .872, .891, .939), (.768, .882, .906, .949),
    (1.119, .893, .916, .961), (1.443, .896, .921, .951),
    (1.770, .892, .913, .940), (2.065, .877, .899, .937),
    (2.260, .839, .888, .926), (2.359, .790, .875, .910),
    (2.414, .710, .850, .876), (REAR, .632, .825, .853),
]
# Length, roof center height, roof half width, and cabin base half width.
CABIN = [
    (-1.015, .932, .720, .781), (-.900, .979, .707, .777),
    (-.720, 1.136, .661, .771), (-.524, 1.273, .617, .767),
    (-.350, 1.380, .589, .764), (-.171, 1.430, .588, .763),
    (.110, 1.451, .589, .762), (.405, 1.440, .590, .760),
    (.659, 1.402, .584, .759), (.844, 1.347, .573, .761),
    (1.050, 1.247, .595, .765), (1.257, 1.118, .624, .770),
    (1.446, 1.011, .674, .771), (1.584, .921, .725, .770),
]
# The crease is shallow, with the lower doors rolling into the side skirt.
SIDE = [
    (0.00, .933), (.08, .960), (.18, .962), (.34, .954),
    (.54, .974), (.69, .991), (.83, 1.002), (.92, 1.002), (1.0, .994),
]


def mix(a, b, t):
    return a + (b - a) * t


def clamp(value, low, high):
    return min(high, max(low, value))


def interpolate(table, point):
    """Monotone cubic sections preserve the silhouette at adjacent creases."""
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


def make_material(name, rgb, metal, roughness, emission=0.0):
    item = bpy.data.materials.new(name)
    item.diffuse_color = (*rgb, 1.0)
    item.use_nodes = True
    shader = item.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1.0)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Coat Weight"].default_value = .20 if metal > .25 else 0.0
    shader.inputs["Coat Roughness"].default_value = .19
    shader.inputs["Emission Color"].default_value = (*rgb, 1.0)
    shader.inputs["Emission Strength"].default_value = emission
    return item


def palette():
    definitions = {
        "paint": ("Reiz Bodycoat", (.31, .32, .34), .34, .32),
        "glass": ("Deep Blue Gray Glazing", (.028, .048, .064), .26, .21),
        "black": ("Grille and ABS", (.011, .015, .022), .10, .67),
        "seam": ("Weatherstrip", (.051, .053, .058), .08, .63),
        "chrome": ("Satin Nickel and Polished Trim", (.53, .58, .67), .78, .22),
        "white_lamp": ("Reiz Headlamp Accent", (.74, .86, 1.0), .18, .28, .19),
        "clear": ("Optic Silver", (.24, .30, .36), .58, .20),
        "red": ("Red Acrylic", (.32, .015, .021), .22, .29),
        "red_lamp": ("Reiz Stop Light", (.76, .034, .042), .26, .29, .08),
        "tire": ("Tire Rubber", (.021, .023, .029), 0.0, .86),
        "alloy": ("Split Spoke Alloy", (.40, .46, .53), .68, .26),
        "rotor": ("Brake Disc", (.16, .18, .21), .64, .42),
        "plate": ("Plate Ivory", (.75, .72, .63), .08, .53),
        "caliper": ("Brake Caliper", (.27, .073, .045), .32, .53),
    }
    return {key: make_material(*args) for key, args in definitions.items()}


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
    sill = .223 + .037 * clamp((abs(z) - 1.9) / .46, 0.0, 1.0)
    near = min(abs(z - AXLE), abs(z + AXLE))
    if near < .393:
        return sill + .479 * sqrt(max(0.0, 1.0 - (near / .393)**2))
    return sill


def top_at(z, u):
    width, shoulder, crown = interpolate(BODY, z)
    hood = clamp((z + 2.28) / .43, 0.0, 1.0) * clamp((-.86 - z) / .33, 0.0, 1.0)
    ridge = .016 * hood * exp(-((abs(u) - .76) / .16)**2)
    return (width * SIDE[-1][1] * u, mix(crown - .021 * hood, shoulder, abs(u)**2.55) + ridge, z)


def side_at(z, v, side):
    width, shoulder, _ = interpolate(BODY, z)
    profile = interpolate(SIDE, v)[0]
    arch = clamp((bottom_at(z) - .25) * 2.0, 0.0, 1.0)
    x = width * (profile + arch * .017 * (1.0 - v)**2) * side
    return (x, mix(bottom_at(z), shoulder, v), z)


def cap_at(z, u, v):
    x_bound, y_side, _ = side_at(z, v, 1)
    _, y_top, _ = top_at(z, u)
    y = y_side + (y_top - top_at(z, 1)[1]) * (v**3)
    # Rounded bumper faces, with the lower lip tapering back under the car.
    length_bias = (.030 * abs(u)**2 * (1.0 - v) + .065 * (1.0 - v)**3) * (1.0 - abs(u))
    return (u * x_bound, y, z + (length_bias if z < 0.0 else -length_bias))


def build_body(body, detailed):
    samples = 111 if detailed else 41
    arch_steps = 36 if detailed else 22
    z_values = {mix(FRONT, REAR, k / samples) for k in range(samples + 1)}
    z_values.update(row[0] for row in BODY)
    for axle in (-AXLE, AXLE):
        z_values.update(axle + .393 * cos(pi * k / arch_steps) for k in range(arch_steps + 1))
    z_values = sorted(z_values)
    across = 12 if detailed else 7
    columns = [i / across for i in range(-across, across + 1)]
    bands = [row[0] for row in SIDE] if detailed else [0.0, .18, .54, .83, 1.0]
    body.grid([[top_at(z, u) for u in columns] for z in z_values], "paint")
    for side in (-1, 1):
        body.grid([[side_at(z, v, side) for v in bands] for z in z_values], "paint", reverse=side > 0)
        for axle in (-AXLE, AXLE):
            arc = sorted(axle + .393 * cos(pi * k / arch_steps) for k in range(arch_steps + 1))
            rows = []
            for z in arc:
                x, y, _ = side_at(z, 0.0, side)
                rows.append([(x, y, z), (x - side * .016, y - .006, z),
                             (x - side * .071, y - .019, z), (side * .615, y - .026, z)])
            body.grid([row[:2] for row in rows], "paint", reverse=side > 0)
            body.grid([row[1:] for row in rows], "black", reverse=side > 0)
            body.grid([[(side * .615, bottom_at(z) - .023, z), (side * .615, .22, z)]
                       for z in arc], "black", reverse=side > 0)
    # Resolve face details against the curved bumper and fender surfaces.
    for z in (FRONT, REAR):
        body.grid([[cap_at(z, u, v) for u in columns] for v in [row[0] for row in SIDE]], "paint", reverse=z > 0)
    body.grid([[(-.62, .212, z), (.62, .212, z)] for z in z_values], "black", reverse=True)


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
        hit, _, _, _ = tree.ray_cast(vec((1.5 * side, y, z)), vec((-side, 0.0, 0.0)), 2.0)
        if hit is None:
            raise ValueError(f"Side feature outside body at ({z:.4f}, {y:.4f})")
        return hit.x + side * offset, y, z
    project.flip = side > 0
    return project


def ring_outline(x, y, rx, ry, n=22):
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
        direction = (later - prior).normalized()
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
    grille = [(-.565, .691), (-.30, .702), (0, .710), (.30, .702), (.565, .691),
              (.399, .635), (.225, .577), (0, .564), (-.225, .577), (-.399, .635)]
    projected(shell, "black", grille, project, .008, detail)
    stroke(shell, "chrome", smooth_outline(grille), project, .009, .021, True)
    upper = [(-.52, .684), (-.29, .682), (0, .686), (.29, .682), (.52, .684)]
    stroke(shell, "chrome", smooth_path(upper, 5), project, .007, .021)
    lower = [(-.59, .267), (-.46, .32), (-.34, .423), (-.27, .456), (0, .466),
             (.27, .456), (.34, .423), (.46, .32), (.59, .267), (0, .266)]
    projected(shell, "black", lower, project, .010, detail)
    stroke(shell, "clear", smooth_path([(-.54, .274), (-.24, .284), (0, .281), (.24, .284), (.54, .274)]),
           project, .010, .017)
    if detailed:
        for row in range(6):
            y = .305 + .023 * row
            for k in range(-13 + row, 14 - row):
                x = k * .036 + .013 * (row % 2)
                stroke(shell, "seam", [(x - .012, y), (x, y + .007), (x + .012, y)],
                       project, .0028, .016, count=4)
        for row in range(3):
            width = [5, 9, 11][row]
            for k in range(-width, width + 1):
                stroke(shell, "clear", [(k * .036 - .007, .600 + row * .025),
                       (k * .036, .605 + row * .025)], project, .0025, .015, count=4)
    head = [( .348, .686), (.498, .708), (.668, .743), (.797, .785),
            (.846, .791), (.849, .762), (.815, .707), (.757, .682),
            (.627, .655), (.464, .622), (.488, .660)]
    led = [(.408, .682), (.534, .710), (.681, .749), (.795, .779), (.834, .781)]
    fog = [(.529, .372), (.714, .462), (.804, .431), (.797, .339), (.729, .280), (.603, .282)]
    for side in (-1, 1):
        projected(shell, "clear", on_side(head, side), project, .008, detail)
        stroke(shell, "seam", smooth_outline(on_side(head, side)), project, .0065, .012, True)
        stroke(shell, "white_lamp", smooth_path(on_side(led, side), 8), project, .007, .023)
        x = .742 * side
        stroke(shell, "chrome", ring_outline(x, .715, .048, .036, 24 if detailed else 14),
               project, .0065, .027, True)
        projected(shell, "black", ring_outline(x, .715, .033, .024, 16 if detailed else 10),
                  project, .017, detail, False)
        projected(shell, "white_lamp", ring_outline(x, .715, .024, .017, 18 if detailed else 10),
                  project, .024, detail, False)
        for i in range(2):
            xa = (.554 + .061 * i) * side
            stroke(shell, "clear", [(xa - side * .018, .660 + i * .009), (xa, .695 + i * .016)],
                   project, .005, .023, count=4)
        projected(shell, "black", on_side(fog, side), project, .009, detail)
        stroke(shell, "clear", smooth_path(on_side([(.630, .29), (.726, .292), (.776, .327)], side)),
               project, .004, .017)
        stroke(shell, "chrome", ring_outline(.734 * side, .345, .034, .033, 20 if detailed else 12),
               project, .0045, .020, True)
        projected(shell, "clear", ring_outline(.734 * side, .345, .027, .027, 18 if detailed else 10),
                  project, .020, detail, False)
    badge(shell, project, .636, detailed)
    number_plate(shell, project, .372, detailed)


def rear_details(shell, project, detailed):
    detail = 2 if detailed else 1
    taillamp = [(.238, .790), (.356, .813), (.568, .827), (.770, .853), (.831, .833),
                (.842, .789), (.816, .747), (.754, .706), (.663, .694), (.616, .738),
                (.382, .740), (.254, .754)]
    red_band = [(.265, .778), (.424, .790), (.623, .803), (.804, .826), (.819, .805),
                (.798, .774), (.718, .755), (.598, .761), (.428, .764), (.275, .767)]
    trunk = [(-.624, .776), (-.493, .584), (-.300, .544), (0, .542), (.300, .544),
             (.493, .584), (.624, .776)]
    diffuser = [(-.709, .285), (-.608, .332), (0, .328), (.608, .332), (.709, .285),
                (.58, .265), (0, .267), (-.58, .265)]
    projected(shell, "black", diffuser, project, .009, detail)
    stroke(shell, "seam", smooth_path(trunk, 8), project, .004, .006)
    chrome = [(-.496, .786), (-.311, .794), (0, .792), (.311, .794), (.496, .786)]
    stroke(shell, "chrome", smooth_path(chrome, 7), project, .013, .014)
    for side in (-1, 1):
        projected(shell, "red", on_side(taillamp, side), project, .011, detail)
        projected(shell, "red_lamp", on_side(red_band, side), project, .020, detail)
        stroke(shell, "clear", smooth_path(on_side([(.312, .754), (.445, .751),
               (.597, .746), (.690, .741), (.756, .748)], side), 6), project, .009, .022)
        reflector = [(.319, .336), (.600, .336), (.627, .355), (.341, .355)]
        projected(shell, "red", on_side(reflector, side), project, .016, detail, False)
        muffler = Vector((.669 * side, .278, 2.362))
        circles = []
        for size, depth in [(1.0, -.07), (1.0, .045), (.79, .052), (.77, -.08)]:
            circles.append([muffler + Vector((.074 * size * cos(2*pi*i/20), .043 * size * sin(2*pi*i/20), depth))
                            for i in range(21)])
        shell.grid(circles[:3], "chrome", reverse=True)
        shell.grid(circles[2:], "black", reverse=True)
        shell.add([muffler + Vector((0, 0, -.076)), *circles[-1]],
                  [(0, i + 1, i + 2) for i in range(20)], "black")
    badge(shell, project, .825, detailed, .72)
    number_plate(shell, project, .669, detailed)
    if detailed:
        face_text(shell, "REIZ", .565, .820, .034, project)


def badge(shell, project, y, detailed, scale=1.0):
    rings = [(.063, .037), (.028, .035), (.056, .015)]
    for rx, ry in rings[:3 if detailed else 1]:
        stroke(shell, "chrome", ring_outline(0, y, rx*scale, ry*scale, 28 if detailed else 14),
               project, .0044, .027, True)


LETTERS = {
    "R": [[(0, 0), (0, 1), (.52, 1), (.66, .85), (.66, .64), (.52, .54), (0, .54)],
          [(.30, .54), (.71, 0)]],
    "E": [[(.66, 1), (0, 1), (0, 0), (.66, 0)], [(0, .55), (.52, .55)]],
    "I": [[(0, 1), (.64, 1)], [(.32, 1), (.32, 0)], [(0, 0), (.64, 0)]],
    "Z": [[(0, 1), (.66, 1), (0, 0), (.66, 0)]],
}


def face_text(panel, content, center, y, height, projection, material="chrome", lift=.033):
    width = .98 * height
    start = center - (len(content) - .33) * width * .5
    for i, char in enumerate(content):
        for line in LETTERS[char]:
            stroke(panel, material, [(start + width * i + height * x, y + height * (v - .5))
                                      for x, v in line], projection, height * .065, lift, count=4)


def number_plate(panel, project, y, detailed):
    border = [(-.183, y-.056), (.183, y-.056), (.183, y+.056), (-.183, y+.056)]
    outline = [(-.173, y-.046), (.173, y-.046), (.173, y+.046), (-.173, y+.046)]
    projected(panel, "black", border, project, .028, 2, False)
    projected(panel, "plate", outline, project, .033, 2, False)
    face_text(panel, "REIZ", 0, y, .052 if detailed else .048, project, "black", .041)


def cabin_point(z, t, side):
    height, roof, base = interpolate(CABIN, z)
    width = interpolate(BODY, z)[0] * SIDE[-1][1]
    lower_y = top_at(z, base / width)[1] - .006
    rise = max(lower_y + .002, height - .035)
    return side * (mix(base, roof, t) + sin(pi * t) * .013), mix(lower_y, rise, t), z


def cabin_top(z, t):
    height, width, _ = interpolate(CABIN, z)
    floor = cabin_point(z, 1.0, 1)[1]
    return width * t, mix(max(height, floor), floor, abs(t)**2.2), z


def hood_shutline(shell):
    border = [(-.894, -.846), (-2.02, -.843), (-2.215, -.713), (-2.286, -.46), (-2.308, 0.0),
              (-2.286, .46), (-2.215, .713), (-2.02, .843), (-.894, .846), (-.886, 0.0)]
    points = []
    for z, lateral in smooth_outline(border, 8):
        x, y, _ = top_at(z, lateral)
        points.append(Vector((x, y + .0028, z)))
    tube(shell, "seam", points, .0030, True, 5)


def build_cabin(shell, detailed):
    boundaries = [-1.015, -.885, -.393, .808, 1.470, 1.584]
    resolution = 31 if detailed else 16
    z_values = sorted({mix(boundaries[0], boundaries[-1], i / resolution)
                       for i in range(resolution + 1)}.union(boundaries))
    strip = [-1, -.965, -.92, -.75, -.5, -.25, 0, .25, .5, .75, .92, .965, 1]
    for start, finish, glass in zip(boundaries, boundaries[1:], (False, True, False, True, False)):
        z_local = [z for z in z_values if start <= z <= finish]
        if glass:
            shell.grid([[cabin_top(z, t) for t in strip[2:-2]] for z in z_local], "glass")
            for band in (strip[:3], strip[-3:]):
                shell.grid([[cabin_top(z, t) for t in band] for z in z_local], "paint")
        else:
            shell.grid([[cabin_top(z, t) for t in strip] for z in z_local], "paint")
    front_window = [(-.828, .098), (-.681, .364), (-.362, .882), (-.242, .919),
                    (-.077, .916), (-.043, .101)]
    back_window = [(.027, .103), (.011, .913), (.389, .927), (.598, .907),
                   (.791, .787), (.954, .559), (1.064, .274), (1.088, .114)]
    for side in (-1, 1):
        shell.grid([[cabin_point(z, t, side) for t in (0.0, .22, .45, .68, .89, 1.0)]
                    for z in z_values], "paint", reverse=side > 0)

        def side_glass(z, t, offset):
            x, y, z = cabin_point(z, clamp(t, 0, .985), side)
            return x + side * offset, y, z
        side_glass.flip = side > 0
        for window in (front_window, back_window):
            # Preserve the near-vertical pillars and softened factory glass contours.
            projected(shell, "glass", window, side_glass, .007, 2, False)
            surround = smooth_path(window + [window[0]], 6)
            stroke(shell, "seam", surround, side_glass, .0075, .008)
            stroke(shell, "chrome", smooth_path([window[0], window[-1]], 9),
                   side_glass, .0040, .014)
        seal = [(-.842, .073), (-.504, .080), (.032, .080), (.558, .080), (1.132, .085)]
        stroke(shell, "chrome", smooth_path(seal, 9), side_glass, .0035, .010)
    if detailed:
        for side in (-1, 1):
            points = []
            for i in range(10):
                t = .16 + side * i * .062
                x, y, z = cabin_top(-.856 + i*.0045, t)
                points.append(Vector((x, y+.008, z)))
            tube(shell, "black", points, .008, count=5)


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
        for path in [
            [(-.855, .855), (-.803, .760), (-.769, .554), (-.757, .320), (-.704, .262)],
            [(-.035, .876), (-.010, .754), (.018, .546), (.060, .342), (.067, .259)],
            [(1.040, .900), (1.029, .820), (.996, .714), (.934, .572), (.865, .377), (.844, .268)],
            [(-.704, .260), (-.37, .247), (.18, .244), (.57, .244), (.844, .266)],
        ]:
            stroke(shell, "seam", smooth_path(path, 8 if detailed else 4), project, .0028, .003, count=5)
        stroke(shell, "clear", smooth_path([(-.990, .248), (-.65, .236), (0, .228), (.57, .230), (.962, .244)]),
               project, .004, .006, count=5)
        for z, y in [(-.205, .806), (.725, .840)]:
            handle = [(z-.091, y), (z-.070, y-.024), (z+.059, y-.024), (z+.087, y),
                      (z+.062, y+.010), (z-.064, y+.012)]
            projected(shell, "seam", handle, project, .007, 1)
            stroke(shell, "chrome", smooth_path([(z-.068, y+.001), (z, y-.003), (z+.071, y+.001)], 5),
                   project, .009, .016)
        if side > 0:
            fuel = [(1.584, .826), (1.782, .830), (1.808, .813), (1.801, .750), (1.614, .747), (1.588, .765)]
            stroke(shell, "seam", smooth_outline(fuel), project, .0027, .005, True)
        ellipse_mesh(shell, "black", (side*.811, .925, -.719), (.083, .051, .112), 12, 6)
        ellipse_mesh(shell, "paint", (side*.924, .978, -.772), (.125, .064, .104), 18 if detailed else 12, 8)
        ellipse_mesh(shell, "clear", (side*.925, .976, -.690), (.093, .048, .021), 14 if detailed else 10, 7)


def turned(batch, material, rings, side, segments):
    rows = [[(side * offset, radius * cos(2*pi*i/segments), radius * sin(2*pi*i/segments))
             for i in range(segments + 1)] for offset, radius in rings]
    batch.grid(rows, material, reverse=side < 0)


def build_wheel(materials, steering, suffix, side, detailed):
    parent = pivot("Wheel_" + suffix, steering)
    road = Batch(materials)
    segments = 48 if detailed else 24
    turned(road, "tire", [
        (-.118, .250), (-.118, .286), (-.109, .318), (-.090, .331),
        (-.062, TIRE_RADIUS), (.063, TIRE_RADIUS), (.092, .330), (.112, .320),
        (.120, .292), (.120, .243),
    ], side, segments)
    turned(road, "alloy", [(0.02, .235), (.104, .235), (.122, .238),
                          (.125, .230), (.108, .214)], side, segments)
    turned(road, "black", [(.025, .001), (.025, .217), (.108, .216)], side, segments)
    turned(road, "rotor", [(.069, .001), (.069, .174), (.076, .174), (.076, .001)], side, segments)
    turned(road, "alloy", [(.117, .001), (.117, .050), (.130, .052), (.137, .041),
                          (.137, .001)], side, segments)
    for i in range(10):
        angle = 2.0 * pi * i / 10
        for split in (-1, 1) if detailed else (0,):
            coords = [
                (.042, -.013, .125), (.042, .012, .126), (.109, .012 + split*.006, .119),
                (.209, .011 + split*.021, .108), (.232, .006 + split*.023, .119),
                (.230, -.008 + split*.021, .119), (.185, -.010 + split*.020, .108),
                (.099, -.009 + split*.006, .120),
            ]
            pts = [(side * depth, radius * cos(angle) - width * sin(angle),
                    radius * sin(angle) + width * cos(angle)) for radius, width, depth in coords]
            backs = [(x - side * .014, y, z) for x, y, z in pts]
            faces = [tuple(range(len(pts)))]
            faces.extend((j, j + len(pts), (j + 1) % len(pts) + len(pts), (j + 1) % len(pts))
                         for j in range(len(pts)))
            road.add(pts + backs, faces, "alloy", False, reverse=side < 0)
    if detailed:
        for row in (-.076, -.025, .025, .076):
            turned(road, "black", [(row - .002, .3330), (row + .002, .3333)], side, segments)
        for bolt in range(5):
            angle = 2.0 * pi * bolt / 5
            ellipse_mesh(road, "chrome", (side*.135, .032*cos(angle), .032*sin(angle)),
                         (.008, .006, .006), 8, 5)
    rotor = Batch(materials)
    ellipse_mesh(rotor, "caliper", (side * .079, .015, .154), (.032, .064, .026), 14 if detailed else 8, 6)
    rotor.write("Caliper_" + suffix, steering)
    road.write("Tire_" + suffix, parent)


def assemble(detailed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = palette()
    root = pivot("Toyota_Reiz")
    shell = Batch(materials)
    shell_pivot = pivot("Shell", root)
    build_body(shell, detailed)
    tree = BVHTree.FromPolygons(shell.vertices, shell.faces)
    front_details(shell, face_projection(tree, 1), detailed)
    rear_details(shell, face_projection(tree, -1, True), detailed)
    build_cabin(shell, detailed)
    side_details(shell, tree, detailed)
    if detailed:
        hood_shutline(shell)
    shell.write("Reiz Body", shell_pivot)
    for axle, end in [(-AXLE, "F"), (AXLE, "R")]:
        for side, flank in [(-1, "L"), (1, "R")]:
            suffix = end + flank
            steer = pivot("Steer_" + suffix, root, (TRACK_HALF * side, TIRE_RADIUS, axle))
            build_wheel(materials, steer, suffix, side, detailed)
    bpy.context.view_layer.update()
    for item in bpy.context.scene.objects:
        if item.type == "MESH":
            item.data.calc_loop_triangles()
    return sum(len(item.data.loop_triangles) for item in bpy.context.scene.objects if item.type == "MESH")


def export(filename, detailed):
    triangles = assemble(detailed)
    bpy.ops.export_scene.gltf(filepath=str(OUT / filename), export_format="GLB", export_animations=False,
                              export_cameras=False, export_lights=False)
    print(f"{filename}: {triangles:,} triangles", flush=True)
    if detailed:
        bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "authoring" / "Toyota Reiz.blend"), compress=True)


if __name__ == "__main__":
    export("body.glb", True)
    export("body_race.glb", False)
