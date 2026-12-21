"""Blender lofts in car coordinates: right, up, rear (metres)."""
from pathlib import Path
from math import pi, tau, cos, sin, sqrt, exp, atan2, radians
import bpy
from mathutils import Vector as V, Matrix, Quaternion

HERE = Path(__file__).resolve().parent
CAR = HERE.parent
X, Y, Z = [V(v) for v in [(1, 0, 0), (0, 1, 0), (0, 0, 1)]]
ZERO = V((0, 0, 0))
SIDES = (-1, 1)
BASIS = Matrix((X, -Z, Y))


def mix(a, b, t):
    return a + (b - a) * t


def span(n, a=0, b=1):
    return [mix(a, b, i / n) for i in range(n + 1)]


def sat(t):
    return max(0, min(1, t))


def smooth(t):
    t = sat(t)
    return t*t*(3-2*t)


def sample(keys, x, k=1):
    """Cubic Hermite interpolation with slope limiting at peaks."""
    i = 0
    while i < len(keys)-2 and x > keys[i+1][0]:
        i += 1
    a, b = keys[i:i+2]
    dt = b[0]-a[0]
    t = sat((x-a[0])/dt)
    def tangent(j):
        if j in (0, len(keys)-1):
            return (b[k]-a[k])/dt
        p, q, r = keys[j-1:j+2]
        l = (q[k]-p[k])/(q[0]-p[0])
        h = (r[k]-q[k])/(r[0]-q[0])
        return 2*l*h/(l+h) if l*h > 0 else 0
    return mix(a[k], b[k], smooth(t)) + dt*t*(1-t)*mix(tangent(i), -tangent(i+1), t)


def curve(points, n=4, loop=False):
    pts = list(map(V, points))
    out = []
    for i in range(len(pts) if loop else len(pts)-1):
        a, b, c, d = [pts[j % len(pts) if loop else max(0, min(j, len(pts)-1))]
                      for j in range(i-1, i+3)]
        for t in span(n)[:-1]:
            out.append(b + .5*t*(c-a + t*(2*a-5*b+4*c-d + t*(3*(b-c)+d-a))))
    return out if loop else out + pts[-1:]


def paint(name, color, metal=0, rough=.4, light=0, alpha=1, coat=0):
    def linear(v):
        c = int(v, 16)/255
        return c/12.92 if c < .04045 else ((c+.055)/1.055)**2.4
    rgb = tuple(linear(color[i:i+2]) for i in (0,2,4))
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, alpha)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF").inputs
    p["Base Color"].default_value = (*rgb, 1)
    p["Metallic"].default_value = metal
    p["Roughness"].default_value = rough
    p["Coat Weight"].default_value = coat
    p["Coat Roughness"].default_value = .16
    if light:
        p["Emission Color"].default_value = (*rgb, 1)
        p["Emission Strength"].default_value = light
    if alpha < 1:
        p["Alpha"].default_value = alpha
        m.surface_render_method = 'BLENDED'
        m.use_backface_culling = True
    return m


def start(race=False):
    global font
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.unit_settings.system = 'METRIC'
    font = bpy.data.fonts.load(str(CAR.parents[1]/"fonts"/"BarlowCondensed-BoldItalic.ttf"))
    Mesh.race = race
    for name, params in {
        'paint': ('Aero Palladium', 'e3e8ed', .59, .225, 0, 1, .52),
        'ink': ('Obsidian gloss', '10121b', .43, .19),
        'carbon': ('Satin carbon', '252832', .38, .37),
        'rubber': ('Flight tire', '1c1c21', .02, .72),
        'black': ('Duct shadow', '070810', .02, .83),
        'glass': ('Solar control glass', '203044', .36, .11, 0, .58),
        'rim': ('Graphite forging', '454755', .82, .23),
        'steel': ('Titanium', '9597a2', .74, .34),
        'satin': ('Diamond cut edges', 'd9dce3', .85, .21),
        'white': ('Porcelain vinyl', 'f5f5f2', .10, .31),
        'brake': ('Carbon ceramic', '595963', .51, .49),
        'lamp': ('Aero Ice DRL', 'd8f6ff', .08, .22, 1.4),
        'stop': ('Aero Ruby LED', 'ff101d', .15, .21, 2.3),
        'ruby': ('Deep red lens', '5c0613', .4, .19),
        'suede': ('Alcantara', '37373e', .03, .86),
        'leather': ('Graphite hide', '22222a', .05, .57),
        'stitch': ('Ice thread', '99dfea', .10, .49),
        'screen': ('Instrument glass', '0b1021', .10, .34, .3),
        'signal': ('Vermilion signal', 'ff4531', .05, .32, 1.4),
        'lcd': ('Ice display', 'daffff', 0, .42, 1.6),
        'blue': ('Driver modes', '12e4ee', 0, .41, 1.35),
        'hood': ('Cockpit Hood Paint', 'e3e8ed', .59, .225, 0, 1, .52),
    }.items():
        setattr(Mesh, name, paint(*params))
    if not race:
        weave(Mesh.carbon)


