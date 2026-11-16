"""Central HUB asset set - "Sanctuary of the Six" (Make Your Enemy!).

Run:  blender --background --factory-startup --python generate_hub_assets.py -- [--no-ao] [--only Name,Name]

Builds every asset side by side in one scene, bakes ambient occlusion into the vertex colours, then writes
HubAssets.blend, exports/<Asset>.glb (one file per asset, origin on the ground, front = -Y in Blender,
+Z in the GLB) and HubAssets_stats.json next to this file. 1 unit = 1 stud.
"""
import math
import os
import random
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hub_lib as hl  # noqa: E402
from hub_lib import (Buf, Frame, FlatFrame, FRONT, lifted, circle, bar_poly, lathe, annulus, ring_prism, spiral3d,  # noqa: E402
                     prism, box, tube3d, dome, gem, star, blade, relief_tube, ellipsoid, resample, spiral_from, mat, srgb,
                     SAND, SAND_L, SAND_D, SLATE, SLATE_L, BRONZE, BRONZE_D, GOLD, SOIL, LEAF, LEAF_L, BLOSSOM, GLASS,
                     EMBER, COAL, ELEMENTS, element_gem, element_inlay)
import gate_tools as gt  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
NO_AO = "--no-ao" in ARGS
ONLY = None
if "--only" in ARGS:
    ONLY = set(ARGS[ARGS.index("--only") + 1].split(","))

EXPORTS = os.path.join(HERE, "exports")
SPACING = 48.0
KEY_GEM = mat(srgb(92, 152, 190), 0.0, 0.15, 0.0)  # same blue as the Boss Gate gems

# Pillar ring of the sanctuary: element by angle (degrees, Blender: 0 = east, 90 = north).
PILLAR_ORDER = [("Light", 0), ("Wind", 60), ("Water", 120), ("Darkness", 180), ("Earth", 240), ("Fire", 300)]

t0 = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
STONE_MAT = hl.hub_material("HubStone")
GLOW_MAT = hl.emissive_material("HubGlow", 5.0)

ASSETS = []  # (name, [objects])


def collection(name):
    col = bpy.data.collections.new(name)
    scene.collection.children.link(col)
    return col


def finish(buf, name, col, index, sharp=35.0):
    obj = buf.to_object(name, col, sharp)
    obj.location = (index * SPACING, 0.0, 0.0)
    obj.data.materials.append(STONE_MAT)
    return obj


def register(name, objects):
    ASSETS.append((name, objects))


# ---------------------------------------------------------------- 1. pillar (11 studs, 3.3 footprint)
def build_pillar(index):
    b = Buf()
    box(b, -1.6, 1.6, -1.6, 1.6, 0.0, 0.7, SAND_D, bevel=0.06)
    prism(b, circle(1.42, 8, rot=math.pi / 8), 0.0, 0.42, SAND, FlatFrame(0.7), bevel=0.05)
    lathe(b, [(0.0, 1.1), (1.26, 1.1), (1.34, 1.24), (1.3, 1.4), (1.12, 1.48), (1.02, 1.56), (0.0, 1.56)], SAND_L, segs=48)

    def flute(t):
        return -0.075 * (0.5 + 0.5 * math.cos(16 * t)) ** 1.5

    lathe(b, [(0.0, 1.5), (1.02, 1.5, 0.0), (1.0, 1.8, 1.0), (0.98, 3.4, 1.0), (0.965, 5.2, 1.0), (0.0, 5.2)], SAND, segs=64, flute=flute)
    lathe(b, [(0.0, 5.1), (1.02, 5.1), (1.07, 5.2), (1.07, 5.7), (1.02, 5.8), (0.0, 5.8)], SLATE, segs=48)
    for i in range(8):
        a = i / 8 * 2 * math.pi + math.pi / 8
        c, s = math.cos(a), math.sin(a)
        ellipsoid(b, (1.07 * c, 1.07 * s, 5.45), [(0.09 * c, 0.09 * s, 0), (-0.14 * s, 0.14 * c, 0), (0, 0, 0.14)], GOLD, 1)
    lathe(b, [(0.0, 5.7), (0.95, 5.7, 0.0), (0.94, 5.9, 1.0), (0.9, 7.6, 1.0), (0.86, 9.1, 1.0), (0.86, 9.3, 0.0), (0.0, 9.3)], SAND, segs=64, flute=flute)
    lathe(b, [(0.0, 9.25), (0.92, 9.25), (0.98, 9.35), (0.98, 9.5), (0.9, 9.6), (0.0, 9.6)], SAND_L, segs=48)
    lathe(b, [(0.0, 9.55), (0.9, 9.55), (0.98, 9.75), (1.2, 10.0), (1.45, 10.25), (1.5, 10.4), (0.0, 10.4)], SAND_L, segs=32)
    box(b, -1.5, 1.5, -1.5, 1.5, 10.35, 10.78, SAND, bevel=0.05)
    box(b, -1.65, 1.65, -1.65, 1.65, 10.78, 11.0, SAND_D, bevel=0.04)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        radial = (math.cos(a), math.sin(a), 0.0)
        centre = (1.2 * radial[0], 1.2 * radial[1], 10.02)
        pts, radii = spiral3d(centre, radial, 0.42, -1.15, 0.13, n=34, shrink=0.72, start=math.pi / 2)
        tube3d(b, pts, radii, SAND_L, k=7)
    register("HubPillar", [finish(b, "HubPillar", collection("Hub_HubPillar"), index)])


