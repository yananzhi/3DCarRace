"""U9X Track Test 01. Longitudinal stations and hand-shaped surface patches."""
from studio import (X, Y, Z, V, ZERO, Mesh, SIDES, node, span, sample, mix, sat, smooth,
                    pi, tau, cos, sin, sqrt, exp, curve, Quaternion, radians)
from wheels import corners

# station, half beam, centre, summit of fender, shoulder break
FORM = [
    (-2.369,.926,.379,.495,.430),(-2.295,.947,.439,.556,.496),
    (-2.139,.965,.500,.670,.606),(-1.975,.978,.554,.759,.682),
    (-1.84,.995,.593,.826,.747),(-1.62,1.008,.650,.895,.820),
    (-1.45,1.009,.686,.907,.84),(-1.2,.992,.762,.884,.805),
    (-.87,.953,.81,.857,.761),(-.42,.928,.84,.871,.752),
    (.04,.919,.87,.908,.811),(.42,.926,.91,.942,.852),
    (.87,.967,.976,.98,.868),(1.17,1.001,1.01,1.002,.892),
    (1.46,1.0145,1.02,1.012,.90),(1.78,1.009,.985,.991,.876),
    (2.07,.986,.966,.957,.841),(2.268,.958,.965,.929,.811),
    (2.356,.938,.946,.915,.805)
]
NOSE, TAIL = FORM[0][0], FORM[-1][0]
EYE = V((-.364, 1.027, .16))


def form(s, k):
    return sample(FORM,s,k)


def deck(u,s):
    # Bowed ends, a crown down the centre and a second rising over each wheel.
    t = abs(u)
    w,c,f,edge = [form(s,i) for i in range(1,5)]
    nose = smooth((-1.89-s)/.479)
    rear = smooth((s-1.87)/.486)
    z = s + nose*(.116*t*t+.23*t**5) - rear*(.102*t*t+.141*t**7)
    h = sample([(0,c),(.33,c+.008),(.53,mix(c,f,.19)),(.68,mix(c,f,.65)),
                (.81,f),(.88,mix(f,edge,.095)),(.953,mix(f,edge,.387)),(1,edge)],t)
    return V((u*w,h,z))


def flank(s,h,d=1, lift=0):
    edge = form(s,4)
    a = sat((edge-h)/(edge-.16))
    middle = smooth((1.15-abs(s))/.38)
    sculpt = .092*middle*smooth((s+.88)/1.48)*sin(pi*a)**2
    x = form(s,1) - (.033+.089*middle)*a*a - sculpt
    return V((d*(x+lift),h,deck(1,s).z))


def arch(s):
    return .368+sqrt(max(0,.404**2-(abs(s)-1.45)**2))


