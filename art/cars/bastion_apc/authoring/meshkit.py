"""Small Blender mesh builder. All call sites use game coordinates in metres."""
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

V = Vector
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
ZERO = V((0, 0, 0))
TO_BLENDER = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
TAU = math.tau
SRC = Path(__file__).resolve().parent
OUT = SRC.parent
TILES = {
    'side': (4, 4, 512, 100), 'bow': (520, 4, 1018, 88),
    'tail': (520, 94, 1018, 164), 'serial': (4, 106, 316, 163),
    'tach': (4, 173, 256, 425), 'speed': (260, 173, 512, 425),
    'console': (522, 173, 1018, 405), 'small': (520, 416, 1018, 503),
    'dash': (4, 437, 511, 505)
}
COLORS = {
    'paint':'ffffff', 'hood':'ffffff', 'dark':'272e2a', 'seam':'171d1d',
    'rubber':'242a2b', 'tread':'353a38', 'ribrubber':'434842',
    'shaft':'3b453c', 'edge':'747969', 'steel':'7d8479', 'bright':'acafa1',
    'olive':'525a44', 'sill':'434c3d', 'raised':'697159', 'warm':'b98045',
    'sand':'cec9aa', 'white':'dcd9c5', 'ink':'3b4540', 'signal':'d99a4e',
    'glass':'314f59', 'glint':'48656f', 'paleglass':'9aaeb1', 'mirror':'8ca5a8',
    'head':'ffffff', 'stop':'ffffff', 'ivory':'e4dba8', 'atlas':'ffffff',
    'liner':'4a5247', 'dash':'475248', 'pad':'333d37', 'pale':'9ca695',
    'orange':'eea762', 'lume':'c8d9b7', 'felt':'252e2a', 'film':'ffffff',
}
MATS, GROUPS, SLOT = {}, [], {}
LINEAR = {}
RACE_LOD = False


def rgb(hexcode):
    def linear(i):
        v = int(hexcode[i:i+2], 16)/255
        return v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4
    return tuple(linear(i) for i in (0, 2, 4))