# ---------------------------------------------------------------- 2. element emblems (plaque r 1.5, front -Y)
def symbol_fire(b, face, name):
    blade(b, (0.0, -0.95), (0.0, 0.98), 0.34, BRONZE, face, h=0.7, bend=0.12, n=9, belly=0.4)
    blade(b, (-0.3, -0.85), (-0.64, 0.4), 0.24, BRONZE, face, h=0.7, bend=-0.22, n=8, belly=0.4)
    blade(b, (0.3, -0.85), (0.64, 0.4), 0.24, BRONZE, face, h=0.7, bend=0.22, n=8, belly=0.4)
    gem(b, (0.0, -0.5), 0.3, 0.44, element_gem(name), lifted(face, 0.1), depth=0.12)


def symbol_water(b, face, name):
    for k, yk in enumerate((-0.6, -0.12, 0.36)):
        xs = np.linspace(-0.88, 0.88, 36)
        path = np.stack([xs, yk + 0.12 * np.sin(xs * 5.5 + k * 1.3)], axis=1)
        w = 0.075 * np.clip(np.minimum(xs + 0.88, 0.88 - xs) / 0.22, 0.3, 1.0)
        relief_tube(b, path, w, BRONZE, face, hs=0.9, k=6)
    gem(b, (0.0, 0.82), 0.3, 0.46, element_gem(name), face, depth=0.12)


def symbol_wind(b, face, name):
    for y0, length, radius, side in ((0.5, 1.25, 0.3, -1), (0.05, 1.5, 0.36, 1), (-0.5, 1.15, 0.28, -1)):
        n = 20
        lead = np.stack([np.linspace(-0.9, -0.9 + length, n), np.full(n, y0) + 0.05 * np.sin(np.linspace(0, 3, n))], axis=1)
        tail = spiral_from(lead[-1], lead[-1] - lead[-2], radius, 1.0, side, shrink=0.85)
        path = resample(np.vstack([lead, tail[1:]]), 0.05)
        w = 0.075 * np.linspace(1.0, 0.3, len(path))
        relief_tube(b, path, w, BRONZE, face, hs=0.9, k=6)
    gem(b, (0.7, -0.78), 0.22, 0.3, element_gem(name), face, depth=0.1)


def symbol_earth(b, face, name):
    outline = np.array([(-0.98, -0.5), (-0.6, 0.15), (-0.38, -0.05), (0.02, 0.75), (0.4, 0.12), (0.6, 0.34), (0.98, -0.5)])
    relief_tube(b, resample(outline, 0.05), 0.085, BRONZE, face, hs=0.9, k=6)
    gt.rect(b, -0.98, 0.98, -0.72, -0.58, 0.12, BRONZE, face, bevel=0.02)
    gem(b, (0.0, -0.18), 0.34, 0.5, element_gem(name), face, depth=0.14)


