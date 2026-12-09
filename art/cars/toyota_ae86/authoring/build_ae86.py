"""Rebuild all three Toyota AE86 models with Blender 4.5+ in background mode.
All design points are metres in the game's frame: +X right, +Y up, -Z forward.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

SRC = Path(__file__).resolve().parent
OUT = SRC.parent
V = Vector
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
CONVERT = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
TAU = 2 * math.pi
mats = {}
batches = {}


def linear(value):
    x = value / 255.0
    return x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4


def mat(name, hexcolor, rough, metal=0., alpha=1., emissive=0., texture=None):
    c = tuple(linear(int(hexcolor[i:i+2], 16)) for i in (0, 2, 4))
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*c, alpha)
    m.use_nodes = True
    m.use_backface_culling = False
    sh = m.node_tree.nodes.get('Principled BSDF')
    for key, value in [('Base Color', (*c, 1)), ('Roughness', rough), ('Metallic', metal),
                       ('Alpha', alpha), ('Emission Color', (*c, 1)), ('Emission Strength', emissive)]:
        sh.inputs[key].default_value = value
    if name in ('AE86 Factory Enamel', 'Cockpit Hood Paint'):
        sh.inputs['Coat Weight'].default_value = .36
        sh.inputs['Coat Roughness'].default_value = .19
    if texture:
        im = bpy.data.images.load(str(SRC / texture), check_existing=True)
        tex = m.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image = im
        m.node_tree.links.new(tex.outputs['Color'], sh.inputs['Base Color'])
        if texture.endswith('fujiwara.png'):
            m.node_tree.links.new(tex.outputs['Alpha'], sh.inputs['Alpha'])
        if name == 'AE86 Instrument Ink':
            m.node_tree.links.new(tex.outputs['Color'], sh.inputs['Emission Color'])
    mats[name] = m
    return name


def colors():
    global white, bumper, molding, well, seam, basket, glass, windshield, alloy, alloylip, steel, tire, tread
    global head, tail, marker, fog, clear, flute, interior, velour, vinyl, lining, mirror, atlas, decal, hood
    global instruments, dial_ink, amber_ink, needle_paint, gapgray
    white = mat('AE86 Factory Enamel', 'f0f0e7', .29, .14)
    bumper = mat('AE86 Graphite Bumpers', '383a3b', .48, .07)
    molding = mat('AE86 Black Mouldings', '202426', .36, .035)
    well = mat('AE86 Wheelhouse Felt', '151718', .95)
    seam = mat('AE86 Panel Gaps', '242729', .65)
    basket = mat('AE86 Grille Recess', '141819', .7)
    gapgray = mat('AE86 Rubber Edges', '403f3c', .65)
    glass = mat('AE86 Smoke Door Glass', '384b56', .16, .10, .46)
    windshield = mat('AE86 Laminated Glass', '81949d', .15, .13, .30)
    alloy = mat('AE86 Gunmetal Casting', '565652', .34, .69)
    alloylip = mat('AE86 Lathed Rim', '89877f', .30, .76)
    steel = mat('AE86 Satin Metal', '9e9c92', .36, .68)
    tire = mat('AE86 Sidewall Rubber', '292a29', .77, texture='ae86_rubber.png')
    rubber_nodes = mats[tire].node_tree
    normal_tex = rubber_nodes.nodes.new('ShaderNodeTexImage')
    normal_tex.image = bpy.data.images.load(str(SRC/'ae86_rubber_normal.png'), check_existing=True)
    normal_tex.image.colorspace_settings.name = 'Non-Color'
    bump = rubber_nodes.nodes.new('ShaderNodeNormalMap')
    bump.inputs['Strength'].default_value = .68
    rubber_nodes.links.new(normal_tex.outputs['Color'], bump.inputs['Color'])
    rubber_nodes.links.new(bump.outputs['Normal'], rubber_nodes.nodes.get('Principled BSDF').inputs['Normal'])
    tread = mat('AE86 Tread Blocks', '303030', .78)
    head = mat('AE86 Sealed Beam', 'e4e6d6', .24, .25, emissive=.22)
    tail = mat('AE86 Stop Lens', 'ad322f', .24, .14, emissive=.18)
    marker = mat('AE86 Amber Indicator', 'd16c25', .25, .14, emissive=.10)
    fog = mat('AE86 Selective Yellow', 'f3c349', .24, .20, emissive=.3)
    clear = mat('AE86 Reverse Lens', 'c5c6b4', .22, .21)
    flute = mat('AE86 Lens Fluting', 'c0bcaa', .29, .31)
    interior = mat('AE86 Blue Grey Trim', '353d42', .75, .01)
    velour = mat('AE86 Seat Velour', '555b5b', .88)
    vinyl = mat('AE86 Dash Pad', '343b40', .69, .015)
    lining = mat('AE86 Headliner', '797970', .88)
    mirror = mat('AE86 Mirror Glass', 'a5b8be', .13, .75)
    atlas = mat('AE86 Printed Badges', 'ffffff', .55, .05, texture='ae86_markings.png')
    decal = mat('AE86 Fujiwara Door Ink', '101010', .62, texture='ae86_fujiwara.png')
    hood = mat('Cockpit Hood Paint', 'f0f0e7', .29, .14)
    instruments = mat('AE86 Instrument Ink', 'ffffff', .85, emissive=.42, texture='ae86_markings.png')
    dial_ink = mat('AE86 Ivory Markings', 'd8cfb1', .62, emissive=.32)
    amber_ink = mat('AE86 Copper Markings', 'c59366', .62, emissive=.24)
    needle_paint = mat('AE86 Orange Needles', 'ec7b4a', .46, emissive=.60)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats.clear()
    batches.clear()
    colors()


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
        used_uv = any(material in (atlas, decal, instruments, mirror, tire) for material in slots)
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


def geo(name, parent):
    key = (name, parent.name)
    if key not in batches:
        batches[key] = Batch(name, parent)
    return batches[key]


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


def uv_stamp(g, corners, region, material=None, normal=None):
    x0, y0, x1, y1 = region
    # Corners are bottom left, bottom right, top right, top left as seen from outside.
    uv = [(x0/1024, 1-y1/1024), (x1/1024, 1-y1/1024), (x1/1024, 1-y0/1024), (x0/1024, 1-y0/1024)]
    g.face(corners, material or atlas, normal, uv=uv)


def plaque(g, center, width, height, region, normal=Z, material=None):
    n = V(normal).normalized()
    u = Y.cross(n).normalized()
    v = n.cross(u).normalized()
    c = V(center)
    uv_stamp(g, [c+u*(width*x)+v*(height*y)
             for x, y in [(-.5, -.5), (.5, -.5), (.5, .5), (-.5, .5)]], region, material, n)


def basis_from_normal(normal):
    n = V(normal).normalized()
    a = Y.cross(n).normalized()
    return Matrix((a, n.cross(a), n)).transposed()


AXLES = (-1.20, 1.20)
HUB = .295
ARCH = .335
WINDOW_SILL = .865
ORIGINAL_ROOF_CROWN = 1.343
ROOF_DROP = .040
HIP = [(-2.012, .687), (-1.86, .699), (-1.52, .742), (-1.18, .769), (-.69, .806),
       (-.31, .805), (.41, .809), (1.02, .825), (1.47, .84), (1.78, .837), (2.004, .798)]
WIDTH = [(-2.012, .740), (-1.92, .780), (-1.57, .797), (-1.20, .802), (-.8, .798),
         (-.36, .798), (.51, .797), (1.20, .802), (1.53, .800), (1.85, .785), (2.004, .749)]


def side_x(z, y):
    shoulder = interp(z, HIP)
    base = interp(z, WIDTH)
    shift = interp(y, [(0., -.062), (.225, -.038), (.302, -.013), (.416, .001), (.48, .005),
                       (.54, .009), (.592, .007), (shoulder-.061, .001), (shoulder, -.025), (shoulder+.01, -.032)])
    return base+shift


def side_pt(side, z, y, offset=0):
    return V((side*(side_x(z, y)+offset), y, z))


def arch_points(zc, count):
    return [(zc+ARCH*math.cos(math.pi*j/count), HUB+ARCH*math.sin(math.pi*j/count)) for j in range(count+1)]


def arch_y(z):
    for zc in AXLES:
        if abs(z-zc) <= ARCH+.000001:
            return HUB+math.sqrt(max(0, ARCH**2-(z-zc)**2))
    return .207


def body_sides(g, detail, lod):
    count = 16 if lod else 28
    stations = {z for z, _ in HIP+WIDTH}
    stations.update((-.73, -.57, .59, .69, 1.67))
    for zc in AXLES:
        stations.update(c[0] for c in arch_points(zc, count))
        stations.update([zc-ARCH-.002, zc+ARCH+.002])
    zs = sorted(stations)
    for side in (-1, 1):
        for z1, z2 in zip(zs, zs[1:]):
            rings = []
            for z in (z1, z2):
                top = interp(z, HIP)
                low = arch_y(z)
                levels = [.207, .237, .295, .414, .426, .477, .489, .535, .546, .588, top-.058, top]
                rings.append([side_pt(side, z, max(low, y)) for y in levels])
            for i, material in enumerate([molding, bumper, bumper, bumper, white, white, molding, molding, white, white, white]):
                g.face([rings[0][i], rings[1][i], rings[1][i+1], rings[0][i+1]], material, X*side,
                       smooth=i in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10))
            # Pressed belt/impact moulding with a raised bullnose.
            for y, rad in ((.54, .006), (.487, .005)):
                if arch_y((z1+z2)*.5) < y-.004 and min(interp(z1, HIP), interp(z2, HIP)) > y:
                    # A beveled upper face catches a thin line of light around the body.
                    a, b = side_pt(side, z1, y, .003), side_pt(side, z2, y, .003)
                    g.face([a, b, b+X*(side*.005)-Y*rad, a+X*(side*.005)-Y*rad], molding, side*X)
        for zc in AXLES:
            arch = arch_points(zc, count)
            track = [(zc+ARCH, .212)]+arch+[(zc-ARCH, .212)]
            for (z, y), (zz, yy) in zip(track, track[1:]):
                a, b = side_pt(side, z, y), side_pt(side, zz, yy)
                ia, ib = V((side*.595, y, z)), V((side*.595, yy, zz))
                g.face([a, b, ib, ia], well, (0, -.7, 0))
                def radial(q, h): return V((0, h-HUB, q-zc)).normalized()
                ra, rb = radial(z, y), radial(zz, yy)
                aa = a+ra*.016+side*X*.003
                bb = b+rb*.016+side*X*.003
                g.face([a, b, bb, aa], molding, X*side)
                g.face([aa, bb, bb+rb*.008-X*side*.001, aa+ra*.008-X*side*.001],
                       white if (y+yy)*.5 > .553 else bumper, X*side)
            bowl = [(side*.595, y, z) for z, y in track]+[(side*.595, .191, zc-ARCH), (side*.595, .191, zc+ARCH)]
            g.face(bowl, well, X*side)
        # Long two-door apertures with recessed shut lines and a period flush pull handle.
        for points in [[(-.633, .792), (-.678, .727), (-.667, .574), (-.638, .395), (-.610, .272), (-.562, .237),
                        (.554, .237), (.596, .274), (.638, .435), (.68, .667), (.695, .802)]]:
            tube(detail, [side_pt(side, z, y, .0025) for z, y in points], .0041, seam, 5, ref=side*X)
        hx = side_x(.506, .734)
        box(detail, (side*(hx+.008), .737, .495), (.026, .036, .144), molding, .009)
        box(detail, (side*(hx+.014), .747, .495), (.025, .017, .106), bumper, .004)
        cyl(detail, side_pt(side, .587, .716, .003), side_pt(side, .587, .716, .012), .009, steel, 12)
        if side == 1:
            # The right-hand driver's door reads left to right rear to front when seen from outside.
            print_group = detail
            for idx in range(11):
                z1 = .569-1.076*idx/11
                z2 = .569-1.076*(idx+1)/11
                lo, hi = .596, .705
                print_group.face([side_pt(side, z1, lo, .009), side_pt(side, z2, lo, .009), side_pt(side, z2, hi, .009), side_pt(side, z1, hi, .009)],
                                 decal, X, uv=[(idx/11, 0), ((idx+1)/11, 0), ((idx+1)/11, 1), (idx/11, 1)])
        else:
            cap = [(1.578, .649), (1.759, .645), (1.773, .631), (1.765, .51),
                   (1.753, .503), (1.577, .506), (1.567, .517), (1.569, .638)]
            tube(detail, [side_pt(side, z, y, .0027) for z, y in cap], .0038, seam, 5, True, ref=X)
        # The white sill closes horizontally against the bottom of each window.
        for z1, z2 in zip(zs, zs[1:]):
            if z1 < -.69 or z2 > 1.91:
                continue
            a = side_pt(side, z1, interp(z1, HIP))
            b = side_pt(side, z2, interp(z2, HIP))
            g.face([a, b, b-X*side*.048-Y*.005, a-X*side*.048-Y*.005], white, Y)
    box(g, (0, .228, .015), (1.31, .095, 3.89), well, .035)


def cabin_x(z, y):
    return interp(z, WIDTH)-.029-.265*(y-.798)-.017*max(0, z-.95)


def greenhouse_height(y):
    fraction = max(0.0, min(1.0, (y - WINDOW_SILL) / (ORIGINAL_ROOF_CROWN - WINDOW_SILL)))
    return y - ROOF_DROP * fraction


def cabin_side(s, z, y):
    return V((s*cabin_x(z, y), greenhouse_height(y), z))


def cabin_skin(g, trim, glazing, s, lod):
    def p(zy): return cabin_side(s, *zy)

    def fill(coords, material):
        g.face([p(v) for v in coords], material, s*X)
    front = [(-.635, .814), (.662, .824), (.526, 1.266), (-.077, 1.274)]
    quarter = [(.720, .829), (1.674, .863), (.866, 1.258), (.598, 1.264)]
    # Painted pillars form real openings; the glass is a separate translucent panel.
    fill([(-.746, .797), (-.635, .814), (-.077, 1.274), (-.128, 1.302)], white)
    fill([(-.128, 1.302), (-.077, 1.274), (.526, 1.266), (.598, 1.264), (.866, 1.258), (.962, 1.285),
          (.875, 1.309), (-.078, 1.327)], white)
    fill([(.662, .824), (.720, .829), (.598, 1.264), (.526, 1.266)], white)
    fill([(.866, 1.258), (1.674, .863), (1.878, .835), (.995, 1.268), (.962, 1.285)], white)
    # Side-window bottom follows the subtle rising rear haunch.
    fill([(-.746, .797), (-.635, .814), (.662, .824), (.720, .829), (1.674, .863), (1.878, .835),
          (1.478, .830), (.61, .804), (-.33, .8)], white)
    for points in (front, quarter):
        rounded = curve_corners([p(v) for v in points], .041, 3 if not lod else 2)
        center = sum(rounded, V((0, 0, 0)))/len(rounded)
        inner = []
        for pt in rounded:
            d = pt-center
            inner.append(center+V((d.x*.95, d.y*.947, d.z*.967))-X*s*.008)
        for i, pt in enumerate(rounded):
            j = (i+1) % len(rounded)
            trim.face([pt, rounded[j], inner[j], inner[i]], molding, s*X)
        glazing.face(inner, glass, s*X)
        tube(trim, rounded, .0075, molding, 5, True, ref=X)
    # Rain gutters along the door tops flow down the A pillars.
    path = [p(w)+X*s*.005 for w in [(-.712, .807), (-.404, 1.082), (-.126, 1.3),
                                    (-.066, 1.323), (.48, 1.327), (.875, 1.31), (.976, 1.28)]]
    tube(trim, path, .0085, white, 6, ref=X)
    if not lod:
        tube(trim, [p((-.6, .811)), p((.66, .823)), p((1.65, .862))], .0046, steel, 5, ref=X)


def canopy_point(x, t, rear=False):
    # Positive t goes from lower glass edge to roof; both panels have a slight transverse bow.
    a = abs(x)
    if rear:
        y = (.921+.018*(1-a*a))*(1-t)+(1.283+.024*(1-a*a))*t
        return V((x*(.704-.047*t), greenhouse_height(y),
                  (1.720+.033*(1-a*a))*(1-t)+(.969+.041*(1-a*a))*t))
    y = (.799+.025*(1-a*a))*(1-t)+(1.299+.021*(1-a*a))*t
    return V((x*(.769-.113*t), greenhouse_height(y),
              (-.744-.052*(1-a*a))*(1-t)+(-.126-.020*(1-a*a))*t))


def glass_panel(g, trim, glazing, rear, lod):
    xs = [-1, -.962, -.87, -.5, 0, .5, .87, .962, 1]
    ts = [0, .028, .071, .487, .9, .957, .978, 1] if rear else [0, .026, .060, .54, .946, .977, 1]
    normal = V((0, .5, .6 if rear else -.6))
    for a, b in zip(xs, xs[1:]):
        for c, d in zip(ts, ts[1:]):
            edge = min(1-max(abs(a), abs(b)), c, 1-d)
            if rear and (max(abs(a), abs(b)) > .97 or c == 0 or d == 1):
                material = white
            elif max(abs(a), abs(b)) > .97 or c < .041 or d > .97:
                material = molding
            else:
                material = glass if rear else windshield
            target = glazing if material in (glass, windshield) else g
            target.face([canopy_point(a, c, rear), canopy_point(b, c, rear), canopy_point(b, d, rear), canopy_point(a, d, rear)],
                        material, normal, True)
    for side in (-1, 1):
        pts = [canopy_point(side, t, rear) for t in ts]
        tube(trim, pts, .005, molding, 5, ref=X)
    if rear:
        if not lod:
            for t in (.17, .23, .29, .35, .41, .47, .53, .59, .65, .71, .77):
                pts = [canopy_point(x, t, True) + normal.normalized()*.0009 for x in (-.95, -.5, 0, .5, .95)]
                tube(trim, pts, .00085, gapgray, 4, ref=Y)
        # A single rear wiper parks low on the shut liftback.
        for a, b, r in [((.12, .032), (.46, .23), .006), ((.15, .19), (.75, .26), .008)]:
            tube(trim, [canopy_point(*a, True)+normal*.012, canopy_point(*b, True)+normal*.012], r, molding, 5)
    else:
        for a, b, c, d in [((-.58, .033), (-.09, .105), (-.29, .077), (.33, .133)),
                           ((.26, .035), (.69, .092), (.52, .073), (.95, .112))]:
            tube(trim, [canopy_point(*a)+normal*.011, canopy_point(*b)+normal*.011], .0059, molding, 5)
            tube(trim, [canopy_point(*c)+normal*.013, canopy_point(*d)+normal*.013], .0075, molding, 5)


def roof(g):
    stations = [(-.14, 1.315, .658), (-.064, 1.331, .660), (.17, 1.342, .661), (.50, 1.343, .665),
                (.826, 1.331, .665), (.935, 1.307, .664), (.989, 1.294, .662)]
    xs = [-1, -.96, -.83, -.47, 0, .47, .83, .96, 1]

    def point(z, y, w, k):
        return V((w*k, greenhouse_height(y-.020*k*k-.006*abs(k)**8), z))
    for row, nex in zip(stations, stations[1:]):
        for a, b in zip(xs, xs[1:]):
            g.face([point(*row, a), point(*row, b), point(*nex, b), point(*nex, a)], white, Y, True)
    for s in (-1, 1):
        for a, b in zip(stations, stations[1:]):
            u = point(*a, s)
            v = point(*b, s)
            g.face([u, v, v-Y*.018-X*s*.015, u-Y*.018-X*s*.015], white, s*X)


def hood_height(z, k):
    return interp(z, [(-2.01, .646), (-1.975, .663), (-1.72, .690), (-1.45, .722), (-1.12, .761), (-.84, .79), (-.746, .808)])+.013*(1-k*k)-.006*abs(k)**6


def hood_width(z):
    return interp(z, [(-1.982, .469), (-1.735, .498), (-1.37, .548), (-.75, .637)])


def wing(s, z, fraction):
    # Shared by both the fixed stampings and the moving pop-up doors in the closed position.
    center = V((s*(hood_width(z)+.003), hood_height(z, 1), z))
    shoulder = side_pt(s, z, interp(z, HIP))
    return center.lerp(shoulder, fraction)+Y*.008*math.sin(math.pi*fraction)


def front_deck(g, trim):
    stations = [-1.982, -1.959, -1.86, -1.735, -1.72, -1.48, -1.19, -.92, -.787, -.747]
    for side in (-1, 1):
        for z, zz in zip(stations, stations[1:]):
            for u, v in zip([0, .43, .81, .95, .99], [.43, .81, .95, .99, 1]):
                def point(d, k): return V((side*(hood_width(d)-.002)*k, hood_height(d, k), d))
                g.face([point(z, u), point(z, v), point(zz, v), point(zz, u)], white, Y, True)
                if z == stations[0]:
                    p, q = point(z, u), point(z, v)
                    p2, q2 = p-Y*.025+Z*.002, q-Y*.025+Z*.002
                    g.face([p, q, q2, p2], white, -Z)
            edge1 = V((side*hood_width(z), hood_height(z, 1)-.003, z))
            edge2 = V((side*hood_width(zz), hood_height(zz, 1)-.003, zz))
            tube(trim, [edge1, edge2], .0028, seam, 5, ref=Y)
            spans = [(0, .012), (.956, 1)] if zz <= -1.735 else [(0, .16), (.16, .85), (.85, 1)]
            for u, v in spans:
                g.face([wing(side, z, u), wing(side, z, v), wing(side, zz, v), wing(side, zz, u)], white, Y, True)
        # Pressed front corner connects the hood and wing to the black nose. No pocket part
        # projects outside this end cap when the headlamps retract.
        for u, v in zip((0, .24, .55, .80), (.24, .55, .80, 1)):
            p, q = wing(side, -1.982, u), wing(side, -1.982, v)
            a, b = wing(side, -2.012, u)-Y*.015, wing(side, -2.012, v)-Y*.015
            g.face([p, q, b, a], white, Y, True)
            g.face([a, b, b-Y*.035, a-Y*.035], white, -Z)
        a, b = V((0, .803, -.745)), V((side*.642, .798, -.745))
        c, d = canopy_point(side, 0), canopy_point(0, 0)
        g.face([a, b, c, d], molding, Y)
    for k in range(-9, 10):
        x = k*.061
        tube(trim, [(x, .811, -.766), (x, .810, -.747)], .0027, molding, 4, ref=X)


def outer_mirrors(trim, s):
    # A low, hooded door mirror with a separate stem and reflective inset.
    p = cabin_side(s, -.58, .838)
    q = V((s*.837, .858, -.555))
    r = V((s*.861, .871, -.539))
    tube(trim, [p, q, r], .019, molding, 7)
    poly = [(s*.790, .844, -.514), (s*.918, .851, -.498), (s*.936, .864, -.503),
            (s*.929, .922, -.508), (s*.908, .930, -.511), (s*.792, .919, -.53)]
    prism(trim, curve_corners(poly, .009, 2), V((s*.004, 0, -.079)), molding)
    middle = sum([V(pt) for pt in poly], V((0, 0, 0)))/len(poly)
    trim.face([middle+(V(pt)-middle)*.83+Z*.002 for pt in poly], mirror, Z)


def fascia(g, profile, rear=False):
    sign = 1 if rear else -1
    # Cross sections wrap the bumper around the ends without square box corners.
    rows = []
    for y, half, outer, material in profile:
        shape = [(-half, .185), (-half, .112), (-half*.97, .051), (-half*.92, .019), (-half*.75, .004),
                 (-half*.43, 0), (0, -.003), (half*.43, 0), (half*.75, .004), (half*.92, .019),
                 (half*.97, .051), (half, .112), (half, .185)]
        rows.append([V((x, y, sign*(outer-d))) for x, d in shape])
    for i, (a, b) in enumerate(zip(rows, rows[1:])):
        for j in range(len(a)-1):
            out = V((a[j].x*abs(a[j].x)**5, .1, sign*.5))
            g.face([a[j], a[j+1], b[j+1], b[j]], profile[i][3], out, True)
    for j in (0, -1):
        side = -1 if j == 0 else 1
        for i, (a, b) in enumerate(zip(rows, rows[1:])):
            low, high = a[j], b[j]
            g.face([low, high, high-X*side*.04, low-X*side*.04], profile[i][3], -Z*sign)
    for row, up in [(rows[0], -1), (rows[-1], 1)]:
        for j in range(1, len(row)-2):
            p, q = row[j], row[j+1]
            g.face([p, q, V((q.x, q.y, sign*(profile[0 if up < 0 else -1][2]-.192))),
                    V((p.x, p.y, sign*(profile[0 if up < 0 else -1][2]-.192)))],
                   profile[0 if up < 0 else -1][3], up*Y)


def grill(g, detail, lod):
    fascia(g, [(.188, .707, 1.965, bumper), (.219, .749, 2.026, bumper), (.288, .778, 2.069, bumper),
               (.40, .797, 2.084, bumper), (.43, .800, 2.091, white), (.485, .800, 2.093, molding),
               (.510, .801, 2.095, molding), (.536, .796, 2.083, molding), (.548, .789, 2.057, molding)])
    fascia(g, [(.538, .784, 2.024, molding), (.583, .773, 2.013, basket), (.617, .752, 2.003, molding),
               (.641, .727, 1.985, white), (.651, .71, 1.972, white)])
    box(detail, (0, .594, -2.012), (.932, .064, .029), basket, .008)
    for y in (.572, .593, .611):
        box(detail, (0, y, -2.029), (.924, .005, .013), bumper, .0018)
    for x in (-.435, -.328, -.213, -.10, .10, .213, .328, .435):
        box(detail, (x, .589, -2.026), (.011, .041, .009), molding, .002)
    box(detail, (0, .459, -2.098), (1.079, .081, .027), molding, .008)
    box(detail, (0, .460, -2.113), (.76, .057, .007), basket, .002)
    for x in (-.34, -.25, -.16, .16, .25, .34):
        box(detail, (x, .461, -2.117), (.009, .056, .008), bumper, .0017)
    plaque(detail, (0, .461, -2.119), .212, .040, (515, 4, 1020, 75), -Z)
    # Lower intake, stamped plate bracket, and a gently angled number plate.
    box(detail, (0, .322, -2.081), (.947, .115, .027), molding, .015)
    for x in (-.392, -.272, -.155, .155, .272, .392):
        box(detail, (x, .315, -2.100), (.011, .09, .012), basket, .001)
    box(detail, (0, .302, -2.101), (.350, .173, .026), molding, .006)
    plaque(detail, (0, .302, -2.116), .334, .162, (3, 3, 508, 253), -Z)
    for s, side_name in [(-1, 'L'), (1, 'R')]:
        box(detail, (s*.575, .461, -2.098), (.205, .077, .024), molding, .007)
        box(detail, (s*.575, .462, -2.112), (.172, .054, .013), marker, .005)
        if not lod:
            for i in range(-4, 5):
                box(detail, (s*.575+i*.016, .462, -2.1191), (.0018, .044, .0013), marker)
        # Koito corner indicators follow the wing curvature just above the black belt.
        for material, edge, offset in [(molding, 0., .008), (marker, .010, .011)]:
            zz = (-1.975+edge, -1.926, -1.793-edge)
            for z, nz in zip(zz, zz[1:]):
                low = .558+edge*.60
                high = .627-edge*.55
                detail.face([side_pt(s, z, low, offset), side_pt(s, nz, low, offset),
                             side_pt(s, nz, high, offset), side_pt(s, z, high, offset)], material, s*X)
        box(detail, (s*.447, .222, -2.04), (.066, .057, .055), molding, .006)
        box(detail, (s*.447, .207, -2.057), (.185, .107, .078), molding, .014)
        box(detail, (s*.447, .207, -2.098), (.151, .079, .011), fog, .005)
        for j in range(-3, 4):
            box(detail, (s*.447+j*.017, .207, -2.104), (.002, .065, .0018), fog)
        node('FogLamp_'+side_name, detail.parent, (s*.447, .207, -2.105))


def popups(shell, trim, lod):
    rot = Matrix.Rotation(math.radians(62), 3, 'X')
    for side, suffix in [(-1, 'L'), (1, 'R')]:
        pivot = V((side*.623, .694, -1.735))
        hinge = node('PopUp_'+suffix, shell, pivot)
        g = geo('Retracting Lamp '+suffix, hinge)
        normal = rot@Y
        # Sample the actual bonnet stamping for the cover. The 3 mm shut line is the
        # entire clearance; the mechanism and sealed beam are inside the same envelope.
        def lid(z, t): return rot@(wing(side, z, t)-pivot)
        rows = (-1.979, -1.955, -1.861, -1.739)
        cols = (.020, .24, .56, .79, .944)
        for z, zz in zip(rows, rows[1:]):
            for u, v in zip(cols, cols[1:]):
                p, q, r, s = lid(z, u), lid(z, v), lid(zz, v), lid(zz, u)
                g.face([p, q, r, s], white, normal, True)
                if z == rows[0]:
                    g.face([p, q, q-normal*.006, p-normal*.006], white, -Z)
            for t in (cols[0], cols[-1]):
                p, q = lid(z, t), lid(zz, t)
                g.face([p, q, q-normal*.006, p-normal*.006], white, side*X*(1 if t > .5 else -1))
        first, last = lid(rows[0], cols[0]), lid(rows[0], cols[-1])
        mid = (first+last)*.5
        width = abs(last.x-first.x)-.015
        top = min(first.y, last.y)
        bezel_y = top-.093
        bezel_z = mid.z-.002
        for t in (.065, .902):
            front, rear = lid(rows[0], t)-normal*.010, lid(rows[-1], t)-normal*.010
            foot = V((front.x, front.y-.166, front.z+.006))
            g.face([rear, front, foot, rear-normal*.035], bumper, side*X*(1 if t > .5 else -1))
        box(g, (mid.x, bezel_y, bezel_z), (width, .147, .018), molding, .008)
        box(g, (mid.x, bezel_y, bezel_z-.012), (width-.020, .134, .010), alloylip, .0045)
        center = V((mid.x, bezel_y, bezel_z-.018))
        half_w = (width-.030)*.5
        outline = curve_corners([center+V((x, y, 0)) for x, y in [(-half_w, -.060),
                                (half_w, -.060), (half_w, .060), (-half_w, .060)]], .014, 3)
        g.face(outline, head, -Z)
        for i in range(-5, 6):
            xx = i*half_w*.156
            y = .048 if abs(i) > 4 else .055
            tube(g, [center+V((xx-.002, -y, -.001)), center+V((xx, y*.12, -.0018)),
                 center+V((xx+.002, y, -.001))], .00086, flute, 4, ref=X)
        if not lod:
            for j in (-.034, -.013, .015, .036):
                tube(g, [center+V((-half_w*.86, j, -.001)), center+V((-.014, j+.003, -.002)),
                         center+V((half_w*.86, j, -.001))], .00083, flute, 4, ref=Y)
        node('Headlamp_'+suffix, hinge, center-Z*.003)
        # A tray follows the tapered nose in plan view so it cannot pierce the fender.
        for z, zz in zip((-1.982, -1.955, -1.862), (-1.955, -1.862, -1.735)):
            ai, ao, bo, bi = [wing(side, d, t) for d, t in [(z, .012), (z, .956), (zz, .956), (zz, .012)]]
            off = Y*.064
            trim.face([ai-off, ao-off, bo-off, bi-off], basket, Y)
            for p, q in ((ai, bi), (ao, bo)):
                trim.face([p-Y*.003, q-Y*.003, q-off, p-off], molding, Y)
            if z == -1.982:
                trim.face([ai-Y*.003, ao-Y*.003, ao-off, ai-off], molding, Z)
            if zz == -1.735:
                trim.face([bi-Y*.003, bo-Y*.003, bo-off, bi-off], molding, -Z)


def rear_end(g, trim, lod):
    # Closed 3-door liftback: continuous rear glass, below-window white stamping and licence recess.
    for side in (-1, 1):
        # Painted rails run down both sides of the hatch, leaving the broad white tail stamping intact.
        for t, u in zip((0, .20, .54, .86), (.20, .54, .86, 1)):
            def rail_end(f):
                z = 1.878*(1-f)+.969*f
                y = .835*(1-f)+1.281*f
                return cabin_side(side, z, y)
            g.face([canopy_point(side, t, True), canopy_point(side, u, True),
                   rail_end(u), rail_end(t)], white, (side*.4, 1, .7), True)
        for a, b in zip((0, .46, .73, .92), (.46, .73, .92, 1)):
            p, q = canopy_point(side*a, 0, True), canopy_point(side*b, 0, True)

            def back(k):
                return V((side*(.745*k), .796+.013*(1-k*k), 2.006+.013*(1-k*k)))
            g.face([p, q, back(b), back(a)], white, (0, .8, 1), True)
        g.face([canopy_point(side, 0, True), rail_end(0), side_pt(
            side, 2.004, .798), back(1)], white, (side*.3, 1, .7))
        # The solid rear-quarter shoulder runs under the moving-panel shut line.
        for z, zz in zip((1.61, 1.73, 1.86, 1.94), (1.73, 1.86, 1.94, 2.004)):
            def shoulder(d, u):
                ht = interp(d, HIP)
                side_point = side_pt(side, d, ht)
                inside_y = interp(d, [(1.61, .943), (1.73, .909), (1.86, .855), (2.004, .791)])
                inside = V((side*.670, greenhouse_height(inside_y), d))
                return side_point.lerp(inside, u)-Y*.002
            g.face([shoulder(z, 0), shoulder(z, 1), shoulder(zz, 1), shoulder(zz, 0)], white, Y, True)
        tube(trim, [canopy_point(side, 0, True)+V((side*.008, -.004, .004)),
             V((side*.731, .849, 1.931)), back(1)], .0031, seam, 5, ref=X)
    fascia(g, [(.222, .698, 1.97, bumper), (.249, .752, 2.026, bumper), (.351, .776, 2.077, bumper),
               (.435, .791, 2.088, white), (.488, .791, 2.094, molding), (.515, .791, 2.098, molding),
               (.547, .790, 2.083, bumper), (.554, .778, 2.061, white)], True)
    fascia(g, [(.546, .777, 2.011, molding), (.596, .776, 2.020, molding), (.715, .764, 2.016, molding),
               (.762, .753, 2.012, molding), (.795, .746, 2.007, white), (.800, .744, 2.003, white)], True)
    box(trim, (0, .655, 2.025), (.427, .184, .030), basket, .012)
    box(trim, (0, .648, 2.043), (.325, .149, .010), bumper, .004)
    plaque(trim, (0, .649, 2.050), .318, .150, (3, 3, 508, 253))
    plaque(trim, (0, .753, 2.021), .103, .018, (513, 80, 699, 150))
    for side in (-1, 1):
        box(trim, (side*.479, .664, 2.028), (.510, .160, .030), molding, .014)
        for a, b, top, low in [(.236, .328, tail, tail), (.332, .466, tail, clear), (.470, .606, tail, tail), (.61, .718, marker, marker)]:
            x = side*(a+b)/2
            box(trim, (x, .691, 2.044), (b-a, .088, .011), top, .003)
            box(trim, (x, .623, 2.044), (b-a, .039, .011), low, .002)
        for x in (.294, .447, .555, .668):
            if not lod:
                for j in range(-2, 3):
                    box(trim, (side*(x+j*.010), .69, 2.050), (.0015, .070, .0014), marker if x > .61 else tail)
        for material, edge, offset in [(molding, 0., .007), (marker, .010, .013)]:
            zz = (1.885+edge, 1.947, 2.004)
            for z, nz in zip(zz, zz[1:]):
                low, high = .598+edge, .743-edge
                trim.face([side_pt(side, z, low, offset), side_pt(side, nz, low, offset),
                           side_pt(side, nz, high, offset), side_pt(side, z, high, offset)], material, side*X)
            low, high = .598+edge, .743-edge
            face_x = .720+edge
            p, q = side_pt(side, 2.004, low, offset), side_pt(side, 2.004, high, offset)
            trim.face([p, V((side*face_x, low, 2.047+offset)),
                       V((side*face_x, high, 2.047+offset)), q], material, (side, 0, 1))
    # Raised metal trim lettering is applied directly to the sloping white hatch panel.
    normal = V((0, .76, .65)).normalized()
    plaque(trim, (-.496, .837, 1.938), .281, .033, (515, 154, 1020, 220), normal)
    plaque(trim, (.485, .838, 1.941), .219, .033, (514, 2, 1019, 77), normal)
    cyl(trim, (-.48, .213, 1.79), (-.48, .218, 2.094), .045, alloy, 18 if not lod else 12)
    cyl(trim, (-.48, .218, 2.092), (-.48, .218, 2.096), .035, basket, 18 if not lod else 12)


def wheel(s, name, hub_parent, lod):
    g = geo('Eight Spoke '+name, hub_parent)
    n = 24 if lod else 64
    def polar(a): return Y*math.cos(a)+Z*math.sin(a)

    def radial_ring(profile, material, textured=False):
        # Values along X are relative to the hub, positive is outboard on both sides.
        lengths = [0.]
        for a, b in zip(profile, profile[1:]):
            lengths.append(lengths[-1]+math.dist(a, b))
        for i, ((x1, r1), (x2, r2)) in enumerate(zip(profile, profile[1:])):
            for j in range(n):
                p, q = polar(TAU*j/n), polar(TAU*(j+1)/n)
                m = p*(x2-x1)+X*s*(r1-r2)
                uv = None
                if textured:
                    v, w = lengths[i]/lengths[-1], lengths[i+1]/lengths[-1]
                    uv = [(j/n, v), ((j+1)/n, v), ((j+1)/n, w), (j/n, w)]
                g.face([X*(s*x1)+p*r1, X*(s*x1)+q*r1, X*(s*x2)+q*r2, X*(s*x2)+p*r2],
                       material, m, True, uv)
    tyre_profile = [(-.087, .181), (-.096, .206), (-.102, .241), (-.099, .269), (-.087, .287),
                    (-.064, .294), (-.033, .295), (.033, .295), (.064, .294), (.087, .287), (.099, .269),
                    (.102, .241), (.096, .206), (.087, .181)]
    if lod:
        tyre_profile = [tyre_profile[i] for i in (0, 2, 4, 6, 7, 9, 11, 13)]
    radial_ring(tyre_profile, tire, True)
    lip = [(.078, .162), (.081, .171), (.089, .177), (.094, .181), (.094, .184), (.088, .188), (.079, .190)]
    radial_ring([lip[i] for i in (0, 2, 4, 6)] if lod else lip, alloylip)
    radial_ring([(-.082, .179), (-.082, .159), (.045, .152), (.070, .158), (.080, .166)], alloy)
    if not lod:
        radial_ring([(.098, .230), (.103, .232), (.103, .235), (.100, .238)], tire)
        radial_ring([(.096, .256), (.101, .259), (.101, .261), (.098, .263)], tread)
        for sh in (-1, 1):
            for j in range(54):
                a = TAU*j/54
                # Broken herringbone shoulders and axial cut grooves across the crown.
                def edge(x, r, f): return s*X*x+polar(f)*r
                q = [edge(sh*.016, .2955, a-.002), edge(sh*.061, .2945, a+.023), edge(sh*.083, .2892, a+.040),
                     edge(sh*.084, .2892, a+.053), edge(sh*.061, .2945, a+.039), edge(sh*.016, .2955, a+.010)]
                g.face(q, tread, polar(a), True)
        for t in (-.030, .030):
            radial_ring([(t-.0018, .2953), (t+.0018, .2953)], well)
    # Dark brake hardware is recessed behind the open spokes.
    cyl(g, -s*X*.010, s*X*.018, .140, alloy, 26 if lod else 40)
    cyl(g, s*X*.017, s*X*.021, .074, molding, 18)
    for j in range(8):
        a = TAU*j/8+.13
        def right(ang): return -Y*math.sin(ang)+Z*math.cos(ang)
        spokes = []
        for rad, half, depth, offset in [(.036, .020, .083, .0), (.058, .023, .079, .005), (.100, .015, .065, .012),
                                         (.142, .014, .059, .012), (.165, .020, .068, .004)]:
            d = polar(a+offset)
            tangent = right(a+offset)
            center = d*rad+s*X*depth
            spokes.append([center-tangent*half-s*X*.012, center-tangent*half*.83+s*X*.002,
                           center+s*X*.009, center+tangent*half*.83+s*X*.002, center+tangent*half-s*X*.012])
        for k in range(len(spokes)-1):
            for m in range(4):
                g.face([spokes[k][m], spokes[k][m+1], spokes[k+1][m+1], spokes[k+1][m]], alloy, s*X, True)
        for m in (0, 4):
            for k in range(4):
                p, q = spokes[k][m], spokes[k+1][m]
                g.face([p, q, q-s*X*.013, p-s*X*.013], alloy, right(a)*(1 if m else -1))
    cyl(g, s*X*.060, s*X*.087, .050, alloy, 24)
    cyl(g, s*X*.086, s*X*.091, .029, molding, 18)
    cyl(g, s*X*.092, s*X*.094, .014, alloylip, 12)
    for k in range(4):
        p = polar(TAU*k/4+math.pi/4)*.052
        cyl(g, p+s*X*.079, p+s*X*.093, .0085, steel, 6)
    p = polar(2.27)*.167
    cyl(g, p+s*X*.079, p+s*X*.099, .004, molding, 7)


def seat(g, s, lod):
    cx = s*.357
    box(g, (cx, .435, .244), (.502, .132, .54), interior, .052)
    box(g, (cx, .489, .222), (.338, .077, .419), velour, .033)
    # Pressed side bolsters cant forward at the bottom and free the carpet between seats.
    tilt = Matrix.Rotation(math.radians(14), 3, 'X')
    axes = tuple(tilt@k for k in (X, Y, Z))
    for sh in (-1, 1):
        box(g, (cx+sh*.205, .513, .232), (.090, .103, .435), interior, .041)
        box(g, (cx+sh*.192, .719, .445), (.098, .404, .119), interior, .037, axes)
    box(g, (cx, .721, .448), (.350, .452, .098), velour, .044, axes)
    box(g, (cx, .998, .5), (.239, .13, .10), interior, .044, axes)
    for x in (-.061, .061):
        cyl(g, (cx+x, .926, .501), (cx+x, .975, .51), .006, steel, 8)
    if not lod:
        for idx in range(8):
            y = .55+idx*.043
            z = .389+(y-.55)*.246
            tube(g, [(cx-.157, y, z), (cx, y-.004, z-.005), (cx+.157, y, z)], .0023, interior, 5, ref=Z)


def wheel_rim(g, c, radius, thickness, material, sample, cross, basis=None):
    basis = basis or Matrix.Identity(3)
    c = V(c)
    points = [c+basis@(X*(math.cos(TAU*j/sample)*radius)+Y*(math.sin(TAU*j/sample)*radius)) for j in range(sample)]
    tube(g, points, thickness, material, cross, True, ref=basis@Z)


def steering_shape(g, radius=.170, full=True):
    # Period three-spoke wheel with the broad, padded Toyota horn centre.
    wheel_rim(g, (0, 0, 0), radius, .0145 if full else .011, molding, 72 if full else 32, 10 if full else 6)
    for angle in (8, 172, 270):
        a = math.radians(angle)
        n = X*math.cos(a)+Y*math.sin(a)
        tangent = -X*math.sin(a)+Y*math.cos(a)
        poly = [n*.03-tangent*.023+Z*.005, n*.12-tangent*.015-Z*.008,
                n*(radius-.005)-tangent*.013-Z*.002, n*(radius-.005)+tangent*.013-Z*.002,
                n*.12+tangent*.015-Z*.008, n*.03+tangent*.023+Z*.005]
        prism(g, poly, Z*.012, interior)
    box(g, (0, 0, .020), (.144, .061, .044), molding, .014)
    if full:
        plaque(g, (0, 0, .044), .091, .035, (704, 818, 1019, 1018))


def visible_interior(g, shell, lod):
    box(g, (0, .352, .15), (1.32, .10, 2.85), well, .035)
    box(g, (0, .776, -.605), (1.435, .088, .427), vinyl, .036)
    box(g, (.350, .816, -.479), (.456, .126, .22), vinyl, .044)
    if not lod:
        plaque(g, (.35, .819, -.365), .324, .088, (4, 346, 504, 796))
    visualwheel = node('Cabin Wheel', shell, (.353, .715, -.304), Matrix.Rotation(math.radians(-14), 3, 'X'))
    steering_shape(geo('Exterior Steering Wheel', visualwheel), .161, False)
    for s in (-1, 1):
        seat(g, s, lod)
        box(g, (s*.713, .641, .247), (.046, .267, 1.24), interior, .022)
    box(g, (0, .508, 1.035), (1.27, .133, .374), velour, .043)
    box(g, (0, .725, 1.229), (1.25, .343, .094), interior, .04, (X, Y*.97+Z*.23, Z*.97-Y*.23))
    box(g, (0, .804, 1.534), (1.345, .053, .52), vinyl, .018)
    box(g, (0, .478, .255), (.168, .186, .571), vinyl, .03)
    cyl(g, (0, .541, -.002), (0, .655, -.043), .015, molding, 9)
    box(g, (0, .657, -.044), (.044, .052, .046), molding, .013)


def exterior(lod=False):
    root = node('AE86 Race' if lod else 'AE86 GT APEX')
    shell = node('Shell', root)
    body = geo('Stamped Body and Bumpers', shell)
    detail = geo('Exterior Fittings', shell)
    glazing = geo('Cabin Glass', shell)
    cabin = geo('Factory Interior', shell)
    body_sides(body, detail, lod)
    roof(body)
    for side in (-1, 1):
        cabin_skin(body, detail, glazing, side, lod)
        outer_mirrors(detail, side)
    for rear in (False, True):
        glass_panel(body, detail, glazing, rear, lod)
    front_deck(body, detail)
    grill(body, detail, lod)
    popups(shell, detail, lod)
    rear_end(body, detail, lod)
    visible_interior(cabin, shell, lod)
    for s, lr in [(-1, 'L'), (1, 'R')]:
        for z, fr in zip(AXLES, ('F', 'R')):
            corner = fr+lr
            steer = node('Steer_'+corner, root, (s*.682, HUB, z))
            wheel_node = node('Wheel_'+corner, steer)
            wheel(s, corner, wheel_node, lod)


def live_mirror(root, name, at, direction, width, height):
    at = V(at)
    target = V(direction).normalized()
    n = (target-at.normalized()).normalized()
    base = basis_from_normal(n)
    rig = node(name+' Housing', root, at, base)
    shell = geo(name+' Bezel', rig)
    # Local +Z points at the driver's seat. UV 0,0 is the lower left corner when seen from the seat.
    if name == 'MirrorCenter':
        outline = [(-.50, -.43), (-.46, -.50), (.46, -.50), (.50, -.41),
                   (.49, .39), (.44, .50), (-.44, .50), (-.50, .40)]
    elif name == 'MirrorLeft':
        outline = [(-.49, -.40), (-.34, -.50), (.46, -.41), (.50, .26), (.37, .50), (-.43, .44), (-.50, .32)]
    else:
        outline = [(-x, y) for x, y in [(-.49, -.40), (-.34, -.50), (.46, -.41),
                                        (.50, .26), (.37, .50), (-.43, .44), (-.50, .32)]]
    pts = curve_corners([(x*width, y*height, 0) for x, y in outline], .007, 3)
    outer = [V((p.x*1.09, p.y*1.17, -.005)) for p in pts]
    back = [V((p.x*.91, p.y*.87, -.037 if name == 'MirrorCenter' else -.065)) for p in outer]
    for i, p in enumerate(pts):
        j = (i+1) % len(pts)
        shell.face([p, pts[j], outer[j], outer[i]], molding, Z)
        shell.face([outer[i], outer[j], back[j], back[i]], bumper, outer[i])
    shell.face(back, molding, -Z)
    surf = geo(name, rig)
    left, right = min(p.x for p in pts), max(p.x for p in pts)
    lower, upper = min(p.y for p in pts), max(p.y for p in pts)
    surf.face(pts, mirror, Z, uv=[((p.x-left)/(right-left), (p.y-lower)/(upper-lower)) for p in pts])
    return at


def windshield_frame(g, roofg, header_drop):
    # Cabin coordinates are eye-relative, as required by the camera-mounted instrument rig.
    # Both A pillars bound the forward glass while leaving visible side openings on a 4:3 display.
    lower = [V((-.915, -.244, -1.035)), V((.670, -.222, -.924))]
    upper = [V((-.473, .274, -.590)) - header_drop, V((.447, .278, -.561)) - header_drop]
    for left_or_right, (a, b) in enumerate(zip(lower, upper)):
        s = -1 if left_or_right == 0 else 1
        w = .027
        pts = [a+X*s*.04-Y*.03, a-X*s*.036, a.lerp(b, .52)-s*X*w,
               b-s*X*.019, b+s*X*.035+Y*.014, a.lerp(b, .51)+s*X*.029]
        prism(g, pts, Z*.029, lining)
        tube(g, [a-s*.034*X, a.lerp(b, .53)-s*.029*X, b-s*.022*X], .008, molding, 6, ref=Z)
        # Door top, quarter glass shoe and corner weather strip.
        tube(g, [a+X*s*.025, a+V((.26*s, -.02, .33)), a+V((.44*s, -.075, .58))], .013, molding, 7)
        tube(g, [b+Y*.009, b+V((.23*s, .035, .166)), b+V((.38*s, .04, .38))], .022, lining, 7)
        tube(g, [a+Y*.012, a+V((s*.095, .032, .12)), a+V((s*.125, .011, .15))], .014, molding, 6)
    pts = [upper[0]-X*.055, upper[0]+Y*.014+Z*.055, V((-.37, .302, -.53)) - header_drop, V((.25, .298, -.525)) - header_drop,
           upper[1]+Y*.017, upper[1]+X*.070, upper[1]+V((.23, .055, .43)), upper[0]+V((-.40, .06, .43))]
    prism(roofg, pts, Y*.040, lining)
    roof_lip = [upper[0]+X*.003, V((-.29, .277, -.592)) - header_drop, V((.13, .275, -.584)) - header_drop, upper[1]-X*.003]
    top = [p+Y*.039+Z*.009 for p in roof_lip]
    for a, b, aa, bb in zip(roof_lip, roof_lip[1:], top, top[1:]):
        g.face([a, b, bb, aa], vinyl, (0, -1, 1))
    tube(g, roof_lip, .009, molding, 7, ref=Z)
    # A closed laminated windshield, optically almost clear; the real track remains visible.
    film = mat('AE86 Clear Cabin Windshield', 'b5d7dc', .25, .00, .022)
    glassg = geo('Interior Windshield', g.parent)
    glassg.face([lower[0], lower[1], upper[1], upper[0]], film, (0, -.4, 1))
    return lower, upper


def gauge_needle(root, name, center, radius, rotation):
    pivot = node(name, root, center, rotation)
    target = geo(name+' Pointer', pivot)
    angle = math.radians(210)
    n = X*math.cos(angle)+Y*math.sin(angle)
    t = V((-n.y, n.x, 0))
    tip = n*(radius*.89)+Z*.003
    base = -n*(radius*.20)
    target.face([base-t*.0022, n*(radius*.22)-t*.0023, tip, n*(radius*.22)+t*.0023, base+t*.0022], needle_paint, Z)
    cyl(target, Z*.002, Z*.006, .006, molding, 14)


def cabin_dashboard(g, root):
    # The longitudinal section reproduces the folded, trapezoidal early GT-Apex dashboard.
    spans = [(-1.22, -.047), (-.90, -.024), (-.55, -.006), (0, 0), (.39, .006), (.72, -.018)]
    profile = [(-1.02, -.264), (-.919, -.195), (-.749, -.163), (-.639, -.168), (-.586, -.182),
               (-.575, -.216), (-.587, -.27), (-.600, -.37), (-.689, -.446), (-.946, -.403)]
    for (x, e), (xx, ee) in zip(spans, spans[1:]):
        for i, ((z, y), (zz, yy)) in enumerate(zip(profile, profile[1:])):
            g.face([(x, y+e, z), (xx, y+ee, z), (xx, yy+ee, zz), (x, yy+e, zz)],
                   vinyl if i < 6 else interior, (0, .4, 1), i in (1, 2, 3, 4))
    # Demister slots and transverse crash-pad reveal.
    for s in (-1, 1):
        for i in range(9):
            x = s*.34+i*.023
            box(g, (x, -.184, -.861), (.013, .004, .045), basket, .0015)
    tube(g, [(-1.03, -.232, -.574), (-.57, -.208, -.572),
         (-.18, -.204, -.571), (.60, -.209, -.574)], .004, molding, 6, ref=Z)
    # Padded instrument hood; the underside is recessed around the actual gauges.
    ry = Matrix.Rotation(math.radians(-7), 3, 'X')
    cp = V((.151, -.169, -.566))
    def A(x, y, z): return cp+ry@V((x, y, z))
    outer = [(-.219, -.064), (.217, -.064), (.221, .047), (.201, .066), (-.188, .067), (-.218, .05)]
    inner = [(-.205, -.054), (.204, -.054), (.206, .038), (.194, .052), (-.182, .053), (-.205, .04)]
    face = [A(x, y, .021) for x, y in outer]
    inside = [A(x, y, .015) for x, y in inner]
    back = [A(x*.95, y-.018, -.12) for x, y in outer]
    for i in range(6):
        j = (i+1) % 6
        g.face([face[i], face[j], inside[j], inside[i]], molding, Z)
        g.face([face[i], face[j], back[j], back[i]], vinyl, face[i]-cp)
    g.face([A(x, y, .003) for x, y in inner], basket, Z)
    for x, rect, needle in [(-.083, (3, 326, 495, 811), 'TachNeedle'), (.061, (514, 326, 1011, 811), 'SpeedNeedle')]:
        r = .061
        # Atlas gauge circles retain the crisp printed tick marks at both window aspects.
        corners = [A(x+u*r, .001+v*r, .006) for u, v in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
        uv_stamp(g, corners, rect, instruments, Z)
        # Match the center of the atlas circle exactly after the crop.
        gauge_needle(root, needle, A(x, .0008, .010), .052, ry)
    for x in (.154, .171):
        box(g, A(x, -.020, .010), (.012, .047, .005), molding, .002)
        for j in range(5):
            box(g, A(x, -.003-j*.007, .014), (.009, .002, .002), dial_ink)
    # The game writes the speed above the right-hand auxiliary gauges, clear of the HUD.
    display_center = A(.151, .027, .029)
    box(g, display_center, (.082, .034, .009), molding, .003, tuple(ry@v for v in (X, Y, Z)))
    node('SpeedDisplay', root, display_center+ry@Z*.006, ry)
    # Left-side centre stack: vents, three sliding HVAC controls, analog FM scale and cassette door.
    for cx, width in [(-.215, .155), (-.383, .155), (.500, .123)]:
        box(g, (cx, -.241, -.566), (width, .073, .032), molding, .009)
        for j in range(4):
            box(g, (cx, -.262+j*.014, -.545), (width-.017, .004, .012), bumper, .001)
        box(g, (cx+.019, -.24, -.54), (.007, .050, .009), interior, .002)
    box(g, (-.297, -.338, -.580), (.279, .119, .038), molding, .007)
    for j in range(3):
        cy = -.306-j*.031
        plaque(g, (-.303, cy, -.559), .192, .020, (3, 858+j*43, 698, 895+j*43), Z, instruments)
        box(g, (-.339+j*.035, cy-.006, -.551), (.027, .011, .011), steel, .002)
    box(g, (-.294, -.445, -.596), (.287, .081, .039), vinyl, .005)
    plaque(g, (-.3, -.425, -.574), .171, .027, (3, 816, 698, 855), Z, instruments)
    box(g, (-.294, -.458, -.573), (.136, .013, .003), basket)
    for xx in (-.41, -.178):
        cyl(g, (xx, -.439, -.577), (xx, -.439, -.563), .016, molding, 16)
    # Passenger glovebox reveal and the pressed door pull on the driver's side.
    tube(g, [(-.98, -.268, -.589), (-.89, -.320, -.583), (-.51, -.32, -.583), (-.494, -.275, -.579)], .0033, molding, 6)
    box(g, (-.682, -.278, -.573), (.071, .014, .009), molding, .002)


def cockpit():
    root = node('AE86 Right Hand Drive')
    dash = geo('GT APEX Cockpit', root)
    trim = geo('Cabin Weatherstrips and Header', root)
    ceiling = geo('Closed Roof Liner', root)
    # Follow the exterior windscreen header at its center, keeping the driver's eye as the cabin origin.
    header_drop = Y * (1.320 - greenhouse_height(1.320))
    windshield_frame(trim, ceiling, header_drop)
    cabin_dashboard(dash, root)
    # Deep side door tops and sill pads surround both mirrors.
    for s in (-1, 1):
        near = V((s*(.72 if s > 0 else 1.01), -.265, -.91))
        far = near+V((s*.235, -.057, .56))
        a, b = near+V((0, -.046, .0)), far+V((0, -.067, .0))
        trim.face([near, far, b, a], interior, (0, .45, 1))
        tube(trim, [near, near.lerp(far, .55)+Y*.005, far], .017, vinyl, 8, ref=Z)
    cabin_wheel = node('SteeringWheel', root, (.14, -.342, -.446), Matrix.Rotation(math.radians(-16), 3, 'X'))
    steering_shape(geo('Leather Rim and Horn', cabin_wheel))
    cyl(dash, (.143, -.34, -.47), (.138, -.299, -.604), .047, molding, 18)
    for x, s in [(.037, -1), (.251, 1)]:
        base = V((.14+s*.034, -.302, -.534))
        top = V((x, -.281, -.525))
        tube(dash, [base, top, top+X*s*.034], .007, molding, 7)
        box(dash, top+X*s*.030, (.043, .020, .021), bumper, .006)
    # Hood is seen only in the bottom edge of the windscreen.
    h = geo('Visible Bonnet', root)
    hood_rows = [(-1.05, -.267, .76), (-1.35, -.282, .75), (-1.72, -.334, .716), (-2.13, -.382, .69)]
    for a, b in zip(hood_rows, hood_rows[1:]):
        for u, v in zip((-1, -.83, -.4, 0, .4, .83), (-.83, -.4, 0, .4, .83, 1)):
            def pt(row, k):
                z, y, w = row
                return V((-.325+w*k, y-.013*k*k, z))
            h.face([pt(a, u), pt(a, v), pt(b, v), pt(b, u)], hood, Y, True)
    for k in (-.76, .76):
        tube(h, [V((-.325+w*k, y-.013*k*k+.002, z)) for z, y, w in hood_rows], .0021, seam, 5, ref=X)
    # Inward-seated optics put both side mirrors within the game's 98° minimum horizontal view.
    cm = live_mirror(root, 'MirrorCenter', (-.255, .187, -.742), (0, -.070, 1), .225, .062)
    lm = live_mirror(root, 'MirrorLeft', (-1.007, -.106, -.986), (-.40, -.095, 1), .167, .086)
    rm = live_mirror(root, 'MirrorRight', (.693, -.092, -.718), (.43, -.087, 1), .144, .077)
    tube(trim, [V((-.206, .302, -.577)) - header_drop, V((-.234, .281, -.674)) - header_drop*.60,
         (-.245, .222, -.743), cm+V((0, .028, -.031))], .011, molding, 8)
    for m, s in [(lm, -1), (rm, 1)]:
        p = m+V((-.086*s, -.046, .016))
        tube(trim, [p+V((-.045*s, -.057, .035)), p, m+V((-.027*s, -.022, -.024))], .014, molding, 8)
    # Low pale bezels for the two sun visors make the cabin roof visible without blocking the road.
    for x, w in [(-.34, .237), (.292, .250)]:
        box(ceiling, V((x, .304, -.548)) - header_drop, (w, .026, .074), lining, .012)


def set_view():
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            space = area.spaces.active
            space.region_3d.view_rotation = (V((0, 0, .60))-V((4.4, 6.7, 2.72))).to_track_quat('-Z', 'Y')
            space.region_3d.view_distance = 6.1
            space.region_3d.view_location = V((0, 0, .60))
            space.shading.type = 'MATERIAL'


def write(kind):
    reset()
    if kind == 'cockpit':
        cockpit()
    else:
        exterior(kind == 'body_race')
    wheel_meshes = {}
    for batch in batches.values():
        ob = batch.finish()
        if ob is not None and batch.name.startswith('Eight Spoke'):
            side = batch.name[-1]
            if side in wheel_meshes:
                original = ob.data
                ob.data = wheel_meshes[side]
                bpy.data.meshes.remove(original)
            else:
                wheel_meshes[side] = ob.data
    bpy.context.view_layer.update()
    set_view()
    bpy.ops.file.pack_all()
    # Retain each editable level with its original mesh groups, matrices and packed print.
    bpy.context.preferences.filepaths.save_version = 0
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.name = {'body': 'GT APEX Showroom', 'body_race': 'GT APEX Racing LOD', 'cockpit': 'Right Hand Drive'}[kind]
    source = {'body': 'Trueno AE86', 'body_race': 'Trueno AE86 Race', 'cockpit': 'Trueno AE86 Cockpit'}[kind]
    bpy.ops.wm.save_as_mainfile(filepath=str(SRC/(source+'.blend')), compress=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(kind+'.glb')), export_format='GLB',
                              export_yup=True, export_texcoords=True, export_normals=True,
                              export_materials='EXPORT', export_animations=False, export_cameras=False,
                              export_lights=False, export_extras=False, export_image_format='AUTO')
    print('EXPORTED', kind, flush=True)


if __name__ == '__main__':
    choices = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['body', 'body_race', 'cockpit']
    for choice in choices:
        if choice not in ('body', 'body_race', 'cockpit'):
            raise ValueError(choice)
        write(choice)
