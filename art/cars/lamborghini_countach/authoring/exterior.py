"""Countach QV bodywork. Dimensions in metres. The wheel axle and the body have independent pivots."""
import math
from geometry import V, X, Y, Z, TAU, Batch, node, box, cyl, tube, prism, interp, curve_corners
from finish import *

# Longitudinal sections: station, body half-width, central deck height, shoulder height.
SECTIONS = [
    (-2.10,.765,.390,.373), (-2.03,.845,.408,.394), (-1.82,.875,.445,.43),
    (-1.60,.881,.485,.499), (-1.22,.89,.551,.563), (-.94,.875,.609,.610),
    (-.70,.863,.627,.643), (-.20,.853,.660,.688), (.38,.855,.713,.733),
    (.80,.899,.760,.768), (1.20,.913,.796,.787), (1.67,.919,.792,.776),
    (1.94,.893,.770,.747), (2.045,.825,.731,.702), (2.07,.78,.696,.679)]
AXLES = [(-1.225,.306,.354,.946), (1.225,.326,.369,.995)]
BOTTOM = .167
# Windshield base to rear window. The deck meets the greenhouse only along this sill.
CABIN_OPENING = [(-1.068,0),(-1.039,.32),(-.981,.786),(-.710,.822),(.26,.82),
                 (.56,.78),(.697,.735),(.797,.390),(.846,0)]


def section(z, col):
    return interp(z, [(row[0], row[col]) for row in SECTIONS])


def arch(z):
    for center, y, radius, width in AXLES:
        d = abs(z-center)
        if d <= radius:
            return y+math.sqrt(max(0, radius*radius-d*d))
    return BOTTOM


def shoulder(z):
    return max(section(z, 3), arch(z)+.018)


def side_point(s, z, y, extra=0.0):
    top = shoulder(z)
    # Subtle inward tuck below the door's waist, almost vertical at the wheel openings.
    inset = .045 * max(0., min(1., (top-y)/(top-BOTTOM)))
    return V((s*(section(z,1)-inset+extra), y, z))


def deck(z, x):
    w = section(z, 1)
    t = min(1., abs(x)/w)
    return V((x, interp(t, [(0,section(z,2)), (.65, section(z,2)-.005),
                            (.87,shoulder(z)+.010), (1,shoulder(z))]), z))


def polystrip(g, rows, material, normal):
    for a,b in zip(rows, rows[1:]):
        for i in range(len(a)-1):
            g.face([a[i],a[i+1],b[i+1],b[i]], material, normal)


def body_skin(g, trim, lod):
    stations = {r[0] for r in SECTIONS}
    stations.update(z for z, width in CABIN_OPENING)
    for center,y,radius,width in AXLES:
        for i in range(13 if lod else 25):
            steps = 12 if lod else 24
            stations.add(round(center-radius*math.cos(math.pi*i/steps), 8))
        stations.update([center-radius-.002, center+radius+.002])
    stations = sorted(stations)
    for s in (-1,1):
        sides, tops, well, inner_door = [], [], [], []
        for z in stations:
            w = section(z,1)
            low, top = arch(z), shoulder(z)
            middle = low+(top-low)*.53
            sides.append([side_point(s,z,y) for y in (low,middle,top)])
            aperture = interp(z,CABIN_OPENING)
            tops.append([deck(z,s*max(aperture,w*t)) for t in (0,.65,.87,1)])
            if aperture > 0:
                p = deck(z,s*aperture)
                inner_door.append([p, p-Y*.034-s*X*.012, V((p.x*.94,.299,z))])
            well.append([side_point(s,z,low), V((s*(w-.19), low,z))])
        polystrip(g,sides,COAT,s*X)
        polystrip(g,tops,COAT,Y)
        polystrip(trim,well,GRILLE,-Y)
        polystrip(trim,[r[:2] for r in inner_door],PAD,-s*X)
        polystrip(trim,[r[1:] for r in inner_door],SEAT,-s*X)
        for a,b in zip(stations,stations[1:]):
            # Only the inner tub spans the wheel aperture.
            if max(arch(a),arch(b)) > BOTTOM+.015:
                p, q = [V((s*(section(t,1)-.20),arch(t),t)) for t in (a,b)]
                trim.face([p,q,(q.x,BOTTOM,b),(p.x,BOTTOM,a)],GRILLE,s*X)
        for z, facing in [(-2.10,-Z),(2.07,Z)]:
            w = section(z,1)
            for a,b in [(0,.65),(.65,.87),(.87,1)]:
                g.face([deck(z,s*w*a), deck(z,s*w*b), (s*(w-.04)*b,BOTTOM,z), (s*(w-.04)*a,BOTTOM,z)],COAT,facing)
    box(trim,(0,.164,0),(1.39,.062,3.95),GRILLE,.023)


