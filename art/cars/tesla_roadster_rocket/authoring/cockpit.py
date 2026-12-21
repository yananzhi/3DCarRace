"""Eye-space Roadster interior. The game supplies animated gloves and the live instruments."""
from studio import (Mesh, X, Y, Z, V, ZERO, Quaternion, node, span, mix, pi, tau,
                    radians, sin, cos, curve, SIDES, exp)



def rounded(width,height,r,z=0,n=5):
    w,h = width/2,height/2
    return [V((u*(w-r)+cos(a)*r,v*(h-r)+sin(a)*r,z))
            for i,(u,v) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
            for a in span(n,pi*.5*i,pi*.5*(i+1))]


def mirror(name, pos, rear, width, height):
    normal = (V(rear).normalized()-V(pos).normalized()).normalized()
    rot = Z.rotation_difference(normal)
    # Aim each normal at the half-vector so the game can bounce the real view ray.
    mount = node(name+' Housing',at=pos,rot=rot)
    inner = name == 'MirrorCenter'
    m = Mesh(name+' Cap',mount)
    radius = height*(.19 if inner else .36)
    loop = rounded(width,height,radius)
    if not inner:
        sign = 1 if pos[0] > 0 else -1
        for p in loop:
            p.y *= 1-.12*(sign*p.x/width+.5)
            p.x += .19*p.y*sign
    edge = [V((p.x*1.103,p.y*1.198,-.002)) for p in loop]
    back = [p*.83-Z*(.026 if inner else .064) for p in edge]
    m.loft(m.leather,[edge,loop],Z,wrap=True)
    m.loft(m.carbon if inner else m.hood,[back,edge],wrap=True)
    m.tube(m.ink,edge,.0031,9,True)
    m.tube(m.rim,[p+Z*.0006 for p in loop],.0014,6,True)
    if inner:
        m.disc(m.blue,(.061,-.036,.001),Z,.0015,.002,12)
    m.finish()
    pane = Mesh(name,mount)
    pane.add(m.steel,loop,[range(len(loop))],Z)
    mesh = pane.finish().data
    uv = mesh.uv_layers.new(name="Reflection")
    for i,l in enumerate(mesh.loops):
        p = loop[l.vertex_index]
        uv.data[i].uv = [(p[k]-min(v[k] for v in loop))/(max(v[k] for v in loop)-min(v[k] for v in loop)) for k in [0,1]]


def cabin():
    m = Mesh("Alcantara canopy")
    xs = span(46,-1,1)
    def header(u):
        return V((u*.479,.304-.045*u*u,-.566+.049*u*u))
    m.loft(m.suede,[[header(u)+V((u*t*.13,t*.087,t*.516)) for u in xs] for t in [0,.16,.46,1]],-Y)
    m.tube(m.leather,[header(u) for u in xs],.019,12)
    m.tube(m.carbon,[header(u)+V((0,-.011,-.012)) for u in xs],.012)
    m.plate(m.leather,[V((.242,.301,-.533))+p for p in rounded(.146,.054,.02)],-Z*.108,.009)
    m.stroke(m.ink,[(.261,.298,-.561),(.264,.255,-.644),(.252,.209,-.677)],.012)
    mirror("MirrorCenter",(.255,.209,-.645),(0,-.065,1),.233,.063)
    mirror("MirrorLeft",(-.754,-.057,-.799),(-.445,-.095,1),.145,.081)
    mirror("MirrorRight",(1.346,-.089,-1.398),(.5,-.102,1),.229,.12)
    for d in SIDES:
        at = V((-.751,-.073,-.835) if d<0 else (1.342,-.109,-1.454))
        m.stroke(m.carbon,[at,at-V((d*.06,.067,0)),at-V((d*.19,.19,.063))],.014)
        base = V((-.692,-.204,-.951) if d<0 else (.818,-.254,-1.095))
        cap = header(d)
        def pillar(t):
            return base.lerp(cap,t)+V((d*.011,.017,-.032))*sin(pi*t)
        ys = span(24)
        m.loft(m.suede,[[pillar(t)+V((d*a*(.07-.022*t),0,b)) for a,b in
                          [(0,-.02),(.09,.006),(.24,.019),(.86,.016),(1,.001),(1.03,-.015)]]
                         for t in ys],Z)
        m.tube(m.leather,[pillar(t) for t in ys],.009)
        m.tube(m.rim,[pillar(t)+X*d*(.066-.022*t) for t in ys],.005)
        # Perforated tweeter pod, on the window side of the sight line.
        pod = pillar(.43)+V((d*.028,0,.022))
        m.disc(m.rim,pod,Z,.021,.011,32,.002)
        m.disc(m.black,pod+Z*.001,Z,.018,.004,32)
        for i in range(-3,4):
            height = (.015**2-(i*.004)**2)**.5
            m.tube(m.carbon,[pod+V((i*.004,-height,.002)),pod+V((i*.004,height,.002))],.0009,4)

        ledge = [base+V((d*.06,-.018,.018)),(d*1.23,-.195,-1.11),
                 (d*1.298,-.247,-.82),(d*.52,-.198,-.244),(d*.422,-.261,-.166)]
        m.plate(m.leather,ledge,-Y*.29,.012)
        m.stroke(m.rim,[ledge[0],(d*.815,-.221,-.701),(d*.471,-.227,-.288)],.006)
        m.stroke(m.stitch,[ledge[0],(d*.78,-.239,-.693),(d*.484,-.26,-.271)],.002)
    # Head up through the curved glass, leaving the middle optically clear.
    m.patch(m.glass,[.002,.016],xs,lambda t,u:
            header(u).lerp(V((.805*u,-.212,-.998)),t),-Z)
    def hood(u,t):
        x = u*.854+.077
        y = -.244-.082*t-.009*u*u+.062*exp(-((abs(u)-.812)/.155)**2)
        return V((x,y,-1.008-.873*t+.128*u*u))
    m.patch(m.hood,span(12),xs,lambda t,u:hood(u,t),Y)
    for d in SIDES:
        m.tube(m.ink,[hood(d*(.61-.28*t),t)+Y*.002 for t in span(16)],.002)
    m.finish()


