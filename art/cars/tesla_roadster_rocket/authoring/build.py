"""Generate the three roadster models from one set of cockpit and moving-part dimensions."""
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import studio
import cockpit

assets = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['body', 'body_race', 'cockpit']
for asset in assets:
    studio.start(asset == 'body_race')
    if asset == 'cockpit':
        cockpit.build()
        studio.save(asset, "AERO Cockpit", ((.05,-.14,-.7), (0,.08,1), 1.18))
    else:
        import exterior
        import aero
        import rig
        import wheels
        shell = studio.node('Shell')
        wheels.corners()
        exterior.body(shell)
        exterior.canopy(shell)
        exterior.nose(shell)
        exterior.tail(shell)
        exterior.cabin(shell)
        aero.build(shell)
        rig.animate_mechanisms()
        studio.save(asset, "AERO" if asset == 'body' else "AERO Race",
                    ((0,.64,0), (-.82,.36,-1), 6.4))