def arches_and_sills(g, trim, s, lod):
    for center, hub_y, rad, width in AXLES:
        # The angular body-coloured bolt-on arches wrap around the opening and reach the skirt.
        arcs = [(-1.07, BOTTOM+.009),(-1.025,hub_y+.04),(-.86,hub_y+rad*.53),
                (-.49,hub_y+rad*.87),(-.24,hub_y+rad*.99),(.31,hub_y+rad*.98),
                (.70,hub_y+rad*.73),(.99,hub_y+.075),(1.08,BOTTOM+.009)]
        rows = []
        for d,y in arcs:
            z = center+rad*d
            # Inner edge is the tire reveal. The upper shoulder blends into the narrower body skin.
            y = max(y, arch(z)+.003)
            top = y+.042+.016*(1-abs(d))
            rows.append([V((s*(section(z,1)-.033), y-.007, z)),
                         V((s*(width-.008), y-.004, z)),
                         V((s*width, y+.014, z)),
                         V((s*(width-.019), top, center+(z-center)*1.095)),
                         deck(center+(z-center)*1.15, s*section(center+(z-center)*1.15,1)*.937)-Y*.002])
        for i in range(4):
            polystrip(g, [row[i:i+2] for row in rows], GRILLE if i == 0 else COAT, (s,.10 if i < 2 else .9,0))
        if not lod:
            for j in (1,3,5,7):
                p = rows[j][3].lerp(rows[j][2],.48)
                cyl(trim,p,p+s*X*.0015,.006,TRIM,8)
    sections = [(-.86,.876,.215),(-.71,.942,.207),(.25,.954,.221),(.75,.979,.244),(.83,.906,.258)]
    rails = []
    for z,w,y in sections:
        rails.append([(s*(w-.085),.136,z),(s*(w-.008),.135,z),(s*w,y-.025,z),
                      (s*(w-.02),y,z),(s*(section(z,1)-.030),y+.030,z)])
    polystrip(g,rails,COAT,(s,.21,0))
    polystrip(trim,[[V(r[1])-Y*.013,V(r[2])-Y*.018] for r in rails],TRIM,s*X)


def seams_and_ducts(g,t,s,lod):
    def side(z,y,off=.008): return side_point(s,z,y,off)
    outline = [(-.79,.59),(-.734,.355),(-.65,.247),(.27,.272),(.425,.362),(.54,.710)]
    tube(t,[side(z,y) for z,y in outline],.006,SEAL,5)
    # The NACA duct tapers to a point on the door and ends in a deep, squared throat.
    duct = [(-.42,.525),(-.14,.506),(.28,.497),(.51,.411),(.675,.392),(.657,.648),
            (.494,.635),(.25,.585),(-.03,.563)]
    lip = [side(z,y,.013) for z,y in duct]
    center = sum(lip, V((0,0,0)))/len(lip)
    upper = [center+(p-center)*1.075+s*X*.002 for p in lip]
    for i,p in enumerate(lip):
        j=(i+1)%len(lip)
        g.face([upper[i],upper[j],lip[j],p],COAT,s*X)
    t.face(lip,TRIM,s*X)
    throat = [side(z,y,.022) for z,y in [(.497,.466),(.652,.413),(.635,.628),(.59,.621)]]
    t.face(throat,GRILLE,s*X)
    tube(t,lip,.005,SEAL,5,closed=True)
    handle = side(.38,.684,.014)
    box(t,handle,(.017,.024,.124),SEAL,.006)
    if not lod:
        badge(t,side(-.58,.327,.012),.094,.019,(5,878,519,987),s*X)


