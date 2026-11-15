"""ElderTreeA - procedural frozen elder tree for Make Your Enemy!

Run:  blender --background --factory-startup --python generate_elder_tree_a.py -- <out_dir>

Outputs ElderTreeA.blend, ElderTreeA.glb and ElderTreeA_stats.json in <out_dir>.
Units: 1 Blender unit = 1 stud. Ground level is z = 0, tree top is z = TARGET_HEIGHT.
"""
import bpy, bmesh, heapq, json, math, os, random, sys, time
import numpy as np
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

# ----------------------------------------------------------------------------- config
SEED = 7
TARGET_HEIGHT = 40.0
TRI_BUDGET = {"Bark": 13000, "Foliage": 14000, "Snow": 11000}

BARK_VOXEL = 0.15
FOLIAGE_VOXEL = 0.24

TRUNK_RIDGES = 9
TRUNK_TWIST = 0.115          # radians per unit of height
TRUNK_RIDGE_AMP = 0.13
BUTTRESS_AMP = 1.5
BUTTRESS_HEIGHT = 2.6
BUTTRESS_WIDTH = 0.30        # radians

TRUNK_POINTS = [(0.0, 0.0, -0.9), (0.2, 0.0, 1.5), (1.1, 0.4, 5.5), (-0.7, 1.0, 10.0),
                (-0.3, -0.4, 14.5), (1.1, 0.2, 18.5), (1.7, 0.7, 21.0)]
TRUNK_RADII = [3.3, 3.1, 2.75, 2.5, 2.3, 2.15, 1.85]

# (start, end, r0, r1, arch) - main limbs, hand placed for an asymmetric silhouette
LIMBS = [
    ((1.3, 0.5, 19.5), (4.5, 2.0, 33.5), 1.55, 0.50, 0.6),
    ((0.9, 0.2, 18.5), (-11.5, -2.5, 28.5), 1.45, 0.42, 2.2),
    ((1.2, 0.6, 19.0), (1.5, 10.5, 30.0), 1.30, 0.40, 1.8),
    ((1.3, 0.3, 19.0), (9.5, -7.0, 27.5), 1.35, 0.40, 1.6),
    ((-0.5, 0.3, 12.5), (-9.5, -8.0, 20.5), 1.00, 0.32, -0.6),
    ((0.0, 0.2, 15.5), (8.5, 6.5, 22.5), 0.85, 0.30, -1.0),
]

ROOT_ANGLES_DEG = [8, 52, 97, 148, 196, 238, 287, 331]
ROOT_SIZES = [1.15, 0.8, 1.05, 0.9, 1.2, 0.75, 1.0, 0.85]

COL_BARK = (0.026, 0.019, 0.017)
COL_BARK_HI = (0.085, 0.062, 0.052)
COL_BARK_FROST = (0.42, 0.50, 0.58)
COL_LEAF_DARK = (0.012, 0.055, 0.070)
COL_LEAF = (0.035, 0.150, 0.150)
COL_LEAF_HI = (0.240, 0.470, 0.440)
COL_SNOW = (0.92, 0.95, 1.00)
COL_SNOW_SHADE = (0.52, 0.66, 0.88)

rng = random.Random(SEED)
UP = Vector((0.0, 0.0, 1.0))


def out_dir():
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        if args:
            return os.path.abspath(args[0])
    return os.path.dirname(os.path.abspath(__file__))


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


def add_tube(buf, pts, radii, segments, profile=None, first_normal=None, start_cap=0.5):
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
    buf.verts.append(tuple(pts[-1] + tangents[-1] * radii[-1] * 0.9))
    last = base + (n - 1) * segments
    for j in range(segments):
        k = (j + 1) % segments
        buf.faces.append((start_c, base + k, base + j))
        buf.faces.append((end_c, last + j, last + k))


