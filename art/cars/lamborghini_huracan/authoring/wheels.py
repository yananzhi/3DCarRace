"""Bronze split spokes, drilled discs, independent fixed calipers."""
from studio import Mesh, node, V, X, span, sin, cos, tau, SIDES


def build():
    for s in SIDES:
        for front in [True, False]:
            code = ("F" if front else "R") + ("L" if s < 0 else "R")
            w = .1225 if front else .1525
            pivot = node("Steer_"+code,at=(s*(.826 if front else .805), .34, -1.31 if front else 1.31))
            m = Mesh("Forging_"+code,node("Wheel_"+code,pivot))
            q = s*X
            def radial(t):
                return V((0,cos(t),sin(t)))
            angles = span(m.n(64,28),0,tau)[:-1]
            def spin(mat,rows):
                m.loft(mat,[[X*x+radial(t)*r for t in angles] for x,r in rows],wrap=True)
            tread = [(-w,.27),(-w,.319),(-w+.014,.336),(-w+.032,.34),
                     (w-.032,.34),(w-.014,.336),(w,.319),(w,.27)]
            if not m.race:
                tread = [(-w+.011,.259),(-w,.272),(-w-.003,.296),(-w,.318),
                         (-w+.01,.331),(-w+.025,.339)]
                for u in [-.544,0,.544]:
                    tread.extend([(u*w+x,r) for x,r in [(-.006,.34),(-.004,.334),(.004,.334),(.006,.34)]])
                tread += [(-x,r) for x,r in reversed(tread[:6])]
            spin(m.rubber,tread)
            spin(m.grille,[(-w,.27),(-w,.238),(w,.238),(w,.27)])
            spin(m.rim,[(w*s,.267),((w+.004)*s,.263),((w+.004)*s,.251),(w*s,.246)])
            def ring(mat,offset,r,thickness):
                m.tube(mat,[q*offset+radial(t)*r for t in angles],thickness,m.n(6,4),True,X)
            ring(m.rim,w+.002,.257,.009)
            if not m.race:
                ring(m.rubber,w+.003,.31,.0017)
                ring(m.rubber,w+.003,.283,.0013)
                for sign in SIDES:
                    m.print_on(m.grille,"P ZERO" if sign==1 else "CORSA",.175,.018,
                               lambda x,y:q*(w+.0038)+radial(-s*x/.297)*sign*(.297+y),q,1.25)
            disc = q*(w-.061)
            m.disc(m.disc_mat,disc,q,.204,.032,m.n(56,20),.005)
            m.disc(m.ink,disc+q*.003,q,.115,.02)
            if not m.race:
                for a in span(30,0,tau)[:-1]:
                    for j in range(3):
                        m.disc(m.black,disc+q*.001+radial(a+.032*j)*(.141+.023*j),q,.004,.002,6)
                ring(m.alloy,w-.06,.192,.001)
            m.disc(m.rim,q*(w-.014),q,.078,.054,16,.007)
            m.disc(m.ink,q*w,q,.042,.018,16,.002)
            m.disc(m.gold,q*(w+.001),q,.023,.011,6,.003)
            for a in span(5,0,tau)[:-1]:
                arm = radial(a)
                cross = radial(a+tau/4)
                if not m.race:
                    m.disc(m.alloy,q*(w-.01)+arm*.055,q,.009,.016,6,.002)
                for sign in SIDES:
                    pts = [q*(w+d)+arm*r+cross*i*sign for r,i,d in [
                        (.049,.001,-.017),(.072,.031,-.01),(.152,.048,.004),
                        (.231,.099,.003),(.245,.077,.004),(.162,.023,.002),(.106,.001,-.002)]]
                    m.plate(m.rim,pts,-q*.031,.004)
            m.finish()
            caliper = Mesh("Six pot "+code,pivot)
            c = q*(w-.032)
            caliper.plate(m.thread,[c+V((0,y,z*(1 if front else -1))) for y,z in
                          [(-.096,.14),(-.082,.203),(.088,.204),(.106,.152),
                           (.073,.123),(-.066,.124)]],-q*.085,.011)
            if not m.race:
                caliper.print_on(m.black,"V10",.079,.022,lambda x,y:
                                 c+V((s*.001,x,(.17 if front else -.17)+s*y)),q)
            caliper.finish()