def body(shell):
    m = Mesh('Clamshells and quarters',shell)
    sub = m.n(5, 2)
    stations = []
    for left, right in zip(FORM,FORM[1:]):
        stations.extend(span(sub, left[0], right[0])[:-1])
    stations.append(TAIL)
    for d in SIDES:
        # Leave an actual opening underneath the transparent canopy.
        for a,b,u0 in [(NOSE,-1.2,0),(-1.2,1.78,.66),(1.78,TAIL,0)]:
            seq = [s for s in stations if a<=s<=b]
            us = (span(m.n(15,7),0,.66)[:-1] if not u0 else [])+span(m.n(13,7),.66,.94)[:-1]+[.94,.97,.99,1]
            m.patch(m.red,seq,us,lambda s,u:deck(d*u,s),Y)
        for a,b in [(NOSE,-1.854),(-1.046,1.046),(1.854,TAIL)]:
            seq = [a]+[s for s in stations if a<s<b]+[b]
            m.patch(m.red,seq,[0,.045,.155,.32,.5,.72,.88,1],lambda s,t:
                    flank(s,mix(form(s,4),.161,t),d),d*X)

        for center in (-1.45,1.45):
            ss = [center-.404*cos(t) for t in span(m.n(48,22),0,pi)]
            m.patch(m.red,ss,span(m.n(6,3)),lambda s,t:
                    flank(s,mix(form(s,4),arch(s),t),d),d*X)
            rim = [flank(ss[0],.161,d)] + [flank(s,arch(s),d) for s in ss] + [flank(ss[-1],.161,d)]
            m.tube(m.red,rim,.007,m.n(7,4))
            inside = [p-X*d*.387 for p in rim]
            m.loft(m.black,[rim,inside],-Y)
            m.add(m.black,inside,[range(len(inside))],d*X)
        # Concave door cove, walled air inlet ahead of rear wheel and carbon sill blade.
        rows = []
        for s in span(m.n(24,10),-1.046,1.046):
            t = (s+1.046)/2.092
            rise = .062*(1-t)**3+.12*t**5
            rows.append([flank(s,.164,d,-.03),flank(s,.224+rise,d,.012),
                         V((d*(.927+.068*t),.147+rise,s)),V((d*(.934+.068*t),.122+rise,s)),
                         V((d*.895,.105,s)),V((d*.75,.109,s))])
        m.loft(m.carbon,rows,d*X)
        m.tube(m.rim,[r[2] for r in rows],.005)
        def intake(t,v):
            s = mix(.17+.41*v,.97-.182*v,t)
            h = mix(.235+.055*t,.639+.053*t,v)
            return flank(s,h,d,.01+.051*t**3)
        ts = span(m.n(12,6))
        m.patch(m.black,ts,span(m.n(12,5)),intake,X*d)
        m.loft(m.red,[[intake(1,t),flank(.953,.32+.37*t,d,.028),
                         flank(1.032,.355+.355*t,d,.004)] for t in ts],X*d)
        m.tube(m.carbon,[intake(t,0) for t in ts],.013)
        if not m.race:
            for t in [.63,.72,.81,.9]:
                m.tube(m.carbon,[intake(t,v)+X*d*.003 for v in span(8,.14,.91)],.004)
        outline = curve([(-.69,.774),(-.895,.61),(-.886,.31),(-.816,.215),
                         (-.44,.213),(.117,.26),(.39,.566),(.66,.849)],m.n(10,5))
        m.tube(m.black,[flank(s,h,d,.004) for s,h in outline],.0033)
        m.tube(m.ruby,[deck(d*u,-.69) + Y*.002 for u in span(16,.66,1)],.0023)
        # The crease continues the belt line around the rear haunch.
        line = [flank(s,.691+(s-1.044)*.151,d,.005) for s in span(m.n(26,12),1.044,1.216)]
        m.tube(m.ruby,line,.003)
    m.box(m.black,(0,.135,0),(1.75,.063,2.08))
    m.box(m.black,(0,.145,0),(1.22,.077,4.31))
    m.finish()



def front(u,h):
    top = deck(u,NOSE)
    p = flank(NOSE,h)
    x = u*(p.x if h<top.y else form(NOSE,1))
    v = sat((top.y-h)/(top.y-.16))
    return V((x,h,top.z+(.086*v*v-.027*sin(pi*v))*(1-u**4)))


