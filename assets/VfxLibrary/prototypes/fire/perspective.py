"""Generation 2 fire in perspective: what each way of putting the fire in the game looks like
from the cameras that matter in Roblox.

Run (after make_fire.py):  blender --background --python assets/VfxLibrary/prototypes/fire/perspective.py [-- --frame 3] [-- --zoom]
Writes prototypes/fire/out/perspective_compare.png: a board, 4 rows by 3 columns, at the real size
the fire has on screen. With --zoom: perspective_compare_zoom.png, the same cameras through a long
lens, to judge the forms.

Columns (cameras, 70 degrees of vertical field of view like Roblox's default):
  caster   behind and above the character who threw it: the fire flies AWAY from this camera
  side     a spectator to the side of the flight
  target   in front of the fire, which flies towards this camera
Rows (ways of drawing the same fire, same moment, same size):
  1  generation 1 sheet (fire_comet) on a quad that holds the flight axis and turns around it to
     face the camera: what a particle with Orientation = VelocityParallel does
  2  generation 2 sheets on quads: the side sheet on the same turning quad when the camera sees the
     flight from the side, the back sheet on a camera-facing quad when it looks along the flight
  3  generation 2 as ONE fused 3D mesh per drawing (a "mesh flipbook": 16 meshes swapped 12 times
     a second), with ideal shading (tone by how the surface faces the camera)
  4  generation 2 as real 3D lobes the way Roblox could do it without custom shaders: every lobe a
     flat-colored inner body plus a pale shell that is opaque at its rim and clear at its centre
     (the behaviour of the ForceField material). An approximation to be confirmed in Studio.
The scene is the pale arena floor with a 5-stud block character; the fire is 14 studs ahead of it,
its head about 2.2 studs across. This is a mock-up rendered in Blender, not Roblox.
"""
import json, math, os, sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
LIBRARY = os.path.abspath(os.path.join(HERE, "..", ".."))
FRAME = int(sys.argv[sys.argv.index("--frame") + 1]) if "--frame" in sys.argv else 3
ZOOM = "--zoom" in sys.argv  # same cameras through a long lens: the forms, not the real size on screen
SCALE = 3.0  # studs per lobe unit: a 0.36 head is 2.2 studs across
HEAD = Vector((0.0, 14.0, 3.4))  # world position of the fire's head; it flies towards +Y
FLOOR, SKY, BODY = (0.60, 0.62, 0.67), (0.73, 0.77, 0.82), (0.045, 0.05, 0.075)
SIDE_WINDOW, BACK_WINDOW = (-1.25, 1.25, -0.5, 2.0), (-0.95, 0.95, -0.95, 0.95)
CAMERAS = {
    "caster": (Vector((1.5, -13.0, 8.0)), Vector((0.0, 12.0, 2.6))),
    "side": (Vector((17.0, 11.0, 4.5)), Vector((0.0, 12.5, 3.0))),
    "target": (Vector((-2.0, 31.0, 5.0)), Vector((0.0, 12.0, 3.0))),
}


