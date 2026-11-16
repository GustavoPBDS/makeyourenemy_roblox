"""FireballCast: the throwing animation of the Fireball, for R15 characters.

Run:  blender --background --python assets/Fireball/animation/generate_animation.py

This file is the source of the animation. It writes:
  tools/animations/BuildFireballCast.lua     Command Bar script that builds the KeyframeSequence in Studio
                                             (editable in the Animation Editor, publishable from there)
  assets/Fireball/reference/animation_keys_side.png / _front.png / _back.png   every key pose on a block R15
  assets/Fireball/reference/animation_strip.png                    the motion at even time steps
To change the animation: edit KEYS below, run this again, look at the pictures, then run the
generated Lua in Studio (docs/ART_PIPELINE.md). Or edit the built KeyframeSequence in the
Animation Editor; then this file no longer describes it, so say so in the docs.

Only the upper body is animated (UpperTorso, Head, both arms): the legs keep whatever the
character is doing, so the skill can be cast while running or jumping.

Poses are written with meaning, not raw angles (degrees):
  torso(turn, lean, side)      turn +left / -right, lean +forward, side +tilt to the right
  head(turn, nod)              relative to the torso; nod +down
  arm(elev, swing, twist)      elev: 0 hanging, 90 level, 180 overhead
                               swing: with the arm raised, +forward / -backward
                               twist: turns the forearm up (90 = forearm vertical when the elbow is bent)
  elbow(flex), wrist(flex)     0 straight
Roblox axes: X right, Y up, -Z forward. A pose is the Motor6D.Transform of the joint that
moves that part; R15 joints have no rotation of their own, so the axes are the character's.

MARKERS must match the game: "Release" is the moment the server throws the sphere
(Abilities.Fireball.castTime). This script checks it against src/shared/Config/Abilities.luau.
"""
import math, os, re
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
NAME = "FireballCast"
LUA_OUT = os.path.join(ROOT, "tools", "animations", "BuildFireballCast.lua")
REFERENCE = os.path.join(ROOT, "assets", "Fireball", "reference")


# ---------------------------------------------------------------- rotations (Roblox convention)
def rx(a):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def ry(a):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rz(a):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def torso(turn, lean=0, side=0):
    return ry(turn) @ rx(-lean) @ rz(-side)


def head(turn, nod=0):
    return ry(turn) @ rx(-nod)


def right_arm(elev, swing=0, twist=0):
    return ry(swing) @ rz(elev) @ ry(-twist)


def left_arm(elev, swing=0, twist=0):
    return ry(-swing) @ rz(-elev) @ ry(twist)


def bend(flex):
    return rx(flex)


# ---------------------------------------------------------------- the animation
# time (s), name, easing towards the NEXT key (style, direction), poses
def key(time, name, easing, body, look, right, right_elbow, right_wrist, left, left_elbow):
    return {
        "time": time, "name": name, "easing": easing,
        "poses": {
            "UpperTorso": torso(*body), "Head": head(*look),
            "RightUpperArm": right_arm(*right), "RightLowerArm": bend(right_elbow), "RightHand": bend(right_wrist),
            "LeftUpperArm": left_arm(*left), "LeftLowerArm": bend(left_elbow),
        },
    }


