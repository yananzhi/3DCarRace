"""Material palette and original print shared by the three Countach models."""
from pathlib import Path
import bpy
from geometry import V, X, Y, Z, mats

COAT = 'QV Rosso Siviglia'
HOOD = 'Cockpit Hood Paint'
SEAL = 'Graphite rubber'
GRILLE = 'Intake shadow'
TRIM = 'Satin nero'
GLASS = 'Azzurro laminated glass'
FILM = 'Cabin windscreen'
TIRE = 'P7 sidewall'
ALLOY = 'Campagnolo alloy'
LIP = 'Turned aluminium'
BRAKE = 'Oxidised iron'
SEAT = 'Champagne leather'
PAD = 'Marrone dash leather'
STITCH = 'Piping'
HEAD = 'QV Sealed Beam'
STOP = 'QV Stop Lens'
AMBER = 'Carello amber'
CLEAR = 'Clear reflector'
PRINT = 'Pad printed markings'
GAUGE = 'Illuminated dial ink'
MIRROR = 'Silvered glass'
GOLD = 'Anodised gold'


def palette():
    mats.clear()
    finishes = [
        (COAT, 'D31C16', .245, .19), (HOOD, 'D31C16', .245, .19),
        (SEAL, '222429', .58, .02), (GRILLE, '121519', .86, .02), (TRIM, '333438', .42, .17),
        (GLASS, '859ba7', .14, .16), (FILM, 'abbab5', .63, .0),
        (TIRE, '28292a', .81, .0), (ALLOY, 'abaaa2', .31, .72), (LIP, 'ddd9cc', .24, .81),
        (BRAKE, '5c5852', .52, .46), (SEAT, 'b99b74', .71, .0), (PAD, '49362c', .73, .0),
        (STITCH, 'd4b68a', .62, .0), (HEAD, 'f7e6be', .23, .15), (STOP, 'a52622', .23, .12),
        (AMBER, 'dd771b', .24, .17), (CLEAR, 'd6d4c3', .24, .25),
        (PRINT, 'ffffff', .53, .09), (GAUGE, 'ffffff', .68, .0),
        (MIRROR, 'a0b3bd', .14, .68), (GOLD, 'cb9d49', .34, .53)]
    atlas = bpy.data.images.load(str(Path(__file__).with_name('qv_print.png')))
    for name, tint, rough, metal in finishes:
        rgb = [int(tint[i:i+2], 16)/255 for i in (0, 2, 4)]
        rgb = [v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4 for v in rgb]
        alpha = {GLASS: .32, FILM: .018}.get(name, 1)
        material = bpy.data.materials.new(name)
        material.diffuse_color = (*rgb, alpha)
        material.use_nodes = True
        sh = material.node_tree.nodes.get('Principled BSDF')
        for socket, val in [('Base Color', (*rgb, 1)), ('Metallic', metal), ('Roughness', rough), ('Alpha', alpha)]:
            sh.inputs[socket].default_value = val
        if name in (COAT, HOOD):
            sh.inputs['Coat Weight'].default_value = .38
            sh.inputs['Coat Roughness'].default_value = .19
        if name in (HEAD, STOP, AMBER, CLEAR):
            sh.inputs['Emission Color'].default_value = (*rgb, 1)
            sh.inputs['Emission Strength'].default_value = .20
        if name in (PRINT, GAUGE):
            tex = material.node_tree.nodes.new('ShaderNodeTexImage')
            tex.image = atlas
            material.node_tree.links.new(tex.outputs['Color'], sh.inputs['Base Color'])
            if name == GAUGE:
                material.node_tree.links.new(tex.outputs['Color'], sh.inputs['Emission Color'])
                sh.inputs['Emission Strength'].default_value = .53
        mats[name] = material


def printed(g, corners, rect, normal, material=PRINT):
    x0, y0, x1, y1 = rect
    uv = [(x0/1024, 1-y1/1024), (x1/1024, 1-y1/1024), (x1/1024, 1-y0/1024), (x0/1024, 1-y0/1024)]
    g.face(corners, material, normal, uv=uv)


def badge(g, center, width, height, rect, normal=Z):
    normal = V(normal).normalized()
    u = Y.cross(normal).normalized() if abs(normal.y) < .94 else X
    v = normal.cross(u).normalized()
    c = V(center)
    printed(g, [c+u*(width*x)+v*(height*y) for x,y in [(-.5,-.5),(.5,-.5),(.5,.5),(-.5,.5)]], rect, normal)
