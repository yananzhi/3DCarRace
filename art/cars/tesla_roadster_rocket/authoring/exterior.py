"""AERO concept. All body profiles are given in car coordinates, nose towards -Z."""
from studio import (X, Y, Z, V, ZERO, Mesh, SIDES, node, span, sample, mix, sat, smooth,
                    pi, tau, cos, sin, sqrt, exp, curve, Quaternion, radians)

# Longitudinal station, beam, bonnet crown, fender, shoulder break.
FORM = [
    (-2.335,.866,.504,.523,.453),(-2.267,.914,.531,.567,.489),
    (-2.13,.951,.553,.66,.598),(-1.91,.986,.569,.759,.684),
    (-1.78,.998,.596,.817,.738),(-1.599,1,.626,.87,.807),
    (-1.42,.999,.667,.889,.838),(-1.20,.985,.706,.853,.786),
    (-.964,.941,.743,.804,.737),(-.5,.919,.768,.781,.713),
    (-.06,.909,.775,.789,.719),(.42,.938,.816,.85,.784),
    (.89,.977,.882,.898,.821),(1.18,.998,.927,.921,.852),
    (1.42,1.008,.941,.923,.869),(1.76,1.002,.93,.911,.843),
    (1.93,.991,.915,.898,.823),(2.192,.968,.902,.894,.825),
    (2.330,.935,.901,.895,.822)
]
NOSE, TAIL = FORM[0][0], FORM[-1][0]
EYE = V((-.346, 1.015, .11))


def form(s,k):
    return sample(FORM,s,k)


def deck(u,s):
    t = abs(u)
    w,c,f,edge = [form(s,i) for i in range(1,5)]
    nose = smooth((-1.86-s)/.475)
    rear = smooth((s-1.85)/.48)
    z = s + nose*(.086*t*t+.107*t**8) - rear*(.050*t*t+.085*t**8)
    h = sample([(0,c),(.42,c+.005),(.574,mix(c,f,.11)),(.708,mix(c,f,.81)),
                (.809,f),(.889,mix(f,edge,.1)),(.966,mix(f,edge,.32)),(1,edge)],t)
    return V((u*w,h,z))


def flank(s,h,d=1,lift=0):
    edge = form(s,4)
    a = sat((edge-h)/(edge-.16))
    mid = smooth((1.17-abs(s))/.39)
    sculpt = mid*(.077+.04*sin(2*s))*sin(pi*a)**2
    x = form(s,1) - (.021+.076*mid)*a*a - sculpt + .013*sin(a*pi)
    return V((d*(x+lift),h,deck(1,s).z))


def arch(s):
    return .36+sqrt(max(0,.397**2-(abs(s)-1.42)**2))


