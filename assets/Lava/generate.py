"""Lava kit (study V1): the 4 new textures of the Lava demonstrators, plus the images to judge them.

Run:  D:\\Apps\\blender.exe --background --python assets/Lava/generate.py
Writes
  assets/Lava/publish/<Key>.png        LavaRock, LavaPool, LavaSplash, LavaCrack (keys = Config/VfxAssets.Textures)
  assets/Lava/publish/manifest.json    what each file is and how the game uses it
  assets/Lava/preview/*.png            rocks (hot -> cold), texture board, A / B / C key poses (Blender mock-ups)
No new mesh: Lava uses the 7 Earth meshes already imported (ReplicatedStorage.Assets.Vfx.Earth).
The numbers that move things live in src/client/Vfx/Lava/LavaPresets.luau (source of truth); the colours
below only illustrate them. Art decisions: docs/art-production/lava/STUDY_V1.md.

LavaRock is an atlas with EXACTLY the Earth UV layout (the shapes and the packing are imported from
assets/Earth/generate.py and checked against the published EarthRock.png). It is drawn over the part Color
like EarthRock, but the other way round: an almost opaque dark crust in a few big plates, and the fissures
between plates TRANSPARENT, so the part Color shows through them. The game paints the Color hot (yellow
orange) and cools it (red, then dark): the whole rock cools with one property. A red ring around every
fissure gives the yellow -> red -> crust order of the references; undersides break into more, wider
fissures (molten below, crust on top).
"""
import importlib.util
import json
import math
import os
import random

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
_spec = importlib.util.spec_from_file_location("earth_generate", os.path.join(REPO, "assets", "Earth", "generate.py"))
E = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(E)  # shapes, packing and Blender helpers of the Earth kit (its main() does not run)
d = E.d

PUBLISH = os.path.join(HERE, "publish")
PREVIEW = os.path.join(HERE, "preview")
ATLAS = E.ATLAS

# Rock Color states (LavaPresets.Common.heat): what the fissures show while the rock cools.
HOT = (255, 178, 62)
WARM = (240, 96, 32)
COOLING = (150, 42, 24)
COLD = (70, 44, 36)
GROUND_RGB = E.GROUND_RGB  # the light arena floor: the hardest case for a hot colour

# Atlas tones (rgb 0..1). Crust is almost opaque, so it reads the same whatever the Color.
CRUST = {"top": (0.25, 0.20, 0.18), "side": (0.13, 0.095, 0.085), "bottom": (0.075, 0.05, 0.045)}
CRUST_A = 0.97
RING_RGB, RING_A = (0.60, 0.09, 0.035), 0.5  # red ring around every fissure (darkens the Color)
LINE_RGB, LINE_A = (0.045, 0.03, 0.025), 0.97  # contour on every plane edge (the anime read of Earth)
ASH_RGB = (0.40, 0.34, 0.31)  # thin light band under a top plane
# Sizes in units of the unit mesh (largest dimension 1), turned into atlas px by the packing density.
SEAM = {"top": 0.026, "side": 0.034, "bottom": 0.05}  # fissure width
PLATE = {"top": 0.05, "side": 0.035, "bottom": 0.025}  # area of one crust plate (big faces: 3-6 plates)
RING_U, LINE_U, ASH_U = 0.022, 0.014, 0.012


def face_kind(nz):
    return "top" if nz > E.TOP_Z else "bottom" if nz < E.BOTTOM_Z else "side"


