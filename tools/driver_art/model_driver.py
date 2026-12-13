"""Build the Dusk Ridge driver's editable Blender scene and game mesh.
Run with Blender 4.5: blender -b -P tools/driver_art/model_driver.py
Geometry is authored in metres in car axes (right, up, aft).
"""
from math import cos, sin, pi, radians
from pathlib import Path
import bpy
from mathutils import Vector, Matrix

ROOT = Path(__file__).resolve().parents[2]
TAU = 2 * pi
X, Y, Z = (Vector(v) for v in [(1, 0, 0), (0, 1, 0), (0, 0, 1)])
V = Vector
NAVY, INK, STEEL = "36586a", "202b32", "a0aca9"
TEAL, LIGHT, RUST = "51868a", "eee8d5", "e8794c"
STITCH, CHARCOAL = "b3b5a5", "283037"
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, rough, metal=0, coat=0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Metallic'].default_value = metal
    bsdf.inputs['Coat Weight'].default_value = coat
    bsdf.inputs['Coat Roughness'].default_value = .22
    ink = mat.node_tree.nodes.new('ShaderNodeVertexColor')
    ink.layer_name = 'Pigment'
    mat.node_tree.links.new(ink.outputs['Color'], bsdf.inputs['Base Color'])
    return mat


FABRIC = material('Nomex weave and suede', .83)
LEATHER = material('Nappa and soft rubber', .53)
PAINT = material('Pearl shell lacquer', .28, .17, .36)
LENS = material('Smoke iridium visor', .19, .63, .42)
METAL = material('Brushed hardware', .32, .72)
MATERIALS = [FABRIC, LEATHER, PAINT, LENS, METAL]


def tactile_surface(mat, name, suede):
    # Bake periodic woven yarn / leather grain to the glTF normal channel.
    size = 128
    def height(x, y):
        a, b = TAU*x/size, TAU*y/size
        if suede:
            return (.39*sin(9*a+1.3*sin(8*b)) + .17*sin(15*b+2.1*sin(5*a))
                    + .19*cos(23*a+17*b))
        warp = cos(8*a+.44*sin(6*b))
        weft = cos(6*b+.40*sin(8*a))
        return warp*(.52+.26*weft) + weft*(.50-.26*warp) + .095*sin(24*a+12*b)
    rgba = []
    for y in range(size):
        for x in range(size):
            n = V((height(x-1,y)-height(x+1,y), height(x,y-1)-height(x,y+1), 1.50)).normalized()
            rgba.extend([.5+.5*n.x,.5+.5*n.y,.5+.5*n.z,1.0])
    image = bpy.data.images.new(name,width=size,height=size,alpha=False)
    image.colorspace_settings.name = 'Non-Color'
    image.pixels.foreach_set(rgba)
    image.pack()
    tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image = image
    norm = mat.node_tree.nodes.new('ShaderNodeNormalMap')
    norm.inputs['Strength'].default_value = .34 if suede else .49
    links = mat.node_tree.links
    links.new(tex.outputs['Color'], norm.inputs['Color'])
    links.new(norm.outputs['Normal'], mat.node_tree.nodes.get('Principled BSDF').inputs['Normal'])


tactile_surface(FABRIC, 'Ridge crossweave', False)
tactile_surface(LEATHER, 'Ridge glove grain', True)


def rgb(hexval):
    return tuple(int(hexval[i:i+2], 16) / 255 for i in (0, 2, 4)) + (1,)


