"""Build the Bastion B6 with Blender 4.5+. Run Blender -b -P build_bastion.py."""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from meshkit import *

WHEEL_R = .565
TRACK = 1.035
AXLES = {'F':-2.00, 'M':.19, 'R':1.91}
EYE = V((-.46, 1.79, -.68))
MIRRORS = {
    'L': V((-1.37,1.79,-2.02)),
    'R': V((1.37,1.79,-2.97))
}


def hull(g):
    # Each station defines keel, chine, shoulder and crown. Side sponsons
    # and the deep wheel arches are separate so the tires never pass through a box.
    sections = [
        (-3.11, .88,.70, 1.17,1.04, 1.29,1.00, 1.30,.88),
        (-2.72, .56,.72, 1.24,1.20, 1.40,1.20, 1.47,1.10),
        (-1.87, .50,.72, 1.21,1.21, 1.43,1.225,1.60,1.13),
        (-1.31, .49,.72, 1.20,1.21, 1.43,1.225,2.095,1.015),
        ( 2.51, .49,.72, 1.20,1.21, 1.43,1.225,2.095,1.015),
        ( 2.93, .72,.74, 1.21,1.16, 1.43,1.18,2.00,.98),
        ( 3.01, .80,.76, 1.21,1.10, 1.43,1.12,1.97,.94),
    ]
    rings=[]
    for z, bottom, wb, cy, wc, sh, ws, roof, wr in sections:
        rings.append([V((x,y,z)) for x,y in [
            (-wb,bottom),(wb,bottom),(wc,cy),(ws,sh),(wr,roof),(-wr,roof),(-ws,sh),(-wc,cy)]])
    for station,(a,b) in enumerate(zip(rings,rings[1:])):
        for i in range(8):
            pts=[a[i],a[(i+1)%8],b[(i+1)%8],b[i]]
            direction=sum(pts,ZERO.copy())/4
            direction.y-=1.23
            direction.z=0
            g.face(pts,'sill' if i in (0,1,7) else 'paint',direction)
    for ring,norm in [(rings[0],-Z),(rings[-1],Z)]:
        g.face(ring,'paint',norm)


def fenders(g, s, lod):
    # Continuous sponson lower silhouette sampled at six custom wheel-arch shoulders.
    inner=.67
    start,end=-2.90,2.82
    samples=[(start,.94)]
    for z in AXLES.values():
        samples.append((z-inner-.055,.70))
        for i in range(13 if not lod else 9):
            a=math.pi*(i/(12 if not lod else 8))
            samples.append((z-inner*math.cos(a),.58+inner*math.sin(a)))
        samples.append((z+inner+.055,.70))
    samples.append((end,.86))
    for (z,y),(z2,y2) in zip(samples,samples[1:]):
        # Rails can duck down between tires, but stop above the wheel cutout at its crown.
        top=1.34
        p=[(s*1.245,y,z),(s*1.245,y2,z2),(s*1.245,top,z2),(s*1.245,top,z)]
        g.face(p,'sill',(s,0,0))
        g.face([(s*.79,y,z),(s*1.245,y,z),(s*1.245,y2,z2),(s*.79,y2,z2)],'seam',-Y)
        g.face([(s*1.20,top+.045,z),(s*1.245,top,z),(s*1.245,top,z2),(s*1.20,top+.045,z2)],'raised',Y)
    for z in AXLES.values():
        angles=[math.radians(-1+i*(182/(12 if not lod else 8))) for i in range(13 if not lod else 9)]
        for a,b in zip(angles,angles[1:]):
            p=lambda t,r,x: V((s*x,.58+r*math.sin(t),z-r*math.cos(t)))
            g.face([p(a,.672,1.258),p(b,.672,1.258),p(b,.726,1.258),p(a,.726,1.258)],'edge',(s,0,0))
            g.face([p(a,.726,1.258),p(b,.726,1.258),p(b,.735,1.235),p(a,.735,1.235)],'raised',(s,1,0))
            g.face([p(a,.672,1.258),p(b,.672,1.258),p(b,.672,1.204),p(a,.672,1.204)],'dark',(s,-1,0))
        if not lod:
            for a in [22,56,90,124,158]:
                pt=p(math.radians(a),.70,1.258)
                cylinder(g,pt,pt+X*s*.009,.014,'steel',6,smooth=False)
    for za,zb in [(-1.24,-.53),(.95,1.12)]:
        # Recessed service steps between the axles.
        if zb-za < .2:
            continue
        rail(g,[(s*1.18,.88,za),(s*1.285,.67,za+.05),(s*1.285,.67,zb-.05),(s*1.18,.88,zb)],.024,'shaft',6)
        block(g,(s*1.29,.70,(za+zb)/2),(.13,.038,zb-za-.14),'edge',.009)
        if not lod:
            for k in range(7):
                block(g,(s*1.29,.722,za+.105+k*.083),(.109,.009,.022),'dark')
    for z,w in [(-.93,.69),(1.05,.29)]:
        p=V((s*1.252,1.035,z))
        u=-s*Z
        pts=[p+u*a+Y*b for a,b in octa(w/2,.131,.045)]
        panel(g,pts,(s*.017,0,0),'olive','edge')
        for dz in (-w*.32,w*.32):
            pt=p+u*dz+.024*s*X
            cylinder(g,pt+Y*.073,pt+Y*.073+s*.012*X,.014,'edge',6,smooth=False)
        if w>.4:
            plate(g,'serial',p+s*.019*X,u,Y,.284,.054)
    for z, sign in [(-2.68,-1),(2.59,1)]:
        panel(g,[(s*.84,.82,z),(s*1.245,.82,z),(s*1.23,.38,z+sign*.07),(s*.88,.40,z+sign*.07)],
              (0,0,.025),'rubber')


