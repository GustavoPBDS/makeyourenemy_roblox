"""Generation 2, iteration B in perspective: the 2D impostor against 3D meshes, from the cameras that
matter in Roblox, still and in motion.

Run (after make_keyposes.py):
  blender --background --python assets/VfxLibrary/prototypes/fire/perspective_b.py -- board [--zoom]
  blender --background --python assets/VfxLibrary/prototypes/fire/perspective_b.py -- flight
Writes into prototypes/fire/out/:
  board:   perspective_b.png (real size on screen, 70 degree lens like Roblox) or perspective_b_zoom.png
           4 rows x 4 columns, same moment (drawing 0):
           columns  caster (behind and above the thrower), oblique (behind, to the side), side, target
           rows     1 generation 1 sheet on a quad that holds the flight axis (Orientation = VelocityParallel)
                    2 iteration B IMPOSTOR: a camera-facing quad showing the atlas row of the nearest view
                      angle, turned so the sprite's up follows the wake on screen, head pinned to the head
                    3 iteration B as one fused MESH per drawing (metaballs), colours baked per vertex,
                      the same from every camera: what a MeshPart can carry without a custom shader
                    4 the same mesh with an IDEAL view-dependent shading (needs a shader Roblox does not have)
  flight:  flight_<camera>_<method>_anim.png and flight_<camera>_<method>.png (still strip), the fireball
           flying 56 studs in 12 drawings (12 per second), for camera "caster" and "pass" (a spectator
           beside the path: the view angle sweeps from ~150 to ~25 degrees as it goes by), methods
           "impostor" and "mesh".
The scene is the pale arena floor and a 5-stud block character. A mock-up rendered in Blender, not Roblox.
"""
import json, math, os, sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
LIBRARY = os.path.abspath(os.path.join(HERE, "..", ".."))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["board"]
MODE, ZOOM = ARGS[0], "--zoom" in ARGS
SCALE = 2.2  # studs per lobe unit: the mass is about 3 studs across, its sprite 6.4 studs like generation 1
ANGLES = [0, 45, 90, 135, 180]
FLOOR, SKY, BODY = (0.60, 0.62, 0.67), (0.73, 0.77, 0.82), (0.045, 0.05, 0.075)
FLIGHT = Vector((0.0, 1.0, 0.0))  # the fireball flies towards +Y; its wake points back at the caster
WAKE = -FLIGHT
TO_WORLD = Matrix.Rotation(math.pi, 3, "X")  # lobe space (wake +y) -> world (wake -Y), a proper rotation
HEAD = Vector((0.0, 14.0, 3.4))
RED, YELLOW, DARK, CORE = (0.86, 0.12, 0.05), (1.0, 0.72, 0.06), (0.42, 0.03, 0.03), (0.05, 0.005, 0.01)
CAMERAS = {
    "caster": (Vector((1.5, -13.0, 8.0)), Vector((0.0, 12.0, 2.6))),
    "oblique": (Vector((-10.0, 2.0, 6.0)), Vector((0.0, 13.0, 3.0))),
    "side": (Vector((17.0, 11.0, 4.5)), Vector((0.0, 12.5, 3.0))),
    "target": (Vector((-2.0, 31.0, 5.0)), Vector((0.0, 12.0, 3.0))),
}

DATA = json.load(open(os.path.join(OUT, "fire3_lobes.json"), encoding="utf-8"))
WINDOW = DATA["window"]