class Part:
    def __init__(self, name, side=1):
        self.name, self.side = name, side
        self.points, self.faces, self.inks, self.uvs = [], [], [], []

    def grid(self, rows, color, mat=FABRIC, wrap=True, caps=False, flip=False):
        start = len(self.points)
        n = len(rows[0])
        for row in rows:
            self.points.extend(row)
        def face(indices, tint):
            order = tuple(reversed(indices)) if flip else tuple(indices)
            self.faces.append(order)
            self.inks.append((mat, tint))
            # A metre-space projection gives cloth and hide consistent grain scale.
            pts = [V(self.points[i]) for i in order]
            normal = (pts[1]-pts[0]).cross(pts[2]-pts[0])
            major = max(range(3), key=lambda axis: abs(normal[axis]))
            a, b = [(2, 1), (0, 2), (0, 1)][major]
            self.uvs.append([(v[a]*22.0, v[b]*22.0) for v in pts])
        for k in range(len(rows) - 1):
            for j in range(n if wrap else n - 1):
                a = start + k*n + j
                b = start + k*n + (j+1) % n
                face((a, a+n, b+n, b), color(k,j) if callable(color) else color)
        if caps:
            face(tuple(start+i for i in range(n)), color(0,0) if callable(color) else color)
            face(tuple(start+(len(rows)-1)*n+i for i in reversed(range(n))),
                 color(len(rows)-2,0) if callable(color) else color)

    def finish(self):
        # Map Y-up coordinates to Blender Z-up. Mirror left gloves in geometry
        # so both glTF instances retain normal winding and positive scale.
        vertices = [(self.side*p[0], -p[2], p[1]) for p in self.points]
        mesh = bpy.data.meshes.new(self.name)
        faces = self.faces if self.side > 0 else [f[::-1] for f in self.faces]
        mesh.from_pydata(vertices, [], faces)
        mesh.update()
        used = [m for m in MATERIALS if any(item[0] == m for item in self.inks)]
        for mat in used:
            mesh.materials.append(mat)
        color = mesh.color_attributes.new(name='Pigment', type='BYTE_COLOR', domain='CORNER')
        uv = mesh.uv_layers.new(name='Material grain')
        palette = {}
        for poly, (mat, tint), points in zip(mesh.polygons, self.inks, self.uvs):
            for i, coord in zip(poly.loop_indices, points if self.side > 0 else reversed(points)):
                uv.data[i].uv = coord
            poly.material_index = used.index(mat)
            poly.use_smooth = len(poly.vertices) <= 4
            if tint not in palette:
                palette[tint] = rgb(tint)
            for i in poly.loop_indices:
                color.data[i].color_srgb = palette[tint]
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def loft(p, rings, color, mat=FABRIC, n=32):
    # Each ring is height, horizontal radius, fore/aft radius, centre x and z.
    rows = [[(cx+rx*cos(j*TAU/n), h, cz+rz*sin(j*TAU/n)) for j in range(n)]
            for h, rx, rz, cx, cz in rings]
    p.grid(rows, color, mat, caps=True)


def tube(p, points, radii, color, mat=FABRIC, n=9, ref=(0, 0, 1), oval=1.0):
    points = [V(v) for v in points]
    rows = []
    for i, center in enumerate(points):
        d = (points[min(len(points)-1, i+1)] - points[max(0,i-1)]).normalized()
        axis = V(ref) - d * d.dot(V(ref))
        if axis.length < .01:
            axis = X - d*d.x
        a = axis.normalized()
        b = a.cross(d).normalized()
        radius = radii[i] if isinstance(radii,(list,tuple)) else radii
        rows.append([center + radius*(a*cos(TAU*j/n)*oval + b*sin(TAU*j/n)) for j in range(n)])
    p.grid(rows, color, mat, caps=True)


def oval(p, center, dims, color, mat=FABRIC, n=18, rings=10):
    cx, cy, cz = center
    rx, ry, rz = dims
    loft(p, [(cy+ry*sin(a), rx*max(.012,cos(a)), rz*max(.012,cos(a)), cx, cz)
             for a in [-pi/2 + pi*i/rings for i in range(rings+1)]], color, mat, n)


def strip(p, left, right, color, mat=FABRIC):
    p.grid([[V(a), V(b)] for a,b in zip(left,right)], color, mat, wrap=False)


def piping(p, line, radius=.0017, color=STITCH):
    tube(p, line, radius, color, FABRIC, 6)


def ridge_mark(p, pos, sx, sy, scale):
    # Twin peaks, embroidered onto both gauntlets and the chest.
    c = V(pos)
    for dx, width in [(-.42, .93), (.16, .62)]:
        pts = [c+sx*((dx+x*width)*scale)+sy*(y*scale) for x,y in [(-.53,-.23),(0,.39),(.50,-.23)]]
        strip(p, pts, [v+sy*scale*.18 for v in pts], LIGHT)


