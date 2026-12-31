"""Blender 4.5: blender -b --factory-startup --python mojave.py"""
from math import cos, sin, tau
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector


rng = Random(310276)
up = Vector((0, 0, 1))
points, colors, faces = [], [], []


def radial(angle):
    return Vector((cos(angle), sin(angle), 0))


def vertex(point, pigment, light):
    points.append(point)
    colors.append((*[min(1.0, v * light) for v in pigment], 1))
    return len(points) - 1


def finish(name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    assert not mesh.validate()
    attr = mesh.color_attributes.new(name="Pigment", type="BYTE_COLOR", domain="POINT")
    for datum, color in zip(attr.data, colors):
        datum.color = color
    mesh.color_attributes.active_color = attr
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    print(name, "triangles:", len(mesh.loop_triangles))
    points.clear()
    colors.clear()
    faces.clear()


def stalk(path, pigment, count, ribs=False):
    # Carry the same radial frame through bent branches, keeping ridges aligned.
    previous = None
    across = radial(0.61)
    for j, (p, radius, light) in enumerate(path):
        tangent = (path[min(j + 1, len(path) - 1)][0] - path[max(0, j - 1)][0]).normalized()
        across = (across - tangent * across.dot(tangent)).normalized()
        other = tangent.cross(across)
        ring = []
        for k in range(count):
            angle = k * tau / count
            inset = ribs and k % 2
            r = radius * (0.80 if inset else rng.uniform(0.96, 1.04))
            pos = p + (across * cos(angle) + other * sin(angle)) * r
            shade = pigment
            if ribs:
                cork = max(0, min(1, 1.0 - pos.z * 1.7 + 0.17 * sin(angle * 3)))
                shade = tuple(a * (1 - cork) + b * cork for a, b in zip(pigment, (0.32, 0.19, 0.095)))
            ring.append(vertex(pos, shade, light * (0.62 if inset else rng.uniform(0.89, 1.09))))
        if previous:
            for k in range(count):
                faces.append((previous[k - 1], previous[k], ring[k], ring[k - 1]))
        previous = ring
    if ribs:
        # A rounded new growth cap instead of the flat cut at the last ring.
        cap = vertex(p + tangent * radius * 0.35, (0.34, 0.39, 0.15), 1.10)
        for k in range(count):
            faces.append((ring[k - 1], ring[k], cap))
    else:
        faces.append(tuple(ring))


def blade(base, vec, half_span, lift, pigment):
    # A bent spear catches a narrow strip of gold at the dry tip.
    mid = base + vec * 0.48 + up * lift
    a = vertex(base - half_span * 0.45, pigment, 0.33)
    b = vertex(base + half_span * 0.45, pigment, 0.33)
    c = vertex(mid + half_span, pigment, 0.96)
    d = vertex(mid - half_span, pigment, 0.86)
    tip = vertex(base + vec, pigment, 1.53)
    faces.extend([(a, b, c, d), (d, c, tip)])


def joshua():
    bark = (0.21, 0.125, 0.072)
    fork = Vector((0.11, -0.06, 1.33))
    stalk([(up * -0.15, 0.32, 0.25), (up * 0.27, 0.222, 0.83),
           (fork, 0.183, 0.92), (fork + up * 0.5, 0.13, 0.72)], bark, 9)
    for angle, height, reach, base_height in [
            (0, 3.40, 1.36, 0), (2.7, 3.11, 1.22, 0.38), (4.5, 2.57, 1.19, 0.14),
            (1.6, 4.16, 0.57, 0.29), (0.49, 2.54, 1.90, 0)]:
        root = fork + up * base_height
        out = radial(angle)
        tip = fork + up * (height - fork.z) + out * reach
        bend = root + out * (reach * 0.78) + up * (height - root.z) * 0.38
        stalk([(root, 0.141, 0.58), (bend, 0.108, 0.86),
               (tip - up * 0.34, 0.133, 0.95), (tip, 0.10, 0.43)], bark, 6)
        for i in range(32):
            v = radial(i * 2.4 + angle)
            dry = i < 9
            direction = (v + up * (i / 13 - 0.86)).normalized()
            pigment = (0.30, 0.19, 0.095) if dry else rng.choice([
                (0.16, 0.235, 0.085), (0.22, 0.273, 0.104), (0.31, 0.319, 0.15)])
            blade(tip + v * 0.06, direction * rng.uniform(0.43, 0.67),
                  up.cross(v) * 0.071, -0.033 if dry else 0.072, pigment)
    finish("Joshua")


def saguaro(name, crown, arms, green):
    stalk([(up * -0.10, 0.185, 0.49), (up * 0.52, 0.25, 0.76),
           (crown * 0.64, 0.232, 0.96), (crown - up * 0.16, 0.19, 1.03),
           (crown, 0.103, 1.24)], green, 20, True)
    for angle, height, end, reach in arms:
        out = radial(angle)
        start = crown * (height / crown.z)
        elbow = start + out * reach
        tip = elbow + up * (end - height) + out * (0.09 * cos(angle))
        stalk([(start + out * 0.11, 0.127, 0.57), (start + out * (reach * 0.64), 0.149, 0.78),
               (elbow + up * 0.33, 0.155, 0.93), (tip - up * 0.13, 0.133, 1.03),
               (tip, 0.067, 1.19)], green, 14, True)
        if end < 3.8:
            continue
        for j in range(6):
            axis = radial(j * tau / 6)
            blade(tip + axis * 0.036 - up * 0.05, axis * 0.072 + up * 0.15,
                  up.cross(axis) * 0.041, 0.016, (0.64, 0.25, 0.058))
    finish(name)


def grama():
    for i in range(26):
        out = radial(i * 2.4)
        color = rng.choice([(0.53, 0.348, 0.14), (0.33, 0.256, 0.095), (0.42, 0.29, 0.12)])
        spread = rng.random()
        base = out * (spread * 0.17) - up * 0.08
        vec = out * spread * 0.44 + up * (0.63 - spread * 0.47) * rng.uniform(0.72, 1.22)
        blade(base, vec, up.cross(out) * rng.uniform(0.023, 0.047), 0.125, color)
    finish("Grama")


bpy.ops.wm.read_factory_settings(use_empty=True)
joshua()
saguaro("Saguaro", Vector((0.09, -0.13, 4.18)),
        [(0, 1.39, 3.4, 1.03), (2.79, 1.96, 3.96, 0.93), (4.77, 2.36, 3.12, 0.72)],
        (0.125, 0.225, 0.12))
grama()
saguaro("SaguaroYoung", Vector((-0.09, 0.10, 2.93)),
        [(1.05, 1.14, 2.08, 0.64)], (0.163, 0.264, 0.116))
saguaro("SaguaroFork", Vector((0.18, 0.04, 4.61)),
        [(0.54, 1.06, 4.11, 0.87), (3.56, 1.56, 2.64, 0.74)],
        (0.14, 0.209, 0.132))
target = Path(__file__).resolve().parents[2] / "assets" / "flora" / "mojave.glb"
target.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(target), export_format="GLB", export_yup=True,
                          export_vertex_color="ACTIVE", export_materials="NONE")
