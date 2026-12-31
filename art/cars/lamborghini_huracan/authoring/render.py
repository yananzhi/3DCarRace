"""Studio stills from the editable Blender exterior, using the project light rig."""
import bpy, sys
from pathlib import Path
draft = "draft" in sys.argv
from mathutils import Vector
sc=bpy.context.scene
sc.render.engine="CYCLES"
sc.cycles.samples=3 if draft else 16
sc.cycles.use_denoising=True
sc.cycles.max_bounces=4
sc.render.resolution_x=1560
sc.render.resolution_y=884
sc.render.resolution_percentage=62 if draft else 100
sc.world=bpy.data.worlds.new("White studio")
sc.world.color=(.24,.25,.29)
def aim(c,target=(0,0,.59)):
    c.rotation_euler=(Vector(target)-c.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.mesh.primitive_plane_add(size=200)
p=bpy.context.object
m=bpy.data.materials.new("Stage")
m.use_nodes=True
m.node_tree.nodes.get("Principled BSDF").inputs[0].default_value=(.028,.034,.051,1)
p.data.materials.append(m)
for pos,w,h,power in [((-3,3,5),1.36,4.4,442),((2,2,4),4,.4,360),((3,-3,3),1.25,4,580),((-4,-2,2),4,.25,300),((0,0,7),4,4,178),
                      ((.9,5.4,1.42),4,.8,350),((-1,-5,1.9),3,1.25,375),((-5,0,2),.8,4.2,246)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.shape='RECTANGLE'
    l.data.energy=power
    l.data.color = (.71,.83,1.0) if pos[0]>0 else (1,.94,.86)
    l.data.size=w
    l.data.size_y=h
    aim(l)
bpy.ops.object.camera_add()
cam=bpy.context.object
sc.camera=cam
for v in sys.argv[sys.argv.index('--')+1:]:
    if v == 'draft':
        continue
    cam.location={'front':(-4.38,6.51,1.91),'back':(4.84,-6.19,2.08),'side':(-8,-.08,1.27),'low':(-.6,8.15,1.69)}[v]
    aim(cam)
    cam.data.lens=52
    sc.view_settings.look='AgX - Medium High Contrast'
    sc.render.image_settings.file_format='JPEG'
    sc.render.image_settings.quality=96
    folder = Path(__file__).parent/'previews'
    sc.render.filepath = str(folder/(v+'.jpg'))
    bpy.ops.render.render(write_still=True)