def emission(name, color, strength=1.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    shader = nodes.new("ShaderNodeEmission")
    shader.inputs["Color"].default_value = (*color, 1)
    shader.inputs["Strength"].default_value = strength
    material.node_tree.links.new(shader.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    return material


def facing_material(name, stops, alpha_stops=None):
    """Emission whose color (and optionally opacity) depends on how the surface faces the camera.
    stops: [(facing 0 = towards the camera .. 1 = edge, (r, g, b))]."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    weight = tree.nodes.new("ShaderNodeLayerWeight")
    weight.inputs["Blend"].default_value = 0.5
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = stops[0][0], (*stops[0][1], 1)
    ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = stops[-1][0], (*stops[-1][1], 1)
    for position, color in stops[1:-1]:
        ramp.color_ramp.elements.new(position).color = (*color, 1)
    glow = tree.nodes.new("ShaderNodeEmission")
    tree.links.new(weight.outputs["Facing"], ramp.inputs["Fac"])
    tree.links.new(ramp.outputs["Color"], glow.inputs["Color"])
    output = tree.nodes.new("ShaderNodeOutputMaterial")
    if alpha_stops is None:
        tree.links.new(glow.outputs[0], output.inputs["Surface"])
    else:
        opacity = tree.nodes.new("ShaderNodeValToRGB")
        opacity.color_ramp.elements[0].position, opacity.color_ramp.elements[0].color = alpha_stops[0], (0, 0, 0, 1)
        opacity.color_ramp.elements[1].position, opacity.color_ramp.elements[1].color = alpha_stops[1], (1, 1, 1, 1)
        clear = tree.nodes.new("ShaderNodeBsdfTransparent")
        mix = tree.nodes.new("ShaderNodeMixShader")
        tree.links.new(weight.outputs["Facing"], opacity.inputs["Fac"])
        tree.links.new(opacity.outputs["Color"], mix.inputs["Fac"])
        tree.links.new(clear.outputs[0], mix.inputs[1])
        tree.links.new(glow.outputs[0], mix.inputs[2])
        tree.links.new(mix.outputs[0], output.inputs["Surface"])
    return material


def sprite_material(name, path):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    image = tree.nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(path)
    image.extension = "CLIP"
    glow = tree.nodes.new("ShaderNodeEmission")
    clear = tree.nodes.new("ShaderNodeBsdfTransparent")
    mix = tree.nodes.new("ShaderNodeMixShader")
    tree.links.new(image.outputs["Color"], glow.inputs["Color"])
    tree.links.new(image.outputs["Alpha"], mix.inputs["Fac"])
    tree.links.new(clear.outputs[0], mix.inputs[1])
    tree.links.new(glow.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], tree.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    return material


def box(name, low, high, material, collection):
    bpy.ops.mesh.primitive_cube_add(size=1, location=[(a + b) / 2 for a, b in zip(low, high)])
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = [b - a for a, b in zip(low, high)]
    obj.data.materials.append(material)
    return obj


def quad(name, centre, right, up, width, height, material, frame, grid=4):
    """A textured quad showing one cell of a flipbook sheet."""
    right, up = right.normalized() * width / 2, up.normalized() * height / 2
    corners = [centre - right - up, centre + right - up, centre + right + up, centre - right + up]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(c) for c in corners], [], [(0, 1, 2, 3)])
    row, column = divmod(frame, grid)
    u0, v1 = column / grid, 1 - row / grid
    uvs = mesh.uv_layers.new(name="UVMap")
    for loop, uv in zip(uvs.data, [(u0, v1 - 1 / grid), (u0 + 1 / grid, v1 - 1 / grid), (u0 + 1 / grid, v1), (u0, v1)]):
        loop.uv = uv
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def lobe_object(name, lobe, material, grow=1.0):
    """One spheroid of the fire: flow axis +y of the lobe space is the flight's wake (world -Y)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1.0)
    obj = bpy.context.active_object
    obj.name = name
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    to_world = lambda v: Vector((v[0], -v[1], v[2]))  # noqa: E731
    axis = to_world(lobe["axis"]).normalized()
    rotation = Vector((0, 0, 1)).rotation_difference(axis).to_matrix().to_4x4()
    obj.matrix_world = Matrix.Translation(HEAD + to_world(lobe["centre"]) * SCALE) @ rotation @ Matrix.Diagonal((lobe["short"] * SCALE * grow, lobe["short"] * SCALE * grow, lobe["long"] * SCALE * grow, 1))
    obj.data.materials.append(material)
    return obj


def fused_object(name, lobes, material):
    """Every lobe of a drawing melted into one surface (voxel remesh + smoothing)."""
    import bmesh
    bm = bmesh.new()
    for lobe in lobes:
        axis = Vector((lobe["axis"][0], -lobe["axis"][1], lobe["axis"][2])).normalized()
        centre = HEAD + Vector((lobe["centre"][0], -lobe["centre"][1], lobe["centre"][2])) * SCALE
        matrix = Matrix.Translation(centre) @ Vector((0, 0, 1)).rotation_difference(axis).to_matrix().to_4x4() @ Matrix.Diagonal((lobe["short"] * SCALE, lobe["short"] * SCALE, lobe["long"] * SCALE, 1))
        bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=1.0, matrix=matrix)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    remesh = obj.modifiers.new("Fuse", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = 0.11
    remesh.use_smooth_shade = True
    smooth = obj.modifiers.new("Melt", "SMOOTH")
    smooth.iterations = 6
    smooth.factor = 0.8
    return obj


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (*SKY, 1)
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.cycles.transparent_max_bounces = 24
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 448, 252
    scene.render.image_settings.file_format = "PNG"

    box("Floor", (-80, -40, -0.5), (80, 120, 0), emission("Floor", FLOOR), scene.collection)
    figure = emission("Figure", BODY)
    for low, high in (((-0.9, -0.5, 0), (-0.1, 0.5, 2)), ((0.1, -0.5, 0), (0.9, 0.5, 2)), ((-1, -0.5, 2), (1, 0.5, 4)), ((-0.6, -0.6, 4), (0.6, 0.6, 5.2)), ((1, -0.4, 3.2), (1.7, 2.2, 4.0))):
        box("Figure", low, high, figure, scene.collection)

    data = json.load(open(os.path.join(OUT, "fire2_lobes.json"), encoding="utf-8"))["frames"][FRAME]
    wake = Vector((0.0, -1.0, 0.0))  # the tail points back at the caster
    ideal = facing_material("Ideal", [(0.0, (0.82, 0.07, 0.03)), (0.14, (0.9, 0.2, 0.03)), (0.32, (1.0, 0.42, 0.02)), (0.6, (1.0, 0.74, 0.07))])
    inner = emission("Inner", (0.86, 0.1, 0.03))
    shell = facing_material("Shell", [(0.0, (1.0, 0.5, 0.03)), (1.0, (1.0, 0.76, 0.08))], alpha_stops=(0.18, 0.62))
    sheets = {
        "gen1": sprite_material("Gen1", os.path.join(LIBRARY, "textures", "fire_comet.png")),
        "side": sprite_material("Side", os.path.join(OUT, "fire2_side.png")),
        "back": sprite_material("Back", os.path.join(OUT, "fire2_back.png")),
    }

    def clear_fire():
        for obj in [o for o in scene.objects if o.name.startswith("Fire")]:
            bpy.data.objects.remove(obj)

    def build(variant, eye):
        clear_fire()
        view = (eye - HEAD).normalized()
        turning_right = wake.cross(view)  # a quad holding the flight axis, turned to face the camera
        along = abs(view.dot(wake))  # 1 = looking straight down the flight
        if variant == "gen1":  # the sheet is 6.4 studs; its head sits low in the frame
            quad("FireQuad", HEAD + wake * 1.6, turning_right, wake, 6.4, 6.4, sheets["gen1"], FRAME)
        elif variant == "sprites":
            if along < 0.75 and turning_right.length > 1e-3:
                width, height = (SIDE_WINDOW[1] - SIDE_WINDOW[0]) * SCALE, (SIDE_WINDOW[3] - SIDE_WINDOW[2]) * SCALE
                quad("FireQuad", HEAD + wake * ((SIDE_WINDOW[2] + SIDE_WINDOW[3]) / 2 * SCALE), turning_right, wake, width, height, sheets["side"], FRAME)
            else:
                up = Vector((0, 0, 1))
                right = up.cross(view) if view.dot(wake) > 0 else view.cross(up) * -1
                size = (BACK_WINDOW[1] - BACK_WINDOW[0]) * SCALE
                quad("FireQuad", HEAD + wake * 1.2, up.cross(view), view.cross(up.cross(view)), size, size, sheets["back"], FRAME)
        else:
            if variant == "fused":
                fused_object("FireFused", [lobe for lobe in data if lobe["kind"] != "chip"], ideal)
            for index, lobe in enumerate(data):
                if lobe["kind"] == "chip":
                    continue
                if variant == "fused":
                    continue
                else:
                    lobe_object(f"FireLobe{index}", lobe, inner, grow=0.86)
                    lobe_object(f"FireShell{index}", lobe, shell)

    camera_data = bpy.data.cameras.new("Camera")
    camera_data.sensor_fit = "VERTICAL"
    camera_data.angle_y = math.radians(24 if ZOOM else 70)
    camera = bpy.data.objects.new("Camera", camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera

    variants, names = ["gen1", "sprites", "fused", "shells"], list(CAMERAS)
    tiles = {}
    for variant in variants:
        for name in names:
            eye, target = CAMERAS[name]
            target = HEAD + Vector((0, -2.0, 0)) if ZOOM else target
            camera.location = eye
            camera.rotation_euler = (target - eye).to_track_quat("-Z", "Y").to_euler()
            build(variant, eye)
            path = os.path.join(OUT, f"_tile_{variant}_{name}.png")
            scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            image = bpy.data.images.load(path)
            width, height = image.size
            pixels = np.empty(width * height * 4, dtype=np.float32)
            image.pixels.foreach_get(pixels)
            tiles[(variant, name)] = pixels.reshape(height, width, 4)[::-1, :, :3]
            bpy.data.images.remove(image)
            os.remove(path)
            print("rendered", variant, name)

    height, width = next(iter(tiles.values())).shape[:2]
    gap = 6
    board = np.ones((len(variants) * (height + gap), len(names) * (width + gap), 3), dtype=np.float32)
    for row, variant in enumerate(variants):
        for column, name in enumerate(names):
            board[row * (height + gap):row * (height + gap) + height, column * (width + gap):column * (width + gap) + width] = tiles[(variant, name)]
    result = bpy.data.images.new("board", board.shape[1], board.shape[0], alpha=False)
    result.pixels.foreach_set(np.dstack([board[::-1], np.ones(board.shape[:2], dtype=np.float32)]).ravel())
    result.filepath_raw = os.path.join(OUT, "perspective_compare_zoom.png" if ZOOM else "perspective_compare.png")
    result.file_format = "PNG"
    result.save()
    print("wrote", os.path.basename(result.filepath_raw), ": rows", variants, "columns", names)


main()
