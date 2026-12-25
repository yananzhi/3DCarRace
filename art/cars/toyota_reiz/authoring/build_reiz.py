"""Build the 2013 Reiz rig with Blender 4.5: blender -b --python build_reiz.py"""
from math import cos, exp, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parents[1]
AXLE = 1.425
TIRE_RADIUS = 0.334
TRACK_HALF = 0.796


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
        "paint": ("Reiz Bodycoat X130", (.31, .32, .34), .34, .32),
        "trim": ("Graphite Interior", (.023,.029,.034), .02,.82),
        "glass": ("Deep Blue Gray Glazing", (.016, .024, .032), .29, .16),
        "black": ("Grille and ABS", (.011, .015, .022), .10, .67),
        "seam": ("Weatherstrip", (.051, .053, .058), .08, .63),
        "chrome": ("Satin Nickel and Polished Trim", (.53, .58, .67), .78, .22),
        "white_lamp": ("Reiz Headlamp Accent", (.74, .86, 1.0), .18, .28, .19),
        "clear": ("Optic Silver", (.24, .30, .36), .58, .20),
        "red": ("Red Acrylic", (.32, .015, .021), .22, .29),
        "red_lamp": ("Reiz Stop Light", (.76, .034, .042), .26, .29, .08),
        "tire": ("Tire Rubber", (.009, .010, .014), 0.0, .86),
        "alloy": ("Split Spoke Alloy", (.16, .17, .19), .73, .23),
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
        if axis is None:
            axis = Vector((0, 1, 0)) if abs(tangent.y) < .88 else Vector((0, 0, 1))
        side = tangent.cross(axis).normalized()
        axis = side.cross(tangent).normalized()
        rows.append([point + radius * (side*cos(a) + axis*sin(a)) for a in steps(0, 2*pi, count)])
    if closed:
        rows.append(rows[0])
    panel.grid(rows, material)


# Centre of the bonnet / deck, top of fender, width at the shoulder.
SECTIONS = [
    (-2.33,.667,.758,.882), (-2.20,.746,.788,.882), (-2.04,.808,.827,.882),
    (-1.84,.861,.854,.882), (-1.43,.918,.893,.897), (-1.05,.964,.926,.883),
    (-.80,.989,.942,.877), (-.42,.996,.960,.872), (.30,1.010,.984,.873),
    (.84,1.025,1.000,.883), (1.40,1.066,1.014,.897), (1.74,1.069,1.009,.894),
    (1.94,1.056,1.000,.889), (2.26,1.046,.978,.889), (2.48,1.039,.973,.889)
]
# Fraction of shoulder height and rolling offset across the doors.
FLANK = [
    (.00,-.084), (.19,-.062), (.225,-.039), (.25,-.032), (.268,-.033),
    (.286,-.046), (.304,-.046), (.35,-.035), (.47,-.017), (.60,-.006),
    (.72,.001), (.805,.002), (.858,.000), (.90,-.005), (.915,-.007),
    (.938,-.014), (.960,-.029), (.967,-.033), (.987,-.041), (1.,-.055)
]
JOINS = (-1.84, 1.94)


def flank(z, y):
    _, h, w = interpolate(SECTIONS, z)
    t = y / h
    radius = sqrt((abs(z)-AXLE)**2 + (y-.342)**2)
    flare = 1 - ease((radius-.38)/.19)
    offset = interpolate(FLANK, t)[0]
    shoulder = 1 - ease((t-.87)/.115)
    return w + offset + shoulder*flare*(.010 - .64*offset)


def side_point(z, y, s, offset=0):
    return (s*(flank(z,y) + offset), y, z)


def belt_y(z):
    return interpolate(SECTIONS, z)[1]


