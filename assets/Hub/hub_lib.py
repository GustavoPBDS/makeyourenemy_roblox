"""Central HUB modelling helpers (Make Your Enemy!) - shared by the Hub generator, composer and inspector.

Builds on assets/BossGate/gate_tools.py (same mesh buffer, relief pieces and conventions):
X right, Z up, the front of every asset faces -Y, 1 unit = 1 stud, origins on the ground plane.
Colour goes to per-corner vertex colours ("Col" + "Pbr" for the Blender render material, and a final
byte "Color" attribute = Col x baked ambient occlusion, which is what the GLB carries to Roblox).
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
GATE_DIR = os.path.normpath(os.path.join(HERE, "..", "BossGate"))
if GATE_DIR not in sys.path:
    sys.path.insert(0, GATE_DIR)
import gate_tools as gt  # noqa: E402
from gate_tools import (Buf, Frame, mat, srgb, add_solid, prism, box, tube3d, dome, gem, star, blade,  # noqa: E402,F401
                        relief_tube, ngon, catmull, resample, taper, ellipsoid, spiral_from, tri_count)

# ---------------------------------------------------------------- palette (sRGB in, linear out)
# Warm sanctuary limestone against the cold slate of the Boss Gate; bronze fittings; six element tints.
SAND = mat(srgb(192, 174, 142), 0.0, 0.86, 1.0)
SAND_L = mat(srgb(216, 200, 170), 0.0, 0.84, 1.0)
SAND_D = mat(srgb(150, 132, 104), 0.0, 0.90, 1.0)
SLATE = mat(srgb(56, 64, 82), 0.0, 0.88, 1.0)
SLATE_L = mat(srgb(82, 92, 112), 0.0, 0.85, 1.0)
BRONZE = mat(srgb(136, 100, 56), 0.9, 0.42, 0.4)
BRONZE_D = mat(srgb(92, 66, 38), 0.9, 0.48, 0.4)
GOLD = mat(srgb(226, 190, 112), 1.0, 0.30, 0.2)
IRON = mat(srgb(46, 48, 56), 0.8, 0.52, 0.4)
PAVING = mat(srgb(132, 122, 108), 0.0, 0.92, 1.0)
PAVING_D = mat(srgb(98, 90, 82), 0.0, 0.92, 1.0)
SOIL = mat(srgb(66, 50, 36), 0.0, 0.96, 0.6)
LEAF = mat(srgb(52, 98, 54), 0.0, 0.78, 0.6)
LEAF_L = mat(srgb(118, 166, 86), 0.0, 0.74, 0.6)
BLOSSOM = mat(srgb(236, 214, 196), 0.0, 0.7, 0.3)
GLASS = mat(srgb(255, 222, 160), 0.0, 0.18, 0.0)
EMBER = mat(srgb(255, 132, 48), 0.0, 0.6, 0.0)
COAL = mat(srgb(34, 24, 20), 0.0, 0.9, 0.6)

ELEMENTS = ["Fire", "Water", "Wind", "Earth", "Light", "Darkness"]
ELEMENT_RGB = {
    "Fire": (236, 118, 54),
    "Water": (62, 136, 206),
    "Wind": (178, 226, 198),
    "Earth": (176, 126, 64),
    "Light": (250, 226, 150),
    "Darkness": (98, 62, 152),
}


def element_gem(name):
    return mat(srgb(*ELEMENT_RGB[name]), 0.0, 0.15, 0.0)


def element_inlay(name):
    """Matte stone inlay in the element colour (floor rays, plaque rings)."""
    r, g, b = ELEMENT_RGB[name]
    return mat(srgb(int(r * 0.8), int(g * 0.8), int(b * 0.8)), 0.0, 0.7, 0.3)


# ---------------------------------------------------------------- frames
FRONT = Frame(0.0, -1.0)


class FlatFrame:
    """Horizontal plane facing up: relief coordinates (x, y, h) -> world (x, y, z0 + sign * h)."""

    def __init__(self, z0=0.0, sign=1.0):
        self.z0, self.sign = z0, sign

    def world(self, r):
        r = np.asarray(r, float)
        out = np.empty(r.shape)
        out[..., 0] = r[..., 0]
        out[..., 1] = r[..., 1]
        out[..., 2] = self.z0 + self.sign * r[..., 2]
        return out


def lifted(frame, h):
    if isinstance(frame, FlatFrame):
        return FlatFrame(frame.z0 + frame.sign * h, frame.sign)
    return Frame(frame.y0 + frame.sign * h, frame.sign)


# ---------------------------------------------------------------- polygons
def circle(r, n=32, c=(0.0, 0.0), rot=0.0):
    return ngon(c, [r] * n, rot)


def rect_poly(x0, x1, y0, y1):
    return np.array([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], float)


def bar_poly(c, angle, r0, r1, width):
    """Rectangle along the direction `angle` from radius r0 to r1 around centre c, `width` wide."""
    d = np.array([math.cos(angle), math.sin(angle)])
    n = np.array([-d[1], d[0]]) * width / 2
    c = np.asarray(c, float)
    return np.array([c + d * r0 - n, c + d * r1 - n, c + d * r1 + n, c + d * r0 + n])


# ---------------------------------------------------------------- 3D pieces
def lathe(buf, profile, m, segs=24, centre=(0.0, 0.0, 0.0), flute=None, rot=0.0):
    """Revolves an (r, z[, w]) profile around the vertical axis through centre into a closed solid.
    A first or last point with r == 0 becomes a pole. flute(theta) is a radial offset applied times w (default 0)."""
    cx, cy, cz = centre
    pts = [tuple(p) for p in profile]
    pole_bottom = pole_top = None
    if pts[0][0] <= 1e-6:
        pole_bottom = cz + pts[0][1]
        pts = pts[1:]
    if pts[-1][0] <= 1e-6:
        pole_top = cz + pts[-1][1]
        pts = pts[:-1]
    a = rot + np.arange(segs) / segs * 2 * math.pi
    ca, sa = np.cos(a), np.sin(a)
    off = np.asarray([flute(t) for t in a], float) if flute else np.zeros(segs)
    rings = []
    for p in pts:
        w = p[2] if len(p) > 2 else 0.0
        rr = np.maximum(p[0] + off * w, 1e-3)
        rings.append(np.stack([cx + rr * ca, cy + rr * sa, np.full(segs, cz + p[1])], axis=1))
    n, k = len(rings), segs
    verts = [np.vstack(rings)]
    faces = []
    for i in range(n - 1):
        for j in range(k):
            j2 = (j + 1) % k
            faces.append((i * k + j, i * k + j2, (i + 1) * k + j2, (i + 1) * k + j))
    index = n * k
    if pole_bottom is None:
        faces.append(tuple(range(k - 1, -1, -1)))
    else:
        verts.append(np.array([[cx, cy, pole_bottom]]))
        faces += [((j + 1) % k, j, index) for j in range(k)]
        index += 1
    if pole_top is None:
        faces.append(tuple((n - 1) * k + j for j in range(k)))
    else:
        verts.append(np.array([[cx, cy, pole_top]]))
        faces += [((n - 1) * k + j, (n - 1) * k + (j + 1) % k, index) for j in range(k)]
    add_solid(buf, np.vstack(verts), faces, m)


def annulus(buf, c, r0, r1, z0, z1, m, n=96, a0=0.0, a1=2 * math.pi):
    """Flat ring (or arc of a ring) between radii r0 < r1 from z0 to z1, centred at c (x, y)."""
    full = abs((a1 - a0) - 2 * math.pi) < 1e-6
    count = n if full else n + 1
    a = a0 + (np.arange(count) / n) * (a1 - a0)
    ca, sa = np.cos(a), np.sin(a)
    rings = []
    for r, z in ((r0, z0), (r1, z0), (r1, z1), (r0, z1)):
        rings.append(np.stack([c[0] + r * ca, c[1] + r * sa, np.full(count, z)], axis=1))
    verts = np.vstack(rings)
    faces = []
    for q in range(4):
        q2 = (q + 1) % 4
        for j in range(count - 1 if not full else count):
            j2 = (j + 1) % count
            faces.append((q * count + j, q * count + j2, q2 * count + j2, q2 * count + j))
    if not full:
        faces.append(tuple(q * count for q in range(4)))
        faces.append(tuple(q * count + count - 1 for q in range(3, -1, -1)))
    add_solid(buf, verts, faces, m)


def ring_prism(buf, c, r0, r1, h0, h1, m, frame, n=48):
    """Ring between radii r0 < r1 lying on the frame plane, from height h0 to h1 above it."""
    a = np.arange(n) / n * 2 * math.pi
    ca, sa = np.cos(a), np.sin(a)
    rings = []
    for r, h in ((r0, h0), (r1, h0), (r1, h1), (r0, h1)):
        rings.append(np.stack([c[0] + r * ca, c[1] + r * sa, np.full(n, h)], axis=1))
    verts = frame.world(np.vstack(rings))
    faces = []
    for q in range(4):
        q2 = (q + 1) % 4
        for j in range(n):
            j2 = (j + 1) % n
            faces.append((q * n + j, q * n + j2, q2 * n + j2, q2 * n + j))
    add_solid(buf, verts, faces, m)


def spiral3d(centre, radial, radius, turns, tube_r, n=36, shrink=0.75, up=(0.0, 0.0, 1.0), start=-math.pi / 2):
    """Points and radii of a scroll in the vertical plane spanned by `radial` and `up`."""
    centre, radial, up = np.asarray(centre, float), np.asarray(radial, float), np.asarray(up, float)
    t = np.linspace(0.0, 1.0, n)
    rho = radius * (1.0 - shrink * t)
    psi = start + 2 * math.pi * turns * t
    pts = centre + np.outer(rho * np.cos(psi), radial) + np.outer(rho * np.sin(psi), up)
    return pts, tube_r * (1.0 - 0.6 * t)


def transformed(src, offset=(0.0, 0.0, 0.0), yaw=0.0, scale=1.0, pitch=0.0, roll=0.0):
    """Copy of a Buf rotated (radians, applied roll -> pitch -> yaw), scaled and moved."""
    cy, sy = math.cos(yaw), math.sin(yaw)
    cp, sp = math.cos(pitch), math.sin(pitch)
    cr, sr = math.cos(roll), math.sin(roll)
    rz = np.array([[cy, -sy, 0], [sy, cy, 0], [0, 0, 1]])
    ry = np.array([[cp, 0, sp], [0, 1, 0], [-sp, 0, cp]])
    rx = np.array([[1, 0, 0], [0, cr, -sr], [0, sr, cr]])
    rot = rz @ ry @ rx
    verts = (src.verts() * scale) @ rot.T + np.asarray(offset, float)
    out = Buf()
    out.v, out.n = [verts], len(verts)
    out.f, out.c, out.p = list(src.f), list(src.c), list(src.p)
    return out


def place(dst, src, **kw):
    dst.extend(transformed(src, **kw))


# ---------------------------------------------------------------- vertex colouring of finished meshes
def color_by_vertex(obj, fn):
    """Overwrites Col per corner from fn(position, normal) -> linear rgb (after remesh/decimate)."""
    mesh = obj.data
    cols = np.empty((len(mesh.vertices), 3))
    for v in mesh.vertices:
        cols[v.index] = fn(v.co, v.normal)
    cols = np.clip(cols, 0, 1)
    loop_verts = np.empty(len(mesh.loops), dtype=np.int32)
    mesh.loops.foreach_get("vertex_index", loop_verts)
    data = np.ones((len(mesh.loops), 4), dtype=np.float32)
    data[:, :3] = cols[loop_verts]
    attr = mesh.color_attributes.get("Col") or mesh.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    attr.data.foreach_set("color", data.ravel())


def fbm(p, octaves=3):
    total, amp, freq = 0.0, 0.5, 1.0
    for _ in range(octaves):
        total += amp * noise.noise(Vector(p) * freq)
        amp *= 0.5
        freq *= 2.03
    return total


# ---------------------------------------------------------------- render materials (Blender only)
def hub_material(name="HubStone"):
    """Reads Col/Pbr; adds grain, pale worn edges, dark creases and a light dust on up-facing stone."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new

    def node(kind, **props):
        nd = N(kind)
        for key, value in props.items():
            setattr(nd, key, value)
        return nd

    def math_node(op, a, b=None, clamp=False):
        nd = node("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, value in enumerate((a, b)):
            if value is None:
                continue
            if isinstance(value, (int, float)):
                nd.inputs[i].default_value = value
            else:
                L(value, nd.inputs[i])
        return nd.outputs[0]

    def remap(value, a, b, c=0.0, d=1.0):
        nd = node("ShaderNodeMapRange", clamp=True)
        L(value, nd.inputs["Value"])
        for key, v in (("From Min", a), ("From Max", b), ("To Min", c), ("To Max", d)):
            nd.inputs[key].default_value = v
        return nd.outputs["Result"]

    def mix_color(fac, a, b):
        nd = node("ShaderNodeMix", data_type='RGBA')
        if isinstance(fac, (int, float)):
            nd.inputs[0].default_value = fac
        else:
            L(fac, nd.inputs[0])
        for socket, value in ((nd.inputs[6], a), (nd.inputs[7], b)):
            if isinstance(value, tuple):
                socket.default_value = (*value, 1.0)
            else:
                L(value, socket)
        return nd.outputs[2]

    def noise_tex(scale, detail, coords):
        nd = node("ShaderNodeTexNoise")
        nd.inputs["Scale"].default_value = scale
        nd.inputs["Detail"].default_value = detail
        L(coords, nd.inputs["Vector"])
        return nd.outputs["Fac"]

    col = node("ShaderNodeAttribute", attribute_name="Col").outputs["Color"]
    pbr = node("ShaderNodeSeparateColor")
    L(node("ShaderNodeAttribute", attribute_name="Pbr").outputs["Color"], pbr.inputs[0])
    metal, rough, bump = pbr.outputs[0], pbr.outputs[1], pbr.outputs[2]
    coords = node("ShaderNodeTexCoord").outputs["Object"]
    geo = node("ShaderNodeNewGeometry")

    big = noise_tex(0.5, 4.0, coords)
    grain = noise_tex(9.0, 8.0, coords)
    blotch = noise_tex(2.6, 5.0, coords)
    textured = math_node('MINIMUM', math_node('MULTIPLY', bump, 4.0), 1.0)  # 0 for gems, glass, embers

    variation = math_node('MULTIPLY', remap(big, 0.3, 0.7, 0.86, 1.12), remap(grain, 0.3, 0.7, 0.92, 1.06))
    variation = math_node('ADD', math_node('MULTIPLY', math_node('SUBTRACT', variation, 1.0), textured), 1.0)
    scale = node("ShaderNodeVectorMath", operation='SCALE')
    L(col, scale.inputs[0])
    L(variation, scale.inputs["Scale"])
    base = scale.outputs[0]

    edge = remap(geo.outputs["Pointiness"], 0.53, 0.68)
    wear = math_node('MULTIPLY', edge, math_node('ADD', math_node('MULTIPLY', metal, 0.7), 0.35))
    wear = math_node('MULTIPLY', math_node('MULTIPLY', wear, remap(blotch, 0.3, 0.7, 0.5, 1.0)), textured)
    lighter = node("ShaderNodeVectorMath", operation='MULTIPLY_ADD')
    L(base, lighter.inputs[0])
    lighter.inputs[1].default_value = (1.6, 1.6, 1.55)
    lighter.inputs[2].default_value = (0.03, 0.03, 0.025)
    base = mix_color(wear, base, lighter.outputs[0])
    crease = math_node('MULTIPLY', remap(geo.outputs["Pointiness"], 0.47, 0.33), textured)
    base = mix_color(math_node('MULTIPLY', crease, 0.6), base, (0.0, 0.0, 0.0))

    up = node("ShaderNodeSeparateXYZ")
    L(geo.outputs["Normal"], up.inputs[0])
    dust = math_node('MULTIPLY', remap(up.outputs["Z"], 0.6, 0.98), remap(blotch, 0.35, 0.65, 0.3, 1.0))
    dust = math_node('MULTIPLY', math_node('MULTIPLY', dust, 0.22), math_node('MULTIPLY', textured, math_node('SUBTRACT', 1.0, metal)))
    base = mix_color(dust, base, srgb(214, 206, 186))

    rough_out = math_node('ADD', rough, math_node('MULTIPLY', math_node('SUBTRACT', grain, 0.5), 0.16), clamp=True)
    bump_node = node("ShaderNodeBump")
    bump_node.inputs["Distance"].default_value = 0.02
    L(math_node('MULTIPLY', bump, 0.35), bump_node.inputs["Strength"])
    L(math_node('ADD', grain, math_node('MULTIPLY', noise_tex(30.0, 4.0, coords), 0.4)), bump_node.inputs["Height"])

    bsdf = node("ShaderNodeBsdfPrincipled")
    L(base, bsdf.inputs["Base Color"])
    L(metal, bsdf.inputs["Metallic"])
    L(rough_out, bsdf.inputs["Roughness"])
    L(bump_node.outputs[0], bsdf.inputs["Normal"])
    out = node("ShaderNodeOutputMaterial")
    L(bsdf.outputs[0], out.inputs["Surface"])
    return m


def emissive_material(name, strength=4.0):
    """Col as emission (lantern glass, embers) - render only."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    col = nt.nodes.new("ShaderNodeAttribute")
    col.attribute_name = "Col"
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = strength
    nt.links.new(col.outputs["Color"], em.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def plain_material(name, rgb_srgb, roughness=0.9):
    """Single-colour Principled material (nodes created explicitly: new materials have none in Blender 5)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*srgb(*rgb_srgb), 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    return m


def sky_world(name, color, strength):
    world = bpy.data.worlds.new(name)
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (*color, 1.0)
    bg.inputs["Strength"].default_value = strength
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    return world


def flat_material(name="HubFlat"):
    """Final byte Color only, no tricks: closest to what Roblox shows with Color = white."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    col = nt.nodes.new("ShaderNodeAttribute")
    col.attribute_name = "Color"
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.85
    nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    return m


# ---------------------------------------------------------------- ambient occlusion -> byte colours
def bake_vertex_ao(objects, samples=24, distance=2.5):
    """Bakes Cycles AO into a per-corner 'AO' attribute of each object (objects must be apart from each other)."""
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = samples
    world = scene.world or bpy.data.worlds.new("HubWorld")
    scene.world = world
    try:
        world.light_settings.distance = distance
    except Exception as error:  # the setting moved between Blender versions; the default distance still works
        print("AO distance not set:", error)
    done = []
    for obj in objects:
        mesh = obj.data
        attr = mesh.color_attributes.get("AO") or mesh.color_attributes.new("AO", 'FLOAT_COLOR', 'CORNER')
        mesh.color_attributes.active_color = attr
        gt.activate(obj)
        try:
            bpy.ops.object.bake(type='AO', target='VERTEX_COLORS', use_clear=True)
            done.append(obj.name)
        except Exception as error:
            print("AO bake failed for", obj.name, error)
            mesh.color_attributes.remove(attr)
    return done


def write_final_colors(obj, floor=0.42, power=1.2):
    """'Color' (byte, per corner) = Col x occlusion. Returns the mean final colour (linear)."""
    mesh = obj.data
    n = len(mesh.loops)
    col = np.empty(n * 4, dtype=np.float32)
    mesh.color_attributes["Col"].data.foreach_get("color", col)
    col = col.reshape(-1, 4)[:, :3]
    ao_attr = mesh.color_attributes.get("AO")
    if ao_attr is not None:
        ao = np.empty(n * 4, dtype=np.float32)
        ao_attr.data.foreach_get("color", ao)
        shade = floor + (1 - floor) * np.power(np.clip(ao.reshape(-1, 4)[:, 0], 0, 1), power)
        col = col * shade[:, None]
    data = np.ones((n, 4), dtype=np.float32)
    data[:, :3] = np.clip(col, 0, 1)
    final = mesh.color_attributes.get("Color")
    if final is not None:
        mesh.color_attributes.remove(final)
    final = mesh.color_attributes.new("Color", 'BYTE_COLOR', 'CORNER')
    final.data.foreach_set("color", data.ravel())
    mesh.color_attributes.active_color = final
    mesh.color_attributes.render_color_index = list(mesh.color_attributes).index(final)
    return [round(float(x), 4) for x in data[:, :3].mean(axis=0)]


# ---------------------------------------------------------------- export
def bounds(objects):
    lo, hi = np.full(3, np.inf), np.full(3, -np.inf)
    for o in objects:
        co = np.empty(len(o.data.vertices) * 3)
        o.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        lo, hi = np.minimum(lo, co.min(axis=0)), np.maximum(hi, co.max(axis=0))
    return lo, hi


def export_glb(path, objects):
    """Exports the objects at the origin (their scene offsets are restored afterwards)."""
    saved = [(o, o.location.copy()) for o in objects]
    for o in objects:
        o.location = (0.0, 0.0, 0.0)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    base = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
    mode = "ACTIVE"
    try:
        bpy.ops.export_scene.gltf(**base, export_vertex_color='ACTIVE', export_all_vertex_colors=False,
                                  export_active_vertex_color_when_no_material=True)
    except TypeError:
        try:
            bpy.ops.export_scene.gltf(**base, export_vertex_color='ACTIVE')
        except TypeError:
            bpy.ops.export_scene.gltf(**base)
            mode = "default"
    for o, location in saved:
        o.location = location
    return mode


def write_json(path, data):
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=1)
