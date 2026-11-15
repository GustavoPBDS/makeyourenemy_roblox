"""Modelling helpers for the BossGate (Make Your Enemy!).

Conventions: X right, Z up, the gate front faces -Y. 1 unit = 1 stud.
"Relief coordinates" are (x, z, h): a point on a vertical plane plus its height above it.
A Frame maps them to the world: Frame(y0, -1) is a plane facing the viewer (-Y).
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise
from mathutils.geometry import tessellate_polygon


# ---------------------------------------------------------------- materials
def srgb(r, g, b):
    def lin(c):
        c /= 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b))


def mat(col, metal, rough, bump):
    """A surface kind: linear colour and (metallic, roughness, bump strength)."""
    return (tuple(col), (metal, rough, bump))


class Frame:
    def __init__(self, y0, sign=-1.0):
        self.y0, self.sign = y0, sign

    def world(self, r):
        r = np.asarray(r, float)
        out = np.empty(r.shape)
        out[..., 0] = r[..., 0]
        out[..., 1] = self.y0 + self.sign * r[..., 2]
        out[..., 2] = r[..., 1]
        return out


# ---------------------------------------------------------------- mesh buffer
class Buf:
    """Accumulates pieces: vertices, faces and a material per face."""

    def __init__(self):
        self.v, self.f, self.c, self.p, self.n = [], [], [], [], 0

    def add(self, verts, faces, m):
        verts = np.asarray(verts, float).reshape(-1, 3)
        off = self.n
        self.v.append(verts)
        self.n += len(verts)
        for f in faces:
            self.f.append(tuple(int(i) + off for i in f))
        self.c.extend([m[0]] * len(faces))
        self.p.extend([m[1]] * len(faces))

    def add_colored(self, verts, faces, cols, pbr):
        verts = np.asarray(verts, float).reshape(-1, 3)
        off = self.n
        self.v.append(verts)
        self.n += len(verts)
        for f in faces:
            self.f.append(tuple(int(i) + off for i in f))
        self.c.extend([tuple(c) for c in cols])
        self.p.extend([pbr] * len(faces))

    def verts(self):
        return np.concatenate(self.v) if self.v else np.zeros((0, 3))

    def extend(self, other, mirror_x=False, mirror_y=False):
        verts = other.verts().copy()
        flip = False
        if mirror_x:
            verts[:, 0] *= -1
            flip = not flip
        if mirror_y:
            verts[:, 1] *= -1
            flip = not flip
        off = self.n
        self.v.append(verts)
        self.n += len(verts)
        for f in other.f:
            g = tuple(i + off for i in f)
            self.f.append(g[::-1] if flip else g)
        self.c.extend(other.c)
        self.p.extend(other.p)

    def to_object(self, name, collection, sharp_angle=35.0):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts().tolist(), [], self.f)
        mesh.update()
        mesh.validate()
        write_attributes(mesh, self.c, self.p)
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(sharp_angle))
        obj = bpy.data.objects.new(name, mesh)
        collection.objects.link(obj)
        return obj


def write_attributes(mesh, face_cols, face_pbr):
    """Per-corner 'Col' (rgb) and 'Pbr' (metallic, roughness, bump) from per-face values."""
    totals = np.empty(len(mesh.polygons), dtype=np.int32)
    mesh.polygons.foreach_get("loop_total", totals)
    for attr_name, values in (("Col", face_cols), ("Pbr", face_pbr)):
        data = np.ones((len(values), 4), dtype=np.float32)
        data[:, :3] = np.asarray(values, dtype=np.float32).reshape(-1, 3)
        attr = mesh.color_attributes.get(attr_name) or mesh.color_attributes.new(attr_name, 'FLOAT_COLOR', 'CORNER')
        attr.data.foreach_set("color", np.repeat(data, totals, axis=0).ravel())


def fill_attributes(mesh, m):
    count = len(mesh.polygons)
    write_attributes(mesh, [m[0]] * count, [m[1]] * count)


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


# ---------------------------------------------------------------- orientation
def signed_volume(verts, faces):
    total = 0.0
    quads = np.array([f for f in faces if len(f) == 4], dtype=np.int64).reshape(-1, 4)
    if len(quads):
        a, b, c, d = (verts[quads[:, i]] for i in range(4))
        total += np.einsum("ij,ij->", a, np.cross(b, c)) + np.einsum("ij,ij->", a, np.cross(c, d))
    for f in faces:
        if len(f) != 4:
            a = verts[f[0]]
            for i in range(1, len(f) - 1):
                total += float(np.dot(a, np.cross(verts[f[i]], verts[f[i + 1]])))
    return total / 6.0


def add_solid(buf, verts, faces, m, virtual=()):
    """Adds a piece whose faces (plus the virtual ones) form a consistently wound closed solid."""
    verts = np.asarray(verts, float).reshape(-1, 3)
    centre = verts.mean(axis=0)
    if signed_volume(verts - centre, list(faces) + list(virtual)) < 0:
        faces = [tuple(f[::-1]) for f in faces]
    buf.add(verts, faces, m)


def sweep_faces(n, k, closed):
    """Faces for n rings of k points. Open rings get virtual bottom faces (for orientation only)."""
    faces, virtual = [], []
    for i in range(n - 1):
        for j in range(k if closed else k - 1):
            j2 = (j + 1) % k
            faces.append((i * k + j, i * k + j2, (i + 1) * k + j2, (i + 1) * k + j))
        if not closed:
            virtual.append((i * k, (i + 1) * k, (i + 1) * k + k - 1, i * k + k - 1))
    faces.append(tuple(range(k - 1, -1, -1)))
    faces.append(tuple((n - 1) * k + j for j in range(k)))
    return faces, virtual


# ---------------------------------------------------------------- paths
def catmull(ctrl, n=12):
    """Catmull-Rom through the control rows (any number of columns)."""
    p = np.asarray(ctrl, float)
    if p.ndim == 1:
        p = p[:, None]
    ext = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    t = np.linspace(0, 1, n, endpoint=False)[:, None]
    out = []
    for i in range(len(p) - 1):
        p0, p1, p2, p3 = ext[i:i + 4]
        out.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                          + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(p[-1:])
    return np.vstack(out)


def arc_length(path):
    d = np.linalg.norm(np.diff(path, axis=0), axis=1)
    return np.concatenate([[0.0], np.cumsum(d)])


def resample(path, step):
    path = np.asarray(path, float)
    s = arc_length(path[:, :3] if path.shape[1] > 3 else path)
    count = max(int(math.ceil(s[-1] / step)), 2)
    target = np.linspace(0, s[-1], count + 1)
    return np.stack([np.interp(target, s, path[:, i]) for i in range(path.shape[1])], axis=1)


def tangents(path):
    t = np.gradient(path, axis=0)
    length = np.linalg.norm(t, axis=1, keepdims=True)
    return t / np.maximum(length, 1e-9)


def spiral_from(point, tangent, radius, turns, side, shrink=0.9, n=None):
    """Spiral that starts at point with the given tangent and curls to the left (side=1) or right (-1)."""
    point, tangent = np.asarray(point, float), np.asarray(tangent, float)
    tangent = tangent / np.linalg.norm(tangent)
    normal = np.array([-tangent[1], tangent[0]]) * side
    centre = point + normal * radius
    a0 = math.atan2(point[1] - centre[1], point[0] - centre[0])
    n = n or int(40 * turns) + 8
    t = np.linspace(0, 1, n)
    angle = a0 + side * 2 * math.pi * turns * t
    r = radius * (1 - shrink * t)
    return np.stack([centre[0] + r * np.cos(angle), centre[1] + r * np.sin(angle)], axis=1)


def scroll_path(ctrl, radius, turns, side, step=0.05):
    """Smooth path through ctrl that ends in a spiral curl."""
    lead = catmull(ctrl, 14)
    tail = spiral_from(lead[-1], lead[-1] - lead[-2], radius, turns, side)
    return resample(np.vstack([lead, tail[1:]]), step)


def taper(n, w0, w1, power=1.0):
    t = np.linspace(0, 1, n)
    return w1 + (w0 - w1) * (1 - t) ** power


# ---------------------------------------------------------------- relief pieces
FRONT = Frame(0.0, -1.0)


def relief_tube(buf, path, w, m, frame, hs=0.8, k=6):
    """Half-tube lying on the frame plane. path: (n,2) in (x,z); w: half-width (scalar or n). k=2 gives a ridged blade."""
    path = np.asarray(path, float)
    n = len(path)
    w = np.maximum(np.broadcast_to(np.asarray(w, float), (n,)), 0.004)
    t = tangents(path)
    normal = np.stack([-t[:, 1], t[:, 0]], axis=1)
    a = np.linspace(0, math.pi, k + 1)
    rings = np.empty((n, k + 1, 3))
    rings[:, :, 0] = path[:, 0:1] + normal[:, 0:1] * w[:, None] * np.cos(a)[None, :]
    rings[:, :, 1] = path[:, 1:2] + normal[:, 1:2] * w[:, None] * np.cos(a)[None, :]
    rings[:, :, 2] = w[:, None] * hs * np.sin(a)[None, :]
    faces, virtual = sweep_faces(n, k + 1, False)
    add_solid(buf, frame.world(rings), faces, m, virtual)


def blade(buf, p0, p1, w, m, frame, h=0.5, bend=0.0, n=7, belly=0.35):
    """Pointed leaf/ray from p0 to p1 with a central ridge. bend curves it sideways (fraction of the length)."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    d = p1 - p0
    side = np.array([-d[1], d[0]])
    t = np.linspace(0, 1, n)[:, None]
    path = p0 + d * t + side * bend * np.sin(math.pi * t) * 0.5
    tt = t[:, 0]
    width = w * np.where(tt < belly, 0.55 + 0.45 * tt / belly, 1.0 - ((tt - belly) / (1 - belly)) ** 1.6)
    relief_tube(buf, path, width, m, frame, hs=h, k=2)