def deck(x, z):
    c, h, w = interpolate(SECTIONS, z)
    u = abs(x)/(w-.055)
    # Taper the two hood ridges into the corners of the windscreen.
    r = .62 + .25*ease((z+2.28)/1.52)
    fold = (.027*bell((u-r)/.115) - .009*bell((u-r+.12)/.16))
    return mix(c, h, u**2.45) + fold*ease((-.71-z)/.32)*ease((1-u)/.115)


def side_panels(body, fine):
    # A turned hem at the opening, a narrow bevel and a broad transition
    # into the shoulder. Straight vertical bands resume above the wheel.
    def bands(z):
        h = belt_y(z)
        return [.20,.228,.253,.27,.29,.32,.36,.49,.61,.694,.749] + [
            mix(.749,h,t) for t in [.24,.48,.61,.70,.79,.86,.935,1.]]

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
            edge += [(z,.749) for z in top]
            edge += [(axle+.415,y) for y in bands(axle+.415)[:10][::-1]]
            for z,y in edge:
                dz,dy = z-axle,y-.342
                length = sqrt(dz**2+max(0,dy)**2)
                z0 = axle+dz*.371/length
                y0 = .342+dy*.368/length if dy>=0 else y
                x = flank(z0,y0)
                opening.append([(s*x,y0,z0),(s*(x-.012),y0,z0),
                                (s*.611,y0,z0),(s*.608,.17,z0)])
                row = []
                for t,proud in [(0,0),(.19,.004),(.51,.003),(1,0)]:
                    row.append(side_point(mix(z0,z,t),mix(y0,y,t),s,proud))
                rows.append(row)
            body.grid(rows,"paint",reverse=s>0)
            body.grid([r[:2] for r in opening],"paint",reverse=s<0)
            body.grid([r[1:] for r in opening],"black",reverse=s<0)
            body.grid([[side_point(z,y,s) for y in bands(z)[10:]] for z in top],
                      "paint",reverse=s>0)

        sill = steps(JOINS[0],JOINS[1],40 if fine else 18)
        body.grid([[(s*.61,.172,z), (s*.72,.179,z), side_point(z,.20,s)] for z in sill
                   if -1.051 < z < 1.051], "black",reverse=s>0)
    body.grid([[(-.62,.17,z),(.62,.17,z)] for z in JOINS],"black",reverse=True)


