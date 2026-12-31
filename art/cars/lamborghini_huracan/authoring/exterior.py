"""LP 640-4. Continuous shoulder, cut arches, separate glasshouse and aero surfaces."""
from studio import (Mesh, V, X, Y, Z, node, sample, mix, span, smooth, sat, SIDES,
                    Quaternion, radians, tau, pi, sin, cos, sqrt, curve)

# station, half beam, centre bonnet/deck, outer shoulder peak, inner shoulder rail
SECTIONS = [
    (-2.23, .837, .436, .507, .632),
    (-2.08, .905, .495, .581, .669),
    (-1.86, .944, .554, .666, .707),
    (-1.64, .957, .606, .734, .739),
    (-1.37, .962, .651, .779, .763),
    (-1.14, .955, .687, .783, .784),
    (-.88, .929, .726, .769, .797),
    (-.55, .908, .746, .767, .803),
    (-.12, .898, .761, .785, .792),
    (.32, .903, .792, .816, .784),
    (.71, .933, .835, .868, .772),
    (1.03, .963, .88, .914, .744),
    (1.34, .962, .894, .921, .684),
    (1.72, .949, .869, .878, .618),
    (2.02, .931, .83, .833, .574),
    (2.18, .888, .824, .821, .538),
]


def profile(z):
    return [sample(SECTIONS,z,i) for i in range(1,5)]


def longitudinal(x,z):
    # Bow both fascias around the corners, holding axle stations straight.
    return z + (.211*smooth((-z-1.71)/.52)-.157*smooth((z-1.73)/.45))*abs(x)**3


def bonnet(s,z,u):
    w,h,r,b = profile(z)
    x = b*u
    rib = smooth((-z-.93)/.74)
    y = mix(h,r-.022,abs(u)**(2+rib*2))
    y -= .018*rib*smooth((abs(u)-.49)/.17)*(1-smooth((abs(u)-.68)/.22))
    return V((s*x,y,longitudinal(x,z)))


def crease(z):
    w,h,r,b = profile(z)
    return r-.058


def well(z):
    offset = abs(abs(z)-1.31)
    if offset > .387:
        return .157
    if offset > .368:
        return mix(.34,.157,(offset-.368)/.019)
    return .34+sqrt(max(0, .368**2-offset**2))


def side(s,z,y):
    w,h,r,b = profile(z)
    t = sat((crease(z)-y)/.55)
    waist = smooth((z+1.015)/.44)*(1-smooth((z-.64)/.32))
    cut = waist*(.013+.072*smooth(t/.87))
    cut += waist*.062*smooth((z-.10)/.58)*sin(t*pi)
    cut += waist*.018*smooth((t-.47+.14*z)/.072)
    x = w-.024*t**3-cut
    return V((s*x,y,longitudinal(x,z)))


def surface(m):
    # Concentrate samples at the arch returns, belt line and bonnet darts.
    zz = set(span(m.n(88,35),-2.23,2.18))
    for q in SIDES:
        zz.update(q*1.31+.368*cos(a) for a in span(m.n(40,16),0,pi))
        zz.update(q*1.31+d for d in [-.387,-.376,.376,.387])
    zz = sorted(zz)
    for s in SIDES:
        for rows in [[z for z in zz if z<-.98]+[-.98], [.64]+[z for z in zz if z>.64]]:
            m.patch(m.paint,rows,span(m.n(24,9)),lambda z,u: bonnet(s,z,u),Y)
        def edge(z):
            w,h,r,b = profile(z)
            return [V((s*x,y,longitudinal(x,z))) for x,y in [
                (b,r-.022), (mix(b,w,.24),r-.008),(mix(b,w,.49),r),
                (mix(b,w,.69),r-.002),(mix(b,w,.86),r-.013),
                (w-.006,r-.036),(w,r-.058)]]
        m.loft(m.paint,[edge(z) for z in zz],s*X+Y)
        m.patch(m.paint,zz,span(m.n(16,7)),lambda z,t:
                side(s,z,mix(crease(z),well(z),t)),s*X)
        for axle in [-1.31,1.31]:
            lip = [side(s,z,well(z)) for z in zz if abs(z-axle)<.38701]
            m.loft(m.paint, [lip,[p-X*s*.021 for p in lip]],-Y)
            m.loft(m.black, [[p-X*s*d for p in lip] for d in [.02,.32]],-Y)
            m.add(m.black,[p-X*s*.319 for p in lip],[range(len(lip))],s*X)
            m.tube(m.paint,lip,.005,m.n(7,4))
        if not m.race:
            # Bonnet shut lines converge towards the nose.
            line = [bonnet(s,z,mix(.49,.90,(z+2.16)/1.18)) for z in span(44,-2.16,-.98)]
            m.tube(m.black,line,.0027,5)
            m.tube(m.black,[bonnet(s,-2.16,u) for u in span(20,0,.49)],.0025,5)
    m.box(m.black,(0,.147,.01),(1.31,.044,4.19))
    for z0,z1 in [(-2.21,-1.685),(-.932,.932),(1.685,2.16)]:
        m.box(m.carbon,(0,.154,(z0+z1)/2),(1.693,.032,z1-z0))