def fascia(shell):
    m = Mesh('C-shaped optics and splitter',shell)
    for d in SIDES:
        node("Headlamp_"+("L" if d<0 else "R"),shell,(d*.705,.54,-2.286))
        us = span(m.n(40,19))
        def brow(u):
            return .202+.145*(1-smooth((u-.36)/.25))+.05*smooth((u-.71)/.24)
        m.patch(m.red,us,span(6),lambda u,t:
                front(d*u,mix(deck(u,NOSE).y,brow(u),t)), -Z)
        m.patch(m.ink,us,span(4),lambda u,t: front(d*u,mix(brow(u),.146,t)),-Z)
        def mouth(u,t):
            return front(d*u,mix(.147,brow(u)-.013,t))-Z*(.009+.015*(1-t))
        m.patch(m.black,span(m.n(20,10),0,.55),span(4),mouth,-Z)
        m.tube(m.carbon,[mouth(u,.08)-Z*.019 for u in span(25,0,.53)],.012)
        if not m.race:
            for u in span(38,.01,.545):
                m.tube(m.carbon,[mouth(u,t)-Z*.003 for t in (.04,.93)],.0023,4)
            for v in [.24,.42,.60,.78]:
                m.tube(m.rim,[mouth(u,v)-Z*.007 for u in span(28,0,.51)],.0019,4)
        m.loft(m.carbon,[[front(u*d,.214)-Z*.012,front(u*d,.182)-Z*.069,
                        front(u*d,.151)-Z*.094] for u in span(18,.514,.969)],Y-Z)
        splitter = []
        for u in us:
            a = front(d*u,.164)
            p = V((d*u*1.002,.086+.016*u**2+.023*sin(pi*u)**4,
                   -2.481+.080*u*u+.221*u**5))
            splitter.append([a+Z*.16,a-Z*.081+Y*.012,p+Y*.023+Z*.021,p,p+Z*.46])
        m.loft(m.carbon,splitter,Y)
        m.tube(m.rim,[r[2] for r in splitter],.005)
        m.plate(m.carbon,[V((d*x,h,z)) for x,h,z in [(.996,.111,-2.184),(.995,.15,-2.225),
                (.983,.232,-2.127),(.987,.282,-1.99),(.981,.195,-1.886),(.963,.116,-1.875)]],-X*d*.022,.003)
        m.stroke(m.carbon,[(.949*d,.231,-2.098),(.991*d,.32,-1.991),(.996*d,.353,-1.881)],.012)
        # Map each light across the slope of the bonnet, then around the nose.
        def lens(u,v,lift=.008):
            p = deck(d*u,NOSE+v) if v>=0 else front(d*u,deck(u,NOSE).y+v)
            return p+V((d*.44,.71,-.85))*lift
        top = [(.30,.056),(.447,.134),(.723,.276),(.866,.327),(.918,.316),(.934,.248),
               (.951,.125),(.956,-.012),(.935,-.121),(.883,-.181),(.718,-.208),(.536,-.17)]
        inner = [(.30,.056),(.46,.094),(.698,.134),(.795,.156),(.83,.154),(.845,.121),
                 (.861,.071),(.853,.006),(.819,-.075),(.771,-.122),(.666,-.157),(.536,-.17)]
        outer = curve(top,m.n(5,3))
        inside = curve(inner,m.n(5,3))
        m.loft(m.ink,[[lens(*a.lerp(b,t)) for t in span(5)] for a,b in zip(outer,inside)],-Z+Y)
        for line in [outer,inside]:
            m.tube(m.ink,[lens(*a) for a in line],.007)
        m.tube(m.lamp,[lens(*a.lerp(b,.085),.016) for a,b in zip(outer,inside)],.009)
        for j in range(3):
            a = .627+j*.079
            p = lens(a,.157+.024*j,.017)
            axis = (Y*.655-Z).normalized()
            m.disc(m.rim,p+axis*.011,axis,.028,.028,m.n(28,10),.004)
            m.disc(m.satin,p+axis*.012,axis,.021,.009,m.n(24,9),.002)
            m.oval(m.lamp,p+axis*.015,(.018,.013,.014),m.n(12,6))

        if not m.race:
            for j in range(22):
                i = 26+j
                a = outer[i].lerp(inside[i],.22)
                b = inside[i+2]
                m.tube(m.satin,[lens(*a.lerp(b,t),.011) for t in span(4)],.0029,4)
        # Recessed twin air extractors with painted lips.
        vents = curve([(.31,-2.197),(.472,-1.828),(.59,-1.36),(.468,-1.421),(.354,-1.785)],m.n(6,3),True)
        center = V((.448,-1.733))
        def lip(p,dy):
            return deck(p.x*d,p.y)+Y*dy
        m.loft(m.red,[[lip(v.lerp(center,t),h) for t,h in [(0,.001),(.06,.022),(.105,.027)]] for v in vents],Y,close=True)
        m.loft(m.carbon,[[lip(v.lerp(center,t),h) for t,h in [(.105,.027),(.19,.008)]] for v in vents],Y,close=True)
        m.loft(m.black,[[lip(v.lerp(center,t),.006) for t in [.19,.35,.55,.77,.92,1]] for v in vents],Y,close=True)
        m.tube(m.ruby,[deck(d*u,s)+Y*.003 for u,s in curve([(.279,-2.297),(.463,-1.993),(.626,-1.58),(.657,-1.214)],9)],.0028)
    m.finish()



