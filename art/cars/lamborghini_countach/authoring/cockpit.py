"""Left-hand-drive QV cabin, in eye coordinates. The driving camera looks along -Z."""
import math
from mathutils import Matrix
from geometry import V, X, Y, Z, TAU, Batch, node, prism, box, cyl, tube, basis_from_normal, curve_corners
from finish import *


def mirror(root, name, at, rearward, size):
    at=V(at)
    # Specular reflection of the ray from the eye must point out the back of the actual car.
    normal=(V(rearward).normalized()-at.normalized()).normalized()
    housing=node(name+' mount',root,at,basis_from_normal(normal))
    casing=Batch(name+' surround',housing)
    w,h=size
    outline=curve_corners([(-w*.5,-h*.30,0),(-w*.40,-h*.5,0),(w*.40,-h*.5,0),(w*.5,-h*.34,0),
                           (w*.5,h*.28,0),(w*.41,h*.50,0),(-w*.42,h*.50,0),(-w*.5,h*.33,0)],.005,3)
    edge=[V((p.x*1.10,p.y*1.19,-.004)) for p in outline]
    back=[V((p.x*.92,p.y*.9,-.047)) for p in edge]
    for i,p in enumerate(outline):
        j=(i+1)%len(outline)
        casing.face([p,outline[j],edge[j],edge[i]],SEAL,Z)
        casing.face([edge[i],edge[j],back[j],back[i]],TRIM,edge[i])
    casing.face(back,TRIM,-Z)
    casing.finish()
    pane=Batch(name,housing)
    pane.face(outline,MIRROR,Z,uv=[(p.x/w+.5,p.y/h+.5) for p in outline])
    pane.finish()


def aperture(g):
    # Room for the moving road and for both exterior mirrors even in a 4:3 viewport.
    left_base=V((-.742,-.212,-.972))
    right_base=V((.787,-.212,-1.017))
    left_top=V((-.445,.311,-.657))
    right_top=V((.494,.335,-.644))
    for s,lo,hi in [(-1,left_base,left_top),(1,right_base,right_top)]:
        out=V((s*.047,.005,.008))
        quad=[lo,hi,hi+out,lo+out*1.32]
        prism(g,quad,(0,.003,.022),PAD)
        tube(g,[lo,hi],.009,SEAL,7)
        tube(g,[lo+out,hi+out],.006,SEAT,6)
        # Door-top leather, recessed pull and seat-side trim.
        door=[lo+V((s*.05,-.025,.04)), (s*1.10,-.158,-.99), (s*1.06,-.225,-.49),
              (s*.72,-.291,-.22), (s*.49,-.316,-.17)]
        prism(g,door,(0,-.21,.01),SEAT)
        tube(g,door,.011,SEAL,6)
        tube(g,[(s*.87,-.230,-.65),(s*.60,-.309,-.29)],.004,STITCH,5)
    roof_edge=[(-1.32,.266,-.61),left_top,(-.19,.349,-.637),(.17,.365,-.623),right_top,(1.43,.285,-.62)]
    for a,b in zip(roof_edge,roof_edge[1:]):
        a,b=V(a),V(b)
        # The liner extends over the eye so the roof also masks sky at wider vertical fields of view.
        g.face([a,b,b+V((0,.017,.81)),a+V((0,.017,.81))],SEAT,-Y)
        g.face([a,b,b+V((0,.032,-.008)),a+V((0,.032,-.008))],PAD,Z)
    tube(g,roof_edge,.011,TRIM,7)
    for x in (-.236,.354):
        box(g,(x,.369,-.584),(.326,.043,.081),PAD,.017)
    g.face([left_base,right_base,right_top,left_top],FILM,Z)
    tube(g,[(-.13,-.216,-1.02),(.125,-.196,-1.079),(.493,-.202,-1.044)],.0048,TRIM,5)
    # Sloping tip of the bonnet and the raised outer creases.
    sections=[(-.94,-.286,-.784,.879),(-1.27,-.313,-.722,.929),(-1.73,-.365,-.576,.977),(-2.12,-.395,-.504,.996)]
    rows=[]
    for z,y,l,r in sections:
        rows.append([(l,y+.040,z),(l*.70,y+.006,z+.014),(.12,y,z),(.65*r,y-.002,z+.009),(r,y+.026,z+.025)])
    for a,b in zip(rows,rows[1:]):
        for i in range(4):
            g.face([a[i],a[i+1],b[i+1],b[i]],HOOD,Y)
    for s,x0 in [(-1,-.35),(1,.68)]:
        tube(g,[(x0,-.307,-1.19),(x0+.047*s,-.350,-1.58),(x0+.025*s,-.389,-2.05)],.0033,SEAL,5)