def grille(m,fn,left,right,bottom,top,radius):
    if m.race:
        return
    # Open honeycomb with a dark radiator behind.
    for i in range(int((right-left)/(sqrt(3)*radius))):
        for j in range(int((top-bottom)/(1.5*radius))):
            x = left+sqrt(3)*radius*(i+.5*(j%2))
            y = bottom+1.5*radius*j
            def ring(r):
                return [fn(x+r*sin(a),y+r*cos(a)) for a in span(6,0,tau)[:-1]]
            m.loft(m.grille,[ring(radius),ring(radius*.81)],Z if fn(x,y).z>0 else -Z,wrap=True)


def nose(m):
    for s in SIDES:
        def front(x,y,d=0):
            return V((s*x,y,longitudinal(x,-2.23)+d))
        def panel(mat,xy,d=0,dep=.018,bev=.003):
            m.plate(mat,[front(x,y,d) for x,y in xy],Z*dep,bev)
        def lamp(u,t):
            # Pentagon cut on the fender, the thin inboard tip holds the lower DRL.
            z = mix(-2.199+.048*u, -2.082+.38*u,t)
            x = mix(.392+.058*t,.781+.048*t,u)
            w,h,r,b = profile(z)
            p = bonnet(s,z,min(x/b,1))
            p.x = x*s
            p.z = longitudinal(x,z)
            if x>b:
                p.y += .021*smooth((x-b)/((w-b)*.47))
            return p+Y*(.009+.01*t)
        us,ts = span(m.n(24,9)),span(m.n(8,4))
        m.patch(m.black,ts,us,lambda t,u: lamp(u,t),Y-Z)
        outline = ([lamp(u,0) for u in us]+[lamp(1,t) for t in ts[1:]]+
                   [lamp(u,1) for u in us[-2::-1]]+[lamp(0,t) for t in ts[-2:0:-1]])
        m.loft(m.black,[outline,[p-Y*.018 for p in outline]],-Z,wrap=True)
        m.tube(m.grille,outline,.0045,5,True)
        for a in [.06,.50]:
            def led(points):
                pts = [lamp(a+x,t)+.008*Y for x,t in points]
                m.tube(m.lamp,pts,.009,m.n(9,5))
            led([(0,.29),(.107,.3),(.213,.31),(.396,.86)])
            led([(.213,.31),(.343,.207),(.418,.19)])
            if not m.race:
                pt = lamp(a+.125,.724)+Y*.004
                axis = V((s*.115,.844,-.53)).normalized()
                m.disc(m.alloy,pt,axis,.031,.017,18,.004)
                m.disc(m.grille,pt+axis*.002,axis,.026,.009,18)
                m.disc(m.lamp,pt+axis*.005,axis,.016,.009,18)
        node("Headlamp_"+("L" if s<0 else "R"),m.parent,(s*.665,.584,-2.165))
        edge = [bonnet(s,-2.23,u) for u in span(18)]
        edge.extend(front(x,y) for x,y in [(.72,.507),(.793,.5),(.831,.471),(.837,.449)])
        m.loft(m.paint,[edge,[front(abs(p.x),.375+.03*abs(p.x),-.011) for p in edge]],-Z)
        panel(m.black,[(0,.38),(.817,.411),(.81,.15),(0,.15)],.009,.083)
        grille(m,lambda x,y: front(x,y,.004),.34,.769,.201,.375,.017)
        grille(m,lambda x,y: front(x,y,.004),.021,.275,.206,.346,.016)
        panel(m.paint,[(0,.387),(.19,.392),(.373,.402),(.246,.311),(0,.32)],-.014,.045,.005)
        panel(m.paint,[(.297,.398),(.84,.412),(.836,.348),(.613,.389),(.35,.37)],-.013,.05)
        panel(m.paint,[(.84,.45),(.813,.395),(.75,.368),(.79,.225),(.675,.154),
                       (.82,.152),(.841,.286)],-.013,.057,.006)
        panel(m.carbon,[(.235,.315),(.342,.382),(.48,.17),(.383,.151)],-.028,.057)
        panel(m.paint,[(.276,.321),(.345,.372),(.438,.176),(.353,.178)],-.036,.029)
        panel(m.carbon,[(.367,.158),(.758,.232),(.813,.221),(.68,.141)],-.033,.064)
        panel(m.carbon,[(0,.137),(.42,.142),(.344,.211),(.206,.169),(0,.182)],-.018,.079)
        for y in [.221,.26,.299]:
            m.tube(m.grille,[front(x,y,-.011) for x in span(9,0,.292)],.005,4)
        m.loft(m.carbon,[[front(x,y,d) for x in span(20,0,.853)] for y,d in
                        [(.119,.23),(.109,-.035),(.118,-.052),(.149,-.05),(.158,.14)]],-Z,soft=False)
        m.plate(m.carbon,[(s*.85,.114,-2.16),(s*.926,.125,-1.754),
                          (s*.905,.152,-1.701),(s*.819,.168,-2.13)],-s*X*.022)
    crest(m,V((0,.469,-2.164)),V((0,.41,.911)),.034)