def side_point(s,y,z,relief=.0):
    return V((s*(1.225-.316*(y-1.43)+relief),y,z))


def side_plate(g,s,y,z,w,h,border,colour,layer=.016,corner=.06):
    u,v = -s*Z, V((-s*.316,1,0))
    p = side_point(s,y,z,layer)
    points=[p+u*a+v*b for a,b in octa(w/2,h/2,min(corner,h*.31,w*.23))]
    panel(g,points,(s*.018,0,0),colour,border)


def side_parts(g, s, lod):
    u,v=-s*Z,V((-s*.316,1,0))
    # Cab window and door, insulated window rabbets and its two strap hinges.
    side_plate(g,s,1.728,-.91,.85,.66,'seam','olive',corner=.14)
    side_plate(g,s,1.844,-.95,.66,.28,'seam','dark',.044,.06)
    side_plate(g,s,1.845,-.95,.59,.211,'edge','glass',.069,.045)
    if not lod:
        p=side_point(s,1.845,-.95,.095)
        polyface(g,p,u,v,[(-.24,.062),(-.18,.09),(.15,.09),(.03,.057)],'glint')
    for z in [-1.29,-.55]:
        if not lod:
            for y in (1.53,1.70):
                pt=side_point(s,y,z,.051)
                cylinder(g,pt-.046*Z,pt+.046*Z,.024,'edge',8)
    p=side_point(s,1.60,-.72,.062)
    rail(g,[p,p+s*.037*X+.011*Y,p+s*.037*X+.011*Y+.13*Z,p+.13*Z],.013,'dark',6)
    # Blast-shaped service panels, narrow cabin ports and amber datum stripe.
    for k,z in enumerate([-.05,.93,1.91]):
        side_plate(g,s,1.725,z,.91,.57,'sill','raised' if k==2 else 'paint',.012,.07)
        if k<2:
            side_plate(g,s,1.88,z,.54,.141,'sill','dark',.045,.031)
            side_plate(g,s,1.888,z,.445,.076,'seam','glass',.071,.02)
            if not lod:
                p=side_point(s,1.89,z,.093)
                polyface(g,p,u,v,[(-.19,.014),(-.16,.023),(.13,.023),(.10,.014)],'glint')
        if not lod:
            for dz in (-.38,.38):
                for yy in (1.50,1.95):
                    p=side_point(s,yy,z+dz,.046)
                    cylinder(g,p,p+s*.009*X,.017,'edge',6,smooth=False)
    plate(g,'side',side_point(s,1.56,.48,.052),u,v,1.23,.228)
    # Hull number uses separate stencil segments; visible at race distances.
    for digit,x in [('0',-.105),('6',.105)]:
        p = side_point(s,1.74,1.93,.058)+u*x
        segments = {
            'top':(0,.129,.131,.032),'mid':(0,0,.127,.032),'low':(0,-.129,.13,.032),
            'tl':(-.071,.067,.029,.103),'tr':(.071,.067,.029,.103),
            'bl':(-.071,-.067,.029,.103),'br':(.071,-.067,.029,.103)}
        for key in (['top','low','tl','tr','bl','br'] if digit=='0' else ['top','mid','low','tl','bl','br']):
            dx,dy,w,h=segments[key]
            roundrect(g,p+u*dx+v*dy,u,v,w,h,.009,'sand')
    for z in [-.21,-.08]:
        p=side_point(s,1.70,2.15,.060)+u*z
        polyface(g,p,u,v,[(-.02,-.106),(.015,-.106),(.085,.106),(.051,.106)],'warm')
    # Rear services: protective grille in a recessed panel and a roof-edge tie-down rail.
    side_plate(g,s,1.73,2.55,.26,.33,'sill','dark',.003,.03)
    for i in range(4 if lod else 7):
        z=2.45+i*(.18/(3 if lod else 6))
        p=side_point(s,1.735,z,.038)
        rail(g,[p-v*.113,p+v*.113],.0095,'edge',5)
    rail(g,[side_point(s,1.37,-.46,.045),side_point(s,1.37,2.62,.045)],.022,'edge',6)
    for z in [-1.70,-1.51,2.28]:
        p=side_point(s,1.37,z,.046)
        roundrect(g,p,u,Y,.095,.045,.009,'signal')
    if not lod:
        for z in [-.03,.87,1.65,2.31]:
            p=side_point(s,2.025,z,.019)
            rail(g,[p-.095*Z,p+s*.041*X-.069*Z,p+s*.041*X+.069*Z,p+.095*Z],.012,'shaft',6)


