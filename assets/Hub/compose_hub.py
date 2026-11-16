"""Reference composition of the Central HUB on the real plaza footprint (Make Your Enemy!).

Run:  blender --background --factory-startup --python compose_hub.py -- [samples] [width] [height] [view,view]

Appends the meshes of HubAssets.blend, instances them with hub_layout.py, adds the blockout ground, plaza
paving and the seven paths at their real positions, saves HubComposition.blend and renders
renders/hub_<view>.png. Blender axes: X = Roblox X, Y = -Roblox Z (north up), Z = height.
"""
import math
import os
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hub_lib as hl  # noqa: E402
import hub_layout as layout  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SAMPLES = int(args[0]) if len(args) > 0 else 64
WIDTH = int(args[1]) if len(args) > 1 else 1600
HEIGHT = int(args[2]) if len(args) > 2 else 900
VIEWS = set(args[3].split(",")) if len(args) > 3 else None
ASSETS_BLEND = os.path.join(HERE, "HubAssets.blend")
OUT = os.path.join(HERE, "renders")
os.makedirs(OUT, exist_ok=True)
t0 = time.time()

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---------------------------------------------------------------- asset templates
with bpy.data.libraries.load(ASSETS_BLEND, link=False) as (data_from, data_to):
    data_to.collections = [c for c in data_from.collections if c.startswith("Hub_")]
templates = {}
for col in data_to.collections:
    templates[col.name[4:]] = [o for o in col.objects if o.type == 'MESH']
print("TEMPLATES", sorted(templates))


def group_collection(name):
    col = bpy.data.collections.get(name)
    if not col:
        col = bpy.data.collections.new(name)
        scene.collection.children.link(col)
    return col


def to_blender(x, y, z):
    return Vector((x, -z, y))


PAVING_TOP = {"Sanctuary": 0.5}  # same as GROUND in tools/InstallHubArt.lua; everything else stands on the plaza paving
PLAZA_TOP = 0.4

placed = 0
items, exits = layout.build()
for it in items:
    objects = templates.get(it["asset"])
    if not objects:
        print("MISSING asset", it["asset"])
        continue
    face = math.radians(it["face"])
    position = to_blender(it["x"], it["y"] + PAVING_TOP.get(it["group"], PLAZA_TOP), it["z"])
    if it.get("tag") == "EmblemMount":
        mx, my, mz = layout.EMBLEM_MOUNT
        position += Vector((-my * math.cos(face), -my * math.sin(face), mz)) * it["scale"]
    col = group_collection(it["group"])
    for template in objects:
        obj = bpy.data.objects.new(template.name, template.data)
        obj.location = position
        obj.rotation_euler = (0.0, 0.0, face + math.pi / 2)
        obj.scale = (it["scale"] * it["sx"], it["scale"], it["scale"])
        col.objects.link(obj)
        placed += 1
print("PLACED", placed, "objects from", len(items), "items")

# ---------------------------------------------------------------- ground, paving, paths (blockout footprint)
ground_col = group_collection("Ground")


def simple_material(name, rgb, roughness=0.9):
    return hl.plain_material(name, rgb, roughness)


def byte_color(mesh, rgb):
    """Constant 'Color' attribute so the Workbench vertex-colour view shows the ground too."""
    attr = mesh.color_attributes.new("Color", 'BYTE_COLOR', 'CORNER')
    data = np.ones((len(mesh.loops), 4), dtype=np.float32)
    data[:, :3] = hl.srgb(*rgb)
    attr.data.foreach_set("color", data.ravel())


def cylinder(name, centre, radius, top, thickness, rgb, segments=128):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius, depth=thickness)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = (centre[0], centre[1], top - thickness / 2)
    mesh.materials.append(simple_material(name, rgb))
    byte_color(mesh, rgb)
    ground_col.objects.link(obj)
    return obj