REST = dict(body=(0, 0, 0), look=(0, 0), right=(12, 20, 0), right_elbow=15, right_wrist=0, left=(10, 10, 0), left_elbow=15)
KEYS = [
    key(0.00, "Start", ("Cubic", "Out"), **REST),
    # Preparation: the hand comes up in front, palm open, as the fire kindles; the body starts to turn away.
    key(0.10, "Prepare", ("Cubic", "InOut"), body=(-12, -3, 0), look=(10, 0), right=(50, 35, 40), right_elbow=85, right_wrist=-10, left=(30, 50, 0), left_elbow=30),
    # Charge: arm cocked beside the head with the fire in the palm, chest open, weight back; the other arm points at the target.
    key(0.26, "Charge", ("Cubic", "InOut"), body=(-30, -6, -4), look=(26, 0), right=(88, -22, 105), right_elbow=105, right_wrist=-15, left=(62, 70, 10), left_elbow=18),
    # A little deeper: the wind-up settles instead of stopping dead, which is what gives the throw weight.
    key(0.36, "ChargePeak", ("Cubic", "In"), body=(-36, -8, -5), look=(32, -2), right=(92, -30, 115), right_elbow=112, right_wrist=-20, left=(66, 74, 10), left_elbow=12),
    # Whip: the body leads and the arm lags. The chest is already square while the forearm is still laid back.
    key(0.41, "Whip", ("Linear", "Out"), body=(-5, 6, 0), look=(4, 0), right=(95, 25, 125), right_elbow=100, right_wrist=-25, left=(40, 30, 0), left_elbow=50),
    # Release: arm straight at the target, shoulder through, the other arm pulled into the body.
    key(0.45, "Release", ("Cubic", "Out"), body=(22, 14, 3), look=(-18, -8), right=(92, 70, 35), right_elbow=22, right_wrist=5, left=(22, -5, 0), left_elbow=75),
    # Follow-through: the hand keeps going, down and across; the body is carried round by its own momentum.
    key(0.52, "FollowThrough", ("Cubic", "InOut"), body=(36, 20, 5), look=(-30, -12), right=(58, 104, 10), right_elbow=14, right_wrist=30, left=(20, -22, 0), left_elbow=85),
    key(0.66, "Settle", ("Cubic", "InOut"), body=(24, 12, 3), look=(-20, -7), right=(34, 96, 0), right_elbow=24, right_wrist=10, left=(14, -6, 0), left_elbow=55),
    key(0.95, "End", ("Cubic", "Out"), **REST),
]
MARKERS = {"Charge": 0.10, "Release": 0.45}  # marker name -> time of an existing key

# R15 joint tree. Parts with a pose of their own are animated; the others only carry the chain.
PARENT = {
    "LowerTorso": "HumanoidRootPart", "UpperTorso": "LowerTorso", "Head": "UpperTorso",
    "RightUpperArm": "UpperTorso", "RightLowerArm": "RightUpperArm", "RightHand": "RightLowerArm",
    "LeftUpperArm": "UpperTorso", "LeftLowerArm": "LeftUpperArm", "LeftHand": "LeftLowerArm",
    "RightUpperLeg": "LowerTorso", "RightLowerLeg": "RightUpperLeg", "RightFoot": "RightLowerLeg",
    "LeftUpperLeg": "LowerTorso", "LeftLowerLeg": "LeftUpperLeg", "LeftFoot": "LeftLowerLeg",
}


# ---------------------------------------------------------------- Studio script
def lua_cframe(matrix):
    return "CFrame.new(0, 0, 0, " + ", ".join(f"{value:.5f}".rstrip("0").rstrip(".") if abs(value) > 5e-6 else "0" for value in matrix.flatten()) + ")"


def chain(part):
    names = [part]
    while names[-1] in PARENT:
        names.append(PARENT[names[-1]])
    return list(reversed(names))