def windshield(g,lod):
    # The two front panes lie on the sloping cab face. A lip around each pane catches the key light.
    across = X
    up = V((0,.497,.558)).normalized()
    out = V((0,up.z,-up.y))
    for s in (-1,1):
        center=V((s*.533,1.849,-1.594))+out*.018
        def shape(w,h):
            # Slightly narrower near the upper hull edge.
            return [(x*(1-.07*(y/h+.5)),y) for x,y in octa(w/2,h/2,.070)]
        for off,w,h,col,edge in [(0,1.014,.590,'dark','sill'),(.029,.930,.488,'edge','dark'),(.041,.890,.448,'glass','dark')]:
            panel(g,[center+across*x+up*y+out*off for x,y in shape(w,h)],out*.016,col,edge)
        if not lod:
            at=center+out*.059
            polyface(g,at,across,up,[(-.37,.105),(-.30,.173),(.30,.173),(.34,.15),(.02,.105)],'glint')
            # The idle wipers lie on the lowest edge of the glass.
            rail(g,[at+across*s*.29-up*.18,at-across*s*.08-up*.13],.013,'dark',6)
            rail(g,[at+across*s*.08-up*.15,at-across*s*.278-up*.103],.012,'seam',6)
    # Two longitudinal seams and raised access panel across the nose deck.
    hood_up=V((0,.13,.85)).normalized()
    hood_n=V((0,hood_up.z,-hood_up.y))
    at=V((0,1.538,-2.28))+hood_n*.012
    for s in (-1,1):
        pts=[at+X*s*x+hood_up*z for x,z in ((.047,-.384),(.65,-.34),(.83,.34),(.05,.34))]
        panel(g,pts,hood_n*.013,'paint','olive')
    for s in (-1,1):
        mid=at+s*.88*X
        feet=[mid+hood_up*t+hood_n*.006 for t in (-.16,.13)]
        for pt in feet:
            block(g,pt+hood_n*.018,(.070,.042,.070),'shaft',.009)
        rail(g,[feet[0]+hood_n*.025,feet[0]+hood_n*.091+hood_up*.027,
                feet[1]+hood_n*.091-hood_up*.027,feet[1]+hood_n*.025],.014,'shaft',7)
        if not lod:
            for z in (-.26,.26):
                pt=at+s*.676*X+hood_up*z+hood_n*.033
                cylinder(g,pt,pt+hood_n*.009,.019,'steel',6,smooth=False)
    for k in range(5 if lod else 9):
        x=-.48+k*(.96/(4 if lod else 8))
        pts=[at+x*X+hood_up*.023,at+x*X+hood_up*.231]
        rail(g,[p+hood_n*.031 for p in pts],.011,'shaft',5)


def face_fittings(g,shell,lod):
    # Prow guard, two protected recessed headlights and bow ID plate.
    block(g,(0,.927,-3.081),(1.86,.13,.16),'sill',.045)
    block(g,(0,1.136,-3.122),(.94,.234,.08),'dark',.044)
    for i in range(3):
        block(g,(0,1.062+i*.064,-3.172),(.78,.021,.032),'steel' if i==2 else 'shaft',.009)
    plate(g,'bow',(0,.929,-3.165),-X,Y,.60,.103)
    for s,side in [(-1,'L'),(1,'R')]:
        # A low wing wrapping around the prow gives a proper shoulder behind each lamp.
        block(g,(s*.861,1.187,-3.115),(.46,.229,.135),'sill',.042)
        block(g,(s*.861,1.186,-3.188),(.399,.178,.025),'seam',.018)
        for i in (-1,1):
            x=s*.86+i*.091
            cylinder(g,(x,1.186,-3.192),(x,1.186,-3.207),.075,'edge',12 if lod else 16)
            cylinder(g,(x,1.186,-3.207),(x,1.186,-3.219),.053,'head',12 if lod else 16)
        rail(g,[(s*.64,1.074,-3.131),(s*.67,1.291,-3.223),(s*1.05,1.291,-3.223),(s*1.077,1.064,-3.102)],.019,'shaft',6)
        block(g,(s*1.061,1.092,-3.149),(.069,.034,.052),'signal',.009)
        node('Headlamp_'+side,shell,(s*.862,1.187,-3.231))
        if not lod:
            hoop(g,(s*.63,.84,-3.081),X,Y,.074,.019,'warm',14,6)
            block(g,(s*.63,.879,-3.060),(.18,.104,.077),'shaft',.017)
            # Bumper corners carry a short strip of chipped ochre visibility paint.
            for i in range(3):
                x=s*(.77+.070*i)
                polyface(g,(x,.930,-3.166),-X,Y,[(-.021,-.045),(.006,-.045),(.037,.045),(.010,.045)],'warm')
    roof(g,lod)
    rear(g,lod)


