"""Render the actual exported GLBs, including the two cockpit aspect checks, with Blender."""
import math
import sys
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


def plain_mesh(name,coords,faces,material):
    d=bpy.data.meshes.new(name)
    d.from_pydata([v(p) for p in coords],[],faces)
    d.materials.append(material)
    o=bpy.data.objects.new(name,d)
    bpy.context.collection.objects.link(o)
    return o


def box(at,size,mat):
    bpy.ops.mesh.primitive_cube_add(size=1,location=v(at))
    obj=bpy.context.object
    obj.dimensions=(size[0],size[2],size[1])
    obj.data.materials.append(mat)
    return obj


def studio(cabin=False):
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=10
    scene.cycles.use_denoising=True
    scene.world=bpy.data.worlds.new('Warm twilight')
    scene.world.use_nodes=True
    sky=scene.world.node_tree.nodes['Background']
    sky.inputs[0].default_value=(.42,.48,.59,1) if not cabin else (.49,.55,.60,1)
    sky.inputs[1].default_value= .42 if not cabin else .84
    scene.view_settings.view_transform='AgX'
    d=bpy.data.cameras.new('Review camera')
    camera=bpy.data.objects.new('Review camera',d)
    bpy.context.collection.objects.link(camera)
    scene.camera=camera
    camera.data.clip_start=.06
    camera.data.clip_end=300
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'
    scene.render.film_transparent=False
    if not cabin:
        floor=paint('Review only - smooth photo stage','454c4b')
        box((0,-.054,0),(200,.1,200),floor)
        area('Key softbox',(-4,7.5,-5),(0,1,0),1200,5.5,'fff1dc')
        area('Blue fill',(4,5,-.8),(0,1,0),480,5.0,'dae8ff')
        area('Rear rim',(-1,5.4,5.2),(0,1,0),1200,4.5,'ffc88e')
        area('Low bounced fill',(-5,2.2,.2),(0,.7,0),200,4.3,'e4ece2')
    else:
        area('Diffuse light through glass',(-2.5,4,-3),(0,-.4,-.7),560,5,'f5e4be')
        area('Instrument reading fill',(.2,.4,.8),(0,-.3,-.7),43,1.2,'d9e7ef')
        ground=paint('Review only - shoulder','596447')
        box((0,-1.86,-20),(230,.11,250),ground)
        road=paint('Review only - asphalt','50575a')
        line=paint('Review only - road edge','d6c697')
        yellow=paint('Review only - centre','cf9c4e')
        forest=paint('Review only - forest','4b6159')
        distant=paint('Review only - distant ridge','798b85')
        n=100
        def centre(d):
            return .48+ .0009*max(d-8,0)**2
        def strip(name,offset,width,mat):
            coords=[]
            for i in range(n):
                depth=-5+i*1.26
                cx=centre(depth)+offset
                coords.extend([(cx-width/2,-1.796,-depth),(cx+width/2,-1.796,-depth)])
            plain_mesh(name,coords,[(i*2,i*2+1,i*2+3,i*2+2) for i in range(n-1)],mat)
        strip('Review single carriageway',0,10.3,road)
        for s in (-1,1):
            strip('Painted verge',s*5.02,.13,line)
        for j in range(16):
            depth=3+j*6.9
            box((centre(depth)-.9,-1.781,-depth),(.13,.008,3.),yellow)
        for k in range(42):
            depth=6+k*2.58
            for s in (-1,1):
                x=centre(depth)+s*(8.4+2.3*math.sin(k*2.34+s))
                bpy.ops.mesh.primitive_cone_add(vertices=7,radius1=1.48+1.29*(.5+.5*math.sin(k*1.04)),radius2=0,depth=4.6+2.*math.sin(k*.96),location=v((x,.25,-depth)))
                bpy.context.object.data.materials.append(forest)
        coords=[]
        for i in range(40):
            x=-150+i*8
            height=12+3*math.sin(i*1.75)+4*math.cos(i*.71)
            coords.extend([(x,-3,-105),(x,height,-105)])
        plain_mesh('Review distant ridge',coords,[(i*2,i*2+1,i*2+3,i*2+2) for i in range(39)],distant)
    return camera


def run_geo(filename,views):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(OUT/filename))
    cab=filename=='cockpit.glb'
    camera=studio(cab)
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
            camera.data.lens=48
        s.render.filepath=str(PREVIEWS/fname)
        bpy.ops.render.render(write_still=True)


if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['exterior','cockpit']
    if 'exterior' in args:
        run_geo('body.glb',[('exterior-front.png',(-6.85,4.15,-8.00),(0,1.11,0),(960,620)),
                            ('exterior-rear.png',(6.0,3.9,8.40),(0,1.12,.05),(960,620))])
        run_geo('body_race.glb',[('exterior-race.png',(-6.85,4.15,-8.00),(0,1.11,0),(780,504))])
    if 'cockpit' in args:
        run_geo('cockpit.glb',[('cockpit-16x9.png',(0,0,0),(0,0,-1),(960,540)),
                               ('cockpit-4x3.png',(0,0,0),(0,0,-1),(800,600))])