def symbol_light(b, face, name):
    star(b, (0.0, 0.0), [0.98, 0.5] * 4, GOLD, face, w=0.1, h=0.6, centre=False)
    star(b, (0.0, 0.0), [0.66] * 8, GOLD, face, w=0.045, h=0.5, rot=math.pi / 8, centre=False)
    dome(b, (0.0, 0.0), 0.34, GOLD, face, hs=0.7, segs=16, rings=4)
    gem(b, (0.0, 0.0), 0.26, 0.26, element_gem(name), lifted(face, 0.22), depth=0.1, rot=math.pi / 4)


def symbol_darkness(b, face, name):
    t = np.linspace(math.radians(60), math.radians(300), 40)
    path = np.stack([0.78 * np.cos(t), 0.78 * np.sin(t)], axis=1)
    w = 0.3 * np.sin(np.linspace(0, math.pi, 40)) ** 0.8 + 0.02
    relief_tube(b, path, w, BRONZE_D, face, hs=0.7, k=6)
    for c in ((0.42, 0.5), (0.68, 0.0), (0.42, -0.5)):
        star(b, c, [0.16, 0.09] * 2, GOLD, face, w=0.03, h=0.6, centre=False)
    gem(b, (-0.74, 0.0), 0.26, 0.38, element_gem(name), lifted(face, 0.18), depth=0.12)


SYMBOLS = {"Fire": symbol_fire, "Water": symbol_water, "Wind": symbol_wind, "Earth": symbol_earth,
           "Light": symbol_light, "Darkness": symbol_darkness}


def build_emblem(name, index):
    b = Buf()
    prism(b, circle(1.5, 40), 0.0, 0.26, SLATE, FRONT, bevel=0.05)
    ring_prism(b, (0.0, 0.0), 1.3, 1.5, 0.24, 0.44, BRONZE, FRONT, n=48)
    ring_prism(b, (0.0, 0.0), 1.14, 1.22, 0.24, 0.32, element_inlay(name), FRONT, n=48)
    SYMBOLS[name](b, lifted(FRONT, 0.26), name)
    asset = "HubEmblem_" + name
    register(asset, [finish(b, asset, collection("Hub_" + asset), index)])


# ---------------------------------------------------------------- 3. arch between two pillars (16 studs centre to centre)
def build_arch(index):
    b = Buf()
    half_span, spring_z, crown_z, depth = 6.6, 11.0, 13.6, 1.6
    radius = (half_span ** 2 + (crown_z - spring_z) ** 2) / (2 * (crown_z - spring_z))
    cz = crown_z - radius
    a_end = math.asin(half_span / radius)
    edges = np.linspace(-a_end, a_end, 14)
    gap = 0.012
    for i in range(13):
        a0, a1 = edges[i] + gap, edges[i + 1] - gap
        ri, ro, half_depth, m = radius, radius + depth, 0.8, (SAND if i % 2 == 0 else SAND_L)
        if i == 6:
            ri, ro, half_depth, m = radius - 0.3, radius + depth + 0.55, 1.0, SAND_L
        poly = [(ri * math.sin(a0), cz + ri * math.cos(a0)), (ri * math.sin(a1), cz + ri * math.cos(a1)),
                (ro * math.sin(a1), cz + ro * math.cos(a1)), (ro * math.sin(a0), cz + ro * math.cos(a0))]
        gt.slab(b, poly, half_depth, m, bevel=0.06)
    for frame in (Frame(-1.0, -1.0), Frame(1.0, 1.0)):
        gem(b, (0.0, crown_z + 0.62), 0.5, 0.8, KEY_GEM, frame, depth=0.14)
    # moulding along the extrados on both faces
    a = np.linspace(-a_end * 0.985, a_end * 0.985, 60)
    r = radius + depth + 0.06
    for y in (-0.62, 0.62):
        path = np.stack([r * np.sin(a), np.full(60, y), cz + r * np.cos(a)], axis=1)
        tube3d(b, path, 0.11, SAND_D, k=6)
    register("HubArch", [finish(b, "HubArch", collection("Hub_HubArch"), index)])


