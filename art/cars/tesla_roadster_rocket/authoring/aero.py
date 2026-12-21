"""Folded aero hardware. All control pivots are static at export, driven by RoadCarVisual."""
from studio import (X,Y,Z,V,ZERO,Mesh,SIDES,node,span,mix,sat,smooth,
                    pi,tau,cos,sin,sqrt,curve,Quaternion,radians)


def pressure_bell(m, end, axis, radius, name, parent):
    """Mount an empty at each nozzle mouth, facing down the exhaust (-Z)."""
    p,axis = V(end), V(axis).normalized()
    node(name,parent,p,(-Z).rotation_difference(axis))
    u = axis.cross(Y if abs(axis.y)<.9 else Z).normalized()
    v = axis.cross(u)
    rings = [u*cos(a)+v*sin(a) for a in span(m.n(40,16),0,tau)[:-1]]
    def rim(z,r):
        return [p+radius*(axis*z+r*q) for q in rings]
    def band(mat, profile):
        m.loft(mat,[rim(z,r) for z,r in profile],wrap=True)
    band(m.carbon,[(-.78,1.13),(-.27,1.07),(-.11,1.04),(-.09,.94)])
    band(m.steel,[(-.25,.93),(-.08,.995),(-.035,.985),(0,.91)])
    band(m.rim,[(0,.91),(0,.73),(-.11,.66),(-.32,.64)])
    m.disc(m.black,p-axis*radius*.235,axis,.70*radius,radius*.19,m.n(36,16))
    m.tube(m.satin,rim(0,.9),radius*.023,m.n(6,4),True)
    m.tube(m.blue,rim(-.13,.68),radius*.029,m.n(6,4),True)
    if not m.race:
        for a in span(16,0,tau)[:-1]:
            q = u*cos(a)+v*sin(a)
            m.tube(m.carbon,[p+radius*(q*k+axis*z) for k,z in
                           [(.921,.005),(.743,.004),(.692,-.095)]],radius*.019,4)
        m.disc(m.rim,p-axis*.192*radius,axis,.32*radius,.06*radius,20)
        m.disc(m.black,p-axis*.16*radius,axis,.245*radius,.07*radius,20)


def impeller(parent,s,code):
    hub = node('Fan_'+code,parent,(s*.361,.086,-.045))
    m = Mesh('Suction rotor '+code,hub)
    m.disc(m.ink,(0,.014,0),-Y,.283,.037)
    m.disc(m.rim,(0,-.008,0),-Y,.093,.034)
    m.disc(m.satin,(0,-.011,0),-Y,.057,.024)
    def at(t,r,h):
        return V((r*cos(t),h,r*sin(t)))
    for a in span(12,0,tau)[:-1]:
        m.plate(m.steel,[at(a+t,r,h) for t,r,h in
                          [(0,.071,0),(.4,.256,0),(.76,.263,-.004),(.29,.074,-.009)]],Y*.006)
    m.tube(m.carbon,[at(t,.275,.004) for t in span(m.n(54,24),0,tau)[:-1]],.017,6,True)
    m.finish()


def tail_fin(parent,s,code):
    # The inner edges of the deck covers rise and cant outwards above the wing roots.
    pivot = node("Fin_"+code,parent,(s*.929,.931,1.15))
    m = Mesh('Clamshell stabiliser '+code,pivot)
    def p(x,z,y=.0):
        return V((-s*x,y,z))
    ring=[p(x,z) for x,z in [(0,0),(.07,.031),(.515,.563),(.542,.789),
                             (.5,.838),(.061,.779),(.005,.726)]]
    # The upper surface faces inward when vertical; mark both faces of the tail.
    m.plate(m.carbon,ring,-Y*.024,.007)
    m.plate(m.paint,[p(x,z,.004) for x,z in [(.019,.044),(.065,.06),(.483,.561),
             (.517,.792),(.485,.81),(.076,.753),(.027,.711)]],-Y*.032,.004)
    for d in SIDES:
        y = .008 if d>0 else -.031
        m.plate(m.ink,[p(x,z,y) for x,z in [(.308,.436),(.46,.593),(.49,.789),(.406,.778)]],-Y*d*.004)
        m.tube(m.blue,[p(x,z,y+d*.0015) for x,z in [(.29,.437),(.384,.776)]],.004,5)
        for i in range(3):
            a=.127+i*.047
            m.tube(m.rim,[p(a,.462+i*.044,y),p(a+.057,.629+i*.044,y)],.007,4)
    m.tube(m.rim,[p(.007,.039),p(.007,.722)],.021)
    m.tube(m.stop,[p(.063,.772),p(.372,.816)],.006)
    m.finish()