def trunk_profile(theta, pos, radius):
    z = pos.z
    psi = theta + TRUNK_TWIST * z + 0.35 * math.sin(z * 0.31 + 1.3)
    groove = abs(math.sin(0.5 * TRUNK_RIDGES * psi))
    ridge = TRUNK_RIDGE_AMP * (groove ** 0.75 - 0.62)
    fine = 0.028 * math.sin(23 * psi + z * 0.9)
    lobes = 0.0
    for ang, size in zip(ROOT_ANGLES_DEG, ROOT_SIZES):
        diff = (theta - math.radians(ang) + math.pi) % (2 * math.pi) - math.pi
        lobes = max(lobes, size * math.exp(-(diff / BUTTRESS_WIDTH) ** 2))
    buttress = BUTTRESS_AMP * math.exp(-max(z, 0.0) / BUTTRESS_HEIGHT) * lobes
    return radius * (1.0 + ridge + fine) + buttress


def make_limb_profile(ridges, amp, twist):
    phase = rng.uniform(0, 6.28)

    def profile(theta, pos, radius):
        psi = theta + twist * (pos.x + pos.y + pos.z) * 0.6 + phase
        return radius * (1.0 + amp * (abs(math.sin(0.5 * ridges * psi)) ** 0.8 - 0.6))
    return profile


