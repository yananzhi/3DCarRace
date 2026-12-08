"""Run in Blender background mode to derive rigged game models from Luce-Spider.glb."""
from math import pi
from pathlib import Path
import sys

import bpy
import bmesh
from mathutils import Vector


def pivot(name, point=(0, 0, 0), parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.location = point
    return obj


def simplify(obj, ratio):
    if ratio == 1:
        return
    # Weld coincident vertices so the decimator sees continuous surfaces. Restore
    # seams at the material boundaries by keeping the original face materials.
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    bmesh.ops.remove_doubles(mesh, verts=list(mesh.verts), dist=0.000001)
    mesh.to_mesh(obj.data)
    mesh.free()
    bpy.context.view_layer.objects.active = obj
    reduction = obj.modifiers.new("Game mesh", "DECIMATE")
    reduction.ratio = ratio
    bpy.ops.object.modifier_apply(modifier=reduction.name)
    if len(obj.data.polygons) > 0:
        normals = obj.modifiers.new("Body normals", "WEIGHTED_NORMAL")
        normals.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=normals.name)


def component(original, name, keep, centre, parent):
    part = bpy.data.objects.new(name, original.data.copy())
    bpy.context.collection.objects.link(part)
    geometry = bmesh.new()
    geometry.from_mesh(part.data)
    bmesh.ops.delete(geometry, geom=[v for v in geometry.verts if not keep(v)], context="VERTS")
    bmesh.ops.translate(geometry, vec=-Vector(centre), verts=list(geometry.verts))
    geometry.to_mesh(part.data)
    geometry.free()
    part.parent = parent
    return part


def group_race_materials(obj, families):
    # The distant rig uses fewer GPU batches while retaining separate paint,
    # glass, and lamp materials so gameplay controls work for every driver.
    materials = {material.name[:2]: material for material in bpy.data.materials}
    originals = list(obj.data.materials)
    keys = [families.get(originals[face.material_index].name[:2],
                         originals[face.material_index].name[:2]) for face in obj.data.polygons]
    slot_for = {}
    obj.data.materials.clear()
    for key in dict.fromkeys(keys):
        slot_for[key] = len(obj.data.materials)
        obj.data.materials.append(materials[key])
    for face, key in zip(obj.data.polygons, keys):
        face.material_index = slot_for[key]


def join_shell(parts):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()


def export_variant(source, output, ratios, light_rig=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    imported = {obj.name[:2]: obj for obj in bpy.context.scene.objects if obj.type == "MESH"}
    wheel_mesh = imported.pop("03")
    rig = pivot("Luce_Spider")
    # Blender Z becomes glTF Y. This turns the source's +X nose into game -Z.
    rig.rotation_euler.z = pi / 2
    shell = pivot("Shell", parent=rig)
    shell_parts = []
    for number, name, ratio in zip(("01", "02", "04"), ("Exterior", "Cockpit", "Trim"), ratios[:3]):
        part = imported[number]
        part.name = name
        part.parent = shell
        simplify(part, ratio)
        shell_parts.append(part)
    if light_rig:
        join_shell(shell_parts)
        group_race_materials(shell_parts[0], {"03": "02", "06": "05", "12": "02",
            "13": "11", "14": "07", "15": "02", "16": "02", "17": "02", "18": "05"})
    for suffix, longitudinal, side in (("FL", 1, 1), ("FR", 1, -1), ("RL", -1, 1), ("RR", -1, -1)):
        hub = (1.36 * longitudinal, 0.845 * side, 0.355)
        steer = pivot("Steer_" + suffix, hub, rig)
        wheel = pivot("Wheel_" + suffix, parent=steer)
        part = component(wheel_mesh, "Rim_" + suffix,
                         lambda v: longitudinal * v.co.x > 0 and side * v.co.y > 0, hub, wheel)
        simplify(part, ratios[3])
        if light_rig:
            group_race_materials(part, {"03": "02", "06": "05", "14": "07", "16": "02", "17": "02"})
    bpy.data.objects.remove(wheel_mesh, do_unlink=True)
    bpy.context.view_layer.update()
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.data.validate(clean_customdata=False)
            obj.data.validate_material_indices()
            obj.data.update()
    triangles = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
    print(f"EXPORT {output.name}: {triangles} faces", flush=True)
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", export_animations=False,
                              export_cameras=False, export_lights=False)


if __name__ == "__main__":
    project = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    asset = project / "Luce-Spider.glb"
    if "--race-only" not in sys.argv:
        export_variant(asset, project / "art/cars/luce_spider/body.glb", (0.52, 0.25, 0.45, 0.45))
    export_variant(asset, project / "art/cars/luce_spider/body_race.glb",
                   (0.17, 0.06, 0.12, 0.135), light_rig=True)