def roof(g,lod):
    # Padded bolt-on catwalks, two crew hatches, and a fixed, closed studio prop on the roof.
    for s in (-1,1):
        block(g,(s*.882,2.103,.49),(.142,.021,3.55),'sill',.014)
        for z in (-1.02,-.54,.82,1.45,2.07):
            if not lod:
                block(g,(s*.881,2.116,z),(.105,.011,.19),'edge',.014)
                for k in range(3):
                    block(g,(s*.879,2.124,z-.061+.059*k),(.082,.009,.012),'shaft')
        # Strapped long canvas roll over the rear shoulder.
        z=1.620
        p=V((s*.73,2.196,z))
        cylinder(g,p-.64*Z,p+.64*Z,.125,'liner',12 if not lod else 8)
        for dz in (-.46,0,.46):
            cylinder(g,p+(dz-.026)*Z,p+(dz+.026)*Z,.131,'warm',8 if lod else 12)
            if not lod:
                block(g,p+V((s*.1,.065,dz)),(.062,.037,.064),'edge',.006)
        # Rear rail bridged over the hatch rather than fused to its lids.
        rail(g,[(s*.895,2.12,1.11),(s*.895,2.22,1.19),(s*.895,2.22,2.28),(s*.895,2.12,2.34)],.018,'shaft',6)
    for z in (1.35,2.08):
        block(g,(0,2.113,z),(1.0,.044,.60),'dark',.032)
        block(g,(0,2.141,z),(.93,.042,.53),'raised',.027)
        rail(g,[(-.09,2.161,z),(-.07,2.199,z),(.07,2.199,z),(.09,2.161,z)],.012,'shaft',6)
        if not lod:
            for x in (-.32,.32):
                block(g,(x,2.168,z+.17),(.14,.037,.07),'olive',.012)
    # Front hatch set to the driver's side, with a forward marker opposite it.
    cylinder(g,(-.50,2.106,-.91),(-.50,2.141,-.91),.323,'dark',16)
    cylinder(g,(-.50,2.142,-.91),(-.50,2.169,-.91),.293,'raised',16)
    rail(g,[(-.59,2.171,-.98),(-.576,2.208,-.98),(-.434,2.208,-.98),(-.42,2.171,-.98)],.012,'shaft',6)
    block(g,(.57,2.15,-1.05),(.24,.086,.197),'sill',.022)
    block(g,(.57,2.15,-1.152),(.16,.04,.018),'paleglass',.008)
    # Faceted low turret, deliberately sculpted as a single unarticulated arcade silhouette.
    cylinder(g,(0,2.108,.07),(0,2.212,.07),.578,'dark',16 if lod else 24)
    cylinder(g,(0,2.184,.07),(0,2.238,.07),.603,'raised',16 if lod else 24)
    contour=[(-.34,-.56),(.34,-.56),(.55,-.29),(.56,.25),(.32,.47),(-.36,.47),(-.59,.23),(-.57,-.30)]
    rings=[[V((x*scale,y,z*scale+dz)) for x,z in contour]
           for scale,y,dz in [(.91,2.205,.09),(1,2.392,.09),(.79,2.608,.13)]]
    layers(g,rings,'paint',['sill','paint'])
    # Short solid-ended pod. The pale band and inset dark end cap read in silhouette.
    start=V((0,2.391,-.366))
    end=V((0,2.411,-1.13))
    cylinder(g,start,end,.124,'sill',8,radius2=.080,smooth=False)
    cylinder(g,start-.19*Z,start-.245*Z,.112,'raised',8,smooth=False)
    cylinder(g,end+.167*Z,end+.08*Z,.093,'warm',8,smooth=False)
    cylinder(g,end+.075*Z,end-.012*Z,.096,'shaft',8,smooth=False)
    cylinder(g,end-.012*Z,end-.015*Z,.068,'sill',8,smooth=False)
    for s in (-1,1):
        # Two diagonal ochre vehicle-identification flashes on the sides of the prop.
        p=V((s*.503,2.484,.075))
        u=-s*Z
        v=V((-s*.55,1,0))
        for d in (-.085,.01):
            polyface(g,p+u*d+s*.010*X,u,v,[(-.024,-.069),(.018,-.069),(.068,.069),(.026,.069)],'warm')
        if not lod:
            rail(g,[(s*.543,2.436,.28),(s*.550,2.481,.25),(s*.508,2.541,.18)],.011,'shaft',6)
    # Roof applique and opaque glass pods.
    cylinder(g,(-.08,2.605,.18),(-.08,2.643,.18),.238,'raised',12 if lod else 20)
    if not lod:
        rail(g,[(-.15,2.644,.19),(-.14,2.677,.19),(-.015,2.677,.19),(-.004,2.644,.19)],.012,'shaft',6)
    for s in (-1,1):
        pt=V((s*.39,2.47,-.311))
        block(g,pt,(.123,.088,.12),'dark',.012)
        block(g,pt-.062*Z,(.082,.047,.009),'glint',.003)
    # Slim flexible radio whip with a contrasting end cap.
    p=V((.70,2.112,2.27))
    cylinder(g,p,p+.097*Y,.045,'shaft',8)
    tip=p+V((.031,.63,.11))
    cylinder(g,p+.092*Y,tip,.011,'dark',6,radius2=.006)
    cylinder(g,tip-.055*Y,tip+.011*Y,.009,'sand',6)


def rear(g,lod):
    for s in (-1,1):
        x=s*.456
        pts=[(x+a,y,3.015) for a,y in [(-.378,.87),(.378,.87),(.403,1.73),(.302,1.925),(-.302,1.925),(-.403,1.73)]]
        panel(g,pts,(0,0,.035),'sill','seam')
        p=V((x,1.394,3.052))
        roundrect(g,p,X,Y,.676,.901,.075,'raised')
        roundrect(g,p+.004*Z,X,Y,.496,.69,.049,'olive')
        for k in range(3):
            block(g,(x,1.178+k*.16,3.072),(.40,.028,.044),'sill',.011)
        # Door hinge bars and central split are readable in chase view.
        for y in (1.11,1.69):
            block(g,(s*.761,y,3.071),(.183,.043,.051),'edge',.009)
            cylinder(g,(s*.805,y-.066,3.099),(s*.805,y+.066,3.099),.026,'shaft',8)
        rail(g,[(s*.102,1.39,3.069),(s*.102,1.42,3.125),(s*.102,1.62,3.125),(s*.102,1.65,3.069)],.017,'shaft',6)
        # Amber corners and stacked brake optics in tall dark lamp pockets.
        block(g,(s*.993,1.415,3.031),(.203,.426,.089),'dark',.027)
        for j in range(2):
            block(g,(s*.994,1.388+j*.109,3.085),(.144,.068,.022),'stop',.013)
        block(g,(s*.994,1.556,3.087),(.124,.026,.024),'signal',.007)
        block(g,(s*.994,1.289,3.084),(.111,.026,.021),'paleglass',.006)
        block(g,(s*.962,.948,3.046),(.31,.135,.204),'sill',.027)
        cylinder(g,(s*.756,.791,2.968),(s*.756,.791,3.096),.080,'steel',10 if lod else 14)
        cylinder(g,(s*.756,.791,3.096),(s*.756,.791,3.102),.059,'seam',10 if lod else 14)
        for k in range(3):
            x=s*(.90+k*.066)
            polyface(g,(x,.952,3.15),X,Y,[(-.03,-.044),(.006,-.044),(.043,.044),(.007,.044)],'warm')
    block(g,(0,.818,3.037),(1.24,.109,.148),'dark',.028)
    plate(g,'tail',(0,1.835,3.066),X,Y,.72,.102)
    if not lod:
        for k in range(3):
            block(g,(-.37+k*.37,.861,3.112),(.26,.018,.035),'edge',.005)


