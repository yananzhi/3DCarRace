"""1969 SportsRoof. Stations in metres, origin halfway between the axles."""
from studio import (Mesh, X, Y, Z, ZERO, V, SIDES, Quaternion, span, mix, curve,
                    smooth, sample, sat, node, radians, cos, sin, exp, pi, tau, sqrt)

AXLE = 1.3716
EYE = V((-.365,1.121,.275))
# sill station, half width, fender peak, inner bonnet/deck height
SECTIONS = [
    (-2.245,.853,.819,.807),(-2.145,.890,.85,.830),(-1.74,.918,.881,.851),
    (-1.37,.925,.895,.865),(-.947,.916,.886,.873),(-.62,.901,.872,.874),
    (-.08,.890,.857,.849),(.437,.894,.854,.845),(.707,.913,.887,.848),
    (.96,.929,.954,.883),(1.311,.934,.987,.912),(1.86,.921,.956,.911),
    (2.265,.896,.918,.899),(2.395,.876,.931,.922),(2.45,.837,.932,.925)]


def rounded(w,h,r,n=5):
    return [(u*(w/2-r)+cos(a)*r,v*(h/2-r)+sin(a)*r)
            for i,(u,v) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
            for a in span(n,pi*.5*i,pi*.5*(i+1))]


def ring(p,u,v,w,h,r,n=5):
    return [p+u*x+v*y for x,y in rounded(w,h,r,n)]


def circle(p,u,v,r,n):
    return [p+r*(u*cos(a)+v*sin(a)) for a in span(n,0,tau)[:-1]]


def belt(z):
    return sample(SECTIONS,z,2)


def side(d,y,z):
    h = belt(z)
    k = h-y
    arch = sqrt((abs(z)-AXLE)**2+max(0,y-.345)**2)
    shoulder = .034*smooth((k-.009)/.088)
    tumble = .069*smooth((.47-y)/.252)
    crease = .019*exp(-((k-.127)/.038)**2) + .014*exp(-((y-.321)/.026)**2)
    flare = .026*smooth((.461-arch)/.065)
    relief = .019*exp(-((y-.47)/.155)**2)*smooth((z+.845)/.33)*smooth((.87-z)/.23)
    return V((d*(sample(SECTIONS,z)-.046+shoulder+crease-tumble+flare-relief),y,z))


def crown(x,z):
    # A shallow power bulge, then a return into the independent fender ridges.
    w = sample(SECTIONS,z)-.046
    t = abs(x)/w
    h = sample(SECTIONS,z,3)
    y = mix(h,belt(z),smooth((t-.71)/.29))
    y += (.022*exp(-(t/.42)**4)-.013*exp(-((t-.736)/.139)**2))*smooth((-z-.58)/.28)
    return V((x,y,z))