def canopy(g,t,glass,lod):
    # Three-piece side windows sit between a wraparound windscreen and wide body-colour buttresses.
    base = [(-.982,.613,.792), (-.78,.632,.837), (.40,.745,.828), (.685,.767,.773)]
    for s in (-1,1):
        nose = V((s*.792,.615,-.982)); top = V((s*.627,1.047,-.012))
        rear = V((s*.600,1.074,.443)); hip = V((s*.790,.762,.72))
        mid = V((s*.832,.714,.27))
        pane = [nose,top,rear,hip,mid,V((s*.836,.643,-.66))]
        glass.face(pane,GLASS,s*X)
        for a,b,radius,material in [(nose,top,.023,COAT),(top,rear,.026,COAT),(rear,hip,.043,COAT),
                                      (hip,mid,.014,SEAL),(mid,pane[-1],.014,SEAL),(pane[-1],nose,.013,SEAL)]:
            tube(g if material == COAT else t,[a,b],radius,material,6)
        # Horizontal two-piece side glass and rear fixed quarter.
        low_front=nose.lerp(top,.205); low_rear=hip.lerp(rear,.38)
        tube(t,[low_front+s*X*.006,low_rear+s*X*.006],.007,SEAL,5)
        tube(t,[V((s*.648,1.043,.309)),mid+s*X*.001],.011,SEAL,6)
        # Flying buttress fans out towards the engine cover.
        g.face([rear,hip,V((s*.845,.783,1.48)),V((s*.661,.843,.934))],COAT,(s,.5,0))
        g.face([rear,V((s*.661,.843,.934)),V((s*.452,.797,.952)),V((s*.476,1.05,.445))],COAT,Y)
        g.face([V((s*.476,1.05,.445)),V((s*.452,.797,.952)),V((s*.374,.788,.791))],TRIM,(-s,.2,0))
    # Cross-car roof crown and gentle curvature across the screen.
    roof_rows, screen_rows, back_rows = [], [], []
    for tcol in (-1,-.96,-.70,0,.70,.96,1):
        f=abs(tcol)
        roof_rows.append([(tcol*.627,1.047+.014*(1-f),-.012-.024*(1-f)),
                          (tcol*.617,1.082+.012*(1-f),.14),
                          (tcol*.60,1.074+.008*(1-f),.443+.019*(1-f))])
        bottom=V((tcol*.792,.615-.004*(1-f),-.982-.085*(1-f)))
        top=V(roof_rows[-1][0])
        screen_rows.append([bottom, bottom.lerp(top,.5)-Z*.016*(1-f), top])
        back_rows.append([(tcol*.476,1.044,.444), (tcol*.40,.794,.796)])
    polystrip(g,roof_rows,COAT,Y)
    polystrip(glass,screen_rows,GLASS,(0,.7,-1))
    polystrip(glass,back_rows,GLASS,(0,.5,1))
    for row in (0,-1):
        tube(t,[r[row] for r in screen_rows],.011,SEAL,6)
    # The single pantograph wiper rests against the lower windscreen.
    for offset in (0,.019) if not lod else (0,):
        tube(t,[(-.11+offset,.634,-.977),(.10+offset,.649,-.947),(.34,.668,-.891)],.005,TRIM,5)
    tube(t,[(-.02,.675,-.899),(.34,.674,-.886),(.67,.666,-.878)],.008,SEAL,6)