def wind(u,t):
    base = deck(.66*u,-1.2)
    top = V((.566*u,1.277-.054*u*u,-.084+.107*u*u))
    return base.lerp(top,t)+V((u*.069*sin(pi*t),(.083-.018*u*u)*sin(pi*t),
                               -.062*sin(pi*t)*(1-u*u)))


def roof(u,t):
    return wind(u,1)+V((-.014*u*t,.046*sin(pi*t)-.029*t,.784*t-.159*t*u*u))


def backglass(u,t):
    return roof(u,1).lerp(deck(.66*u,1.78),t)+V((u*.027,.018,0))*sin(pi*t)


def greenhouse(shell):
    m = Mesh("Double bubble canopy", shell)
    us = span(m.n(32,16),-1,1)
    ts = span(m.n(16,8))
    m.patch(m.glass,ts,us,lambda t,u:wind(u,t),Y-Z)
    m.patch(m.ink,ts,us,lambda t,u:roof(u,t),Y)
    m.patch(m.ink,ts,us,lambda t,u:backglass(u,t),Y+Z)
    for t in [0,1]:
        m.tube(m.ink,[wind(u,t) for u in us],.019)
        m.tube(m.ink,[backglass(u,t) for u in us],.015)
    m.patch(m.ink,[.858,.917,1],us,lambda t,u:wind(u,t)+Y*.004,Y-Z)
    m.print_on(m.white,'BEYOND ULTIMATE',.94,.067,lambda u,v:
               wind(-u/.594,.928+v*.78)+Y*.009,Y-Z,1.12)
    if not m.race:
        for u in [-.93,.01]:
            blade = [wind(u+.861*t,.064+.032*sin(t*pi))+Y*.009 for t in span(20)]
            m.tube(m.ink,blade,.006,6)
            m.tube(m.carbon,[wind(u+.15,.011),blade[9]+Y*.009,blade[13]+Y*.006],.005,5)
    for d in SIDES:
        # One continuous side glass outline from the A pillar to the rear haunch.
        upper = [wind(d,t) for t in ts[:-1]]+[roof(d,t) for t in ts[:-1]]
        upper += [backglass(d,t) for t in ts]
        lower = [deck(d*.66,p.z) for p in upper]
        def pane(a,b,t):
            return a.lerp(b,t)+V((d*.082,.008,0))*sin(pi*t)
        for mat,a,b in [(m.glass,0,int(len(ts)*1.87)),(m.carbon,int(len(ts)*1.87),len(upper)-1)]:
            m.loft(mat,[[pane(upper[i],lower[i],t) for t in span(m.n(7,3))]
                            for i in range(a,b+1)],d*X)
        m.tube(m.ink,upper,.021)
        m.tube(m.ink,lower,.013)
        m.tube(m.rim,[p+.01*X*d for p in lower],.003)
        m.loft(m.red,[[backglass(d,t)+Y*.006,backglass(d,t)+V((.048*d,-.025,0)),
                     deck(.72*d,backglass(d,t).z)] for t in ts],X*d+Y)
        m.tube(m.carbon,[wind(d,t) for t in ts],.029)
        for j in range(4):
            t0 = .065+.211*j
            m.loft(m.carbon,[[backglass(u*d,t0+v+.066*smooth((.43-u)*4))
                        +Y*(.019+v*.23) for v in (0,.05,.135)] for u in span(m.n(14,7),.12,.977)],Y+Z)
        m.tube(m.stop,[backglass(.075*d,t)+Y*.018 for t in ts],.006)
        # Painted mirror caps and stalk.
        m.stroke(m.carbon,[(d*.739,.871,-.613),(.827*d,.925,-.579),(.977*d,.948,-.543)],.021)
        m.oval(m.red,(.998*d,.971,-.514),(.129,.066,.108))
        m.oval(m.ink,(.998*d,.951,-.504),(.133,.052,.106))
        m.oval(m.steel,(.997*d,.965,-.448),(.108,.048,.061))
        m.stroke(m.lamp,[(d*.996,.961,-.614),(1.074*d,.96,-.592),(1.122*d,.956,-.552)],.004)
    m.finish()