def write_lua():
    animated = sorted(KEYS[0]["poses"])
    paths = sorted({tuple(chain(part)) for part in animated})
    lines = [
        f"-- {NAME}: builds the KeyframeSequence of the Fireball throw (R15) in Studio.",
        "-- GENERATED by assets/Fireball/animation/generate_animation.py. Do not edit by hand:",
        "-- change the source, run it again, and run this again.",
        "--",
        "-- HOW TO USE (Studio, Edit mode, not during Play): paste this whole file in the Command Bar.",
        f"--   1. It (re)creates ReplicatedStorage.Assets.Animations.{NAME}. With that in place the",
        "--      animation already plays in a Studio play test (preview before publishing).",
        "--   2. If an R15 rig is selected when you run it, a copy also goes into the rig's AnimSaves,",
        "--      so the Animation Editor can open, edit and publish it.",
        "-- Publishing and wiring the id: docs/ART_PIPELINE.md.",
        "-- It only creates those two instances. It touches nothing else in the place.",
        'local ReplicatedStorage = game:GetService("ReplicatedStorage")',
        'local Selection = game:GetService("Selection")',
        "",
        f'local NAME = "{NAME}"',
        "",
        "local function pose(name, parent, cframe, style, direction)",
        '	local instance = Instance.new("Pose")',
        "	instance.Name = name",
        "	instance.Weight = if cframe then 1 else 0 -- 0: only carries the chain, moves nothing",
        "	if cframe then",
        "		instance.CFrame = cframe",
        "		local ok = pcall(function()",
        '			instance.EasingStyle = Enum.PoseEasingStyle[if style == "Cubic" then "CubicV2" else style]',
        "		end)",
        "		if not ok then",
        "			instance.EasingStyle = Enum.PoseEasingStyle[style]",
        "		end",
        "		instance.EasingDirection = Enum.PoseEasingDirection[direction]",
        "	end",
        '	if parent:IsA("Keyframe") then',
        "		parent:AddPose(instance)",
        "	else",
        "		parent:AddSubPose(instance)",
        "	end",
        "	return instance",
        "end",
        "",
        'local sequence = Instance.new("KeyframeSequence")',
        "sequence.Name = NAME",
        "sequence.Loop = false",
        "sequence.Priority = Enum.AnimationPriority.Action",
        "",
        "local function keyframe(time, name, style, direction, cframes, markers)",
        '	local frame = Instance.new("Keyframe")',
        "	frame.Name = name",
        "	frame.Time = time",
        "	local made = {}",
    ]
    lines.append("	for _, path in {")
    for path in paths:
        lines.append("		{ " + ", ".join(f'"{name}"' for name in path) + " },")
    lines += [
        "	} do",
        "		local parent = frame",
        "		for depth, part in path do",
        '			local id = table.concat(path, "/", 1, depth)',
        "			made[id] = made[id] or pose(part, parent, cframes[part], style, direction)",
        "			parent = made[id]",
        "		end",
        "	end",
        "	for _, markerName in markers do",
        '		local marker = Instance.new("KeyframeMarker")',
        "		marker.Name = markerName",
        "		frame:AddMarker(marker)",
        "	end",
        "	sequence:AddKeyframe(frame)",
        "end",
        "",
    ]
    for item in KEYS:
        markers = ", ".join(f'"{name}"' for name, time in MARKERS.items() if abs(time - item["time"]) < 1e-6)
        lines.append(f'keyframe({item["time"]}, "{item["name"]}", "{item["easing"][0]}", "{item["easing"][1]}", {{')
        for part in animated:
            lines.append(f"	{part} = {lua_cframe(item['poses'][part])},")
        lines.append(f"}}, {{ {markers} }})" if markers else "}, {})")
        lines.append("")
    lines += [
        'local assets = ReplicatedStorage:FindFirstChild("Assets") or Instance.new("Folder")',
        'assets.Name = "Assets"',
        "assets.Parent = ReplicatedStorage",
        'local animations = assets:FindFirstChild("Animations") or Instance.new("Folder")',
        'animations.Name = "Animations"',
        "animations.Parent = assets",
        "local previous = animations:FindFirstChild(NAME)",
        "if previous then",
        "	previous:Destroy()",
        "end",
        "sequence.Parent = animations",
        "",
        "local rig = Selection:Get()[1]",
        'if rig and rig:IsA("Model") and rig:FindFirstChildOfClass("Humanoid") and rig:FindFirstChild("UpperTorso") then',
        '	local saves = rig:FindFirstChild("AnimSaves") or Instance.new("Model")',
        '	saves.Name = "AnimSaves"',
        "	saves.Parent = rig",
        "	local old = saves:FindFirstChild(NAME)",
        "	if old then",
        "		old:Destroy()",
        "	end",
        "	sequence:Clone().Parent = saves",
        '	print(NAME .. ": built in ReplicatedStorage.Assets.Animations and in " .. rig:GetFullName() .. ".AnimSaves")',
        "else",
        '	print(NAME .. ": built in ReplicatedStorage.Assets.Animations (select an R15 rig and run again to edit it in the Animation Editor)")',
        "end",
        "",
    ]
    os.makedirs(os.path.dirname(LUA_OUT), exist_ok=True)
    with open(LUA_OUT, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines))
    print("wrote", os.path.relpath(LUA_OUT, ROOT))


def check_markers():
    source = open(os.path.join(ROOT, "src", "shared", "Config", "Abilities.luau"), encoding="utf-8").read()
    block = source[source.index("Fireball = {"):]
    cast_time = float(re.search(r"castTime = ([0-9.]+)", block).group(1))
    assert abs(cast_time - MARKERS["Release"]) < 1e-6, f"Release marker ({MARKERS['Release']}) differs from Abilities.Fireball.castTime ({cast_time})"
    key_times = [item["time"] for item in KEYS]
    for name, time in MARKERS.items():
        assert any(abs(time - t) < 1e-6 for t in key_times), f"marker {name} is not on a key"
    print("markers ok: Release =", cast_time)