def glove(side):
    p = Part('Glove_' + ('R' if side > 0 else 'L'), side)
    loft(p, [(-.071,.021,.016,.017,.058),(-.053,.028,.019,.016,.046),
             (-.033,.035,.021,.015,.037),(-.008,.039,.022,.015,.033),
             (.019,.038,.021,.015,.031),(.035,.030,.018,.014,.030),
             (.043,.020,.013,.014,.029)], NAVY, LEATHER, 28)
    # Four separate curling, tapered fingers return around the far face of the rim.
    for i, (h,r,length) in enumerate([(.032,.0102,1.0),(.012,.0105,1.04),
                                       (-.008,.0098,.99),(-.027,.0087,.86)]):
        path = [(0,h,.044),(.016,h+.002,.044),(.030,h+.002,.037),
                (.040,h+.001,.025),(.042,h,.010),(.035,h-.001,-.006),
                (.022,h,-.017),(.007,h+.001,-.021),(-.004,h+.002,-.017),
                (-.009,h+.003,-.008)]
        path = [(x*length,y,z) for x,y,z in path]
        tube(p, path, [r*f for f in (.77,1,1.02,1,.94,.87,.84,.82,.71,.35)],
             lambda row,j: TEAL if row < 3 else CHARCOAL, LEATHER, 12, (0,1,0), .92)
        # Articulated knuckle cap, contrasting welt and leather finger crease.
        oval(p,(.018,h+.001,.048),(.014,.0074,.0046), "779090", LEATHER, 14, 6)
        strip(p,[(.001,h+.002,.049),(.010,h+.003,.052),(.019,h+.003,.053)],
              [(.002,h+.005,.049),(.010,h+.006,.052),(.019,h+.0055,.053)],"e0dac6",LEATHER)
        piping(p,[(.027,h+r*.69,.041),(.034,h+r*.69,.034),(.039*length,h+r*.64,.024)],
               .0009,"bab8a2")
    thumb = [(-.004,-.043,.048),(-.014,-.031,.044),(-.026,-.014,.042),
             (-.028,.007,.039),(-.025,.023,.033),(-.018,.036,.022),(-.012,.044,.008),
             (-.008,.045,-.004)]
    tube(p,thumb,[.017,.017,.015,.014,.013,.012,.010,.004],TEAL,LEATHER,14)
    piping(p,[(-.019,-.027,.055),(-.030,-.012,.053),(-.032,.007,.048),(-.029,.022,.043)],.0011)
    # The cuff follows the wrist toward the elbow. Raised ribs surround its mouth.
    tube(p,[(.016,-.039,.042),(.016,-.051,.054),(.015,-.063,.069),(.013,-.079,.089)],
         [.030,.029,.034,.039], NAVY, FABRIC, 28,(1,0,0),1.05)
    tube(p,[(.014,-.065,.071),(.013,-.074,.082)], [.035,.038],RUST,FABRIC,28,(1,0,0),1.06)
    tube(p,[(.013,-.076,.085),(.012,-.081,.092)], [.039,.040],"294351",LEATHER,28,(1,0,0),1.05)
    strip(p,[(-.016,-.032,.051),(-.018,-.009,.049),(-.018,.012,.049)],
          [(-.010,-.031,.055),(-.012,-.008,.052),(-.013,.014,.051)],RUST)
    # An ivory leather reinforcement and double topstitch on the back of the hand.
    strip(p,[(-.007,-.043,.057),(-.011,-.030,.055),(-.012,-.018,.055),(-.006,-.008,.056)],
          [(.005,-.038,.061),(.015,-.030,.057),(.020,-.020,.056),(.014,-.010,.056)],'c4d0bf',LEATHER)
    piping(p,[(-.009,-.037,.056),(-.012,-.026,.056),(-.010,-.016,.056)],.00085,TEAL)
    ridge_mark(p,(.009,-.023,.061),X,Y,.015)
    for y in [-.032,-.025,-.018]:
        for x in [.022,.028,.034]:
            oval(p,(x,y,.052-(x-.02)*.35),(.00145,.0016,.0007),INK,LEATHER,8,4)
    return p.finish()