# Developed bumper sections: arc distance from centre, width, longitudinal
# reach and fold into the upper surface. Lamps use the same coordinates.
NOSE = [
    (0,0,2.309,.674), (.23,.230,2.301,.672), (.46,.457,2.276,.689),
    (.61,.598,2.233,.721), (.74,.714,2.173,.759), (.85,.794,2.096,.795),
    (.94,.819,2.014,.828), (1.02,.827,1.936,.844), (1.116,.827,1.84,.854)
]
TAIL = [
    (0,0,2.395,1.028), (.28,.280,2.391,1.024), (.50,.498,2.373,1.015),
    (.66,.647,2.322,1.003), (.77,.736,2.256,.995), (.87,.798,2.176,.992),
    (.97,.824,2.083,.996), (1.06,.833,1.997,.999), (1.117,.834,1.94,1.)
]
# Vertical sections across the bumper, in metres of overhang relative to
# the bonnet / boot edge. Positive is outward from the car.
BOW = [
    (.17,-.057), (.202,-.015), (.225,.013), (.246,.014), (.274,-.005),
    (.34,-.019), (.397,-.010), (.469,.013), (.506,.022), (.533,.019),
    (.558,.008), (.600,-.002), (.655,-.006), (.675,0), (.807,-.032)
]
STERN = [
    (.175,-.140), (.209,-.102), (.265,-.067), (.322,-.037), (.389,-.012),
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

    def __call__(self, u, y, lift=0):
        a = abs(u)
        x, z, h = interpolate(self.curve, a)
        corner = ease((a-.59)/.48)
        # From the central face into the returns beside the wheel opening.
        dz = interpolate(self.section,y)[0]
        if self.rear:
            pocket = (1-ease((a-.236-(y-.65)*.98)/.094))*ease((y-.654)/.045)*(1-ease((y-.864)/.034))
            dz -= .049*pocket
            dz -= .040*ease((.403-y)/.086)*bell((a-.682)/.124)
        else:
            dz -= .033*ease((a-.508)/.24)*bell((y-.345)/.099)
            dz += .017*bell((a-.43-(.478-y)*.85)/.093)*bell((y-.39)/.152)
        x += corner*(flank(self.join,y*belt_y(self.join)/h) - self.curve[-1][1])
        z += dz*(1-corner)
        x += lift*corner
        z += lift*(1-corner*.96)
        return (-x if u < 0 else x, y, self.d*z)


    def edge(self, u):
        return self(u, interpolate(self.curve,abs(u))[2])

    def top(self, u, t, lift=0):
        x, y, z = self.edge(u)
        q = abs(u)/self.length
        w = interpolate(SECTIONS,self.join)[2]-.055
        end_x = (1 if u>=0 else -1)*w*(1.31*q-.31*q**3)
        x = mix(x,end_x,t)
        zz = mix(z,self.join,t)
        base = deck(x,zz)
        if self.rear:
            y = mix(y,base,1-(1-t)**3) + .008*bell((t-.08)/.09)*(1-q**4)*ease(t/.08)
        else:
            y = mix(y,base,1-(1-t)**2)
        return x,y+lift,zz

    def build(self, body, fine):
        knots = [v[0] for v in self.curve]
        half = sample(knots,5 if fine else 3)
        angles = [-a for a in reversed(half[1:])] + half
        levels = [v[0] for v in self.section if .20 < v[0] < self.curve[0][3]]
        rows = []
        for u in angles:
            h = self.edge(u)[1]
            heights = [.20] + levels + steps(levels[-1],h,5)[1:]
            rows.append([self(u,y) for y in heights])
        body.grid(rows,"paint",reverse=not self.rear)
        body.grid([[row[0],(row[0][0]*.765,.17,self.join)] for row in rows],
                  "black",reverse=self.rear)
        body.grid([[self.top(u,t) for u in angles] for t in steps(0,1,13 if fine else 7)],
                  "paint",reverse=self.rear)


# The belt line goes under the glass. No painted sheet across the cabin.
COWL, SHELF = -.872, 1.870


def belt_width(z):
    return interpolate(SECTIONS,z)[2]-.055


def build_deck(body, fine):
    for a,b in [(JOINS[0],COWL),(SHELF,JOINS[1])]:
        rows = []
        n = 26 if fine else 14
        for z in steps(a,b,20 if fine else 10):
            w = belt_width(z)
            rows.append([(x,deck(x,z),z) for x in steps(-w,w,2*n)])
        body.grid(rows,"paint")


# Roof centre, cant rail height. The long backlight runs out on the deck,
# well behind the small fixed light in the rear door.
ROOF = [
    (COWL,.984,.937), (-.778,1.049,1.00), (-.550,1.199,1.150),
    (-.305,1.338,1.286), (-.173,1.391,1.340), (.025,1.431,1.380),
    (.255,1.445,1.394), (.535,1.438,1.385), (.794,1.402,1.351),
    (1.020,1.343,1.286), (1.295,1.241,1.185), (1.625,1.114,1.066),
    (SHELF,1.06,1.001)
]
DAYLIGHT = [
    (-.778,.016), (-.701,.064), (-.488,.189), (-.310,.277),
    (-.159,.335), (.020,.362), (.23,.368), (.505,.347),
    (.752,.312), (.902,.263), (1.088,.151), (1.284,.013)
]


def rail(z):
    center, y = interpolate(ROOF,z)
    t = (z-COWL)/(SHELF-COWL)
    # Return the roof to the metal at both ends of the glass.
    y += (belt_y(COWL)-ROOF[0][2])*(1-t)**8 + (belt_y(SHELF)-ROOF[-1][2])*t**8
    return center,y


def greenhouse(z, y, side=1, offset=0):
    height = y-belt_y(z)
    tuck = .54 - .15*ease((z-.72)/.68)
    x = belt_width(z) - height*(tuck-.142+.35*height)
    return side*(x+offset),y,z


def roof_point(z,u,offset=0):
    high, h = rail(z)
    x = greenhouse(z,h)[0]
    bow = mix(.018,.052,ease((z-COWL)/.68))*ease((SHELF-z)/.64)*u*u
    return x*u, mix(high,h,u*u)+offset, z+bow*(u*u-1)


def build_roof(panel, fine):
    trans = steps(-.899,.899,24 if fine else 14)
    edges = [-1,-.965,-.938,-.918]
    profiles = edges + trans + [-x for x in reversed(edges)]
    for a,b,pane in [(COWL,-.818,False),(-.818,-.154,True),(-.154,.798,False),
                     (.798,1.754,True),(1.754,SHELF,False)]:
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
        for z in steps(.951,1.64,10):
            stroke(panel,"seam",[(z,u) for u in trans], roof_point,.00085,.001,count=3)
    stroke(panel,"red_lamp",[(1.682,t) for t in steps(-.20,.20,10)],roof_point,.011,-.006)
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
            panel.grid([[plane(z,mix(belt_y(z),rail(z)[1],t),0) for t in steps(0,1,5)]
                        for z in steps(a,b,13 if fine else 7)], "paint",reverse=s>0)
        for low in (True,False):
            rows = []
            for z in zs:
                a,b = (belt_y(z),opening(z,0)[1]) if low else (opening(z,1)[1],rail(z)[1])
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
        panel.grid([[(s*.752,.43,z),(s*.751,.91,z),plane(z,belt_y(z),-.005)]
                    for z in zs], "trim", reverse=s<0)
    for z in [.82,1.13]:
        for s in (-1,1):
            if z == 1.13:
                ellipse_mesh(panel,"trim",(s*.394,1.04,z),(.16,.092,.083),14,7)
    panel.grid([[(x,.97,z) for x in [-.736,.736]] for z in [1.11,SHELF]],"trim")
    panel.grid([[(x,y,z) for x in [-.724,.724]] for z,y in
                [(COWL,.97),(-.836,.979),(-.73,.962),(-.641,.953)]],"trim")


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
            [(-.778,belt_y(-.778)),(-.829,.885),(-.863,.705),(-.849,.422),(-.823,.315),(-.788,.292)],
            [(.296,belt_y(.296)),(.262,.834),(.253,.692),(.271,.434),(.279,.294)],
            [(1.284,belt_y(1.284)),(1.327,.930),(1.312,.833),(1.228,.732),
             (1.117,.641),(1.034,.516),(.962,.338),(.902,.294)],
            [(-.788,.292),(-.356,.289),(.279,.294),(.71,.298),(.902,.294)],
        ]:
            stroke(shell,"seam",path(line,8 if fine else 4),surface,.0032,.002,count=5)
        band(shell,"chrome",surface,[(-.902,.213,.214),(-.852,.214,.239),
             (-.758,.214,.244),(.785,.219,.246),(.881,.219,.237),(.938,.218,.219)],
             .011,s>0,6 if fine else 3,.003)
        for z,y in [(.114,.837),(1.127,.872)]:
            ellipse_mesh(shell,"seam",surface(z,y,-.007),(.013,.048,.091),18,8)
            handle = [(-.119,-.010,.008),(-.103,-.017,.017),(-.055,-.013,.016),
                      (.061,-.013,.016),(.109,-.017,.017),(.121,-.009,.009)]
            band(shell,"chrome",surface,[(z+a,y+b,y+c) for a,b,c in handle],.013,s>0,2,.009)
            if fine:
                stroke(shell,"black",[(z+.067,y-.012),(z+.067,y+.016)],surface,.002,.023)


        if fine and s<0:
            fuel = [(1.461,.955),(1.614,.955),(1.635,.934),(1.635,.838),
                    (1.617,.817),(1.463,.817),(1.443,.838),(1.443,.934),(1.461,.955)]
            stroke(shell,"seam",path(fuel,4),surface,.0024,.002,True,4)
        wing_mirror(shell,s,fine)
    for s in [-1,1]:
        def bonnet(z,u,offset):
            x = s*belt_width(z)*u
            return x,deck(x,z)+offset,z
        stroke(shell,"seam",path([(-1.84,.935),(-1.59,.95),(-1.18,.935),(-.994,.908),
               (COWL,.90)]),bonnet,.003,.001)
    stroke(shell,"black",[(COWL,u) for u in steps(-.90,.90,30)],bonnet,.003,.001)



