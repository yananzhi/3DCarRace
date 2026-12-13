"""Background Blender script. Optional arguments after -- select individual LODs."""
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
import studio
import exterior
import wheels

for kind in (sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['body','body_race','cockpit']):
    studio.start(kind == 'body_race')
    if kind == 'cockpit':
        import cockpit
        cockpit.build()
        studio.save(kind,'Boss 429 Cabin',((0,-.12,-.68),(0,.08,1),1.18))
    else:
        shell = studio.node('Shell')
        exterior.coachwork(shell)
        exterior.greenhouse(shell)
        exterior.fascia(shell)
        exterior.tail(shell)
        exterior.interior(shell)
        wheels.build()
        studio.save(kind,'Boss 429' if kind == 'body' else 'Boss 429 Race',
                    ((0,.65,0),(-.84,.33,-1),6.25))