# ---------------------------------------------------------------- 4. gateway lintel (span 16, origin at its base centre)
def build_lintel(index):
    b = Buf()
    box(b, -8.0, 8.0, -0.85, 0.85, 0.0, 1.5, SAND, bevel=0.05)
    for x in np.arange(-7.2, 7.21, 1.2):
        box(b, x - 0.32, x + 0.32, -1.05, -0.8, 0.95, 1.4, SAND_L, bevel=0.02)
        box(b, x - 0.32, x + 0.32, 0.8, 1.05, 0.95, 1.4, SAND_L, bevel=0.02)
    box(b, -8.3, 8.3, -1.05, 1.05, 1.5, 1.95, SAND_D, bevel=0.05)
    gt.slab(b, [(-7.0, 1.95), (7.0, 1.95), (0.0, 4.3)], 0.75, SAND, bevel=0.06)
    gt.slab(b, [(-5.6, 2.3), (5.6, 2.3), (0.0, 3.75)], 0.88, SLATE, bevel=0.03)
    for s in (-1, 1):
        gt.slab(b, [(s * 7.3, 1.95), (s * 7.3, 2.25), (0.0, 4.72), (0.0, 4.3)], 0.82, SAND_D, bevel=0.04)
    dome(b, (0.0, 2.85), 0.72, BRONZE, Frame(-0.88, -1.0), hs=0.25, segs=24, rings=4)
    dome(b, (0.0, 2.85), 0.72, BRONZE, Frame(0.88, 1.0), hs=0.25, segs=24, rings=4)
    urn = [(0.0, 0.0), (0.3, 0.0), (0.34, 0.15), (0.2, 0.35), (0.28, 0.62), (0.12, 0.8), (0.0, 0.9)]
    for x, z in ((-7.3, 2.1), (7.3, 2.1), (0.0, 4.66)):
        lathe(b, urn, SAND_L, segs=16, centre=(x, 0.0, z))
    register("HubLintel", [finish(b, "HubLintel", collection("Hub_HubLintel"), index)])


# ---------------------------------------------------------------- 5. lantern (5.8 studs; stone + glass)
def build_lantern(index):
    col = collection("Hub_HubLantern")
    b = Buf()
    box(b, -0.65, 0.65, -0.65, 0.65, 0.0, 0.5, SAND_D, bevel=0.05)
    lathe(b, [(0.0, 0.45), (0.38, 0.45), (0.34, 0.7), (0.3, 3.1), (0.36, 3.3), (0.0, 3.3)], SAND, segs=8, rot=math.pi / 8)
    box(b, -0.55, 0.55, -0.55, 0.55, 3.3, 3.6, SLATE, bevel=0.04)
    for sx in (-0.42, 0.42):
        for sy in (-0.42, 0.42):
            box(b, sx - 0.08, sx + 0.08, sy - 0.08, sy + 0.08, 3.6, 4.65, SLATE, bevel=0.015)
    lathe(b, [(0.0, 4.6), (0.95, 4.6), (1.0, 4.75), (0.62, 5.1), (0.3, 5.35), (0.0, 5.45)], SLATE, segs=8, rot=math.pi / 8)
    lathe(b, [(0.0, 5.4), (0.1, 5.4), (0.14, 5.55), (0.08, 5.7), (0.0, 5.78)], BRONZE, segs=10)
    stone = finish(b, "HubLantern_Stone", col, index)
    g = Buf()
    box(g, -0.38, 0.38, -0.38, 0.38, 3.62, 4.62, GLASS, bevel=0.02)
    glass = finish(g, "HubLantern_Glass", col, index)
    glass.data.materials[0] = GLOW_MAT
    register("HubLantern", [stone, glass])


