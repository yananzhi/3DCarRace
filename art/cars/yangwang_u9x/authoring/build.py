"""Run Blender in background mode with --python build.py [-- body body_race cockpit]."""
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import studio
import exterior

assets = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['body', 'body_race', 'cockpit']
for asset in assets:
    studio.start(asset == 'body_race')
    if asset == 'cockpit':
        import cockpit
        cockpit.build()
        studio.save(asset, "U9X Cockpit", ((.05,-.14,-.7), (0,.08,1), 1.18))
    else:
        shell = studio.node('Shell')
        exterior.corners()
        exterior.body(shell)
        exterior.fascia(shell)
        exterior.greenhouse(shell)
        exterior.rear(shell)
        exterior.track_test(shell)
        exterior.interior(shell)
        studio.save(asset, "U9X Track 01" if asset == 'body' else "U9X Race",
                    ((0,.64,0), (-.82,.36,-1), 6.4))

