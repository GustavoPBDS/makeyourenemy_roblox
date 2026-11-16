"""Per-asset preview renders of HubAssets.blend (evaluation only; nothing is saved into the .blend).

Run:  blender --background HubAssets.blend --python render_hub_previews.py -- [samples] [size] [Name,Name]

Writes renders/preview_<Asset>.png (three-quarter view, warm sun, neutral ground) for every asset collection
(Hub_<Asset>), or only the named ones.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
HERE = os.path.dirname(bpy.data.filepath)
sys.path.insert(0, HERE)
import hub_lib as hl  # noqa: E402
OUT = os.path.join(HERE, "renders")
SAMPLES = int(args[0]) if len(args) > 0 else 32
SIZE = int(args[1]) if len(args) > 1 else 720
ONLY = set(args[2].split(",")) if len(args) > 2 else None
os.makedirs(OUT, exist_ok=True)

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = SIZE
scene.render.resolution_y = SIZE
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.render.film_transparent = False

scene.world = hl.sky_world("PreviewWorld", (0.55, 0.66, 0.82), 0.8)

sun_data = bpy.data.lights.new("PreviewSun", 'SUN')
sun_data.energy = 3.4
sun_data.angle = math.radians(5)
sun_data.color = (1.0, 0.93, 0.82)
sun = bpy.data.objects.new("PreviewSun", sun_data)
sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
scene.collection.objects.link(sun)

ground_mesh = bpy.data.meshes.new("PreviewGround")
s = 2000
ground_mesh.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
ground = bpy.data.objects.new("PreviewGround", ground_mesh)
ground_mesh.materials.append(hl.plain_material("PreviewGround", (160, 168, 148), 0.9))
scene.collection.objects.link(ground)

cam_data = bpy.data.cameras.new("PreviewCam")
cam_data.clip_end = 5000
cam = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

collections = [c for c in bpy.data.collections if c.name.startswith("Hub_")]
for col in collections:
    name = col.name[4:]
    objects = [o for o in col.objects if o.type == 'MESH']
    if not objects or (ONLY and name not in ONLY):
        continue
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in objects:
        for corner in o.bound_box:
            w = o.matrix_world @ Vector(corner)
            lo, hi = Vector(map(min, lo, w)), Vector(map(max, hi, w))
    if lo.z < -0.01:  # emblems are centred on their mount point: lift them onto the ground for the preview
        for o in objects:
            o.location.z -= lo.z
        hi.z -= lo.z
        lo.z = 0.0
    centre = (lo + hi) / 2
    size = max(hi - lo)
    height = hi.z - lo.z
    flat = height < size * 0.35
    dist = size * (1.25 if flat else 1.55) + 2.0
    if flat:
        position = centre + Vector((-0.5, -0.9, 1.0)).normalized() * dist
    else:
        position = centre + Vector((-0.75, -1.0, 0.45)).normalized() * dist
    cam_data.lens = 50
    cam.location = position
    cam.rotation_euler = (centre - position).to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = os.path.join(OUT, "preview_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    print("RENDER OK", name, flush=True)
print("PREVIEWS DONE")