# ---------------------------------------------------------------- 6. brazier (sits on a pillar top; bowl + embers)
def build_brazier(index):
    col = collection("Hub_HubBrazier")
    b = Buf()
    lathe(b, [(0.0, 0.0), (0.55, 0.0), (0.6, 0.15), (0.38, 0.22), (0.34, 0.55), (0.5, 0.72), (1.05, 0.95), (1.3, 1.2),
              (1.38, 1.42), (1.3, 1.5), (1.15, 1.46), (1.0, 1.3), (0.6, 1.1), (0.0, 1.02)], BRONZE, segs=28)
    for i in range(3):
        a = i / 3 * 2 * math.pi + math.pi / 2
        pts = np.array([(0.45 * math.cos(a), 0.45 * math.sin(a), 0.6), (1.1 * math.cos(a), 1.1 * math.sin(a), 1.0),
                        (1.3 * math.cos(a), 1.3 * math.sin(a), 1.45)])
        tube3d(b, resample(pts, 0.15), 0.08, BRONZE_D, k=6)
    bowl = finish(b, "HubBrazier_Bowl", col, index)
    e = Buf()
    ellipsoid(e, (0.0, 0.0, 1.18), [(0.98, 0, 0), (0, 0.98, 0), (0, 0, 0.32)], EMBER, 2)
    rng = random.Random(3)
    for _ in range(6):
        a, r = rng.uniform(0, 2 * math.pi), rng.uniform(0.1, 0.7)
        ellipsoid(e, (r * math.cos(a), r * math.sin(a), 1.42), [(0.2, 0, 0), (0, 0.16, 0), (0, 0, 0.12)], COAL, 1)
    embers = finish(e, "HubBrazier_Embers", col, index)
    embers.data.materials[0] = GLOW_MAT
    register("HubBrazier", [bowl, embers])


# ---------------------------------------------------------------- 7. floor seal (radius 20, relief on top; the centre r < 6.5 stays flat)
def build_seal(index):
    b = Buf()
    prism(b, circle(20.0, 96), 0.0, 0.3, SAND_D, FlatFrame(0.0), bevel=0.08)
    annulus(b, (0, 0), 18.2, 19.4, 0.3, 0.42, SAND_L, n=120)
    annulus(b, (0, 0), 17.3, 17.9, 0.3, 0.36, SLATE, n=120)
    annulus(b, (0, 0), 7.4, 8.4, 0.3, 0.42, SAND_L, n=96)
    annulus(b, (0, 0), 8.6, 9.0, 0.3, 0.36, SLATE, n=96)
    annulus(b, (0, 0), 6.5, 6.9, 0.3, 0.35, BRONZE, n=96)
    top = FlatFrame(0.3)
    for element, deg in PILLAR_ORDER:
        a = math.radians(deg)
        prism(b, bar_poly((0, 0), a, 9.0, 17.3, 1.5), 0.0, 0.1, SAND_L, top, bevel=0.03)
        prism(b, bar_poly((0, 0), a, 9.3, 17.0, 0.5), 0.0, 0.14, element_inlay(element), top, bevel=0.02)
        gem(b, (13.0 * math.cos(a), 13.0 * math.sin(a)), 0.55, 0.9, element_gem(element), FlatFrame(0.44), depth=0.1, rot=a)
        c = (13.2 * math.cos(a + math.pi / 6), 13.2 * math.sin(a + math.pi / 6))
        star(b, c, [1.1, 0.6] * 4, BRONZE, top, w=0.08, h=0.5, rot=a, centre=False)
        dome(b, c, 0.3, BRONZE, top, hs=0.7, segs=12, rings=3)
    for i in range(36):
        a = i / 36 * 2 * math.pi
        dome(b, (18.8 * math.cos(a), 18.8 * math.sin(a)), 0.2, BRONZE, FlatFrame(0.42), hs=0.6, segs=8, rings=3)
    register("HubSeal", [finish(b, "HubSeal", collection("Hub_HubSeal"), index)])