def body(shell):
    m = Mesh('Palladium body and quarter panels',shell)
    sub = m.n(5, 2)
    stations = []
    for left, right in zip(FORM,FORM[1:]):
        stations.extend(span(sub, left[0], right[0])[:-1])
    stations.append(TAIL)
    for d in SIDES:
        # Leave an actual opening underneath the transparent canopy.
        for a,b,u0 in [(NOSE,-1.20,0),(-1.20,1.76,.66),(1.76,TAIL,0)]:
            seq = [s for s in stations if a<=s<=b]
            us = (span(m.n(15,7),0,.66)[:-1] if not u0 else [])+span(m.n(13,7),.66,.94)[:-1]+[.94,.97,.99,1]
            m.patch(m.paint,seq,us,lambda s,u:deck(d*u,s),Y)
        for a,b in [(NOSE,-1.817),(-1.023,1.023),(1.817,TAIL)]:
            seq = [a]+[s for s in stations if a<s<b]+[b]
            m.patch(m.paint,seq,[0,.045,.155,.32,.5,.72,.88,1],lambda s,t:
                    flank(s,mix(form(s,4),.161,t),d),d*X)

        for center in (-1.42,1.42):
            ss = [center-.397*cos(t) for t in span(m.n(48,22),0,pi)]
            m.patch(m.paint,ss,span(m.n(6,3)),lambda s,t:
                    flank(s,mix(form(s,4),arch(s),t),d),d*X)
            rim = [flank(ss[0],.161,d)] + [flank(s,arch(s),d) for s in ss] + [flank(ss[-1],.161,d)]
            m.tube(m.paint,rim,.007,m.n(7,4))
            inside = [p-X*d*.387 for p in rim]
            m.loft(m.black,[rim,inside],-Y)
            m.add(m.black,inside,[range(len(inside))],d*X)
        # Concave door cove, walled air inlet ahead of rear wheel and carbon sill blade.
        rows = []
        for s in span(m.n(24,10),-1.023,1.023):
            t = (s+1.023)/2.046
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
        m.loft(m.paint,[[intake(1,t),flank(.953,.32+.37*t,d,.028),
                         flank(1.023,.355+.355*t,d,.004)] for t in ts],X*d)
        m.tube(m.carbon,[intake(t,0) for t in ts],.013)
        if not m.race:
            for t in [.63,.72,.81,.9]:
                m.tube(m.carbon,[intake(t,v)+X*d*.003 for v in span(8,.14,.91)],.004)
        outline = curve([(-.69,.722),(-.895,.61),(-.886,.31),(-.816,.215),
                         (-.44,.213),(.117,.26),(.39,.566),(.66,.803)],m.n(10,5))
        m.tube(m.black,[flank(s,h,d,.004) for s,h in outline],.0024)
        m.tube(m.ink,[deck(d*u,-.69) + Y*.002 for u in span(16,.66,1)],.0023)
        # A recessed handle and a thin aluminium sill over the carbon floor.
        handle = [flank(s,.676+.036*s,d,.0045) for s in span(m.n(12,5),.211,.365)]
        m.tube(m.ink,handle,.007)
        m.tube(m.steel,[p+X*d*.005 for p in handle],.0036)
        m.tube(m.steel,[row[2]+Y*.004 for row in rows],.002)
        m.patch(m.carbon,span(m.n(15,7),1.817,TAIL),span(3),lambda s,t:
                flank(s,.157+t*(.088+.061*smooth((s-1.852)/.425)),d,.004),d*X)
        for j in range(3):
            line = [flank(s,.318+.054*j,d,.006) for s in span(9,1.878+j*.075,2.321)]
            m.tube(m.ink,line,.009,m.n(6,3))
        m.tube(m.carbon,[flank(s,.239+.068*smooth((s-1.853)/.42),d,.007) for s in span(10,1.818,2.33)],.011)
        if not m.race:
            m.print_on(m.rim,'A E R O',.175,.024,lambda u,v:flank(-.612-d*u,.32+v,d,.005),d*X)
    m.box(m.carbon,(0,.135,0),(1.75,.063,2.046))
    m.box(m.black,(0,.145,0),(1.22,.077,4.31))
    m.finish()



def front(u,h):
    top = deck(u,NOSE)
    p = flank(NOSE,h)
    x = u*(p.x if h<top.y else form(NOSE,1))
    v = sat((top.y-h)/(top.y-.16))
    return V((x,h,top.z+(.086*v*v-.027*sin(pi*v))*(1-u**4)))


def emblem(m,p,u,v,f,k):
    """Chrome, two-piece nose emblem, machined on a dark backing."""
    for d in SIDES:
        for loop in [
            [(0,.428),(.26,.387),(.501,.288),(.516,.373),(.29,.467),(0,.502)],
            [(0,-.53),(.067,.231),(.272,.224),(.341,.146),(.463,.234),(.253,.332),(.085,.364),(0,.228)]
        ]:
            m.plate(m.ink,[p+u*(d*k*x)+v*(k*y) for x,y in loop],-f*.002,.0005)