def coachwork(shell):
    m = Mesh("Rolled wings and rocker panels",shell)
    arc = span(m.n(52,22),0,pi)
    spans = [(-2.245,-AXLE-.384,14),(-AXLE+.384,AXLE-.384,53),(AXLE+.384,2.45,22)]
    for d in SIDES:
        edge = []
        for i,(start,end,n) in enumerate(spans):
            edge += [(z,.21+.043*smooth((-z-1.79)/.4)+.08*smooth((z-1.83)/.46))
                     for z in span(m.n(n,n//2),start,end)]
            if i<2:
                station = (-1,1)[i]*AXLE
                edge += [(station-.384*cos(a),.345+.382*sin(a)) for a in arc]
        # The wheel arches are true openings. Return the lips into black tubs.
        def section(z,low):
            h=belt(z)
            levels = [.0,.025,.075,.14,.2,.29,.38,.49,.60,.70,.74,.78,.81,.84,.89,.93,.97,.995,1]
            if m.race:
                levels = [0,.135,.27,.56,.73,.81,.9,.97,1]
            return [side(d,mix(low,h,t),z) for t in levels]
        # At each arch tangent both vertical edges share the upper profile.
        # Do not loft two coincident columns of faces across one another.
        sections = [section(z,max(low,.345)) for z,low in edge]
        unique = [i for i,(z,y) in enumerate(edge) if i==0 or z>edge[i-1][0]+.00001]
        m.loft(m.paint,[sections[i] for i in unique],X*d)
        for i0,i1,n in spans:
            def apron(z,t):
                sill = .21+.043*smooth((-z-1.79)/.4)+.08*smooth((z-1.83)/.46)
                return side(d,mix(sill,.345,t),z)
            m.patch(m.paint,span(m.n(n,n//2),i0,i1),span(6),apron,X*d)
        lip = [side(d,y,z) for z,y in edge]
        m.loft(m.paint,[lip,[p-X*d*.016-Y*.005 for p in lip]],-Y)
        m.loft(m.black,[[p-X*d*.016-Y*.005 for p in lip],[V((d*.564,p.y-.02,p.z)) for p in lip]],-Y)
        for z in [-AXLE,AXLE]:
            arch = [side(d,.345+.382*sin(a),z-.384*cos(a)) for a in arc]
            m.tube(m.paint,arch,.009)
            m.add(m.black,[V((d*.564,p.y-.03,p.z)) for p in arch]+
                  [V((d*.564,.176,z+.384)),V((d*.564,.176,z-.384))],[range(len(arch)+2)],X*d)
        for z0,z1,fn in [(-2.245,-.74,lambda z:0),(-.74,1.944,lambda z:.741-.06*smooth((z-.87)/.72)),
                         (1.944,2.45,lambda z:0)]:
            def deck(z,t):
                return crown(d*mix(fn(z),sample(SECTIONS,z)-.046,t),z)
            m.patch(m.paint,span(m.n(42,18),z0,z1),span(m.n(18,9)),deck,Y)
        for z0,z1 in [(-2.245,-.74),(1.943,2.443)]:
            m.tube(m.black,[crown(d*(.647+.065*smooth((z+2.2)/1.52)),z)+Y*.0005
                            for z in span(m.n(36,14),z0,z1)],.0027)
        # Door shuts, handles, locks, bright sill and rising quarter inlet.
        def flank(y,z,dx=.002):
            return side(d,y,z)+X*d*dx
        def line(coords,mat,r,closed=False):
            m.tube(mat,[flank(p.x,p.y) for p in curve([(y,z,0) for y,z in coords],m.n(5,2),closed)],r,loop=closed)
        line([(.87,-.711),(.757,-.756),(.54,-.763),(.315,-.733),(.274,-.699),
              (.263,-.59),(.263,.398),(.284,.522),(.396,.546),(.71,.551),(.863,.596)],m.black,.0033)
        line([(.873,-.799),(.639,-.843),(.386,-.846),(.214,-.837)],m.ink,.0027)
        line([(.23,-.969),(.227,0),(.23,.955)],m.chrome,.008)
        line([(.241,-.969),(.239,0),(.242,.955)],m.steel,.004)
        line([(.854,.56),(.894,.80),(.933,1.204),(.902,1.86),(.888,2.283)],m.paint,.005)
        handle=flank(.771,.373,.018)
        m.oval(m.chrome,handle,(.022,.014,.086))
        for k in [-1,1]:
            m.disc(m.steel,handle+Z*.061*k,X*d,.014,.042,12)
        key=flank(.694,.424,.009)
        m.disc(m.chrome,key,X*d,.0125,.015,16,.002)
        m.box(m.black,key+X*d*.001,(.002,.012,.002))
        # The 1969 vent sits high in the rear haunch, behind the door seam.
        outline=[(.842,.671),(.87,.767),(.882,1.007),(.844,1.194),(.735,.87),(.687,.718)]
        loop=[flank(p.x,p.y,.009) for p in curve([(y,z,0) for y,z in outline],m.n(5,2),True)]
        mound=[p+X*d*.045*sat((1.16-p.z)/.4) for p in loop]
        m.loft(m.paint,[loop,mound],X*d,wrap=True)
        m.add(m.paint,mound,[range(len(mound))],X*d)
        scoop = [flank(y,z,.012)+d*X*dx for y,z,dx in
                 [(.834,.663,.003),(.838,.7,.045),(.717,.758,.045),(.71,.707,.001)]]
        m.plate(m.black,scoop,Z*.018)
        m.tube(m.paint,scoop,.007,loop=True)
        for h in [.308,.32]:
            line([(h,-.943),(h,0),(h,.962)],m.paint,.0035)
        for z,mat,h in [(-1.99,m.amber,.526),(2.113,m.red,.596)]:
            p=flank(h,z,.01)
            m.plate(m.chrome,ring(p,Z,Y,.136,.047,.009),-X*d*.019,.003)
            m.plate(mat,ring(p+X*d*.004,Z,Y,.122,.032,.006),-X*d*.006,.002)
        # Fender lettering. Normal faces out and reads left-to-right on both sides.
        if not m.race:
            m.print_on(m.ink,"BOSS 429",.211,.038,lambda u,v:flank(.666+v,-.98-u*d,.004),X*d)
        else:
            m.box(m.ink,flank(.669,-.972),(.005,.018,.172))
    m.box(m.black,(0,.205,0),(1.36,.108,4.22))
    # Stop the engine bay and rear structure at the cabin bulkheads.
    for front,rear in [(-2.20,-.672),(.913,2.20)]:
        m.box(m.black,(0,.427,(front+rear)/2),(1.12,.385,rear-front))
    m.finish()

def greenhouse(shell):
    m=Mesh("SportsRoof and bright window surrounds",shell)
    stations=[(-.765,.858,.751),(-.679,.936,.737),(-.195,1.242,.630),(-.085,1.287,.620),
              (.125,1.314,.624),(.426,1.317,.624),(.71,1.295,.622),(.857,1.273,.618),
              (1.401,1.119,.604),(1.904,.956,.634),(1.973,.906,.668)]
    def roof(z,u):
        return V((sample(stations,z,2)*u,sample(stations,z)-.046*u**4-.013*u*u,
                  z+.125*u*u*smooth((.04-z)/.69)))
    def corner(z,d):
        return crown(d*(.741-.06*smooth((z-.87)/.72)),z)-Y*.005
    for z0,z1,mat in [(-.765,-.15,m.glass),(-.15,.853,m.paint),(.853,1.971,m.glass)]:
        xs=span(m.n(34,12),-1,1)
        zs=span(m.n(28,12),z0,z1)
        m.patch(mat,zs,xs,roof,Y)
        for z in (z0,z1):
            m.tube(m.chrome,[roof(z,u) for u in xs],.009)
        if mat==m.paint:
            m.patch(m.cloth,zs,xs,lambda z,u:roof(z,u)-.018*Y,-Y)
    for d in SIDES:
        def pillar(z,t):
            top=roof(z,d)
            base=corner(top.z,d)
            return top.lerp(base,t)+X*d*.013*sin(pi*t)
        def edge(z,t):
            return pillar(z,t)+X*d*.005
        for a,b,mat in [(-.765,-.175,m.paint),(-.175,.74,m.paint),(.74,1.972,m.paint)]:
            zs=span(m.n(25,10),a,b)
            if b<1:
                m.patch(m.glass,zs,span(5,.09,1),pillar,X*d)
                m.patch(mat,zs,span(4,0,.094),edge,X*d)
                m.tube(m.ink,[edge(z,.095) for z in zs],.014)
                m.tube(m.chrome,[edge(z,.076)+X*d*.007 for z in zs],.008)
            else:
                m.patch(mat,zs,span(10),pillar,X*d)
            m.tube(m.chrome,[edge(z,.025) for z in zs],.006)
        # Quarter-window rake, vent-window divide, A pillar and rocker trim.
        for z,t in [(.738,1),(.565,.985),(-.469,.991)]:
            m.tube(m.ink,[edge(z,u) for u in span(10,.087,t)],.012)
            m.tube(m.chrome,[edge(z,u)+d*X*.01 for u in span(10,.087,t)],.005)
        m.tube(m.chrome,[corner(z,d)+Y*.009 for z in span(32,-.665,.764)],.009)
        m.tube(m.ink,[roof(z,d) for z in span(22,-.71,-.134)],.029)
        m.tube(m.paint,[roof(z,d)+X*d*.008+Y*.008 for z in span(22,-.716,-.134)],.026)
        m.tube(m.chrome,[roof(z,d)+Y*.023-X*d*.016 for z in span(22,-.716,-.134)],.008)
        m.loft(m.paint,[[corner(z,d) for z in span(32,-.75,1.965)],
                        [V((d*.743,.827,z)) for z in span(32,-.75,1.965)]],d*X)
        # Painted aerodynamic door mirrors.
        p=V((d*.95,.935,-.445))
        m.tube(m.paint,[V((d*.81,.855,-.455)),p-Y*.026],[.029,.019],10)
        m.oval(m.paint,p,(.087,.053,.089))
        m.oval(m.ink,p+Z*.052,(.079,.046,.028))
        m.oval(m.steel,p+Z*.058,(.075,.042,.026))
        if not m.race:
            wiper=[roof(-.711,d*.49)+Y*.011,roof(-.684,d*.34)+Y*.014,roof(-.656,d*.14)+Y*.012]
            m.tube(m.ink,wiper,.006)
            m.tube(m.rubber,[roof(-.657,d*u)+Y*.013 for u in span(14,-.16,.443)],.008)
    m.finish()


def scoop(m,model=True):
    mat=m.paint if model else m.hood
    def point(t,u):
        z=mix(-1.924,-.984,t)+.046*u*u
        x=u*(.294+.031*sin(pi*t))
        height=(.101+.014*sin(pi*t))*(1-smooth((t-.23)/.77))
        return crown(x,z)+Y*((height+.006)*(1-.087*u**4))
    for d in SIDES:
        ts=span(m.n(28,12))
        m.patch(mat,ts,span(12),lambda t,u:point(t,u*d),Y)
        ledge=[point(t,d) for t in ts]
        root=[crown(p.x*1.133,p.z) for p in ledge]
        m.loft(mat,[ledge,[a.lerp(b,.13)+X*d*.012 for a,b in zip(ledge,root)],root],X*d)
        m.tube(m.ink,root,.0025)
    inlet=[point(0,u) for u in span(32,-1,1)]
    lower=[crown(p.x*1.12,p.z)+Y*.005 for p in inlet]
    m.loft(m.black,[inlet,lower],-Z)
    m.tube(mat,inlet,.008)
    m.tube(mat,lower,.007)
    for t in [.24,.49,.74]:
        m.tube(m.rim,[a.lerp(b,t)-Z*.002 for a,b in zip(inlet,lower)],.0028)
    for u in span(8,-.94,.94):
        p=point(0,u)-Z*.006
        m.tube(m.ink,[p,crown(p.x,p.z)],.003)


def pony(m,p,w,front):
    # A small cast badge built from an outlined running horse and separate mane.
    path=[(-49,6),(-44,11),(-37,17),(-37,21),(-32,18),(-23,18),(-10,11),(2,10),(15,11),
          (25,8),(33,10),(41,8),(51,0),(39,4),(34,3),(47,-6),(38,-4),(27,1),
          (24,-4),(31,-7),(40,-16),(36,-16),(27,-11),(18,-10),(15,-6),(11,-10),
          (4,-13),(-4,-20),(-8,-20),(1,-10),(6,-5),(-5,-6),(-16,-3),(-22,-5),(-30,-14),
          (-41,-14),(-45,-17),(-44,-11),(-32,-10),(-27,-3),(-35,0),(-41,-7),(-46,-6),
          (-37,4),(-26,3),(-32,11),(-39,9),(-45,3)]
    m.plate(m.chrome,[p+V((x*w/100*(-front.z),y*w/100,0)) for x,y in path],-front*w*.04)


def bumper(m,s,z,h):
    rows=[]
    for u in span(m.n(60,20),-1,1):
        p=V((u*.926,h+.012*u*u,z-s*(.034*abs(u)+.213*u**32)))
        rows.append([p+V((u*.022*dx,y,s*dx*.025)) for y,dx in
                     [(.05,-1.3),(.049,.25),(.037,.89),(.022,1),(-.021,1),(-.045,.68),(-.05,-.7),(-.032,-2),(.049,-2)]])
    m.loft(m.chrome,rows,Z*s,wrap=True)
    for d in SIDES:
        for u in [.46,.815]:
            m.oval(m.chrome,(u*d,h,z+s*(.026-u*.037)),(.011,.011,.006),12)


def number_plate(m,s,z,h):
    pos=V((0,h,z))
    m.plate(m.chrome,ring(pos,X,Y,.32,.157,.014),-Z*s*.031,.004)
    m.plate(m.blue,ring(pos+Z*s*.004,X,Y,.306,.143,.009),-Z*s*.012)
    m.print_on(m.ivory,'BOSS 429' if s==1 else '1969',.247 if s==1 else .174,.077,
               lambda x,y:pos+V((x*s,y-.008,.006*s)),s*Z)
    if not m.race:
        m.print_on(m.amber,'MICHIGAN',.108,.014,lambda x,y:pos+V((x*s,y+.049,.006*s)),s*Z,1.31)
    for u in SIDES:
        for v in SIDES:
            m.disc(m.chrome,pos+V((u*.104,v*.058,s*.008)),s*Z,.005,.006,8)


def fascia(shell):
    m=Mesh("Quad sealed beams and recessed grille",shell)
    scoop(m)
    def front(u,y):
        return V((u*(.84+.015*sin(y*6)),y,-2.25+.027*abs(u)+.018*u**8))
    us=span(m.n(62,28),-1,1)
    def wrap(u,y):
        p=front(u,y)
        p.x=u*abs(side(1,y,-2.245).x)
        p.z=-2.247+.039*u*u
        return p
    def hoodlip(u):
        return crown(u*.807,-2.245)
    mid=[wrap(u,.79) for u in us]
    m.loft(m.paint,[[hoodlip(u) for u in us],[hoodlip(u)-Z*.027-Y*.018 for u in us],mid],-Z)
    m.patch(m.paint,span(12,.249,.79),us,lambda y,u:wrap(u,y),-Z)
    for d in SIDES:
        m.loft(m.paint,[[side(d,h,-2.245) for h in span(16,.25,.813)],
                        [wrap(d,h) for h in span(16,.25,.813)]],X*d)
    def grille(w,h,y,z,r=.044):
        return [V((x*(1+v*.414),y+v,z+.064*abs(x))) for x,v in rounded(w,h,r,m.n(7,3))]
    m.plate(m.black,grille(1.284,.292,.643,-2.304),Z*.054)
    m.tube(m.chrome,grille(1.281,.294,.643,-2.318),.009,loop=True)
    m.tube(m.rim,grille(1.265,.273,.643,-2.32),.006,loop=True)
    for y in span(m.n(16,9),.522,.759):
        w=.627*(1+(y-.644)*.42)
        m.tube(m.rim,[V((x,y,-2.308+.064*abs(x))) for x in [-w,0,w]],.0031,4)
    if not m.race:
        for x in span(83,-.608,.608):
            m.tube(m.rim,[(x,.526+max(0,abs(x)-.55)*.7,-2.308+.064*abs(x)),
                          (x,.768,-2.308+.064*abs(x))],.0024,4)
    pony(m,V((0,.649,-2.344)),.256,-Z)
    for d in SIDES:
        for x,h,z in [(.486,.642,-2.286),(.737,.648,-2.253)]:
            p=V((x*d,h,z))
            if x>.6:
                m.disc(m.paint,p,-Z,.124,.071,36,.009)
            m.disc(m.black,p-Z*.003,-Z,.111,.043,36,.006)
            for r,depth,mat,thick in [(.102,.008,m.chrome,.0075),(.093,.009,m.rim,.007),(.082,.012,m.chrome,.005)]:
                m.tube(mat,circle(p-Z*depth,X,Y,r,m.n(48,22)),thick,loop=True)
            lens=p-Z*.012
            m.oval(m.lamp,lens,(.081,.081,.012),m.n(32,16))
            if not m.race:
                for u in span(15,-.075,.075):
                    b=sqrt(.081**2-u*u)
                    m.tube(m.rib,[lens+V((u,v,-.0125*sqrt(max(0,1-(u*u+v*v)/.081**2))))
                                  for v in span(8,-b,b)],.0011,4)
        node('Headlamp_'+('L' if d<0 else 'R'),shell,(d*.712,.645,-2.337))
        p=V((d*.571,.355,-2.264))
        m.plate(m.chrome,ring(p,X,Y,.195,.067,.018),Z*.061,.007)
        m.plate(m.amber,ring(p-Z*.008,X,Y,.166,.047,.011),Z*.014,.005)
        for i in range(1,5):
            m.box(m.rim,(d*(.315+i*.021),.34,-2.249),(.009,.059,.028))
    m.plate(m.black,ring(V((0,.337,-2.267)),X,Y,.587,.102,.026),Z*.047)
    for h in [.303,.323,.343,.363]:
        m.box(m.rim,(0,h,-2.269),(.566,.004,.005))
    m.loft(m.ink,[[V((u*w,h+.028*u*u,z+.12*abs(u)**3)) for u in us] for w,h,z in
                  [(.845,.264,-2.21),(.885,.199,-2.27),(.901,.152,-2.319),(.912,.14,-2.351),(.917,.134,-2.353)]],-Z)
    bumper(m,-1,-2.32,.466)
    number_plate(m,-1,-2.335,.318)
    m.finish()


def tail(shell):
    m=Mesh("Recessed transom and six tail lenses",shell)
    us=span(m.n(54,24),-1,1)
    def end(u,y):
        return V((u*side(1,y,2.45).x,y,2.448-.023*u**4))
    m.patch(m.paint,span(15,.29,.916),us,lambda h,u:end(u,h),Z)
    m.loft(m.paint,[[crown(.791*u,2.45) for u in us],[end(u,.905)+Z*.019 for u in us],
                    [end(u,.88)+Z*.015 for u in us],[end(u,.847) for u in us]],Z)
    for d in SIDES:
        hs=span(20,.288,.931)
        m.loft(m.paint,[[side(d,h,2.45) for h in hs],[end(d,h) for h in hs]],d*X)
    plate=V((0,.709,2.459))
    m.plate(m.ink,ring(plate,X,Y,1.553,.289,.048),-Z*.048,.012)
    m.tube(m.chrome,ring(plate,X,Y,1.559,.289,.048),.006,loop=True)
    for h in span(m.n(17,8),.578,.838):
        m.box(m.rim,(0,h,2.461),(1.44,.002,.002))
    for d in SIDES:
        for i in range(3):
            p=V((d*(.369+.133*i),.709,2.475))
            height=.23-.009*i
            up=Y+X*d*.135
            for mat,w,h,dz in [(m.chrome,.116,height,0),(m.black,.102,height-.014,.006),
                                (m.red,.094,height-.024,.011),(m.stop,.077,height-.042,.017)]:
                m.plate(mat,ring(p+Z*dz,X,up,w,h,.016,m.n(5,2)),-Z*.019,.004)
            if not m.race:
                for u in span(6,-.035,.035):
                    m.tube(m.red,[p+Z*.0175+u*X+t*up for t in [-.082,.082]],.0012,4)
        m.disc(m.chrome,(d*.406,.372,2.466),Z,.043,.049,28,.005)
        m.disc(m.ivory,(d*.406,.372,2.469),Z,.033,.008,28,.004)
        p=V((d*.592,.261,2.481))
        m.disc(m.chrome,p,Z,.061,.283,36,.004)
        m.disc(m.black,p+Z*.001,Z,.053,.008,32,.004)
        m.tube(m.rim,circle(p+Z*.003,X,Y,.047,32),.003,loop=True)
    for mat,r,z in [(m.chrome,.108,2.488),(m.ink,.095,2.492),(m.chrome,.081,2.495),(m.ink,.074,2.497)]:
        m.disc(mat,(0,.71,z),Z,r,.024,m.n(52,24),.003)
    for x,mat in [(-.016,m.red),(0,m.ivory),(.016,m.blue)]:
        m.box(mat,(x,.71,2.499),(.015,.109,.003))
    pony(m,V((0,.711,2.506)),.129,Z)
    m.print_on(m.chrome,"M U S T A N G",.602,.033,lambda x,y:V((x,.888+y,2.474)),Z,1.65)
    bumper(m,1,2.516,.508)
    number_plate(m,1,2.48,.363)
    m.finish()


def steering(parent,point,detailed):
    root=node("SteeringWheel",parent,point,Quaternion(X,radians(-15)))
    m=Mesh("Walnut rim",root)
    m.tube(m.wood if detailed else m.leather,circle(ZERO,X,Y,.165,86 if detailed else 30),
           .0158,12 if detailed else 6,True)
    if detailed:
        m.tube(m.chrome,circle(Z*.002,X,Y,.180,88),.0018,5,True)
        m.tube(m.ink,circle(Z*.003,X,Y,.1497,88),.002,5,True)
    for a in [.105,pi-.105,pi*1.5]:
        v=X*cos(a)+Y*sin(a)
        u=Y*cos(a)-X*sin(a)
        m.plate(m.steel,[v*x+u*y+Z*z for x,y,z in [(.03,-.023,.026),(.159,-.017,.002),
                (.159,.017,.002),(.03,.023,.026)]],-Z*.007,.004)
        if detailed:
            for i in range(3):
                m.disc(m.ink,v*(.076+i*.028)+Z*(.021-i*.0052),Z,.009-i*.001,.007,20)
    m.disc(m.ink,Z*.036,Z,.057,.051,40,.008)
    m.disc(m.chrome,Z*.041,Z,.035,.013,38,.003)
    m.disc(m.red,Z*.043,Z,.029,.005,32,.002)
    if detailed:
        pony(m,Z*.046,.052,Z)
    m.finish()


def interior(shell):
    m=Mesh("Comfortweave cabin and console",shell)
    # Recess the carpet below the seat rails and the driver's heels.
    m.box(m.black,(0,.25,.118),(1.474,.028,1.62))
    for d in SIDES:
        x=d*.365
        for s in SIDES:
            m.box(m.ink,(x+s*.145,.312,.23),(.046,.104,.394))
        m.oval(m.leather,(x,.405,.231),(.237,.09,.298))
        m.plate(m.leather,ring(V((x,.773,.444)),X,Y+Z*.231,.451,.633,.093),Z*.096,.022)
        m.oval(m.leather,(x,1.095,.563),(.156,.082,.057))
        m.box(m.leather,(d*.741,.605,.247),(.082,.478,2.074))
        if not m.race:
            for u in span(9,-.14,.14):
                m.tube(m.cloth,[(x+u,y,.428+(y-.773)*.231) for y in [.502,1.021]],.014)
            m.tube(m.steel,[(x+u,.773+y,.439+y*.231) for u,y in rounded(.401,.57,.07)],.003,loop=True)
    m.box(m.leather,(0,.734,1.207),(1.437,.296,.44),.042)
    m.box(m.leather,(0,.719,-.531),(1.509,.215,.423),.032)
    m.box(m.ink,(0,.386,-.124),(.201,.292,.765),.014)
    m.tube(m.chrome,[(0,.508,-.115),(0,.624,-.084)],.011)
    m.oval(m.ivory,(0,.634,-.079),(.027,.024,.026))
    m.disc(m.ink,(-.365,.791,-.201),Z,.044,.21,16)
    m.finish()
    steering(shell,EYE+V((0,-.33,-.48)),False)
