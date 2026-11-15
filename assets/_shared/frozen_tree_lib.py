"""FrozenForest tree pipeline (Make Your Enemy!) - shared by ElderTreeB, ElderTreeC and AncientTree.

Extracted from assets/ElderTreeA/generate_elder_tree_a.py (same techniques, palette and export),
turned into a config-driven builder. Each tree folder holds a small generate_*.py with its own
architecture and calls run(CONFIG, folder).

Units: 1 Blender unit = 1 stud. Ground is z = 0 and the object origins sit at the trunk base.
"""
import bpy, bmesh, heapq, json, math, os, random, sys, time
import numpy as np
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

UP = Vector((0.0, 0.0, 1.0))

# palette shared with ElderTreeA (linear RGB)
COL_BARK = (0.026, 0.019, 0.017)
COL_BARK_HI = (0.085, 0.062, 0.052)
COL_BARK_FROST = (0.42, 0.50, 0.58)
COL_WOOD_EXPOSED = (0.30, 0.235, 0.175)
COL_LEAF_DARK = (0.012, 0.055, 0.070)
COL_LEAF = (0.035, 0.150, 0.150)
COL_LEAF_HI = (0.240, 0.470, 0.440)
COL_SNOW = (0.92, 0.95, 1.00)
COL_SNOW_SHADE = (0.52, 0.66, 0.88)

DEFAULTS = {
    "name": "Tree",
    "seed": 7,
    "target_height": 40.0,
    "tri_budget": {"Bark": 13000, "Foliage": 14000, "Snow": 11000},
    "bark_voxel": 0.15,
    "foliage_voxel": 0.24,
    "trunk": {"points": [], "radii": [], "segments": 72, "ridges": 9, "twist": 0.115, "ridge_amp": 0.13,
              "irregular": 0.0, "buttress_amp": 1.5, "buttress_height": 2.6, "buttress_width": 0.30},
    "extra_stems": [],      # fused columns: {"points", "radii", "segments", "ridges"}
    "stubs": [],            # knots: {"z_frac", "ang", "len", "r0", "r1"}
    "roots": {"angles": [], "sizes": [], "reach": (9.0, 12.0), "radius": 1.5, "rise": 3.7,
              "forks": 1, "fork_min_size": 0.88},
    "limbs": [],
    "sec": {"t": (0.42, 0.60, 0.78, 0.93), "angle": 52, "lift": 0.22, "grow_lift": 0.06, "wander": 0.22,
            "len": (0.30, 0.42), "clump": (2.3, 2.9), "ter_prob": 0.85, "ter_clump": (1.7, 2.2),
            "ter_len": (2.2, 3.2), "flatten": 1.0},
    "tip_clump": (3.0, 3.5),
    "extra_clumps": [],     # [((x, y, z), radius)]
    "foliage": {"lift": 0.3, "sat_n": (3, 5), "sat_dist": (0.55, 0.95), "sat_z": (-0.3, 0.8),
                "sat_r": (0.5, 0.78), "xy_stretch": 1.0, "squash": (0.82, 1.0), "under": 0.75,
                "puff_freq": 0.5, "puff_amp": 0.5, "lump_freq": 0.17, "lump_amp": 0.5},
    "snow_canopy": {"thr": 0.20, "thr_noise": 0.20, "thickness": 1.45, "falloff": 1.7, "sink": 0.30,
                    "min_area": 6.9, "smooth": 10},
    "snow_bark": {"thr": 0.50, "thr_noise": 0.30, "thickness": 0.55, "falloff": 0.6, "sink": 0.12,
                  "min_area": 3.15, "smooth": 6},
    "snow_canopy_share": 0.68,
}

rng = random.Random(0)


def merged(base, override):
    out = dict(base)
    for key, value in override.items():
        if isinstance(value, dict) and isinstance(out.get(key), dict):
            out[key] = merged(out[key], value)
        else:
            out[key] = value
    return out


def smoothstep(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3.0 - 2.0 * x)