def wing_mirror(panel, s, fine):
    # Teardrop casing, black underside and a separate rear-facing mirror.
    ellipse_mesh(panel,"black",(s*.807,1.003,-.611),(.102,.042,.071),14,6)
    ellipse_mesh(panel,"black",(s*.836,1.03,-.623),(.046,.051,.042),12,6)
    rings = []
    for x,w,height,z in [(.816,.021,.022,-.617),(.834,.060,.045,-.625),
                         (.876,.080,.063,-.621),(.949,.079,.061,-.598),
                         (1.010,.064,.048,-.575),(1.041,.041,.037,-.57),
                         (1.048,.004,.009,-.56)]:
        rings.append([(s*x,1.064+height*y,z+w*t) for t,y in
                      [(1,.04),(.95,.61),(.65,.91),(.03,1),(-.61,.87),(-.93,.43),
                       (-1,.00),(-1,-.18),(-.86,-.55),(-.47,-.65),(.76,-.62),
                       (.98,-.48),(1,.04)]])
    for a,b,mat in [(0,6,"paint"),(6,7,"clear"),(7,12,"black")]:
        panel.grid([r[a:b+1] for r in rings],mat,reverse=s<0)
    ellipse_mesh(panel,"black",(s*.929,1.073,-.534),(.111,.056,.022),20 if fine else 12,8)
    ellipse_mesh(panel,"clear",(s*.93,1.074,-.527),(.103,.049,.022),20 if fine else 12,8)


