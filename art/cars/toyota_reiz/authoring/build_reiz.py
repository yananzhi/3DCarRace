"""Build the 2013 Reiz rig with Blender 4.5: blender -b --python build_reiz.py"""
from math import cos, exp, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parents[1]
AXLE = 1.425
TIRE_RADIUS = 0.334
TRACK_HALF = 0.808
OUTLET_X, OUTLET_Y, OUTLET_Z = .600, .190, 2.352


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
        "paint": ("Reiz Bodycoat X130", (.282, .012, .025), .41, .245),
        "trim": ("Graphite Interior", (.023,.029,.034), .02,.82),
        "glass": ("Deep Blue Gray Glazing", (.016, .024, .032), .29, .16),
        "black": ("Grille and ABS", (.011, .015, .022), .10, .67),
        "shadow": ("Intake and exhaust interior", (.0018, .0022, .003), .0, .96),
        "seam": ("Weatherstrip", (.051, .053, .058), .08, .63),
        "chrome": ("Satin Nickel and Polished Trim", (.53, .58, .67), .78, .22),
        "white_lamp": ("Reiz Headlamp Accent", (.74, .86, 1.0), .18, .28, .19),
        "clear": ("Optic Silver", (.24, .30, .36), .58, .20),
        "red": ("Red Acrylic", (.32, .015, .021), .22, .29),
        "red_lamp": ("Reiz Stop Light", (.76, .034, .042), .26, .29, .08),
        "tire": ("Tire Rubber", (.009, .010, .014), 0.0, .86),
        "alloy": ("Champagne Alloy", (.62, .35, .12), .78, .24),
        "rotor": ("Brake Disc", (.16, .18, .21), .64, .42),
        "plate": ("Plate Ivory", (.75, .72, .63), .08, .53),
        "caliper": ("Brake Caliper", (.56, .033, .014), .32, .53),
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

    def weld_panels(self):
        # Share normals across fender patches and bumper returns. Do this
        # before fitting the bonnet, glass and trim with their own edges.
        lookup = {}
        remap = []
        vertices = []
        for point in self.vertices:
            key = tuple(round(x,5) for x in point)
            if key not in lookup:
                lookup[key] = len(vertices)
                vertices.append(point)
            remap.append(lookup[key])
        self.vertices = vertices
        self.faces = [tuple(remap[i] for i in face) for face in self.faces]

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


# Work in car coordinates (X right, Y up, Z rear). The shoulder, hood,
# wheel openings and belt are independent curves: moving an arch must not
# squeeze the whole section of a fender.
def steps(a, b, count):
    return [mix(a, b, i / count) for i in range(count + 1)]


def sample(knots, n):
    return [v for a, b in zip(knots, knots[1:]) for v in steps(a, b, n)[:-1]] + [knots[-1]]


def ease(t):
    t = clamp(t, 0, 1)
    return t*t*(3 - 2*t)


def bell(t):
    return exp(-t*t)


def path(points, n=4):
    """Open Catmull-Rom. Keep the end points on the adjoining panel."""
    p = [Vector(v) for v in points]
    ends = [2*p[0]-p[1], *p, 2*p[-1]-p[-2]]
    return [b + .5*t*(c-a + t*(2*a-5*b+4*c-d + t*(3*(b-c)+d-a)))
            for a,b,c,d in zip(ends, ends[1:], ends[2:], ends[3:])
            for t in steps(0, 1, n)[:-1]] + [p[-1]]


def stroke(panel, material, line, projection, radius=.006, lift=.008, closed=False, count=6):
    points = [Vector(projection(*p, lift)) for p in line]
    tube(panel, material, points, radius, closed, count)


def tube(panel, material, points, radius, closed=False, count=6):
    rows = []
    axis = None
    for i, point in enumerate(points):
        prior = points[i-1] if closed or i else point
        later = points[(i+1) % len(points)] if closed or i + 1 < len(points) else point
        tangent = (later - prior).normalized()
        if axis is None or abs(axis.dot(tangent)) > .99:
            axis = Vector((0, 1, 0)) if abs(tangent.y) < .88 else Vector((0, 0, 1))
        side = tangent.cross(axis).normalized()
        axis = side.cross(tangent).normalized()
        rows.append([point + radius * (side*cos(a) + axis*sin(a)) for a in steps(0, 2*pi, count)])
    if closed:
        rows.append(rows[0])
    panel.grid(rows, material)


# All stations are in finished, ground-relative metres. The bonnet runs
# from the foot of the windscreen to the grille on one longitudinal arc.
COWL, SHELF = -.875, 1.745
JOINS = (-1.84, 1.94)
NOSE_Z = -2.305
ARCH = .356


def bonnet_center(z):
    t = (COWL-z)/(COWL-NOSE_Z)
    return .905 - .185*t - .154*t*t - .029*t**8


# Window sill and shoulder half-width. The front wing rolls
# out of the bonnet; the rear haunch peaks over the rear axle.
SECTIONS = [
    (-1.84,.681,.903), (-1.48,.765,.923), (-1.205,.809,.912),
    (COWL,.853,.896), (-.48,.862,.885), (.12,.871,.882),
    (.74,.884,.894), (1.18,.897,.914), (1.48,.908,.925),
    (SHELF,.909,.914), (1.94,.903,.896), (2.24,.882,.88), (2.40,.874,.868)
]
FLANK = [
    (0,-.012), (.042,.006), (.070,.002), (.092,-.012), (.126,-.035),
    (.175,-.041), (.285,-.032), (.47,-.016), (.650,-.004), (.761,.001),
    (.812,.006), (.837,.009), (.854,.007), (.886,.001), (.925,-.010),
    (.962,-.027), (.986,-.043), (1.,-.062)
]
SILL = .087