def crest(m,at,up,r):
    normal = X.cross(up) * (-1 if up.z else 1)
    for scale,mat in [(1,m.gold),(.87,m.ink)]:
        m.plate(mat,[at+(X*x+up*y)*r*scale+normal*.002*(2-scale) for x,y in
                    [(-.85,.81),(0,.98),(.85,.81),(.74,-.24),(0,-1),(-.74,-.24)]],
                -normal*.003)
    if not m.race:
        m.print_on(m.gold,"V10",1.04*r,.51*r,lambda x,y:
                   at+X*x+up*(y+r*.16)+normal*.003,normal)


def doors(m):
    for s in SIDES:
        def p(z,y,d=.006):
            return side(s,z,y)+s*X*d
        def seam(coords,d=.005):
            pts = []
            for a,b in zip(coords,coords[1:]):
                pts.extend([p(mix(a[0],b[0],t),mix(a[1],b[1],t),d) for t in span(m.n(14,5))[:-1]])
            return pts+[p(*coords[-1],d)]
        m.tube(m.black,seam([(-.813,.712),(-.79,.572),(-.71,.291),(-.59,.246),
                             (.442,.33),(.523,.532),(.608,.754)],.001),.0035,5)
        m.tube(m.paint,seam([(-.903,.699),(-.29,.716),(.585,.755)],.001),.004,5)
        # Trapezoid intake buried into the door scallop, wrapped by a projecting return.
        def scoop(t,u):
            return p(mix(.356-.21*t,.824-.036*t,u),
                     mix(.221+.05*u,.339+.326*u,t),.011)
        m.patch(m.black,span(8),span(14),scoop,s*X)
        for j in [.22,.48,.74]:
            m.tube(m.grille,[scoop(j,u)+s*X*.002 for u in span(16,.14,.88)],.005,5)
        lip = [scoop(t,1) for t in span(12)]
        m.loft(m.carbon,[lip,[a+s*X*.057 for a in lip]],-Z)
        m.loft(m.paint,[[a+s*X*.055 for a in lip],[p(.91,a.y+.022,.016) for a in lip]],s*X)
        m.loft(m.paint,[[scoop(1,t)+s*X*.062*t**4,
                         scoop(1,t)+V((s*.063*t**4,.024,0)),
                         p(.146+.684*t,.359+.353*t,.005)] for t in span(25)],s*X)
        m.loft(m.carbon, [[p(z,.242),V((s*.946,.217+.044*t,z)),
                           V((s*.947,.127,z)),V((s*.76,.133,z))]
                          for t in span(25) for z in [-.924+1.848*t]],s*X,soft=False)
        for j,mat in enumerate([m.green,m.white,m.red]):
            m.patch(mat,span(25,-.899,.735),[j,j+1],lambda z,i:
                    V((s*.949,.176+.015*i+.016*z,z)),s*X)
        m.plate(m.carbon,[(s*.958,y,z) for z,y in
                          [(.464,.136),(.885,.315),(.921,.256),(.928,.12)]],-s*X*.054,.003)
        m.tube(m.ink,[p(z,.69,.003) for z in span(7,.336,.495)],.013)
        m.tube(m.paint,[p(z,.691,.01) for z in span(7,.34,.487)],.009)
        if not m.race:
            m.print_on(m.ink,"PERFORMANTE",.31,.031,lambda x,y:
                       p(-.575+s*x,.302+y,.004),s*X,1.2)
        # Aerodynamic stalk and swept two-piece mirror with a recessed lens.
        m.tube(m.carbon,[p(-.645,.701), (s*.928,.758,-.606),
                        (s*1.021,.786,-.565)], [.032,.023,.027],8)
        base = V((s*1.012,.809,-.516))
        def rim(a,t):
            return base+V((s*.111*cos(a)*t,(.047*sin(a)+.011*cos(a))*t,-.024*cos(a)*t))
        angles = span(m.n(28,12),0,tau)[:-1]
        m.loft(m.paint,[[rim(a,t)-Z*d for a in angles] for d,t in
                        [(.131,.05),(.118,.58),(.086,.91),(.018,1.06),(.013,1)]],wrap=True)
        m.loft(m.carbon,[[rim(a,t)-Z*d for a in angles] for d,t in
                         [(.024,1.07),(0,1.04),(.002,.89),(.015,.82)]],wrap=True)
        m.add(m.alloy,[rim(a,.9)-Z*.009 for a in angles],[range(len(angles))],Z)
        if s==1:
            ring = [p(1.013+.066*cos(a),.779+.062*sin(a),.002) for a in angles]
            m.tube(m.black,ring,.0025,5,True)