def deck_detail(g,t,s,lod):
    # A black perimeter line follows the luggage lid; air exits at the base of the windscreen.
    outline = [(s*.39,-2.045),(s*.475,-1.86),(s*.535,-1.44),(s*.605,-1.083),(s*.560,-1.058),(0,-1.115)]
    tube(t,[deck(z,x)+Y*.003 for x,z in outline],.005,SEAL,5)
    tube(t,[deck(-2.045,s*.39)+Y*.003,deck(-2.065,0)+Y*.003],.0045,SEAL,5)
    for j in range(5 if not lod else 3):
        z=-1.072+j*.014
        tube(t,[deck(z,s*.27)+Y*.006,deck(z+.012,s*.51)+Y*.006],.004,TRIM,4)
    # Raised air box: open, forward-facing throat above each rear quarter.
    z0,z1=.477,1.073
    front=[(s*.727,.754,z0+.05),(s*.901,.764,z0+.056),(s*.932,.933,z0),(s*.747,.964,z0-.005)]
    back=[(s*.709,.767,z1),(s*.900,.773,z1),(s*.901,.855,z1),(s*.733,.871,z1)]
    front,back=[list(map(V,r)) for r in [front,back]]
    for i in range(4):
        j=(i+1)%4
        g.face([front[i],front[j],back[j],back[i]],COAT,[ -Y, s*X, Y, -s*X ][i])
    c=sum(front,V((0,0,0)))/4
    inset=[c+(p-c)*.78+Z*.007 for p in front]
    for i,p in enumerate(front):
        j=(i+1)%4
        g.face([p,front[j],inset[j],inset[i]],COAT,-Z)
    t.face(inset,GRILLE,-Z)
    if not lod:
        for i in range(1,5):
            a=inset[0].lerp(inset[1],i/5); b=inset[3].lerp(inset[2],i/5)
            tube(t,[a-Z*.001,b-Z*.001],.003,TRIM,4)
    # Louvred panels run along both sides of the raised longitudinal engine cover.
    p=[(s*x,y,z) for x,y,z in [(.49,.819,.95),(.751,.815,.99),(.74,.801,1.85),(.49,.801,1.88)]]
    t.face(p,GRILLE,Y)
    for i in range(9 if not lod else 6):
        z=.97+i*(.855/(9 if not lod else 6))
        prism(t,[(s*.491,.812,z),(s*.738,.809,z+.014),(s*.737,.827,z+.059),(s*.491,.830,z+.048)],(0,-.012,0),TRIM)
    # Rearview mirror with black pedestal and inset separate silver face.
    p=V((s*.987,.786,-.50))
    tube(t,[V((s*.810,.691,-.485)),p-V((s*.031,.020,0))],.023,TRIM,7)
    border=[(s*.093,-.033),(s*.073,.040),(-s*.057,.056),(-s*.097,.020),(-s*.087,-.043)]
    poly=[p+V((x,y,.033)) for x,y in border]
    prism(t,poly,(0,-.005,-.070),TRIM)
    t.face([p+(pt-p)*.83+Z*.009 for pt in poly],MIRROR,Z)


def rear_wing(g,t):
    # Swept delta spoiler: its midsection sweeps forward and the tips drop towards the fenders.
    shapes = [(0,1.075,1.538,1.735),(.29,1.052,1.569,1.792),(.65,1.045,1.695,1.942),
              (.92,1.024,1.767,2.018),(.963,.987,1.799,2.028)]
    for s in (-1,1):
        rows=[]
        for x,y,fore,aft in shapes:
            rows.append([V((x*s,y-.013,fore)),V((x*s,y+.012,fore+.046)),V((x*s,y+.017,aft-.019)),
                         V((x*s,y+.013,aft)),V((x*s,y-.004,aft)),V((x*s,y-.017,fore+.038)),V((x*s,y-.013,fore))])
        polystrip(g,rows,COAT,Y)
        g.face(rows[-1][:-1],COAT,s*X)
        foot=[(s*.46,.795,1.61),(s*.46,.802,1.82),(s*.46,1.048,1.80),(s*.46,1.034,1.675)]
        prism(g,foot,(s*.046,0,0),COAT)
        box(t,(s*.48,.798,1.716),(.074,.021,.238),SEAL,.009)


