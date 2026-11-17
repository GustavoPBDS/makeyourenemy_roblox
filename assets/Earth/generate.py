"""Earth kit (study V1): every asset the Earth demonstrators need, plus the images to judge them.

Run:  D:\\Apps\\blender.exe --background --python assets/Earth/generate.py
Writes
  assets/Earth/publish/EarthRocks.glb      7 rock meshes (Studio: Import 3D -> ReplicatedStorage.Assets.Vfx.Earth)
  assets/Earth/publish/<Key>.png           the 4 textures to publish (keys = Config/VfxAssets.Textures)
  assets/Earth/publish/manifest.json       what each file is and how the game uses it
  assets/Earth/preview/*.png               rock line-up, texture board and the A / B / C key poses
The numbers that move things live in src/client/Vfx/Earth/EarthPresets.luau (source of truth); the key
poses here only illustrate them. Art decisions: docs/art-production/earth/STUDY_V1.md.

Rocks (docs/art-production/knowledge/Earth.md): convex hulls of a few points, then CUT by 2-3 planes, so
each rock has a few big flat planes of different sizes instead of a cube or a smooth pebble. Kinds:
chunk (projectile, rubble, fragments), spike (eruption), pillar (broken top), slab (lifted ground).

EarthRock is ONE atlas for all meshes, drawn over the part's Color (straight alpha): top planes lighter,
undersides darker, a dark contour on every plane edge, a thin light highlight on the edge under a top
plane, a few cracks on the big planes. So the rock colour comes from the game (map or palette) and the
anime planes and contours from the texture. Lava can reuse the meshes with its own atlas.
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
import mye_draw as d  # noqa: E402

PUBLISH = os.path.join(HERE, "publish")
PREVIEW = os.path.join(HERE, "preview")

ATLAS = 1024
PAD = 6  # px of contour colour around every island (no bleeding when the texture is filtered)
FILL = 0.5  # share of the atlas the islands cover
ROCK_RGB = (150, 134, 114)  # EarthPresets.Common.rock (preview only)
DUST_RGB = (206, 190, 164)  # EarthPresets.Common.dust
CHIP_RGB = (112, 98, 84)  # EarthPresets.Common.chips
GROUND_RGB = (178, 168, 148)

# Atlas tones over the part colour: (rgb 0..1, alpha).
TOP = ((1, 1, 1), 0.30)
SIDE = ((0, 0, 0), 0.08)
BOTTOM = ((0, 0, 0), 0.46)
LINE = ((0.08, 0.055, 0.04), 0.9)
HIGHLIGHT = ((1, 1, 1), 0.5)
CRACK = ((0.06, 0.04, 0.03), 0.7)
LINE_PX, HIGHLIGHT_PX, CRACK_PX = 2.3, 1.8, 1.3
TOP_Z, BOTTOM_Z = 0.55, -0.3


# ---------------------------------------------------------------- rock shapes (Blender: Z up)


def unit(r):
    return Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()


def cut(points, planes):
    """Points beyond a plane are pressed onto it: the hull then has a big flat plane there."""
    out = []
    for p in points:
        for centre, normal in planes:
            k = (p - centre).dot(normal)
            if k > 0:
                p = p - normal * k
        out.append(p)
    return out


def chunk(seed):
    r = random.Random(seed)
    radii = Vector((1.0, r.uniform(0.62, 0.85), r.uniform(0.5, 0.72)))
    points = []
    for _ in range(16):
        v = unit(r) * r.uniform(0.82, 1.0)
        points.append(Vector((v.x * radii.x, v.y * radii.y, v.z * radii.z)))
    planes = [(n * r.uniform(0.34, 0.55), n) for n in (unit(r) for _ in range(r.randint(3, 4)))]
    return cut(points, planes)


def spike(seed, lean, blunt=False, base=0.36):
    r = random.Random(seed)
    tilt = Vector((lean, 0.05, 0.0))
    points = []

    def ring(z, radius, count, jitter, offset):
        start = r.uniform(0, 2 * math.pi)
        for index in range(count):
            angle = start + 2 * math.pi * index / count + r.uniform(-jitter, jitter)
            reach = radius * r.uniform(0.75, 1.15)
            points.append(Vector((offset.x + math.cos(angle) * reach, offset.y + math.sin(angle) * reach * r.uniform(0.7, 1.0), z)))

    knee = Vector((r.uniform(-0.08, 0.08), r.uniform(-0.08, 0.08), 0))  # the axis breaks: never a cone
    ring(0.0, base, 8, 0.35, Vector())
    ring(0.18, base * r.uniform(0.82, 0.95), 6, 0.45, knee * 0.5)
    # a shoulder: one side bulges out at mid height (a chipped crystal of rock, not a cone)
    angle = r.uniform(0, 2 * math.pi)
    points.append(Vector((math.cos(angle) * base * 0.95, math.sin(angle) * base * 0.95, r.uniform(0.28, 0.45))) + tilt * 0.3)
    ring(0.38, base * r.uniform(0.6, 0.75), 5, 0.45, tilt * 0.35 + knee)
    ring(0.7, base * (0.5 if blunt else 0.3), 4 if blunt else 3, 0.55, tilt * 0.75 - knee * 0.5)
    if blunt:
        ring(0.9, base * 0.42, 4, 0.5, tilt * 0.9)
    else:
        points.append(Vector((tilt.x, tilt.y, 1.0)))
    side = Vector((math.cos(r.uniform(0, 6.28)), math.sin(r.uniform(0, 6.28)), 0.25)).normalized()
    other = Vector((-side.y, side.x, -0.1)).normalized()
    planes = [(side * base * 0.5, side), (other * base * 0.62, other)]
    if blunt:  # the broken top: a tilted plane
        top = Vector((r.uniform(-0.35, 0.35), r.uniform(-0.35, 0.35), 1.0)).normalized()
        planes.append((Vector((tilt.x * 0.9, 0, 0.86)), top))
    return cut(points, planes)


def slab(seed):
    r = random.Random(seed)
    points = []
    for index in range(7):
        a = 2 * math.pi * index / 7 + r.uniform(-0.3, 0.3)
        reach = r.uniform(0.8, 1.05)
        points.append(Vector((math.cos(a) * reach, math.sin(a) * reach * 0.78, 0.14 + r.uniform(-0.05, 0.05))))
    for index in range(6):
        a = 2 * math.pi * (index + 0.5) / 6 + r.uniform(-0.3, 0.3)
        reach = r.uniform(0.62, 0.82)
        points.append(Vector((math.cos(a) * reach, math.sin(a) * reach * 0.78, -0.16)))
    return points


ROCKS = [  # name, points, use
    ("RockChunk1", chunk(11), "projectile A, rubble, the biggest fragments"),
    ("RockChunk2", chunk(23), "rubble and fragments"),
    ("RockChunk3", chunk(37), "rubble and small fragments (flatter)"),
    ("RockSpike1", spike(5, 0.10), "eruption spike, straight"),
    ("RockSpike2", spike(8, 0.24), "eruption spike, leaning"),
    ("RockPillar", spike(14, 0.06, blunt=True, base=0.5), "eruption pillar, broken top"),
    ("RockSlab", slab(3), "lifted ground plate"),
]


def hull(points, angle=18):
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    result = bmesh.ops.convex_hull(bm, input=list(bm.verts))
    loose = list(dict.fromkeys(g for g in result["geom_interior"] + result["geom_unused"] if isinstance(g, bmesh.types.BMVert)))
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(angle), verts=list(bm.verts), edges=list(bm.edges))
    lo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
    hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
    centre = (lo + hi) / 2
    scale = 1.0 / max(hi - lo)  # largest dimension = 1 stud; the game sets the real size
    for v in bm.verts:
        v.co = (v.co - centre) * scale
    bm.normal_update()
    return bm, (hi - lo) * scale


# ---------------------------------------------------------------- the plane atlas


def face_basis(normal):
    up = Vector((0, 0, 1))
    u = up.cross(normal) if abs(normal.z) < 0.95 else Vector((1, 0, 0))
    u.normalize()
    return u, normal.cross(u)


def collect(bms):
    faces = []
    for name, bm in bms:
        for face in bm.faces:
            n = face.normal.copy()
            u, v = face_basis(n)
            pts = [(loop.vert.co.dot(u), loop.vert.co.dot(v)) for loop in face.loops]
            neighbours = []
            for loop in face.loops:
                other = [f for f in loop.edge.link_faces if f is not face]
                neighbours.append(other[0].normal.z if other else 0.0)
            faces.append({"mesh": name, "face": face, "normal": n, "pts": pts, "edgeNeighbourZ": neighbours, "area": face.calc_area()})
    return faces


def pack(faces):
    total = sum(f["area"] for f in faces)
    density = math.sqrt(FILL * ATLAS * ATLAS / total)
    while True:
        x = y = shelf = 0
        ok = True
        for f in sorted(faces, key=lambda f: -(max(p[1] for p in f["pts"]) - min(p[1] for p in f["pts"]))):
            xs, ys = [p[0] for p in f["pts"]], [p[1] for p in f["pts"]]
            w = (max(xs) - min(xs)) * density + 2 * PAD
            h = (max(ys) - min(ys)) * density + 2 * PAD
            if x + w > ATLAS:
                x, y, shelf = 0, y + shelf, 0
            if y + h > ATLAS:
                ok = False
                break
            f["rect"] = (x, y, math.ceil(w), math.ceil(h))
            f["min"] = (min(xs), max(ys))
            x += math.ceil(w)
            shelf = max(shelf, math.ceil(h))
        if ok:
            return density
        density *= 0.93


def over(dst, rgb, alpha):
    """Straight-alpha 'over' of a layer (rgb array or tuple, alpha array) onto dst (H, W, 4)."""
    out_a = alpha + dst[..., 3] * (1 - alpha)
    safe = np.where(out_a > 1e-6, out_a, 1)
    rgb = np.broadcast_to(np.array(rgb, dtype=float), dst[..., :3].shape)
    dst[..., :3] = (rgb * alpha[..., None] + dst[..., :3] * (dst[..., 3] * (1 - alpha))[..., None]) / safe[..., None]
    dst[..., 3] = out_a


def segment_distance(PX, PY, a, b):
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = np.clip(((PX - ax) * dx + (PY - ay) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
    return np.hypot(PX - (ax + t * dx), PY - (ay + t * dy))


def paint_atlas(faces, density):
    atlas = np.zeros((ATLAS, ATLAS, 4))
    rng = random.Random(7)
    for f in faces:
        x0, y0, w, h = f["rect"]
        minx, maxy = f["min"]
        poly = [(x0 + PAD + (px - minx) * density, y0 + PAD + (maxy - py) * density) for px, py in f["pts"]]
        f["poly"] = poly
        ys, xs = np.mgrid[y0:y0 + h, x0:x0 + w] + 0.5
        # signed area (image coordinates, y down) gives the inward side of every edge
        area = sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))
        sign = 1 if area > 0 else -1
        dist = []
        for i in range(len(poly)):
            (ax, ay), (bx, by) = poly[i], poly[(i + 1) % len(poly)]
            length = math.hypot(bx - ax, by - ay) or 1
            nx, ny = -(by - ay) / length * sign, (bx - ax) / length * sign
            dist.append((xs - ax) * nx + (ys - ay) * ny)
        inside = np.minimum.reduce(dist)
        tile = np.zeros((h, w, 4))
        tile[..., :3] = LINE[0]
        tile[..., 3] = LINE[1]  # padding = contour colour
        cover = np.clip(inside / 1.0 + 0.5, 0, 1)
        nz = f["normal"].z
        rgb, alpha = TOP if nz > TOP_Z else BOTTOM if nz < BOTTOM_Z else SIDE
        if not (nz > TOP_Z or nz < BOTTOM_Z):
            alpha = alpha + rng.uniform(0.0, 0.08)
        body = np.zeros((h, w, 4))
        body[..., :3] = rgb
        body[..., 3] = alpha
        # cracks on the big planes
        if f["area"] * density * density > 2600:
            for _ in range(rng.choice((1, 1, 2))):
                i = rng.randrange(len(poly))
                (ax, ay), (bx, by) = poly[i], poly[(i + 1) % len(poly)]
                t = rng.uniform(0.3, 0.7)
                start = (ax + (bx - ax) * t, ay + (by - ay) * t)
                cx = sum(p[0] for p in poly) / len(poly)
                cy = sum(p[1] for p in poly) / len(poly)
                heading = math.atan2(cy - start[1], cx - start[0])
                reach = math.hypot(cx - start[0], cy - start[1]) * rng.uniform(0.7, 1.2)
                point, crack = start, np.full(inside.shape, 1e9)
                for step in range(4):
                    heading += rng.uniform(-0.6, 0.6)
                    nxt = (point[0] + math.cos(heading) * reach / 4, point[1] + math.sin(heading) * reach / 4)
                    width = CRACK_PX * (1 - step / 5)
                    crack = np.minimum(crack, segment_distance(xs, ys, point, nxt) - width / 2)
                    point = nxt
                c = np.clip(0.5 - crack, 0, 1) * (inside > 0)
                over(body, CRACK[0], c * CRACK[1])
        # highlight under a top plane, then the contour on every edge
        for i, neighbour in enumerate(f["edgeNeighbourZ"]):
            if nz <= TOP_Z and neighbour > TOP_Z:
                band = np.clip(1 - np.abs(dist[i] - LINE_PX - HIGHLIGHT_PX / 2) / (HIGHLIGHT_PX / 2), 0, 1) * (inside > 0)
                over(body, HIGHLIGHT[0], band * HIGHLIGHT[1])
        line = np.clip(LINE_PX + 0.5 - inside, 0, 1)
        over(body, LINE[0], line * LINE[1])
        tile = tile * (1 - cover[..., None]) + body * cover[..., None]
        atlas[y0:y0 + h, x0:x0 + w] = tile
    return atlas


def assign_uvs(bms, faces):
    layers = {name: bm.loops.layers.uv.active for name, bm in bms}
    for f in faces:
        layer = layers[f["mesh"]]
        for loop, (px, py) in zip(f["face"].loops, f["poly"]):
            loop[layer].uv = (px / ATLAS, 1 - py / ATLAS)


def composite_preview(atlas, rgb):
    """The atlas over a plain rock colour: what a part of that Color shows (lighting aside)."""
    base = np.zeros_like(atlas)
    base[..., :3] = np.array(rgb) / 255
    base[..., 3] = 1
    over(base, atlas[..., :3], atlas[..., 3])
    return base


# ---------------------------------------------------------------- 2D textures (mye_draw)


def poly_sdf(X, Y, pts):
    """Signed distance (negative inside, approximate) to a convex polygon, counter-clockwise."""
    out = None
    for i in range(len(pts)):
        (ax, ay), (bx, by) = pts[i], pts[(i + 1) % len(pts)]
        length = math.hypot(bx - ax, by - ay)
        nx, ny = (by - ay) / length, -(bx - ax) / length  # outward for CCW
        dist = (X - ax) * nx + (Y - ay) * ny
        out = dist if out is None else np.maximum(out, dist)
    return out


def dust():
    """4x4 one-shot (8 drawings on 2s), white mask in two tones: lumps of different sizes, each with its
    own shadow underneath [LIVRO p.267]; they roll out, rise a little, then thin out and break up."""
    X, Y = d.grid(256, zoom=0.9, shift=(0.0, -0.04))
    g = d.rng_for("earth-dust")
    lobes = []
    for index in range(8):  # few lumps of very different sizes, the big ones low [LIVRO p.267]
        angle = math.pi * (index + g.uniform(0.1, 0.9)) / 8
        reach = g.uniform(0.15, 0.6)
        size = g.uniform(0.2, 0.36) if reach < 0.4 else g.uniform(0.1, 0.22)
        lobes.append((math.cos(angle) * reach * 1.25, -0.5 + math.sin(angle) * reach * 0.9, size, g.uniform(0.42, 0.8)))
    holes = [(g.uniform(-0.5, 0.5), g.uniform(-0.4, 0.2), g.uniform(0.08, 0.16), g.uniform(0.55, 0.75)) for _ in range(4)]
    frames = []
    for k in range(8):
        p = (k + 0.5) / 8
        grow = float(d.ease_out(min(p / 0.38, 1.0), 2))
        body, light = [], []
        for x, y, r, fades in lobes:
            gone = float(np.clip((p - fades) / (1 - fades), 0, 1))
            radius = r * (0.35 + 0.65 * grow) * (1 - gone) ** 0.8
            if radius < 0.015:
                continue
            cx, cy = x * (0.5 + 0.5 * grow), y + 0.14 * p + 0.05 * grow
            body.append(d.circle(X, Y, cx, cy, radius))
            light.append(d.circle(X, Y, cx - 0.2 * radius, cy + 0.24 * radius, 0.84 * radius))
        cluster = d.union(*body)
        for hx, hy, hr, start in holes:
            if p > start:
                cluster = d.subtract(cluster, d.circle(X, Y, hx, hy + 0.1 * p, hr * (p - start) / (1 - start) * 2.2))
        lit = d.clip(d.union(*light), cluster)
        frames.append(d.border_fade(X, Y, d.paint(X, [(cluster, (150, 150, 150)), (lit, (255, 255, 255))]), 0.05))
    return d.sheet(d.hold(frames, 2), 4)


def chips():
    """2x2 random cells: thin angular rock chips with a lit plane and a shadow plane [LIVRO p.306]."""
    cells = []
    for index in range(4):
        X, Y = d.grid(128, zoom=0.86)
        g = random.Random(100 + index)
        count = g.choice((4, 5, 5, 6))
        length, width = g.uniform(0.75, 0.95), g.uniform(0.3, 0.5)
        pts = []
        for i in range(count):
            a = 2 * math.pi * i / count + g.uniform(-0.35, 0.35)
            pts.append((math.cos(a) * width * g.uniform(0.7, 1.0), math.sin(a) * length * g.uniform(0.75, 1.0)))
        tilt = g.uniform(-0.6, 0.6)
        pts = [(x * math.cos(tilt) - y * math.sin(tilt), x * math.sin(tilt) + y * math.cos(tilt)) for x, y in pts]
        shape = poly_sdf(X, Y, pts)
        split = d.side(X, Y, (g.uniform(-0.3, 0.0), -1.0), (g.uniform(0.0, 0.3), 1.0))
        inner = d.inset(shape, 0.07)
        cells.append(d.border_fade(X, Y, d.paint(X, [(shape, (46, 46, 46)), (inner, (120, 120, 120)), (d.clip(inner, split), (255, 255, 255))]), 0.04))
    return d.sheet(cells, 2)


def crack():
    """Radial crack on the ground, baked colours (dark line with a chipped light lip), straight alpha."""
    X, Y = d.grid(512, zoom=0.94)
    g = random.Random(41)
    lines, lips = [], []
    start = g.uniform(0, 2 * math.pi)
    for index in range(7):
        angle = start + 2 * math.pi * index / 7 + g.uniform(-0.25, 0.25)
        reach = g.uniform(0.62, 0.95)
        pts, heading, point = [(0.0, 0.0)], angle, (math.cos(angle) * 0.1, math.sin(angle) * 0.1)
        pts.append(point)
        for step in range(5):
            heading += g.uniform(-0.45, 0.45)
            point = (point[0] + math.cos(heading) * reach / 5, point[1] + math.sin(heading) * reach / 5)
            pts.append(point)
        lines.append(d.polyline(X, Y, pts, 0.03, 0.006))
        lips.append(d.polyline(X + 0.014, Y - 0.014, pts, 0.03, 0.006))
        if g.random() < 0.8:  # one branch
            k = g.randrange(2, 4)
            bx, by = pts[k]
            h2 = heading + g.choice((-1, 1)) * g.uniform(0.5, 0.9)
            b_pts = [(bx, by)]
            for _ in range(3):
                bx, by = bx + math.cos(h2) * reach * 0.12, by + math.sin(h2) * reach * 0.12
                h2 += g.uniform(-0.4, 0.4)
                b_pts.append((bx, by))
            lines.append(d.polyline(X, Y, b_pts, 0.014, 0.004))
    # broken plates near the centre: short chords between neighbouring cracks
    for index in range(7):
        a = start + 2 * math.pi * (index + 0.5) / 7
        r0 = g.uniform(0.28, 0.4)
        a0, a1 = a - g.uniform(0.25, 0.4), a + g.uniform(0.25, 0.4)
        lines.append(d.polyline(X, Y, [(math.cos(a0) * r0, math.sin(a0) * r0), (math.cos(a) * (r0 + 0.04), math.sin(a) * (r0 + 0.04)), (math.cos(a1) * r0, math.sin(a1) * r0)], 0.012, 0.012))
    pit = poly_sdf(X, Y, [(math.cos(a) * 0.13 * g.uniform(0.8, 1.1), math.sin(a) * 0.13 * g.uniform(0.8, 1.1)) for a in np.linspace(0, 2 * math.pi, 7, endpoint=False)])
    line = d.union(pit, *lines)
    lip = d.union(*lips)
    return d.border_fade(X, Y, d.paint(X, [(lip, (232, 222, 204), 0.4), (line, (30, 22, 17), 0.92)]), 0.08)


# ---------------------------------------------------------------- Blender scene, export, previews


def image_from(name, rgba):
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels = np.ascontiguousarray(rgba[::-1]).astype(np.float32).ravel()
    return img


def textured_material(name, img):
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:  # Blender < 5 needs use_nodes; 5.x always has a node tree
        mat.use_nodes = True
    nodes = mat.node_tree.nodes
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
    nodes.active = tex
    return mat


def flat_material(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*[c / 255 for c in rgb], 1)
    return mat


def place(mesh, name, location, size, rotation, material=None):
    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.rotation_euler = rotation
    obj.scale = (size, size, size)
    if material:
        obj.data.materials.clear()
        obj.data.materials.append(material)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def setup_render(camera_at, look_at, fov=58):
    scene = bpy.context.scene
    for obj in list(scene.objects):
        if obj.type == "CAMERA":
            bpy.data.objects.remove(obj)
    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle = math.radians(fov)
    cam.location = camera_at
    direction = Vector(look_at) - Vector(camera_at)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def render(path):
    scene = bpy.context.scene
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    w, h = img.size
    rgba = np.array(img.pixels[:], dtype=float).reshape(h, w, 4)[::-1].copy()
    bpy.data.images.remove(img)
    return rgba[..., :3].copy()


def project(cam, point):
    scene = bpy.context.scene
    co = world_to_camera_view(scene, cam, Vector(point))
    w, h = scene.render.resolution_x, scene.render.resolution_y
    per_stud = h / (2 * math.tan(cam.data.angle / 2) * max(co.z, 0.1))
    return co.x * w, (1 - co.y) * h, per_stud, co.z


def stamp(image, cam, point, frame, size, tint, opacity=1.0, rotation=0.0):
    x, y, per_stud, depth = project(cam, point)
    if depth <= 0:
        return
    px = max(4, int(size * per_stud))
    sprite = d.resize(frame, px, px, rotation)
    d.over(image, sprite, int(x - px / 2), int(y - px / 2), tint=tint, opacity=opacity)


def cell(sheet_rgba, index, columns):
    size = sheet_rgba.shape[1] // columns
    row, column = divmod(index, columns)
    return sheet_rgba[row * size:(row + 1) * size, column * size:(column + 1) * size]


def main():
    os.makedirs(PUBLISH, exist_ok=True)
    os.makedirs(PREVIEW, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.display.shading.show_shadows = True
    scene.display.light_direction = (0.45, -0.35, 0.82)
    scene.display.shading.shadow_intensity = 0.35
    scene.world = bpy.data.worlds.new("Sky")
    scene.world.color = (0.72, 0.78, 0.84)
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.image_settings.file_format = "PNG"

    # meshes, atlas, uvs
    built = [(name, *hull(points, 10 if "Spike" in name or "Pillar" in name else 18)) for name, points, _ in ROCKS]
    bms = [(name, bm) for name, bm, _ in built]
    for _, bm in bms:
        bm.loops.layers.uv.verify()  # before collecting: element references stay valid
    faces = collect(bms)
    density = pack(faces)
    atlas = paint_atlas(faces, density)
    assign_uvs(bms, faces)
    d.write_png(os.path.join(PUBLISH, "EarthRock.png"), atlas)
    meshes = {}
    for name, bm, _ in built:
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        for poly in mesh.polygons:
            poly.use_smooth = False
        meshes[name] = mesh

    dust_sheet, chip_sheet, crack_img = dust(), chips(), crack()
    d.write_png(os.path.join(PUBLISH, "EarthDust.png"), dust_sheet)
    d.write_png(os.path.join(PUBLISH, "EarthChips.png"), chip_sheet)
    d.write_png(os.path.join(PUBLISH, "EarthCrack.png"), crack_img)

    rock_mat = textured_material("RockPreview", image_from("RockPreview", composite_preview(atlas, ROCK_RGB)))
    for mesh in meshes.values():
        mesh.materials.append(rock_mat)

    # ground with the cracks of a pose baked in (60 x 60 studs, centred on `centre`)
    def ground(cracks, centre=(0, 16)):
        size = 60
        tex = np.zeros((1024, 1024, 3))
        tex[...] = np.array(GROUND_RGB) / 255
        for (cx, cy), radius, angle in cracks:
            px = int(radius * 2 / size * 1024)
            sprite = d.resize(crack_img, px, px, angle)
            gx = (cx - centre[0] + size / 2) / size * 1024
            gy = (1 - (cy - centre[1] + size / 2) / size) * 1024
            d.over(tex, sprite, int(gx - px / 2), int(gy - px / 2))
        bpy.ops.mesh.primitive_plane_add(size=size, location=(centre[0], centre[1], 0))
        plane = bpy.context.active_object
        plane.data.materials.append(textured_material("Ground", image_from("Ground", np.dstack([tex, np.ones(tex.shape[:2])]))))
        return plane

    def clear_pose():
        for obj in list(scene.objects):
            if obj.type != "CAMERA":
                bpy.data.objects.remove(obj)

    # 1. rock line-up (every mesh, three sizes of chunk)
    clear_pose()
    ground([], centre=(9, 0))
    x = 0.0
    for name, size in (("RockChunk1", 2.6), ("RockChunk2", 1.8), ("RockChunk3", 1.2), ("RockSpike1", 4.5), ("RockSpike2", 4.0), ("RockPillar", 5.0), ("RockSlab", 3.0)):
        dims = [b for n, _, b in built if n == name][0]
        place(meshes[name], name, (x + size * 0.5, 0, dims.z * size / 2), size, (0, 0, 0.5))
        x += size + 0.8
    cam = setup_render((x / 2, -17, 5), (x / 2, 0, 1.8), fov=42)
    d.write_png(os.path.join(PREVIEW, "rocks.png"), render(os.path.join(PREVIEW, "rocks.png")))

    # 2. texture board: atlas, dust drawings, chips, crack on light and dark
    board = np.full((760, 1600, 3), 0.86)
    board[380:] = 0.18
    d.over(board, d.resize(composite_preview(atlas, ROCK_RGB), 340), 10, 20)
    for k in range(8):
        frame = d.resize(cell(dust_sheet, k * 2, 4), 150)
        d.over(board, frame, 370 + (k % 4) * 155, 20 + (k // 4) * 160, tint=DUST_RGB)
        d.over(board, frame, 370 + (k % 4) * 155, 400 + (k // 4) * 160, tint=DUST_RGB)
    for k in range(4):
        chip = d.resize(cell(chip_sheet, k, 2), 110)
        d.over(board, chip, 1000 + (k % 2) * 115, 40 + (k // 2) * 115, tint=CHIP_RGB)
        d.over(board, chip, 1000 + (k % 2) * 115, 420 + (k // 2) * 115, tint=CHIP_RGB)
    d.over(board, d.resize(crack_img, 330), 1250, 20)
    d.over(board, d.resize(crack_img, 330), 1250, 400)
    d.write_png(os.path.join(PREVIEW, "textures.png"), board)

    rng = random.Random(5)
    chip_frames = [cell(chip_sheet, k, 2) for k in range(4)]

    def debris(cam_, image, centre, count, spread, rise, size=(0.35, 0.7)):
        for _ in range(count):
            p = (centre[0] + rng.uniform(-spread, spread), centre[1] + rng.uniform(-spread, spread), centre[2] + rng.uniform(0.3, rise))
            stamp(image, cam_, p, rng.choice(chip_frames), rng.uniform(*size), CHIP_RGB, rotation=rng.uniform(0, 6.28))

    def puffs(cam_, image, points, size, drawing=3):
        frame = cell(dust_sheet, drawing * 2, 4)
        for p in sorted(points, key=lambda q: -project(cam_, q)[3]):
            stamp(image, cam_, p, frame, size * rng.uniform(0.85, 1.15), DUST_RGB)

    # 3. A: concentrated projectile, the moment after it hits the stone target
    clear_pose()
    ground([((0.0, 23.2), 2.6, 0.4)])
    target = bpy.data.meshes.new("Target")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(target)
    place(target, "Target", (0, 24.6, 2.5), 1.0, (0, 0, 0), flat_material("Target", (96, 104, 118))).scale = (2.2, 1.6, 5)
    impact = Vector((0, 23.6, 2.6))
    pieces = [("RockChunk1", 1.5, Vector((0.2, -0.6, 0.3))), ("RockChunk2", 1.0, Vector((-1.3, -1.4, 1.3))), ("RockChunk3", 0.8, Vector((1.4, -1.8, 0.9))),
              ("RockChunk2", 0.6, Vector((-0.6, -2.6, 2.1))), ("RockChunk3", 0.5, Vector((2.1, -0.9, 2.0))), ("RockChunk1", 0.4, Vector((-2.2, -0.7, 0.4))),
              ("RockChunk3", 0.35, Vector((0.9, -3.2, 1.6))), ("RockChunk2", 0.3, Vector((-1.6, -3.0, 0.2))), ("RockChunk1", 0.25, Vector((0.3, -1.5, 2.8)))]
    for index, (name, size, offset) in enumerate(pieces):
        place(meshes[name], f"A{index}", impact + offset, size, Euler((rng.uniform(0, 6), rng.uniform(0, 6), rng.uniform(0, 6))))
    cam = setup_render((-7, 15, 4.5), (0, 22.5, 2.4))
    image = render(os.path.join(PREVIEW, "A_impact.png"))
    puffs(cam, image, [impact + Vector((x, -0.6, z)) for x, z in ((-1.4, -1.6), (1.2, -1.8), (0.0, -0.4))], 3.4)
    debris(cam, image, impact + Vector((0, -2.2, 0)), 14, 2.6, 2.6)
    d.write_png(os.path.join(PREVIEW, "A_impact.png"), image)

    # 4. B: rocks risen from the ground at their peak, before they come down
    clear_pose()
    centre = Vector((0, 17, 0))
    ground([((0, 17), 5.0, 1.1), ((2.6, 15.6), 2.0, 0.2), ((-2.8, 18.6), 2.2, 2.0)])
    cluster = [("RockChunk1", 3.4, Vector((0.0, 0.3, 2.6)), (0.3, 0.1, 0.4)), ("RockChunk2", 2.5, Vector((-2.0, -0.9, 1.7)), (0.2, -0.4, 1.4)),
               ("RockChunk3", 1.9, Vector((2.0, -0.5, 1.3)), (-0.3, 0.2, 2.2)), ("RockChunk2", 1.3, Vector((0.9, 1.9, 1.0)), (0.6, 0.5, 0.2)),
               ("RockSlab", 2.6, Vector((-1.4, 1.6, 0.35)), (0.35, -0.2, 0.7)), ("RockSlab", 2.2, Vector((2.4, 1.4, 0.3)), (-0.3, 0.25, 2.5))]
    for index, (name, size, offset, rot) in enumerate(cluster):
        place(meshes[name], f"B{index}", centre + offset, size, Euler(rot))
    cam = setup_render((-8.5, 8.5, 5.5), (0, 17, 2.2))
    image = render(os.path.join(PREVIEW, "B_rise.png"))
    puffs(cam, image, [centre + Vector((math.cos(a) * 3.2, math.sin(a) * 3.2, 0.6)) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)], 3.6, drawing=2)
    debris(cam, image, centre + Vector((0, 0, 1.5)), 16, 3.0, 4.5)
    d.write_png(os.path.join(PREVIEW, "B_rise.png"), image)

    # 5. C: the eruption line and the cluster at the end, at its peak
    clear_pose()
    spikes, cracks, bases = [], [], []
    y = 4.0
    side = 1
    while y < 26:
        height = 2.5 + (y - 4) / 22 * 3.0
        x = side * rng.uniform(0.5, 1.2)
        spikes.append((rng.choice(("RockSpike1", "RockSpike2")), height, Vector((x, y, 0)), (math.radians(-14), math.radians(side * 10), rng.uniform(0, 6.28))))
        cracks.append(((x, y), 1.6 + height * 0.3, rng.uniform(0, 6.28)))
        bases.append(Vector((x, y, 0.4)))
        y += 3.2
        side = -side
    end = Vector((0, 30, 0))
    for index in range(5):
        a = 2 * math.pi * index / 5 + 0.3
        lean = 0.5
        name = "RockPillar" if index % 2 == 0 else rng.choice(("RockSpike1", "RockSpike2"))
        spikes.append((name, rng.uniform(6.5, 8.5), end + Vector((math.cos(a) * 3.4, math.sin(a) * 3.4, 0)), (math.sin(a) * -lean, math.cos(a) * lean, rng.uniform(0, 6.28))))
        bases.append(end + Vector((math.cos(a) * 3.4, math.sin(a) * 3.4, 0.5)))
    cracks.append(((0, 30), 7.0, 0.7))
    ground(cracks, centre=(0, 18))
    for index, (name, height, base, rot) in enumerate(spikes):
        dims = [b for n, _, b in built if n == name][0]
        scale = height / dims.z
        obj = place(meshes[name], f"C{index}", base, scale, Euler(rot))
        obj.location = base + obj.matrix_world.to_3x3() @ Vector((0, 0, dims.z / 2 * scale * 0.8)) - Vector((0, 0, 0.6))
    cam = setup_render((-11, 3, 7.5), (0, 19, 2.8), fov=56)
    image = render(os.path.join(PREVIEW, "C_eruption.png"))
    puffs(cam, image, bases, 3.2, drawing=2)
    debris(cam, image, end + Vector((0, 0, 3)), 22, 3.5, 6.0, size=(0.4, 0.9))
    d.write_png(os.path.join(PREVIEW, "C_eruption.png"), image)

    # export the meshes (no material: the game sets TextureID = EarthRock and Color from the palette)
    clear_pose()
    x = 0.0
    for name, _, _ in ROCKS:
        meshes[name].materials.clear()
        place(meshes[name], name, (x, 0, 0), 1.0, (0, 0, 0))
        x += 2.0
    bpy.ops.export_scene.gltf(filepath=os.path.join(PUBLISH, "EarthRocks.glb"), export_format="GLB", export_apply=True, export_yup=True, export_texcoords=True, export_normals=True)

    manifest = {
        "library": "Earth",
        "version": "study-v1",
        "source": "assets/Earth/generate.py (procedural, original); art: docs/art-production/earth/STUDY_V1.md",
        "meshes": {
            "file": "EarthRocks.glb",
            "import": "Studio: Avatar > Import 3D > EarthRocks.glb; move the 7 MeshParts into ReplicatedStorage.Assets.Vfx.Earth (names unchanged)",
            "unit": "largest dimension = 1 stud; the game sets Size",
            "textureID": "EarthRock (set by the game; uv = one atlas for all)",
            "rocks": {name: {"use": use, "size": [round(b.x, 3), round(b.z, 3), round(b.y, 3)], "faces": len(meshes[name].polygons)} for (name, _, use), (_, _, b) in zip(ROCKS, built)},
        },
        "textures": {
            "EarthRock": {"file": "EarthRock.png", "size": [ATLAS, ATLAS], "use": "TextureID of every rock MeshPart", "mode": "straight alpha OVER the part Color: top planes lighter, undersides darker, contour on every plane edge, highlight under top planes, cracks"},
            "EarthDust": {"file": "EarthDust.png", "size": [1024, 1024], "use": "dust at bases and impacts (ParticleEmitter)", "mode": "Grid4x4 OneShot over the particle lifetime (8 drawings on 2s); white mask in two tones, tint with Color"},
            "EarthChips": {"file": "EarthChips.png", "size": [256, 256], "use": "small debris (ParticleEmitter)", "mode": "Grid2x2 Random; grey mask in three tones, tint with Color"},
            "EarthCrack": {"file": "EarthCrack.png", "size": [512, 512], "use": "ground or wall crack (Decal on a thin part)", "mode": "colours baked (dark line, light lip), Color3 white"},
        },
    }
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, indent=1)
    print("EARTH OK", {name: round(float(max(b)), 3) for name, _, b in built}, "density", round(density, 1))


if __name__ == "__main__":  # assets/Lava/generate.py imports the shapes and the atlas layout
    main()