def star(buf, c, radii, m, frame, w=0.05, h=0.6, rot=0.0, centre=True):
    """Star made of ridged blades. radii: one length per point, spread evenly."""
    c = np.asarray(c, float)
    for i, r in enumerate(radii):
        a = rot + 2 * math.pi * i / len(radii) + math.pi / 2
        blade(buf, c, c + r * np.array([math.cos(a), math.sin(a)]), w, m, frame, h=h, n=5, belly=0.2)
    if centre:
        dome(buf, c, w * 1.25, m, frame, hs=0.9, segs=8, rings=3)


def dome(buf, c, r, m, frame, hs=0.6, segs=12, rings=4, stretch=(1.0, 1.0), rot=0.0):
    phi = (np.arange(rings) / rings) * (math.pi / 2)
    a = np.arange(segs) / segs * 2 * math.pi
    ca, sa = math.cos(rot), math.sin(rot)
    verts = []
    for p in phi:
        lx = r * math.cos(p) * np.cos(a) * stretch[0]
        lz = r * math.cos(p) * np.sin(a) * stretch[1]
        verts.append(np.stack([c[0] + lx * ca - lz * sa, c[1] + lx * sa + lz * ca,
                               np.full(segs, r * hs * math.sin(p))], axis=1))
    verts.append(np.array([[c[0], c[1], r * hs]]))
    verts = np.vstack(verts)
    faces = []
    for i in range(rings - 1):
        for j in range(segs):
            j2 = (j + 1) % segs
            faces.append((i * segs + j, i * segs + j2, (i + 1) * segs + j2, (i + 1) * segs + j))
    top = rings * segs
    for j in range(segs):
        faces.append(((rings - 1) * segs + j, (rings - 1) * segs + (j + 1) % segs, top))
    add_solid(buf, frame.world(verts), faces, m, [tuple(range(segs - 1, -1, -1))])