# ----------------------------------------------------------------------------- skeleton
def build_skeleton():
    """Returns (bark MeshBuffer, list of foliage anchors (pos, radius))."""
    buf = MeshBuffer()
    anchors = []

    trunk_pts, trunk_r = catmull_path(TRUNK_POINTS, TRUNK_RADII, 10)
    add_tube(buf, trunk_pts, trunk_r, 72, trunk_profile, Vector((1, 0, 0)), start_cap=0.05)

    # broken branch stubs / knots give the trunk some history
    for z_frac, ang_deg in ((0.34, 205), (0.52, 40), (0.66, 300)):
        i0 = int(z_frac * (len(trunk_pts) - 1))
        ang = math.radians(ang_deg)
        d = Vector((math.cos(ang), math.sin(ang), 0.45)).normalized()
        spts, sr = grow_path(trunk_pts[i0] + d * trunk_r[i0] * 0.55, d, trunk_r[i0] * 0.75, 0.95, 0.5, wander=0.12)
        sr[0] = 1.25
        add_tube(buf, spts, sr, 14, make_limb_profile(4, 0.08, 0.3))

    # roots: buttress fins that flow out of the trunk lobes and dive into the ground
    for ang_deg, size in zip(ROOT_ANGLES_DEG, ROOT_SIZES):
        ang = math.radians(ang_deg)
        radial = Vector((math.cos(ang), math.sin(ang), 0))
        side = Vector((-radial.y, radial.x, 0))
        reach = rng.uniform(9.0, 12.0) * size ** 0.7
        bend = rng.uniform(-1, 1)
        rho = [0.6, 2.7, 4.6, 4.6 + 0.42 * (reach - 4.6), 4.6 + 0.78 * (reach - 4.6), reach]
        zs = [3.7 * size, 2.4 * size, 1.25 * size, 0.55, 0.22, -0.6]
        rad = [1.5 * size, 1.4 * size, 1.15 * size, 0.8 * size, 0.5 * size, 0.2]
        ctrl = []
        for i in range(len(rho)):
            wiggle = bend * 0.03 * rho[i] ** 2 + rng.uniform(-0.6, 0.6) * (i > 1)
            ctrl.append(radial * rho[i] + side * wiggle + UP * zs[i])
        pts, radii = catmull_path(ctrl, rad, 6)
        add_tube(buf, pts, radii, 18, make_limb_profile(4, 0.07, 0.25))
        if size > 0.88:  # secondary root forking off the main one
            i0 = int(len(pts) * 0.5)
            fork_dir = tangent_at(pts, i0) + side * rng.choice((-1, 1)) * 0.85
            fork_dir.z = 0.0
            fork_dir.normalize()
            fork_len = rng.uniform(3.2, 4.6)
            fpts = [pts[i0] + fork_dir * fork_len * t + UP * (-0.02 - 0.75 * t * t) for t in (0, 0.33, 0.66, 1.0)]
            fpts, fr = catmull_path(fpts, [radii[i0] * 0.8, radii[i0] * 0.68, radii[i0] * 0.48, 0.18], 5)
            add_tube(buf, fpts, fr, 12)

    # limbs, secondary and tertiary branches
    golden = math.radians(137.5)
    for li, (start, end, r0, r1, arch) in enumerate(LIMBS):
        pts, radii = limb_path(start, end, r0, r1, arch)
        add_tube(buf, pts, radii, 26, make_limb_profile(5, 0.085, 0.3))
        length = (Vector(end) - Vector(start)).length
        anchors.append((pts[-1].copy(), rng.uniform(3.0, 3.5)))
        azimuth = rng.uniform(0, 6.28)
        for t in (0.42, 0.60, 0.78, 0.93):
            i0 = int(t * (len(pts) - 1))
            tan = tangent_at(pts, i0)
            azimuth += golden
            perp = tan.orthogonal().normalized()
            perp = Matrix.Rotation(azimuth, 3, tan) @ perp
            if perp.z < -0.2:           # never grow straight down
                perp.z *= -0.4
            d = (tan * math.cos(math.radians(52)) + perp * math.sin(math.radians(52)) + UP * 0.22).normalized()
            sec_len = length * rng.uniform(0.30, 0.42) * (1.15 - 0.35 * t)
            sr0 = radii[i0] * 0.62
            spts, sr = grow_path(pts[i0], d, sec_len, sr0, 0.22)
            sr[0], sr[1] = sr0 * 1.35, sr0 * 1.12       # flared collar for a smooth junction
            add_tube(buf, spts, sr, 12)
            anchors.append((spts[-1].copy(), rng.uniform(2.3, 2.9)))
            # one tertiary twig
            j0 = int(rng.uniform(0.45, 0.65) * (len(spts) - 1))
            stan = tangent_at(spts, j0)
            tperp = Matrix.Rotation(rng.uniform(0, 6.28), 3, stan) @ stan.orthogonal().normalized()
            td = (stan * 0.6 + tperp * 0.8 + UP * 0.25).normalized()
            tpts, tr = grow_path(spts[j0], td, rng.uniform(2.2, 3.2), sr[j0] * 0.7, 0.19, wander=0.3)
            tr[0] = sr[j0] * 0.95
            add_tube(buf, tpts, tr, 8)
            if rng.random() < 0.85:
                anchors.append((tpts[-1].copy(), rng.uniform(1.7, 2.2)))
    return buf, anchors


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


def copy_object(obj, name):
    new = bpy.data.objects.new(name, obj.data.copy())
    bpy.context.scene.collection.objects.link(new)
    return new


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
    loop_verts = np.empty(len(mesh.loops), dtype=np.int32)
    mesh.loops.foreach_get("vertex_index", loop_verts)
    attr = mesh.color_attributes.new("Col", 'BYTE_COLOR', 'CORNER')
    attr.data.foreach_set("color", np.clip(colors[loop_verts], 0, 1).ravel())
    mesh.color_attributes.active_color = attr
    mesh.color_attributes.render_color_index = 0