def sleeve(name, side, fore):
    p = Part(name+'_'+('R' if side>0 else 'L'),side)
    # Normalized rest segments point along +Y; their length is set by the elbow solve.
    profile = ([(0,.052,.049),(.025,.057,.054),(.064,.053,.052),(.097,.056,.052),
                (.153,.049,.046),(.204,.042,.041),(.246,.039,.038),(.273,.034,.033)]
               if fore else [(-.020,.055,.055),(.006,.077,.072),(.037,.079,.074),
                             (.088,.072,.067),(.151,.062,.060),(.211,.054,.052),(.263,.052,.051)])
    def color(k,j):
        a=j*TAU/28
        if fore and k == len(profile)-3: return "35434a"
        if cos(a)>.66: return TEAL
        return NAVY
    loft(p,[(h,rx,rz,0,0) for h,rx,rz in profile],color,FABRIC,28)
    def line(angle, span=profile):
        return [(rx*cos(angle)*1.014,h,rz*sin(angle)*1.014) for h,rx,rz in span]
    piping(p,line(-.82),.0024,RUST)
    piping(p,line(-.95),.00115,STITCH)
    if not fore:
        strip(p,line(-.49,profile[2:5]),line(.02,profile[2:5]),LIGHT)
    else:
        for h,r in [(.208,.041),(.223,.040),(.237,.039)]:
            loft(p,[(h,r*1.015,r,0,0),(h+.003,r*1.02,r,0,0)],"43515a",LEATHER,24)
    return p.finish()


# Helmet section: height, half-width, forward reach, rear reach. The projecting
# chin bar and the flatter lower sidewalls are shaped separately from the crown.
SHELL = [(-.140,.070,.104,.062),(-.126,.099,.144,.085),(-.104,.114,.148,.104),
         (-.073,.124,.139,.123),(-.044,.129,.135,.136),(-.006,.131,.132,.144),
         (.034,.133,.132,.145),(.069,.127,.128,.140),(.100,.114,.116,.130),
         (.126,.097,.095,.111),(.146,.068,.066,.081),(.157,.032,.033,.040),
         (.160,.003,.004,.005)]


def helmet_point(a,h,offset=0):
    i=next((i for i in range(1,len(SHELL)) if SHELL[i][0]>=h),len(SHELL)-1)
    lo,hi=SHELL[i-1],SHELL[i]
    u=max(0,min(1,(h-lo[0])/(hi[0]-lo[0])))
    width,front,back=[lo[j]*(1-u)+hi[j]*u for j in (1,2,3)]
    return V(((width+offset)*sin(a),h,.049-(offset+(front if cos(a)>0 else back))*cos(a)))


def band(p, angles, bottom, top, color, mat, offset, rows=2):
    grid=[]
    for k in range(rows+1):
        grid.append([helmet_point(a,bottom(a)+(top(a)-bottom(a))*k/rows,offset) for a in angles])
    p.grid(grid,color,mat,wrap=False)


def helmet(p):
    angles=[-pi+TAU*i/72 for i in range(73)]
    p.grid([[helmet_point(a,h) for a in angles] for h,*_ in SHELL],LIGHT,PAINT,wrap=False)
    for i,(h,c,w) in enumerate([(-.135,INK,.008),(-.115,TEAL,.021),(-.087,RUST,.008)]):
        rise=lambda a: .022*(1-cos(a))*.5+.009*sin(a*2)**2
        band(p,angles,lambda a,h=h:h+rise(a),lambda a,h=h,w=w:h+w+rise(a),c,PAINT,.0018)
    for s in [-1,1]:
        arc=[s*(.25+2.70*i/40) for i in range(41)]
        h=lambda a:.064+.038*sin(abs(a))-.089*(abs(a)/pi)**1.7
        band(p,arc,lambda a:h(a)-.004,lambda a:h(a)+.013,TEAL,PAINT,.0025)
        band(p,arc,lambda a:h(a)+.017,lambda a:h(a)+.023,RUST,PAINT,.0028)
    arc=[radians(-99+198*i/64) for i in range(65)]
    top=lambda a:.060-.051*(abs(a)/1.73)**2.5
    bottom=lambda a:-.053+.044*(abs(a)/1.73)**3
    band(p,arc,lambda a:bottom(a)-.007,lambda a:top(a)+.005,INK,LEATHER,.004,7)
    shades=['253944','30454b','354e52','3b585d','476870','5c7b82','628087','506972','34464e']
    band(p,arc,bottom,top,lambda k,j:shades[k],LENS,.006,9)
    band(p,arc,lambda a:top(a)-.010,top,"24323c",PAINT,.0068)
    for s in [-1,1]:
        cx=s*.132
        for r,c,m,dx in [(.024,INK,LEATHER,0),(.019,STEEL,METAL,.004),(.012,INK,LEATHER,.007),(.006,"a8aa9e",METAL,.009)]:
            tube(p,[(cx+s*dx,.003,.054),(cx+s*(dx+.003),.003,.054)],r,c,m,24,(0,1,0))
        for j in range(3):
            a=s*(.21+j*.116)
            band(p,[a+s*.082*t/6 for t in range(7)],lambda _: -.101+j*.001,
                 lambda _: -.085+j*.001,INK,LEATHER,.004)
        for j in range(2):
            a=s*(.52+j*.18)
            band(p,[a+s*.105*t/6 for t in range(7)],lambda _: .085,lambda _: .101,
                 INK,LEATHER,.0027)