def load_png(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    rgba = np.array(img.pixels[:], dtype=float).reshape(h, w, 4)[::-1].copy()
    bpy.data.images.remove(img)
    return rgba


def paint_lava(faces, density):
    """Same islands as EarthRock (f["rect"], f["poly"] from E.paint_atlas); crust plates with see-through
    fissures, a red ring around them, an ash band under top planes, a dark contour on every edge."""
    atlas = np.zeros((ATLAS, ATLAS, 4))
    seam_px = {k: v * density for k, v in SEAM.items()}
    ring_px, line_px, ash_px = RING_U * density, LINE_U * density, ASH_U * density
    for index, f in enumerate(faces):
        x0, y0, w, h = f["rect"]
        poly = f["poly"]
        rnd = np.random.default_rng(1000 + index)
        ys, xs = np.mgrid[y0:y0 + h, x0:x0 + w] + 0.5
        area = sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))
        sign = 1 if area > 0 else -1
        dist = []
        for i in range(len(poly)):
            (ax, ay), (bx, by) = poly[i], poly[(i + 1) % len(poly)]
            length = math.hypot(bx - ax, by - ay) or 1
            nx, ny = -(by - ay) / length * sign, (bx - ax) / length * sign
            dist.append((xs - ax) * nx + (ys - ay) * ny)
        inside = np.minimum.reduce(dist)
        kind = face_kind(f["normal"].z)
        # plates: a Voronoi of a few seeds inside the face; the fissure is the band along the cell borders
        plates = int(np.clip(round(f["area"] / PLATE[kind]), 1, 14))
        hot = np.full(inside.shape, 1e9)
        candidates = np.argwhere(inside > seam_px[kind])
        if plates >= 2 and len(candidates) >= plates:
            pick = candidates[rnd.choice(len(candidates), plates, replace=False)]
            dists = np.stack([np.hypot(ys - (y0 + py + 0.5), xs - (x0 + px + 0.5)) for py, px in pick])
            dists.sort(axis=0)
            border = (dists[1] - dists[0]) / 2
            jitter = (d.noise([xs / 18.0, ys / 18.0], (64, 64), 2, seed=index) - 0.5) * seam_px[kind] * 0.35
            hot = border + jitter - seam_px[kind] / 2
        if kind == "bottom" and len(candidates) > 0:  # molten pits underneath
            for _ in range(1 + int(f["area"] > 0.12)):
                py, px = candidates[rnd.integers(len(candidates))]
                radius = rnd.uniform(0.03, 0.05) * density
                hot = np.minimum(hot, np.hypot(ys - (y0 + py + 0.5), xs - (x0 + px + 0.5)) - radius)
        body = np.zeros((h, w, 4))
        body[..., :3] = CRUST[kind]
        body[..., 3] = CRUST_A
        nz = f["normal"].z
        for i, neighbour in enumerate(f["edgeNeighbourZ"]):
            if nz <= E.TOP_Z and neighbour > E.TOP_Z:
                band = np.clip(1 - np.abs(dist[i] - line_px - ash_px / 2) / (ash_px / 2), 0, 1)
                body[..., :3] = body[..., :3] * (1 - band[..., None]) + np.array(ASH_RGB) * band[..., None]
        ring = np.clip(0.5 - (hot - ring_px), 0, 1)
        core = np.clip(0.5 - hot, 0, 1)
        body[..., :3] = body[..., :3] * (1 - ring[..., None]) + np.array(RING_RGB) * ring[..., None]
        body[..., 3] = body[..., 3] * (1 - ring) + RING_A * ring
        body[..., 3] = body[..., 3] * (1 - core)  # the fissure: the part Color shows (rgb stays red: no dark fringe)
        line = np.clip(line_px + 0.5 - inside, 0, 1)
        body[..., :3] = body[..., :3] * (1 - line[..., None]) + np.array(LINE_RGB) * line[..., None]
        body[..., 3] = body[..., 3] * (1 - line) + LINE_A * line
        tile = np.zeros((h, w, 4))
        tile[..., :3] = LINE_RGB
        tile[..., 3] = LINE_A
        cover = np.clip(inside + 0.5, 0, 1)[..., None]
        atlas[y0:y0 + h, x0:x0 + w] = tile * (1 - cover) + body * cover
    return atlas


# ---------------------------------------------------------------- 2D textures (mye_draw), colours baked