def gem(buf, c, w, length, m, frame, depth=0.1, rot=0.0, table=0.42):
    """Faceted diamond: w wide, length tall (before rotation)."""
    ca, sa = math.cos(rot), math.sin(rot)
    base = np.array([[w / 2, 0], [0, length / 2], [-w / 2, 0], [0, -length / 2]])
    base = np.stack([base[:, 0] * ca - base[:, 1] * sa, base[:, 0] * sa + base[:, 1] * ca], axis=1)
    rings = []
    for scale, h in ((1.0, 0.0), (0.92, depth * 0.45), (table, depth)):
        rings.append(np.column_stack([c[0] + base[:, 0] * scale, c[1] + base[:, 1] * scale, np.full(4, h)]))
    verts = np.vstack(rings)
    faces = []
    for i in range(2):
        for j in range(4):
            j2 = (j + 1) % 4
            faces.append((i * 4 + j, i * 4 + j2, (i + 1) * 4 + j2, (i + 1) * 4 + j))
    faces.append((8, 9, 10, 11))
    add_solid(buf, frame.world(verts), faces, m, [(3, 2, 1, 0)])


def polygon_area(poly):
    x, z = poly[:, 0], poly[:, 1]
    return 0.5 * float(np.sum(x * np.roll(z, -1) - np.roll(x, -1) * z))


