"""Left-hand eye space, independent gauges and live reflecting mirror meshes."""
from studio import Mesh, node, V, ZERO, X, Y, Z, SIDES, cos, sin, pi, radians, Quaternion, span, exp
from exterior import ring, circle, steering, scoop, pony


def mirror(name,pos,target,w,h):
    rot=Z.rotation_difference((V(target).normalized()-V(pos).normalized()).normalized())
    mount=node(name+' Arm',at=pos,rot=rot)
    inside=name=='MirrorCenter'
    m=Mesh(name+' Trim',mount)
    contour=ring(ZERO,X,Y,w,h,h*(.24 if inside else .45),8)
    edge=[p+Z*.001 for p in contour]
    m.plate(m.ink if inside else m.hood,[V((p.x*1.11,p.y*1.24,-.004)) for p in edge],-Z*(.029 if inside else .083),.009)
    m.tube(m.chrome,edge,.004,8,True)
    m.tube(m.ink,[p*.966 for p in edge],.0027,6,True)
    m.finish()
    m=Mesh(name,mount)
    m.add(m.steel,contour,[range(len(contour))],Z)
    glass=m.finish().data
    layer=glass.uv_layers.new(name="Reflection")
    for i,l in enumerate(glass.loops):
        p=contour[l.vertex_index]
        layer.data[i].uv=(p.x/w+.5,p.y/h+.5)


def cabin():
    m=Mesh("Vinyl cabin, chrome and safety glass")
    mirror('MirrorCenter',(.236,.224,-.665),(0,-.067,1),.217,.067)
    mirror('MirrorLeft',(-.719,-.07,-.753),(-.50,-.098,1),.151,.085)
    mirror('MirrorRight',(1.324,-.102,-1.399),(.51,-.092,1),.231,.135)
    def head(u):
        return V((.553*u,.305-.046*u*u,-.563+.019*u*u))
    us=span(30,-1,1)
    m.patch(m.cloth,span(5),us,lambda t,u:head(u)+V((t*u*.04,t*.076,t*.571)),-Y)
    m.tube(m.leather,[head(u) for u in us],.021,10)
    m.tube(m.chrome,[head(u)-Y*.016 for u in us],.005)
    m.tube(m.chrome,[(.236,.308,-.54),(.236,.278,-.655),(.236,.22,-.71)],.007)
    m.oval(m.ink,(.236,.287,-.65),(.025,.028,.027))
    m.patch(m.glass,[0,.03],us,lambda t,u:head(u).lerp(V((.78*u,-.245,-.981)),t),Z)
    for d in SIDES:
        at=V((-.712,-.089,-.794) if d<0 else (1.335,-.13,-1.46))
        base=V((d*.672,-.252,-.916))
        pts=[head(d).lerp(base,t)+V((.021*d,.014,-.029))*sin(pi*t) for t in span(20)]
        m.tube(m.leather,pts,.042,14)
        m.tube(m.chrome,[p+V((-.032*d,0,.025)) for p in pts],.007)
        m.tube(m.ink,[p+V((.028*d,0,.023)) for p in pts],.012)
        m.tube(m.chrome,[at,at-Y*.08-X*d*.04,at-Y*.17-X*d*.194],.012)
        top=[V((d*x,y,z)) for x,y,z in [(.546,-.245,-.128),(.619,-.218,-.599),
                                            (.749,-.232,-.879),(.914,-.282,-1.013)]]
        m.loft(m.leather,[top,[p-Y*.51 for p in top]],-X*d)
        m.tube(m.chrome,top,.006)
        for k in range(9):
            m.tube(m.cloth,[p-Y*(.035+k*.026) for p in top],.004)
    # A long bonnet with the visible carburettor scoop, translated from the body.
    us=span(34,-1,1)
    def lid(u,t):
        return V((u*.888+.068,-.272-.081*t+.038*u**6,-1.026-t*1.232+u*u*.063))
    m.patch(m.hood,span(12),us,lambda t,u:lid(u,t),Y)
    for d in SIDES:
        m.tube(m.chrome,[lid(d*.84,t) for t in span(20)],.003)
        m.tube(m.ink,[lid(u,0)+Y*.008 for u in span(16,d*.065,.735*d)],.009)
        m.tube(m.rim,[lid(u,0)+Y*.017 for u in span(16,d*.065,.735*d)],.004)
    m.finish()
    ram=Mesh('Ram air intake')
    scoop(ram,False)
    ram.finish((.154,-1.162,-.325))


