"""Render 911 previews with Blender."""
import math, sys
from pathlib import Path
import bpy
from mathutils import Vector
SRC = Path(__file__).resolve().parent
OUT = SRC.parent
PREVIEWS = SRC / 'previews'
PREVIEWS.mkdir(exist_ok=True)

def v(point):
    x,y,z=point
    return Vector((x,-z,y))

def rgb(hexcode):
    def ch(i):
        s=int(hexcode[i:i+2],16)/255
        return s/12.92 if s<=.04045 else ((s+.055)/1.055)**2.4
    return (*[ch(i) for i in (0,2,4)],1)

def paint(name,tint,rough=.8):
    m=bpy.data.materials.new(name)
    m.diffuse_color=rgb(tint)
    m.use_nodes=True
    bs=m.node_tree.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value=rgb(tint)
    bs.inputs['Roughness'].default_value=rough
    return m

def aim(obj,at):
    obj.rotation_euler=(v(at)-obj.location).to_track_quat('-Z','Y').to_euler()

def area(name,at,target,energy,size,tint):
    d=bpy.data.lights.new(name,'AREA')
    d.energy,d.shape,d.size=energy,'DISK',size
    d.color=tuple(rgb(tint)[:3])
    o=bpy.data.objects.new(name,d)
    bpy.context.collection.objects.link(o)
    o.location=v(at)
    aim(o,target)

def box(at,size,mat):
    bpy.ops.mesh.primitive_cube_add(size=1,location=v(at))
    obj=bpy.context.object
    obj.dimensions=(size[0],size[2],size[1])
    obj.data.materials.append(mat)
    return obj

def studio(cabin=False):
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=24
    scene.cycles.use_denoising=True
    scene.world=bpy.data.worlds.new('Studio')
    scene.world.use_nodes=True
    sky=scene.world.node_tree.nodes['Background']
    sky.inputs[0].default_value=(.42,.48,.59,1)
    sky.inputs[1].default_value=.5
    scene.view_settings.view_transform='AgX'
    d=bpy.data.cameras.new('Cam')
    camera=bpy.data.objects.new('Cam',d)
    bpy.context.collection.objects.link(camera)
    scene.camera=camera
    camera.data.clip_start=.05
    camera.data.clip_end=300
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'
    scene.render.film_transparent=False
    if not cabin:
        floor=paint('Floor','3a3f45',.6)
        box((0,-.054,0),(60,.1,60),floor)
        area('Key',(-4,5,-5),(0,.6,0),1500,5,'fff1dc')
        area('Fill',(4,4,-.8),(0,.6,0),600,5,'dae8ff')
        area('Rim',(-1,4,5),(0,.6,0),1200,4,'ffc88e')
    else:
        area('Glass',(-2.5,4,-3),(0,-.3,-.7),600,5,'f5e4be')
        area('Dash',(.2,.4,.8),(0,-.3,-.7),50,1.2,'d9e7ef')
        ground=paint('Ground','4a4d4a')
        box((0,-1.35,-15),(120,.1,140),ground)
        road=paint('Road','3e4346')
        box((0,-1.33,-15),(8,.02,120),road)
    return camera

def run_geo(filename,views,lens=42,cabin_fill=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(OUT/filename))
    cab=filename=='cockpit.glb'
    camera=studio(cab)
    if cabin_fill:
        area('Cabin bounce',(0,1.11,-.49),(0,.68,.38),8,.52,'ffead4')
    for fname,at,target,frame in views:
        s=bpy.context.scene
        s.render.resolution_x,s.render.resolution_y=frame
        camera.location=v(at)
        aim(camera,target)
        if cab:
            camera.data.sensor_fit='VERTICAL'
            vfov=max(math.radians(64),2*math.atan(math.tan(math.radians(49))*frame[1]/frame[0]))
            camera.data.lens=16/(2*math.tan(vfov/2))
            camera.data.sensor_height=16
        else:
            camera.data.lens=lens
        s.render.filepath=str(PREVIEWS/fname)
        bpy.ops.render.render(write_still=True)

if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['exterior','cockpit']
    if 'exterior' in args:
        run_geo('body.glb',[('911-front.png',(-4.6,2.1,-5.2),(0,.62,0),(960,620)),
                            ('911-rear.png',(4.2,2.0,5.4),(0,.62,.1),(960,620)),
                            ('911-side.png',(-6.2,1.4,.2),(0,.60,0),(960,620))])
        run_geo('body_race.glb',[('911-race.png',(-4.6,2.1,-5.2),(0,.62,0),(780,504))])
        run_geo('body.glb',[('911-seats.png',(-.035,1.158,-.389),(.035,.685,.34),(960,600))],
                lens=17,cabin_fill=True)
    if 'cockpit' in args:
        run_geo('cockpit.glb',[('911-cockpit-16x9.png',(0,0,0),(0,-.073,-1),(960,540)),
                               ('911-cockpit-4x3.png',(0,0,0),(0,-.073,-1),(800,600))])
