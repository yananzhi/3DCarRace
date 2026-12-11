"""Run Blender in background with --python build_countach.py [-- body body_race cockpit]."""
from pathlib import Path
import sys
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
from finish import palette
from exterior import exterior


def build(kind):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    palette()
    if kind == 'cockpit':
        from cockpit import cockpit
        cockpit()
    else:
        exterior(kind == 'body_race')
    bpy.context.view_layer.update()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.unit_settings.system = 'METRIC'
    bpy.context.scene.name = {'body':'Rosso Siviglia', 'body_race':'Racing LOD', 'cockpit':'Posto guida'}[kind]
    for area in bpy.context.screen.areas:
        if area.type != 'VIEW_3D':
            continue
        space = area.spaces.active
        space.overlay.show_overlays = False
        space.region_3d.view_location = Vector((0,0,.53))
        space.region_3d.view_rotation = Vector((-4.0,-5.3,-1.7)).to_track_quat('-Z','Y')
        space.region_3d.view_distance = 5.95
        space.shading.type = 'MATERIAL'
    bpy.ops.file.pack_all()
    name = {'body':'Countach 5000 QV','body_race':'Countach Race','cockpit':'Countach Cockpit'}[kind]
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(name+'.blend')), compress=True)
    bpy.ops.export_scene.gltf(filepath=str(HERE.parent/(kind+'.glb')), export_format='GLB',
                              export_yup=True, export_normals=True, export_texcoords=True,
                              export_animations=False, export_cameras=False, export_lights=False)
    print('Built', kind)


if __name__ == '__main__':
    kinds = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['body','body_race','cockpit']
    for kind in kinds:
        build(kind)