def circle(panel, mat, project, x, y, rx, ry, lift, count=20, dome=0):
    points = [project(x,y,lift+dome)] + [project(x+rx*cos(a),y+ry*sin(a),lift)
                                              for a in steps(0,2*pi,count)[:-1]]
    panel.add(points,[(0,1+i,1+(i+1)%count) for i in range(count)],mat,reverse=project.flip)


def both(half):
    return [(-x,*rest) for x,*rest in reversed(half[1:])] + half


def mark_x(shell, project):
    # Keep the original 174 mm X, with the two expanding chamfered tips,
    # dark outline and polished inset. The nose now curves underneath it.
    for layer,key,lift in [(1.18,"black",.044),(1.0,"chrome",.050),(.70,"clear",.053)]:
        for s in (-1,1):
            part = [(-.087,.058),(-.048,.057),(.085,-.057),(.048,-.057)]
            pts = [project(x*layer,.603+s*y*layer,lift) for x,y in part]
            shell.add(pts,[(0,1,2,3)],key,False,reverse=s<0)


def front_details(shell, p, fine):
    # Upper grille: top blade against the bonnet, then a pair of dropped
    # chrome wings wrapping from the badge into each lamp.
    grille = [(0,.474,.675),(.159,.475,.673),(.199,.482,.673),(.276,.521,.674),
              (.346,.552,.679),(.419,.561,.687),(.494,.573,.694)]
    band(shell,"black",p,both(grille),.007,True,4 if fine else 2,.002)
    band(shell,"chrome",p,both([(x,y-.003,y+.019) for x,y,_ in grille]),
         .019,True,3,.006)
    band(shell,"chrome",p,both([(x,h-.019,h) for x,_,h in grille]),
         .015,True,3,.005)
    for y,width in [(.513,.211),(.554,.303),(.596,.448),(.638,.438)]:
        stroke(shell,"seam",[(x,y) for x in steps(-width,width,12)],p,.004,.014,count=4)
        if fine:
            for i in range(-int(width/.049),int(width/.049)+1):
                x = i*.049
                stroke(shell,"rotor",[(x+.008,y+.012),(x-.011,y),(x+.008,y-.011)],
                       p,.0028,.018,count=4)
    lower = [(0,.207,.429),(.24,.208,.428),(.315,.222,.427),(.355,.232,.418),
             (.411,.236,.378),(.508,.233,.289),(.557,.228,.231)]
    band(shell,"black",p,both(lower),.012,True,5 if fine else 3,.002)
    band(shell,"chrome",p,both([(x,y+.001,y+.017) for x,y,_ in lower]),.023,True,4,.004)
    stroke(shell,"seam",[(x,interpolate(lower,abs(x))[1]) for x in steps(-.552,.552,36)],p,.007,.022)
    for y,w in [(.258,.517),(.291,.476),(.324,.437),(.357,.396),(.390,.352)]:
        stroke(shell,"seam",[(x,y) for x in steps(-w,w,20)],p,.004,.017,count=4)
        if fine:
            for i in range(-int(w/.055),int(w/.055)+1):
                x = i*.055
                stroke(shell,"seam",[(x-.024,y),(x,y+.016),(x+.024,y)],p,.002,.017,count=3)
    for s in (-1,1):
        headlamp(shell,p,s,fine)
    mark_x(shell,p)
    number_plate(shell,p,.339,fine)