# ---------------------------------------------------------------- 8. balustrade segment (6 long) and post
def build_balustrade(index):
    b = Buf()
    box(b, -3.0, 3.0, -0.4, 0.4, 0.0, 0.4, SAND_D, bevel=0.04)
    box(b, -3.0, 3.0, -0.45, 0.45, 2.5, 2.9, SAND, bevel=0.05)
    profile = [(0.0, 0.38), (0.26, 0.38), (0.3, 0.55), (0.2, 0.75), (0.17, 1.2), (0.27, 1.7), (0.31, 2.0), (0.2, 2.3),
               (0.27, 2.45), (0.27, 2.55), (0.0, 2.55)]
    for x in (-2.4, -1.2, 0.0, 1.2, 2.4):
        lathe(b, profile, SAND_L, segs=12, centre=(x, 0.0, 0.0))
    register("HubBalustrade", [finish(b, "HubBalustrade", collection("Hub_HubBalustrade"), index)])


def build_post(index):
    b = Buf()
    box(b, -0.5, 0.5, -0.5, 0.5, 0.0, 3.0, SAND, bevel=0.05)
    box(b, -0.6, 0.6, -0.6, 0.6, 3.0, 3.3, SAND_D, bevel=0.04)
    lathe(b, [(0.0, 3.28), (0.22, 3.28), (0.3, 3.45), (0.36, 3.7), (0.24, 3.95), (0.1, 4.1), (0.0, 4.15)], SAND_L, segs=16)
    for s in (-1, 1):  # recessed-looking slate panel on the front and back faces
        gt.rect(b, -0.3, 0.3, 0.5, 2.6, 0.04, SLATE, Frame(0.5 * s, 1.0 * s), bevel=0.01)
    register("HubBalusterPost", [finish(b, "HubBalusterPost", collection("Hub_HubBalusterPost"), index)])


# ---------------------------------------------------------------- 9. planter, shrubs, bench
def build_planter(index):
    b = Buf()
    lathe(b, [(0.0, 0.0), (2.2, 0.0), (2.32, 0.2), (2.32, 1.05), (2.2, 1.3), (1.85, 1.3), (1.72, 1.0), (0.0, 1.0)],
          SAND, segs=8, rot=math.pi / 8)
    lathe(b, [(0.0, 0.58), (2.3, 0.58), (2.42, 0.64), (2.42, 0.76), (2.3, 0.82), (0.0, 0.82)], SAND_D, segs=8, rot=math.pi / 8)
    lathe(b, [(0.0, 0.98), (1.74, 0.98), (1.62, 1.12), (0.8, 1.2), (0.0, 1.23)], SOIL, segs=8, rot=math.pi / 8)
    register("HubPlanter", [finish(b, "HubPlanter", collection("Hub_HubPlanter"), index)])


def build_shrub(name, index, seed, blossoms):
    col = collection("Hub_" + name)
    rng = random.Random(seed)
    bm = bmesh.new()
    for _ in range(7):
        r = rng.uniform(0.7, 1.25)
        a, d = rng.uniform(0, 2 * math.pi), rng.uniform(0.0, 1.05)
        centre = (d * math.cos(a), d * math.sin(a), r * 0.72 + rng.uniform(0.0, 0.5))
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r, matrix=Matrix.Translation(centre))
    for v in bm.verts:
        if v.co.z < 0.08:
            v.co.z = 0.08
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    gt.voxel_union(obj, 0.14, smooth=3)
    gt.decimate_to(obj, 2600)
    gt.fill_attributes(obj.data, LEAF)
    height = max(v.co.z for v in obj.data.vertices)

    def leaf_color(p, n):
        t = p.z / height + 0.35 * hl.fbm((p.x * 1.3, p.y * 1.3, p.z * 1.3))
        t = max(0.0, min(1.0, t))
        c = np.array(LEAF[0]) * (1 - t) + np.array(LEAF_L[0]) * t
        if blossoms and n.z > 0.0:
            f = (hl.fbm((p.x * 2.2 + 9, p.y * 2.2, p.z * 2.2)) - 0.08) / 0.3
            f = max(0.0, min(1.0, f)) * min(1.0, n.z * 1.5)
            c = c * (1 - f) + np.array(BLOSSOM[0]) * f
        return tuple(c)

    hl.color_by_vertex(obj, leaf_color)
    gt.finish_shading(obj, 60)
    obj.location = (index * SPACING, 0.0, 0.0)
    obj.data.materials.append(STONE_MAT)
    register(name, [obj])