def gauge(g,root,center,radius,rect,name=None):
    c=V(center)
    cyl(g,c-Z*.008,c+Z*.001,radius*1.055,TRIM,48)
    cyl(g,c+Z*.001,c+Z*.003,radius,LIP,48)
    ring=[c+V((radius*.94*math.cos(j*TAU/60),radius*.94*math.sin(j*TAU/60),.004)) for j in range(60)]
    x0,y0,x1,y1=rect
    uv=[((x0+(x1-x0)*(.5+.5*math.cos(j*TAU/60)))/1024,
         1-(y0+(y1-y0)*(.5-.5*math.sin(j*TAU/60)))/1024) for j in range(60)]
    g.face(ring,GAUGE,Z,uv=uv)
    if name:
        turn=node(name,root,c+Z*.007)
        needle=Batch(name+' pointer',turn)
        # Initial needle direction is 120 degrees to the left of twelve o'clock.
        direction=V((-.866,-.5,0))
        tangent=V((-.5,.866,0))
        needle.face([-direction*radius*.14-tangent*.0018,direction*radius*.81-tangent*.001,
                     direction*radius*.84,direction*radius*.81+tangent*.001,-direction*radius*.14+tangent*.0018],
                    AMBER,Z)
        cyl(needle,Z*.001,Z*.004,radius*.098,TRIM,18)
        needle.finish()


def dash(g,root):
    # Hand-trimmed saddle over a shallow, driver-side rectangular instrument pod.
    rows=[]
    for x,y,z in [(-.96,-.193,-.945),(-.66,-.194,-.990),(-.32,-.198,-1.026),(.10,-.200,-1.04),
                  (.43,-.212,-1.051),(.75,-.200,-1.022),(1.04,-.191,-.971)]:
        rows.append([(x,y,z),(x,y-.013,z+.208),(x,y-.056,z+.39),
                     (x,y-.084,z+.404),(x,y-.234,z+.398),(x,y-.279,z+.50)])
    for a,b in zip(rows,rows[1:]):
        for i in range(5):
            g.face([a[i],a[i+1],b[i+1],b[i]],PAD if i in (0,1,2) else SEAT,(0,.6,1))
    tube(g,[r[2] for r in rows],.006,PAD,7)
    tube(g,[V(r[3])+Z*.002 for r in rows],.0023,STITCH,5)
    # Defroster, and the passenger's row of horizontal outlet vanes.
    for xo in (-.48,.03,.65):
        for j in range(5):
            x=xo+j*.026
            box(g,(x,-.207,-.945),(.015,.010,.052),GRILLE,.004)
    for xo in (.283,.480):
        box(g,(xo,-.262,-.660),(.158,.053,.030),SEAL,.008)
        for k in (-1,0,1):
            box(g,(xo,-.262+k*.013,-.640),(.142,.003,.010),TRIM)
    # Bring the pod forward of the padded dashboard so the trip computer and the bottom
    # of each dial stay readable through the steering wheel.
    instrument_pod=node('Veglia instrument pod',root,(0,.010,.109))
    cluster=Batch('Veglia binnacle',instrument_pod)
    outline=[(-.442,-.292,-.721),(-.435,-.166,-.721),(-.389,-.112,-.725),(.041,-.112,-.724),
             (.083,-.151,-.721),(.095,-.287,-.721)]
    at=V((-.171,-.206,-.721))
    frame=[at+(V(p)-at)*1.055 for p in outline]
    prism(cluster,frame,(0,.005,-.100),PAD)
    cluster.face([V(p)+Z*.003 for p in outline],GRILLE,Z)
    tube(cluster,frame,.005,SEAL,7,closed=True)
    gauge(cluster,instrument_pod,(-.282,-.182,-.712),.062,(9,9,503,503),'TachNeedle')
    gauge(cluster,instrument_pod,(-.132,-.182,-.712),.062,(521,9,1015,503),'SpeedNeedle')
    for i,x in enumerate([-.389,-.029,.035]):
        gauge(cluster,instrument_pod,(x,-.196,-.711),.028, (10+i*180,522,170+i*180,682))
    screen=V((.005,-.249,-.705))
    box(cluster,screen-Z*.008,(.081,.038,.014),TRIM,.004)
    box(cluster,screen-Z*.001,(.074,.032,.006),GRILLE,.003)
    node('SpeedDisplay',instrument_pod,screen+Z*.004)
    for i in range(5):
        box(cluster,(-.365+i*.019,-.260,-.704),(.014,.009,.008),AMBER if i in (1,4) else STOP)
    cluster.finish()
    # Centre stack and the gated dogleg shifter.
    console=[(.135,-.299,-.665),(.533,-.299,-.665),(.405,-.532,-.372),(.154,-.527,-.357)]
    prism(g,console,(0,-.055,-.019),PAD)
    face=[(.18,-.323,-.606),(.484,-.323,-.606),(.431,-.416,-.495),(.179,-.416,-.495)]
    printed(g,[face[i] for i in (3,2,1,0)],(540,660,1010,880),Z,GAUGE)
    gate=V((.277,-.480,-.399))
    box(g,gate,(.103,.009,.092),ALLOY,.008)
    for i in (-1,0,1):
        box(g,gate+V((i*.024,.005,0)),(.005,.005,.076),SEAL)
    box(g,gate+Y*.006,(.054,.004,.005),SEAL)
    tube(g,[gate+V((.021,.008,.022)),gate+V((.014,.081,.008))],.006,LIP,10)
    cyl(g,gate+V((.014,.070,.008)),gate+V((.014,.095,.008)),.019,TRIM,22)
    badge(g,(.686,-.308,-.608),.168,.024,(9,702,507,772))