def exterior_mirror(g,s,lod):
    dest=MIRRORS['L' if s<0 else 'R']
    foot=V((s*1.014,1.505 if s<0 else 1.424,-2.40 if s<0 else -2.79))
    block(g,foot,(.145,.057,.15),'sill',.020)
    rail(g,[foot,foot+V((s*.215,.035,0)),dest+V((0,-.067,.013))],.020,'shaft',8 if not lod else 5)
    block(g,dest,(.212,.139,.096),'sill',.035)
    roundrect(g,dest+Z*.049,X,Y,.169,.100,.017,'mirror')


def wheel(g,s,lod):
    steps=16 if lod else 36
    # Offset axial profile creates a recessed truck rim, crowned sidewall and chunky tread shoulders.
    def lathe(profile,color,smooth=True):
        for (w,r),(ww,rr) in zip(profile,profile[1:]):
            for k in range(steps):
                a,b=TAU*k/steps,TAU*(k+1)/steps
                def p(offset,rad,angle):
                    return V((s*offset,rad*math.sin(angle),rad*math.cos(angle)))
                pts=[p(w,r,a),p(ww,rr,a),p(ww,rr,b),p(w,r,b)]
                dx,dr=ww-w,rr-r
                mid=(a+b)/2
                g.face(pts,color,(s*(-dr),dx*math.sin(mid),dx*math.cos(mid)),smooth=smooth)
    coarse_tire=[(-.157,.271),(-.179,.447),(-.115,.541),(.115,.541),(.179,.447),(.153,.285)]
    fine_tire=[(-.157,.271),(-.181,.329),(-.189,.433),(-.159,.507),(-.115,.541),
               (.115,.541),(.159,.507),(.189,.437),(.183,.346),(.153,.285)]
    lathe(coarse_tire if lod else fine_tire,'rubber')
    lathe([(.153,.285),(.196,.288),(.135,.239)] if lod else [(.153,.285),(.19,.295),(.197,.282),(.172,.253),(.135,.239)],'edge')
    lathe([(.135,.239),(.17,.106)] if lod else [(.136,.239),(.121,.216),(.135,.156),(.172,.109),(.173,.02)],'olive')
    # Chevrons are solid lugs rather than a texture on flat sides.
    for k in range(12 if lod else 30):
        t=TAU*k/(12 if lod else 30)
        for lane in (-1,1):
            ang=t+lane*(.038 if lod else .018)
            sz=.117 if lod else .056
            def p(axial,theta,r):
                return V((s*axial,math.sin(theta)*r,math.cos(theta)*r))
            corners=[(lane*.006,ang-sz),(lane*.135,ang-.072-sz),(lane*.172,ang-.071+sz),
                     (lane*.075,ang+sz+.009),(lane*.011,ang+sz)]
            if lod:
                corners=[(lane*.004,ang-sz),(lane*.157,ang-.064-sz),(lane*.157,ang-.064+sz),(lane*.004,ang+sz)]
            aa=[p(x,a,.533 if abs(x)<.13 else .511) for x,a in corners]
            bb=[p(x,a,WHEEL_R if abs(x)<.13 else .532) for x,a in corners]
            panel_normal=(0,math.sin(ang),math.cos(ang))
            g.face(bb,'tread',panel_normal)
            for j in range(len(aa)):
                ii=(j+1)%len(aa)
                c=(aa[j]+aa[ii]+bb[j]+bb[ii])/4-sum(aa,ZERO.copy())/len(aa)
                g.face([aa[j],aa[ii],bb[ii],bb[j]],'tread',c)
    cylinder(g,(s*.127,0,0),(s*.179,0,0),.139,'sill',12 if lod else 20)
    cylinder(g,(s*.179,0,0),(s*.189,0,0),.090,'edge',8 if lod else 12)
    cylinder(g,(s*.189,0,0),(s*.195,0,0),.069,'shaft',8)
    cylinder(g,(-s*.16,0,0),(-s*.172,0,0),.284,'shaft',14 if lod else 20)
    for i in range(6 if lod else 8):
        a=TAU*i/(6 if lod else 8)
        p=V((s*.150,.183*math.sin(a),.183*math.cos(a)))
        cylinder(g,p,p+s*.021*X,.023 if lod else .028,'edge' if lod else 'dark',6,smooth=False)
        if not lod:
            cylinder(g,p+s*.022*X,p+s*.030*X,.017,'bright',6,smooth=False)
    if not lod:
        lathe([(.184,.37),(.188,.373),(.184,.378)],'ribrubber')
        lathe([(.187,.41),(.191,.415),(.187,.42)],'ribrubber')
        for i in range(16):
            a=TAU*i/16
            def q(theta,r):
                return V((s*.185,math.sin(theta)*r,math.cos(theta)*r))
            g.face([q(a,.461),q(a+.066,.455),q(a+.080,.441),q(a+.014,.446)],'ribrubber',(s,0,0))
    # Small asymmetric yellow inspection stripe makes rolling obvious even at low speeds.
    p=V((s*.194,.258,0))
    polyface(g,p,s*Y,Z,[(-.013,-.027),(.009,-.027),(.009,.034),(-.013,.034)],'signal')