# Cabin plan width and longitudinal roof spline. Narrow black frit bands around each pane.
ROOF = [(-.98,.706,.791),(-.74,.827,.750),(-.38,1.013,.672),
        (-.179,1.106,.628),(-.02,1.141,.608),(.26,1.165,.602),
        (.47,1.16,.606),(.68,1.127,.623),(.9,1.056,.647),
        (1.21,.964,.65),(1.59,.879,.621)]


def canopy(m):
    for s in SIDES:
        def roof(z,u):
            a = smooth((z+.98)/.072)*(1-smooth((z-1.25)/.34))
            q = V((s*u*sample(ROOF,z,2),sample(ROOF,z,1)-u**3*.042,z))
            return bonnet(s,z,u).lerp(q,a)
        def pane(z,t):
            return bonnet(s,z,1).lerp(roof(z,1),t)+s*X*.016*sin(t*pi)
        for lo,hi,mat in [(-.98,-.925,m.ink),(-.925,-.153,m.glass),
                          (-.153,-.115,m.ink),(-.115,.635,m.paint),
                          (.635,.707,m.ink),(.707,1.527,m.glass),(1.527,1.59,m.paint)]:
            zz = span(max(2,round((hi-lo)*m.n(42,16))),lo,hi)
            m.patch(mat,zz,span(m.n(16,7)),roof,Y)
        for lo,hi,mat in [(-.98,-.74,m.paint),(-.74,-.674,m.ink),
                          (-.674,.513,m.glass),(.513,.596,m.ink),
                          (.596,.886,m.paint),(.886,1.59,m.paint)]:
            zz = span(max(3,round((hi-lo)*m.n(39,17))),lo,hi)
            m.patch(mat,zz,span(m.n(9,4)),pane,s*X)
        zz = span(m.n(69,31),-.949,1.518)
        m.tube(m.ink,[pane(z,.031) for z in zz if z<.612],.012)
        m.tube(m.ink,[pane(z,.97) for z in zz if z<.659],.016)
        m.tube(m.paint,[roof(z,1) for z in zz],
               [.006+.025*smooth((z+.928)/.31)*(1-smooth((z-1.19)/.35)) for z in zz],10)


        for j in range(6):
            z = .846+.124*j
            m.patch(m.carbon,span(12),[0,1],lambda u,t:
                    roof(z+.08*t,u*.937)+Y*(.012+.015*t),Y)
            m.tube(m.ink,[roof(z+.08,u*.937)+Y*.026 for u in span(12)],.008,5)
        m.tube(m.ink,[roof(z,.939) for z in span(18,.693,1.547)],.022)
        # Induction duct inset in the flying buttress.
        m.patch(m.black,span(14),[0,.5,1],lambda t,u:
                pane(.636+.44*t,mix(.08+.025*t,.85-.697*t,u))+s*X*.009,s*X)
        m.tube(m.carbon,[pane(.636+.44*t,.85-.697*t)+s*X*.009 for t in span(15)],.01)
        if not m.race:
            for j in range(5):
                x = .33+.063*j
                m.tube(m.ink,[bonnet(s,z,x)+Y*.006 for z in span(8,1.66,1.88)],.011)
            m.tube(m.ink,[roof(-.896+.061*u,.02+.804*u)+Y*.009 for u in span(14)],.008)
    m.box(m.black,(0,.667,1.096),(1.33,.209,.847))