def gauge(m,center,r,name):
    big=name in ['SpeedNeedle','TachNeedle']
    for mat,w,z in [(m.ink,1.09,0),(m.chrome,1.032,.003),(m.rim,.966,.0035),(m.black,.914,.004)]:
        m.disc(mat,center+Z*z,Z,r*w,.016,52,.0016)
    n=45 if name=='SpeedNeedle' else (40 if big else 12)
    for i,a in enumerate(span(n,radians(210),radians(-30))):
        v=X*cos(a)+Y*sin(a)
        t=Y*cos(a)-X*sin(a)
        major=i%(5 if big else 3)==0
        redline=(name=='TachNeedle' and i>=33) or (name=='SpeedNeedle' and i>38)
        color=m.pointer if redline else m.lit
        m.plate(color,[center+v*j*r+t*k+Z*.005 for j,k in
                [(.68 if major else .77,-.0009),(.88,-.0009),(.88,.0009),(.68 if major else .77,.0009)]],-Z*.002)
        if major and big:
            number=str(i*10 if name=='SpeedNeedle' else i//5)
            p=center+v*r*.556+Z*.0057
            m.print_on(m.lit,number,.0042*len(number),.0078,lambda u,h:p+X*u+Y*h,Z)
    if big:
        m.print_on(m.lit,"km/h" if name=='SpeedNeedle' else "RPM x1000",.023,.0042,
                   lambda u,h:center+V((u,h-.015,.006)),Z)
        if name=='SpeedNeedle':
            p=V((-.122,-.175,-.651))
            m.plate(m.chrome,ring(p,X,Y,.068,.033,.005),-Z*.021,.002)
            m.plate(m.ink,ring(p+Z*.001,X,Y,.064,.029,.004),-Z*.008)
            node('SpeedDisplay',at=p+Z*.004)
        piece=node(name,at=center+Z*.008)
        needle=Mesh(name+' pointer',piece)
        v=X*cos(radians(210))+Y*sin(radians(210))
        t=Z.cross(v)
        needle.plate(m.pointer,[v*a+t*b for a,b in [(-.013,-.002),(.052,-.0008),(.052,.0008),(-.013,.002)]],-Z*.002)
        needle.disc(m.chrome,Z*.002,Z,.006,.004,22)
        needle.finish()
    else:
        m.print_on(m.ivory,name,.021,.0052,lambda u,h:center+V((u,h-.011,.007)),Z)
        m.tube(m.pointer,[center+Z*.006,center+V((-.012,.018,.006))],.001)
        m.disc(m.steel,center+Z*.007,Z,.004,.004,12)


def dashboard():
    m=Mesh('Deluxe dashboard and Philco radio')
    def top(x):
        return -.221+.091*exp(-((x+.117)/.271)**6)+.072*exp(-((x-.544)/.237)**6)
    xs=span(110,-.919,1.045)
    m.loft(m.leather,[[V((x,top(x)+u,v-.118*x*x)) for u,v in [
            (-.11,-1.18),(-.046,-.924),(-.002,-.803),(.008,-.714),(.003,-.674),(-.012,-.663),
            (-.027,-.667),(-.041,-.706),(-.233,-.715),(-.247,-.673),(-.27,-.668),(-.49,-.782)]] for x in xs],Z+Y)
    for x,y,w in [(-.119,-.238,.486),(.525,-.265,.369)]:
        p=V((x,y,-.685))
        m.plate(m.chrome,ring(p,X,Y,w,.158,.046),-Z*.068,.004)
        m.plate(m.wood,ring(p+Z*.004,X,Y,w-.009,.147,.044),-Z*.01,.003)
        m.tube(m.ink,ring(p+Z*.006,X,Y,w-.01,.148,.046),.002,6,True)
    for x in [-.483,.759]:
        for r,mat in [(.056,m.chrome),(.05,m.black)]:
            m.disc(mat,(x,-.312,-.672+r*.009),Z,r,.102,36)
        for y in span(7,-.041,.041):
            m.box(m.steel,(x,y-.312,-.67),(2*(.05**2-y*y)**.5,.002,.004))
    for x,name in [(-.202,'TachNeedle'),(-.046,'SpeedNeedle')]:
        gauge(m,V((x,-.236,-.662)),.063,name)
    for x,name in [(-.316,'FUEL'),(.067,'TEMP')]:
        gauge(m,V((x,-.244,-.663)),.033,name)
    gauge(m,V((.524,-.262,-.668)),.054,'TIME')
    m.print_on(m.chrome,"M U S T A N G",.096,.012,lambda u,v:V((u+.624,v-.29,-.675)),Z)
    p=V((.229,-.312,-.658))
    m.plate(m.wood,ring(p,X,Y,.211,.278,.018),-Z*.089,.007)
    m.plate(m.chrome,ring(p+Z*.005,X,Y,.187,.069,.006),-Z*.012,.004)
    m.plate(m.black,ring(p+Z*.009,X,Y,.128,.048,.007),-Z*.009)
    for d in SIDES:
        m.disc(m.chrome,p+V((d*.079,0,.019)),Z,.014,.017,28,.003)
        m.disc(m.ink,p+V((d*.079,0,.02)),Z,.011,.008,24)
    for i,x in enumerate(span(21,-.056,.056)):
        m.box(m.lit,p+V((x,.005,.012)),(.001,.006 if i%3 else .011,.002))
    m.box(m.pointer,p+V((.016,.004,.014)),(.002,.024,.002))
    for u in span(5,-.05,.05):
        m.box(m.steel,p+V((u,-.014,.017)),(.017,.009,.012),.002)
    for y in [-.083,-.063,-.043]:
        m.box(m.ink,p+V((0,y,.002)),(.147,.012,.011))
        m.box(m.chrome,p+V((y,y,.014)),(.017,.008,.02))
    m.print_on(m.chrome,'BOSS 429',.121,.019,lambda u,v:p+V((u,v+.068,.005)),Z)
    m.disc(m.ink,(-.123,-.358,-.512),Z,.051,.24,26)
    m.finish()


def build():
    cabin()
    dashboard()
    steering(None,(-.122,-.383,-.49),True)