def exterior(lod):
    reset(lod=lod)
    root=node('Bastion B6')
    shell=node('Shell',root)
    hull(Group('Folded monocoque and belly',shell))
    cutouts=Group('Six arched side sponsons and steps',shell)
    sides=Group('Cab doors, observation ports and hull markings',shell)
    fits=Group('Bumpers, lamps and roof fittings',shell)
    wind=Group('Protected windscreens and nose deck',shell)
    windshield(wind,lod)
    face_fittings(fits,shell,lod)
    for s in (-1,1):
        fenders(cutouts,s,lod)
        side_parts(sides,s,lod)
        exterior_mirror(fits,s,lod)
    for axle,z in AXLES.items():
        for s,side in [(-1,'L'),(1,'R')]:
            tag=axle+side
            steer=node('Steer_'+tag,root,(s*TRACK,WHEEL_R,z))
            spin=node('Wheel_'+tag,steer)
            if axle=='F':
                wheel(Group('Stamped all-terrain wheel '+tag,spin),s,lod)
    export_scene('body_race.glb' if lod else 'body.glb','Bastion B6 Race.blend' if lod else 'Bastion B6.blend',(shell,))


def cockpit_frame(g):
    # Driver-relative frame. Side mirrors are visible through the triangular forward side lights.
    left_bottom=V((-.566,-.226,-1.19))
    left_top=V((-.306,.322,-.674))
    right_bottom=V((.781,-.219,-1.29))
    right_top=V((.466,.317,-.773))
    middle_bottom=V((.470,-.225,-1.25))
    middle_top=V((.339,.319,-.739))
    # Headlining, thick brow and raised rubber reveal.
    panel(g,[(-1.37,.311,.61),(1.85,.311,.61),(1.82,.338,-.772),
             tuple(right_top),tuple(left_top),(-1.29,.329,-.670)],(0,.053,0),'liner','pad')
    panel(g,[(-1.32,.350,-.68),(-1.32,.292,-.68),(.13,.294,-.724),
             (1.83,.290,-.783),(1.83,.353,-.783)],(0,0,.074),'pad','sill')
    rail(g,[left_top,middle_top,right_top],.018,'dark',8)
    for lo,hi in [(left_bottom,left_top),(right_bottom,right_top)]:
        out_sign=-1 if lo.x<0 else 1
        # Two edges of a tapered, folded windscreen pillar with a continuous inner seal.
        pts=[lo-X*out_sign*.022,lo+X*out_sign*.038,
             hi+X*out_sign*.046,hi-X*out_sign*.021]
        panel(g,pts,(0,0,.044),'dash','pad')
        rail(g,[lo-X*out_sign*.027+.035*Z,hi-X*out_sign*.026+.035*Z],.009,'dark',6)
        for t in (.19,.82):
            q=lo.lerp(hi,t)+out_sign*.012*X+.051*Z
            cylinder(g,q,q+.0045*Z,.013,'edge',6,smooth=False)
        # The narrow door brow and inner sill leave open side glass around the exterior mirror.
        rail(g,[hi,hi+V((out_sign*.35,.005,.17)),(hi.x+out_sign*.54,.30,.28)],.028,'pad',8)
    rail(g,[middle_bottom,middle_top],.018,'pad',8)
    for a,b,c,d in [(left_bottom,middle_bottom,middle_top,left_top),
                    (middle_bottom,right_bottom,right_top,middle_top)]:
        g.face([a,b,c,d],'film',Z)
    # Broad visor pads and hardware at the front edge of the roof.
    for x,z,w in [(-.25,-.632,.39),(.70,-.741,.46)]:
        block(g,(x,.288,z),(w,.065,.058),'pad',.018)
        for k in (-1,1):
            block(g,(x+k*w*.32,.310,z+.034),(.038,.028,.034),'edge',.006)
    for x in (-.57,-.40,.21,.88,1.01):
        z=-.689-.055*x
        cylinder(g,(x,.301,z+.035),(x,.293,z+.052),.011,'steel',6,smooth=False)
    # Padded side rails return towards the driver, below the mirrors.
    for s in (-1,1):
        w=.90 if s<0 else 1.22
        pts=[(s*w,-.239,-1.48),(s*(w+.25),-.290,-.83),(s*(w+.34),-.32,.20),
             (s*(w+.46),-.53,.20),(s*(w+.45),-.49,-.85),(s*(w+.10),-.43,-1.48)]
        panel(g,pts,(s*.065,-.035,0),'dash','pad')
        rail(g,[(s*w,-.237,-1.48),(s*(w+.25),-.29,-.83),(s*(w+.34),-.32,.20)],.024,'pad',7)


def hood_parts(g):
    # A thin glimpse of the sloped wings beyond the dash, painted by RaceCockpit.
    sections=[(-1.15,-.246,-.76,1.67),(-1.67,-.294,-.79,1.69),(-2.39,-.378,-.64,1.53)]
    for (z,y,left,right),(zz,yy,ll,rr) in zip(sections,sections[1:]):
        across=[left,left+.14,.46,right-.14,right]
        ahead=[ll,ll+.14,.46,rr-.14,rr]
        heights=[-.065,0,.022,0,-.065]
        for i in range(4):
            g.face([(across[i],y+heights[i],z),(across[i+1],y+heights[i+1],z),
                    (ahead[i+1],yy+heights[i+1],zz),(ahead[i],yy+heights[i],zz)],'hood',Y)
    for x in (.42,.495):
        rail(g,[(x,-.215,-1.16),(x,-.265,-1.67),(x,-.350,-2.33)],.006,'olive',5)
    for x in (-.62,1.55):
        rail(g,[(x,-.251,-1.24),(x,-.278,-1.49),(x,-.336,-1.99)],.009,'sill',6)
    for x in (-.48,-.39,1.17,1.26):
        block(g,(x,-.306,-1.87),(.039,.015,.21),'olive',.002)