def airfoil(pivot,s,code,tip):
    # The main blade has a chord of 78 cm at the inboard shoulder.
    m=Mesh(("Outboard " if tip else "Inboard ")+"blade "+code,pivot)
    if not tip:
        hinge = V((-s*.463,.015,.74))
        flap = Mesh("Carbon aileron "+code,node("Flap_"+code,pivot,hinge))
    def section(t):
        if tip:
            return (.01+1.33*t,.083-.27*t-.093*t**4,.568-.26*t-.105*t**5,.005+.015*t)
        return (.026+1.435*t,.174-.084*t-.027*t**4,.848-.164*t-.045*t**4,.029*t)
    def f(t,q,d=1,off=0):
        z,x,c,h=section(t)
        thick=(.018 if tip else .027)*(.65+.35*(1-t))
        arc=thick*(.09+sin(pi*q)**.53)
        return V((s*(x-q*c),h+d*(arc+off),z))
    ts = span(m.n(20,9))
    for d in SIDES:
        for a,b,mat in [(0,.07,m.carbon),(.07,.116,m.steel),(.116,.765,m.paint),
                        (.765,.797,m.ink),(.797,.953,m.carbon),(.953,1,m.rim)]:
            panel = m if tip or a < .765 else flap
            panel.patch(mat,ts,span(m.n(5,2),a,b),lambda t,q:f(t,q,d),d*Y)
        for q,mat,rad in [(.13,m.blue,.0035),(.741,m.ink,.0027)]:
            m.tube(mat,[f(t,q,d,.001) for t in ts],rad,5)
        if tip:
            for a,b,mat in [(.71,.729,m.ink),(.766,.81,m.rim),(.83,.971,m.carbon),(.977,1,m.blue)]:
                m.patch(mat,span(4,a,b),span(10,.08,.879),lambda t,q:f(t,q,d,.003),d*Y)
            if not m.race:
                m.print_on(m.ink,"A E R O",.423,.087,lambda u,v:
                           f(.405+u*s*d/1.25,.477-v/.4,d,.003),Y*d)
        else:
            for t in [.329,.732,.955]:
                m.tube(m.ink,[f(t,q,d,.001) for q in span(m.n(10,5),.118,.756)],.002,4)
    for q in (0,1):
        panel = m if tip or q==0 else flap
        panel.loft(m.rim,[[f(t,q,-1),f(t,q)] for t in ts],X*s*(1-2*q))
    for t in (0,1):
        m.loft(m.steel,[[f(t,q,-1),f(t,q)] for q in span(14,0,1 if tip else .765)],Z*(2*t-1))
        if not tip:
            flap.loft(m.steel,[[f(t,q,-1),f(t,q)] for q in span(6,.765,1)],Z*(2*t-1))
    if tip:
        # Upturned end fence, illuminated registration light and vortex trail socket.
        z,x,c,h=section(1)
        m.plate(m.carbon,[(s*(x-u),h+y,z) for u,y in [(0,0),(.12,.042),(.191,.054),(.17,0)]],-Z*.015,.002)
        m.tube(m.blue,[(s*(x-.012),h+.005,z),(s*(x-.123),h+.042,z),(s*(x-.184),h+.054,z)],.005)
        node("WingTrail_"+code,pivot,(s*(x-.18),h+.043,z))
    else:
        m.loft(m.ink,[[f(t,.765,-1),f(t,.765)] for t in ts],-s*X)
        flap.loft(m.rim,[[f(t,.765,-1),f(t,.765)] for t in ts],s*X)
        flap.tube(m.blue,[f(t,.94,1,.001) for t in span(8,.47,.88)],.004,5)
        flap.finish(-hinge)
        m.disc(m.rim,(0,.003,0),Y,.051,.124)
        m.disc(m.carbon,(0,.022,.042),Y,.110,.052)
        m.disc(m.steel,(0,.033,.042),Y,.078,.034)
        m.disc(m.ink,(0,.034,.042),Y,.052,.018)
        for a in span(6,0,tau)[:-1]:
            m.disc(m.rim,(.063*cos(a),.034,.042+.063*sin(a)),Y,.005,.002,6)
    m.finish()


def build(shell):
    m=Mesh("Cold gas manifold",shell)
    for i,x in enumerate([-.694,-.433,.433,.694]):
        pressure_bell(m,(x,.407,2.367-.039*abs(x)),Z,.111,"JetRear_"+str(i+1),shell)
    for s in SIDES:
        code='L' if s<0 else 'R'
        pressure_bell(m,(s*.957,.464,-.844),X*s*.966+Z*.259,.066,'JetFront_'+code,shell)
        pressure_bell(m,(s*1.006,.537,.856),X*s*.966+Z*.259,.10,'JetSide_'+code,shell)
        for f in SIDES:
            pressure_bell(m,(s*.514,.091,f*1.478),-Y,.105,"JetDown_"+('F' if f<0 else 'R')+code,shell)
        impeller(shell,s,code)
        tail_fin(shell,s,code)
        # Recessed circular bearing and dust seal around the sliding shaft.
        m.disc(m.carbon,(s*.751,.858,.417),Y,.119,.062)
        m.disc(m.steel,(s*.751,.861,.417),Y,.082,.007)
        m.disc(m.ink,(s*.751,.862,.417),Y,.068,.004)
        root = node("WingRoot_"+code,shell,(s*.751,.804,.417))
        tip = node("WingTip_"+code,root,(0,.009,.173))
        airfoil(root,s,code,False)
        airfoil(tip,s,code,True)
    m.finish()