def legs():
    # Separate from the helmet and torso so the cockpit can fit the knees
    # behind the steering column without putting the camera inside the suit.
    p = Part('RacingLegs')
    for s in [-1,1]:
        path = [(s*.093,-.594,.060),(s*.112,-.598,-.047),(s*.139,-.555,-.216),
                (s*.160,-.516,-.323),(s*.165,-.504,-.369),(s*.166,-.516,-.398),
                (s*.160,-.568,-.418),(s*.148,-.674,-.432),(s*.134,-.833,-.453)]
        tube(p,path,[.090,.096,.087,.080,.074,.073,.069,.058,.040],NAVY,FABRIC,26,(1,0,0))
        oval(p,(s*.165,-.505,-.378),(.077,.073,.078),TEAL,FABRIC,26,14)
        # Ribbed reinforcement and narrow contrasting seams on the knee.
        for i in range(-3,4):
            a = i*.163
            piping(p,[(s*.165+.073*sin(t),-.505+.074*cos(t)*cos(a),
                       -.378+.080*cos(t)*sin(a)) for t in [j*.085 for j in range(-9,10)]],
                   .0024, "467379" if i<3 else RUST)
        piping(p,[(s*(abs(x)+.055),y+d,z) for (x,y,z),d in
                  zip(path[1:5],[.077,.066,.060,.052])],.0024,LIGHT)
        oval(p,(s*.134,-.847,-.494),(.056,.056,.103),TEAL,LEATHER)
        oval(p,(s*.134,-.877,-.501),(.057,.018,.105),INK,LEATHER)
    return p.finish()


def suit():
    p=Part('SeatedDriver')
    torso=[(-.632,.157,.111,0,.043),(-.581,.169,.118,0,.057),(-.505,.159,.119,0,.069),
           (-.400,.163,.120,0,.077),(-.319,.185,.130,0,.079),(-.260,.208,.126,0,.077),
           (-.211,.207,.106,0,.079),(-.181,.159,.084,0,.075),(-.169,.083,.067,0,.065)]
    loft(p,torso, lambda k,j: TEAL if abs(cos(j*TAU/40))>.85 else NAVY,FABRIC,40)
    loft(p,[(-.199,.096,.078,0,.066),(-.164,.084,.070,0,.062),(-.129,.070,.069,0,.058)],
         INK,FABRIC,32)
    loft(p,[(-.177,.087,.073,0,.063),(-.173,.086,.072,0,.063)],RUST,FABRIC)
    for s in [-1,1]:
        # Seat belts wrap from behind each shoulder, down to the lap buckle.
        path=[(s*.115,-.226,.151),(s*.125,-.182,.091),(s*.132,-.184,.038),
              (s*.140,-.208,-.004),(s*.123,-.266,-.032),(s*.104,-.344,-.044),
              (s*.083,-.426,-.044),(s*.042,-.539,-.061)]
        left=[V(q)-X*.019 for q in path]
        right=[V(q)+X*.019 for q in path]
        strip(p,left,right,"aa9d76")
        for edge in (left,right):piping(p,[v-Z*.0008 for v in edge],.00125,"ddd2b6")
        ctr=V(path[5])-Z*.003
        for dy in [-.009,.009]:
            tube(p,[ctr-X*.023+Y*dy,ctr+X*.023+Y*dy],.0036,STEEL,METAL)
        for dx in [-.023,.023]:
            tube(p,[ctr+X*dx-Y*.009,ctr+X*dx+Y*.009],.0032,STEEL,METAL)
        strip(p,[(s*.034,-.544,-.067),(s*.14,-.520,-.020),(s*.164,-.520,.045)],
              [(s*.038,-.566,-.067),(s*.15,-.548,-.020),(s*.169,-.549,.045)],INK)
        piping(p,[(s*.154,-.225,.000),(s*.166,-.273,-.004),(s*.156,-.33,.004),
                  (s*.143,-.40,.014),(s*.136,-.46,.012)],.0031,RUST)
    tube(p,[(0,-.548,-.061),(0,-.548,-.074)],.028,INK,METAL,24,(1,0,0))
    oval(p,(0,-.547,-.075),(.016,.014,.004),RUST,PAINT)
    piping(p,[(0,-.201,-.009),(0,-.266,-.052),(0,-.324,-.055),(0,-.411,-.046),
              (0,-.483,-.052),(0,-.527,-.061)],.0034,"a9a99e")
    strip(p,[(-.081,-.264,-.041),(-.038,-.287,-.054),(0,-.303,-.055),
             (.038,-.289,-.054),(.081,-.263,-.041)],
          [(-.081,-.273,-.042),(-.038,-.294,-.055),(0,-.309,-.056),
           (.038,-.296,-.055),(.081,-.273,-.042)],RUST)
    ridge_mark(p,(.048,-.344,-.050),X,Y,.026)
    helmet(p)
    return p.finish()


