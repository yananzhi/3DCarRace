"""Turbine forgings and 325 mm shoulders on carbon-ceramic brakes."""
from studio import Mesh, X, Y, Z, V, SIDES, node, span, pi, tau, cos, sin


def radial(angle, r, x):
    return V((x, cos(angle)*r, sin(angle)*r))


def corners():
    for side in SIDES:
        for z in SIDES:
            code = ('F' if z < 0 else 'R') + ('L' if side < 0 else 'R')
            gear = node('Gear_'+code, at=(side*.832, .36, z*1.42))
            hub = node('Steer_'+code, gear)
            wheel = node('Wheel_'+code, hub)
            m = Mesh('Forging '+code, wheel)
            fixed = Mesh('Monobloc '+code, hub)
            angles = span(m.n(72, 32), 0, tau)[:-1]

            def lathe(mat, profile):
                rings = [[radial(a, r, x*side) for a in angles] for x,r in profile]
                m.loft(mat, rings if side>0 else rings[::-1], wrap=True)

            def band(mat, r, x, size):
                m.tube(mat, [radial(a,r,x*side) for a in angles], size, m.n(6,3), True, X)

            tread = []
            if not m.race:
                for x in [-.08,.018,.083]:
                    tread.extend([(x-.005,.360),(x-.004,.353),(x+.004,.353),(x+.005,.360)])
            lathe(m.rubber, [(-.14,.257),(-.161,.283),(-.162,.326),(-.154,.35),
                              (-.141,.357),(-.12,.360)] + tread + [(.121,.360),(.143,.357),
                              (.156,.352),(.162,.328),(.1625,.309),(.156,.275),(.146,.256)])
            lathe(m.ink, [(-.14,.263),(-.14,.244),(.14,.244),(.156,.249),(.157,.262),(.14,.268)])
            band(m.steel, .261,.155,.003)
            if not m.race:
                band(m.carbon,.271,.156,.0016)
                band(m.carbon,.342,.159,.0015)
                for a in span(38,0,tau)[:-1]:
                    m.tube(m.black,[radial(a+t*.067, r, side*x) for t,(x,r) in
                           zip([0,.72,.91,1],[(.079,.360),(.136,.359),(.153,.355),(.161,.337)])],.0018,4)
                for angle, word in [(0,"A E R O"), (pi,"325/30 ZR21")]:
                    m.print_on(m.rim,word,.204,.028,lambda u,v:
                               radial(angle-side*u/.309,.309+v,side*.1635), X*side)
            # Vented rotor and locking bell.
            m.disc(m.brake, X*(side*.081), X*side, .211, .037, m.n(64,28), .003)
            m.disc(m.rim, X*(side*.093), X*side, .113, .014, m.n(36,16),.004)
            if not m.race:
                for r in [.114,.203]:
                    band(m.steel,r,.082,.0017)
                for a in span(18,0,tau)[:-1]:
                    for j in range(3):
                        m.disc(m.black,radial(a+j*.055,.142+j*.023,.082*side), X*side, .004, .001,6)
                    m.tube(m.black,[radial(a+.144+t*t*.17,.128+t*.077,.082*side) for t in span(4)],.0013,3)
                    if a < pi:
                        m.disc(m.satin,radial(2*a,.102,.095*side),X*side,.006,.006,6)
            # Opposed pistons sit behind the spokes, fixed on the upright.
            a0 = -z*pi/2
            arc = span(m.n(14,6),a0-.53,a0+.53)
            ring = [radial(a,.219,.101*side) for a in arc] + [radial(a,.138,.101*side) for a in reversed(arc)]
            fixed.plate(m.ruby,ring,X*(-side*.09),.008)
            if not m.race:
                fixed.print_on(m.ink,"AERO",.115,.018,lambda u,v:
                               V((side*.102,-side*z*u,-z*(.181+v))),side*X)
            fixed.finish()


            # Alternating hollow vanes with a bright machined leading edge.
            m.disc(m.rim,side*.138*X,side*X,.067,.05, m.n(40,20),.004)
            for a in span(10,0,tau)[:-1]:
                stations = [(.053,.00,.176,.137),(.12,.04,.11,.149),(.20,.18,.072,.155),(.253,.32,.066,.156)]
                rails = [[radial(a+d+t*j,r,x*side) for r,d,t,x in stations] for j in SIDES]
                m.plate(m.rim,rails[0]+rails[1][::-1],-X*side*.017,.0015)
                m.tube(m.satin,rails[1],.0028,5)
                m.plate(m.ink,[radial(a+b,r,x*side) for b,r,x in
                        [(0,.135,.14),(.253,.254,.153),(.56,.254,.153),(.53,.211,.151)]],-X*side*.013,.001)
                if not m.race:
                    m.tube(m.steel,[radial(a+b,r,.155*side) for b,r in [(.23,.201),(.4,.23),(.49,.251)]],.0016,4)
            for a in span(5,0,tau)[:-1]:
                p = radial(a,.05,.14*side)
                m.disc(m.black,p,X*side,.009,.004,10)
                m.disc(m.steel,p+X*side*.003,X*side,.006,.01,6)
            m.disc(m.ink,X*side*.147,X*side,.036,.009,24)
            band(m.steel,.034,.147,.0014)
            if not m.race:
                m.print_on(m.satin,'T',.024,.032,lambda u,v: V((.148*side,v,-u*side)),X*side)
            m.finish()