def aft(u,h,lift=0):
    p = flank(TAIL,h)
    top = deck(u,TAIL)
    v = sat((top.y-h)/(top.y-.16))
    z = top.z - (.022*sin(pi*v)+.081*v)*(1-abs(u)**5)
    return V((u*p.x,h,z+lift))


def rear(shell):
    m = Mesh("Tail optics and diffuser",shell)
    for d in SIDES:
        us = span(m.n(42,22))
        def diffuser(u):
            return .523-.206*u*u
        def lens_low(u):
            return .749-.032*u**2-.054*u**6
        def lens_high(u):
            return deck(u,TAIL).y-.055
        def cut(u):
            return .542+.13*smooth((u-.29)/.64)
        for mat,top,bottom,bulge in [
            (m.red,lambda u:deck(u,TAIL).y,lens_high,.006),
            (m.ink,lens_high,lens_low,-.013),
            (m.carbon,lens_low,cut,-.041),
            (m.red,cut,diffuser,.038),
            (m.black,diffuser,lambda u:.161,-.087)
        ]:
            m.patch(mat,us,span(m.n(7,4)),lambda u,t:
                    aft(u*d,mix(top(u),bottom(u),t),bulge*sin(pi*t)*(1-u**6)),Z)
        m.tube(m.red,[aft(d*u,lens_high(u),.001) for u in us],.01)
        # Upswept light guides, individual red prisms and spine.
        def tube_line(u):
            return aft(d*u,lens_low(u)+.037,.016)
        path = [aft(d*.055,.892,.016),aft(d*.059,.821,.016),
                aft(d*.067,.799,.016),aft(d*.084,.789,.016)]+[tube_line(u) for u in us if .1<u<.984]
        m.tube(m.ruby,path,.022)
        m.tube(m.stop,[p+Z*.016 for p in path],.009)
        if not m.race:
            for t in span(57,.12,.971):
                m.tube(m.ruby,[aft(d*t,lens_low(t)+.065,.003),aft(d*(t-.022),lens_high(t)-.02,.003)],.0045,4)
        m.tube(m.ink,[aft(d*u,cut(u),.002) for u in us],.009)
        m.tube(m.rim,[aft(d*u,diffuser(u),.005) for u in us],.013)
        m.tube(m.ruby,[aft(d*u,diffuser(u)+.024,.029) for u in span(14,.712,.932)],.008)
        m.box(m.satin,(d*.143,.721,2.348),(.051,.009,.029))
        def vane(u,t):
            return V((d*u*.967,.1+.052*u**3+.032*t,2.416-.258*u**4-.475*t))
        m.patch(m.carbon,us,[0,.27,1],vane,Y)
        m.tube(m.carbon,[vane(u,0) for u in us],.019)
        m.loft(m.carbon,[[vane(u,0),vane(u,1),aft(d*u,.171)] for u in us],-Y)
        m.loft(m.carbon,[[flank(s,.167,d,.004),flank(s,.139,d,.026),
                       V((.969*d,.116,flank(s,.15).z)),V((.887*d,.126,flank(s,.15).z))]
                      for s in span(12,1.856,TAIL)],X*d)
        m.plate(m.carbon,[vane(1,0),aft(d,.303),flank(1.925,.161,d),vane(1,.74)],-.03*X*d,.004)
        m.loft(m.carbon,[[aft(d*u,.214,-.065),vane(u,0)+Y*.137-Z*.017,
                         vane(u,0)+Y*.122-Z*.022] for u in us],Y)
        for t in [.076,.404,.78,.979]:
            p = vane(t,0)
            q = aft(d*t,diffuser(t))
            m.plate(m.carbon,[p,p+V((0,.124,.015)),q-Z*.016,q-Z*.153,p-Z*.31], -X*d*.022,.003)
            m.tube(m.rim,[p,p+V((0,.124,.015)),q-Z*.016],.0036)
    m.box(m.black,(0,.634,2.335),(.504,.143,.055),.008)
    m.print_on(m.white,"YANGWANG",.355,.036,lambda u,v:V((u,.635+v,2.365)),Z,1.15)
    m.print_on(m.satin,"U9X",.108,.034,lambda u,v:aft(.647+u,.67+v,.013),Z)
    m.finish()


    wing = Mesh('Swan neck aerofoil', shell)
    def foil(x,v):
        t = x**2
        return V((x,1.228+.038*t+.049*v-.037*sin(pi*v),2.027+.335*v+.044*t))
    spanwise = span(m.n(26,12),-.975,.975)
    chord = span(m.n(12,6))
    wing.loft(m.carbon,[[foil(x,v) for v in chord]+
                        [foil(x,v)-Y*(.012+.022*sin(pi*v)) for v in chord[::-1]]
                        for x in spanwise],wrap=True)
    wing.tube(m.rim,[foil(x,1) for x in spanwise],.006)
    wing.print_on(m.white,"YANGWANG",1.02,.126,lambda u,v:foil(u,.52-v/.335)+Y*.006,Y,1.34)
    for d in SIDES:
        wing.plate(m.carbon,[(d*.986,h,s) for h,s in [(1.22,2.01),(1.306,2.038),(1.351,2.194),
                         (1.335,2.468),(1.246,2.428),(1.152,2.057)]],-X*d*.019,.006)
        wing.print_on(m.white,"U9X",.178,.054,lambda u,v:V((d*.988,1.268+v,2.241-d*u)),X*d)
        x = .362*d
        wing.plate(m.ink,[(x,h,s) for h,s in [(.943,1.818),(1.148,1.932),
                    (1.257,2.021),(1.268,2.062),(1.235,2.212),(1.195,2.253),
                    (1.213,2.05),(.945,1.969)]],-X*.034*d,.004)
        wing.box(m.carbon,(x*.96,.973,1.884),(.09,.036,.251),.009)
        for z,h in [(1.934,1.016),(2.058,1.241),(2.137,1.228)]:
            wing.disc(m.steel,V((x,h,z))+X*d*.002,X*d,.009,.007,8)
    wing.finish()