def front(g,t,s,lod):
    # The chin spoiler projects beyond the narrow belt painted below the position lights.
    rails=[]
    for x,z in [(0,-2.121),(.46,-2.128),(.746,-2.108),(.839,-2.037),(.897,-1.835)]:
        rails.append([(s*x,.126,z+.063),(s*x,.142,z-.014),(s*x,.159,z-.009),
                      (s*x,.222,z+.028),(s*x,.237,z+.047)])
    polystrip(g,rails,COAT,(0,.26,-1))
    t.face([(s*.033,.218,-2.104),(s*.362,.216,-2.104),(s*.433,.295,-2.105),(s*.033,.30,-2.105)],GRILLE,-Z)
    for k in range(3 if not lod else 2):
        y=.228+.020*k
        box(t,(s*.207,y,-2.112),(.303,.005,.013),TRIM)
    for center,width,material in [(.575,.208,CLEAR),(.722,.073,AMBER)]:
        z=-2.107
        box(t,(s*center,.345,z),(width+.014,.074,.016),SEAL,.008)
        box(t,(s*center,.346,z-.010),(width,.054,.009),material,.006)
        if not lod:
            for k in range(1,8):
                x=s*(center-width*.50+width*k/8)
                tube(t,[(x,.322,z-.016),(x,.369,z-.016)],.0018,TRIM,4)
    p=side_point(s,-1.765,.375,.016)
    box(t,p,(.012,.029,.067),AMBER,.005)


def popups(shell,t,s,lod):
    from mathutils import Matrix
    tag='L' if s<0 else 'R'
    hinge=V((s*.617,.478,-1.657))
    hinge.y=deck(hinge.z,hinge.x).y+.008
    pivot=node('PopUp_'+tag,shell,hinge)
    g=Batch('Retractable Carello pair '+tag,pivot)
    def closed(x,z):
        p=deck(z,x)+Y*.008
        return p-hinge
    closed_lid=[closed(s*x,z) for x,z in [(.463,-1.938),(.752,-1.911),(.757,-1.644),(.475,-1.660)]]
    ctr=sum(closed_lid,V((0,0,0)))/4
    t.face([hinge+ctr+(p-ctr)*1.07-Y*.002 for p in closed_lid],GRILLE,Y)
    opening=Matrix.Rotation(math.radians(62),3,'X')
    top=[opening@p for p in closed_lid]
    a,b,c,d=top
    prism(g,top,(0,-.010,.002),COAT)
    sill_a,sill_b=a-Y*.123+Z*.013,b-Y*.123+Z*.013
    g.face([a,b,sill_b,sill_a],SEAL,-Z)
    g.face([a,sill_a,d],TRIM,-s*X)
    g.face([b,c,sill_b],TRIM,s*X)
    middle=(a+b+sill_a+sill_b)*.25
    for i in (-1,1):
        p=middle+s*X*.069*i-Z*.008
        cyl(g,p+Z*.009,p,.055,TRIM,14 if lod else 32)
        cyl(g,p-Z*.001,p-Z*.006,.048,HEAD,14 if lod else 32)
        if not lod:
            for j in range(-3,4):
                xx=.011*j
                hh=math.sqrt(.044**2-xx**2)
                tube(g,[p+V((xx,-hh,-.0067)),p+V((xx,hh,-.0067))],.0014,CLEAR,4)
    node('Headlamp_'+tag,pivot,middle-Z*.040)
    g.finish()


