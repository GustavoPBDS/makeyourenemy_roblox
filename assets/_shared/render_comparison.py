"""Side-by-side comparison of the four FrozenForest trees at the same scale.

Run:  blender --background --factory-startup --python render_comparison.py -- [samples] [width_px]

Loads the meshes from each tree's .blend (read-only), lines them up along X and renders an
orthographic front view twice: lit (FrozenForest_comparison.png) and as pure black silhouettes
(FrozenForest_silhouettes.png). The orange block is a 5-stud-tall character for scale.
"""
import bpy, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.dirname(HERE)
TREES = ["ElderTreeA", "ElderTreeB", "ElderTreeC", "AncientTree"]
GAP = 6.0
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SAMPLES = int(args[0]) if len(args) > 0 else 48
RES_X = int(args[1]) if len(args) > 1 else 2400

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def node_tree(owner):
    try:
        owner.use_nodes = True
    except Exception:
        pass
    owner.node_tree.nodes.clear()
    return owner.node_tree


def flat_material(name, color, emission=False):
    mat = bpy.data.materials.new(name)
    nt = node_tree(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if emission:
        sh = nt.nodes.new("ShaderNodeEmission")
        sh.inputs["Color"].default_value = color
        nt.links.new(sh.outputs["Emission"], out.inputs["Surface"])
    else:
        sh = nt.nodes.new("ShaderNodeBsdfPrincipled")
        sh.inputs["Base Color"].default_value = color
        sh.inputs["Roughness"].default_value = 0.7
        nt.links.new(sh.outputs["BSDF"], out.inputs["Surface"])
    return mat


cursor, top, tree_objs = 8.0, 0.0, []
for tree in TREES:
    blend = os.path.join(ASSETS, tree, tree + ".blend")
    with bpy.data.libraries.load(blend, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith(tree + "_")]
    lo_x, hi_x = 1e9, -1e9
    for obj in dst.objects:
        scene.collection.objects.link(obj)
        for v in obj.data.vertices:
            lo_x, hi_x = min(lo_x, v.co.x), max(hi_x, v.co.x)
            top = max(top, v.co.z)
    for obj in dst.objects:
        obj.location.x = cursor - lo_x
        tree_objs.append(obj)
    print("COMPARE", tree, "width %.1f" % (hi_x - lo_x), "objects", len(dst.objects))
    cursor += (hi_x - lo_x) + GAP
total_w = cursor - GAP + 4.0

ref_mesh = bpy.data.meshes.new("ScaleRef")
x0, x1 = 2.0, 4.0
ref_mesh.from_pydata([(x0, -0.5, 0), (x1, -0.5, 0), (x1, 0.5, 0), (x0, 0.5, 0),
                      (x0, -0.5, 5), (x1, -0.5, 5), (x1, 0.5, 5), (x0, 0.5, 5)], [],
                     [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)])
ref_mesh.materials.append(flat_material("ScaleRef", (0.9, 0.35, 0.05, 1.0)))
ref = bpy.data.objects.new("ScaleRef", ref_mesh)
scene.collection.objects.link(ref)

ground_mesh = bpy.data.meshes.new("Ground")
s = 2000
ground_mesh.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
ground_mesh.materials.append(flat_material("Ground", (0.60, 0.68, 0.80, 1.0)))
ground = bpy.data.objects.new("Ground", ground_mesh)
scene.collection.objects.link(ground)

world = bpy.data.worlds.new("World")
wnt = node_tree(world)
bg = wnt.nodes.new("ShaderNodeBackground")
bg.inputs["Color"].default_value = (0.42, 0.56, 0.78, 1.0)
bg.inputs["Strength"].default_value = 0.9
wnt.links.new(bg.outputs["Background"], wnt.nodes.new("ShaderNodeOutputWorld").inputs["Surface"])
scene.world = world

sun_data = bpy.data.lights.new("Sun", 'SUN')
sun_data.energy = 3.6
sun_data.angle = math.radians(6)
sun_data.color = (1.0, 0.95, 0.88)
sun = bpy.data.objects.new("Sun", sun_data)
sun.rotation_euler = (math.radians(52), 0, math.radians(-38))
scene.collection.objects.link(sun)

view_h = top * 1.2
cam_data = bpy.data.cameras.new("Cam")
cam_data.type = 'ORTHO'
cam_data.ortho_scale = total_w
cam_data.clip_end = 3000
cam = bpy.data.objects.new("Cam", cam_data)
cam.location = (total_w / 2, -600, view_h * 0.42)
cam.rotation_euler = (math.radians(90), 0, 0)
scene.collection.objects.link(cam)
scene.camera = cam

scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = RES_X
scene.render.resolution_y = int(RES_X * view_h / total_w)
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'

scene.render.filepath = os.path.join(ASSETS, "FrozenForest_comparison.png")
bpy.ops.render.render(write_still=True)
print("COMPARE OK", scene.render.filepath)

# silhouettes: black shapes on white
black = flat_material("Silhouette", (0, 0, 0, 1), emission=True)
for obj in tree_objs + [ref]:
    obj.data.materials.clear()
    obj.data.materials.append(black)
ground.hide_render = True
sun.hide_render = True
bg.inputs["Color"].default_value = (1, 1, 1, 1)
bg.inputs["Strength"].default_value = 1.0
scene.view_settings.view_transform = 'Standard'
scene.cycles.samples = 8
scene.render.filepath = os.path.join(ASSETS, "FrozenForest_silhouettes.png")
bpy.ops.render.render(write_still=True)
print("COMPARE OK", scene.render.filepath)
print("COMPARE DONE")
