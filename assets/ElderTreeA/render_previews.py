"""Preview renders for ElderTreeA.

Run:  blender --background ElderTreeA.blend --python render_previews.py -- <out_dir> [samples] [width] [height]

Adds a temporary camera, sun and snow ground (never saved, never exported) and writes
ElderTreeA_front.png, _side.png, _threequarter.png and _trunk.png.
"""
import bpy, math, os, sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(args[0]) if args else os.path.dirname(bpy.data.filepath)
SAMPLES = int(args[1]) if len(args) > 1 else 48
WIDTH = int(args[2]) if len(args) > 2 else 960
HEIGHT = int(args[3]) if len(args) > 3 else 1200

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = WIDTH
scene.render.resolution_y = HEIGHT
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'

world = bpy.data.worlds.new("PreviewWorld")
try:
    world.use_nodes = True
except Exception:
    pass
nt = world.node_tree
nt.nodes.clear()
bg = nt.nodes.new("ShaderNodeBackground")
bg.inputs["Color"].default_value = (0.42, 0.56, 0.78, 1.0)
bg.inputs["Strength"].default_value = 0.9
nt.links.new(bg.outputs["Background"], nt.nodes.new("ShaderNodeOutputWorld").inputs["Surface"])
scene.world = world

sun_data = bpy.data.lights.new("PreviewSun", 'SUN')
sun_data.energy = 3.6
sun_data.angle = math.radians(6)
sun_data.color = (1.0, 0.95, 0.88)
sun = bpy.data.objects.new("PreviewSun", sun_data)
sun.rotation_euler = (math.radians(52), 0, math.radians(-38))
scene.collection.objects.link(sun)

ground_mesh = bpy.data.meshes.new("PreviewGround")
s = 400
ground_mesh.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
ground = bpy.data.objects.new("PreviewGround", ground_mesh)
gmat = bpy.data.materials.new("PreviewGround")
try:
    gmat.use_nodes = True
except Exception:
    pass
gnt = gmat.node_tree
gnt.nodes.clear()
gb = gnt.nodes.new("ShaderNodeBsdfPrincipled")
gb.inputs["Base Color"].default_value = (0.60, 0.68, 0.80, 1.0)
gb.inputs["Roughness"].default_value = 0.7
gnt.links.new(gb.outputs["BSDF"], gnt.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
ground_mesh.materials.append(gmat)
scene.collection.objects.link(ground)

cam_data = bpy.data.cameras.new("PreviewCam")
cam = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
cam_data.clip_end = 1000


def shot(name, position, target, lens):
    cam_data.lens = lens
    cam.location = Vector(position)
    cam.rotation_euler = (Vector(target) - Vector(position)).to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = os.path.join(OUT, "ElderTreeA_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    print("RENDER OK", scene.render.filepath)


shot("front", (0, -100, 17), (0, 0, 19.5), 70)
shot("side", (100, 0, 17), (0, 0, 19.5), 70)
shot("threequarter", (-62, -62, 30), (0, 0, 18.5), 62)
shot("trunk", (15, -21, 5.5), (0.5, 0, 7.5), 40)
print("RENDER DONE")