def offset_poly(poly, d):
    """Moves the outline of a CCW polygon inward by d (mitred)."""
    prev, nxt = np.roll(poly, 1, axis=0), np.roll(poly, -1, axis=0)

    def left(v):
        length = np.linalg.norm(v, axis=1, keepdims=True)
        v = v / np.maximum(length, 1e-9)
        return np.stack([-v[:, 1], v[:, 0]], axis=1)

    n1, n2 = left(poly - prev), left(nxt - poly)
    bis = n1 + n2
    length = np.linalg.norm(bis, axis=1, keepdims=True)
    bis = bis / np.maximum(length, 1e-9)
    cos_half = np.clip(np.einsum("ij,ij->i", bis, n1), 0.35, 1.0)[:, None]
    return poly + bis * d / cos_half


def prism(buf, poly, h0, h1, m, frame, bevel=0.0, back=False):
    """Extrudes a polygon (x,z) from height h0 to h1 above the frame; the h1 cap is chamfered by bevel."""
    poly = np.asarray(poly, float)
    if polygon_area(poly) < 0:
        poly = poly[::-1]
    k = len(poly)
    tris = []
    for tri in tessellate_polygon([[Vector((p[0], p[1], 0.0)) for p in poly]]):
        a, b, c = (poly[i] for i in tri)
        cross = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        tris.append(tuple(tri) if cross > 0 else tuple(tri[::-1]))
    ring_a = np.column_stack([poly, np.full(k, h0)])
    faces, virtual = [], []
    if bevel > 0:
        direction = 1.0 if h1 > h0 else -1.0
        ring_b = np.column_stack([poly, np.full(k, h1 - direction * bevel)])
        ring_c = np.column_stack([offset_poly(poly, bevel), np.full(k, h1)])
        verts = np.vstack([ring_a, ring_b, ring_c])
        top = 2 * k
        for i in range(k):
            j = (i + 1) % k
            faces.append((k + j, k + i, i, j))
            faces.append((top + j, top + i, k + i, k + j))
    else:
        verts = np.vstack([ring_a, np.column_stack([poly, np.full(k, h1)])])
        top = k
        for i in range(k):
            j = (i + 1) % k
            faces.append((k + j, k + i, i, j))
    faces += [tuple(top + i for i in tri) for tri in tris]
    back_faces = [tuple(tri[::-1]) for tri in tris]
    if back:
        faces += back_faces
    else:
        virtual = back_faces
    add_solid(buf, frame.world(verts), faces, m, virtual)


def rect(buf, x0, x1, z0, z1, h, m, frame, bevel=0.02):
    prism(buf, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], 0.0, h, m, frame, bevel)