def stern(m):
    for s in SIDES:
        def rear(x,y,d=0):
            return V((s*x,y,longitudinal(x,2.18)+d))
        def panel(mat,xy,d=0,dep=.028,b=.003):
            m.plate(mat,[rear(x,y,d) for x,y in xy],-Z*dep,b)
        # Upper shut and kick-up. The tail rounds away at the outboard corners.
        edge = [bonnet(s,2.18,u) for u in span(18)]
        edge.extend(rear(x,y) for x,y in [(.663,.813),(.772,.821),(.84,.805),(.888,.763)])
        m.loft(m.paint,[edge,[rear(abs(p.x),.73+.022*abs(p.x),.004) for p in edge]],Z)
        m.tube(m.paint,edge,.008)
        m.loft(m.black,[[rear(x,y,-.024) for x in span(25,0,.868)]
                         for y in [.182,.758]],Z)
        panel(m.paint,[(0,.737),(.881,.769),(.872,.707),(.39,.701),(.314,.631),(0,.631)],.008)
        panel(m.ink,[(.299,.643),(.373,.735),(.876,.76),(.868,.665),(.789,.637)],.014)
        panel(m.lens,[(.33,.649),(.387,.726),(.859,.749),(.827,.677),(.784,.649)],.022)
        for j in range(3):
            x = .371+.145*j
            y = .687+.006*j
            for sign in SIDES:
                branch = [rear(x+.062,y,.038),rear(x+.133,y+sign*.031,.038)]
                m.tube(m.tail,branch,.0095,7)
            m.tube(m.tail,[rear(x,y,.038),rear(x+.064,y,.038)],.009,7)
        m.tube(m.tail,[rear(x,.778,.014) for x in span(7,0,.208)],.006)
        m.loft(m.carbon,[[rear(x,y,d) for x in span(25,0,.86)]
                         for y,d in [(.65,-.041),(.634,.023),(.612,.024),(.579,-.017)]],Z,soft=False)
        grille(m,lambda x,y: rear(x,y,-.014),.018,.799,.443,.607,.021)
        panel(m.paint,[(.871,.721),(.885,.762),(.889,.222),(.81,.174),
                       (.733,.381),(.823,.536)],.009,.095)
        panel(m.carbon,[(.808,.596),(.881,.629),(.882,.45),(.75,.326),
                        (.376,.359),(.369,.395),(.708,.418)],.015,.047)
        panel(m.lens,[(.546,.363),(.762,.364),(.796,.399),(.584,.386)],.021)
        # High circular titanium finishers; flame centres at (+/- .276,.524,2.22).
        center = V((.276*s,.524,2.22))
        def ring(r,d):
            return [center+V((r*cos(a),r*sin(a),d)) for a in span(m.n(40,18),0,tau)[:-1]]
        m.disc(m.black,center-Z*.016,Z,.105,.085)
        for mat,r1,d1,r2,d2 in [(m.grille,.094,-.078,.088,0),(m.alloy,.088,0,.078,.002),
                                (m.ink,.078,.002,.076,-.017)]:
            m.loft(mat,[ring(r1,d1),ring(r2,d2)],wrap=True)
        m.loft(m.carbon,[[rear(x,y+.06*max((x-.39)*2,0),d) for x in span(24,0,.854)]
                         for y,d in [(.389,-.08),(.383,.009),(.28,-.053),(.128,-.096),
                                     (.117,-.131),(.15,-.489)]],Z,soft=False)
        for x in [.183,.44,.611,.77]:
            m.plate(m.carbon,[(s*x,y,z) for y,z in
                    [(.109,1.78),(.101,2.158),(.153,2.187),(.317,2.124)]],-s*X*.023)
    if not m.race:
        m.print_on(m.alloy,"Lamborghini",.341,.047,lambda x,y: V((x,.682+y,2.197)),Z,1.12)


    m.box(m.ink,(0,.323,2.187),(.437,.132,.045),.012)
    if not m.race:
        m.print_on(m.white,"HURACAN",.324,.062,lambda x,y: V((x,.323+y,2.211)),Z,1.35)