def nose(shell):
    m = Mesh("Full width visor and aerodynamic chin",shell)
    us = span(m.n(48,18))
    for d in SIDES:
        def mouth(u):
            return .24+.048*smooth((u-.38)/.29)-.097*smooth((u-.74)/.25)
        def head(u):
            return deck(u,NOSE).y-.030-.041*smooth((u-.36)*2)
        def lip(u):
            return front(d*u,mouth(u))
        for lower,upper,mat in [(lambda u:.149,mouth,m.black),(mouth,head,m.paint),
                                (head,lambda u:deck(u,NOSE).y,m.ink)]:
            m.patch(mat,us,span(4),lambda u,t:front(u*d,mix(lower(u),upper(u),t)),-Z)
        def lamp(u):
            return front(u*d,deck(d*u,NOSE).y-.014-.003*u)-.007*Z
        m.tube(m.lamp,[lamp(u) for u in us],.0055,m.n(8,4))
        m.tube(m.ink,[front(u*d,head(u))-Z*.005 for u in us],.004)
        m.tube(m.lamp,[lamp(u)-Y*.017 for u in span(m.n(16,8),.57,.94)],.0055)
        for i in range(4):
            u=.69+.048*i
            center=lamp(u)-Y*.036+Z*.003
            m.disc(m.rim,center,-Z,.014,.017,12)
            m.disc(m.lamp,center-.002*Z,-Z,.009,.008,10)
        node("Headlamp_"+("L" if d<0 else "R"),shell,lamp(.79)-Y*.037-Z*.04)
        splitter = []
        for u in us:
            a = front(d*u,.163)
            p = V((d*u*.965,.096+.057*u**7,-2.393+.064*u*u+.183*u**7))
            splitter.append([a+Z*.105,a-Z*.032+Y*.006,p+Y*.023+Z*.021,p,p+Z*.39])
        m.loft(m.carbon,splitter,Y)
        m.tube(m.steel,[r[2] for r in splitter],.0029)
        m.tube(m.rim,[lip(u)-Z*.005 for u in us],.005)
        if not m.race:
            for u in span(54,.015,.94):
                m.tube(m.rim,[lip(u)-Z*.004,front(d*u,.151)-Z*.004],.0025,4)
        for t in [.3,.73]:
            m.tube(m.carbon,[front(d*u,mix(mouth(u),.155,t))-Z*.013 for u in us],.005)
        # Black outboard duct with a painted blade and side return.
        def scoop(u,t):
            return front(d*(.616+.335*u-.067*(1-t)),.241+.140*t+.03*u)-Z*.015
        m.patch(m.ink,span(14),[0,.35,.70,1],scoop,-Z)
        m.tube(m.paint,[scoop(u,.91)-Z*.012 for u in us],.011)
        m.tube(m.satin,[scoop(u,.82)-Z*.011 for u in us],.002)
        for t in [.16,.37,.58]:
            m.tube(m.rim,[scoop(u,t)-Z*.005 for u in us],.005)
        m.plate(m.carbon,[V((d*x,h,z)) for x,h,z in
                [(.948,.134,-2.12),(.986,.192,-2.121),(.99,.31,-1.867),(.965,.162,-1.87)]],-X*d*.028,.003)
        # Two long hood shut lines and a heat exchanger just before the windshield.
        m.tube(m.ink,[deck(d*(.277+.356*t),mix(-2.302,-1.2,t))+Y*.0018 for t in span(34)],.002)
        m.patch(m.ink,span(20),span(5),lambda u,t:deck(.56*d*u,-1.251-.106*t+.021*u*u)+Y*.002,Y)
        for t in [.2,.45,.7]:
            m.tube(m.carbon,[deck(.56*d*u,-1.251-.106*t+.021*u*u)+Y*.007 for u in span(12)],.005)
    emblem(m,deck(0,-2.191)+.013*Y,X,(.16*Y+Z).normalized(),Y-.16*Z,.115)
    m.finish()


def wind(u,t):
    base = deck(.66*u,-1.2)
    top = V((.566*u,1.215-.071*u*u,-.153+.075*u*u))
    return base.lerp(top,t)+V((u*.069*sin(pi*t),(.083-.018*u*u)*sin(pi*t),
                               -.062*sin(pi*t)*(1-u*u)))