def slab(buf, poly, half_depth, m, bevel=0.03, y=0.0):
    """Polygon (x,z) extruded through the gate, chamfered on both faces."""
    prism(buf, poly, -half_depth, 0.0, m, Frame(y - half_depth, -1.0), bevel)
    prism(buf, poly, -half_depth, 0.0, m, Frame(y + half_depth, 1.0), bevel)


def arc_band(r0, r1, cz, a0, a1, n=48):
    """Polygon between two radii of a circle centred at (0, cz); angles from the vertical, in radians."""
    a = np.linspace(a0, a1, n)
    inner = np.stack([r0 * np.sin(a), cz + r0 * np.cos(a)], axis=1)
    outer = np.stack([r1 * np.sin(a[::-1]), cz + r1 * np.cos(a[::-1])], axis=1)
    return np.vstack([inner, outer])


def ngon(c, radii, rot=0.0):
    a = rot + np.arange(len(radii)) / len(radii) * 2 * math.pi
    return np.stack([c[0] + np.asarray(radii) * np.cos(a), c[1] + np.asarray(radii) * np.sin(a)], axis=1)


# ---------------------------------------------------------------- 3D pieces
def box(buf, x0, x1, y0, y1, z0, z1, m, bevel=0.03):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((x0 + (v.co.x + 0.5) * (x1 - x0), y0 + (v.co.y + 0.5) * (y1 - y0), z0 + (v.co.z + 0.5) * (z1 - z0)))
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect='EDGES', profile=0.5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.verts.ensure_lookup_table()
    buf.add([v.co[:] for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], m)
    bm.free()


def tube3d(buf, path, r, m, k=8, squash=None):
    """Closed tube along a 3D path. squash=(axis vector, factor) flattens the section."""
    path = np.asarray(path, float)
    n = len(path)
    r = np.maximum(np.broadcast_to(np.asarray(r, float), (n,)), 0.003)
    t = tangents(path)
    ref = np.array([0.0, 1.0, 0.0]) if abs(t[0][1]) < 0.9 else np.array([1.0, 0.0, 0.0])
    normal = np.cross(t[0], ref)
    normal /= np.linalg.norm(normal)
    a = np.arange(k) / k * 2 * math.pi
    rings = np.empty((n, k, 3))
    for i in range(n):
        normal = normal - t[i] * np.dot(normal, t[i])
        normal /= max(np.linalg.norm(normal), 1e-9)
        binormal = np.cross(t[i], normal)
        offset = np.outer(np.cos(a), normal) + np.outer(np.sin(a), binormal)
        if squash is not None:
            axis = np.asarray(squash[0], float)
            offset -= np.outer(offset @ axis, axis) * (1 - squash[1])
        rings[i] = path[i] + r[i] * offset
    faces, _ = sweep_faces(n, k, True)
    add_solid(buf, rings, faces, m)


