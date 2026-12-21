"""Preview idle and deployed parking poses without baking animation into the GLB."""
import bpy
from math import radians
from studio import BASIS, Quaternion, X, Y, Z, smooth


def animate_mechanisms():
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = 49
    scene.render.fps = 30
    for frame,label in [(1,"STOWED"), (13,"SWEEP"), (25,"FLIGHT"), (37,"SWEEP"), (49,"STOWED")]:
        scene.timeline_markers.new(label,frame=frame)
    objects = bpy.data.objects
    origin = {o.name:o.location.copy() for o in scene.objects}
    for frame in range(1,50):
        p = 1 - abs(frame-25)/24
        def rotate(name,axis,deg):
            o = objects[name]
            o.rotation_mode = 'QUATERNION'
            o.rotation_quaternion = Quaternion(BASIS @ axis, radians(deg))
            o.keyframe_insert(data_path="rotation_quaternion",frame=frame)

        def slide(name,displacement):
            o=objects[name]
            o.location = origin[name]+BASIS @ displacement
            o.keyframe_insert(data_path="location",frame=frame)

        for d,code in [(-1,'L'),(1,'R')]:
            rotate('Fin_'+code,Z,-d*112*smooth(p/.4))
            rotate('WingRoot_'+code,Y,d*75*smooth((p-.22)/.60))
            rotate('Flap_'+code,Z,-d*8*smooth((p-.8)/.2))
            slide('WingRoot_'+code,Y*.115*smooth((p-.12)/.26))
            slide('WingTip_'+code,Z*1.12*smooth((p-.48)/.52))
            for end in ['F','R']:
                slide('Gear_'+end+code,Y*.095*smooth((p-.88)/.12))
        rotate('AirBrake',X,-12*p)
    scene.frame_set(1)
