"""Optional VFX meshes for the Fireball: solid, irregular shapes that sit under the particles.

Run:  blender --background --python assets/Fireball/generate_meshes.py

Writes, next to this file:
  FireballVfx.blend / FireballVfx.glb   three objects: Shell, Ring, Spikes
  reference/meshes.png                  preview render
  FireballVfx_stats.json                triangle counts

The game runs without them (src/client/Vfx/Library.mesh returns nil). Imported into
ReplicatedStorage.Assets.Vfx.Fireball they are picked up by src/client/Vfx/Looks/Fireball.luau:
  Shell   body of the flying sphere, about 1 unit in radius. Its tongues of flame point to
          Blender -Y, which arrives in Roblox as +Z: behind a part that looks along its flight.
  Ring    shock wave, flat on the XY plane (Roblox XZ), radius about 1.
  Spikes  tongues of fire thrown out of an impact, towards Blender +Y (Roblox -Z, the part's front).
Everything is modelled in its final axes with no object rotation, so the import needs no fixing.
Sizes do not matter: the look scales each mesh to the size it needs.
"""
import json, math, os, random
import bpy
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
random.seed(11)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def add_object(name, vertices, faces, color):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in vertices], [], faces)
    mesh.update()
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    material = bpy.data.materials.new(name + "_Mat")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    shader = nodes.new("ShaderNodeBsdfPrincipled")  # lit, so the preview shows the form, not just the outline
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = 0.7
    shader.inputs["Emission Color"].default_value = (*color, 1.0)
    shader.inputs["Emission Strength"].default_value = 0.35
    output = nodes.new("ShaderNodeOutputMaterial")
    material.node_tree.links.new(shader.outputs["BSDF"], output.inputs["Surface"])
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def icosphere(subdivisions):
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    vertices = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return vertices, faces


def shell():
    """A ball of fire in flight: rough at the front, drawn out into tongues behind (-Y)."""
    vertices, faces = icosphere(4)
    back = Vector((0, -1, 0))
    tongues = []
    for _ in range(9):
        around, lean = random.uniform(0, 2 * math.pi), random.uniform(0.25, 1.15)
        direction = Vector((math.sin(lean) * math.cos(around), -math.cos(lean), math.sin(lean) * math.sin(around)))
        tongues.append((direction, random.uniform(0.7, 1.5), random.uniform(0.2, 0.3)))
    out = []
    for vertex in vertices:
        direction = vertex.normalized()
        rough = noise.noise(direction * 2.3) * 0.16 + noise.noise(direction * 5.5) * 0.06
        pull = 0.0
        for tongue, length, width in tongues:
            pull = max(pull, length * math.exp(-((direction.angle(tongue) / width) ** 2)))
        swept = max(0.0, direction.dot(back)) ** 2 * 0.35  # the whole back half trails a little
        out.append(direction * (0.82 + rough) + back * (pull + swept) + direction * pull * 0.12)
    return out, faces


def ring(segments=72):
    """Shock wave: a thin band with a clean inner lip and flame-like licks on the outside."""
    vertices, faces = [], []
    for index in range(segments):
        angle = index / segments * 2 * math.pi
        wave = noise.noise(Vector((math.cos(angle) * 2.2, math.sin(angle) * 2.2, 3.0)))
        lick = max(0.0, noise.noise(Vector((math.cos(angle) * 5.0, math.sin(angle) * 5.0, 9.0)))) ** 1.5
        inner, outer = 0.8 + wave * 0.03, 0.93 + wave * 0.04 + lick * 0.5
        middle = inner + (outer - inner) * 0.3
        cos, sin = math.cos(angle), math.sin(angle)
        vertices += [Vector((inner * cos, inner * sin, 0)), Vector((middle * cos, middle * sin, 0.035)), Vector((outer * cos, outer * sin, 0)), Vector((middle * cos, middle * sin, -0.035))]
    for index in range(segments):
        a, b = index * 4, ((index + 1) % segments) * 4
        for corner in range(4):
            faces.append([a + corner, b + corner, b + (corner + 1) % 4, a + (corner + 1) % 4])
    return vertices, faces