def ellipsoid(buf, centre, axes, m, subdivisions=2):
    """axes: three 3D vectors (already scaled)."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    bm.verts.ensure_lookup_table()
    unit = np.array([v.co[:] for v in bm.verts])
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    verts = np.asarray(centre, float) + unit @ np.asarray(axes, float)
    add_solid(buf, verts, faces, m)


def pillow(buf, base, thickness, m, up=(0.0, 0.0, 1.0), power=4.0):
    """Soft mound over a grid of base points (nu,nv,3); it thins to nothing at the border."""
    nu, nv = base.shape[:2]
    u = np.linspace(-1, 1, nu)[:, None]
    v = np.linspace(-1, 1, nv)[None, :]
    edge = np.sqrt(np.clip(1 - np.abs(u) ** power, 0, 1)) * np.sqrt(np.clip(1 - np.abs(v) ** power, 0, 1))
    top = base + np.asarray(up, float) * (np.asarray(thickness, float) * edge)[:, :, None]
    faces = []
    for i in range(nu - 1):
        for j in range(nv - 1):
            faces.append((i * nv + j, (i + 1) * nv + j, (i + 1) * nv + j + 1, i * nv + j + 1))
    verts = top.reshape(-1, 3)
    virtual = []
    # close it underneath with the border ring fanned to the centre, for the orientation test only
    centre_index = len(verts)
    ring = [i * nv for i in range(nu)] + [(nu - 1) * nv + j for j in range(1, nv)] \
        + [i * nv + nv - 1 for i in range(nu - 2, -1, -1)] + [j for j in range(nv - 2, 0, -1)]
    all_verts = np.vstack([verts, base.reshape(-1, 3).mean(axis=0, keepdims=True)])
    for i in range(len(ring)):
        virtual.append((ring[(i + 1) % len(ring)], ring[i], centre_index))
    centre = all_verts.mean(axis=0)
    if signed_volume(all_verts - centre, faces + virtual) < 0:
        faces = [f[::-1] for f in faces]
    buf.add(verts, faces, m)


def fbm(x, y, z, octaves=3):
    total, amp, freq = 0.0, 1.0, 1.0
    for _ in range(octaves):
        total += amp * noise.noise(Vector((x * freq, y * freq, z * freq)))
        amp *= 0.5
        freq *= 2.0
    return total


# ---------------------------------------------------------------- object operations
def activate(obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply_modifier(obj, modifier):
    activate(obj)
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def voxel_union(obj, voxel, smooth=2):
    mod = obj.modifiers.new("Union", 'REMESH')
    mod.mode = 'VOXEL'
    mod.voxel_size = voxel
    mod.use_smooth_shade = True
    apply_modifier(obj, mod)
    if smooth:
        mod = obj.modifiers.new("Smooth", 'SMOOTH')
        mod.factor = 0.5
        mod.iterations = smooth
        apply_modifier(obj, mod)


def cut_behind(obj, y):
    """Removes everything behind the plane y (the part buried in the door)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, y, 0), plane_no=(0, 1, 0),
                           clear_outer=True)
    bm.to_mesh(obj.data)
    bm.free()


def decimate_to(obj, triangles):
    current = tri_count(obj)
    if current <= triangles:
        return
    mod = obj.modifiers.new("Decimate", 'DECIMATE')
    mod.ratio = triangles / current
    apply_modifier(obj, mod)


def remove_small_pieces(obj, min_verts=30):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    seen, doomed = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, island = [v], [v]
        seen.add(v)
        while stack:
            current = stack.pop()
            for e in current.link_edges:
                w = e.other_vert(current)
                if w not in seen:
                    seen.add(w)
                    stack.append(w)
                    island.append(w)
        if len(island) < min_verts:
            doomed += island
    if doomed:
        bmesh.ops.delete(bm, geom=doomed, context='VERTS')
    bm.to_mesh(obj.data)
    bm.free()


