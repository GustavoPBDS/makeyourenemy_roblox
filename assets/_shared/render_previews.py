"""Preview renders for any FrozenForest tree. Camera distances are fitted to the model size.

Run:  blender --background <Tree>.blend --python ../_shared/render_previews.py -- [samples] [width] [height]

Adds a temporary camera, sun and snow ground (never saved, never exported) and writes
<Tree>_front.png, _side.png, _threequarter.png and _trunk.png next to the .blend.
"""
import bpy, math, os, sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.dirname(bpy.data.filepath)
NAME = os.path.splitext(os.path.basename(bpy.data.filepath))[0]
SAMPLES = int(args[0]) if len(args) > 0 else 48
WIDTH = int(args[1]) if len(args) > 1 else 960
HEIGHT = int(args[2]) if len(args) > 2 else 1200

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = WIDTH
scene.render.resolution_y = HEIGHT
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'

# model extents
lo, hi, root_reach = Vector((1e9,) * 3), Vector((-1e9,) * 3), 1.0
for obj in scene.objects:
    if obj.type != 'MESH':
        continue
    for v in obj.data.vertices:
        w = obj.matrix_world @ v.co
        for a in range(3):
            lo[a] = min(lo[a], w[a])
            hi[a] = max(hi[a], w[a])
        if obj.name.endswith("_Bark") and w.z < 0.6:
            root_reach = max(root_reach, math.hypot(w.x, w.y))
height = hi.z
center = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, 0.0))
half_w = max(hi.x - lo.x, hi.y - lo.y) / 2


def node_tree(owner):
    try:
        owner.use_nodes = True
    except Exception:
        pass
    owner.node_tree.nodes.clear()
    return owner.node_tree


world = bpy.data.worlds.new("PreviewWorld")
nt = node_tree(world)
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
s = 900
ground_mesh.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
ground = bpy.data.objects.new("PreviewGround", ground_mesh)
gmat = bpy.data.materials.new("PreviewGround")
gnt = node_tree(gmat)
gb = gnt.nodes.new("ShaderNodeBsdfPrincipled")
gb.inputs["Base Color"].default_value = (0.60, 0.68, 0.80, 1.0)
gb.inputs["Roughness"].default_value = 0.7
gnt.links.new(gb.outputs["BSDF"], gnt.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
ground_mesh.materials.append(gmat)
scene.collection.objects.link(ground)

cam_data = bpy.data.cameras.new("PreviewCam")
cam_data.clip_end = 3000
cam = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def shot(name, position, target, lens):
    cam_data.lens = lens
    cam.location = Vector(position)
    cam.rotation_euler = (Vector(target) - Vector(position)).to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = os.path.join(OUT, "%s_%s.png" % (NAME, name))
    bpy.ops.render.render(write_still=True)
    print("RENDER OK", scene.render.filepath, flush=True)


# distance that fits both the height and the width in a portrait frame (36 mm sensor on the long side)
lens = 70.0
tan_v = 18.0 / lens
tan_h = tan_v * WIDTH / HEIGHT
dist = max(height * 0.58 / tan_v, half_w * 1.12 / tan_h)
mid = Vector((center.x, center.y, height * 0.485))
shot("front", (center.x, center.y - dist, height * 0.43), mid, lens)
shot("side", (center.x + dist, center.y, height * 0.43), mid, lens)
d3 = dist * 0.9 / math.sqrt(2)
shot("threequarter", (center.x - d3, center.y - d3, height * 0.75), (center.x, center.y, height * 0.46), 62)
r = root_reach
shot("trunk", (1.25 * r, -1.75 * r, 0.46 * r), (0.0, 0.0, 0.62 * r), 40)
print("RENDER DONE", NAME)