def dash():
    m = Mesh("Continuous vent fascia")
    xs = span(96,-.86,.946)
    def brow(x):
        bump = .046*exp(-((x+.135)/.291)**4)+.015*exp(-((x-.514)/.25)**4)
        return V((x,-.233+bump+.026*x*x,-.673-.209*x*x))
    offsets = [(0,-.046,-.391),(0,.002,-.256),(0,.011,-.069),
               (0,0,0),(0,-.018,.021),(0,-.051,.022),(0,-.071,.02),(0,-.115,.019),
               (0,-.158,.012),(0,-.248,-.037),(0,-.511,.104)]
    for a,b,mat in [(0,5,m.leather),(5,6,m.steel),(6,8,m.carbon),(8,10,m.suede)]:
        m.loft(mat,[[brow(x)+V(v) for v in offsets[a:b+1]] for x in xs],Y+Z)
    for y,z,r,mat in [(-.025,.023,.002,m.stitch),(-.053,.027,.0015,m.blue),(-.15,.017,.0028,m.stitch)]:
        m.tube(mat,[brow(x)+V((0,y,z)) for x in xs],r,6)
    for a,b in [(-.62,-.344),(.304,.785)]:
        m.loft(m.black,[[brow(x)+V((0,y,.027)) for y in [-.073,-.112]] for x in span(22,a,b)],Z)
        for x in span(37,a+.008,b-.008):
            m.box(m.rim,brow(x)+V((0,-.094,.026)),(.004,.034,.008))
    m.print_on(m.satin,'A E R O',.107,.012,lambda u,v:
               brow(.511+u)+V((0,v-.043,.033)),Z,1.2)
    m.finish()


def panel(m,width,height):
    m.plate(m.rim,rounded(width+.019,height+.018,.012),-Z*.024,.003)
    m.plate(m.ink,rounded(width+.014,height+.013,.01,.0015),-Z*.006,.002)
    m.plate(m.screen,rounded(width,height,.006,.002),-Z*.003)


