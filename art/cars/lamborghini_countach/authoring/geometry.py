"""Mesh utilities from the project's AE86 authoring kit, in Godot metres (+Y up, -Z forward)."""
import math
import bpy
from mathutils import Matrix, Vector

V = Vector
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
CONVERT = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
TAU = math.tau
mats = {}


def node(name, parent=None, pos=(0, 0, 0), basis=None):
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    ob.empty_display_size = .04
    ob.parent = parent
    ob.location = CONVERT @ V(pos)
    if basis is not None:
        ob.rotation_euler = (CONVERT @ basis @ CONVERT.transposed()).to_euler()
    return ob


class Batch:
    def __init__(self, name, parent):
        self.name, self.parent = name, parent
        self.vertices, self.faces, self.parts, self.uvs, self.smooth = [], [], [], [], []
        self.index = {}

    def face(self, coords, material, out=None, smooth=False, uv=None):
        pts = [V(p) for p in coords]
        mapping = list(uv or [(0, 0)]*len(pts))
        # Collapsed strip segments at the wheel arches reduce to a real triangle or nothing.
        cleaned, mapped = [], []
        for p, tex in zip(pts, mapping):
            if not cleaned or (p-cleaned[-1]).length > 1.e-6:
                cleaned.append(p)
                mapped.append(tex)
        if len(cleaned) > 1 and (cleaned[0]-cleaned[-1]).length < 1.e-6:
            cleaned.pop()
            mapped.pop()
        if len(cleaned) < 3:
            return
        n = sum((a.cross(b) for a, b in zip(cleaned, cleaned[1:]+cleaned[:1])), V((0, 0, 0)))
        if n.length < 1.e-9:
            return
        if out is not None and n.dot(V(out)) < 0.:
            cleaned.reverse()
            mapped.reverse()
        ids = []
        for p in cleaned:
            key = tuple(round(q, 7) for q in p)
            if key not in self.index:
                self.index[key] = len(self.vertices)
                self.vertices.append(tuple(CONVERT @ p))
            ids.append(self.index[key])
        self.faces.append(ids)
        self.parts.append(material)
        self.uvs.append(mapped)
        self.smooth.append(smooth)

    def finish(self):
        if not self.faces:
            return None
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        slots = list(dict.fromkeys(self.parts))
        for material in slots:
            mesh.materials.append(mats[material])
        used_uv = any(any(u or v for u, v in face) for face in self.uvs)
        uv_layer = mesh.uv_layers.new(name='UVMap') if used_uv else None
        for poly, material, smooth, uv in zip(mesh.polygons, self.parts, self.smooth, self.uvs):
            poly.material_index = slots.index(material)
            poly.use_smooth = smooth
            if used_uv:
                for idx, pair in zip(poly.loop_indices, uv):
                    uv_layer.data[idx].uv = pair
        ob = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        ob.parent = self.parent
        return ob


def curve_corners(points, radius=.02, segments=3):
    pts = [V(p) for p in points]
    out = []
    for i, p in enumerate(pts):
        a, b = pts[i-1]-p, pts[(i+1) % len(pts)]-p
        r = min(radius, a.length*.39, b.length*.39)
        start, end = p+a.normalized()*r, p+b.normalized()*r
        for j in range(segments+1):
            t = j/segments
            out.append((1-t)**2*start+2*(1-t)*t*p+t*t*end)
    return out


def prism(g, poly, delta, material):
    points = [V(q) for q in poly]
    delta = V(delta)
    center = sum(points, V((0, 0, 0)))/len(points)
    g.face(points, material, -delta)
    ends = [p+delta for p in points]
    g.face(ends, material, delta)
    for p, q in zip(points, points[1:]+points[:1]):
        g.face([p, q, q+delta, p+delta], material, (p+q)/2-center)


def box(g, at, size, material, bevel=0, axes=None):
    at = V(at)
    a, b, c = [V(s) for s in (axes or (X, Y, Z))]
    hx, hy, hz = (q/2 for q in size)
    d = min(bevel, hx*.48, hy*.48, hz*.48)
    if d < .0001:
        prism(g, [at+x*a+y*b-hz*c for x, y in [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)]], c*2*hz, material)
        return
    outline = [(-hx+d, -hy), (hx-d, -hy), (hx, -hy+d), (hx, hy-d),
               (hx-d, hy), (-hx+d, hy), (-hx, hy-d), (-hx, -hy+d)]
    cap = [(max(-hx+d, min(hx-d, x)), max(-hy+d, min(hy-d, y))) for x, y in outline]
    rings = [[at+x*a+y*b+z*c for x, y in profile]
             for profile, z in [(cap, -hz), (outline, -hz+d), (outline, hz-d), (cap, hz)]]
    g.face(rings[0], material, -c)
    g.face(rings[-1], material, c)
    for one, two in zip(rings, rings[1:]):
        for j in range(8):
            k = (j+1) % 8
            pts = [one[j], one[k], two[k], two[j]]
            g.face(pts, material, sum(pts, V((0, 0, 0)))/4-at)


def tube(g, path, radius, material, sides=7, closed=False, ref=None, smooth=True):
    points = [V(p) for p in path]
    tangents = []
    for i, p in enumerate(points):
        prev = points[i-1] if i or closed else p
        nex = points[(i+1) % len(points)] if i < len(points)-1 or closed else p
        tangents.append((nex-prev).normalized())
    rings = []
    for p, t in zip(points, tangents):
        trial = V(ref) if ref is not None else (X if abs(t.x) < .86 else Z)
        if abs(trial.dot(t)) > .999:
            trial = Y
        n = (trial-t*trial.dot(t)).normalized()
        v = t.cross(n).normalized()
        rings.append([p+radius*(math.cos(j*TAU/sides)*n+math.sin(j*TAU/sides)*v) for j in range(sides)])
    for i in range(len(points) if closed else len(points)-1):
        ii = (i+1) % len(points)
        for j in range(sides):
            jj = (j+1) % sides
            g.face([rings[i][j], rings[i][jj], rings[ii][jj], rings[ii][j]], material, rings[i][j]-points[i], smooth)
    if not closed:
        g.face(rings[0], material, -tangents[0])
        g.face(rings[-1], material, tangents[-1])


def cyl(g, a, b, radius, material, n=16):
    tube(g, [a, b], radius, material, n)


def interp(z, controls):
    if z <= controls[0][0]:
        return controls[0][1]
    for (a, u), (b, v) in zip(controls, controls[1:]):
        if z <= b:
            return u+(v-u)*(z-a)/(b-a)
    return controls[-1][1]


def basis_from_normal(normal):
    n = V(normal).normalized()
    a = Y.cross(n).normalized()
    return Matrix((a, n.cross(a), n)).transposed()