def steering(root):
    from mathutils import Matrix
    wheel=node('SteeringWheel',root,(-.147,-.339,-.461),Matrix.Rotation(math.radians(-13),3,'X'))
    g=Batch('Leather three-spoke wheel',wheel)
    ring=[V((.159*math.cos(j*TAU/72),.159*math.sin(j*TAU/72),0)) for j in range(72)]
    tube(g,ring,.015,SEAL,10,True,ref=Z)
    for j in range(0,72,2):
        a,b=ring[j],ring[(j+1)%72]
        tube(g,[a*.933+Z*.009,b*.933+Z*.009],.0009,STITCH,4)
    for angle in (math.radians(5),math.radians(175),math.radians(270)):
        direct=V((math.cos(angle),math.sin(angle),0))
        side=V((-direct.y,direct.x,0))
        shape=[direct*.019+side*.020-Z*.014, direct*.139+side*.012-Z*.004,
               direct*.147-side*.012-Z*.004,direct*.047-side*.022-Z*.014]
        prism(g,shape,(0,0,-.008),TRIM)
        for r in (.072,.095,.117):
            c=direct*r-Z*.004
            cyl(g,c,c+Z*.001,.005,GRILLE,12)
    cyl(g,-Z*.021,Z*.007,.042,SEAL,36)
    cyl(g,Z*.007,Z*.008,.022,GOLD,30)
    cyl(g,Z*.009,Z*.011,.019,TRIM,30)
    badge(g,(0,0,.012),.026,.030,(543,519,636,632))
    g.finish()


def cockpit():
    root=node('Countach driver eye')
    g=Batch('QV hand trimmed cockpit',root)
    aperture(g)
    dash(g,root)
    steering(root)
    # Frame arms stay separate from the three texture-replaced glass meshes.
    center=(.270,.212,-.667)
    left=(-.750,-.065,-.805)
    right=(1.336,-.111,-1.388)
    tube(g,[(.275,.374,-.608),(.274,.291,-.682),(.273,.245,-.694)],.007,TRIM,8)
    tube(g,[(-.68,-.209,-.797),(-.72,-.125,-.808),(-.752,-.104,-.824)],.011,TRIM,7)
    tube(g,[(1.132,-.292,-1.385),(1.271,-.213,-1.378),(1.331,-.166,-1.410)],.015,TRIM,7)
    mirror(root,'MirrorCenter',center,(0,-.072,1),(.218,.063))
    mirror(root,'MirrorLeft',left,(-.41,-.10,1),(.137,.078))
    mirror(root,'MirrorRight',right,(.48,-.095,1),(.207,.111))
    g.finish()