def belt_y(z):
    if z <= COWL:
        t = (COWL-z)/(COWL-NOSE_Z)
        return bonnet_center(z) - .052*(1-t)**2 - .012*t
    return interpolate(SECTIONS,z)[0]


def belt_width(z):
    return interpolate(SECTIONS,z)[1]-.062


def flank(z, y):
    t = (y-SILL)/(belt_y(z)-SILL)
    w = interpolate(SECTIONS,z)[1]
    offset = interpolate(FLANK,t)[0]
    r = sqrt((abs(z)-AXLE)**2 + (y-.314)**2)
    flare = (1-ease((r-.355)/.165))*(1-ease((t-.79)/.19))
    return w + offset + flare*(.021-.75*offset)


def side_point(z, y, s, offset=0):
    return (s*(flank(z,y) + offset), y, z)


def deck(x, z):
    u = min(1,abs(x)/belt_width(z))
    if z <= COWL:
        t = (COWL-z)/(COWL-NOSE_Z)
        # Broad crown with two soft ridges that fan out towards the A-pillars.
        ridge = .825-.247*t
        crown = mix(bonnet_center(z),belt_y(z),u*u)
        fold = .016*bell((u-ridge)/.122) - .008*bell((u-ridge+.152)/.165)
        return crown + fold*ease(t/.24)*ease((1-u)/.125)*ease((1-t)/.25)
    crown = interpolate([(SHELF,.958),(1.94,.941),(2.22,.922),
                         (2.32,.921),(2.395,.928)],z)[0]
    return mix(crown,belt_y(z),u*u)


# Parameterize by the real crease heights, including the belt roll.
def bands(z):
    h = belt_y(z)
    return [SILL, .117,.14,.158,.181,.22,.296,.411,.514,.583,.658] + [
        mix(.658,h,t) for t in [.17,.32,.48,.64,.77,.88,.95,1.]]