def build_bench(index):
    b = Buf()
    box(b, -2.4, 2.4, -0.7, 0.7, 1.25, 1.55, SAND_L, bevel=0.06)
    for sx in (-1.8, 1.8):
        gt.slab(b, [(sx - 0.55, 0.0), (sx + 0.55, 0.0), (sx + 0.42, 1.27), (sx - 0.42, 1.27)], 0.55, SAND, bevel=0.05)
    box(b, -2.2, 2.2, -0.74, -0.68, 1.32, 1.48, SLATE, bevel=0.01)
    box(b, -2.2, 2.2, 0.68, 0.74, 1.32, 1.48, SLATE, bevel=0.01)
    register("HubBench", [finish(b, "HubBench", collection("Hub_HubBench"), index)])


# ---------------------------------------------------------------- build
BUILDERS = [("HubPillar", build_pillar), ("HubArch", build_arch), ("HubLintel", build_lintel), ("HubLantern", build_lantern),
            ("HubBrazier", build_brazier), ("HubSeal", build_seal), ("HubBalustrade", build_balustrade),
            ("HubBalusterPost", build_post), ("HubPlanter", build_planter), ("HubBench", build_bench),
            ("HubShrubA", lambda i: build_shrub("HubShrubA", i, 11, False)),
            ("HubShrubB", lambda i: build_shrub("HubShrubB", i, 23, True))]
for element in ELEMENTS:
    BUILDERS.append(("HubEmblem_" + element, (lambda e: lambda i: build_emblem(e, i))(element)))

for index, (name, builder) in enumerate(BUILDERS):
    if ONLY and name not in ONLY:
        continue
    builder(index)
    print("BUILT", name, round(time.time() - t0, 1), "s", flush=True)

all_objects = [o for _, objects in ASSETS for o in objects]
if not NO_AO:
    baked = hl.bake_vertex_ao(all_objects, samples=24, distance=2.5)
    print("AO BAKED", len(baked), "/", len(all_objects), round(time.time() - t0, 1), "s", flush=True)

stats = {"assets": {}, "front": "-Y in Blender, +Z in the GLB (Y up)", "units": "1 unit = 1 stud",
         "pillar_emblem_mount": {"offset": [0.0, -0.55, 7.3], "note": "plaque back against the shaft, front -Y"},
         "pillar_top": 11.0, "arch_span_centre_to_centre": 16.0, "lintel_span": 16.0,
         "lantern_light": [0.0, 0.0, 4.1], "brazier_light": [0.0, 0.0, 1.9]}
os.makedirs(EXPORTS, exist_ok=True)
for name, objects in ASSETS:
    meshes = {}
    for o in objects:
        mean = hl.write_final_colors(o)
        meshes[o.name] = {"triangles": gt.tri_count(o), "vertices": len(o.data.vertices), "mean_color_linear": mean}
    lo, hi = hl.bounds(objects)
    stats["assets"][name] = {"meshes": meshes, "triangles": sum(m["triangles"] for m in meshes.values()),
                             "bbox_min": [round(float(v), 3) for v in lo], "bbox_max": [round(float(v), 3) for v in hi],
                             "size_xyz": [round(float(hi[i] - lo[i]), 3) for i in range(3)]}

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "HubAssets.blend"))
for name, objects in ASSETS:
    path = os.path.join(EXPORTS, name + ".glb")
    mode = hl.export_glb(path, objects)
    stats["assets"][name]["glb_bytes"] = os.path.getsize(path)
    stats["assets"][name]["vertex_color_export"] = mode
stats["total_triangles"] = sum(a["triangles"] for a in stats["assets"].values())
stats["seconds"] = round(time.time() - t0, 1)
hl.write_json(os.path.join(HERE, "HubAssets_stats.json"), stats)
for name, data in stats["assets"].items():
    print("ASSET %-18s %6d tris  size %s" % (name, data["triangles"], data["size_xyz"]))
print("HUB DONE", stats["total_triangles"], "triangles", stats["seconds"], "s")