def headlamp(shell, p, s, fine):
    def local(u,y,lift):
        return p(u*s,y,lift)
    def part(mat,limits,lift,bulge=0):
        band(shell,mat,local,limits,lift,s>0,4 if fine else 2,bulge)
    def line(mat,points,radius,lift):
        stroke(shell,mat,path(points,4 if fine else 2),local,radius,lift,count=5)

    # Lightning-shaped inner notch and the long, swept-back outer tip.
    upper = [(.425,.58,.584),(.495,.582,.682),(.62,.593,.711),
             (.752,.606,.75),(.852,.626,.782),(.927,.689,.79),(.942,.764,.771)]
    lower = [(.544,.532,.534),(.608,.54,.590),(.7,.556,.619),
             (.799,.579,.641),(.863,.62,.645)]
    part("black",upper,.015)
    part("black",lower,.016)


    part("clear",[(.444,.59,.591),(.5,.591,.668),(.625,.608,.696),(.74,.617,.732),
                  (.852,.641,.771),(.916,.70,.779),(.935,.766,.767)],.022,.006)
    part("clear",[(.561,.541,.542),(.633,.552,.62),(.725,.573,.642),
                  (.803,.595,.659),(.858,.637,.666)],.023,.005)
    part("chrome",[(.452,.59,.594),(.513,.596,.65),(.612,.608,.669),(.642,.623,.652)],.035,.003)
    line("chrome",[(.431,.58),(.528,.587),(.612,.599)],.006,.032)
    line("white_lamp",[(.581,.552),(.68,.57),(.798,.601),(.849,.644),(.875,.728)],.007,.036)
    line("chrome",[(.49,.681),(.62,.708),(.756,.742),(.852,.777),(.922,.786)],.007,.028)
    for r,key,lift in [(.064,"chrome",.033),(.056,"black",.039),(.049,"rotor",.044),
                       (.042,"glass",.05),(.035,"clear",.055),(.025,"white_lamp",.060)]:
        circle(shell,key,p,s*.75,.667,1.32*r,r,lift,28 if fine else 14,.003)
    if fine:
        for j in range(6):
            u = .507+.017*j
            line("plate",[(u,.603+(u-.51)*.105),(u+.019,.649+(u-.51)*.177)],.0028,.041)
        washer = [(.636,.482),(.64,.508),(.717,.522),(.73,.516),
                  (.727,.485),(.651,.47),(.636,.482)]
        line("seam",washer,.002,.004)
    # Deep triangular corner vent and recessed fog lamp.
    part("black",[(.542,.332,.334),(.638,.277,.373),(.69,.265,.397),
                  (.816,.27,.453),(.845,.288,.456),(.852,.367,.41)],.012,.003)
    line("seam",[(.586,.349),(.686,.393),(.787,.436),(.838,.45)],.005,.022)
    line("seam",[(.568,.325),(.67,.288),(.791,.293)],.005,.024)
    for r,key,lift in [(.051,"seam",.024),(.042,"chrome",.031),(.035,"glass",.039),
                       (.029,"clear",.043),(.021,"plate",.051)]:
        circle(shell,key,p,s*.763,.348,1.41*r,r,lift,20 if fine else 12,.003)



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