def side_panels(body, fine):
    # A turned hem at the opening, a narrow bevel and a broad transition
    # into the shoulder. Straight vertical bands resume above the wheel.

    for s in (-1,1):
        for lo,hi,count in [(JOINS[0],-AXLE-.415,1),(-AXLE+.415,AXLE-.415,36),
                            (AXLE+.415,JOINS[1],6)]:
            if hi-lo > .0001:
                body.grid([[side_point(z,y,s) for y in bands(z)]
                           for z in steps(lo,hi,count if fine else count//2)],
                          "paint",reverse=s>0)

        for axle in (-AXLE, AXLE):
            opening = []
            rows = []
            n = 42 if fine else 26
            # Map a semicircle onto a rectangular patch. The two sides of
            # the patch line up with the adjacent doors and bumper returns.
            edge = [(axle-.415,y) for y in bands(axle-.415)[:10]]
            top = steps(axle-.415,axle+.415,n)
            edge += [(z,.658) for z in top]
            edge += [(axle+.415,y) for y in bands(axle+.415)[:10][::-1]]
            for z,y in edge:
                dz,dy = z-axle,y-.314
                length = sqrt(dz**2+max(0,dy)**2)
                z0 = axle+dz*ARCH/length
                y0 = .314+dy*.331/length if dy>=0 else y
                x = flank(z0,y0)
                opening.append([(s*x,y0,z0),(s*(x-.012),y0,z0),
                                (s*.611,y0,z0),(s*.608,.082,z0)])
                row = []
                for t,proud in [(0,0),(.13,.005),(.31,.006),(.63,.002),(1,0)]:
                    row.append(side_point(mix(z0,z,t),mix(y0,y,t),s,proud))
                rows.append(row)
            body.grid(rows,"paint",reverse=s>0)
            body.grid([r[:2] for r in opening],"paint",reverse=s<0)
            body.grid([r[1:] for r in opening],"black",reverse=s<0)
            body.grid([[side_point(z,y,s) for y in bands(z)[10:]] for z in top],
                      "paint",reverse=s>0)

        sill = steps(-AXLE+ARCH,AXLE-ARCH,30 if fine else 14)
        body.grid([[(s*.61,.073,z), (s*.911,.067,z), (s*.911,.079,z),
                    side_point(z,SILL,s)] for z in sill], "black",reverse=s>0)
    body.grid([[(-.62,.073,z),(.62,.073,z)] for z in JOINS],"black",reverse=True)


# Unwrapped distance, lateral position and longitudinal reach. The last
# column is the top of the trim template, not the final bonnet height.
NOSE = [
    (0,0,-NOSE_Z,.707), (.23,.230,2.296,.704), (.46,.458,2.261,.707),
    (.61,.598,2.218,.729), (.74,.708,2.158,.766), (.85,.782,2.089,.800),
    (.94,.817,2.015,.830), (1.02,.833,1.937,.846), (1.116,belt_width(JOINS[0]),1.84,.854)
]
TAIL = [
    (0,0,2.395,1.028), (.28,.280,2.391,1.024), (.50,.498,2.373,1.015),
    (.66,.647,2.322,1.003), (.77,.736,2.256,.995), (.87,.798,2.176,.992),
    (.97,.824,2.083,.996), (1.06,.833,1.997,.999), (1.117,belt_width(JOINS[1]),1.94,1.)
]
# Vertical sections across the bumpers in trim coordinates.
BOW = [
    (.17,-.020), (.20,.036), (.219,.039), (.238,.026), (.257,-.003),
    (.34,-.024), (.397,-.018), (.447,.003), (.473,.016), (.506,.022),
    (.533,.019), (.558,.008), (.600,-.002), (.655,-.006), (.707,0), (.84,-.020)
]
STERN = [
    (.175,-.095), (.20,-.052), (.234,-.033), (.270,-.019), (.314,-.013),
    (.356,-.009), (.375,-.005), (.394,.005), (.409,.014),
    (.494,.026), (.557,.034), (.593,.031), (.620,.023), (.633,.013),
    (.642,.010), (.72,.006), (.828,.002), (.93,.002), (.991,.01), (1.028,0)
]


class End:
    def __init__(self, rear):
        self.rear = rear
        self.d = 1 if rear else -1
        self.flip = not rear
        self.curve = TAIL if rear else NOSE
        self.section = STERN if rear else BOW
        self.length = self.curve[-1][0]
        self.join = self.d*self.curve[-1][2]

    def edge(self, u):
        x,z,_ = interpolate(self.curve,abs(u))
        return (-x if u<0 else x), deck(x,self.d*z), self.d*z

    def __call__(self, u, y, lift=0):
        a = abs(u)
        x, z, h = interpolate(self.curve, a)
        corner = ease((a-.59)/.48)
        top = deck(x,self.d*z)
        # Seat grille, lamps and valance between the lip and the curved
        # panel edge. Leave the lower exhaust recess at its fixed height.
        if self.rear:
            height = y-.108 + (top-h+.108)*ease((y-.4)/(h-.4))
        else:
            height = mix(SILL,top,(y-.20)/(h-.20))
        dz = interpolate(self.section,y)[0]
        if self.rear:
            pocket = (1-ease((a-.188)/.076))*ease((y-.632)/.04)*(1-ease((y-.806)/.05))
            dz -= .035*pocket
            radius = ((x-OUTLET_X)/.106)**2 + ((height-OUTLET_Y)/.075)**2
            dz -= .074*(1-ease((radius-.56)/.82))
        else:
            dz -= .018*ease((a-.44)/.24)*bell((y-.345)/.099)
            dz += .035*bell((a-.65-(.485-y)*.78)/.087)*bell((y-.36)/.158)
        x += corner*(flank(self.join,height)-flank(self.join,top))
        z += dz*(1-corner)*(1-ease((y-h+.06)/.06))
        x += lift*corner
        z += lift*(1-corner*.96)
        return (-x if u<0 else x, height, self.d*z)

    def top(self, u, t):
        x,_,z = self.edge(u)
        q = abs(u)/self.length
        # Run a single grid from the bumper perimeter back to the glass.
        end = SHELF if self.rear else COWL
        station = mix(z,end,t)
        spread = (1.36*q-.36*q**3)
        width = belt_width(station)
        fraction = mix(abs(x)/belt_width(z),spread,t)
        xx = (1 if u>=0 else -1)*width*fraction
        return xx, deck(xx,station), station

    def build(self, body, fine):
        knots = [v[0] for v in self.curve]
        if self.rear:
            knots = sorted(knots + [.55,.61,.715])
        half = sample(knots,5 if fine else 3)
        angles = [-a for a in reversed(half[1:])] + half
        levels = [v[0] for v in self.section if .20 < v[0] < self.curve[0][3]]
        rows = []
        for u in angles:
            h = interpolate(self.curve,abs(u))[2]
            heights = [.20] + levels + steps(levels[-1],h,6)[1:]
            if self.rear:
                drop = .181*ease((abs(u)-.71)/.19)
                heights = [y-drop*min(1,(y-.20)/.194)*(1-ease((y-.394)/.1))
                           for y in heights]
            fender = bands(self.join)
            if self.rear:
                fender = steps(SILL,.117,len(heights)-len(fender)+1)[:-1]+fender[1:]
            t = ease((abs(u)-.94)/(self.length-.94))
            row = []
            for y,v in zip(heights,fender,strict=True):
                x,yy,z = self(u,y)
                # At the final station use the exact adjacent wing profile.
                change = (v-yy)*t
                x += (1 if u>=0 else -1)*(flank(self.join,yy+change)-flank(self.join,yy))
                row.append((x,yy+change,z))
            rows.append(row)
        if self.rear:
            split = levels.index(.394)+1
            body.grid([r[:split+1] for r in rows],"black")
            body.grid([r[split:] for r in rows],"paint")
        else:
            body.grid(rows,"paint",reverse=True)
        body.grid([[row[0],(row[0][0]*.765,.073,self.join)] for row in rows],
                  "black",reverse=self.rear)
        return angles

    def build_deck(self, body, angles, fine):
        count = (15 if self.rear else 32) if fine else (9 if self.rear else 18)
        body.grid([[self.top(u,t) for u in angles] for t in steps(0,1,count)],
                  "paint",reverse=self.rear)


# Define the roof crown and eaves directly in metres above the road.
# Carry the roof over both seats, then roll it into a short, distinct deck.
ROOF = [
    (COWL,.905,.853), (-.775,.965,.914), (-.555,1.092,1.039),
    (-.350,1.206,1.152), (-.205,1.266,1.220), (-.08,1.296,1.254),
    (.135,1.311,1.276), (.365,1.314,1.284), (.565,1.311,1.284),
    (.695,1.302,1.279), (.84,1.273,1.239), (1.005,1.217,1.174),
    (1.24,1.119,1.074), (1.535,1.004,.963), (SHELF,.958,.909)
]
# Window opening, from a shallow A pillar to the rear quarter light.
DAYLIGHT = [
    (-.79,.008), (-.69,.063), (-.480,.183), (-.298,.279),
    (-.156,.336), (.045,.374), (.245,.384), (.50,.377),
    (.686,.365), (.842,.322), (1.01,.242), (1.192,.119), (1.346,.009)
]


def greenhouse(z, y, side=1, offset=0):
    h = y-belt_y(z)
    tuck = .354 - .095*ease((z-.72)/.65)
    x = belt_width(z) - h*(tuck+.262*h)
    return side*(x+offset),y,z


def roof_point(z,u,offset=0):
    high,h = interpolate(ROOF,z)
    x = greenhouse(z,h)[0]
    bow = .035*ease((z-COWL)/.4)*ease((SHELF-z)/.4)
    return x*u, mix(high,h,u*u)+offset, z-bow*(1-u*u)


def build_roof(panel, fine):
    trans = steps(-.899,.899,24 if fine else 14)
    edges = [-1,-.965,-.938,-.918]
    profiles = edges + trans + [-x for x in reversed(edges)]
    for a,b,pane in [(COWL,-.838,False),(-.838,-.154,True),(-.154,.798,False),
                     (.798,1.670,True),(1.670,SHELF,False)]:
        zs = steps(a,b,max(2,round((b-a)*(24 if fine else 11))))
        bands = [(profiles,"paint")]
        if pane:
            bands = [(profiles[:3],"paint"),(profiles[2:5],"black"),(trans,"glass"),
                     (profiles[-5:-2],"black"),(profiles[-3:],"paint")]
        for us,mat in bands:
            panel.grid([[roof_point(z,u) for u in us] for z in zs],mat)
        if pane:
            for z in [a,b]:
                stroke(panel,"black",[(z,u) for u in profiles[2:-2]],roof_point,.008,0)


    # Small details visible through the glass in the chase camera.
    if fine:
        for u in [-.79,.03]:
            stroke(panel,"black",[(-.774+.021*t,u+.71*t) for t in steps(0,1,14)],
                   roof_point,.006,.007)
        for z in steps(.935,1.585,10):
            stroke(panel,"seam",[(z,u) for u in trans], roof_point,.00085,.001,count=3)
    stroke(panel,"red_lamp",[(1.614,t) for t in steps(-.20,.20,10)],roof_point,.011,-.006)
    for side in (-1,1):
        stroke(panel,"black",[(z,side*.938) for z in steps(-.154,.798,22)],roof_point,.004,0)


def build_windows(panel, fine):
    # Duplicate the opening perimeter for the seal, never the sheet metal
    # behind a window. Run the B-pillar down to the front door shut line.
    first, last = DAYLIGHT[0][0], DAYLIGHT[-1][0]
    zs = sample([v[0] for v in DAYLIGHT], 4 if fine else 2)
    for s in (-1,1):
        def plane(z,y,offset):
            return greenhouse(z,y,s,offset)

        def opening(z,t,offset=0):
            h = interpolate(DAYLIGHT,z)[0]
            return plane(z,belt_y(z)+.015+h*t,offset)

        for a,b in [(COWL,first),(last,SHELF)]:
            panel.grid([[plane(z,mix(belt_y(z),interpolate(ROOF,z)[1],t),0) for t in steps(0,1,5)]
                        for z in steps(a,b,13 if fine else 7)], "paint",reverse=s>0)
        for low in (True,False):
            rows = []
            for z in zs:
                a,b = (belt_y(z),opening(z,0)[1]) if low else (opening(z,1)[1],interpolate(ROOF,z)[1])
                rows.append([plane(z,y,0) for y in steps(a,b,1 if low else 5)])
            panel.grid(rows,"paint",reverse=s>0)
        panel.grid([[opening(z,t) for t in steps(0,1,6 if fine else 3)]
                    for z in zs],"glass",reverse=s>0)
        for a,b,rake in [(.218,.373,.066),(1.051,1.071,.019)]:
            panel.grid([[opening(z+t*rake,t,.003) for t in steps(0,1,9)] for z in [a,b]],
                       "black",reverse=s>0)
            if fine:
                stroke(panel,"seam",[(a+.078+t*rake,t) for t in steps(0,1,12)],
                       opening,.003,.005)
        for t in [0,1]:
            stroke(panel,"black",[(z,t) for z in zs],opening,.013,.001)
            stroke(panel,"chrome",[(z,t) for z in zs],opening,.0065,.012)


        # Dark door cards below the belt and parcel shelf behind the seats.
        panel.grid([[(s*.752,.32,z),(s*.751,.786,z),plane(z,belt_y(z),-.005)]
                    for z in zs], "trim", reverse=s<0)
    for s in (-1,1):
        ellipse_mesh(panel,"trim",(s*.394,.915,1.13),(.16,.092,.083),14,7)
    panel.grid([[(x,.842,z) for x in [-.736,.736]] for z in [1.11,SHELF]],"trim")
    panel.grid([[(x,y,z) for x in [-.724,.724]] for z,y in
                [(COWL,.836),(-.836,.844),(-.73,.837),(-.641,.824)]],"trim")


def band(panel, mat, project, limits, lift, reverse, n=3, bulge=0):
    """Loft between paired lower and upper edges, following a curved panel."""
    rows = []
    for u in sample([row[0] for row in limits],n):
        lo, hi = interpolate(limits,u)
        rows.append([project(u,mix(lo,hi,t),lift + bulge*4*t*(1-t))
                     for t in steps(0,1,4 if bulge else 1)])
    panel.grid(rows,mat,reverse=reverse)


def side_trim(shell, fine):
    for s in (-1,1):
        def surface(z,y,offset):
            return side_point(z,y,s,offset)
        # Front trailing edge lines up with the black B-pillar. The rear
        # shutline turns down ahead of the rear arch, not across its lip.
        for line in [
            [(-.79,belt_y(-.79)),(-.84,.791),(-.864,.604),(-.85,.318),(-.815,.216),(-.777,.193)],
            [(.296,belt_y(.296)),(.265,.742),(.253,.575),(.270,.33),(.276,.193)],
            [(1.346,belt_y(1.346)),(1.367,.821),(1.336,.752),(1.218,.649),
             (1.096,.547),(1.024,.411),(.965,.237),(.904,.195)],
            [(-.777,.193),(-.356,.19),(.276,.193),(.71,.197),(.904,.195)],
        ]:
            stroke(shell,"seam",path(line,8 if fine else 4),surface,.0026,.005,count=5)
        band(shell,"chrome",surface,[(-.96,.107,.108),(-.901,.105,.119),
             (-.758,.105,.123),(.785,.108,.125),(.881,.109,.118),(.961,.109,.110)],
             .011,s>0,6 if fine else 3,.003)
        for z,y in [(.114,.753),(1.127,.779)]:
            ellipse_mesh(shell,"seam",surface(z,y,-.007),(.011,.028,.074),18,8)
            handle = [(-.119,-.010,.008),(-.103,-.017,.017),(-.055,-.013,.016),
                      (.061,-.013,.016),(.109,-.017,.017),(.121,-.009,.009)]
            band(shell,"chrome",surface,[(z+a,y+b,y+c) for a,b,c in handle],.008,s>0,2,.009)
            if fine:
                stroke(shell,"black",[(z+.067,y-.012),(z+.067,y+.016)],surface,.002,.017)


        if fine and s<0:
            fuel = [(1.496,.842),(1.642,.842),(1.661,.821),(1.661,.736),
                    (1.642,.719),(1.496,.719),(1.476,.736),(1.476,.821),(1.496,.842)]
            stroke(shell,"seam",path(fuel,4)[:-1],surface,.0024,.004,True,4)
        wing_mirror(shell,s,fine)
    for s in [-1,1]:
        def bonnet(z,u,offset):
            x = s*belt_width(z)*u
            return x,deck(x,z)+offset,z
        stroke(shell,"seam",path([(-2.172,.829),(-1.925,.886),(-1.59,.91),(-1.18,.914),
               (COWL,.90)],8),bonnet,.0025,.0015)
    stroke(shell,"black",[(COWL,u) for u in steps(-.90,.90,30)],bonnet,.003,.002)



def wing_mirror(panel, s, fine):
    # Teardrop casing, black underside and a separate rear-facing mirror.
    base = belt_y(-.611) + .042
    ellipse_mesh(panel,"black",(s*.807,base,-.611),(.102,.042,.071),14,6)
    ellipse_mesh(panel,"black",(s*.836,base+.027,-.623),(.046,.051,.042),12,6)
    rings = []
    for x,w,height,z in [(.816,.021,.022,-.617),(.834,.060,.045,-.625),
                         (.876,.080,.063,-.621),(.949,.079,.061,-.598),
                         (1.010,.064,.048,-.575),(1.041,.041,.037,-.57),
                         (1.048,.004,.009,-.56)]:
        rings.append([(s*x,base+.061+height*y,z+w*t) for t,y in
                      [(1,.04),(.95,.61),(.65,.91),(.03,1),(-.61,.87),(-.93,.43),
                       (-1,.00),(-1,-.18),(-.86,-.55),(-.47,-.65),(.76,-.62),
                       (.98,-.48),(1,.04)]])
    for a,b,mat in [(0,6,"paint"),(6,7,"clear"),(7,12,"black")]:
        panel.grid([r[a:b+1] for r in rings],mat,reverse=s<0)
    ellipse_mesh(panel,"black",(s*.929,base+.070,-.534),(.111,.056,.022),20 if fine else 12,8)
    ellipse_mesh(panel,"clear",(s*.93,base+.071,-.527),(.103,.049,.022),20 if fine else 12,8)


def circle(panel, mat, project, x, y, rx, ry, lift, count=20, dome=0):
    points = [project(x,y,lift+dome)] + [project(x+rx*cos(a),y+ry*sin(a),lift)
                                              for a in steps(0,2*pi,count)[:-1]]
    panel.add(points,[(0,1+i,1+(i+1)%count) for i in range(count)],mat,reverse=project.flip)


def both(half):
    return [(-x,*rest) for x,*rest in reversed(half[1:])] + half


def mark_x(shell, project):
    # Chamfered X with bright edges and a satin centre.
    for layer,key,lift in [(1.20,"shadow",.024),(1.0,"chrome",.029),(.68,"clear",.032)]:
        for s in (-1,1):
            part = [(-.078,.044),(-.047,.043),(.078,-.044),(.047,-.043)]
            pts = [project(x*layer,.615+s*y*layer,lift) for x,y in part]
            shell.add(pts,[(0,1,2,3)],key,False,reverse=s<0)


def front_details(shell, p, fine):
    n = 4 if fine else 2
    # Shallow upper grille and a continuous lower opening between the
    # chrome corner blades. Keep the painted bridge beneath the X badge.
    grille = [(0,.548,.704),(.105,.550,.702),(.176,.588,.702),
              (.268,.600,.700),(.40,.609,.699),(.507,.631,.693)]
    band(shell,"shadow",p,both(grille),.008,True,n,.002)
    band(shell,"chrome",p,both([(x,h-.012,h+.002) for x,_,h in grille[:-1]]),
         .012,True,n,.006)
    for i in range(-12,13):
        u = i*.035
        lo,hi = interpolate(grille,abs(u))
        stroke(shell,"black",[(u,lo+.008),(u*.96,hi-.023)],p,.004,.013,count=4)
    mark_x(shell,p)

    lower = [(0,.239,.439),(.235,.241,.445),(.445,.245,.476),(.568,.240,.493),
             (.635,.236,.489),(.695,.231,.448),(.768,.228,.343),(.834,.226,.246)]
    band(shell,"shadow",p,both(lower),.010,True,n,.002)
    # Vane crests follow the bumper so they never cross the painted bridge.
    for y,w in [(.275,.59),(.316,.705),(.357,.73),(.399,.70)]:
        stroke(shell,"black",[(x,y+.027*(x/w)**2) for x in steps(-w,w,36 if fine else 18)],
               p,.004,.018,count=4)
    if fine:
        for i in range(-17,18):
            x = i*.038
            stroke(shell,"black",[(x,y) for y in steps(.26,.394,5)],p,.002,.015,count=3)

    # A thin projecting splitter turns back into the bumper at both ends.
    lip = []
    for u in steps(-1.114,1.114,80 if fine else 44):
        reach = (.053+.036*ease((abs(u)-.42)/.30))*(1-ease((abs(u)-.845)/.27))
        lip.append([p(u,.21,-.025),p(u,.196,reach),p(u,.169,reach),p(u,.17,-.050)])
    shell.grid(lip,"black",False)
    for s in (-1,1):
        headlamp(shell,p,s,fine)
    number_plate(shell,p,.352,fine)


def headlamp(shell, p, s, fine):
    def local(u,y,lift):
        return p(u*s,y,lift)
    def part(mat,limits,lift,bulge=0):
        band(shell,mat,local,limits,lift,s>0,4 if fine else 2,bulge)
    def line(mat,points,radius,lift):
        stroke(shell,mat,path(points,4 if fine else 2),local,radius,lift,count=5)

    # Swept Z profile: the thin inboard point overlaps the grille, then
    # doubles back underneath the three projectors to form a second point.
    upper = [(.367,.607,.609),(.466,.619,.673),(.554,.620,.709),
             (.694,.611,.744),(.827,.633,.782),(.934,.694,.813),
             (1.006,.762,.824),(1.061,.817,.818)]
    lower = [(.437,.551,.553),(.539,.570,.615),(.605,.588,.643),
             (.746,.608,.656),(.85,.649,.668),(.922,.693,.701)]
    part("black",upper,.008,.002)
    part("black",lower,.009,.002)
    part("clear",[(.401,.613,.616),(.477,.626,.659),(.546,.631,.69),
                  (.612,.645,.685),(.676,.679,.680)],.013,.002)
    part("clear",[(.453,.558,.560),(.541,.578,.602),(.61,.595,.631),
                  (.65,.603,.610)],.016,.002)
    part("white_lamp",[(.426,.648,.650),(.535,.678,.702),(.674,.713,.733),
                       (.826,.752,.775),(.989,.800,.813),(1.039,.815,.816)],.014,.002)
    line("white_lamp",[(.473,.567),(.679,.604),(.793,.632),(.912,.692),(.987,.798)],.007,.016)
    line("chrome",[(.411,.612),(.53,.63),(.569,.634),(.535,.60),(.452,.556)],.003,.019)
    for u,y,rx,ry in [(.627,.655,.037,.035),(.724,.674,.045,.041),(.82,.698,.044,.039)]:
        for size,mat,lift,dome in [(1,"clear",.016,.002),(.87,"glass",.020,.003),
                                   (.63,"rotor",.024,.002),(.26,"white_lamp",.027,.002)]:
            circle(shell,mat,p,s*u,y,rx*size,ry*size,lift,16 if fine else 10,dome)
        if fine:
            circle(shell,"plate",p,s*(u+.012),y+.013,.009,.004,.030,10)
            line("chrome",[(u-rx*.81,y-ry*.46),(u,y-ry*.93),(u+rx*.81,y-ry*.46)],.003,.022)
    # Hooked chrome corner surround and a small fog light tucked into the lip.
    line("chrome",[(.433,.503),(.56,.51),(.644,.508),(.707,.474),
                   (.795,.348),(.856,.242),(.843,.224),(.677,.220),(.582,.219)],.012,.023)
    line("paint",[(.537,.231),(.577,.241),(.653,.295),(.738,.319)],.010,.025)
    for r,mat,lift in [(.030,"rotor",.023),(.024,"glass",.031),(.018,"clear",.039)]:
        circle(shell,mat,p,s*.748,.277,1.39*r,r,lift,16 if fine else 10,.003)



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
            for a,b in zip(line,line[1:]):
                stroke(panel, material, [(start + width * i + height * x, y + height * (v - .5))
                                          for x, v in (a,b)], projection, height * .065, lift, count=6)


def number_plate(panel, project, y, fine):
    # Keep the frame and lettering planar across the bumper recess.
    d = project.d
    y = project(0,y)[1]
    z = project(0,.65 if project.rear else .24)[2] + d*.006
    def plate(x,v,lift):
        return (d*x,v,z+d*lift)

    def rim(w,h,lift):
        return [plate(w*i,y+h*j,lift) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1),(-1,-1)]]

    panel.grid([rim(.18,.072,-.075),rim(.18,.072,0),rim(.172,.064,.004)],"black",False,True)
    panel.add(rim(.172,.064,.004)[:-1],[(0,1,2,3)],"plate",False)
    face_text(panel,"REIZ",0,y,.058,plate,"black",.009)
    if fine:
        for x in (-.148,.148):
            ellipse_mesh(panel,"rotor",plate(x,y+.042,.006),(.005,.005,.003),8,4)


