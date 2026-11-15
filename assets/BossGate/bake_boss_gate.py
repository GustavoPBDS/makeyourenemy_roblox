"""Bakes the BossGate procedural material to textures and exports the final files.

Run:  blender --background BossGate_geometry.blend --python bake_boss_gate.py
Writes textures/*.png, BossGate.blend, BossGate.glb and BossGate_stats.json next to this file.

Per texture set: BaseColor (colour x baked ambient occlusion), ORM (R occlusion, G roughness, B metallic)
and Normal. Nothing here changes the geometry.
"""
import json
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
TEXTURES = os.path.join(HERE, "textures")

# material name, objects, texture size, darkest value the occlusion may reach
SETS = [
    ("GateStone", ["Architecture"], 2048, 0.16),
    ("GateDoors", ["LeftDoor", "RightDoor"], 2048, 0.14),
    ("GateOrnamentsA", ["Moon", "Constellations", "CentralOrnament", "Lock"], 2048, 0.2),
    ("GateOrnamentsB", ["Dragons", "UpperReliefs", "LowerReliefs_Left", "LowerReliefs_Right"], 2048, 0.2),
    ("GateFrost", ["FrozenVegetation_Left", "FrozenVegetation_Right", "SnowAndIce"], 1024, 0.6),
]
AO_SAMPLES = 48
AO_DISTANCE = 1.2

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
world = bpy.data.worlds.new("BakeWorld")
scene.world = world
try:
    world.light_settings.distance = AO_DISTANCE
except Exception as error:
    print("BAKE ao distance not set:", error)
os.makedirs(TEXTURES, exist_ok=True)


def select(objects):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def uv_area(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    tris = np.empty(len(mesh.loop_triangles) * 3, dtype=np.int32)
    mesh.loop_triangles.foreach_get("loops", tris)
    uv = np.empty(len(mesh.loops) * 2, dtype=np.float32)
    mesh.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)[tris.reshape(-1, 3)]
    a, b = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    return float(np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]).sum() / 2)