def spikes(count=12, sides=5):
    """Tongues of fire leaving an impact: out of the surface (+Y) and to the sides."""
    vertices, faces = [], []
    for index in range(count):
        around = index / count * 2 * math.pi + random.uniform(-0.2, 0.2)
        lift = random.uniform(0.25, 1.25)  # radians above the surface
        axis = Vector((math.cos(lift) * math.cos(around), math.sin(lift), math.cos(lift) * math.sin(around)))
        length, girth = random.uniform(0.65, 1.0), random.uniform(0.11, 0.17)
        side = axis.cross(Vector((0, 1, 0)))
        side = side.normalized() if side.length > 1e-3 else Vector((1, 0, 0))
        up = side.cross(axis).normalized()
        bend = up * random.uniform(-0.12, 0.2)
        start = len(vertices)
        profile = [(0.0, 0.35), (0.22, 1.0), (0.55, 0.7), (0.82, 0.3)]
        for t, width in profile:
            centre = axis * (length * t) + bend * t * t
            for corner in range(sides):
                turn = corner / sides * 2 * math.pi
                vertices.append(centre + (side * math.cos(turn) + up * math.sin(turn)) * girth * width)
        vertices.append(axis * length + bend)  # tip
        tip = len(vertices) - 1
        vertices.append(Vector((0, 0, 0)))  # base cap centre
        base = len(vertices) - 1
        for level in range(len(profile) - 1):
            for corner in range(sides):
                a = start + level * sides + corner
                b = start + level * sides + (corner + 1) % sides
                faces.append([a, b, b + sides, a + sides])
        last = start + (len(profile) - 1) * sides
        for corner in range(sides):
            faces.append([last + corner, last + (corner + 1) % sides, tip])
            faces.append([start + (corner + 1) % sides, start + corner, base])
    return vertices, faces


def triangles(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def render(objects, path):
    scene = bpy.context.scene
    world = bpy.data.worlds.new("Dark")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.012, 0.014, 0.022, 1.0)
    scene.world = world
    for index, obj in enumerate(objects):  # side by side, only for the picture
        obj.location = Vector(((index - 1) * 3.4, 0, 0))
    objects[0].rotation_euler = (0, 0, math.radians(-90))  # flying to the right, tongues to the left
    objects[1].rotation_euler = (math.radians(62), 0, 0)
    objects[2].rotation_euler = (math.radians(-25), 0, math.radians(20))
    sun_data = bpy.data.lights.new("Key", "SUN")
    sun_data.energy = 3.0
    sun = bpy.data.objects.new("Key", sun_data)
    sun.rotation_euler = (math.radians(50), 0, math.radians(35))
    scene.collection.objects.link(sun)
    scene.view_settings.view_transform = "Standard"
    camera_data = bpy.data.cameras.new("Preview")
    camera_data.lens = 60
    camera = bpy.data.objects.new("Preview", camera_data)
    camera.location = Vector((0.6, -17.0, 3.0))
    camera.rotation_euler = (Vector((-0.5, 0, -0.1)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1500, 560
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    scene.collection.objects.unlink(camera)
    bpy.data.objects.remove(sun)
    for obj in objects:
        obj.location = Vector((0, 0, 0))
        obj.rotation_euler = (0, 0, 0)


def main():
    clear_scene()
    objects = [
        add_object("Shell", *shell(), (1.0, 0.45, 0.12)),
        add_object("Ring", *ring(), (1.0, 0.7, 0.3)),
        add_object("Spikes", *spikes(), (1.0, 0.5, 0.15)),
    ]
    stats = {obj.name: {"triangles": triangles(obj), "vertices": len(obj.data.vertices)} for obj in objects}
    os.makedirs(os.path.join(HERE, "reference"), exist_ok=True)
    render(objects, os.path.join(HERE, "reference", "meshes.png"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "FireballVfx.blend"))
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "FireballVfx.glb"), export_format="GLB", export_apply=True, export_yup=True)
    with open(os.path.join(HERE, "FireballVfx_stats.json"), "w", encoding="utf-8") as handle:
        json.dump(stats, handle, indent=2)
    print("stats", stats)


main()