def rear_end(g,t,lod):
    # Separate coupes of paint frame the recessed black tail panel and the six-cell Carello lamps.
    box(t,(0,.547,2.074),(1.577,.214,.025),TRIM,.025)
    box(t,(0,.522,2.091),(.451,.125,.014),GRILLE,.01)
    badge(t,(0,.531,2.100),.328,.082,(661,522,1008,608))
    badge(t,(0,.637,2.092),.245,.034,(9,702,507,772))
    for s in (-1,1):
        outline=[(s*.342,.459,2.095),(s*.708,.462,2.095),(s*.775,.550,2.095),
                 (s*.754,.632,2.095),(s*.337,.632,2.095)]
        prism(t,outline,(0,0,-.025),GRILLE)
        cells=[(.346,.453,CLEAR),(.456,.625,STOP),(.628,.741,AMBER)]
        for left,right,mat in cells:
            corner=.044 if right>.7 else 0
            y=.482
            t.face([(s*left,y,2.098),(s*(right-corner),y,2.098),(s*right,y+corner*1.28,2.098),
                    (s*right,.613,2.098),(s*left,.613,2.098)],mat,Z)
            if not lod:
                for i in range(1,7):
                    x=left+(right-left)*i/7
                    low=max(y,y+max(0,x-(right-corner))*1.3)
                    tube(t,[(s*x,low,2.099),(s*x,.611,2.099)],.0017,TRIM,4)
            tube(t,[(s*left,.561,2.101),(s*right,.561,2.101)],.003,SEAL,5)
        box(g,(s*.46,.371,2.071),(.657,.119,.120),COAT,.024)
        box(t,(s*.524,.313,2.102),(.433,.046,.055),SEAL,.013)
        for j in (-1,1):
            p=V((s*(.374+j*.050),.241,2.088))
            # Hollow, double-walled stainless exhaust tip.
            n=12 if lod else 24
            for i in range(n):
                a,b=TAU*i/n,TAU*(i+1)/n
                va,vb=V((math.cos(a),math.sin(a),0)),V((math.cos(b),math.sin(b),0))
                t.face([p+va*.044-Z*.14,p+vb*.044-Z*.14,p+vb*.044+Z*.04,p+va*.044+Z*.04],LIP,va,True)
                t.face([p+va*.044+Z*.04,p+vb*.044+Z*.04,p+vb*.036+Z*.04,p+va*.036+Z*.04],LIP,Z)
                t.face([p+va*.036+Z*.04,p+vb*.036+Z*.04,p+vb*.032-Z*.034,p+va*.032-Z*.034],GRILLE,-va)
            cyl(t,p-Z*.046,p-Z*.034,.036,GRILLE,n)
    badge(t,(.55,.677,2.076),.245,.035,(9,788,503,863))
    # A raised intake plenum under the distinctive QV rear engine hatch.
    for s in (-1,1):
        parts = [(.81,.794,.32,.39),(.95,.874,.33,.43),(1.19,.917,.285,.418),
                 (1.55,.912,.265,.403),(1.76,.842,.24,.398),(1.88,.803,.23,.39)]
        rows=[[(0,y+.009,z),(s*top,y,z),(s*outer,y-.054,z),(s*(outer+.023),.797,z)] for z,y,top,outer in parts]
        polystrip(g,rows,COAT,(s*.3,1,0))
        for k in range(4 if lod else 6):
            z=1.073+k*(.455/(4 if lod else 6))
            box(t,(s*.221,.916,z),(.107,.009,.023),TRIM,.004)
    rear_wing(g,t)


