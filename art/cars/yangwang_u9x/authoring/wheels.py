"""Split-Y forgings and 325/35 R20 semi-slicks."""
from studio import Mesh, X, Y, Z, V, SIDES, node, span, pi, tau, cos, sin


def radial(angle, r, x):
    return V((x, cos(angle)*r, sin(angle)*r))


def corners():
    for side in SIDES:
        for z in SIDES:
            code = ('F' if z < 0 else 'R') + ('L' if side < 0 else 'R')
            hub = node('Steer_'+code, at=(side*.841, .368, z*1.45))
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
                    tread.extend([(x-.005,.368),(x-.004,.362),(x+.004,.362),(x+.005,.368)])
            lathe(m.rubber, [(-.14,.257),(-.161,.283),(-.162,.326),(-.154,.35),
                              (-.141,.364),(-.12,.368)] + tread + [(.121,.368),(.143,.364),
                              (.156,.352),(.162,.328),(.1625,.309),(.156,.275),(.146,.256)])
            lathe(m.ink, [(-.14,.263),(-.14,.244),(.14,.244),(.156,.249),(.157,.262),(.14,.268)])
            band(m.steel, .261,.155,.003)
            if not m.race:
                band(m.carbon,.271,.156,.0016)
                band(m.carbon,.342,.159,.0015)
                for a in span(38,0,tau)[:-1]:
                    m.tube(m.black,[radial(a+t*.067, r, side*x) for t,(x,r) in
                           zip([0,.72,.91,1],[(.079,.368),(.136,.366),(.153,.355),(.161,.337)])],.0018,4)
                for angle, word in [(0,"GitiSport"), (pi,"e·GTR² PRO")]:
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
            fixed.plate(m.satin,ring,X*(-side*.09),.008)
            if not m.race:
                fixed.print_on(m.ink,"YANGWANG",.115,.018,lambda u,v:
                               V((side*.102,-side*z*u,-z*(.181+v))),side*X)
            fixed.finish()


            m.disc(m.rim,side*.138*X,side*X,.068,.055, m.n(40,20),.005)
            for a in span(5,0,tau)[:-1]:
                # The root forks before the barrel, with a machined lip on each arm.
                for sign in SIDES:
                    stations = [(.043,.045,.25,.134),(.100,.051,.097,.146),
                                (.15,.16,.051,.152),(.236,.31,.032,.159),(.255,.33,.045,.156)]
                    rails = [[radial(a+sign*(t+j*v),r,x*side) for r,t,v,x in stations] for j in SIDES]
                    m.plate(m.rim, rails[0]+rails[1][::-1], X*(-.029*side), .002)
                    m.tube(m.steel,rails[1],.0019,4)
                if not m.race:
                    p = radial(a+pi/5,.05,.14*side)
                    m.disc(m.black,p,X*side,.011,.004,12)
                    m.disc(m.satin,p+X*side*.003,X*side,.0067,.01,6)
            m.disc(m.stitch,X*side*.145,X*side,.035,.009,24)
            m.disc(m.ink,X*side*.147,X*side,.031,.005,24)
            if not m.race:
                m.print_on(m.satin,'Y',.021,.032,lambda u,v: V((.148*side,v,-u*side)),X*side)
            m.finish()