def roof(u,t):
    return wind(u,1)+V((-.044*u*t,.046*sin(pi*t)-.022*t,.689*t-.131*t*u*u))


def backglass(u,t):
    return roof(u,1).lerp(deck(.66*u,1.76),t)+V((u*.027,.018,0))*sin(pi*t)


def canopy(shell):
    m = Mesh("Black glass roof and tapered sail panels", shell)
    us = span(m.n(32,16),-1,1)
    ts = span(m.n(16,8))
    m.patch(m.glass,ts,us,lambda t,u:wind(u,t),Y-Z)
    m.patch(m.ink,ts,us,lambda t,u:roof(u,t),Y)
    m.patch(m.ink,ts,us,lambda t,u:backglass(u,t),Y+Z)
    for t in [0,1]:
        m.tube(m.ink,[wind(u,t) for u in us],.019)
        m.tube(m.ink,[backglass(u,t) for u in us],.015)
    m.patch(m.ink,[.858,.917,1],us,lambda t,u:wind(u,t)+Y*.004,Y-Z)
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
        m.loft(m.paint,[[backglass(d,t)+Y*.006,backglass(d,t)+V((.048*d,-.025,0)),
                     deck(.72*d,backglass(d,t).z)] for t in ts],X*d+Y)
        m.tube(m.carbon,[wind(d,t) for t in ts],.029)
        for t in [.62,.69,.76,.83,.9]:
            m.tube(m.carbon,[backglass(u*d,t)+Y*.003 for u in span(m.n(18,8),0,.645)],.008)
        # Swept mirror blades on exposed carbon stalks.
        m.stroke(m.carbon,[(d*.695,.782,-.665),(.81*d,.82,-.613),(.961*d,.879,-.557)],.014)
        m.oval(m.paint,(.968*d,.889,-.523),(.112,.046,.094))
        m.oval(m.ink,(.968*d,.872,-.514),(.114,.033,.09))
        m.oval(m.steel,(.968*d,.882,-.472),(.095,.031,.053))
        m.stroke(m.lamp,[(d*.962,.881,-.62),(1.022*d,.88,-.601),(1.06*d,.88,-.572)],.003)
    m.finish()



def aft(u,h,lift=0):
    p = flank(TAIL,h)
    top = deck(u,TAIL)
    v = sat((top.y-h)/(top.y-.16))
    z = top.z - (.022*sin(pi*v)+.081*v)*(1-abs(u)**5)
    return V((u*p.x,h,z+lift))