def material(name, color, rough, metal=0, vertex=False, emission=0, alpha=1, image=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (*rgb(color), alpha)
    mat.use_backface_culling = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    for k, v in [('Base Color', (*rgb(color), 1)), ('Roughness', rough), ('Metallic', metal),
                 ('Alpha', alpha), ('Emission Color', (*rgb(color), 1)), ('Emission Strength', emission)]:
        shader.inputs[k].default_value = v
    link = mat.node_tree.links.new
    if vertex:
        color_node = mat.node_tree.nodes.new('ShaderNodeVertexColor')
        color_node.layer_name = 'SurfaceTint'
        link(color_node.outputs['Color'], shader.inputs['Base Color'])
        if emission:
            link(color_node.outputs['Color'], shader.inputs['Emission Color'])
    if image:
        texture = mat.node_tree.nodes.new('ShaderNodeTexImage')
        texture.image = bpy.data.images.load(str(SRC/'bastion_print.png'), check_existing=True)
        texture.image.pack()
        link(texture.outputs['Color'], shader.inputs['Base Color'])
        if emission:
            link(texture.outputs['Color'], shader.inputs['Emission Color'])
    if name in ('Bastion Field Enamel','Cockpit Hood Paint'):
        texture=mat.node_tree.nodes.new('ShaderNodeTexImage')
        texture.image=bpy.data.images.load(str(SRC/'bastion_field.png'), check_existing=True)
        texture.image.pack()
        mix=mat.node_tree.nodes.new('ShaderNodeMix')
        mix.data_type='RGBA'
        mix.blend_type='MULTIPLY'
        mix.inputs[0].default_value=1
        mix.inputs[6].default_value=(*rgb(color),1)
        link(texture.outputs['Color'],mix.inputs[7])
        link(mix.outputs[2],shader.inputs['Base Color'])
    if alpha < 1:
        mat.surface_render_method = 'DITHERED'
        mat.use_backface_culling = False
    return mat


def reset(lod=False, cabin=False):
    global RACE_LOD
    RACE_LOD = lod
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    GROUPS.clear()
    MATS.clear()
    SLOT.clear()
    LINEAR.update({k:(*rgb(color), 1) for k, color in COLORS.items()})
    MATS['coat'] = material('Bastion Field Enamel', '697153', .56, .18)
    MATS['hood'] = material('Cockpit Hood Paint', '697153', .56, .18)
    MATS['field'] = material('Bastion Cast Fittings', 'ffffff', .58, .23, True)
    MATS['tire'] = material('Bastion Moulded Rubber', 'ffffff', .83, .015, True)
    MATS['glass'] = material('Bastion Polarised Glazing', 'ffffff', .25, .30, True)
    MATS['head'] = material('Bastion Headlight Lens', 'f3edce', .26, .12, emission=.23)
    MATS['stop'] = material('Bastion Rear Stoplight', 'b44333', .29, .12, emission=.29)
    MATS['atlas'] = material('Bastion Cockpit Print' if cabin else 'Bastion Registry Plates',
                             'ffffff', .72, .04, image=True, emission=.48 if cabin else 0.)
    MATS['lume'] = material('Bastion Luminous Instrument Paint', 'ffffff', .53, .05, True, .5)
    MATS['film'] = material('Bastion Clear Windscreen', 'b0c1bb', .44, .03, alpha=.018)
    SLOT.update({k:'field' for k in COLORS})
    SLOT.update({k:k for k in ['head','stop','atlas','hood','film']})
    SLOT.update({k:'glass' for k in ['glass','glint','paleglass','mirror']})
    SLOT['paint'] = 'coat'
    if not lod:
        SLOT.update({k:'tire' for k in ['rubber','ribrubber','tread','felt']})
    if cabin:
        SLOT.update({k:'lume' for k in ['ivory','lume','orange']})


def node(name, parent=None, at=(0, 0, 0), basis=None):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.empty_display_size = .06
    o.parent = parent
    o.location = TO_BLENDER @ V(at)
    if basis is not None:
        o.rotation_euler = (TO_BLENDER @ basis @ TO_BLENDER.transposed()).to_euler()
    return o


class Group:
    def __init__(self, name, parent):
        self.name, self.parent = name, parent
        self.vertices, self.faces, self.surfaces, self.uvs, self.smoothing = [], [], [], [], []
        self.vertex_map = {}
        GROUPS.append(self)

    def face(self, points, color, normal=None, uv=None, smooth=False):
        pts, uvs = [], []
        for p, coords in zip(map(V, points), uv or [(0, 0)]*len(points)):
            if pts and (p-pts[-1]).length < 1e-7:
                continue
            pts.append(p)
            uvs.append(coords)
        if len(pts) > 2 and (pts[0]-pts[-1]).length < 1e-7:
            pts.pop()
            uvs.pop()
        if len(pts) < 3:
            return
        face_normal = sum((a.cross(b) for a, b in zip(pts, pts[1:]+pts[:1])), ZERO.copy())
        if face_normal.length_squared < 1e-15:
            return
        if uv is None and color in ('paint','hood'):
            axis=max(range(3),key=lambda i:abs(face_normal[i]))
            ij=((2,1),(0,2),(0,1))[axis]
            uvs=[(p[ij[0]]*.78,p[ij[1]]*.78) for p in pts]
        if normal is not None and face_normal.dot(V(normal)) < 0:
            pts.reverse()
            uvs.reverse()
        idx = []
        for p in pts:
            key = tuple(round(v, 6) for v in p)
            if key not in self.vertex_map:
                self.vertex_map[key] = len(self.vertices)
                self.vertices.append(tuple(TO_BLENDER @ p))
            idx.append(self.vertex_map[key])
        self.faces.append(idx)
        self.surfaces.append(color)
        self.uvs.append(uvs)
        self.smoothing.append(smooth)

    def finish(self):
        if not self.faces:
            return None
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        slots = list(dict.fromkeys(SLOT[c] for c in self.surfaces))
        for s in slots:
            mesh.materials.append(MATS[s])
        colors = mesh.color_attributes.new(name='SurfaceTint', type='BYTE_COLOR', domain='CORNER')
        uv = mesh.uv_layers.new(name='UVMap') if (any(key in slots for key in ('atlas','coat','hood')) or 'Mirror' in self.name) else None
        # Creating another CustomData layer can invalidate RNA references.
        colors = mesh.color_attributes['SurfaceTint']
        for face, col, tex, smooth in zip(mesh.polygons, self.surfaces, self.uvs, self.smoothing):
            face.material_index = slots.index(SLOT[col])
            face.use_smooth = smooth
            for i, p in zip(face.loop_indices, tex):
                colors.data[i].color = LINEAR[col]
                if uv:
                    uv.data[i].uv = p
        o = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(o)
        o.parent = self.parent
        return o


def layers(g, rings, cap_color, sides=None, smooth=False):
    centre = sum((V(p) for ring in rings for p in ring), ZERO.copy())/(len(rings)*len(rings[0]))
    for ring in (rings[0], rings[-1]):
        g.face(ring, cap_color, sum(map(V, ring), ZERO.copy())/len(ring)-centre)
    for k, (aa, bb) in enumerate(zip(rings, rings[1:])):
        for i, (a, b) in enumerate(zip(aa, aa[1:]+aa[:1])):
            c, d = bb[(i+1)%len(bb)], bb[i]
            target = (V(a)+V(b)+V(c)+V(d))/4-centre
            g.face([a,b,c,d], sides[k] if sides else cap_color, target, smooth=smooth)


def octa(w, h, corner):
    return [(-w+corner,-h), (w-corner,-h), (w,-h+corner), (w,h-corner),
            (w-corner,h), (-w+corner,h), (-w,h-corner), (-w,-h+corner)]


def panel(g, coords, delta, color, edge=None):
    pts, d = list(map(V, coords)), V(delta)
    rings = [pts, [p+d for p in pts]]
    layers(g, rings, color, sides=[edge or color])


def block(g, at, size, color, bevel=0, axes=None):
    a,b,c = axes if axes else (X,Y,Z)
    p = V(at)
    w,h,l = [v/2 for v in size]
    r = min(bevel,w*.6,h*.6,l*.6)
    if RACE_LOD and r < .04:
        r = 0.
    if r < .0001:
        outline = [(-w,-h),(w,-h),(w,h),(-w,h)]
        layers(g, [[p+x*a+y*b+k*c for x,y in outline] for k in (-l,l)], color)
        return
    outline = octa(w,h,r)
    cap = [(x*(w-r*.45)/w, y*(h-r*.45)/h) for x,y in outline]
    layers(g, [[p+x*a+y*b+k*c for x,y in poly] for k,poly in [
        (-l,cap),(-l+r,outline),(l-r,outline),(l,cap)]], color)


def cylinder(g, a, b, radius, color, n=12, radius2=None, smooth=True):
    a,b = V(a),V(b)
    if RACE_LOD:
        n = min(n, 8 if radius>.05 else 6)
    normal = (b-a).normalized()
    ref = Y if abs(normal.y)<.8 else Z
    u = normal.cross(ref).normalized()
    v = normal.cross(u).normalized()
    circles = [[p+r*(u*math.cos(TAU*i/n)+v*math.sin(TAU*i/n)) for i in range(n)]
               for p,r in ((a,radius),(b,radius if radius2 is None else radius2))]
    layers(g,circles,color,smooth=smooth)


def rail(g, points, radius, color, sides=8):
    for a,b in zip(points,points[1:]):
        cylinder(g,a,b,radius,color,sides)


def polyface(g, pos, u, v, points, color, offset=0):
    u,v = V(u),V(v)
    normal = u.cross(v).normalized()
    g.face([V(pos)+u*x+v*y+normal*offset for x,y in points],color,normal)


def plate(g, name, at, u, v, width, height):
    # u points right reading the plate, v points towards its top.
    l,t,r,b = TILES[name]
    uv = [((l+1)/1024, 1-(b-1)/512), ((r-1)/1024, 1-(b-1)/512),
          ((r-1)/1024, 1-(t+1)/512), ((l+1)/1024, 1-(t+1)/512)]
    pts = [V(at)+a*width/2*V(u)+c*height/2*V(v) for a,c in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    g.face(pts,'atlas',V(u).cross(V(v)),uv=uv)


def roundrect(g, point, u, v, width, height, corner, color):
    polyface(g, point, u, v, octa(width/2,height/2,corner), color)


def hoop(g, at, u, v, radius, thickness, color, steps, cross=8):
    at,u,v = V(at),V(u),V(v)
    n = u.cross(v).normalized()
    rings = []
    for k in range(steps):
        ang = TAU*k/steps
        radial = u*math.cos(ang)+v*math.sin(ang)
        rings.append([at+(radius+thickness*math.cos(TAU*j/cross))*radial+
                      n*thickness*math.sin(TAU*j/cross) for j in range(cross)])
    for k,a in enumerate(rings):
        b = rings[(k+1)%steps]
        for j in range(cross):
            points = [a[j],a[(j+1)%cross],b[(j+1)%cross],b[j]]
            q = sum(points,ZERO.copy())/4-at
            radial = (q-n*q.dot(n)).normalized()
            g.face(points,color,q-radius*radial,smooth=True)


def clipped_outline(w, h, corner):
    return octa(w/2, h/2, corner)


def basis_for(normal):
    n = V(normal).normalized()
    u = Y.cross(n).normalized()
    v = n.cross(u).normalized()
    return Matrix((u,v,n)).transposed()


def export_scene(filename, blendname, join_parents=()):
    for g in GROUPS:
        g.finish()
    # Wheels with the same handedness are rigid copies of the same manufactured assembly.
    for side in ('L','R'):
        first = bpy.data.objects.get('Stamped all-terrain wheel F'+side)
        if first is not None:
            for axle in ('M','R'):
                other = bpy.data.objects.new('Stamped all-terrain wheel '+axle+side, first.data)
                bpy.context.collection.objects.link(other)
                other.parent = bpy.data.objects['Wheel_'+axle+side]
    bpy.context.view_layer.update()
    # The editable .blend keeps physically separate named groups. Runtime static groups
    # join under each animation pivot to reduce submissions without collapsing rig nodes.
    bpy.ops.wm.save_as_mainfile(filepath=str(SRC/blendname), compress=True)
    for parent in join_parents:
        items = [o for o in list(parent.children) if o.type=='MESH' and o.name not in ('MirrorLeft','MirrorRight','MirrorCenter')]
        if len(items) > 1:
            bpy.ops.object.select_all(action='DESELECT')
            for o in items:
                o.select_set(True)
            bpy.context.view_layer.objects.active=items[0]
            bpy.ops.object.join()
            items[0].name='Cabin fittings' if 'Cabin' in parent.name else 'Bastion plated hull'
    bpy.ops.export_scene.gltf(filepath=str(OUT/filename), export_format='GLB',
                             export_animations=False, export_skins=False, export_cameras=False,
                             export_lights=False, export_yup=True, export_vertex_color='MATERIAL')