def strip(name, a, b, width, top, rgb):
    a, b = Vector((a[0], a[1], 0.0)), Vector((b[0], b[1], 0.0))
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = (a + b) / 2 + Vector((0, 0, top - 0.5))
    obj.scale = (width, (b - a).length, 1.0)
    obj.rotation_euler = (0.0, 0.0, math.atan2((b - a).y, (b - a).x) - math.pi / 2)
    mesh.materials.append(simple_material(name, rgb))
    byte_color(mesh, rgb)
    ground_col.objects.link(obj)
    return obj


MAP_CENTRE = (0.0, layout.PLAZA_CENTRE[1])  # Roblox (0, 0) in Blender coordinates
cylinder("Ground", MAP_CENTRE, 400.0, 0.1, 4.0, (95, 140, 85))
cylinder("PlazaPaving", (0, 0), layout.PLAZA_RADIUS, PLAZA_TOP, 1.0, (174, 160, 138))
cylinder("SanctuaryPaving", (0, 0), 21.5, PAVING_TOP["Sanctuary"], 1.0, (142, 128, 108))
cylinder("SpawnPad", (0, 0), 6.0, PAVING_TOP["Sanctuary"] + 0.35, 0.4, (170, 170, 176), 48)  # the SpawnLocation, lowered onto the seal
for e in exits:
    a = math.radians(e["angle"])
    start = (50.0 * math.cos(a), 50.0 * math.sin(a))
    far = (320.0 * math.cos(a), 320.0 * math.sin(a))
    strip("Path_" + e["name"], start, far, 18.0 if e.get("main") else 12.0, 0.3, (205, 185, 140))

# ---------------------------------------------------------------- light and camera
scene.world = hl.sky_world("HubWorld", (0.52, 0.64, 0.84), 0.9)
sun_data = bpy.data.lights.new("Sun", 'SUN')
sun_data.energy = 3.6
sun_data.angle = math.radians(4)
sun_data.color = (1.0, 0.92, 0.80)
sun = bpy.data.objects.new("Sun", sun_data)
sun.rotation_euler = (math.radians(55), 0.0, math.radians(-40))
scene.collection.objects.link(sun)
cam_data = bpy.data.cameras.new("Camera")
cam_data.clip_end = 5000
cam = bpy.data.objects.new("Camera", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

scene.render.resolution_x = WIDTH
scene.render.resolution_y = HEIGHT
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.display.shading.light = 'STUDIO'
scene.display.shading.color_type = 'VERTEX'
scene.display.shading.show_shadows = True
scene.display.shading.show_cavity = True

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "HubComposition.blend"))
print("SAVED HubComposition.blend", round(time.time() - t0, 1), "s", flush=True)

# (name, camera position, target, lens, engine)
fire = Vector(layout.polar(layout.PILLAR_RING, 300.0))
fire = Vector((fire.x, -fire.y, 0.0))
SHOTS = [
    ("overview", (-92, -118, 82), (0, 4, 4), 38, 'CYCLES'),
    ("approach_south", (5, -72, 5.2), (0, 0, 7.5), 30, 'CYCLES'),
    ("sanctuary", (-21, -13, 4.6), (7, 9, 7.5), 26, 'CYCLES'),
    ("pillar_detail", (fire.x + 2.0, fire.y - 13.5, 6.2), (fire.x, fire.y, 7.6), 42, 'CYCLES'),
    ("north_gateway", (-3, 22, 5.2), (0, 54, 8), 34, 'CYCLES'),
    ("rim_walk", (44, -30, 5.0), (10, 10, 6), 32, 'CYCLES'),
    ("flat_overview", (-92, -118, 82), (0, 4, 4), 38, 'BLENDER_WORKBENCH'),
    ("flat_sanctuary", (-21, -13, 4.6), (7, 9, 7.5), 26, 'BLENDER_WORKBENCH'),
]
for name, position, target, lens, engine in SHOTS:
    if VIEWS and name not in VIEWS:
        continue
    scene.render.engine = engine
    cam_data.lens = lens
    cam.location = Vector(position)
    cam.rotation_euler = (Vector(target) - Vector(position)).to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = os.path.join(OUT, "hub_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    print("RENDER OK", name, round(time.time() - t0, 1), "s", flush=True)
print("COMPOSE DONE")