def wing(m):
    for s in SIDES:
        m.plate(m.carbon,[(s*.459,y,z) for z,y in [
            (1.724,.846),(1.843,1.067),(2.036,1.081),(1.934,.837)]],-s*X*.047,.011)
        m.plate(m.carbon,[(s*.818,y,z) for z,y in [
            (1.855,1.103),(2.134,1.154),(2.121,1.043),(2.036,1.009),
            (1.883,1.028)]],-s*X*.024,.007)
        if not m.race:
            m.print_on(m.white,"ALA",.114,.041,lambda x,y:
                       V((s*.819,1.073+y+x*s*.17,1.991+x*s)),s*X)
    m.loft(m.carbon,[[V((x*.813,1.076+y+.036*x*x,1.927+z+.072*x*x))
                      for z,y in [(-.132,0),(-.115,.011),(-.066,.014),(.069,.031),
                                  (.135,.049),(.135,.031),(.072,.01),(-.059,-.022),(-.116,-.015)]]
                     for x in span(m.n(38,14),-1,1)],wrap=True)


def cabin(m):
    m.box(m.hide,(0,.45,.636),(1.56,.709,.079))
    m.box(m.hide,(0,.565,-.782),(1.583,.245,.365),.024)
    m.box(m.suede,(0,.363,-.145),(.206,.183,1.521),.035)
    for s in SIDES:
        m.box(m.hide,(s*.778,.44,-.125),(.075,.56,1.599))
        x = s*.355
        m.oval(m.suede,(x,.298,.098),(.25,.102,.309))
        m.plate(m.hide,[V((x+u,y,.276+.22*(y-.3))) for u,y in
                       [(-.215,.31),(-.246,.683),(-.149,.911),(-.139,1.035),
                        (.139,1.035),(.149,.911),(.246,.683),(.215,.31)]],Z*.078,.028)
        for i in SIDES:
            line = [(x+i*u,y,z) for u,y,z in
                    [(.228,.328,.152),(.205,.663,.25),(.127,.927,.396),(.114,1.006,.419)]]
            m.tube(m.suede,line,[.044,.047,.034,.025],9)
            m.tube(m.thread,[V(p)-Z*.039 for p in line],.004,5)
            m.box(m.black,(x+i*.077,.81,.389),(.085,.049,.014),.007)
    wheel = Mesh("Rim",node("SteeringWheel",m.parent,(-.355,.63,-.34),Quaternion(X,radians(-15))))
    wheel.tube(m.hide,[(cos(a)*.165,max(-.141,sin(a)*.165),0) for a in span(m.n(48,28),0,tau)[:-1]],.017,9,True)
    wheel.box(m.hide,(0,0,0),(.305,.062,.047),.012)
    wheel.disc(m.hide,Z*.04,Z,.068,.136,12,.009)
    wheel.finish()
