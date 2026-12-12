"""Eye-space U9X interior. The game supplies animated gloves and the live instruments."""
from studio import (Mesh, X, Y, Z, V, ZERO, Quaternion, node, span, mix, pi, tau,
                    radians, sin, cos, curve, SIDES, exp)
from exterior import seal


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
    m = Mesh("Headliner and windscreen")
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
    m.patch(m.carbon,span(12),span(8,-.182,.182),lambda t,u:hood(u,t)+Y*.003,Y)
    for d in SIDES:
        m.tube(m.carbon,[hood(d*(.58-.18*t),t)+Y*.004 for t in span(16)],.011)
    m.finish()


def dash():
    m = Mesh("Seamed dash and twin air bridges")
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
    m.print_on(m.satin,'YANGWANG',.209,.019,lambda u,v:
               brow(.511+u)+V((0,v-.043,.033)),Z,1.2)
    m.finish()


def panel(m,width,height):
    m.plate(m.rim,rounded(width+.019,height+.018,.012),-Z*.024,.003)
    m.plate(m.ink,rounded(width+.014,height+.013,.01,.0015),-Z*.006,.002)
    m.plate(m.screen,rounded(width,height,.006,.002),-Z*.003)


def cluster():
    mount = node("Floating display",at=(-.119,-.144,-.638),rot=Quaternion(X,radians(-12)))
    m = Mesh("Power display",mount)
    panel(m,.314,.107)
    m.box(m.ink,(0,-.072,-.023),(.174,.053,.039),.005)
    node("SpeedDisplay",mount,(0,.009,.006))
    def label(text,x,y,w,h,mat):
        m.print_on(mat,text,w,h,lambda u,v:V((u+x,v+y,.0045)),Z)
    label("km/h",0,-.012,.026,.007,m.lcd)
    label("U9 X",-.124,.033,.043,.012,m.signal)
    label("TRACK",.118,.033,.044,.01,m.lcd)

    for d in SIDES:
        for i in range(20):
            p = V((d*(.036+.005*i),-.019+.027*(i/20)**1.3,.004))
            m.plate(m.blue if i<15 else m.signal,
                    [p+V((.003*d*u+.002*v*d,.01*v,0)) for u,v in [(0,0),(1,0),(1,1),(0,1)]],-Z*.001)
    for x in [-.105,0,.105]:
        m.box(m.rim,(x,-.034,.004),(.086,.0016,.0008))
    label("POWER",-.095,-.027,.037,.006,m.lcd)
    label("BOOST",.096,-.027,.035,.006,m.lcd)
    for d in SIDES:
        m.box(m.blue,(d*.082,.034,.004),(.014,.002,.001))
        m.box(m.signal,(d*.069,.034,.004),(.006,.002,.001))
    m.finish()
    mount = node("Centre bridge",at=(.217,-.362,-.598),
                 rot=Quaternion(Y,radians(-11)) @ Quaternion(X,radians(-26)))
    m = Mesh("Portrait console",mount)
    panel(m,.145,.216)
    for d in SIDES:
        x = d*.094
        m.tube(m.rim,[(x,-.183,-.012),(x,.109,-.012)],.016,12)
        m.tube(m.satin,[(x,-.183,.004),(x,.109,.004)],.002,5)
    m.print_on(m.lcd,'U9 XTREME',.092,.014,lambda u,v:V((u,.081+v,.005)),Z)
    # Diagram of the independent corner motors.
    m.tube(m.rim,[(p.x,p.y+.005,.005) for p in rounded(.052,.108,.021)],.0017,6,True)
    for d in SIDES:
        for e in SIDES:
            p = V((d*.026,e*.032,.006))
            m.plate(m.blue,[p+r for r in rounded(.009,.019,.003)],-Z*.002)
            m.tube(m.signal,[p,p*.42+Z*.0035],.0013,4)
    m.print_on(m.signal,'TRACK',.049,.009,lambda u,v:V((u,-.073+v,.005)),Z)
    m.disc(m.steel,(0,-.151,.012),Z,.031,.026,40,.004)
    m.disc(m.ink,(0,-.151,.015),Z,.026,.01,40)
    m.finish()


def wheel():
    mount = node("SteeringWheel",at=(-.091,-.329,-.487),rot=Quaternion(X,radians(-15)))
    m = Mesh("Stitched flat-bottom rim",mount)
    def center(t):
        return V((.164*cos(t),max(-.137,min(.157,.164*sin(t))),.001))
    angles = span(120,0,tau)[:-1]
    rims = [center(a) for a in angles]
    m.tube(m.leather,rims,[.0185+.004*abs(cos(a))**6 for a in angles],16,True,Z)
    for t in [0,pi]:
        m.tube(m.suede,[center(a) for a in span(28,t-.69,t+.794)],.0228,14)
    for a in [pi/2,.79,pi-.79,-.69,pi+.69]:
        m.tube(m.stitch if a==pi/2 else m.carbon,
               [center(t) for t in span(6,a-.046,a+.046)],.0231 if a!=pi/2 else .0194,16)
    for a in span(85,0,tau)[:-1]:
        m.tube(m.stitch,[center(t)*.932+Z*.015 for t in (a,a+.042)],.00078,4)
    for d in SIDES:
        points = [(.032,-.029),(.126,-.013),(.153,-.025),(.15,.021),(.051,.044)]
        m.plate(m.carbon,[(d*x,y,.007) for x,y in points],-Z*.024,.004)
        pad = V((.099*d,.008,.009))
        m.plate(m.ink,[pad+p for p in rounded(.068,.033,.007)],-Z*.006,.002)
        for j in range(-2,3):
            m.box(m.steel,pad+V((.003*j,.001,.003)),(.001,.013,.004))
        for u in [-.024,.024]:
            m.tube(m.lcd,[pad+V((u,.003,.002)),pad+V((u+.004,.0,.002)),pad+V((u,-.003,.002))],.0008,5)
        m.plate(m.steel,[V((.122*d,.034,-.049))+p for p in rounded(.037,.109,.012)],-Z*.009,.003)
        m.plate(m.carbon,[(d*x,y,.003) for x,y in [(.051,-.03),(.021,-.14),(.01,-.14),(.023,-.034)]],-Z*.019,.003)
    m.disc(m.rim,Z*.019,Z,.066,.053,60,.004)
    m.disc(m.leather,Z*.02,Z,.061,.011,56,.005)
    m.disc(m.ink,Z*.021,Z,.034,.006,48,.003)
    seal(m,Z*.023,X,Y,Z,.039)
    m.finish()


def build():
    cabin()
    dash()
    cluster()
    wheel()

