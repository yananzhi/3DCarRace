"""Studio turntable previews of the actual roadster, with matched game pivots."""
import bpy
import sys
from mathutils import Vector as V
from math import sin, cos, pi
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True

scene = bpy.context.scene
args = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
draft = 'draft' in args
names = [s for s in args if s!='draft'] or ['folded','transition','flight','rear']
scene.render.engine = 'CYCLES'
scene.cycles.samples = 4 if draft else 18
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 5
scene.render.resolution_x = 1632
scene.render.resolution_y = 936
scene.render.resolution_percentage = 55 if draft else 100
scene.view_settings.look = 'AgX - Medium High Contrast'
scene.render.image_settings.file_format = 'JPEG'
scene.render.image_settings.quality = 96
scene.world = bpy.data.worlds.new('Blue hour')
scene.world.color = (.14,.18,.26)


def aim(obj, target):
    obj.rotation_euler = (V(target)-obj.location).to_track_quat('-Z','Y').to_euler()


bpy.ops.mesh.primitive_plane_add(size=3600)
stage=bpy.context.object
m=bpy.data.materials.new("Graphite plinth")
m.use_nodes=True
bs=m.node_tree.nodes.get('Principled BSDF').inputs
bs['Base Color'].default_value=(.022,.034,.059,1)
bs['Roughness'].default_value=.31
stage.data.materials.append(m)
# Seamless cyclorama. All studio objects are confined to this render session.
mesh=bpy.data.meshes.new('Studio sweep')
wall=bpy.data.objects.new('Cove',mesh)
scene.collection.objects.link(wall)
wall.parent=stage
ring=96
verts=[]
faces=[]
for j in range(15):
    a=pi/2*min(j,13)/13
    r=16+6*sin(a)
    z=6*(1-cos(a)) if j<14 else 15
    for i in range(ring):
        theta=2*pi*i/ring
        verts.append((r*cos(theta),r*sin(theta),z))
        if j:
            n=(j-1)*ring+i
            k=(j-1)*ring+(i+1)%ring
            faces.append((n,n+ring,k+ring,k))
mesh.from_pydata(verts,[],faces)
mesh.materials.append(m)
for f in mesh.polygons:
    f.use_smooth=True
for pos,w,h,power,color in [
    ((-3.8,3.6,5.1),5,.88,615,(.96,.99,1)),
    ((1.1,3.6,3.2),5.6,.31,276,(.89,.95,1)),
    ((3.7,-3.7,2.7),.79,5,516,(.35,.69,1.0)),
    ((-3.4,-2.8,2.8),5.7,.37,432,(1,.62,.40)),
    ((.7,-1.4,6.4),3,3,232,(1,1,1)),
    ((0,-4,.92),3,.28,96,(1,.34,.16))]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    lamp=bpy.context.object
    lamp.data.shape='RECTANGLE'
    lamp.data.energy=power
    lamp.data.color=color
    lamp.data.size=w
    lamp.data.size_y=h
    aim(lamp,(0,0,.55))
bpy.ops.object.camera_add()
cam=bpy.context.object
scene.camera=cam
folder=HERE/'previews'
folder.mkdir(exist_ok=True)
for name in names:
    p,pos,lens,h,floor={
        'folded':(0,(-5.23,6.63,1.98),54,.614,0),
        'transition':(.59,(4.8,-6.94,4.1),50,.723,0),
        'flight':(1,(-3.87,8.14,5.36),44,.8,-.745),
        'rear':(0,(5.38,-6.58,2.28),53,.597,0),
        'chase':(1,(1.68,-9.48,3.73),41,.884,-.93),
        'side':(0,(-9,.06,1.16),57,.60,0),
    }[name]
    scene.frame_set(1+round(p*24))
    stage.location.z=floor
    cam.location=pos
    aim(cam,(0,0,h))
    cam.data.lens=lens
    scene.render.filepath = str(folder/(name+'.jpg'))
    bpy.ops.render.render(write_still=True)