def seal(m, base, right, up, normal, scale):
    def p(u,v):
        return base+(right*u+up*v)*scale
    m.plate(m.satin,[p(u,v) for u,v in [(-.35,-.5),(.35,-.5),(.35,.5),(-.35,.5)]],-.002*normal,.001)
    m.stroke(m.ink,[p(u,v)+normal*.0009 for u,v in [(-.14,.5),(.025,.31),(-.075,.02),
             (-.057,-.21),(.135,-.5)]],scale*.046)
    for d in SIDES:
        m.stroke(m.ink,[p(d*u,d*v)+normal*.001 for u,v in [(0,.31),(-.135,.13),(-.302,.22)]],scale*.041)


def track_test(shell):
    m = Mesh('01 | Track Test',shell)
    def stripe(u,s):
        return deck(u*(.211+.063*(s+2.4)),s)+.0045*Y
    m.patch(m.carbon,span(m.n(40,18),-2.338,-1.2),span(12,-1,1),lambda s,u:stripe(u,s),Y)
    m.print_on(m.white,"01",.269,.394,lambda u,v:stripe(-4.34*u,-1.821+v)+Y*.005,Y)
    seal(m,stripe(0,-2.268)+Y*.004,-X,V((0,.39,1)),Y-Z,.092)
    seal(m,V((0,.832,2.377)),X,Y,Z,.092)
    for d in SIDES:
        m.tube(m.ruby,[stripe(d,s) for s in span(24,-2.33,-1.2)],.003)
        m.tube(m.ruby,[stripe(d*1.065,s) for s in span(24,-2.319,-1.201)],.002)
        # Swept door graphics hug the U-shaped intake.
        keys = [(-1.02,.284,.415),(-.75,.311,.439),(-.37,.346,.491),
                (-.13,.382,.535),(.04,.454,.652),(.23,.655,.842),(.436,.875,.89)]
        def streak(s,t,lift):
            return flank(s,mix(sample(keys,s),sample(keys,s,2),t),d,lift)
        sections = span(m.n(49,21),-1.017,.436)
        m.patch(m.white,sections,span(5),lambda s,t:streak(s,t,.004),X*d)
        path = [(-1.034,.215),(-.653,.231),(-.239,.271),(-.058,.299),(.079,.38),(.346,.651),(.602,.887)]
        points = curve(path,m.n(8,4))
        m.loft(m.ink,[[flank(s,h+dh,d,.005) for dh in [0,.023,.059]] for s,h in points],X*d)
        m.tube(m.ruby,[flank(s,h+.078,d,.005) for s,h in points[:-1]],.005)
        def banner(u,v):
            return flank(-.37-u*d+.06*v,.574+v+.046*u*(-d),d,.011)
        m.patch(m.ink,span(12,-.199,.199),span(m.n(18,8),-.197,.197),banner,X*d)
        for text,w,h,y in [('01',.211,.191,-.059),('TRACK',.221,.056,.124),('TEST',.182,.05,.065)]:
            m.print_on(m.white,text,w,h,lambda u,v:banner(u,y+v)+X*d*.006,d*X)
        for a,b in [(-1.038,-.57),(-.169,1.045)]:
            line = [flank(s,.629+s*.061,d,.013) for s in span(m.n(40,18),a,b)]
            m.tube(m.ink,line,.007)
            m.tube(m.steel,[p+Y*.008 for p in line],.002)
        m.oval(m.ink,flank(.434,.72,d,.007),(.011,.017,.089))
        m.oval(m.rim,flank(.433,.721,d,.011),(.011,.011,.076))
    m.finish()



