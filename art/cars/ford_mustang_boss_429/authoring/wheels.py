"""Deep-dish Magnum 500 wheels and F60-15 raised-letter tyres."""
from studio import Mesh, X, Y, Z, V, ZERO, SIDES, cos, sin, tau, pi, span, node
from exterior import AXLE, circle


def wheel(d,front):
    tag=('F' if front else 'R')+('L' if d<0 else 'R')
    steer=node('Steer_'+tag,at=(d*.775,.342,-AXLE if front else AXLE))
    spindle=node('Wheel_'+tag,steer)
    m=Mesh("Magnum 500 "+tag,spindle)
    normal=d*X
    def polar(x,r,a):
        return normal*x+r*(Y*cos(a)-d*Z*sin(a))
    def band(mat,profiles):
        rows=[[polar(x,r,a) for a in span(m.n(68,32),0,tau)[:-1]] for x,r in profiles]
        m.loft(mat,[list(reversed(row)) for row in rows],wrap=True)
    def bead(mat,x,r,thick):
        m.tube(mat,circle(normal*x,Y,Z,r,m.n(62,30)),thick,m.n(6,4),True)
    profile=[(-.095,.194),(-.119,.237),(-.127,.284),(-.117,.313),(-.095,.337),
             (-.078,.342),(.078,.342),(.096,.338),(.114,.32),(.125,.296),
             (.129,.267),(.126,.234),(.108,.2),(.103,.193)]
    band(m.rubber,profile)
    if not m.race:
        for x in (-.065,-.022,.022,.065):
            bead(m.tread,x,.342,.002)
        for i in range(60):
            a=tau*i/60
            for s in SIDES:
                m.tube(m.tread,[polar(s*x,r,a+t) for x,r,t in
                                 [(.004,.341,0),(.046,.341,.031),(.079,.341,.028),(.101,.333,.051),(.116,.316,.067)]],.0024,4)
        bead(m.tread,.124,.301,.002)
        bead(m.tread,.128,.239,.002)
        for text,a,w in [('GOODYEAR',0,.36),('POLYGLAS',pi,.31)]:
            m.print_on(m.ivory,text,w,.027,lambda u,v:polar(.130,.271+v,a+u/.271),normal,1.14)
        for a in [pi/2,-pi/2]:
            m.print_on(m.steel,"F60-15",.087,.012,lambda u,v:polar(.130,.263+v,a+u/.263),normal)
    band(m.chrome,[(.109,.204),(.117,.199),(.119,.191),(.114,.185),(.084,.175),(.063,.172),(.056,.164)])
    bead(m.chrome,.112,.2,.005)
    m.disc(m.ink,normal*.06,normal,.181,.142,m.n(56,24))
    if front:
        m.disc(m.steel,normal*.061,normal,.142,.024,m.n(44,18))
    for i in range(5):
        a=i*tau/5
        loop=[polar(x,r,a+b) for x,r,b in [(.097,.044,-.55),(.103,.08,-.315),(.076,.149,-.24),
              (.071,.177,-.29),(.071,.177,.29),(.076,.149,.24),(.103,.08,.315),(.097,.044,.55)]]
        m.plate(m.chrome,loop,-normal*.025,.005)
        if not m.race:
            m.tube(m.steel,loop,.0022,5,True)
        cut=[polar(x,r,a+b+pi/5) for x,r,b in [(.093,.076,0),(.082,.135,-.315),(.078,.16,-.263),
             (.078,.17,0),(.078,.16,.263),(.082,.135,.315)]]
        m.plate(m.ink,cut,-normal*.012)
        if not m.race:
            m.tube(m.chrome,cut,.0024,6,True)
        stud=polar(.112,.055,a+pi/5)
        m.disc(m.black,stud-normal*.008,normal,.016,.038,12)
        m.disc(m.chrome,stud,normal,.011,.021,6,.002)
    for mat,r,x in [(m.chrome,.072,.099),(m.ink,.046,.104),(m.chrome,.041,.122),
                    (m.ink,.034,.125),(m.red,.022,.126)]:
        m.disc(mat,normal*x,normal,r,.027,m.n(32,14),.003)
    if not m.race:
        m.print_on(m.ivory,'429',.034,.017,lambda u,v:normal*.127+Y*v-Z*u*d,normal)
        m.disc(m.black,polar(.116,.186,1.17),normal,.005,.027,9)
    m.finish()


def build():
    for d in SIDES:
        for front in [True,False]:
            wheel(d,front)