# ---------------------------------------------------------------- scene
def emission(name, color):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    shader = nodes.new("ShaderNodeEmission")
    shader.inputs["Color"].default_value = (*color, 1)
    material.node_tree.links.new(shader.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    return material


def sprite_material(name, path):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    image = tree.nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(path, check_existing=True)
    image.extension = "CLIP"
    glow, clear, mix = tree.nodes.new("ShaderNodeEmission"), tree.nodes.new("ShaderNodeBsdfTransparent"), tree.nodes.new("ShaderNodeMixShader")
    tree.links.new(image.outputs["Color"], glow.inputs["Color"])
    tree.links.new(image.outputs["Alpha"], mix.inputs["Fac"])
    tree.links.new(clear.outputs[0], mix.inputs[1])
    tree.links.new(glow.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], tree.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    return material


def vertex_material(name, ideal):
    """Emission from the baked vertex colours; `ideal` also turns the grazing edge yellow and the
    camera-facing centre darker, which needs a per-pixel view-dependent shader."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    attribute = tree.nodes.new("ShaderNodeVertexColor")
    attribute.layer_name = "Col"
    glow = tree.nodes.new("ShaderNodeEmission")
    output = tree.nodes.new("ShaderNodeOutputMaterial")
    if not ideal:
        tree.links.new(attribute.outputs["Color"], glow.inputs["Color"])
    else:
        weight = tree.nodes.new("ShaderNodeLayerWeight")
        weight.inputs["Blend"].default_value = 0.45
        ramp = tree.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.0, (0.55, 0.04, 0.03, 1)
        ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.75, (*YELLOW, 1)
        ramp.color_ramp.elements.new(0.35).color = (*RED, 1)
        mix = tree.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        tree.links.new(weight.outputs["Facing"], ramp.inputs["Fac"])
        tree.links.new(ramp.outputs["Color"], mix.inputs[6])
        tree.links.new(attribute.outputs["Color"], mix.inputs[7])
        tree.links.new(mix.outputs[2], glow.inputs["Color"])
    tree.links.new(glow.outputs[0], output.inputs["Surface"])
    return material


def box(low, high, material):
    bpy.ops.mesh.primitive_cube_add(size=1, location=[(a + b) / 2 for a, b in zip(low, high)])
    obj = bpy.context.active_object
    obj.scale = [b - a for a, b in zip(low, high)]
    obj.data.materials.append(material)


def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (*SKY, 1)
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    scene.cycles.transparent_max_bounces = 16
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 448, 252
    scene.render.image_settings.file_format = "PNG"
    box((-80, -40, -0.5), (80, 140, 0), emission("Floor", FLOOR))
    figure = emission("Figure", BODY)
    for low, high in (((-0.9, -0.5, 0), (-0.1, 0.5, 2)), ((0.1, -0.5, 0), (0.9, 0.5, 2)), ((-1, -0.5, 2), (1, 0.5, 4)), ((-0.6, -0.6, 4), (0.6, 0.6, 5.2)), ((1, -0.4, 3.2), (1.7, 2.2, 4.0))):
        box(low, high, figure)
    camera_data = bpy.data.cameras.new("Camera")
    camera_data.sensor_fit = "VERTICAL"
    camera_data.angle_y = math.radians(24 if ZOOM else 70)
    camera = bpy.data.objects.new("Camera", camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    return scene, camera


def clear_fire():
    for obj in [o for o in bpy.context.scene.objects if o.name.startswith("Fire")]:
        data = obj.data
        bpy.data.objects.remove(obj)
        if data is not None and data.users == 0:
            if isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
            elif isinstance(data, bpy.types.MetaBall):
                bpy.data.metaballs.remove(data)


# ---------------------------------------------------------------- the three ways to draw it
def quad(name, centre, right, up, width, height, material, cell, grid=4):
    right, up = right.normalized() * width / 2, up.normalized() * height / 2
    corners = [centre - right - up, centre + right - up, centre + right + up, centre - right + up]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(c) for c in corners], [], [(0, 1, 2, 3)])
    row, column = divmod(cell, grid)
    u0, v1 = column / grid, 1 - row / grid
    uvs = mesh.uv_layers.new(name="UVMap")
    for loop, uv in zip(uvs.data, [(u0, v1 - 1 / grid), (u0 + 1 / grid, v1 - 1 / grid), (u0 + 1 / grid, v1), (u0, v1)]):
        loop.uv = uv
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def view_angle(head, eye):
    """Degrees between 'towards the viewer' and the wake: 0 = caster behind it, 180 = target in front."""
    towards = (eye - head).normalized()
    return math.degrees(math.acos(max(-1.0, min(1.0, towards.dot(WAKE)))))


def gen1_quad(head, eye, drawing, materials):
    """What a ParticleEmitter with Orientation = VelocityParallel does: the quad keeps the flight axis
    and turns around it to face the camera. The sheet's head sits low in its frame."""
    view = (eye - head).normalized()
    right = WAKE.cross(view)
    if right.length < 1e-3:
        right = Vector((1, 0, 0))
    quad("FireGen1", head + WAKE * 1.6, right, WAKE, 6.4, 6.4, materials["gen1"], drawing % 16)


def impostor(head, eye, drawing, materials, last_up=[Vector((0, 0, 1))]):
    """The proposed technique: nearest atlas row for the view angle (switched with the drawing), a
    camera-facing quad turned so the sprite's up is the wake as seen on screen, head pinned."""
    angle = view_angle(head, eye)
    row = min(range(len(ANGLES)), key=lambda i: abs(ANGLES[i] - angle))
    toward = (eye - head).normalized()
    up = WAKE - toward * WAKE.dot(toward)  # the wake projected on the screen plane
    if up.length < 0.15:  # looking straight along the flight: keep the last turn instead of spinning
        up = last_up[0] - toward * last_up[0].dot(toward)
    up.normalize()
    last_up[0] = up.copy()
    right = up.cross(toward)
    size = (WINDOW[1] - WINDOW[0]) * SCALE
    head_v = (WINDOW[3] - 0) / (WINDOW[3] - WINDOW[2])  # head's position from the top of the cell
    centre = head + up * (head_v - 0.5) * size
    quad("FireImpostor", centre, right, up, size, size, materials[ANGLES[row]], drawing)
    return angle, ANGLES[row]


def fused_mesh(head, drawing, material, lobes_of):
    """One drawing's lobes fused into one mesh with metaballs, coloured per vertex (view-independent):
    red body, yellow on the side that faces the wake (the trailing rim), dark red where a petal spine
    from the focus to a big lobe pierces the surface."""
    lobes = lobes_of[drawing]
    meta = bpy.data.metaballs.new("FireMeta")
    meta.resolution = meta.render_resolution = 0.16
    meta.threshold = 0.6
    for lobe in lobes:
        centre = head + TO_WORLD @ Vector(lobe["centre"]) * SCALE
        axis = (TO_WORLD @ Vector(lobe["axis"])).normalized()
        element = meta.elements.new(type="ELLIPSOID")
        element.co = centre
        element.radius = lobe["short"] * SCALE * 1.62
        element.size_x = element.size_y = 1.0
        element.size_z = lobe["long"] / lobe["short"]
        element.rotation = Vector((0, 0, 1)).rotation_difference(axis)
    obj = bpy.data.objects.new("FireMeta", meta)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    for other in bpy.context.scene.objects:
        other.select_set(other == obj)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.active_object
    obj.name = "FireMesh"
    mesh = obj.data
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    focus = head + TO_WORLD @ Vector((0.0, 0.1, 0.0)) * SCALE
    big = sorted([l for l in lobes if l["kind"] == "lobe"], key=lambda l: -l["short"])[:4]
    spines = []
    for lobe in big:
        centre = head + TO_WORLD @ Vector(lobe["centre"]) * SCALE
        direction = (centre - focus)
        end = centre + direction.normalized() * lobe["short"] * SCALE  # reaches the surface
        spines.append((focus, end, lobe["short"] * SCALE * 0.45))
    colors = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    mesh.calc_normals_split() if hasattr(mesh, "calc_normals_split") else None
    for vertex in mesh.vertices:
        p = obj.matrix_world @ vertex.co
        n = vertex.normal
        color = np.array(RED)
        petal = 0.0
        for a, b, width in spines:
            ab = b - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
            distance = (p - (a + ab * t)).length
            petal = max(petal, math.exp(-(distance / width) ** 2))
        color = color * (1 - petal) + np.array(DARK) * petal
        rim = max(0.0, min(1.0, (n.dot(WAKE) - 0.35) / 0.4))
        color = color * (1 - rim) + np.array(YELLOW) * rim
        colors.data[vertex.index].color = (*color, 1.0)
    mesh.materials.append(material)
    return obj


# ---------------------------------------------------------------- rendering helpers
def render_tile(scene, camera, eye, target, path):
    camera.location = eye
    camera.rotation_euler = (target - eye).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    os.remove(path)
    return pixels.reshape(height, width, 4)[::-1, :, :3]


def save(board, name):
    result = bpy.data.images.new(name, board.shape[1], board.shape[0], alpha=False)
    result.pixels.foreach_set(np.dstack([board[::-1], np.ones(board.shape[:2], dtype=np.float32)]).ravel())
    result.filepath_raw = os.path.join(OUT, name)
    result.file_format = "PNG"
    result.save()
    bpy.data.images.remove(result)


def write_apng(path, frames, seconds):
    sys.path.insert(0, os.path.join(LIBRARY, "lib"))
    import mye_draw as d
    d.write_apng(path, [np.dstack([f, np.ones(f.shape[:2])]) for f in frames], seconds)


def materials_for_scene():
    materials = {"gen1": sprite_material("Gen1", os.path.join(LIBRARY, "textures", "fire_comet.png"))}
    for angle in ANGLES:
        materials[angle] = sprite_material(f"A{angle}", os.path.join(OUT, f"fire3_flight_a{angle}.png"))
    materials["vertex"] = vertex_material("Vertex", ideal=False)
    materials["ideal"] = vertex_material("Ideal", ideal=True)
    return materials


def board():
    scene, camera = setup_scene()
    materials = materials_for_scene()
    frames = DATA["frames"]
    rows, columns = ["gen1", "impostor", "mesh", "ideal"], list(CAMERAS)
    tiles, notes = {}, []
    for row in rows:
        for name in columns:
            eye, target = CAMERAS[name]
            if ZOOM:
                target = HEAD + WAKE * 1.0
            clear_fire()
            if row == "gen1":
                gen1_quad(HEAD, eye, 0, materials)
            elif row == "impostor":
                angle, chosen = impostor(HEAD, eye, 0, materials)
                notes.append(f"{name}: view angle {angle:.0f}, atlas row {chosen}")
            else:
                fused_mesh(HEAD, 0, materials["vertex" if row == "mesh" else "ideal"], frames)
            tiles[(row, name)] = render_tile(scene, camera, eye, target, os.path.join(OUT, f"_tile_{row}_{name}.png"))
            print("rendered", row, name)
    height, width = next(iter(tiles.values())).shape[:2]
    gap = 6
    out = np.ones((len(rows) * (height + gap), len(columns) * (width + gap), 3), dtype=np.float32)
    for r, row in enumerate(rows):
        for c, name in enumerate(columns):
            out[r * (height + gap):r * (height + gap) + height, c * (width + gap):c * (width + gap) + width] = tiles[(row, name)]
    save(out, "perspective_b_zoom.png" if ZOOM else "perspective_b.png")
    print("\n".join(notes))


def flight():
    scene, camera = setup_scene()
    materials = materials_for_scene()
    frames = DATA["frames"]
    cameras = {
        "caster": (Vector((1.5, -9.0, 7.0)), lambda head: head * 0.35 + Vector((0, 8, 2.2)) * 0.65),
        "pass": (Vector((15.0, 30.0, 4.5)), lambda head: head),
    }
    for name, (eye, aim) in cameras.items():
        for method in ("impostor", "mesh"):
            shots, log = [], []
            for step in range(12):
                head = Vector((0.0, 4.0 + step * 4.7, 3.4))  # 56 studs in 12 drawings: about 70 studs per second at 12 drawings per second
                clear_fire()
                if method == "impostor":
                    angle, chosen = impostor(head, eye, step % 12, materials)
                    log.append(f"{angle:.0f}->{chosen}")
                else:
                    fused_mesh(head, step % 12, materials["vertex"], frames)
                shots.append(render_tile(scene, camera, eye, aim(head), os.path.join(OUT, f"_flight_{name}_{method}_{step}.png")))
                print("flight", name, method, step)
            write_apng(os.path.join(OUT, f"flight_{name}_{method}_anim.png"), shots, 1 / 12)
            strip = np.concatenate([s[:, 64:-64] for s in shots[::2]], axis=1)  # 6 of the 12, trimmed
            save(strip, f"flight_{name}_{method}.png")
            if log:
                print(name, "view angle -> atlas row:", " ".join(log))


if MODE == "flight":
    flight()
else:
    board()