def driver_dash(g):
    # Sculpted wrapped dash pad and vertical switch panels, with a deeper far passenger shelf.
    xs=[-1.38,-.73,-.50,.19,.29,.87,1.87]
    profile=[(-.245,-1.22),(-.235,-.91),(-.225,-.754),(-.255,-.701),(-.51,-.640),(-.60,-.728)]
    for a,b in zip(xs,xs[1:]):
        def vert(x,level):
            y,z=profile[level]
            drop=.050 if x>.24 else 0
            setback=(.10*max(0,x-.20))
            return V((x,y-drop,z-setback))
        for i in range(5):
            pts=[vert(a,i),vert(b,i),vert(b,i+1),vert(a,i+1)]
            g.face(pts,'pad' if i<3 else 'dash',Y if i<2 else Z)
    # Defroster slots built across the windshield base.
    for x in [-.46,-.28,-.10,.08,.63,.82,1.02,1.19]:
        block(g,(x,-.238 if x<.2 else -.288,-1.055),(.125,.016,.033),'dark',.004)
    # Raised instrument shroud behind the wheel.
    pts=[(-.414,-.402,-.700),(-.413,-.279,-.716),(-.370,-.237,-.730),
         (.103,-.237,-.730),(.149,-.279,-.716),(.149,-.402,-.700)]
    panel(g,pts,(0,-.009,.038),'shaft','pad')
    polyface(g,(-.13,-.319,-.665),X,Y,octa(.258,.079,.018),'seam')
    # Driver readout and warm luminous KM/H dots sit above the wheel rim.
    block(g,(-.130,-.242,-.669),(.144,.060,.040),'pad',.008)
    roundrect(g,(-.13,-.243,-.647),X,Y,.116,.045,.006,'dark')
    for i in range(4):
        block(g,(-.158+i*.018,-.218,-.646),(.010,.004,.004),'lume' if i<3 else 'warm')
    # Custom printed analog faces are flat decals in separate round cast bezels.
    for name,x in [('tach',-.307),('speed',.035)]:
        y,z=-.319,-.656
        cylinder(g,(x,y,z-.008),(x,y,z),.078,'edge',32)
        cylinder(g,(x,y,z),(x,y,z+.008),.071,'dark',32)
        # Map only the disc, so the four corners cannot cover the rounded outer bezel.
        l,t,r,b=TILES[name]
        pts=[]
        uv=[]
        for j in range(40):
            a=TAU*j/40
            dx,dy=math.cos(a),math.sin(a)
            pts.append((x+dx*.066,y+dy*.066,z+.010))
            uv.append(((l+(dx+1)*(r-l)/2)/1024,1-(t+(1-dy)*(b-t)/2)/512))
        g.face(pts,'atlas',Z,uv=uv)
    # Segmented control panel with inset display, toggle bank and passenger grab handle.
    block(g,(.421,-.372,-.710),(.394,.209,.082),'olive',.025)
    block(g,(.374,-.354,-.656),(.241,.122,.039),'dark',.014)
    plate(g,'console',(.374,-.355,-.634),X,Y,.218,.107)
    for y in (-.325,-.37,-.414):
        cylinder(g,(.562,y,-.664),(.562,y,-.632),.018,'shaft',10)
        cylinder(g,(.562,y,-.632),(.562,y,-.624),.013,'edge',10)
    for j in range(6):
        x=.267+j*.045
        block(g,(x,-.448,-.662),(.027,.031,.025),'warm' if j==0 else 'edge',.004)
        block(g,(x,-.443,-.647),(.016,.005,.005),'ink')
    block(g,(.89,-.372,-.758),(.411,.084,.069),'pad',.014)
    plate(g,'dash',(.89,-.372,-.721),X,Y,.376,.054)
    rail(g,[(.76,-.463,-.741),(.76,-.443,-.655),(.99,-.443,-.655),(.99,-.463,-.741)],.015,'edge',8)
    for x in (-.565,.659,1.20):
        block(g,(x,-.304,-.700-(.10 if x>0 else 0)),(.095,.095,.050),'dark',.009)
        for k in range(4):
            block(g,(x,-.336+k*.020,-.671-(.10 if x>0 else 0)),(.073,.006,.017),'sill',.002)
    # A small amber safety tab and three useful selector detents below the display.
    block(g,(.176,-.422,-.653),(.050,.077,.056),'warm',.01)
    for i in range(3):
        block(g,(.175,-.444+i*.018,-.622),(.028,.004,.006),'sill')
    for x,y,z in [(-.395,-.279,-.665),(.127,-.279,-.665),(.246,-.295,-.663),(.597,-.295,-.663)]:
        cylinder(g,(x,y,z),(x,y,z+.006),.008,'steel',6,smooth=False)