# ---------------------------------------------------------------- preview on a block R15
# part: (pivot relative to the parent's pivot, box min, box max) in studs, Roblox axes, at rest.
RIG = {
    "LowerTorso": ((0, -0.8, 0), (-1, -0.2, -0.5), (1, 0.2, 0.5)),
    "UpperTorso": ((0, 0.2, 0), (-1, 0, -0.5), (1, 1.6, 0.5)),
    "Head": ((0, 1.6, 0), (-0.6, 0.05, -0.6), (0.6, 1.25, 0.6)),
    "RightUpperArm": ((1.0, 1.35, 0), (0.05, -1.0, -0.45), (0.95, 0.2, 0.45)),
    "RightLowerArm": ((0.5, -1.0, 0), (-0.42, -1.2, -0.42), (0.42, 0, 0.42)),
    "RightHand": ((0, -1.2, 0), (-0.42, -0.35, -0.42), (0.42, 0, 0.42)),
    "LeftUpperArm": ((-1.0, 1.35, 0), (-0.95, -1.0, -0.45), (-0.05, 0.2, 0.45)),
    "LeftLowerArm": ((-0.5, -1.0, 0), (-0.42, -1.2, -0.42), (0.42, 0, 0.42)),
    "LeftHand": ((0, -1.2, 0), (-0.42, -0.35, -0.42), (0.42, 0, 0.42)),
    "RightUpperLeg": ((0.5, -0.2, 0), (-0.45, -1.0, -0.45), (0.45, 0, 0.45)),
    "RightLowerLeg": ((0, -1.0, 0), (-0.42, -0.8, -0.42), (0.42, 0, 0.42)),
    "RightFoot": ((0, -0.8, 0), (-0.42, -0.2, -0.75), (0.42, 0, 0.42)),
    "LeftUpperLeg": ((-0.5, -0.2, 0), (-0.45, -1.0, -0.45), (0.45, 0, 0.45)),
    "LeftLowerLeg": ((0, -1.0, 0), (-0.42, -0.8, -0.42), (0.42, 0, 0.42)),
    "LeftFoot": ((0, -0.8, 0), (-0.42, -0.2, -0.75), (0.42, 0, 0.42)),
}
ORDER = ["LowerTorso", "UpperTorso", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"]
PALM = (0, -0.5, 0)  # in the hand's frame


def ease(style, direction, t):
    if style == "Linear":
        return t
    if direction == "In":
        return t**3
    if direction == "Out":
        return 1 - (1 - t) ** 3
    return 4 * t**3 if t < 0.5 else 1 - (-2 * t + 2) ** 3 / 2


def poses_at(time):
    """Pose matrices at any time, interpolated the way the Animator does (per key easing)."""
    from mathutils import Matrix
    if time <= KEYS[0]["time"]:
        return KEYS[0]["poses"]
    for a, b in zip(KEYS, KEYS[1:]):
        if time <= b["time"]:
            k = ease(a["easing"][0], a["easing"][1], (time - a["time"]) / (b["time"] - a["time"]))
            out = {}
            for part in a["poses"]:
                qa = Matrix(a["poses"][part].tolist()).to_quaternion()
                qb = Matrix(b["poses"][part].tolist()).to_quaternion()
                out[part] = np.array(qa.slerp(qb, k).to_matrix())
            return out
    return KEYS[-1]["poses"]


def solve(poses):
    """World rotation and pivot of every part (HumanoidRootPart at the origin)."""
    world = {"HumanoidRootPart": (np.eye(3), np.zeros(3))}
    for part in ORDER:
        parent_rotation, parent_pivot = world[PARENT[part]]
        pivot = parent_pivot + parent_rotation @ np.array(RIG[part][0])
        world[part] = (parent_rotation @ poses.get(part, np.eye(3)), pivot)
    return world


def to_blender(point):
    return (point[0], -point[2], point[1])  # Roblox (x, y, z) -> Blender (x, -z, y)


def render_previews():
    import bpy
    from mathutils import Vector

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    def material(name, color, glow=0.0):
        item = bpy.data.materials.new(name)
        item.use_nodes = True
        shader = item.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*color, 1)
        shader.inputs["Roughness"].default_value = 0.8
        if glow:
            shader.inputs["Emission Color"].default_value = (*color, 1)
            shader.inputs["Emission Strength"].default_value = glow
        return item

    materials = {
        "body": material("Body", (0.55, 0.58, 0.66)),
        "throwing": material("ThrowingArm", (0.95, 0.55, 0.2)),
        "other": material("OtherArm", (0.35, 0.5, 0.8)),
        "head": material("Head", (0.85, 0.8, 0.7)),
        "fire": material("Fire", (1.0, 0.45, 0.08), 6.0),
        "floor": material("Floor", (0.1, 0.11, 0.14)),
    }

    def material_of(part):
        if part.startswith("Right") and ("Arm" in part or "Hand" in part):
            return materials["throwing"]
        if part.startswith("Left") and ("Arm" in part or "Hand" in part):
            return materials["other"]
        return materials["head"] if part == "Head" else materials["body"]

    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]

    def add_figure(poses, offset, orb, collection):
        world = solve(poses)
        for part in ORDER:
            rotation, pivot = world[part]
            low, high = RIG[part][1], RIG[part][2]
            corners = [pivot + rotation @ np.array((x, y, z)) + offset for x in (low[0], high[0]) for y in (low[1], high[1]) for z in (low[2], high[2])]
            mesh = bpy.data.meshes.new(part)
            mesh.from_pydata([to_blender(c) for c in corners], [], faces)
            mesh.materials.append(material_of(part))
            collection.objects.link(bpy.data.objects.new(part, mesh))
        if orb > 0:
            rotation, pivot = world["RightHand"]
            centre = pivot + rotation @ np.array(PALM) + offset
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=orb, location=to_blender(centre))
            ball = bpy.context.active_object
            ball.data.materials.append(materials["fire"])

    def orb_size(time):  # the fire in the palm: grows during the cast, gone after the release
        release = MARKERS["Release"]
        return 0.0 if time > release + 1e-6 or time < 0.05 else 0.12 + 0.55 * min(1.0, time / release)

    def shot(times, path, yaw, pitch, spacing=5.6, height=560):
        """yaw: where the camera stands around the character. 0 in front, 90 at its right side, 180 behind."""
        for obj in list(scene.objects):
            bpy.data.objects.remove(obj)
        direction = Vector((math.sin(math.radians(yaw)) * math.cos(math.radians(pitch)), math.cos(math.radians(yaw)) * math.cos(math.radians(pitch)), math.sin(math.radians(pitch))))
        right = Vector((-direction.y, direction.x, 0)).normalized()  # the camera's right: figures line up along it
        for index, time in enumerate(times):
            step = right * (index * spacing)
            add_figure(poses_at(time), np.array((step.x, 0.0, -step.y)), orb_size(time), scene.collection)
        width = (len(times) - 1) * spacing
        middle = right * (width / 2)
        bpy.ops.mesh.primitive_plane_add(size=1, location=(middle.x, middle.y, -3.0))
        floor = bpy.context.active_object
        floor.scale = (width + 60, width + 60, 1)
        floor.data.materials.append(materials["floor"])
        for name, energy, turn in (("Key", 3.5, 35), ("Fill", 1.2, -60)):
            light_data = bpy.data.lights.new(name, "SUN")
            light_data.energy = energy
            light = bpy.data.objects.new(name, light_data)
            toward = Vector((math.sin(math.radians(yaw + turn)), math.cos(math.radians(yaw + turn)), 0.9))
            light.rotation_euler = toward.to_track_quat("Z", "Y").to_euler()
            scene.collection.objects.link(light)
        camera_data = bpy.data.cameras.new("Camera")
        camera_data.type = "ORTHO"
        camera_data.ortho_scale = width + 8
        camera = bpy.data.objects.new("Camera", camera_data)
        target = middle + Vector((0, 0, -0.4))
        camera.location = target + direction * 60
        camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(camera)
        scene.camera = camera
        scene.render.resolution_x = int(height * (width + 8) / 7.6)
        scene.render.resolution_y = height
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        print("wrote", os.path.relpath(path, ROOT))

    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.055, 0.075, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"

    os.makedirs(REFERENCE, exist_ok=True)
    key_times = [item["time"] for item in KEYS[:-1]]
    shot(key_times, os.path.join(REFERENCE, "animation_keys_side.png"), yaw=90, pitch=6)  # the throw is read from the side
    shot(key_times, os.path.join(REFERENCE, "animation_keys_front.png"), yaw=25, pitch=10)
    shot(key_times, os.path.join(REFERENCE, "animation_keys_back.png"), yaw=160, pitch=20)  # close to the game camera
    shot([index * 0.05 for index in range(20)], os.path.join(REFERENCE, "animation_strip.png"), yaw=90, pitch=6, spacing=4.6, height=420)


check_markers()
write_lua()
render_previews()
