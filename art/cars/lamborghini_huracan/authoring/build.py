"""Blender 4.5: --background --factory-startup --python-exit-code 1 --python build.py"""
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import studio
import exterior
import wheels

assets = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['body','body_race','cockpit']
for asset in assets:
    studio.start(asset == 'body_race')
    if asset == 'cockpit':
        import cockpit
        cockpit.build()
        studio.save(asset, "Huracan Cockpit", ((0,-.14,-.7), (0,.08,1), 1.18))
    elif asset in ['body','body_race']:
        shell = studio.node("Shell")
        for part in (exterior.surface, exterior.nose, exterior.doors, exterior.canopy,
                     exterior.stern, exterior.wing, exterior.cabin):
            group = studio.Mesh(part.__name__.capitalize(), shell)
            part(group)
            group.finish()
        wheels.build()
        studio.save(asset, "Huracan Performante" if asset == "body" else "Huracan Race",
                    ((0,.61,0), (-.78,.34,-1), 6.1))
    else:
        raise ValueError(asset)
