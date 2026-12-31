"""Performante, left seat. Mirror half-vector and pane UV convention from the project U9X."""
from studio import (Mesh, node, V, X, Y, Z, SIDES, span, mix, sin, cos, tau, pi,
                    radians, Quaternion, exp)
from exterior import crest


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
    radius = height*(.14 if inner else .235)
    loop = rounded(width,height,radius)
    if not inner:
        sign = 1 if pos[0] > 0 else -1
        for p in loop:
            p.y *= 1-.12*(sign*p.x/width+.5)
            p.x += .27*p.y*sign
    edge = [V((p.x*1.103,p.y*1.198,-.002)) for p in loop]
    back = [p*.83-Z*(.026 if inner else .064) for p in edge]
    m.loft(m.hide,[edge,loop],Z,wrap=True)
    m.loft(m.carbon if inner else m.hood,[back,edge],wrap=True)
    m.tube(m.ink,edge,.0031,9,True)
    m.tube(m.rim,[p+Z*.0006 for p in loop],.0014,6,True)
    if inner:
        m.disc(m.amber,(.061,-.036,.001),Z,.0015,.002,12)
    m.finish()
    pane = Mesh(name,mount)
    pane.add(m.alloy,loop,[range(len(loop))],Z)
    mesh = pane.finish().data
    uv = mesh.uv_layers.new(name="Reflection")
    for i,l in enumerate(mesh.loops):
        p = loop[l.vertex_index]
        uv.data[i].uv = [(p[k]-min(v[k] for v in loop))/(max(v[k] for v in loop)-min(v[k] for v in loop)) for k in [0,1]]


def frame():
    m = Mesh("Windscreen surround")
    xs = span(54,-1,1)
    def brow(t):
        return V((.51*t,.302-.044*t*t,-.581+.047*t*t))
    m.loft(m.suede,[[brow(t)+V((.16*t*k,.072*k,.49*k)) for t in xs]
                     for k in [0,.043,.25,.71,1]],-Y)
    m.tube(m.hide,[brow(t) for t in xs],.018,14)
    m.tube(m.carbon,[brow(t)-Y*.012-Z*.01 for t in xs],.011,12)
    m.plate(m.hide,[V((.205,.302,-.516))+p for p in rounded(.153,.061,.011)],-Z*.094,.01)
    m.tube(m.ink,[(.21,.293,-.553),(.209,.251,-.66),(.211,.204,-.674)],.013,10)
    mirror("MirrorCenter",(.213,.212,-.659),(0,-.139,1),.231,.064)
    mirror("MirrorLeft",(-.768,-.066,-.826),(-.471,-.162,1),.162,.082)
    mirror("MirrorRight",(1.327,-.084,-1.4),(.482,-.159,1),.244,.126)
    for s in SIDES:
        base = V((-.705,-.211,-.973) if s<0 else (.836,-.213,-1.08))
        at = V((-.76,-.077,-.863) if s<0 else (1.33,-.097,-1.451))
        m.tube(m.carbon,[at,at-V((s*.072,.084,0)),at-V((s*.177,.175,.034))],
               [.016,.015,.032],12)
        def pillar(t):
            return base.lerp(brow(s),t)+V((s*.008,.008,-.036))*sin(t*pi)
        path = span(26)
        m.loft(m.suede,[[pillar(t)+V((s*u*(.083-.031*t),0,v)) for u,v in
                [(0,-.029),(.03,.005),(.19,.021),(.83,.022),(1,.016),(1,-.036)]]
                for t in path],Z)
        m.tube(m.hide,[pillar(t) for t in path],.009)
        m.tube(m.grille,[pillar(t)+s*X*(.081-.03*t) for t in path],.007)
        m.tube(m.thread,[pillar(t)+V((s*(.016-.005*t),0,.022)) for t in path],.0011)
        pod = pillar(.31)+V((s*.033,0,.023))
        m.disc(m.alloy,pod,Z,.023,.008,36,.002)
        m.disc(m.black,pod+Z*.001,Z,.02,.006,32)
        for i in range(-4,5):
            half = (.019**2-(i*.004)**2)**.5
            m.tube(m.grille,[pod+V((.004*i,y,.002)) for y in [-half,half]],.0011,5)
        m.plate(m.hide,[base,(s*1.44,-.201,-1.42),(s*1.435,-.182,-.745),
                        (s*.397,-.214,-.153),(s*.392,-.232,-.18)],-Y*.338,.018)
        for material,r,y in [(m.carbon,.015,-.212),(m.thread,.0019,-.238)]:
            m.stroke(material,[base,(s*.786,y,-.8),(s*.542,y-.01,-.461),
                               (s*.412,y-.044,-.201)],r)
    m.patch(m.glass,[.001,.045],xs,lambda t,u:
            brow(u).lerp(V((.846*u,-.202,-1.12)),t),-Z)
    def hood(t,u):
        return V((u*.877,-.248+.054*u**4-.124*t-.027*t*t,-1.043-1.308*t+.122*u*u))
    m.patch(m.hood,span(23),xs,hood,Y)
    for s in SIDES:
        m.tube(m.hood,[hood(t,s*.83)+Y*.006 for t in span(23)],.016)
        m.tube(m.black,[hood(t,s*(.69-.14*t)) for t in span(23)],.003)
    m.tube(m.ink,[hood(.105,u)+Y*.019 for u in span(25,-.66,.32)],.009)
    m.finish()