def number_plate(panel, project, y, fine):
    for w,h,mat,lift in [(.218,.079,"black",.045),(.211,.071,"plate",.049)]:
        panel.grid([[(x,v,project(0,y,lift)[2]) for x in (-w,w)]
                    for v in [y-h,y+h]],mat,reverse=not project.flip)

    def plate(x,v,lift):
        return (-x if project.flip else x),v,project(0,y,lift)[2]
    face_text(panel,"REIZ",0,y,.068,plate,"black",.051)


def rear_details(shell, p, fine):
    # Wide, high-set lamps wrap around the deck corners and remain legible
    # from both the rear camera and the rear three-quarter showroom angle.
    def side_project(s):
        def project(z, y, lift):
            return side_point(z, y, s, lift)
        project.flip = s > 0
        return project

    trunk = [(-.50,.827),(-.37,.839),(-.18,.840),(0,.838),(.18,.840),(.37,.839),(.50,.827)]
    for y, width, lift in [(.824,.50,.015),(.793,.48,.016),(.684,.36,.012)]:
        stroke(shell,"seam",[(x,y) for x in steps(-width,width,24)],p,.0035,lift,count=5)
    stroke(shell,"chrome",[(x,.798) for x in steps(-.49,.49,32)],p,.009,.022,count=6)
    for side in (-1,1):
        def face(u,y,lift):
            return p(side*u,y,lift)
        face.flip = side > 0
        band(shell,"black",face,[(.20,.742,.810),(.36,.762,.828),(.57,.772,.844),
                                  (.77,.780,.858),(.84,.800,.855)],.013,side>0,4,.003)
        band(shell,"red",face,[(.22,.753,.795),(.40,.773,.817),(.63,.782,.832),
                                (.79,.791,.845),(.839,.807,.845)],.025,side>0,5,.005)
        band(shell,"red_lamp",face,[(.235,.762,.790),(.43,.779,.810),(.65,.789,.827),
                                     (.80,.798,.839),(.834,.810,.840)],.034,side>0,5,.003)
        band(shell,"clear",face,[(.28,.741,.755),(.46,.758,.766),(.66,.766,.780),
                                  (.79,.778,.803),(.824,.794,.816)],.037,side>0,4,.002)
        q=side_project(side)
        stroke(shell,"chrome",path([(1.35,.804),(1.48,.833),(1.63,.848),(1.79,.849),(1.91,.832)],6),q,.005,.018)
        stroke(shell,"red_lamp",path([(1.42,.811),(1.57,.835),(1.72,.840),(1.86,.827)],6),q,.010,.025)
        stroke(shell,"seam",[(z,.903) for z in steps(1.37,1.71,10)],q,.0025,.006, count=4)
        # Annular outlets lie flush in the rear fascia and extend rearward
        # along Z. Concentric XY rings keep both tips inside the bumper width.
        for dz in (-.060,0,.060):
            cx, cy, cz = side*.68, .305, 2.405+dz
            rings=[]
            for radius, depth in [(.068,-.018),(.068,.025),(.050,.028),(.047,-.015)]:
                rings.append([(cx+radius*cos(a),cy+radius*.68*sin(a),cz+depth)
                              for a in steps(0,2*pi,20 if fine else 12)])
            shell.grid(rings[:3],"chrome",reverse=True)
            shell.grid(rings[2:],"black",reverse=True)
    p.flip=False
    number_plate(shell,p,.674,fine)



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
    rows = [[(side * offset, radius * cos(2*pi*i/segments), radius * sin(2*pi*i/segments))
             for i in range(segments + 1)] for offset, radius in rings]
    batch.grid(rows, material, reverse=side < 0)