def cabin_fittings():
    wheel = Part('CabWheel')
    path = [(0.165*cos(TAU*i/64), 0.165*sin(TAU*i/64), 0) for i in range(65)]
    tube(wheel,path,.015,CHARCOAL,LEATHER,12)
    for a in [.09,pi-.09,1.5*pi]:
        line=[(r*cos(a),r*sin(a),z) for r,z in [(.015,.015),(.085,.010),(.156,-.001)]]
        tube(wheel,line,[.021,.016,.014],INK,LEATHER,12,(0,0,1),.55)
    oval(wheel,(0,0,.014),(.057,.039,.028),CHARCOAL,LEATHER)
    wheel.finish()
    seat=Part('CabSeat')
    loft(seat,[(-.675,.156,.188,0,-.055),(-.649,.191,.200,0,-.056),
               (-.618,.183,.185,0,-.046)],CHARCOAL,LEATHER)
    for s in [-1,1]:
        tube(seat,[(s*.14,-.614,.123),(s*.166,-.485,.148),(s*.176,-.315,.185),
                   (s*.146,-.211,.197)],[.042,.047,.040,.030],INK,LEATHER,16)
    loft(seat,[(-.636,.163,.052,0,.159),(-.405,.173,.055,0,.193),
               (-.23,.155,.046,0,.214),(-.170,.106,.035,0,.225)],CHARCOAL,LEATHER)
    oval(seat,(0,-.060,.234),(.101,.090,.046),CHARCOAL,LEATHER)
    seat.finish()


body=suit()
parts=[body,legs()]
for side in [-1,1]:
    for name,fore in [('UpperSleeve',False),('LowerSleeve',True)]:
        parts.append(sleeve(name,side,fore))
    parts.append(glove(side))

# Rest-pose the separate rigid meshes for an editable, assembled Blender source.
# Their local geometry is also the runtime bind space.
def blender(v):
    return V((v[0],-v[2],v[1]))
def segment(obj, start, end, nominal):
    a,b=blender(start),blender(end)
    axis=(b-a).normalized();right=(blender(X)-axis*axis.dot(blender(X))).normalized()
    obj.matrix_world=Matrix((right, -right.cross(axis), axis*(b-a).length/nominal)).transposed().to_4x4()
    obj.location=a
for s in [-1,1]:
    tag='R' if s>0 else 'L'
    shoulder=(s*.179,-.222,.064); elbow=(s*.224,-.470,-.057); wrist=(s*.161,-.374,-.390)
    segment(bpy.data.objects['UpperSleeve_'+tag],shoulder,elbow,.263)
    segment(bpy.data.objects['LowerSleeve_'+tag],elbow,wrist,.273)
    bpy.data.objects['Glove_'+tag].location=blender((s*.150,-.293,-.482))
cabin_fittings()
bpy.data.objects['CabWheel'].location=blender((0,-.365,-.482))
bpy.context.scene.unit_settings.system='METRIC'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'tools/driver_art/Ridge Driver.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(ROOT/'game/driver/ridge_driver.glb'),export_format='GLB',
                          export_animations=False,export_cameras=False,export_lights=False,
                          export_yup=True,export_vertex_color='MATERIAL')