def hexagon(w,h,cut):
    return [V((x,y,0)) for x,y in [(-w/2,0),(-w/2+cut,h/2),(w/2-cut,h/2),
                                     (w/2,0),(w/2-cut,-h/2),(-w/2+cut,-h/2)]]


def label(m,material,text,p,w,h):
    m.print_on(material,text,w,h,lambda x,y: V(p)+V((x,y,0)),Z,1.16)


def fascia():
    m = Mesh("Alcantara dash and hexagonal outlets")
    def top(x):
        return V((x,-.219+.047*exp(-((x+.115)/.193)**6)+.024*exp(-((x-.316)/.187)**6),
                  -.722-.182*x*x))
    xs = span(88,-1.09,1.09)
    m.loft(m.suede,[[top(x)+V((0,y,z)) for x in xs] for y,z in
                    [(-.06,-.461),(-.018,-.28),(.003,-.045),(0,.014),(-.014,.035),
                     (-.09,.038),(-.158,.028),(-.308,-.021)]],Y+Z)
    for mat,y,z,r in [(m.thread,-.015,.036,.0016),(m.carbon,-.14,.034,.015),
                      (m.alloy,-.125,.043,.002),(m.thread,-.167,.029,.001)]:
        m.tube(mat,[top(x)+V((0,y,z)) for x in xs],r,8)
    for x in [-.408,.225,.362,.676]:
        p = top(x)+V((0,-.071,.059))
        for mat,a,z in [(m.carbon,1,0),(m.alloy,.92,.002),(m.ink,.875,.003),(m.black,.76,.004)]:
            m.plate(mat,[p+v*a+Z*z for v in hexagon(.151,.082,.026)],-Z*.031,.002)
        for i in range(-2,3):
            w = .051-abs(i)*.005
            m.box(m.grille,p+V((0,.009*i,.006)),(2*w,.003,.005))
        m.box(m.alloy,p+Z*.009,(.009,.036,.005),.001)
    label(m,m.alloy,"Performante",(.506,-.29,-.688),.144,.024)
    m.finish()


