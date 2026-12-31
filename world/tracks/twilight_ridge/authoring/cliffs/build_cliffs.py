"""Run with blender --background --factory-startup --python build_cliffs.py."""

from math import cos, sin, tau
from pathlib import Path
from random import Random

import bmesh
import bpy
from mathutils import Matrix, Vector


OUT = Path(__file__).resolve().parents[2] / 'assets' / 'cliffs' / 'dry_lake.glb'

# Height, width of the bed and the light reaching the erosion recess.
BUTTRESS = [
    (-0.12, 1.15, 0.44), (0.15, 1.03, 0.83), (0.32, 0.87, 0.99),
    (0.38, 0.80, 0.72), (0.40, 0.88, 1.02), (0.48, 0.86, 1.10),
    (0.54, 0.77, 0.90), (0.80, 0.74, 1.02), (0.83, 0.66, 0.78),
    (0.86, 0.77, 1.00), (0.96, 0.73, 1.06), (1.0, 0.54, 1.14),
]
FIN = [
    (-0.12, 1.18, 0.48), (0.20, 0.92, 0.91), (0.44, 0.72, 0.99),
    (0.69, 0.68, 0.89), (0.73, 0.57, 0.70), (0.77, 0.74, 1.01),
    (0.94, 0.69, 1.11), (1.0, 0.44, 1.16),
]
SLAB = [(-0.23, 1.0, 0.48), (0.31, 1.05, 0.97), (0.85, 0.82, 1.00), (1.0, 0.52, 1.09)]


class Outcrop:
    """Bake the joint faces, wider caprocks and fallen slabs into one surface."""

    def __init__(self, seed):
        self.random = Random(seed)
        self.points = []
        self.colors = []
        self.faces = []

    def rock(self, x, y, width, depth, height, yaw, profile):
        rand = self.random.uniform
        fallen = profile is SLAB
        n = 7 if fallen else 15
        rotation = Matrix.Rotation(yaw, 3, 'Z')
        # Angular plan view, with persistent spalls running through several beds.
        outline = []
        phase = rand(-0.12, 0.12)
        for k in range(n):
            angle = tau * k / n + phase + rand(-0.07, 0.07)
            radius = rand(0.87, 1.09) / max(abs(cos(angle)), abs(sin(angle))) ** 0.60
            cut = (not fallen) and k in (3, 9)
            radius *= 0.71 if cut else 1.0
            outline.append((radius * cos(angle), radius * sin(angle), rand(-0.08, 0.08), cut))

        lean, dip = rand(-0.17, 0.14), rand(-0.09, 0.11)
        iron = rand(0.86, 1.09)
        pigment = Vector((0.676, 0.426 * iron, 0.322 * iron)) * rand(0.90, 1.04)
        first = len(self.points)
        self.faces.append(tuple(reversed(range(first, first + n))))
        for ring, (level, scale, ambient) in enumerate(profile):
            start = len(self.points)
            for k, (u, v, split, cut) in enumerate(outline):
                r = scale * rand(0.951, 1.049)
                plane = level + (dip * u + split) * min(1.0, max(0.0, level * 1.5))
                p = rotation @ Vector((width * (u * r + lean * level), depth * v * r, height * plane))
                self.points.append((p.x + x, p.y + y, p.z))
                tint = pigment * (ambient * (0.73 if cut else 1.0) * rand(0.94, 1.06))
                self.colors.append((*tint, 1.0))
                if ring:
                    a, b = start + k, start + (k + 1) % n
                    self.faces.append((a - n, b - n, b, a))
        self.faces.append(tuple(range(start, start + n)))

    def talus(self, count):
        # Blender +Y faces the road (glTF -Z). Smaller debris travels farther.
        for i in range(count):
            x = self.random.uniform(-7.2, 7.2)
            size = self.random.uniform(0.27, 1.42)
            y = 5.0 - 1.4 * size + self.random.uniform(-0.8, 0.6)
            self.rock(x, y, size, size * 0.74, size * self.random.uniform(0.4, 1.5),
                      self.random.uniform(-1.6, 1.6), SLAB)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        assert not mesh.validate()
        layer = mesh.color_attributes.new('Sediment', 'FLOAT_COLOR', 'POINT')
        for attr, value in zip(layer.data, self.colors):
            attr.color = value
        # Leave hard fractures and the underside of ledges sharp; soften minor facets.
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        bm.normal_update()
        for f in bm.faces:
            f.smooth = True
        for edge in bm.edges:
            assert edge.is_manifold
            edge.smooth = edge.calc_face_angle() < 0.86
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))
        print(name, len(mesh.polygons), 'triangles')


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    shelf = Outcrop(6107)
    shelf.rock(-2.7, -0.2, 3.9, 3.2, 7.8, -0.05, BUTTRESS)
    shelf.rock(1.9, -0.9, 2.5, 3.1, 7.2, 0.25, BUTTRESS)
    shelf.rock(4.9, 0.6, 2.2, 2.1, 3.7, -0.31, FIN)
    shelf.rock(-1.9, 2.0, 2.8, 1.2, 2.6, -0.2, SLAB)
    shelf.talus(14)
    shelf.finish('Shelf')

    spires = Outcrop(12984)
    spires.rock(-4.0, 0.0, 1.9, 2.2, 5.3, -0.23, FIN)
    spires.rock(-0.9, -0.8, 2.5, 3.3, 11.4, 0.16, FIN)
    spires.rock(2.1, -1.1, 1.5, 2.5, 9.7, 0.19, FIN)
    spires.rock(3.9, 0.4, 3.0, 2.5, 4.2, 0.03, BUTTRESS)
    spires.talus(11)
    spires.finish('Spires')

    OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', export_yup=True,
                              export_vertex_color='ACTIVE', export_materials='NONE')


if __name__ == '__main__':
    main()