def weave(mat):
    """Tile a two-over-two diagonal carbon weave, including the fibre highlights."""
    size = 128
    tex = bpy.data.images.new('Aero_Twill', width=size, height=size, alpha=False)
    pixels = []
    for y in range(size):
        for x in range(size):
            i, j = x/8, y/8
            weft = (int(i)-int(j)) % 4 < 2
            a, b = (i,j) if weft else (j,i)
            luma = (.007 + (.018 if weft else .008)*(sin(pi*(a%1))**.45)
                    * (.84+.16*sin(b*pi/2)) + .003*sin(tau*a*3))
            pixels.extend((luma*.86, luma*.93, luma*1.16, 1))
    tex.pixels[:] = pixels
    tex.pack()
    nt = mat.node_tree
    image = nt.nodes.new('ShaderNodeTexImage')
    image.image = tex
    image.location = (-620,270)
    nt.links.new(image.outputs[0],nt.nodes.get('Principled BSDF').inputs['Base Color'])


def node(name, parent=None, at=ZERO, rot=None, mesh=None):
    obj = bpy.data.objects.new(name, mesh)
    if mesh is None:
        obj.empty_display_size = .042
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.location = BASIS @ V(at)
    if rot is not None:
        obj.rotation_mode = 'QUATERNION'
        obj.rotation_quaternion = (BASIS @ rot.to_matrix() @ BASIS.transposed()).to_quaternion()
    return obj