def build_wheel(materials, steering, suffix, side, detailed):
    parent = pivot("Wheel_" + suffix, steering)
    road = Batch(materials)
    segments = 64 if detailed else 36
    # Recessed two-piece wheel. The polished lip sits 78 mm ahead of the spoke roots.
    turned(road, "tire", [(-.119, .245), (-.123, .286), (-.115, .309), (-.09, .331),
                          (-.072, .334), (.072, .334), (.097, .329), (.114, .311),
                          (.123, .291), (.123, .251)], side, segments)
    turned(road, "black", [(-.110, .001), (-.109, .241), (.115, .241)], side, segments)
    turned(road, "chrome", [(.045, .226), (.09, .235), (.122, .238), (.133, .246),
                            (.135, .254), (.127, .260), (.116, .258)], side, segments)
    turned(road, "alloy", [(.046, .210), (.052, .218), (.061, .228), (.074, .231)], side, segments)
    turned(road, "rotor", [(-.012, .002), (-.012, .185), (-.004, .185), (-.004, .002)], side, segments)
    turned(road, "alloy", [(.018, .001), (.018, .063), (.047, .061), (.060, .050), (.060, .001)], side, segments)
    turned(road, "chrome", [(.062, .031), (.066, .029), (.066, .025)], side, segments)
    for i in range(5):
        for split in (-1, 1):
            angle = 2*pi*i / 5
            rows = []
            for radius, depth, width, spread in [(.042, .056, .016, .012), (.084, .039, .013, .017),
                                                  (.177, .047, .009, .055), (.221, .068, .009, .075)]:
                row = []
                for lateral, inset in [(-1, -.017), (-1, -.004), (-.72, 0), (.72, 0),
                                       (1, -.004), (1, -.017)]:
                    tangent = split * spread + lateral * width
                    row.append((side * (depth + inset), radius*cos(angle) - tangent*sin(angle),
                                radius*sin(angle) + tangent*cos(angle)))
                rows.append(row)
            road.grid(rows, "alloy", False, reverse=side < 0)
            road.grid([[r[2], r[3]] for r in [[(x + side*.0006, y, z) for x, y, z in r] for r in rows]],
                      "chrome", False, reverse=side < 0)
    if detailed:
        for row in (-.060, -.024, .024, .060):
            turned(road, "black", [(row - .002, .3343), (row + .002, .3343)], side, segments)
        for j in range(25):
            angle = 2*pi*j/25
            ellipse_mesh(road, "chrome", (side*.061, .218*cos(angle), .218*sin(angle)), (.004, .004, .004), 6, 3)
        for j in range(5):
            angle = 2*pi*j/5
            ellipse_mesh(road, "black", (side*.061, .042*cos(angle), .042*sin(angle)), (.006, .008, .008), 8, 4)
    rotor = Batch(materials)
    ellipse_mesh(rotor, "caliper", (side * .012, .015, .154), (.016, .073, .034), 14 if detailed else 8, 6)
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
    build_deck(shell, detailed)
    front, rear = End(False), End(True)
    front.build(shell, detailed)
    rear.build(shell, detailed)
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