def join(objects, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    result = bpy.context.view_layer.objects.active
    result.name = name
    result.data.name = name
    return result


def mirrored_copy(obj, collection):
    """Copy mirrored in X (normals fixed)."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    collection.objects.link(copy)
    mesh = copy.data
    n = len(mesh.vertices)
    co = np.empty(n * 3)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    co[:, 0] *= -1
    mesh.vertices.foreach_set("co", co.ravel())
    mesh.flip_normals()
    mesh.update()
    return copy


def finish_shading(obj, sharp_angle):
    obj.data.validate()
    obj.data.shade_smooth()
    obj.data.set_sharp_from_angle(angle=math.radians(sharp_angle))


# ---------------------------------------------------------------- procedural material
FROST_TINT = srgb(214, 224, 236)


def procedural_material(name="GateProcedural"):
    """Reads the 'Col' and 'Pbr' attributes; adds grain, edge wear, grime and a light frost dusting.
    Nodes labelled OUT, BSDF, E_COL, E_MR and BAKE are used by the bake script."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new

    def node(kind, label=None, **props):
        nd = N(kind)
        if label:
            nd.name = nd.label = label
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

    def mix_color(fac, a, b, blend='MIX'):
        nd = node("ShaderNodeMix", data_type='RGBA', blend_type=blend)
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

    big = noise_tex(0.7, 4.0, coords)
    grain = noise_tex(11.0, 8.0, coords)
    blotch = noise_tex(3.2, 5.0, coords)
    textured = math_node('MINIMUM', math_node('MULTIPLY', bump, 4.0), 1.0)  # 0 for gems and the seam

    variation = math_node('MULTIPLY', remap(big, 0.3, 0.7, 0.78, 1.16), remap(grain, 0.3, 0.7, 0.88, 1.1))
    variation = math_node('ADD', math_node('MULTIPLY', math_node('SUBTRACT', variation, 1.0), textured), 1.0)
    scale = node("ShaderNodeVectorMath", operation='SCALE')
    L(col, scale.inputs[0])
    L(variation, scale.inputs["Scale"])
    base = scale.outputs[0]

    # worn, lighter edges (stronger on metal) and darker creases
    edge = remap(geo.outputs["Pointiness"], 0.52, 0.66)
    wear = math_node('MULTIPLY', edge, math_node('ADD', math_node('MULTIPLY', metal, 0.6), 0.3))
    wear = math_node('MULTIPLY', math_node('MULTIPLY', wear, remap(blotch, 0.3, 0.7, 0.4, 1.0)), textured)
    lighter = node("ShaderNodeVectorMath", operation='MULTIPLY_ADD')
    L(base, lighter.inputs[0])
    lighter.inputs[1].default_value = (2.1, 2.1, 2.15)
    lighter.inputs[2].default_value = (0.02, 0.02, 0.024)
    base = mix_color(wear, base, lighter.outputs[0])
    crease = math_node('MULTIPLY', remap(geo.outputs["Pointiness"], 0.48, 0.34), textured)
    base = mix_color(math_node('MULTIPLY', crease, 0.7), base, (0.0, 0.0, 0.0))

    # frost settles on surfaces that face up
    up = node("ShaderNodeSeparateXYZ")
    L(geo.outputs["Normal"], up.inputs[0])
    frost = math_node('MULTIPLY', remap(up.outputs["Z"], 0.35, 0.95), remap(blotch, 0.35, 0.65, 0.25, 1.0))
    frost = math_node('MULTIPLY', math_node('MULTIPLY', frost, 0.5), textured)
    base = mix_color(frost, base, FROST_TINT)

    metal_out = math_node('MULTIPLY', metal, math_node('SUBTRACT', 1.0, frost))
    rough_out = math_node('ADD', rough, math_node('MULTIPLY', math_node('SUBTRACT', grain, 0.5), 0.2))
    rough_out = math_node('ADD', rough_out, math_node('MULTIPLY', frost, 0.35), clamp=True)

    bump_node = node("ShaderNodeBump")
    bump_node.inputs["Distance"].default_value = 0.02
    L(math_node('MULTIPLY', bump, 0.4), bump_node.inputs["Strength"])
    L(math_node('ADD', grain, math_node('MULTIPLY', noise_tex(34.0, 4.0, coords), 0.4)), bump_node.inputs["Height"])

    bsdf = node("ShaderNodeBsdfPrincipled", "BSDF")
    L(base, bsdf.inputs["Base Color"])
    L(metal_out, bsdf.inputs["Metallic"])
    L(rough_out, bsdf.inputs["Roughness"])
    L(bump_node.outputs[0], bsdf.inputs["Normal"])

    e_col = node("ShaderNodeEmission", "E_COL")
    L(base, e_col.inputs["Color"])
    packed = node("ShaderNodeCombineColor")
    packed.inputs[0].default_value = 1.0
    L(rough_out, packed.inputs[1])
    L(metal_out, packed.inputs[2])
    e_mr = node("ShaderNodeEmission", "E_MR")
    L(packed.outputs[0], e_mr.inputs["Color"])

    node("ShaderNodeTexImage", "BAKE")
    out = node("ShaderNodeOutputMaterial", "OUT")
    L(bsdf.outputs[0], out.inputs["Surface"])
    return m