def steering(root):
    wheel_parent=node('SteeringWheel',root,(-.127,-.391,-.489),Matrix.Rotation(math.radians(-15),3,'X'))
    rim=Group('Padded four-spoke steering wheel',wheel_parent)
    hoop(rim,(0,0,0),X,Y,.167,.0165,'rubber',64,10)
    # Two partly wrapped grips are thicker, with understated finger grooves.
    for side in (-1,1):
        angles=[math.radians(a) for a in ([-35,-20,-5,10,25,40] if side>0 else [140,155,170,185,200,215])]
        line=[V((.165*math.cos(a),.165*math.sin(a),0)) for a in angles]
        rail(rim,line,.018,'pad',10)
        for a in angles[1:5]:
            line_r=V((math.cos(a),math.sin(a),0))
            tangent=V((-math.sin(a),math.cos(a),0))
            cylinder(rim,line_r*.165-tangent*.002,line_r*.165+tangent*.002,.0188,'tread',10)
        for upper in (False,True):
            points=[(.042,-.033),(.057,-.017),(.125,.046 if upper else -.091),(.142,.049 if upper else -.103),
                    (.129,.026 if upper else -.108),(.06,-.050)]
            if upper:
                points=[(.041,.013),(.053,.043),(.148,.083),(.158,.066),(.132,.042),(.065,.006)]
            else:
                points=[(.028,-.049),(.056,-.033),(.119,-.099),(.109,-.118),(.084,-.110)]
            pts=[(side*x,y,-.001) for x,y in points]
            panel(rim,pts,(0,0,.018),'shaft','dark')
    rim_pts=[(-.071,-.020),(-.066,.015),(-.041,.050),(.042,.050),(.067,.019),
             (.071,-.020),(.044,-.058),(-.042,-.058)]
    panel(rim,[(x,y,.014) for x,y in rim_pts],(0,0,.025),'pad','sill')
    roundrect(rim,(0,-.003,.041),X,Y,.073,.039,.008,'edge')
    polyface(rim,(0,-.003,.043),X,Y,[(-.020,-.013),(-.007,.013),(.006,.013),(-.007,-.013)],'warm')
    polyface(rim,(0,-.003,.043),X,Y,[(-.001,-.013),(.012,.013),(.023,.013),(.01,-.013)],'sand')
    # Alignment tab twists with the wheel, providing a glanceable steering cue.
    cylinder(rim,(-.012,.166,0),(.012,.166,0),.0172,'warm',12)
    for i in (-1,1):
        cylinder(rim,(i*.047,-.026,.039),(i*.047,-.026,.044),.0065,'steel',6,smooth=False)
    return wheel_parent


def live_glass(root,label,at,w,h,direction):
    at=V(at)
    # Reflected sightline aims rearward, slightly down and away from the hull.
    normal=(V(direction).normalized()-at.normalized()).normalized()
    basis=basis_for(normal)
    mount=node(label+' Mount',root,at,basis)
    frame=Group(label+' Frame',mount)
    corners=octa(w/2+.018,h/2+.015,.025)
    panel(frame,[(x,y,-.042) for x,y in corners],(0,0,.035),'pad','sill')
    corners=octa(w/2+.005,h/2+.004,.016)
    panel(frame,[(x,y,-.010) for x,y in corners],(0,0,.008),'dark','edge')
    face=Group(label,mount)
    outline=octa(w/2,h/2,.013)
    face.face([(x,y,0) for x,y in outline],'mirror',Z,
              uv=[((x+w/2)/w,(y+h/2)/h) for x,y in outline])
    return mount


def cockpit():
    reset(cabin=True)
    root=node('Bastion B6 Cabin')
    frame=Group('Headlining, rubber reveals and pillars',root)
    cockpit_frame(frame)
    hood_parts(Group('Folded hood and wing creases',root))
    dash=Group('Bridge instrument shroud and controls',root)
    driver_dash(dash)
    wheel=steering(root)
    node('SpeedDisplay',root,(-.13,-.244,-.641))
    for name,x in [('TachNeedle',-.307),('SpeedNeedle',.035)]:
        pivot=node(name,root,(x,-.319,-.642))
        needle=Group(name+' Graphic',pivot)
        a=V((-.866,-.5,0))
        b=V((.5,-.866,0))
        needle.face([a*.054-b*.0014,a*.054+b*.0014,-a*.009+b*.003,-a*.009-b*.003],'orange',Z)
        cylinder(needle,(0,0,.001),(0,0,.0035),.006,'pale',10)
    pos=V((.185,.22,-.748))
    live_glass(root,'MirrorCenter',pos,.235,.064,(.01,-.100,1))
    rail(frame,[(.185,.306,-.770),(.185,.276,-.770),tuple(pos+.043*Y-.034*Z)],.012,'shaft',8)
    for side,label,sgn,direction in [('L','MirrorLeft',-1,(-.39,-.12,1)),('R','MirrorRight',1,(.42,-.12,1))]:
        at=MIRRORS[side]-EYE
        live_glass(root,label,at,.192 if sgn<0 else .267,.109 if sgn<0 else .154,direction)
        # The fixed fender mirror attaches to the wing. Its foot sits on the hood
        # in the cockpit view as well as the exterior, even in a narrow viewport.
        if sgn<0:
            foot=V((-.554,-.301,-1.72))
        else:
            foot=V((1.474,-.351,-2.11))
        block(frame,foot,(.118,.047,.117),'sill',.012)
        rail(frame,[at+V((sgn*.014,-.057,-.029)),at+V((-sgn*.017,-.163,-.028)),
                    at+V((-sgn*.20,-.248,.104)),foot+.016*Y],.016,'shaft',8)
    export_scene('cockpit.glb','Bastion B6 Cockpit.blend',(root,wheel))


if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['body','race','cockpit']
    if 'body' in args:
        exterior(False)
    if 'race' in args:
        exterior(True)
    if 'cockpit' in args:
        cockpit()