def tail(shell):
    m = Mesh("Ribbon stop lamp and venturi diffuser",shell)
    for d in SIDES:
        u0=span(m.n(46,21))
        def part(u,t):
            return aft(u*d,mix(.155,deck(d*u,TAIL).y,t))
        def tail_light(u,y=0):
            return aft(u*d,.775+.029*u**4+y,.016)
        for lo,hi,mat in [(0,.12,m.carbon),(.12,.56,m.black),(.56,.68,m.paint),
                          (.68,.9,m.ink),(.9,1,m.paint)]:
            m.patch(mat,u0,span(3,lo,hi),part,Z)
        m.tube(m.ruby,[tail_light(u) for u in u0],.026)
        m.tube(m.stop,[tail_light(u)+Z*.014 for u in u0],.013,m.n(12,6))
        m.tube(m.stop,[tail_light(u,-.017)+Z*.011 for u in span(20,.53,.98)],.004)
        m.tube(m.stop,[flank(s,.8-.11*(2.33-s),d,.006) for s in span(m.n(24,12),1.976,2.33)],.008)
        m.tube(m.carbon,[aft(d*u,.588+.031*u**4,.009) for u in u0],.018)
        m.tube(m.ink,[aft(d*u,.27,.021) for u in u0],.009)
        # Vented bumper shoulders and the vanes beneath the pressure vessels.
        m.patch(m.carbon,span(12,.883,1),span(5,.02,.64),part,Z)
        for x in [.1,.296,.518,.751,.847]:
            pts = [V((d*x,y,z-.12*x*x)) for y,z in
                   [(.064,1.902),(.092,2.189),(.159,2.348),(.273,2.371),(.25,2.24),(.113,1.808)]]
            m.plate(m.carbon,pts,-X*d*.021,.002)
            m.tube(m.steel,pts[:4],.003,4)
        m.loft(m.carbon,[[V((u*d*.91,y,z-.106*u**3)) for y,z in
                       [(.122,1.635),(.143,2.182),(.196,2.385),(.231,2.31),(.26,2.133)]] for u in u0],Y+Z)
        m.tube(m.stop,[aft(d*u,.328,.022) for u in span(8,.82,.96)],.008)
    m.plate(m.carbon,[V((x,y,2.318)) for x,y in
                [(-.27,.302),(.27,.302),(.26,.544),(-.26,.544)]],-Z*.077,.013)
    m.box(m.black,(0,.424,2.31),(.47,.136,.03),.009)
    m.print_on(m.satin,'A E R O',.319,.071,lambda u,v:V((u,v+.423,2.328)),Z)
    m.print_on(m.ink,'T E S L A',.464,.042,lambda u,v:aft(u/.933,.634+v,.014),Z,1.24)
    m.finish()
    brake=node('AirBrake',shell,(0,.9,2.04))
    m=Mesh("Active rear spoiler",brake)
    us=span(m.n(40,16),-1,1)
    def wing(u,z,h):
        return V((u*.884,.018+.021*u*u+h,z-.098*u**4))
    m.loft(m.carbon,[[wing(u,z,h) for z,h in [(0,0),(.015,.011),(.197,.026),(.262,.059),
           (.26,.029),(.202,.006),(.019,-.014),(0,0)]] for u in us],Y)
    m.tube(m.paint,[wing(u,.253,.059) for u in us],.007)
    m.tube(m.stop,[wing(u,.264,.047) for u in span(15,-.24,.24)],.004)
    m.finish()


def cabin(shell):
    m = Mesh("Single seat and passenger-side pressure accumulator",shell)
    m.box(m.leather,(0,.235,0),(1.418,.135,2.41))
    m.box(m.black,(0,.65,.823),(1.372,.405,.67))
    m.box(m.leather,(0,.659,-.781),(1.421,.19,.62),.027)
    m.box(m.carbon,(0,.41,-.104),(.164,.239,1.02),.018)
    m.box(m.screen,(-.346,.824,-.516),(.28,.089,.028),.007)
    m.box(m.screen,(0,.756,-.477),(.314,.155,.029),.009)
    for d in SIDES:
        m.box(m.leather,(d*.679,.531,-.072),(.104,.465,1.783))
        m.tube(m.steel,[(d*.624,.713,-.715),(d*.624,.754,.432)],.009)
    m.oval(m.leather,(-.346,.668,.381),(.233,.331,.085))
    m.oval(m.black,(-.346,.97,.356),(.129,.154,.061))
    for e in SIDES:
        pts = [(-.346+e*x,h,s) for x,h,s in [(.204,.521,.254),(.212,.79,.278),
               (.202,.897,.298),(.129,.948,.327),(.105,1.104,.357),(.015,1.131,.347)]]
        m.stroke(m.suede,pts,.038)
        m.stroke(m.stitch,[V(p)-Z*.039 for p in pts],.005)
    m.disc(m.carbon,(.348,.618,.348),Z,.195,.849,m.n(36,16),.04)
    for z in [-.297,.133]:
        m.disc(m.steel,(.348,.618,z),Z,.202,.03,m.n(36,16))
    m.finish()
    wheel = node("SteeringWheel",shell,EYE+V((0,-.33,-.48)),Quaternion(X,radians(-15)))
    w = Mesh("Cabin yoke",wheel)
    for d in SIDES:
        w.stroke(w.leather,[(d*x,y,0) for x,y in [(.09,.08),(.157,.089),(.165,0),(.14,-.094),(0,-.101)]],.019)
    w.box(w.carbon,(0,0,-.01),(.312,.037,.027))
    w.disc(w.leather,Z*.005,Z,.059,.043)
    w.finish()