def tires_and_dials(s, tag, root, rear, lod):
    z,h,_,_=AXLES[1 if rear else 0]
    track=.797 if rear else .785
    steer=node('Steer_'+tag,root,(s*track,h,z))
    spin=node('Wheel_'+tag,steer)
    g=Batch('Campagnolo '+tag,spin)
    width=.167 if rear else .119
    n=28 if lod else 64
    def cart(d,r,a):
        return V((s*d,r*math.cos(a),r*math.sin(a)))
    def ring(profile,mat,smooth=True):
        for (d,r),(e,q) in zip(profile,profile[1:]):
            for i in range(n):
                a,b=TAU*i/n,TAU*(i+1)/n
                # Normal to the cross-section tangent in the meridian plane.
                norm=cart((q-r),d-e,(a+b)/2)
                g.face([cart(d,r,a),cart(e,q,a),cart(e,q,b),cart(d,r,b)],mat,norm,smooth)
    profile=[(-width*.93,.184),(-width,.218),(-width*.99,h-.036),(-width*.80,h-.009),
             (-width*.61,h),(width*.64,h),(width*.83,h-.008),(width,h-.034),
             (width*1.015,.220),(width*.95,.184)]
    # Going from the inner to the outer side gives outward tread normals for a clockwise section.
    ring(list(reversed(profile)),TIRE)
    # Dish lip, barrel and the five *open* telephone dial apertures.
    lip=[(width*.95,.185),(width*1.013,.194),(width*1.028,.192),(width*1.03,.183),
         (width*1.005,.177),(width*.84,.168),(width*.79,.166)]
    ring(list(reversed(lip)),LIP)
    ring([(-width*.51,.179),(width*.81,.166)],ALLOY)
    def face_depth(r):
        return width*.79-.010*(1-abs(r-.124)/.068)
    per_edge=4 if lod else 9
    # Each polar sector is a quad strip between a rounded opening and the sector's perimeter.
    for i in range(5):
        a0=TAU*i/5
        ca,sa=math.cos(a0),math.sin(a0)
        edge=[]
        for j in range(per_edge):
            v=j/per_edge
            edge.append((.166, -.5+v))
        for j in range(per_edge):
            edge.append((.166-(.166-.064)*j/per_edge,+.5))
        for j in range(per_edge):
            edge.append((.064,.5-j/per_edge))
        for j in range(per_edge):
            edge.append((.064+(.166-.064)*j/per_edge,-.5))
        outer,hole,inner=[],[],[]
        for rad,f in edge:
            ang=f*TAU/5
            u,v=rad*math.cos(ang),rad*math.sin(ang)
            phi=math.atan2(v/.040,(u-.116)/.035)
            hu,hv=.116+.035*math.cos(phi),.040*math.sin(phi)
            def local(depth,u,v): return V((s*depth,ca*u-sa*v,sa*u+ca*v))
            outer.append(local(face_depth(rad),u,v))
            hole.append(local(face_depth(math.hypot(hu,hv))+.001,hu,hv))
            inner.append(local(width*.79-.028,.116+(hu-.116)*.95,hv*.95))
        for j,p in enumerate(outer):
            k=(j+1)%len(outer)
            g.face([p,outer[k],hole[k],hole[j]],ALLOY,s*X,True)
            g.face([hole[j],hole[k],inner[k],inner[j]],BRAKE,inner[j].lerp(inner[k],.5)-cart(0,.116,a0))
        bolt=cart(width*.83,.045,a0+.25)
        cyl(g,bolt,bolt+s*X*.014,.0087,LIP,6)
    cyl(g,cart(width*.42,0,0),cart(width*.80,0,0),.0645,ALLOY,n)
    cyl(g,cart(width*.801,0,0),cart(width*.91,0,0),.032,TRIM,n)
    cyl(g,cart(width*.912,0,0),cart(width*.927,0,0),.020,GOLD,16)
    cyl(g,cart(-.035,0,0),cart(.008,0,0),.148,BRAKE,n)
    if not lod:
        for r,d in [(.224,width*1.014),(.254,width*1.015)]:
            ring([(d-.003,r-.002),(d,r),(d-.003,r+.002)],TIRE)
        for j in range(52):
            ang=j*TAU/52
            for k in (-1,1):
                g.face([cart(k*width*.06,h+.0003,ang),cart(k*width*.60,h+.0003,ang+.022),
                        cart(k*width*.72,h-.0038,ang+.04),cart(k*width*.72,h-.0038,ang+.052),
                        cart(k*width*.60,h+.0003,ang+.034),cart(k*width*.06,h+.0003,ang+.012)],
                       GRILLE,(0,math.cos(ang),math.sin(ang)))
    g.finish()