def tailpipe(panel, side, fine):
    # A single continuous tube with a rolled lip, following the sweep of
    # the bumper. The return runs inside the recess, behind the visible rim.
    angles = steps(0,2*pi,36 if fine else 18)
    def ring(rx, ry, depth):
        return [(side*(OUTLET_X+rx*cos(a)), OUTLET_Y+ry*sin(a),
                 OUTLET_Z+depth-.32*rx*cos(a)+.12*ry*sin(a)) for a in angles]

    outer = ring(.082,.052,-.011)
    inner = ring(.073,.043,-.006)
    base = ring(.065,.038,-.048)
    panel.grid([ring(.078,.050,-.16), outer], "black", reverse=side>0)
    panel.grid([outer, ring(.082,.052,-.004), ring(.079,.049,0),
                ring(.075,.045,-.001), inner], "chrome", reverse=side>0)
    panel.grid([inner, base], "shadow", reverse=side>0)
    panel.add(base[:-1], [tuple(range(len(base)-1))], "shadow", False, reverse=side<0)


def rear_details(shell, p, fine):
    # Use the bumper's own arc coordinates from trunk to quarter panel.
    # The side of the lamp now ends aft of the filler cap and wheel arch.
    n = 4 if fine else 2
    for side in (-1,1):
        def face(u,y,lift):
            return p(side*u,y,lift)

        def lens(material, limits, lift, bulge=.002):
            band(shell,material,face,limits,lift,side<0,n,bulge)

        lens("black",[(.254,.763,.798),(.288,.721,.835),(.465,.711,.868),
                      (.676,.726,.892),(.843,.760,.904),(.976,.825,.901),
                      (1.064,.889,.895)],.009)
        lens("red",[(.262,.766,.797),(.295,.729,.829),(.47,.721,.862),
                    (.67,.736,.885),(.843,.769,.897),(.976,.831,.894),
                    (1.048,.885,.889)],.014,.004)
        lens("red_lamp",[(.277,.78,.791),(.31,.790,.817),(.51,.823,.850),
                         (.695,.851,.875),(.845,.871,.888),(1.022,.881,.885)],.021)
        lens("clear",[(.299,.770,.779),(.37,.76,.793),(.57,.779,.822),
                      (.737,.809,.851),(.84,.849,.861),(.894,.872,.874)],.022)
        lens("red_lamp",[(.304,.739,.745),(.40,.732,.749),(.657,.750,.783),
                         (.81,.775,.81),(.924,.813,.853),(.998,.872,.879)],.021)
        stroke(shell,"seam",path([(.487,1.012),(.47,.886),(.454,.789),(.448,.700),
               (.390,.65),(.31,.638),(0,.638)],n),face,.0028,.026)
        lens("black",[(.59,.449,.455),(.64,.424,.479),(.806,.426,.474),
                      (.915,.439,.458)],.008)
        lens("red",[(.613,.448,.454),(.66,.433,.469),(.805,.435,.465),
                    (.897,.445,.454)],.014)
        tailpipe(shell,side,fine)

    band(shell,"chrome",p,both([(0,.81,.843),(.30,.824,.852),(.477,.862,.868)]),
         .018,False,4,.004)
    for x,y,w,h in [(0,.925,.069,.042),(0,.921,.017,.034),(0,.938,.056,.017)]:
        stroke(shell,"chrome",[(x+w*cos(a),y+h*sin(a)) for a in steps(0,2*pi,28)[:-1]],
               p,.0045,.013,True)
    number_plate(shell,p,.728,fine)