def cluster():
    mount = node("Roadster binnacle", at=(-.083,-.174,-.632), rot=Quaternion(X,radians(-13)))
    m = Mesh("Optical instrument recess",mount)
    panel(m,.287,.078)
    node("SpeedDisplay",mount,(0,.005,.006))
    m.box(m.rim,(0,-.043,-.021),(.17,.044,.018),.003)
    m.print_on(m.lcd,"km/h",.025,.006,lambda u,v:V((u,v-.018,.004)),Z)
    m.print_on(m.white,"A E R O",.051,.012,lambda u,v:V((u-.091,v+.005,.004)),Z)
    m.print_on(m.blue,"D",.009,.013,lambda u,v:V((u+.086,v+.006,.004)),Z)
    m.print_on(m.lcd,"P R N",.034,.007,lambda u,v:V((u+.058,v+.005,.004)),Z)
    for d in SIDES:
        m.tube(m.blue,[(d*.043,-.018,.005),(d*.116,-.018,.005)],.0007,5)
        for i in range(6):
            x = d*(.122+i*.002)
            m.box(m.steel,(x,.001,.005),(.0006,.018-.002*i,.0007))
    m.finish()
    mount = node("Flight computer", at=(.277,-.258,-.602),
                 rot=Quaternion(Y,radians(-17)) @ Quaternion(X,radians(-22)))
    m = Mesh("Panoramic flight screen",mount)
    panel(m,.306,.152)
    node("AeroDisplay",mount,(0,.0,.005))
    m.tube(m.rim,[p+Z*.001 for p in rounded(.283,.128,.009,.002)],.00065,5,True)
    for d in SIDES:
        m.tube(m.blue,[(d*.148,-.027,.004),(d*.148,.026,.004)],.00085,5)
        m.tube(m.steel,[(d*.055,-.069,.004),(d*.111,-.069,.004)],.0006,5)
    m.print_on(m.steel,"T E S L A",.062,.006,lambda u,v:V((u,v-.069,.005)),Z)
    m.finish()


def wheel():
    mount = node("SteeringWheel",at=(-.075,-.298,-.459),rot=Quaternion(X,radians(-15)))
    m = Mesh("Cutaway flight yoke",mount)
    # Broad open top leaves the digital cluster visible above the spokes.
    m.plate(m.rim,rounded(.169,.107,.04,.022),-Z*.064,.009)
    m.plate(m.leather,rounded(.157,.099,.037,.026),-Z*.044,.005)
    m.print_on(m.satin,"T E S L A",.078,.011,lambda u,v:V((u,v+.018,.027)),Z)
    for d in SIDES:
        rail = [(.108,.088),(.145,.092),(.16,.079),(.166,.038),(.166,-.033),
                (.143,-.086),(.101,-.103),(.0,-.103)]
        pts = curve([(d*x,y,.002) for x,y in rail],8)
        m.tube(m.leather,pts,[.019+.005*smooth_grip(p.y) for p in pts],18,False,Z)
        m.tube(m.carbon,pts[1:9],.0198,16)
        m.disc(m.rim,pts[0],-d*X,.019,.007,24,.002)
        m.disc(m.blue,pts[0]-d*X*.001,-d*X,.011,.003,24)
        for i in range(2,len(pts)-1,2):
            m.tube(m.stitch,[pts[i]+Z*.0185,pts[i+1]+Z*.0185],.00065,5)
        m.plate(m.carbon,[(d*x,y,.009) for x,y in [(.055,.033),(.16,.024),(.151,-.021),(.098,-.019),(.064,-.043)]],-Z*.027,.002)
        m.plate(m.steel,[(x*d,y,.004) for x,y in [(.037,-.035),(.103,-.086),(.082,-.105),(.007,-.045)]],-Z*.013,.001)
        m.plate(m.ink,[V((d*.106,.004,.013))+p for p in rounded(.057,.038,.009)],-Z*.01,.003)
        for i in range(-3,4):
            m.box(m.steel,(d*.106+i*.0018,.006,.017),(.001,.012,.005))
        for j in SIDES:
            m.tube(m.lcd,[(d*.106+j*.017,.014,.016),(d*.106+j*.021,.01,.016),
                          (d*.106+j*.017,.006,.016)],.0006,5)
        m.tube(m.rim,[pts[2]-Z*.044,(d*.149,.008,-.056)],.009)
        m.plate(m.steel,[p+V((d*.132,.045,-.049)) for p in rounded(.033,.104,.009)],-Z*.006,.002)
        m.box(m.blue,(d*.132,.083,-.048),(.015,.002,.002))
    m.finish()


def smooth_grip(y):
    return exp(-(y/.06)**4)


def build():
    cabin()
    dash()
    cluster()
    wheel()