def finish_mesh(obj):
    mesh = obj.data
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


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
def build_foliage(anchors):
    bm = bmesh.new()
    for pos, radius in anchors:
        blobs = [(pos + UP * radius * 0.3, radius)]
        for _ in range(rng.randint(3, 5)):
            a = rng.uniform(0, 6.28)
            off = Vector((math.cos(a), math.sin(a), rng.uniform(-0.3, 0.8))) * radius * rng.uniform(0.55, 0.95)
            blobs.append((pos + UP * radius * 0.3 + off, radius * rng.uniform(0.5, 0.78)))
        for center, r in blobs:
            squash = rng.uniform(0.82, 1.0)
            mat = Matrix.Translation(center) @ Matrix.Diagonal((r, r, r * squash, 1.0))
            verts = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0, matrix=mat)["verts"]
            for v in verts:                        # flatter underside: dome, not ball
                dz = v.co.z - center.z
                if dz < 0:
                    v.co.z = center.z + dz * 0.75
    mesh = bpy.data.meshes.new("ElderTreeA_Foliage")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("ElderTreeA_Foliage", mesh)
    bpy.context.scene.collection.objects.link(obj)
    voxel_union(obj, FOLIAGE_VOXEL, 3)

    # organic lumps + scalloped leaf-cluster puffs
    mesh = obj.data
    for v in mesh.vertices:
        p = v.co
        d = noise.voronoi(p * 0.5)[0]
        puff = smoothstep((d[1] - d[0]) / 0.6)
        disp = 0.5 * fbm(p * 0.17, 2) + 0.5 * (puff - 0.5)
        v.co = p + v.normal * disp
    mesh.update()
    return obj


# ----------------------------------------------------------------------------- snow
def build_snow(src_obj, name, thr_base, thr_noise, thickness, falloff, sink, min_island, cull=None, smooth=5):
    """Snow shell grown from the up-facing faces of src_obj (dense mesh)."""
    bm = bmesh.new()
    bm.from_mesh(src_obj.data)
    bm.normal_update()
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        thr = thr_base + thr_noise * noise.noise(c * 0.33)
        if f.normal.z < thr or (cull and cull(c)):
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context='FACES')

    # remove tiny patches
    bm.faces.ensure_lookup_table()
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
    # round off the stair-stepped patch outline
    for _ in range(8):
        moved = {}
        for v in bm.verts:
            if v.is_boundary:
                nb = [e.other_vert(v).co for e in v.link_edges if e.is_boundary]
                if len(nb) == 2:
                    moved[v] = v.co * 0.5 + (nb[0] + nb[1]) * 0.25
        for v, co in moved.items():
            v.co = co
    bm.normal_update()

    # distance from the patch border, along the surface
    dist = {v: math.inf for v in bm.verts}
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

    interior = []
    for v in bm.verts:
        x = min(dist[v] / falloff, 1.0)
        w = math.sqrt(max(0.0, 1.0 - (1.0 - x) ** 2))        # rounded lip, full on top
        t = thickness * (0.8 + 0.55 * noise.noise(v.co * 0.28))
        n = v.normal.copy()
        v.co += (UP * 0.65 + n * 0.35) * t * w - n * sink * (1.0 - w)
        if x > 0.0:
            interior.append(v)
    for _ in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=interior, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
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