def cells_of(X, Y, seeds):
    D = np.stack([np.hypot(X - sx, Y - sy) for sx, sy in seeds])
    order = np.argsort(D, axis=0)
    nearest = order[0]
    D.sort(axis=0)
    return nearest, (D[1] - D[0]) / 2


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def pool():
    """4x4 one-shot (8 drawings on 2s): a lobed pool seen from above, cooling over its life. Early: orange
    body with yellow cells and thin dark-red seams [FOLHA EL-08], a dark crumbly rim, a few crust plates at
    the rim. The plates spread inward, the yellow shrinks, the body turns red; at the end crust everywhere
    with dull red cracks. The game grows it (Size) and fades it (Transparency)."""
    X, Y = d.grid(256, zoom=0.9)
    g = d.rng_for("lava-pool")
    lobes = [(0.0, 0.0, 0.5)]
    for index in range(7):
        a = 2 * math.pi * (index + g.uniform(0.15, 0.85)) / 7
        reach = g.uniform(0.32, 0.5)
        lobes.append((math.cos(a) * reach, math.sin(a) * reach, g.uniform(0.2, 0.34)))
    seeds = []
    for gy in np.linspace(-0.8, 0.8, 6):
        for gx in np.linspace(-0.8, 0.8, 6):
            seeds.append((gx + g.uniform(-0.1, 0.1), gy + g.uniform(-0.1, 0.1)))
    nearest, seam = cells_of(X, Y, seeds)
    cool_at = np.array([0.12 + 0.62 * (1 - min(math.hypot(sx, sy) / 0.85, 1)) + g.uniform(-0.12, 0.12) for sx, sy in seeds])
    frames = []
    for k in range(8):
        p = k / 7
        spread = 0.86 + 0.14 * float(d.ease_out(min(p / 0.35, 1.0), 2))
        body = d.melt([d.circle(X, Y, x * spread, y * spread, r * (0.94 + 0.06 * spread)) for x, y, r in lobes], 0.12)
        body = d.wobble(X, Y, body, 0.018, 6, seed=3)
        inner = d.inset(body, 0.075)
        yellow_gap = 0.03 + 0.1 * p
        yellow = d.clip(yellow_gap - seam, d.inset(body, 0.1))
        red_seam = d.clip(seam - 0.009, d.inset(body, 0.05))
        visible = p >= cool_at[nearest]
        gap = np.clip(0.032 - 0.022 * (p - cool_at[nearest]) / 0.5, 0.01, 0.032)
        plate = np.where(visible, gap - seam, 1.0)
        plate = d.clip(d.wobble(X, Y, plate, 0.01, 9, seed=k), d.inset(body, 0.02))
        plate_lit = d.clip(d.inset(plate, 0.03), d.side(X, Y, (-1, 0.9), (1, -0.6)))
        layers = [
            (body, (52, 26, 20)),  # crumbly crust rim
            (d.inset(body, 0.035), mix((176, 34, 16), (120, 26, 14), p)),
            (inner, mix((255, 112, 24), (196, 50, 20), p)),
        ]
        if p < 0.8:
            layers.append((yellow, mix((255, 206, 72), (255, 140, 36), p / 0.8)))
        layers += [
            (red_seam, mix((178, 36, 16), (112, 24, 14), p)),
            (plate, (46, 29, 25)),
            (plate_lit, (70, 48, 41)),
        ]
        frames.append(d.border_fade(X, Y, d.paint(X, layers), 0.04))
    return d.sheet(d.hold(frames, 2), 4)