def binnacle():
    mount = node("Instruments",at=(-.107,-.159,-.649),rot=Quaternion(X,radians(-12)))
    m = Mesh("Corsa display",mount)
    for r,z,material in [(1.13,-.01,m.suede),(1.066,0,m.carbon),(1.026,.002,m.grille),(1,.004,m.screen)]:
        m.plate(material,[V((p.x*r,p.y*r,z)) for p in hexagon(.378,.131,.042)],-Z*.068,.004)
    m.box(m.hide,(0,-.084,-.025),(.247,.054,.052),.006)
    node("SpeedDisplay",mount,(0,.002,.009))
    label(m,m.lcd,"km/h",(0,-.017,.007),.027,.007)
    label(m,m.amber,"CORSA",(0,.026,.007),.034,.008)
    label(m,m.lcd,"V10",(-.109,.026,.007),.036,.012)
    label(m,m.lcd,"RPM x 1000",(.106,.026,.007),.061,.008)
    def radial(i):
        a = radians(210-i*240/45)
        return V((cos(a),sin(a),0))
    for i in range(46):
        d = radial(i)
        mat = m.signal if i>=39 else (m.lcd if i%5==0 else m.grille)
        m.tube(mat,[d*(.053 if i%5==0 else .057)+Z*.007,d*.061+Z*.007],.0012,6)
        if i%5==0:
            label(m,mat,str(i//5),d*.045+Z*.007,.005,.008)
    for s in SIDES:
        for i in range(10):
            p = V((s*(.079+.0061*i),-.009+.012*(i/10)**2,.007))
            m.plate(m.amber if i<7 else m.signal,
                    [p+V((s*(x+.002*y),y*.009,0)) for x,y in [(0,0),(.004,0),(.004,1),(0,1)]],-Z*.001)
        label(m,m.lcd,"FUEL" if s<0 else "TEMP",(s*.103,-.022,.007),.028,.007)
        m.box(m.grille,(s*.107,-.034,.007),(.068,.001,.002))
    m.finish()
    needle = Mesh("Shift marker",node("TachNeedle",mount,(0,0,.009)))
    needle.plate(needle.signal,[radial(i)*r for i,r in
                 [(-.65,.034),(.65,.034),(.32,.063),(-.32,.063)]],-Z*.001)
    needle.finish()


def console():
    mount = node("Ignition bridge",at=(.261,-.415,-.581),
                 rot=Quaternion(Y,radians(-11)) @ Quaternion(X,radians(-26)))
    m = Mesh("Launch guard and toggles",mount)
    m.plate(m.carbon,[V((x,y,0)) for x,y in [
        (-.138,.11),(.138,.11),(.116,-.061),(.095,-.208),(-.095,-.208),(-.116,-.061)]],-Z*.086,.008)
    for i in range(-3,4):
        p = V((.032*i,.075,.004))
        m.box(m.ink,p,(.029,.049,.015),.003)
        m.box(m.alloy,p+Y*.008+Z*.012,(.022,.011,.023),.003)
        m.box(m.amber if i==0 else m.lcd,p+V((0,-.012,.009)),(.009,.002,.002))
    for i in [-1,0,1]:
        p = V((.071*i,.006,.006))
        m.disc(m.alloy,p,Z,.029,.016,36,.002)
        m.disc(m.ink,p+Z*.003,Z,.025,.012,36,.003)
        label(m,m.lcd,["22","AUTO","22"][i+1],p+Z*.004,.028,.011)
    m.plate(m.red,[p+V((0,-.082,.022)) for p in hexagon(.132,.068,.02)],-Z*.025,.005)
    label(m,m.white,"START",(0,-.082,.023),.061,.012)
    m.finish()


def wheel():
    column = node("SteeringWheel",at=(-.079,-.343,-.477),rot=Quaternion(X,radians(-15)))
    m = Mesh("Suede rim and spokes",column)
    def grip(a):
        return V((.166*cos(a),max(-.139,min(.159,.166*sin(a))),0))
    aa = span(128,0,tau)[:-1]
    m.tube(m.suede,[grip(a) for a in aa],[.018+.004*cos(a)**8 for a in aa],18,True,Z)
    for i in range(98):
        m.tube(m.thread,[grip(a)*.937+Z*.015 for a in
                         span(2,tau*i/98,tau*(i+.61)/98)],.00094,5)
    for a in [.74,pi-.74,pi+.57,-.57,pi/2]:
        m.tube(m.thread if a==pi/2 else m.carbon,
               [grip(t) for t in span(9,a-.064,a+.064)],.019 if a==pi/2 else .021,18)
    for s in SIDES:
        m.plate(m.carbon,[V((s*x,y,.008)) for x,y in
                        [(.042,.048),(.146,.028),(.149,-.016),(.053,-.035)]],-Z*.036,.004)
        m.plate(m.alloy,[V((s*x,y,-.008)) for x,y in
                        [(.016,-.042),(.047,-.042),(.026,-.137),(.013,-.144)]],-Z*.021,.004)
        p = V((s*.103,.003,.012))
        m.plate(m.ink,[p+v for v in rounded(.065,.032,.009)],-Z*.016,.003)
        for j in range(-3,4):
            m.box(m.alloy,p+V((.002*j,0,.002)),(.001,.013,.004))


        for d in SIDES:
            m.tube(m.lcd,[p+V((d*.02,.003,.003)),p+V((d*.024,0,.003)),
                          p+V((d*.02,-.003,.003))],.0009,6)
        m.plate(m.alloy,[V((s*x,y,-.058)) for x,y in [
            (.084,-.032),(.132,-.024),(.124,.1),(.113,.108),(.092,.08)]],-Z*.009,.004)
        label(m,m.ink,"+" if s>0 else "−",(s*.112,.077,-.057),.012,.012)
    m.plate(m.hide,[p+Z*.024 for p in hexagon(.152,.113,.033)],-Z*.071,.008)
    crest(m,Z*.026,Y,.028)
    m.plate(m.red,[p+V((0,-.09,.017)) for p in hexagon(.058,.04,.01)],-Z*.022,.004)
    label(m,m.lcd,"ANIMA",(0,-.09,.018),.038,.007)
    m.finish()


def build():
    frame()
    fascia()
    binnacle()
    console()
    wheel()