# ----------------------------------------------------------------------------- main
def main():
    t0 = time.time()
    noise.seed_set(SEED)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    directory = out_dir()

    # 1. bark: every tube fused into one watertight organic surface
    buf, anchors = build_skeleton()
    bark = buf.to_object("ElderTreeA_Bark")
    voxel_union(bark, BARK_VOXEL, 2)
    print("ELDER bark dense tris", tri_count(bark.data))

    # 2. foliage masses
    foliage = build_foliage(anchors)
    print("ELDER foliage dense tris", tri_count(foliage.data))

    # 3. snow, grown from the dense surfaces
    bpy.context.view_layer.update()
    fm = foliage.data
    foliage_bvh = BVHTree.FromPolygons([v.co.copy() for v in fm.vertices], [tuple(p.vertices) for p in fm.polygons])

    def bark_snow_cull(c):
        if c.z < 0.2:
            return True
        loc, nor, _, d = foliage_bvh.find_nearest(c)
        return loc is not None and (c - loc).dot(nor) < 0.15      # hidden inside the canopy

    snow_canopy = build_snow(foliage, "SnowCanopy", 0.20, 0.20, 1.45, 1.7, 0.30, 120, smooth=10)
    snow_bark = build_snow(bark, "SnowBark", 0.50, 0.30, 0.55, 0.6, 0.12, 140, bark_snow_cull, smooth=6)
    canopy_tris, bark_tris = tri_count(snow_canopy.data), tri_count(snow_bark.data)
    print("ELDER snow dense tris canopy/bark", canopy_tris, bark_tris)
    share = 0.68
    decimate_to(snow_canopy, int(TRI_BUDGET["Snow"] * share))
    decimate_to(snow_bark, int(TRI_BUDGET["Snow"] * (1 - share)))
    snow = join_meshes([snow_canopy, snow_bark], "ElderTreeA_Snow")

    # 4. colour fields from the dense meshes, then reduce to the triangle budget
    bark_tree, bark_cav = cavity_lookup(bark.data)
    leaf_tree, leaf_cav = cavity_lookup(foliage.data, 10)
    decimate_to(bark, TRI_BUDGET["Bark"])
    decimate_to(foliage, TRI_BUDGET["Foliage"])

    # 5. scale so the top sits exactly at TARGET_HEIGHT (ground stays at z = 0)
    parts = [bark, foliage, snow]
    top = max(v.co.z for o in parts for v in o.data.vertices)
    scale = TARGET_HEIGHT / top
    inv = 1.0 / scale

    def bark_color(co, nor):
        p = co * inv
        cav = bark_cav[bark_tree.find(p)[1]]
        ridge = smoothstep(0.5 - cav / 0.10)                    # 0 in grooves, 1 on ridges
        col = lerp3(COL_BARK, COL_BARK_HI, ridge * (0.75 + 0.5 * fbm(p * 0.9, 2)))
        col = lerp3(col, (col[0] * 0.45, col[1] * 0.45, col[2] * 0.5), smoothstep(cav / 0.12))
        frost = 0.20 * smoothstep((nor.z - 0.15) / 0.7) + 0.06 * smoothstep(p.z / 30.0)
        return lerp3(col, COL_BARK_FROST, frost * ridge)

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
    collection = bpy.data.collections.new("ElderTreeA")
    bpy.context.scene.collection.children.link(collection)
    stats = {"seed": SEED, "target_height_studs": TARGET_HEIGHT, "scale_applied": round(scale, 4), "parts": {}}
    lo, hi = Vector((1e9, 1e9, 1e9)), Vector((-1e9, -1e9, -1e9))
    for obj, key, fn in ((bark, "Bark", bark_color), (foliage, "Foliage", leaf_color), (snow, "Snow", snow_color)):
        obj.data.transform(Matrix.Scale(scale, 4))
        obj.data.update()
        set_vertex_colors(obj.data, fn)
        obj.data.materials.append(materials[key])
        finish_mesh(obj)
        bpy.context.scene.collection.objects.unlink(obj)
        collection.objects.link(obj)
        for v in obj.data.vertices:
            for a in range(3):
                lo[a] = min(lo[a], v.co[a])
                hi[a] = max(hi[a], v.co[a])
        stats["parts"][obj.name] = {"triangles": tri_count(obj.data), "vertices": len(obj.data.vertices),
                                    "material": materials[key].name}
    stats["total_triangles"] = sum(p["triangles"] for p in stats["parts"].values())
    stats["bbox_min"] = [round(x, 3) for x in lo]
    stats["bbox_max"] = [round(x, 3) for x in hi]
    stats["size_xyz"] = [round(hi[a] - lo[a], 3) for a in range(3)]

    # 6. save + export
    blend_path = os.path.join(directory, "ElderTreeA.blend")
    glb_path = os.path.join(directory, "ElderTreeA.glb")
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
    with open(os.path.join(directory, "ElderTreeA_stats.json"), "w") as fh:
        json.dump(stats, fh, indent=2)
    print("ELDER STATS", json.dumps(stats))
    print("ELDER DONE")


main()