def inside_silhouette(g,lod):
    box(g,(0,.298,-.12),(1.50,.034,1.65),GRILLE,.018)
    box(g,(0,.538,.648),(1.48,.48,.119),PAD,.038)
    box(g,(0,.445,-.02),(.185,.25,.91),PAD,.022)
    box(g,(0,.580,-.16),(.124,.012,.108),ALLOY,.011)
    tube(g,[(.010,.585,-.181),(.002,.685,-.163)],.008,LIP,8)
    cyl(g,(.002,.673,-.163),(.002,.705,-.163),.019,SEAL,16)
    for s in (-1,1):
        x=s*.356
        box(g,(x,.435,.076),(.405,.105,.433),SEAT,.042)
        seat=[(x+dx,y,z) for dx,y,z in [(-.213,.45,.192),(.213,.45,.192),(.190,.765,.340),
              (.142,.897,.389),(-.142,.897,.389),(-.190,.765,.340)]]
        prism(g,seat,(0,-.015,.070),SEAT)
        for edge in (-1,1):
            xc=x+edge*.171
            bolster=[(xc-edge*.039,.482,.175),(xc+edge*.028,.475,.149),
                     (xc+edge*.021,.776,.301),(xc-edge*.016,.793,.321)]
            prism(g,bolster,(0,.004,.069),SEAT)
            box(g,(xc,.489,-.010),(.072,.071,.334),SEAT,.026)
        box(g,(x,.864,.378),(.242,.106,.067),SEAT,.027)
        if not lod:
            for dx in (-.087,-.043,0,.043,.087):
                tube(g,[(x+dx,.484,.206),(x+dx,.725,.316),(x+dx,.785,.347)],.004,PAD,5)
    box(g,(0,.650,-.660),(1.445,.105,.38),PAD,.045)
    box(g,(-.323,.738,-.578),(.376,.102,.172),TRIM,.026)
    ctr=V((-.335,.628,-.34))
    ring=[ctr+V((.143*math.cos(i*TAU/30),.136*math.sin(i*TAU/30),-.041*math.sin(i*TAU/30))) for i in range(30)]
    tube(g,ring,.014,SEAL,6,True,ref=Z)
    for angle in (.18,math.pi-.18,-math.pi/2):
        tube(g,[ctr,ctr+V((.135*math.cos(angle),.128*math.sin(angle),-.039*math.sin(angle)))],.012,TRIM,6)


def exterior(lod):
    root=node('Countach')
    shell=node('Shell',root)
    g,t,glass=Batch('Bertone coachwork',shell),Batch('Fixtures and openings',shell),Batch('Canopy glazing',shell)
    body_skin(g,t,lod)
    canopy(g,t,glass,lod)
    for s,tag in [(-1,'L'),(1,'R')]:
        front(g,t,s,lod)
        popups(shell,t,s,lod)
        arches_and_sills(g,t,s,lod)
        seams_and_ducts(g,t,s,lod)
        deck_detail(g,t,s,lod)
        tires_and_dials(s,'F'+tag,root,False,lod)
        tires_and_dials(s,'R'+tag,root,True,lod)
    # Tapered shield on the forward luggage lid.
    center=deck(-1.958,0)+Y*.004
    def hood_uv(u,v):
        x=(u-590)*.00066; z=center.z+(v-575)*.00065
        return deck(z,x)+Y*.004
    shield=[(543,531),(571,519),(605,520),(636,531),(631,582),(617,610),(590,631),(560,610),(547,583)]
    t.face([hood_uv(x,y) for x,y in shield],PRINT,Y,uv=[(x/1024,1-y/1024) for x,y in shield])
    rear_end(g,t,lod)
    inside_silhouette(t,lod)
    for batch in (g,t,glass): batch.finish()