def splash():
    """4x4 one-shot (8 drawings on 2s): a thick magma splash as a crown of heavy tongues [LIVRO p.44: the
    lava of an eruption drawn as vertical clumps with drops above]. The tongues shoot up from a squat mass
    with a fat drop at each tip, slow down, thin and break; the drops fall and shrink; dark crust specks
    appear. Rim dark red, body orange, a yellow core while fresh. Never thin spray (that reads as water)."""
    X, Y = d.grid(256, zoom=0.92)
    g = d.rng_for("lava-splash")
    tongues = []
    for index in range(5):
        a = math.radians(90 + (index - 2) * 15 + g.uniform(-6, 6))
        tongues.append((g.uniform(-0.15, 0.15), a, g.uniform(0.85, 1.2), g.uniform(0.12, 0.17), g.uniform(-0.12, 0.12)))
    specks = [(g.uniform(-0.25, 0.25), g.uniform(-0.7, -0.55), g.uniform(0.035, 0.06)) for _ in range(3)]
    frames = []
    for k in range(8):
        p = (k + 0.5) / 8
        rise = float(d.ease_out(min(p / 0.35, 1.0), 2))
        fall = max(0.0, p - 0.35)
        parts = [d.ellipse(X, Y, 0.0, -0.66, 0.46 * (1 - 0.3 * p), 0.2 * (1 - 0.45 * p), 0.0)]
        for bx, a, length, width, bend in tongues:
            tip = (bx + math.cos(a) * length * rise, -0.62 + math.sin(a) * length * rise - 1.8 * fall * fall)
            drop = width * 1.15 * (1 - 0.3 * p)
            parts.append(d.ellipse(X, Y, tip[0], tip[1], drop * 0.9, drop * 1.15, a))
            if p < 0.62:
                thin = 1 - max(0.0, p - 0.3) / 0.32
                mid = ((bx + tip[0]) / 2 + bend, (-0.62 + tip[1]) / 2)
                parts.append(d.stroke(X, Y, [(bx, -0.62), mid, tip], width * thin, width * 0.55 * thin))
        shape = d.melt(parts, 0.06)
        layers = [(shape, (124, 24, 12)), (d.inset(shape, 0.025), (255, 104, 22))]
        if p < 0.65:
            layers.append((d.clip(d.inset(shape, 0.06), d.side(X, Y, (-1, 0.2), (1, -0.4))), (255, 204, 66)))
        if p > 0.3:
            layers.append((d.clip(d.union(*[d.circle(X, Y, sx, sy, sr * min(1, (p - 0.3) * 3)) for sx, sy, sr in specks]), d.inset(shape, 0.02)), (58, 28, 20)))
        frames.append(d.border_fade(X, Y, d.paint(X, layers), 0.04))
    return d.sheet(d.hold(frames, 2), 4)


def lava_crack():
    """Glowing radial crack on the ground: a dark broken lip, a red edge, an orange body and a narrow
    yellow core; a molten pit at the centre. Colours baked; drawn as a flat particle (LightInfluence 0)."""
    X, Y = d.grid(512, zoom=0.94)
    g = random.Random(43)
    lines = []
    start = g.uniform(0, 2 * math.pi)
    for index in range(7):
        angle = start + 2 * math.pi * index / 7 + g.uniform(-0.25, 0.25)
        reach = g.uniform(0.6, 0.94)
        pts, heading, point = [(0.0, 0.0)], angle, (math.cos(angle) * 0.1, math.sin(angle) * 0.1)
        pts.append(point)
        for _ in range(5):
            heading += g.uniform(-0.45, 0.45)
            point = (point[0] + math.cos(heading) * reach / 5, point[1] + math.sin(heading) * reach / 5)
            pts.append(point)
        lines.append(d.stroke(X, Y, pts, 0.075, 0.02, samples=24))
        if g.random() < 0.75:
            k = g.randrange(2, 4)
            bx, by = pts[k]
            h2 = heading + g.choice((-1, 1)) * g.uniform(0.5, 0.9)
            b_pts = [(bx, by)]
            for _ in range(3):
                bx, by = bx + math.cos(h2) * reach * 0.12, by + math.sin(h2) * reach * 0.12
                h2 += g.uniform(-0.4, 0.4)
                b_pts.append((bx, by))
            lines.append(d.stroke(X, Y, b_pts, 0.04, 0.012))
    pit = d.wobble(X, Y, d.circle(X, Y, 0, 0, 0.16), 0.02, 7, seed=5)
    shape = d.union(pit, *lines)
    return d.border_fade(X, Y, d.paint(X, [
        (shape - 0.02, (36, 20, 16)),
        (shape, (176, 34, 16)),
        (d.inset(shape, 0.012), (255, 116, 26)),
        (d.inset(shape, 0.026), (255, 214, 92)),
    ]), 0.06)


# ---------------------------------------------------------------- previews (Blender Workbench mock-ups)


def stamp(image, cam, point, frame, size, tint=None, rotation=0.0, emission=0.0, opacity=1.0):
    x, y, per_stud, depth = E.project(cam, point)
    if depth <= 0:
        return
    px = max(4, int(size * per_stud))
    d.over(image, d.resize(frame, px, px, rotation), int(x - px / 2), int(y - px / 2), tint=tint, opacity=opacity, emission=emission)


