"""Evaluation renders of the BossGate with neutral white light (no coloured or cinematic lighting).

Run:  blender --background <file>.blend --python render_boss_gate.py -- [views] [samples] [scale] [prefix]
  views   comma list or "all": front,threequarter,side,moon,sword,lock,dragons,vegetation,back
  scale   resolution multiplier (1.0 = full size)
Camera, lights and ground are temporary: nothing is saved to the .blend.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
VIEWS = argv[0] if len(argv) > 0 else "all"
SAMPLES = int(argv[1]) if len(argv) > 1 else 64
SCALE = float(argv[2]) if len(argv) > 2 else 1.0
PREFIX = argv[3] if len(argv) > 3 else "BossGate"

# name: (camera position, target, lens mm, width, height)
SHOTS = {
    "front": ((0.0, -52.0, 9.2), (0.0, 0.0, 8.9), 85, 1100, 1300),
    "threequarter": ((-24.0, -36.0, 12.0), (0.0, 0.0, 8.6), 70, 1100, 1300),
    "side": ((48.0, 0.0, 9.5), (0.0, 0.0, 8.9), 85, 800, 1300),
    "moon": ((0.5, -24.0, 14.6), (0.0, 0.0, 14.5), 95, 1300, 800),
    "sword": ((1.5, -26.0, 9.6), (0.0, 0.0, 9.6), 105, 1000, 1300),
    "lock": ((1.2, -16.0, 6.2), (0.0, 0.0, 6.2), 100, 1200, 1000),
    "dragons": ((0.0, -24.0, 10.4), (0.0, 0.0, 10.0), 85, 1400, 800),
    "vegetation": ((-14.0, -17.0, 5.5), (-5.6, -1.2, 4.3), 70, 1000, 1200),
    "back": ((14.0, 46.0, 11.0), (0.0, 0.0, 8.8), 80, 1100, 1300),
}

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
try:
    scene.cycles.use_denoising = True
except Exception:
    pass
scene.view_settings.view_transform = 'Standard'  # true material colours, no filmic shift
scene.view_settings.look = 'None'
scene.render.film_transparent = False

world = bpy.data.worlds.new("NeutralWorld")
world.use_nodes = True
world.node_tree.nodes.clear()
background = world.node_tree.nodes.new("ShaderNodeBackground")
world_out = world.node_tree.nodes.new("ShaderNodeOutputWorld")
world.node_tree.links.new(background.outputs[0], world_out.inputs["Surface"])
background.inputs["Color"].default_value = (0.78, 0.78, 0.78, 1.0)
background.inputs["Strength"].default_value = 0.85
scene.world = world

sun_data = bpy.data.lights.new("NeutralSun", 'SUN')
sun_data.energy = 2.6
sun_data.color = (1.0, 1.0, 1.0)
sun_data.angle = math.radians(6)
sun = bpy.data.objects.new("NeutralSun", sun_data)
scene.collection.objects.link(sun)
sun.rotation_euler = (math.radians(58), 0.0, math.radians(-32))  # from the upper front-left, raking across the reliefs

ground_mesh = bpy.data.meshes.new("PreviewGround")
ground_mesh.from_pydata([(-200, -200, 0), (200, -200, 0), (200, 200, 0), (-200, 200, 0)], [], [(0, 1, 2, 3)])
ground = bpy.data.objects.new("PreviewGround", ground_mesh)
ground_mat = bpy.data.materials.new("PreviewSnow")
ground_mat.use_nodes = True
ground_mat.node_tree.nodes.clear()
bsdf = ground_mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
ground_out = ground_mat.node_tree.nodes.new("ShaderNodeOutputMaterial")
ground_mat.node_tree.links.new(bsdf.outputs[0], ground_out.inputs["Surface"])
bsdf.inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1.0)
bsdf.inputs["Roughness"].default_value = 0.9
ground_mesh.materials.append(ground_mat)
scene.collection.objects.link(ground)

camera_data = bpy.data.cameras.new("PreviewCamera")
camera = bpy.data.objects.new("PreviewCamera", camera_data)
scene.collection.objects.link(camera)
scene.camera = camera

names = list(SHOTS) if VIEWS == "all" else VIEWS.split(",")
for name in names:
    position, target, lens, width, height = SHOTS[name]
    camera.location = position
    direction = Vector(target) - Vector(position)
    camera.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    camera_data.lens = lens
    scene.render.resolution_x = int(width * SCALE)
    scene.render.resolution_y = int(height * SCALE)
    scene.render.resolution_percentage = 100
    scene.render.filepath = os.path.join(HERE, f"{PREFIX}_{name}.png")
    bpy.ops.render.render(write_still=True)
    print(f"RENDER DONE {name}")