class Mesh:
    """One editable group in the .blend, one glTF surface per finish."""
    def __init__(self, name, parent=None):
        self.name = name
        self.parent = parent
        self.verts, self.faces, self.finishes, self.slots, self.smoothing = [], [], [], [], []

    def n(self, close, far):
        return far if self.race else close

    def add(self, mat, coords, faces, hint=None, soft=False):
        base = len(self.verts)
        pts = list(map(V, coords))
        if mat not in self.finishes:
            self.finishes.append(mat)
        slot = self.finishes.index(mat)
        self.verts.extend(BASIS @ p for p in pts)
        faces = list(faces)
        flip = False
        if hint is not None:
            accum = ZERO.copy()
            for f in faces:
                a, b, c = [pts[j] for j in f[:3]]
                accum += (b-a).cross(c-a)
            flip = accum.dot(hint) < 0
        for f in faces:
            self.faces.append(tuple(base+j for j in (reversed(f) if flip else f)))
            self.slots.append(slot)
            self.smoothing.append(soft)

    def loft(self, mat, rows, hint=None, wrap=False, close=False, soft=True):
        rows = list(rows)
        m, n = len(rows), len(rows[0])
        faces = []
        for i in range(m-1+close):
            for j in range(n-1+wrap):
                a, b = i*n, ((i+1)%m)*n
                k = (j+1)%n
                faces.append((a+j, a+k, b+k, b+j))
        self.add(mat, [v for row in rows for v in row], faces, hint, soft)

    def patch(self, mat, rows, cols, fn, hint=None):
        self.loft(mat, [[fn(i,j) for j in cols] for i in rows], hint)


    def tube(self, mat, pts, r, n=None, loop=False, axis=None):
        pts = list(map(V, pts))
        n = n or self.n(7, 4)
        ring = [(cos(a),sin(a)) for a in span(n,0,tau)[:-1]]
        rows = []
        for i,p in enumerate(pts):
            left = pts[i-1] if (loop or i>0) else p
            right = pts[(i+1)%len(pts)] if loop or i+1<len(pts) else p
            d = (right-left).normalized()
            if axis is None:
                axis = min((X,Y,Z), key=lambda a: abs(a.dot(d)))
            v = d.cross(axis).normalized()
            axis = v.cross(d)
            rad = r[i] if isinstance(r, list) else r
            rows.append([p+(axis*c+v*s)*rad for c,s in ring])
        self.loft(mat, rows, wrap=True, close=loop)

    def stroke(self, mat, points, radius, **kwargs):
        self.tube(mat, curve(points, self.n(5, 2), kwargs.get('loop', False)), radius, **kwargs)

    def plate(self, mat, ring, depth, bevel=0):
        """Front loop, with the depth vector pointing inwards."""
        loop = list(map(V, ring))
        depth = V(depth)
        center = sum(loop, ZERO) / len(loop)
        if sum((p-center).cross(loop[(i+1)%len(loop)]-center).dot(depth)
               for i,p in enumerate(loop)) > 0:
            loop.reverse()
        border = [p + (center-p).normalized()*bevel for p in loop]
        self.add(mat, border, [range(len(loop))])
        if bevel:
            d = depth.normalized()*min(bevel, depth.length*.45)
            self.loft(mat, [[p+d for p in loop], border], wrap=True)
        else:
            d = ZERO
        end = [p+depth for p in loop]
        self.loft(mat, [end, [p+d for p in loop]], wrap=True, soft=False)
        self.add(mat, end, [reversed(range(len(loop)))])

    def box(self, mat, center, size, bevel=0):
        a,b,c = [v*.5 for v in size]
        self.plate(mat, [V(center)+V((x,y,c)) for x,y in [(-a,-b),(a,-b),(a,b),(-a,b)]], -2*c*Z, bevel)

    def disc(self, mat, center, axis, radius, depth, n=None, bevel=0):
        axis = axis.normalized()
        v = axis.cross(X if abs(axis.x)<.8 else Y).normalized()
        u = v.cross(axis)
        rim = [V(center)+(u*cos(a)+v*sin(a))*radius for a in span(n or self.n(32,16),0,tau)[:-1]]
        self.plate(mat, rim, -axis*depth, bevel)

    def oval(self, mat, center, radii, n=None):
        a,b,c = radii
        n = n or self.n(20,10)
        self.loft(mat, [[V(center)+V((a*cos(u)*cos(v), b*sin(v), -c*sin(u)*cos(v)))
                         for u in span(n,0,tau)[:-1]]
                        for v in span(n//2,-pi/2,pi/2)], wrap=True)

    def print_on(self, mat, text, w, h, project, facing, spacing=1.04):
        # Outline the project's own type and conform it to the panel.
        data = bpy.data.curves.new("Vinyl", 'FONT')
        data.font = font
        data.body = text
        data.space_character = spacing
        data.resolution_u = self.n(4, 2)
        obj = node("Vinyl", mesh=data)
        bpy.context.view_layer.update()
        mesh = obj.to_mesh()
        pts = [v.co.copy() for v in mesh.vertices]
        lo = [min(p[i] for p in pts) for i in range(2)]
        dims = [max(p[i] for p in pts)-lo[i] for i in range(2)]
        warped = [project(w*((p.x-lo[0])/dims[0]-.5), h*((p.y-lo[1])/dims[1]-.5)) for p in pts]
        self.add(mat, warped, [list(f.vertices) for f in mesh.polygons], facing)
        obj.to_mesh_clear()
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.curves.remove(data)

    def finish(self, at=ZERO, rot=None):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        for m in self.finishes:
            mesh.materials.append(m)
        mesh.polygons.foreach_set('material_index', self.slots)
        mesh.polygons.foreach_set('use_smooth', self.smoothing)
        mesh.validate()
        mesh.update()
        if not self.race and self.carbon in self.finishes:
            slot = self.finishes.index(self.carbon)
            uv = mesh.uv_layers.new(name='Twill')
            for poly in mesh.polygons:
                if poly.material_index != slot:
                    continue
                axis = max(range(3),key=lambda k: abs(poly.normal[k]))
                for idx in poly.loop_indices:
                    pos = mesh.vertices[mesh.loops[idx].vertex_index].co
                    uv.data[idx].uv = (pos[(axis+1)%3]*13, pos[(axis+2)%3]*13)
        return node(self.name, self.parent, at, rot, mesh)


def save(asset, name, view):
    scene = bpy.context.scene
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.clip_start = .006
            space.shading.color_type = 'MATERIAL'
            space.shading.show_cavity = True
            space.shading.cavity_type = 'BOTH'
            space.shading.studio_light = 'paint.sl'
            rv = space.region_3d
            rv.view_location = BASIS @ V(view[0])
            rv.view_rotation = (BASIS @ V(view[1])).to_track_quat('Z', 'Y')
            rv.view_distance = view[2]
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(name+'.blend')), compress=True)
    bpy.ops.export_scene.gltf(filepath=str(CAR/(asset+'.glb')), export_format='GLB',
                              export_yup=True, export_cameras=False, export_lights=False,
                              export_animations=False, export_extras=False)
    print(asset, "triangles:", sum(len(f.vertices)-2 for o in scene.objects
                                    if o.type=='MESH' for f in o.data.polygons))