def ground_with(stamps, centre, size=60):
    """A floor plane with flat drawings baked in: stamps = [(rgba, (x, y), radius, angle)]."""
    tex = np.zeros((1024, 1024, 3))
    tex[...] = np.array(GROUND_RGB) / 255
    for rgba, (cx, cy), radius, angle in stamps:
        px = max(4, int(radius * 2 / size * 1024))
        gx = (cx - centre[0] + size / 2) / size * 1024
        gy = (1 - (cy - centre[1] + size / 2) / size) * 1024
        d.over(tex, d.resize(rgba, px, px, angle), int(gx - px / 2), int(gy - px / 2))
    bpy.ops.mesh.primitive_plane_add(size=size, location=(centre[0], centre[1], 0))
    plane = bpy.context.active_object
    plane.data.materials.append(E.textured_material("Ground", E.image_from("Ground", np.dstack([tex, np.ones(tex.shape[:2])]))))
    return plane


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
    scene.world.color = (0.42, 0.40, 0.42)
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.image_settings.file_format = "PNG"

    # the Earth layout, rebuilt and checked against the published EarthRock
    built = [(name, *E.hull(points, 10 if "Spike" in name or "Pillar" in name else 18)) for name, points, _ in E.ROCKS]
    bms = [(name, bm) for name, bm, _ in built]
    for _, bm in bms:
        bm.loops.layers.uv.verify()
    faces = E.collect(bms)
    density = E.pack(faces)
    earth_atlas = E.paint_atlas(faces, density)
    published = load_png(os.path.join(REPO, "assets", "Earth", "publish", "EarthRock.png"))
    layout_error = float(np.abs(published[..., 3] - earth_atlas[..., 3]).mean())
    assert layout_error < 0.01, f"the Earth atlas layout changed ({layout_error}): LavaRock would not fit the imported meshes"
    E.assign_uvs(bms, faces)
    atlas = paint_lava(faces, density)
    d.write_png(os.path.join(PUBLISH, "LavaRock.png"), atlas)
    pool_sheet, splash_sheet, crack_img = pool(), splash(), lava_crack()
    d.write_png(os.path.join(PUBLISH, "LavaPool.png"), pool_sheet)
    d.write_png(os.path.join(PUBLISH, "LavaSplash.png"), splash_sheet)
    d.write_png(os.path.join(PUBLISH, "LavaCrack.png"), crack_img)
    dust_sheet = load_png(os.path.join(REPO, "assets", "Earth", "publish", "EarthDust.png"))
    chip_sheet = load_png(os.path.join(REPO, "assets", "Earth", "publish", "EarthChips.png"))

    materials = {state: E.textured_material(f"Lava{state}", E.image_from(f"Lava{state}", E.composite_preview(atlas, rgb)))
                 for state, rgb in (("Hot", HOT), ("Warm", WARM), ("Cooling", COOLING), ("Cold", COLD))}
    meshes = {}
    for name, bm, _ in built:
        for state, material in materials.items():
            mesh = bpy.data.meshes.new(f"{name}{state}")
            bm.to_mesh(mesh)
            for poly in mesh.polygons:
                poly.use_smooth = False
            mesh.materials.append(material)
            meshes[(name, state)] = mesh
    dims = {name: b for name, _, b in built}
    pool_frames = [E.cell(pool_sheet, k * 2, 4) for k in range(8)]
    splash_frames = [E.cell(splash_sheet, k * 2, 4) for k in range(8)]
    dust_frames = [E.cell(dust_sheet, k * 2, 4) for k in range(8)]
    chip_frames = [E.cell(chip_sheet, k, 2) for k in range(4)]
    ASH, STEAM, EMBER = (64, 56, 54), (226, 196, 172), (255, 150, 50)
    rng = random.Random(9)

    def clear_pose():
        for obj in list(scene.objects):
            if obj.type != "CAMERA":
                bpy.data.objects.remove(obj)

    def rock(name, state, location, size, rotation):
        return E.place(meshes[(name, state)], f"{name}{state}", location, size, rotation)

    def embers(cam, image, centre, count, spread, rise):
        for _ in range(count):
            p = Vector((centre[0] + rng.uniform(-spread, spread), centre[1] + rng.uniform(-spread, spread), centre[2] + rng.uniform(0.2, rise)))
            stamp(image, cam, p, rng.choice(chip_frames), rng.uniform(0.18, 0.35), EMBER, rng.uniform(0, 6.28), emission=0.3)

    def puffs(cam, image, points, size, tint, drawing=3, opacity=1.0):
        for p in sorted(points, key=lambda q: -E.project(cam, q)[3]):
            stamp(image, cam, p, dust_frames[drawing], size * rng.uniform(0.85, 1.15), tint, opacity=opacity)

    # 1. rocks: every mesh hot, then one chunk through the four Color states
    clear_pose()
    ground_with([], (9, 3))
    x = 0.0
    for name, size in (("RockChunk1", 2.6), ("RockChunk2", 1.8), ("RockChunk3", 1.2), ("RockSpike1", 4.5), ("RockSpike2", 4.0), ("RockPillar", 5.0), ("RockSlab", 3.0)):
        rock(name, "Hot", (x + size * 0.5, 0, dims[name].z * size / 2), size, (0, 0, 0.5))
        x += size + 0.8
    for index, state in enumerate(("Hot", "Warm", "Cooling", "Cold")):
        rock("RockChunk2", state, (4 + index * 3.6, 6, 1.0), 2.3, (0.4, 0.2, 0.9))
    cam = E.setup_render((x / 2, -17, 6), (x / 2, 2, 1.8), fov=44)
    d.write_png(os.path.join(PREVIEW, "rocks.png"), E.render(os.path.join(PREVIEW, "rocks.png")))

    # 2. texture board: atlas hot and cold, pool cooling, splash, crack, on light and dark
    board = np.full((900, 1700, 3), 0.86)
    board[450:] = 0.16
    d.over(board, d.resize(E.composite_preview(atlas, HOT), 400), 10, 25)
    d.over(board, d.resize(E.composite_preview(atlas, COLD), 400), 10, 475)
    for k in range(8):
        frame = d.resize(pool_frames[k], 150)
        d.over(board, frame, 420 + (k % 4) * 152, 20 + (k // 4) * 152)
        d.over(board, frame, 420 + (k % 4) * 152, 470 + (k // 4) * 152)
        splat = d.resize(splash_frames[k], 110)
        d.over(board, splat, 1030 + (k % 4) * 112, 30 + (k // 4) * 112)
        d.over(board, splat, 1030 + (k % 4) * 112, 480 + (k // 4) * 112)
    d.over(board, d.resize(crack_img, 210), 1110, 235)
    d.over(board, d.resize(crack_img, 210), 1110, 685)
    d.write_png(os.path.join(PREVIEW, "textures.png"), board)

    # 3. A: the magma rock has hit the target: hot fragments, splashes, a pool stuck to the floor, smoke
    clear_pose()
    ground_with([(pool_frames[1], (0.0, 22.6), 2.4, 0.3), (crack_img, (0.2, 23.0), 1.6, 1.1)], (0, 16))
    target = bpy.data.meshes.new("Target")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(target)
    E.place(target, "Target", (0, 24.6, 2.5), 1.0, (0, 0, 0), E.flat_material("Target", (96, 104, 118))).scale = (2.2, 1.6, 5)
    impact = Vector((0, 23.6, 2.6))
    pieces = [("RockChunk1", 1.1, Vector((0.3, -0.7, 0.4)), "Warm"), ("RockChunk2", 0.8, Vector((-1.4, -1.5, 1.2)), "Hot"), ("RockChunk3", 0.6, Vector((1.5, -1.7, 0.9)), "Hot"),
              ("RockChunk2", 0.5, Vector((-0.6, -2.6, 2.0)), "Hot"), ("RockChunk3", 0.4, Vector((2.1, -0.9, 1.9)), "Warm"), ("RockChunk1", 0.35, Vector((-2.1, -0.8, 0.3)), "Cooling")]
    for name, size, offset, state in pieces:
        rock(name, state, impact + offset, size, Euler((rng.uniform(0, 6), rng.uniform(0, 6), rng.uniform(0, 6))))
    cam = E.setup_render((-7, 15, 4.5), (0, 22.5, 2.4))
    image = E.render(os.path.join(PREVIEW, "A_impact.png"))
    puffs(cam, image, [impact + Vector((x, 0.2, z)) for x, z in ((-1.0, 1.0), (0.8, 1.6))], 3.0, ASH, drawing=4, opacity=0.85)
    for offset, size, frame in ((Vector((0, -0.8, 0.0)), 2.6, 1), (Vector((-1.2, -1.2, -0.8)), 1.6, 3), (Vector((1.3, -1.0, -0.6)), 1.5, 2), (Vector((0.2, -1.5, -1.7)), 1.8, 5)):
        stamp(image, cam, impact + offset, splash_frames[frame], size, rotation=rng.uniform(-0.4, 0.4))
    embers(cam, image, impact + Vector((0, -1.6, 0)), 12, 2.4, 2.6)
    d.write_png(os.path.join(PREVIEW, "A_impact.png"), image)

    # 4. B: the flow: fresh lobes at the front, cooled crust behind, a crust plate breaking, a rock riding
    clear_pose()
    stamps = []
    y = 4.0
    while y < 24:
        age = (24 - y) / 20  # 0 at the front
        stamps.append((pool_frames[min(7, int(age * 7.5))], (rng.uniform(-0.3, 0.3), y), 1.9 + rng.uniform(-0.2, 0.3), rng.uniform(0, 6.28)))
        y += 1.6
    stamps.append((pool_frames[0], (0.0, 24.6), 2.6, 0.4))
    ground_with(stamps, (0, 15))
    rock("RockChunk1", "Warm", (0.2, 24.4, 0.35), 1.6, (0.3, 0.1, 0.4))
    rock("RockSlab", "Cooling", (-0.4, 18.5, 0.12), 2.0, (0.05, -0.08, 0.6))
    rock("RockSlab", "Cold", (0.5, 13.0, 0.1), 2.2, (0.06, 0.04, 2.2))
    for offset, size in ((Vector((-0.6, 20.6, 0.2)), 0.7), (Vector((0.3, 21.2, 0.25)), 0.55), (Vector((-0.1, 20.2, 0.5)), 0.45)):
        rock("RockSlab", "Cooling", offset, size, (rng.uniform(0, 1), rng.uniform(0, 1), rng.uniform(0, 6)))
    cam = E.setup_render((-7.5, 6, 6.5), (0, 17, 0.4), fov=54)
    image = E.render(os.path.join(PREVIEW, "B_flow.png"))
    puffs(cam, image, [Vector((rng.uniform(-0.3, 0.3), yy, 1.0 + (24 - yy) * 0.05)) for yy in (8.0, 12.0, 16.0, 20.0)], 2.0, ASH, drawing=5, opacity=0.6)
    stamp(image, cam, Vector((0.4, 24.9, 0.9)), splash_frames[2], 1.4)
    embers(cam, image, Vector((0, 23.0, 0)), 8, 1.4, 2.0)
    d.write_png(os.path.join(PREVIEW, "B_flow.png"), image)

    # 5. C: the eruption at its peak: glowing cracks, crust rocks tilted out, magma column, residual pools
    clear_pose()
    centre = Vector((0, 18, 0))
    ground_with([(crack_img, (0, 18), 6.5, 0.7), (crack_img, (4.2, 15.6), 2.2, 2.1), (crack_img, (-4.0, 20.6), 2.4, 0.2),
                 (pool_frames[2], (1.6, 19.8), 2.4, 1.0), (pool_frames[3], (-2.0, 16.5), 2.0, 2.0), (pool_frames[5], (3.4, 21.5), 1.6, 0.4), (pool_frames[6], (-3.6, 14.2), 1.5, 2.8)], (0, 16))
    for index in range(5):
        a = 2 * math.pi * index / 5 + 0.4
        name = ("RockChunk1", "RockSpike1", "RockChunk2", "RockSpike2", "RockChunk3")[index]
        size = (2.8, 3.6, 2.2, 3.2, 2.0)[index]
        out = Vector((math.cos(a), math.sin(a), 0))
        rock(name, "Warm" if index % 2 else "Hot", centre + out * 2.6 + Vector((0, 0, size * 0.3)), size, (math.sin(a) * -0.55, math.cos(a) * 0.55, rng.uniform(0, 6.28)))
    for name, offset, size in (("RockChunk2", Vector((1.2, 0.4, 7.5)), 0.9), ("RockChunk3", Vector((-1.5, -0.6, 6.2)), 0.7), ("RockChunk1", Vector((0.4, -1.4, 9.0)), 0.6), ("RockChunk3", Vector((-0.6, 1.0, 10.2)), 0.45)):
        rock(name, "Hot", centre + offset, size, Euler((rng.uniform(0, 6), rng.uniform(0, 6), rng.uniform(0, 6))))
    cam = E.setup_render((-12, 2, 7.0), (0, 18, 3.8), fov=58)
    image = E.render(os.path.join(PREVIEW, "C_eruption.png"))
    puffs(cam, image, [centre + Vector((rng.uniform(-1.2, 1.2), rng.uniform(-1.2, 1.2), 10 + k * 1.6)) for k in range(4)], 4.2, ASH, drawing=4, opacity=0.9)
    puffs(cam, image, [centre + Vector((math.cos(a) * 3.4, math.sin(a) * 3.4, 0.8)) for a in np.linspace(0, 2 * math.pi, 5, endpoint=False)], 2.8, STEAM, drawing=2, opacity=0.7)
    for k in range(7):
        stamp(image, cam, centre + Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), 1.2 + k * 1.2)), splash_frames[min(7, k)], 3.6 - k * 0.25, rotation=rng.uniform(-0.3, 0.3))
    embers(cam, image, centre + Vector((0, 0, 3)), 22, 3.0, 8.0)
    d.write_png(os.path.join(PREVIEW, "C_eruption.png"), image)

    manifest = {
        "library": "Lava",
        "version": "study-v1",
        "source": "assets/Lava/generate.py (procedural, original); art: docs/art-production/lava/STUDY_V1.md",
        "meshes": "none new: the 7 Earth meshes (assets/Earth/publish/EarthRocks.glb, ReplicatedStorage.Assets.Vfx.Earth)",
        "layoutCheck": {"against": "assets/Earth/publish/EarthRock.png", "meanAlphaError": round(layout_error, 5)},
        "textures": {
            "LavaRock": {"file": "LavaRock.png", "size": [ATLAS, ATLAS], "use": "TextureID of every Lava rock (the Earth meshes; same UVs as EarthRock)",
                         "mode": "straight alpha OVER the part Color: opaque dark crust plates, TRANSPARENT fissures (the Color shows: hot = yellow orange, cooled = dark red), red ring around fissures, contour on every edge"},
            "LavaPool": {"file": "LavaPool.png", "size": [1024, 1024], "use": "pools, the flow and residual lava (flat ParticleEmitter, VelocityPerpendicular, LightInfluence 0)",
                         "mode": "Grid4x4 OneShot over the lifetime (8 drawings on 2s): hot cells -> crust plates; colours baked, Color white"},
            "LavaSplash": {"file": "LavaSplash.png", "size": [1024, 1024], "use": "thick magma splashes and the eruption column (ParticleEmitter, LightInfluence 0)",
                           "mode": "Grid4x4 OneShot over the lifetime (8 drawings on 2s); colours baked, Color white"},
            "LavaCrack": {"file": "LavaCrack.png", "size": [512, 512], "use": "glowing ground crack (flat ParticleEmitter, LightInfluence 0)", "mode": "colours baked, Color white"},
        },
        "reused": {"EarthDust": "ash (dark) and steam (pale warm), tinted", "EarthChips": "embers, tinted orange, LightInfluence 0"},
    }
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, indent=1)
    print("LAVA OK", "density", round(density, 1), "layout error", round(layout_error, 5))


main()