def lerp3(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def fbm(p, octaves=3):
    total, amp, freq = 0.0, 0.5, 1.0
    for _ in range(octaves):
        total += amp * noise.noise(p * freq)
        amp *= 0.5
        freq *= 2.03
    return total


# ----------------------------------------------------------------------------- paths
def catmull_path(points, radii, per_segment):
    pts = [Vector(p) for p in points]
    pts = [pts[0] + (pts[0] - pts[1])] + pts + [pts[-1] + (pts[-1] - pts[-2])]
    out_p, out_r = [], []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for s in range(per_segment):
            t = s / per_segment
            t2, t3 = t * t, t * t * t
            out_p.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                                + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
            out_r.append(radii[i - 1] * (1 - t) + radii[i] * t)
    out_p.append(pts[-2].copy())
    out_r.append(radii[-1])
    return out_p, out_r


def limb_path(start, end, r0, r1, arch, jitter=0.07, n_ctrl=6, per_segment=6):
    start, end = Vector(start), Vector(end)
    axis = end - start
    length = axis.length
    side = axis.cross(UP)
    side = side.normalized() if side.length > 1e-4 else Vector((1, 0, 0))
    ctrl, radii = [], []
    for i in range(n_ctrl):
        t = i / (n_ctrl - 1)
        p = start.lerp(end, t)
        p.z += arch * math.sin(math.pi * t)
        if 0 < i < n_ctrl - 1:
            p += side * rng.uniform(-1, 1) * jitter * length
            p.z += rng.uniform(-1, 1) * jitter * length * 0.6
        ctrl.append(p)
        radii.append(r0 + (r1 - r0) * (t ** 0.75))
    return catmull_path(ctrl, radii, per_segment)


def grow_path(start, direction, length, r0, r1, wander=0.22, lift=0.06):
    steps = max(6, int(length / 0.55))
    seg = length / steps
    d = direction.normalized()
    p = Vector(start)
    drift = Vector((0, 0, 0))
    pts, radii = [p.copy()], [r0]
    for i in range(1, steps + 1):
        t = i / steps
        drift = drift * 0.6 + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.4
        d = (d + drift * wander + UP * lift).normalized()
        p = p + d * seg
        pts.append(p.copy())
        radii.append(r0 + (r1 - r0) * (t ** 0.8))
    return pts, radii


def tangent_at(pts, i):
    a = pts[max(i - 1, 0)]
    b = pts[min(i + 1, len(pts) - 1)]
    return (b - a).normalized()


# ----------------------------------------------------------------------------- tubes
class MeshBuffer:
    def __init__(self):
        self.verts = []
        self.faces = []

    def to_object(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def add_tube(buf, pts, radii, segments, profile=None, first_normal=None, start_cap=0.5, end_cap=0.9):
    """Closed tube along pts. profile(theta, pos, radius) -> final radius."""
    n = len(pts)
    tangents = [tangent_at(pts, i) for i in range(n)]
    normal = first_normal or Vector((1, 0, 0))
    normal = normal - tangents[0] * normal.dot(tangents[0])
    if normal.length < 1e-4:
        normal = tangents[0].orthogonal()
    normal.normalize()
    base = len(buf.verts)
    for i in range(n):
        if i > 0:
            normal = tangents[i - 1].rotation_difference(tangents[i]) @ normal
            normal = (normal - tangents[i] * normal.dot(tangents[i])).normalized()
        binormal = tangents[i].cross(normal)
        for j in range(segments):
            theta = 2 * math.pi * j / segments
            r = profile(theta, pts[i], radii[i]) if profile else radii[i]
            buf.verts.append(tuple(pts[i] + (normal * math.cos(theta) + binormal * math.sin(theta)) * r))
    for i in range(n - 1):
        for j in range(segments):
            a = base + i * segments + j
            b = base + i * segments + (j + 1) % segments
            buf.faces.append((a, b, b + segments, a + segments))
    start_c = len(buf.verts)
    buf.verts.append(tuple(pts[0] - tangents[0] * radii[0] * start_cap))
    end_c = len(buf.verts)
    buf.verts.append(tuple(pts[-1] + tangents[-1] * radii[-1] * end_cap))
    last = base + (n - 1) * segments
    for j in range(segments):
        k = (j + 1) % segments
        buf.faces.append((start_c, base + k, base + j))
        buf.faces.append((end_c, last + j, last + k))


def make_trunk_profile(C):
    T, R = C["trunk"], C["roots"]

    def profile(theta, pos, radius):
        z = pos.z
        psi = theta + T["twist"] * z + 0.35 * math.sin(z * 0.31 + 1.3)
        groove = abs(math.sin(0.5 * T["ridges"] * psi))
        ridge = T["ridge_amp"] * (groove ** 0.75 - 0.62)
        fine = 0.028 * math.sin(23 * psi + z * 0.9)
        irregular = T["irregular"] * (math.sin(2 * theta + z * 0.13 + 0.7) + 0.6 * math.sin(3 * theta - z * 0.21 + 2.1))
        lobes = 0.0
        for ang, size in zip(R["angles"], R["sizes"]):
            diff = (theta - math.radians(ang) + math.pi) % (2 * math.pi) - math.pi
            lobes = max(lobes, size * math.exp(-(diff / T["buttress_width"]) ** 2))
        buttress = T["buttress_amp"] * math.exp(-max(z, 0.0) / T["buttress_height"]) * lobes
        return radius * (1.0 + ridge + fine + irregular) + buttress
    return profile


def make_limb_profile(ridges, amp, twist):
    phase = rng.uniform(0, 6.28)

    def profile(theta, pos, radius):
        psi = theta + twist * (pos.x + pos.y + pos.z) * 0.6 + phase
        return radius * (1.0 + amp * (abs(math.sin(0.5 * ridges * psi)) ** 0.8 - 0.6))
    return profile


# ----------------------------------------------------------------------------- skeleton
def build_skeleton(C):
    """Returns (bark MeshBuffer, foliage anchors [(pos, radius)], exposed wood spots [(pos, radius)])."""
    buf = MeshBuffer()
    anchors, exposed = [], []
    T, R = C["trunk"], C["roots"]
    tip_r = max(0.22, 1.5 * C["bark_voxel"])

    trunk_pts, trunk_r = catmull_path(T["points"], T["radii"], 10)
    add_tube(buf, trunk_pts, trunk_r, T["segments"], make_trunk_profile(C), Vector((1, 0, 0)), start_cap=0.05)

    for stem in C["extra_stems"]:
        pts, radii = catmull_path(stem["points"], stem["radii"], 8)
        add_tube(buf, pts, radii, stem.get("segments", 44),
                 make_limb_profile(stem.get("ridges", 6), stem.get("amp", 0.11), 0.2), start_cap=0.05)

    for stub in C["stubs"]:
        i0 = int(stub["z_frac"] * (len(trunk_pts) - 1))
        ang = math.radians(stub["ang"])
        d = Vector((math.cos(ang), math.sin(ang), 0.45)).normalized()
        spts, sr = grow_path(trunk_pts[i0] + d * trunk_r[i0] * 0.55, d, stub["len"], stub["r0"], stub["r1"], wander=0.12)
        sr[0] = stub["r0"] * 1.3
        add_tube(buf, spts, sr, 14, make_limb_profile(4, 0.08, 0.3))

    # roots: buttress fins that flow out of the trunk lobes and dive into the ground
    r_base = T["radii"][0]
    k = R["radius"] / 1.5
    root_tip = max(0.2 * k, 1.4 * C["bark_voxel"])
    for ang_deg, size in zip(R["angles"], R["sizes"]):
        ang = math.radians(ang_deg)
        radial = Vector((math.cos(ang), math.sin(ang), 0))
        side = Vector((-radial.y, radial.x, 0))
        reach = rng.uniform(*R["reach"]) * size ** 0.7
        bend = rng.uniform(-1, 1)
        r2 = 1.4 * r_base
        rho = [0.18 * r_base, 0.82 * r_base, r2, r2 + 0.42 * (reach - r2), r2 + 0.78 * (reach - r2), reach]
        zs = [R["rise"] * size, 0.65 * R["rise"] * size, 0.34 * R["rise"] * size, 0.55 * k, 0.22 * k, -0.6]
        rr = R["radius"]
        rad = [rr * size, 0.93 * rr * size, 0.77 * rr * size, 0.53 * rr * size, 0.33 * rr * size, root_tip]
        ctrl = []
        for i in range(len(rho)):
            wiggle = bend * 0.25 * reach * (rho[i] / reach) ** 2 + rng.uniform(-0.6, 0.6) * k * (i > 1)
            ctrl.append(radial * rho[i] + side * wiggle + UP * zs[i])
        pts, radii = catmull_path(ctrl, rad, 6)
        add_tube(buf, pts, radii, max(14, int(12 * rr)), make_limb_profile(4, 0.07, 0.25))
        forks = R["forks"] if size > R["fork_min_size"] else 0
        sign = rng.choice((-1, 1))
        for fi in range(forks):
            i0 = int(len(pts) * (0.5 + 0.18 * fi))
            fork_dir = tangent_at(pts, i0) + side * sign * 0.85
            sign = -sign
            fork_dir.z = 0.0
            fork_dir.normalize()
            fork_len = reach * rng.uniform(0.30, 0.42)
            drop = pts[i0].z + 0.45
            fpts = [pts[i0] + fork_dir * fork_len * t - UP * drop * t * t for t in (0, 0.33, 0.66, 1.0)]
            r0 = radii[i0]
            fpts, fr = catmull_path(fpts, [r0 * 0.8, r0 * 0.68, r0 * 0.48, root_tip], 5)
            add_tube(buf, fpts, fr, 12)

    # limbs, secondary and tertiary branches
    golden = math.radians(137.5)
    limb_paths = []
    for L in C["limbs"]:
        if "ctrl" in L:              # explicit path, e.g. a stem rising from the ground
            start = Vector(L["ctrl"][0])
        elif "start" in L:
            start = Vector(L["start"])
        elif "from_trunk_z" in L:
            start = min(trunk_pts, key=lambda p: abs(p.z - L["from_trunk_z"])).copy()
        else:
            idx, t = L["from_limb"]
            parent = limb_paths[idx]
            start = parent[int(t * (len(parent) - 1))].copy()
        broken = L.get("broken", False)
        leafy = L.get("foliage", True) and not broken
        if "ctrl" in L:
            pts, radii = catmull_path(L["ctrl"], L["radii"], 8)
            end, r0, start_cap = pts[-1], L["radii"][0], 0.05
        else:
            end = Vector(L["end"]) if "end" in L else start + Vector(L["end_rel"])
            r0, start_cap = L["r0"], 0.5
            pts, radii = limb_path(start, end, r0, L["r1"], L.get("arch", 0.0), L.get("jitter", 0.07))
            radii[0] *= 1.2          # flared collar: smooth junction with the parent
            radii[1] *= 1.08
        limb_paths.append(pts)
        segments = L.get("segments", min(40, max(14, int(14 + 8 * r0))))
        add_tube(buf, pts, radii, segments, make_limb_profile(L.get("ridges", 5), L.get("ridge_amp", 0.085), 0.3),
                 start_cap=start_cap, end_cap=0.12 if broken else 0.9)
        length = (end - start).length
        if broken:               # splintered end + pale exposed wood
            tan = tangent_at(pts, len(pts) - 1)
            perp = tan.orthogonal().normalized()
            for s in range(3):
                off = Matrix.Rotation(2.1 * s + rng.uniform(0, 1), 3, tan) @ perp
                base = pts[-1] + off * L["r1"] * 0.5 - tan * L["r1"] * 0.4
                d = (tan + off * 0.25 + UP * 0.1).normalized()
                tip = base + d * L["r1"] * rng.uniform(1.3, 2.3)
                add_tube(buf, [base, base.lerp(tip, 0.5), tip], [L["r1"] * 0.42, L["r1"] * 0.3, tip_r * 0.9], 8)
            exposed.append((pts[-1].copy(), L["r1"] * 2.6))
        tip_clump = L.get("tip_clump", C["tip_clump"])
        if leafy and tip_clump:
            anchors.append((pts[-1].copy(), rng.uniform(*tip_clump)))
        S = L.get("sec", {})
        if S is None:
            continue
        S = merged(C["sec"], S)
        azimuth = rng.uniform(0, 6.28)
        for t in S["t"]:
            i0 = int(t * (len(pts) - 1))
            tan = tangent_at(pts, i0)
            azimuth += golden
            perp = Matrix.Rotation(azimuth, 3, tan) @ tan.orthogonal().normalized()
            if perp.z < -0.2:           # never grow straight down
                perp.z *= -0.4
            a = math.radians(S["angle"])
            d = tan * math.cos(a) + perp * math.sin(a)
            d.z *= S["flatten"]
            d = (d + UP * S["lift"]).normalized()
            sec_len = length * rng.uniform(*S["len"]) * (1.15 - 0.35 * t)
            sr0 = radii[i0] * 0.62
            spts, sr = grow_path(pts[i0], d, sec_len, sr0, tip_r, wander=S["wander"], lift=S["grow_lift"])
            sr[0], sr[1] = sr0 * 1.35, sr0 * 1.12
            add_tube(buf, spts, sr, 12 if sr0 < 0.9 else 16)
            if leafy and S["clump"]:
                anchors.append((spts[-1].copy(), rng.uniform(*S["clump"])))
            j0 = int(rng.uniform(0.45, 0.65) * (len(spts) - 1))
            stan = tangent_at(spts, j0)
            tperp = Matrix.Rotation(rng.uniform(0, 6.28), 3, stan) @ stan.orthogonal().normalized()
            td = (stan * 0.6 + tperp * 0.8 + UP * (0.25 + S["lift"] * 0.5)).normalized()
            ter_len = rng.uniform(*S["ter_len"])
            tpts, tr = grow_path(spts[j0], td, ter_len, max(sr[j0] * 0.7, tip_r), tip_r * 0.9, wander=0.3,
                                 lift=S["grow_lift"])
            tr[0] = max(sr[j0] * 0.95, tip_r)
            add_tube(buf, tpts, tr, 8)
            if leafy and S["ter_clump"] and rng.random() < S["ter_prob"]:
                anchors.append((tpts[-1].copy(), rng.uniform(*S["ter_clump"])))
    for pos, radius in C["extra_clumps"]:
        anchors.append((Vector(pos), radius))
    return buf, anchors, exposed


# ----------------------------------------------------------------------------- mesh utils
def bake_modifiers(obj):
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    new_mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    old = obj.data
    obj.modifiers.clear()
    obj.data = new_mesh
    new_mesh.name = obj.name
    bpy.data.meshes.remove(old)


def tri_count(mesh):
    return sum(len(p.vertices) - 2 for p in mesh.polygons)


def voxel_union(obj, voxel, smooth_iters):
    mod = obj.modifiers.new("Remesh", 'REMESH')
    mod.mode = 'VOXEL'
    mod.voxel_size = voxel
    mod.adaptivity = 0.0
    if smooth_iters:
        sm = obj.modifiers.new("Smooth", 'SMOOTH')
        sm.factor = 0.5
        sm.iterations = smooth_iters
    bake_modifiers(obj)


def remove_small_pieces(obj, min_verts=40):
    """Drop stray fragments (loose triangles) that decimation can leave behind."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    seen, doomed = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        piece, stack = [], [v]
        seen.add(v)
        while stack:
            cur = stack.pop()
            piece.append(cur)
            for e in cur.link_edges:
                o = e.other_vert(cur)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        if len(piece) < min_verts:
            doomed.extend(piece)
    if doomed:
        bmesh.ops.delete(bm, geom=doomed, context='VERTS')
        bm.to_mesh(obj.data)
        obj.data.update()
    bm.free()


def decimate_to(obj, target_tris):
    current = tri_count(obj.data)
    if current > target_tris:
        mod = obj.modifiers.new("Decimate", 'DECIMATE')
        mod.decimate_type = 'COLLAPSE'
        mod.ratio = target_tris / current
        bake_modifiers(obj)
        obj.data.validate()
        remove_small_pieces(obj)


def cavity_lookup(mesh, iterations=14):
    """KDTree over a dense mesh + per-vertex concavity (positive inside grooves)."""
    n = len(mesh.vertices)
    pos = np.empty(n * 3)
    mesh.vertices.foreach_get("co", pos)
    pos = pos.reshape(n, 3)
    nor = np.empty(n * 3)
    mesh.vertices.foreach_get("normal", nor)
    nor = nor.reshape(n, 3)
    edges = np.empty(len(mesh.edges) * 2, dtype=np.int32)
    mesh.edges.foreach_get("vertices", edges)
    e0, e1 = edges[0::2], edges[1::2]
    degree = np.maximum(np.bincount(e0, minlength=n) + np.bincount(e1, minlength=n), 1)[:, None]
    smooth = pos.copy()
    for _ in range(iterations):
        acc = np.zeros_like(smooth)
        np.add.at(acc, e0, smooth[e1])
        np.add.at(acc, e1, smooth[e0])
        smooth = acc / degree
    cavity = np.einsum("ij,ij->i", smooth - pos, nor)
    tree = KDTree(n)
    for i in range(n):
        tree.insert(pos[i], i)
    tree.balance()
    return tree, cavity


def set_vertex_colors(mesh, color_fn):
    colors = np.empty((len(mesh.vertices), 4))
    for v in mesh.vertices:
        r, g, b = color_fn(v.co, v.normal)
        colors[v.index] = (r, g, b, 1.0)
    colors = np.clip(colors, 0, 1)
    loop_verts = np.empty(len(mesh.loops), dtype=np.int32)
    mesh.loops.foreach_get("vertex_index", loop_verts)
    attr = mesh.color_attributes.new("Col", 'BYTE_COLOR', 'CORNER')
    attr.data.foreach_set("color", colors[loop_verts].ravel())
    mesh.color_attributes.active_color = attr
    mesh.color_attributes.render_color_index = 0
    return [round(float(x), 4) for x in colors[loop_verts][:, :3].mean(axis=0)]


def make_material(name, roughness):
    mat = bpy.data.materials.new(name)
    try:
        mat.use_nodes = True
    except Exception:
        pass
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    col = nt.nodes.new("ShaderNodeVertexColor")
    col.layer_name = "Col"
    bsdf.inputs["Roughness"].default_value = roughness
    nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


# ----------------------------------------------------------------------------- foliage
def build_foliage(C, anchors, name):
    F = C["foliage"]
    # one unit icosphere, instanced with numpy (appending spheres to a growing bmesh is quadratic)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    unit_verts = np.array([v.co[:] for v in bm.verts])
    unit_faces = np.array([[v.index for v in f.verts] for f in bm.faces], dtype=np.int64)
    bm.free()
    all_verts, all_faces, offset = [], [], 0
    for pos, radius in anchors:
        base = pos + UP * radius * F["lift"]
        blobs = [(base, radius)]
        for _ in range(rng.randint(*F["sat_n"])):
            a = rng.uniform(0, 6.28)
            dist = radius * rng.uniform(*F["sat_dist"])
            off = Vector((math.cos(a) * F["xy_stretch"], math.sin(a) * F["xy_stretch"], rng.uniform(*F["sat_z"]))) * dist
            blobs.append((base + off, radius * rng.uniform(*F["sat_r"])))
        for center, r in blobs:
            squash = rng.uniform(*F["squash"])
            verts = unit_verts * np.array((r, r, r * squash))
            below = verts[:, 2] < 0                 # flatter underside: dome, not ball
            verts[below, 2] *= F["under"]
            all_verts.append(verts + np.array(center[:]))
            all_faces.append(unit_faces + offset)
            offset += len(unit_verts)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(np.concatenate(all_verts).tolist(), [], np.concatenate(all_faces).tolist())
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    voxel_union(obj, C["foliage_voxel"], 3)

    # organic lumps + soft leaf-cluster puffs. Normals are read once up front: reading v.normal while
    # writing v.co recomputes every normal per vertex (quadratic on large canopies).
    mesh = obj.data
    n = len(mesh.vertices)
    co = np.empty(n * 3)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    nor = np.empty(n * 3)
    mesh.vertices.foreach_get("normal", nor)
    nor = nor.reshape(n, 3)
    for i in range(n):
        p = Vector(co[i])
        d = noise.voronoi(p * F["puff_freq"])[0]
        puff = smoothstep((d[1] - d[0]) / 0.6)
        co[i] += nor[i] * (F["lump_amp"] * fbm(p * F["lump_freq"], 2) + F["puff_amp"] * (puff - 0.5))
    mesh.vertices.foreach_set("co", co.ravel())
    mesh.update()
    return obj


# ----------------------------------------------------------------------------- snow
def build_snow(src_obj, name, P, voxel, cull=None):
    """Snow shell grown from the up-facing faces of src_obj (dense mesh)."""
    thickness, falloff, sink = P["thickness"], P["falloff"], P["sink"]
    min_island = max(8, int(P["min_area"] / (voxel * voxel)))
    bm = bmesh.new()
    bm.from_mesh(src_obj.data)
    bm.normal_update()
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        thr = P["thr"] + P["thr_noise"] * noise.noise(c * 0.33)
        if f.normal.z < thr or (cull and cull(c)):
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context='FACES')

    bm.faces.ensure_lookup_table()                  # remove tiny patches
    seen, small = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        island, stack = [], [f]
        seen.add(f)
        while stack:
            cur = stack.pop()
            island.append(cur)
            for e in cur.edges:
                for nb in e.link_faces:
                    if nb not in seen:
                        seen.add(nb)
                        stack.append(nb)
        if len(island) < min_island:
            small.extend(island)
    if small:
        bmesh.ops.delete(bm, geom=small, context='FACES')

    for _ in range(8):                              # round off the stair-stepped patch outline
        moved = {}
        for v in bm.verts:
            if v.is_boundary:
                nb = [e.other_vert(v).co for e in v.link_edges if e.is_boundary]
                if len(nb) == 2:
                    moved[v] = v.co * 0.5 + (nb[0] + nb[1]) * 0.25
        for v, co in moved.items():
            v.co = co
    bm.normal_update()

    dist = {v: math.inf for v in bm.verts}          # distance from the patch border, along the surface
    heap = []
    for i, v in enumerate(bm.verts):
        if v.is_boundary:
            dist[v] = 0.0
            heap.append((0.0, i, v))
    heapq.heapify(heap)
    counter = len(heap)
    while heap:
        d, _, v = heapq.heappop(heap)
        if d > dist[v] or d > falloff:
            continue
        for e in v.link_edges:
            o = e.other_vert(v)
            nd = d + e.calc_length()
            if nd < dist[o]:
                dist[o] = nd
                counter += 1
                heapq.heappush(heap, (nd, counter, o))

    interior, origin = [], {}
    for v in bm.verts:
        x = min(dist[v] / falloff, 1.0)
        w = math.sqrt(max(0.0, 1.0 - (1.0 - x) ** 2))        # rounded lip, full on top
        t = thickness * (0.8 + 0.55 * noise.noise(v.co * 0.28))
        n = v.normal.copy()
        p0 = v.co.copy()
        v.co += (UP * 0.65 + n * 0.35) * t * w - n * sink * (1.0 - w)
        if x > 0.0:
            interior.append(v)
            origin[v] = (p0, n, 0.32 * t * w)
    for _ in range(P["smooth"]):
        bmesh.ops.smooth_vert(bm, verts=interior, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    for v in interior:                              # keep the snow above the surface it lies on
        p0, n, min_d = origin[v]
        d = (v.co - p0).dot(n)
        if d < min_d:
            v.co += n * (min_d - d)
    bm.normal_update()
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def join_meshes(objs, name):
    bm = bmesh.new()
    for o in objs:
        bm.from_mesh(o.data)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for o in objs:
        data = o.data
        bpy.data.objects.remove(o)
        bpy.data.meshes.remove(data)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


# ----------------------------------------------------------------------------- build
def build_tree(config, directory):
    global rng
    t0 = time.time()
    C = merged(DEFAULTS, config)
    name = C["name"]
    rng = random.Random(C["seed"])
    noise.seed_set(C["seed"])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    wip_path = os.path.join(directory, name + "_wip.blend")

    def checkpoint(stage):
        bpy.ops.wm.save_as_mainfile(filepath=wip_path, copy=True)
        print("TREE", name, "stage", stage, "saved, %.0fs" % (time.time() - t0), flush=True)

    # 1. bark: every tube fused into one watertight organic surface
    buf, anchors, exposed = build_skeleton(C)
    bark = buf.to_object(name + "_Bark")
    voxel_union(bark, C["bark_voxel"], 2)
    print("TREE bark dense tris", tri_count(bark.data), flush=True)
    checkpoint("bark")

    # 2. foliage masses
    foliage = build_foliage(C, anchors, name + "_Foliage")
    print("TREE foliage dense tris", tri_count(foliage.data), "clumps", len(anchors), flush=True)
    checkpoint("foliage")

    # 3. snow, grown from the dense surfaces
    bpy.context.view_layer.update()
    fm = foliage.data
    foliage_bvh = BVHTree.FromPolygons([v.co.copy() for v in fm.vertices], [tuple(p.vertices) for p in fm.polygons])

    def bark_snow_cull(c):
        if c.z < 0.2:
            return True
        loc, nor, _, d = foliage_bvh.find_nearest(c)
        return loc is not None and (c - loc).dot(nor) < 0.15      # hidden inside the canopy

    snow_canopy = build_snow(foliage, "SnowCanopy", C["snow_canopy"], C["foliage_voxel"])
    snow_bark = build_snow(bark, "SnowBark", C["snow_bark"], C["bark_voxel"], bark_snow_cull)
    share = C["snow_canopy_share"]
    decimate_to(snow_canopy, int(C["tri_budget"]["Snow"] * share))
    decimate_to(snow_bark, int(C["tri_budget"]["Snow"] * (1 - share)))
    snow = join_meshes([snow_canopy, snow_bark], name + "_Snow")
    checkpoint("snow")

    # 4. colour fields from the dense meshes, then reduce to the triangle budget
    bark_tree, bark_cav = cavity_lookup(bark.data)
    leaf_tree, leaf_cav = cavity_lookup(foliage.data, 10)
    decimate_to(bark, C["tri_budget"]["Bark"])
    decimate_to(foliage, C["tri_budget"]["Foliage"])

    # 5. scale so the top sits exactly at target_height (ground stays at z = 0)
    parts = [bark, foliage, snow]
    top = max(v.co.z for o in parts for v in o.data.vertices)
    scale = C["target_height"] / top
    inv = 1.0 / scale

    def bark_color(co, nor):
        p = co * inv
        cav = bark_cav[bark_tree.find(p)[1]]
        ridge = smoothstep(0.5 - cav / 0.10)                    # 0 in grooves, 1 on ridges
        col = lerp3(COL_BARK, COL_BARK_HI, ridge * (0.75 + 0.5 * fbm(p * 0.9, 2)))
        col = lerp3(col, (col[0] * 0.45, col[1] * 0.45, col[2] * 0.5), smoothstep(cav / 0.12))
        frost = 0.20 * smoothstep((nor.z - 0.15) / 0.7) + 0.06 * smoothstep(p.z / 30.0)
        col = lerp3(col, COL_BARK_FROST, frost * ridge)
        for spot, radius in exposed:                            # pale old wood at broken limbs
            d = (p - spot).length
            if d < radius:
                col = lerp3(col, COL_WOOD_EXPOSED, 0.85 * smoothstep(1.0 - d / radius) * (0.6 + 0.4 * ridge))
        return col

    def leaf_color(co, nor):
        p = co * inv
        cav = leaf_cav[leaf_tree.find(p)[1]]
        light = smoothstep(0.5 + nor.z * 0.5) * (0.75 + 0.5 * fbm(p * 0.35, 2))
        col = lerp3(COL_LEAF_DARK, COL_LEAF, smoothstep(light * 1.3))
        col = lerp3(col, COL_LEAF_HI, smoothstep(0.5 - cav / 0.09) * smoothstep(light) * 0.75)
        return lerp3(col, COL_LEAF_DARK, smoothstep(cav / 0.14) * 0.7)

    def snow_color(co, nor):
        shade = smoothstep(0.75 - nor.z) * 0.85 + 0.12 * (0.5 + fbm(co * inv * 0.5, 2))
        return lerp3(COL_SNOW, COL_SNOW_SHADE, min(shade, 1.0))

    materials = {"Bark": make_material("ElderBark", 0.92), "Foliage": make_material("FrostFoliage", 0.80),
                 "Snow": make_material("Snow", 0.55)}
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)
    stats = {"name": name, "seed": C["seed"], "target_height_studs": C["target_height"],
             "scale_applied": round(scale, 4), "foliage_clumps": len(anchors),
             "notes": C.get("notes", []), "parts": {}}
    lo, hi = Vector((1e9, 1e9, 1e9)), Vector((-1e9, -1e9, -1e9))
    for obj, key, fn in ((bark, "Bark", bark_color), (foliage, "Foliage", leaf_color), (snow, "Snow", snow_color)):
        obj.data.transform(Matrix.Scale(scale, 4))
        obj.data.update()
        mean_color = set_vertex_colors(obj.data, fn)
        obj.data.materials.append(materials[key])
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
        obj.data.update()
        bpy.context.scene.collection.objects.unlink(obj)
        collection.objects.link(obj)
        for v in obj.data.vertices:
            for a in range(3):
                lo[a] = min(lo[a], v.co[a])
                hi[a] = max(hi[a], v.co[a])
        stats["parts"][obj.name] = {"triangles": tri_count(obj.data), "vertices": len(obj.data.vertices),
                                    "material": materials[key].name, "mean_color_linear": mean_color}
    stats["total_triangles"] = sum(p["triangles"] for p in stats["parts"].values())
    stats["bbox_min"] = [round(x, 3) for x in lo]
    stats["bbox_max"] = [round(x, 3) for x in hi]
    stats["size_xyz"] = [round(hi[a] - lo[a], 3) for a in range(3)]

    # 6. save + export (meshes only: no ground, camera or lights exist in this scene)
    blend_path = os.path.join(directory, name + ".blend")
    glb_path = os.path.join(directory, name + ".glb")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = bark
    base_args = dict(filepath=glb_path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
    try:
        bpy.ops.export_scene.gltf(**base_args, export_vertex_color='ACTIVE')
        stats["vertex_color_export"] = "ACTIVE"
    except TypeError:
        bpy.ops.export_scene.gltf(**base_args)
        stats["vertex_color_export"] = "default"
    stats["seconds"] = round(time.time() - t0, 1)
    with open(os.path.join(directory, name + "_stats.json"), "w") as fh:
        json.dump(stats, fh, indent=2)
    if os.path.exists(wip_path):
        os.remove(wip_path)
    print("TREE STATS", json.dumps(stats), flush=True)
    print("TREE DONE", name, flush=True)


def run(config, directory):
    """Entry point for the per-tree scripts. Skips finished trees unless --force is passed."""
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    glb = os.path.join(directory, config["name"] + ".glb")
    if os.path.exists(glb) and "--force" not in args:
        print("TREE SKIP", config["name"], "already built (pass --force to rebuild)")
        return
    build_tree(config, directory)