def ellipse_mesh(batch, material, center, extent, longitudinal=16, vertical=9):
    rows = []
    for j in range(vertical + 1):
        y = -cos(pi*j/vertical)
        rim = sin(pi*j/vertical)
        rows.append([(center[0] + extent[0]*rim*cos(2*pi*i/longitudinal),
                      center[1] + extent[1]*y, center[2] + extent[2]*rim*sin(2*pi*i/longitudinal))
                     for i in range(longitudinal+1)])
    batch.grid(rows, material)


def turned(batch, material, rings, side, segments):
    # Clockwise (outboard depth, radius) profile. Share the seam for smooth reflections.
    circle = [(cos(2*pi*i/segments), sin(2*pi*i/segments)) for i in range(segments)]
    vertices, faces = [], []
    for row, (depth, radius) in enumerate(rings):
        start = len(vertices)
        vertices.extend((side*depth, radius*c, radius*s) for c, s in (circle if radius else [(0, 0)]))
        if row:
            for i in range(segments):
                j = (i+1) % segments
                a = (prev+i, prev+j) if rings[row-1][1] else (prev,)
                b = (start+j, start+i) if radius else (start,)
                faces.append(a+b)
        prev = start
    batch.add(vertices, faces, material, reverse=side < 0)


def build_wheel(materials, steering, suffix, side, detailed):
    parent = pivot("Wheel_" + suffix, steering)
    road = Batch(materials)
    segments = 64 if detailed else 36
    tread = [(-.075, TIRE_RADIUS)]
    if detailed:
        for x in (-.056, -.019, .019, .056):
            tread.extend([(x-.003, TIRE_RADIUS), (x-.002, .330), (x+.002, .330), (x+.003, TIRE_RADIUS)])
    tread.append((.075, TIRE_RADIUS))
    turned(road, "tire", [(-.119, .265), (-.119, .294), (-.108, .316), (-.093, .330),
                          *tread, (.093, .330), (.108, .316), (.119, .294), (.123, .265)], side, segments)
    turned(road, "black", [(-.114, 0), (-.114, .269), (.056, .251), (.056, .242),
                           (-.098, .242), (-.098, 0)], side, segments)
    # Rolled silver lip, deep polished step, then the gold fastener land.
    turned(road, "chrome", [(.111, .263), (.127, .272), (.133, .271), (.135, .266),
                            (.133, .259), (.125, .256), (.078, .250), (.068, .245),
                            (.054, .243)], side, segments)
    turned(road, "alloy", [(.039, .226), (.044, .245), (.065, .246), (.069, .241),
                           (.069, .233), (.074, .226), (.069, .222), (.039, .226)], side, segments)
    turned(road, "rotor", [(-.031, 0), (-.031, .193), (-.018, .193), (-.018, 0)], side, segments)
    turned(road, "alloy", [(-.023, .061), (.028, .065), (.047, .061), (.052, .054),
                           (.052, .030), (.049, .026)], side, segments)
    turned(road, "chrome", [(.047, .029), (.055, .028), (.056, .024), (.053, .022)], side, segments)
    turned(road, "black", [(.054, .024), (.055, 0)], side, segments)

    # Ten split spokes rise from the recessed hub. Chamfers catch the light on both edges.
    section = [(-1, -.016), (-1, -.004), (-.67, 0), (.67, 0), (1, -.004), (1, -.016)]
    if not detailed:
        section = [(-1, -.016), (-1, 0), (1, 0), (1, -.016)]
    for i in range(10):
        c, s = cos(pi*i/5), sin(pi*i/5)
        for split in (-1, 1):
            rows = []
            for radius, depth, width, spread in [(.053, .037, .008, .008), (.097, .043, .009, .013),
                                                  (.173, .059, .007, .031), (.224, .066, .008, .047)]:
                row = []
                for lateral, inset in section:
                    t = split*spread + lateral*width
                    row.append((side*(depth+inset), radius*c-t*s, radius*s+t*c))
                rows.append(row + row[:1])
            road.grid(rows, "alloy", False, reverse=side < 0)
    if detailed:
        for j in range(30):
            angle = 2*pi*j/30
            ellipse_mesh(road, "chrome", (side*.069, .237*cos(angle), .237*sin(angle)), (.004, .004, .004), 6, 3)
        for j in range(5):
            angle = 2*pi*j/5 + pi/10
            ellipse_mesh(road, "black", (side*.052, .042*cos(angle), .042*sin(angle)), (.006, .008, .008), 8, 4)
    rotor = Batch(materials)
    ellipse_mesh(rotor, "caliper", (-side*.013, .015, .160), (.024, .073, .034), 14 if detailed else 8, 6)
    rotor.write("Caliper_" + suffix, steering)
    road.write("Tire_" + suffix, parent)


def assemble(detailed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = palette()
    root = pivot("Toyota_Reiz")
    shell = Batch(materials)
    shell_pivot = pivot("Shell", root)
    bpy.context.preferences.filepaths.save_version = 0
    side_panels(shell, detailed)
    front, rear = End(False), End(True)
    nose = front.build(shell, detailed)
    tail = rear.build(shell, detailed)
    shell.weld_panels()
    front.build_deck(shell, nose, detailed)
    rear.build_deck(shell, tail, detailed)
    build_roof(shell, detailed)
    build_windows(shell, detailed)
    side_trim(shell, detailed)
    front_details(shell, front, detailed)
    rear_details(shell, rear, detailed)
    shell.write("Reiz X130", shell_pivot)
    for axle, end in [(-AXLE, "F"), (AXLE, "R")]:
        for side, flank in [(-1, "L"), (1, "R")]:
            suffix = end + flank
            steer = pivot("Steer_" + suffix, root, (TRACK_HALF * side, TIRE_RADIUS, axle))
            # Blender -Y is Godot +Z: camber belongs to the knuckle, before axle roll.
            steer.rotation_euler.y = -side * (6.0 if end == "F" else 8.5) * pi / 180.0
            steer.location.z += .008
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