def interior(shell):
    m = Mesh("Cabin and competition seats",shell)
    m.box(m.leather,(0,.46,0),(1.418,.18,2.67))
    m.box(m.black,(0,.764,.81),(1.372,.28,.94))
    m.box(m.leather,(0,.717,-.781),(1.421,.19,.61),.035)
    m.box(m.carbon,(0,.562,-.244),(.247,.307,1.052),.018)
    m.box(m.screen,(-.362,.808,-.524),(.287,.107,.026),.008)
    for d in SIDES:
        m.box(m.leather,(d*.694,.601,-.042),(.119,.489,1.896))
        m.oval(m.leather,(d*.366,.745,.421),(.254,.313,.119))
        m.oval(m.black,(d*.367,.982,.358),(.136,.175,.071))
        for e in SIDES:
            pts = [(d*.364+e*x,h,s) for x,h,s in [(.204,.521,.254),(.212,.79,.278),
                   (.202,.897,.298),(.129,.948,.327),(.105,1.104,.357),(.015,1.131,.347)]]
            m.stroke(m.suede,pts,.038)
            m.stroke(m.stitch,[V(p)-Z*.039 for p in pts],.005)
    m.finish()
    wheel = node("SteeringWheel",shell,EYE+V((0,-.33,-.48)),Quaternion(X,radians(-15)))
    w = Mesh("Cabin wheel rim",wheel)
    w.tube(w.leather,[(cos(a)*.165,sin(a)*.165,0) for a in span(w.n(36,20),0,tau)[:-1]],.018,loop=True)
    w.box(w.carbon,(0,0,-.01),(.312,.037,.027))
    w.disc(w.leather,Z*.005,Z,.059,.043)
    w.finish()