def unwrap(objects, margin):
    for o in objects:
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
    select(objects)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=margin)
    bpy.ops.object.mode_set(mode='OBJECT')
    total = sum(uv_area(o) for o in objects)
    if total <= 1.0:
        return total
    # the islands were not packed together: give each object its own square cell
    cells = math.ceil(math.sqrt(len(objects)))
    for index, o in enumerate(objects):
        select([o])
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=margin * cells)
        bpy.ops.object.mode_set(mode='OBJECT')
        uv = np.empty(len(o.data.loops) * 2, dtype=np.float32)
        o.data.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2) / cells + np.array([index % cells, index // cells], dtype=np.float32) / cells
        o.data.uv_layers.active.data.foreach_set("uv", uv.ravel())
    return -sum(uv_area(o) for o in objects)


def pixels(image):
    data = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    return data.reshape(image.size[1], image.size[0], 4)


def save_png(name, rgb, colour):
    """rgb: (h, w, 3) floats. colour=True encodes linear values as sRGB."""
    h, w = rgb.shape[:2]
    rgb = np.clip(rgb, 0.0, 1.0)
    if colour:
        rgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.power(rgb, 1 / 2.4) - 0.055)
    image = bpy.data.images.new(name, w, h, alpha=False)
    image.colorspace_settings.name = 'sRGB' if colour else 'Non-Color'
    data = np.ones((h, w, 4), dtype=np.float32)
    data[:, :, :3] = rgb
    image.pixels.foreach_set(data.ravel())
    image.filepath_raw = os.path.join(TEXTURES, name + ".png")
    image.file_format = 'PNG'
    image.save()
    image.filepath = "//textures/" + name + ".png"
    return image


def final_material(name, base, orm, normal):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = base
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = orm
    split = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex.outputs["Color"], split.inputs[0])
    nt.links.new(split.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(split.outputs[2], bsdf.inputs["Metallic"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = normal
    normal_map = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex.outputs["Color"], normal_map.inputs["Color"])
    nt.links.new(normal_map.outputs[0], bsdf.inputs["Normal"])
    return m


procedural = bpy.data.materials["GateProcedural"]
stats = {"sets": {}, "objects": {}}
finals = {}
for set_name, names, size, floor in SETS:
    objects = [bpy.data.objects[n] for n in names]
    margin = 8.0 / size
    packed = unwrap(objects, margin)
    print(f"BAKE {set_name}: uv area {packed:.3f} ({'shared atlas' if packed > 0 else 'grid cells'})")
    material = procedural.copy()
    material.name = set_name + "_Bake"
    nt = material.node_tree
    target, out = nt.nodes["BAKE"], nt.nodes["OUT"]
    nt.nodes.active = target
    for o in objects:
        o.data.materials.clear()
        o.data.materials.append(material)
    select(objects)
    baked = {}
    for key, source, kind, samples in (("col", "E_COL", 'EMIT', 4), ("mr", "E_MR", 'EMIT', 4),
                                       ("nrm", "BSDF", 'NORMAL', 4), ("ao", "BSDF", 'AO', AO_SAMPLES)):
        image = bpy.data.images.new(f"{set_name}_{key}_raw", size, size, alpha=False, float_buffer=True)
        image.colorspace_settings.name = 'Non-Color'
        target.image = image
        for link in list(out.inputs["Surface"].links):
            nt.links.remove(link)
        nt.links.new(nt.nodes[source].outputs[0], out.inputs["Surface"])
        scene.cycles.samples = samples
        bpy.ops.object.bake(type=kind, margin=3, use_clear=True)
        baked[key] = pixels(image)[:, :, :3].copy()
        bpy.data.images.remove(image)
        print(f"BAKE {set_name}: {key} done")
    ao = baked["ao"][:, :, 0]
    shade = floor + (1 - floor) * np.power(np.clip(ao, 0, 1), 1.4)
    orm = baked["mr"].copy()
    orm[:, :, 0] = ao
    base = save_png(set_name + "_BaseColor", baked["col"] * shade[:, :, None], True)
    orm = save_png(set_name + "_ORM", orm, False)
    normal = save_png(set_name + "_Normal", baked["nrm"], False)
    finals[set_name] = (final_material(set_name, base, orm, normal), objects)
    stats["sets"][set_name] = {"objects": names, "texture_size": size,
                               "textures": [set_name + s + ".png" for s in ("_BaseColor", "_ORM", "_Normal")]}

# every bake is done: only now swap the materials, so the occlusion saw the procedural surfaces
for set_name, (material, objects) in finals.items():
    for o in objects:
        o.data.materials.clear()
        o.data.materials.append(material)
for material in list(bpy.data.materials):
    if material.users == 0:
        bpy.data.materials.remove(material)
bpy.data.worlds.remove(world)

low, high = np.full(3, np.inf), np.full(3, -np.inf)
meshes = [o for o in bpy.data.collections["BossGate"].objects if o.type == 'MESH']
for o in meshes:
    co = np.array([v.co[:] for v in o.data.vertices])
    low, high = np.minimum(low, co.min(axis=0)), np.maximum(high, co.max(axis=0))
    stats["objects"][o.name] = {"triangles": sum(len(p.vertices) - 2 for p in o.data.polygons),
                                "vertices": len(o.data.vertices), "material": o.data.materials[0].name}
stats["total_triangles"] = sum(v["triangles"] for v in stats["objects"].values())
stats["bbox_min"], stats["bbox_max"] = [round(float(v), 3) for v in low], [round(float(v), 3) for v in high]
stats["front"] = "-Y in Blender, +Z in the GLB (Y up)"

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "BossGate.blend"))
select(meshes)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "BossGate.glb"), export_format='GLB', use_selection=True,
                          export_apply=True, export_yup=True, export_vertex_color='NONE')
stats["glb_bytes"] = os.path.getsize(os.path.join(HERE, "BossGate.glb"))
with open(os.path.join(HERE, "BossGate_stats.json"), "w", encoding="utf-8") as handle:
    json.dump(stats, handle, indent=1)
print("BAKE STATS", json.dumps(stats))
print("BAKE DONE")
