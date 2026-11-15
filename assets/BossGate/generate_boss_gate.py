"""BossGate geometry - Frozen Forest sealed gate (Make Your Enemy!).

Run:  blender --background --factory-startup --python generate_boss_gate.py
Writes BossGate_geometry.blend next to this file (procedural material, no textures yet).
Then run bake_boss_gate.py to bake textures and export BossGate.blend / BossGate.glb.

Front faces -Y. Origin at the centre of the base, on the ground. 1 unit = 1 stud.
"""
import math
import os
import random
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gate_tools as gt
from gate_tools import (Buf, Frame, mat, srgb, relief_tube, blade, star, dome, gem, prism, rect, slab, arc_band,
                        ngon, box, tube3d, ellipsoid, pillow, catmull, resample, scroll_path, taper, fbm, tangents)

# ---------------------------------------------------------------- palette (sRGB values, colour reference = dark gate)
STONE = mat(srgb(44, 50, 68), 0.0, 0.88, 1.0)
STONE_L = mat(srgb(58, 65, 84), 0.0, 0.84, 1.0)
STONE_D = mat(srgb(33, 38, 52), 0.0, 0.90, 1.0)
DOOR = mat(srgb(26, 33, 46), 0.35, 0.62, 0.6)
LEAD = mat(srgb(52, 58, 74), 0.75, 0.52, 0.45)
SILVER = mat(srgb(114, 122, 140), 1.0, 0.40, 0.3)
SILVER_D = mat(srgb(86, 94, 112), 1.0, 0.45, 0.3)
MOON_COL, MARE_COL, MOON_PBR = srgb(196, 202, 212), srgb(126, 134, 150), (0.35, 0.5, 0.3)
GEM = mat(srgb(92, 152, 190), 0.0, 0.15, 0.0)
STAR_W = mat(srgb(214, 198, 164), 0.6, 0.30, 0.0)
STAR_B = mat(srgb(140, 190, 224), 0.3, 0.20, 0.0)
ORB = mat(srgb(104, 128, 154), 0.35, 0.2, 0.05)
DARK = mat(srgb(7, 8, 11), 0.0, 0.95, 0.0)
FROST = mat(srgb(212, 222, 234), 0.0, 0.70, 0.3)
SNOW = mat(srgb(238, 243, 250), 0.0, 0.85, 0.5)
ICE = mat(srgb(198, 220, 234), 0.0, 0.12, 0.05)

# ---------------------------------------------------------------- main dimensions
A_HALF, ARCH_SPRING, ARCH_CROWN = 4.45, 14.0, 15.8  # door opening
R_IN = (A_HALF ** 2 + (ARCH_CROWN - ARCH_SPRING) ** 2) / (2 * (ARCH_CROWN - ARCH_SPRING))
CZ_IN = ARCH_CROWN - R_IN
OUT_HALF, OUT_SPRING, OUT_CROWN = 4.6, 17.15, 17.8  # top of the frame
R_OUT = (OUT_HALF ** 2 + (OUT_CROWN - OUT_SPRING) ** 2) / (2 * (OUT_CROWN - OUT_SPRING))
CZ_OUT = OUT_CROWN - R_OUT
CX, SH, SD = 5.75, 1.0, 1.3  # column centre, half-width, half-depth
BEAM_D = 0.95
DOOR_Y, DOOR_BACK, GAP = -0.2, 0.25, 0.03
THRESHOLD = 0.5
MOON_Z, MOON_R = 15.8, 1.8
SUN = (0.0, 9.6)
LOCK = (0.0, 6.8)

D = Frame(DOOR_Y, -1.0)  # door front
DB = Frame(DOOR_BACK, 1.0)  # door back


def lifted(h, frame=D):
    return Frame(frame.y0 + frame.sign * h, frame.sign)


def arch_in(x):
    return CZ_IN + np.sqrt(R_IN ** 2 - np.asarray(x, float) ** 2)


def arch_out(x):
    x = np.clip(np.asarray(x, float), -OUT_HALF, OUT_HALF)
    return CZ_OUT + np.sqrt(R_OUT ** 2 - x ** 2)


def diamond(buf, c, w, length, frame, m=GEM, depth=None):
    prism(buf, ngon(c, [w * 0.72, length * 0.72, w * 0.72, length * 0.72]), 0.0, 0.035, LEAD, frame, bevel=0.012)
    gem(buf, c, w, length, m, lifted(0.03, frame), depth=depth or max(w * 0.3, 0.05))


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def left_of(v):
    return np.array([-v[1], v[0]])


# ---------------------------------------------------------------- architecture
def column_deco(buf, shaft, block):
    for s in (-1, 1):
        rect(buf, CX + s * 0.74 - 0.08, CX + s * 0.74 + 0.08, 1.75, 8.05, 0.07, STONE_L, shaft)
        rect(buf, CX + s * 0.74 - 0.08, CX + s * 0.74 + 0.08, 8.4, 12.8, 0.07, STONE_L, shaft)
        rect(buf, CX + s * 0.32 - 0.035, CX + s * 0.32 + 0.035, 2.15, 7.9, 0.04, STONE_L, shaft, bevel=0.012)
    for z0, z1 in ((1.75, 1.91), (7.9, 8.04), (8.42, 8.56), (12.64, 12.8)):
        rect(buf, CX - 0.66, CX + 0.66, z0, z1, 0.07, STONE_L, shaft)
    rect(buf, CX - 0.022, CX + 0.022, 9.35, 12.45, 0.03, SILVER_D, shaft, bevel=0.008)
    for z, w, length in ((12.15, 0.27, 0.48), (11.42, 0.22, 0.38), (10.8, 0.18, 0.3), (10.28, 0.13, 0.22),
                         (9.86, 0.09, 0.15)):
        diamond(buf, (CX, z), w, length, shaft)
    diamond(buf, (CX, 13.62), 0.2, 0.34, shaft)
    for x0, x1, z0, z1 in ((-0.78, 0.78, 14.98, 15.06), (-0.78, 0.78, 16.04, 16.12),
                           (-0.78, -0.70, 15.06, 16.04), (0.70, 0.78, 15.06, 16.04)):
        rect(buf, CX + x0, CX + x1, z0, z1, 0.05, STONE_L, block, bevel=0.015)
    diamond(buf, (CX, 15.55), 0.4, 0.72, block, depth=0.12)


def crest(buf, frame):
    """Ornament at the top of the arch: four-point star, gem and leaf sprays."""
    c = np.array([0.0, 16.82])
    star(buf, c, [0.62, 0.55, 0.52, 0.55], SILVER, frame, w=0.13, h=0.9)
    gem(buf, c, 0.24, 0.46, GEM, lifted(0.07, frame), depth=0.1)
    for s in (-1, 1):
        root = c + np.array([s * 0.1, -0.12])
        for angle, length, bend in ((6, 2.0, 0.22), (24, 1.6, 0.28), (46, 1.2, 0.3), (72, 0.8, 0.3)):
            a = math.radians(angle)
            tip = root + length * np.array([s * math.cos(a), math.sin(a) * 0.55])
            blade(buf, root, tip, 0.16, SILVER, frame, h=0.7, bend=bend * s)
        gem(buf, c + np.array([s * 2.35, -0.42]), 0.12, 0.2, GEM, frame, depth=0.05)
    # thorny branch along the spandrel
    for s in (-1, 1):
        a = np.linspace(math.radians(9), math.radians(40), 40) * s
        r = R_IN + 0.98
        path = np.stack([r * np.sin(a), CZ_IN + r * np.cos(a)], axis=1)
        relief_tube(buf, path, taper(40, 0.04, 0.012), SILVER_D, frame, hs=0.9, k=4)
        for i in range(4, 38, 5):
            t = path[i + 1] - path[i]
            for side in (-1, 1):
                d = unit(unit(t) * 0.6 + left_of(unit(t)) * side * 0.8)
                blade(buf, path[i], path[i] + d * 0.22, 0.05, SILVER_D, frame, h=0.7)


def build_architecture():
    arch = Buf()
    half = Buf()  # right-hand side, mirrored below
    box(half, 4.55, 6.95, -1.55, 1.55, 0.3, 1.3, STONE_D, 0.05)
    box(half, 4.65, 6.85, -1.45, 1.45, 1.3, 1.55, STONE, 0.04)
    box(half, CX - SH, CX + SH, -SD, SD, 1.5, 14.05, STONE, 0.04)
    box(half, CX - SH - 0.12, CX + SH + 0.12, -SD - 0.12, SD + 0.12, 8.1, 8.34, STONE_L, 0.03)
    box(half, CX - SH - 0.13, CX + SH + 0.13, -SD - 0.13, SD + 0.13, 12.95, 13.25, STONE_L, 0.03)
    for z0, z1, o in ((14.0, 14.22, 0.08), (14.22, 14.5, 0.16), (14.5, 14.8, 0.25)):
        box(half, CX - SH - o, CX + SH + o, -SD - o, SD + o, z0, z1, STONE_L if o > 0.2 else STONE, 0.03)
    box(half, CX - 0.95, CX + 0.95, -1.25, 1.25, 14.75, 16.35, STONE, 0.04)
    for z0, z1, o in ((16.3, 16.5, 0.08), (16.5, 16.8, 0.17), (16.8, 17.15, 0.25)):
        box(half, CX - SH - o, CX + SH + o, -SD - o, SD + o, z0, z1, STONE_L if o > 0.2 else STONE, 0.03)
    box(half, A_HALF, 4.78, -BEAM_D, BEAM_D, THRESHOLD, ARCH_SPRING, STONE_D, 0.03)  # jamb
    column_deco(half, Frame(-SD, -1.0), Frame(-1.25, -1.0))
    column_deco(half, Frame(SD, 1.0), Frame(1.25, 1.0))
    arch.extend(half)
    arch.extend(half, mirror_x=True)

    box(arch, -7.0, 7.0, -1.75, 1.75, -0.6, 0.3, STONE_D, 0.06)
    box(arch, -4.6, 4.6, -1.15, 1.15, 0.3, THRESHOLD, STONE, 0.03)
    box(arch, -0.06, 0.06, -0.06, 0.1, THRESHOLD, ARCH_CROWN + 0.05, DARK, 0.0)  # darkness inside the seam

    # beam: inner arch below, shallow arch on top
    xs = np.linspace(-4.8, 4.8, 73)
    bottom = np.where(np.abs(xs) < A_HALF, arch_in(np.clip(xs, -A_HALF, A_HALF)), ARCH_SPRING)
    poly = np.vstack([np.stack([xs, bottom], axis=1), np.stack([xs[::-1], arch_out(xs[::-1])], axis=1)])
    slab(arch, poly, BEAM_D, STONE, bevel=0.04)
    a_in = math.asin(A_HALF / R_IN)
    a_out = math.asin(4.55 / R_OUT)
    slab(arch, arc_band(R_OUT - 0.3, R_OUT, CZ_OUT, -a_out, a_out), 1.25, STONE_L, bevel=0.04)
    slab(arch, arc_band(R_OUT - 0.52, R_OUT - 0.3, CZ_OUT, -a_out, a_out), 1.1, STONE, bevel=0.03)
    slab(arch, arc_band(R_IN, R_IN + 0.26, CZ_IN, -a_in, a_in), 1.15, STONE_L, bevel=0.04)
    slab(arch, arc_band(R_IN + 0.26, R_IN + 0.44, CZ_IN, -a_in, a_in), 1.05, STONE, bevel=0.03)
    for frame in (Frame(-BEAM_D, -1.0), Frame(BEAM_D, 1.0)):
        r = R_IN + 0.62
        count = int(2 * a_in * r / 0.23)
        for a in np.linspace(-a_in + 0.03, a_in - 0.03, count):
            dome(arch, (r * math.sin(a), CZ_IN + r * math.cos(a)), 0.08, LEAD, frame, hs=0.9, segs=8, rings=3)
        crest(arch, frame)
    return arch


# ---------------------------------------------------------------- doors
def door_rails(buf, frame, back):
    a0, a1 = math.asin(0.085 / R_IN), math.asin(A_HALF / R_IN)
    rect(buf, 4.25, A_HALF, THRESHOLD, 13.98, 0.07, LEAD, frame)
    rect(buf, 0.27, 4.25, THRESHOLD, 0.86, 0.07, LEAD, frame)
    rect(buf, 0.085, 0.27, THRESHOLD, 15.6, 0.07, LEAD, frame)
    prism(buf, arc_band(R_IN - 0.28, R_IN + 0.02, CZ_IN, a0, a1), 0.0, 0.07, LEAD, frame, bevel=0.02)
    if back:
        for z in (4.0, 8.0, 12.0):
            rect(buf, 0.27, 4.25, z, z + 0.32, 0.07, LEAD, frame)
        return
    # thin inner bead
    rect(buf, 4.13, 4.17, 0.95, 13.7, 0.035, SILVER_D, frame, bevel=0.012)
    rect(buf, 0.37, 4.17, 0.95, 0.99, 0.035, SILVER_D, frame, bevel=0.012)
    a2 = math.asin(4.15 / (R_IN - 0.4))
    prism(buf, arc_band(R_IN - 0.42, R_IN - 0.38, CZ_IN, math.asin(0.39 / R_IN), a2), 0.0, 0.035, SILVER_D, frame,
          bevel=0.012)


def build_door():
    """Right door; the left one is its mirror image."""
    buf = Buf()
    xs = np.linspace(4.57, GAP, 40)
    poly = np.vstack([[(GAP, THRESHOLD), (4.57, THRESHOLD)], np.stack([xs, arch_in(xs) + 0.1], axis=1)])
    prism(buf, poly, -(DOOR_BACK - DOOR_Y), 0.0, DOOR, D, bevel=0.05, back=True)
    door_rails(buf, D, False)
    door_rails(buf, DB, True)
    return buf


# ---------------------------------------------------------------- moon
def build_moon():
    rng = random.Random(5)
    craters = []
    while len(craters) < 24:
        r = rng.uniform(0.09, 0.3) if len(craters) > 3 else rng.uniform(0.3, 0.42)
        a, d = rng.uniform(math.pi, 2 * math.pi), math.sqrt(rng.uniform(0.0, 1.0)) * (MOON_R - r - 0.12)
        c = (d * math.cos(a), MOON_Z + d * math.sin(a))
        if all(math.hypot(c[0] - o[0], c[1] - o[1]) > (r + o[2]) * 0.8 for o in craters):
            craters.append((c[0], c[1], r, r * rng.uniform(0.12, 0.2)))

    def surface(x, z):
        r = np.hypot(x, z - MOON_Z)
        h = 0.06 + 0.15 * np.sqrt(np.clip(1 - (r / MOON_R) ** 2, 0, 1))
        shade = np.zeros_like(h)
        for cx, cz, cr, cd in craters:
            q = np.hypot(x - cx, z - cz) / cr
            h += np.where(q < 1, -cd * (1 - q * q), 0.0) + cd * 0.45 * np.exp(-((q - 1.0) / 0.16) ** 2)
            shade += np.where(q < 0.9, 0.55, 0.0)
        return h * np.clip((MOON_R - r) / 0.07, 0, 1), shade

    buf = Buf()
    nx, nz = 44, 36
    for sign in (1, -1):
        grid = np.zeros((nx + 1, nz + 1, 3))
        shade = np.zeros((nx + 1, nz + 1))
        for i, x in enumerate(np.linspace(0.09, MOON_R - 0.003, nx)):
            half = math.sqrt(MOON_R ** 2 - x ** 2)
            zs = np.linspace(MOON_Z - half, min(float(arch_in(x)), MOON_Z + half), nz)
            h, s = surface(np.full(nz, sign * x), zs)
            grid[i + 1, :nz] = np.stack([np.full(nz, sign * x), zs, h], axis=1)
            grid[i + 1, nz] = (sign * x, zs[-1], 0.0)
            for j in range(nz):
                s[j] += 0.6 * max(0.0, min(1.0, 0.5 + 1.5 * fbm(sign * x * 0.9, zs[j] * 0.9, 4.2)))
            shade[i + 1, :nz] = np.clip(s, 0, 1)
            shade[i + 1, nz] = shade[i + 1, nz - 1]
        grid[0] = grid[1]
        grid[0, :, 2] = 0.0
        shade[0] = shade[1]
        faces, cols = [], []
        cols_a, cols_b = np.array(MOON_COL), np.array(MARE_COL)
        w = nz + 1
        for i in range(nx):
            for j in range(nz):
                quad = (i * w + j, (i + 1) * w + j, (i + 1) * w + j + 1, i * w + j + 1)
                faces.append(quad if sign > 0 else quad[::-1])
                m = (shade[i, j] + shade[i + 1, j] + shade[i + 1, j + 1] + shade[i, j + 1]) / 4
                cols.append(cols_a * (1 - m) + cols_b * m)
        buf.add_colored(D.world(grid.reshape(-1, 3)), faces, cols, MOON_PBR)
        # rim along the lower edge
        a = np.linspace(-math.pi / 2, 0.6, 80)
        ring = np.stack([sign * (MOON_R + 0.02) * np.cos(a), MOON_Z + (MOON_R + 0.02) * np.sin(a)], axis=1)
        keep = (np.abs(ring[:, 0]) > 0.1) & (ring[:, 1] < arch_in(ring[:, 0]) - 0.02)
        relief_tube(buf, ring[keep], 0.045, SILVER, D, hs=1.0, k=4)
    return buf


# ---------------------------------------------------------------- constellations
def build_constellations():
    buf = Buf()

    def line(p, q):
        p, q = np.array(p), np.array(q)
        d = unit(q - p)
        relief_tube(buf, np.linspace(p + d * 0.1, q - d * 0.1, 4), 0.018, SILVER, D, hs=0.8, k=2)

    # Taurus, upper left: the V of the Hyades with Aldebaran, and the two horns
    taurus = {"gamma": (-2.55, 13.6, 0.1), "delta": (-2.75, 13.8, 0.085), "epsilon": (-2.92, 14.02, 0.1),
              "beta": (-3.68, 14.08, 0.12), "theta": (-2.74, 13.52, 0.08), "alpha": (-2.98, 13.56, 0.17),
              "zeta": (-3.86, 13.5, 0.1), "lambda": (-2.3, 13.4, 0.08)}
    for a, b in (("gamma", "delta"), ("delta", "epsilon"), ("epsilon", "beta"), ("gamma", "theta"),
                 ("theta", "alpha"), ("alpha", "zeta"), ("gamma", "lambda")):
        line(taurus[a][:2], taurus[b][:2])
    for x, z, size in taurus.values():
        star(buf, (x, z), [size * 1.35, size * 0.75] * 4, STAR_W, D, w=size * 0.4, h=0.7)
    # Pleiades, upper right: a tight cluster, no lines
    for x, z, size in ((3.1, 13.9, 0.12), (3.42, 13.84, 0.09), (3.47, 13.99, 0.07), (2.98, 14.06, 0.09),
                       (2.86, 13.8, 0.085), (3.0, 13.72, 0.08), (2.83, 14.12, 0.07), (2.74, 13.94, 0.06),
                       (2.96, 14.22, 0.055)):
        star(buf, (x, z), [size * 1.35, size * 0.7] * 4, STAR_B, D, w=size * 0.45, h=0.8)
    # loose stars over the doors (deliberately not mirrored)
    for x, z, size in ((-1.45, 11.75, 0.12), (-0.85, 11.1, 0.09), (-2.05, 12.0, 0.08), (-1.2, 10.55, 0.07),
                       (-0.6, 12.5, 0.07), (-3.05, 12.75, 0.09), (-1.75, 10.95, 0.05), (-0.75, 13.35, 0.06),
                       (1.5, 11.3, 0.11), (0.72, 11.75, 0.08), (2.2, 12.05, 0.07), (1.05, 10.75, 0.07),
                       (0.62, 12.62, 0.06), (3.2, 13.15, 0.08), (1.6, 12.0, 0.05), (2.35, 14.5, 0.06),
                       (-1.9, 14.6, 0.055), (1.65, 10.4, 0.05)):
        star(buf, (x, z), [size * 1.3, size * 0.6] * 4, SILVER, D, w=size * 0.38, h=0.7)
    return buf


# ---------------------------------------------------------------- central ornament: sword line, sunburst, wings
def build_central():
    buf, half = Buf(), Buf()
    # sword: a thin vertical line, split by the door seam; no guard, no pommel
    prism(half, [(0.085, 7.75), (0.175, 7.75), (0.15, 11.5), (0.085, 11.5)], 0.0, 0.11, SILVER, D, bevel=0.03)
    prism(half, [(0.085, 11.44), (0.21, 11.54), (0.085, 11.66)], 0.0, 0.12, SILVER, D, bevel=0.025)
    prism(half, [(0.085, 11.64), (0.2, 11.88), (0.085, 12.28)], 0.0, 0.12, GEM, D, bevel=0.04)
    prism(half, [(0.085, 5.3), (0.15, 5.3), (0.085, 4.4)], 0.0, 0.09, SILVER, D, bevel=0.025)
    # sunburst behind the wings
    a = np.linspace(math.radians(-82), math.radians(82), 40)
    relief_tube(half, np.stack([SUN[0] + 0.42 * np.cos(a), SUN[1] + 0.42 * np.sin(a)], axis=1), 0.035, SILVER, D,
                hs=1.0, k=4)
    for i, angle in enumerate(range(-60, 76, 15)):
        d = np.array([math.cos(math.radians(angle)), math.sin(math.radians(angle))])
        length = 1.5 if i % 2 == 0 else 1.0
        blade(half, np.array(SUN) + d * 0.5, np.array(SUN) + d * (0.5 + length), 0.055, SILVER, D, h=0.55, belly=0.12)
    # wings
    root = np.array([0.24, 8.6])
    for angle, length, w in ((36, 2.4, 0.17), (23, 2.15, 0.16), (10, 1.8, 0.15), (-3, 1.4, 0.13), (-16, 1.0, 0.12)):
        d = np.array([math.cos(math.radians(angle)), math.sin(math.radians(angle))])
        blade(half, root, root + d * length, w, SILVER, D, h=0.55, bend=-0.3, n=11)
    for angle, length in ((30, 1.1), (14, 0.95), (-2, 0.72)):
        d = np.array([math.cos(math.radians(angle)), math.sin(math.radians(angle))])
        blade(half, root, root + d * length, 0.12, SILVER, D, h=1.0, bend=-0.25, n=9)
    dome(half, root + np.array([0.05, 0.02]), 0.15, SILVER, D, hs=1.1)
    buf.extend(half)
    buf.extend(half, mirror_x=True)
    # pieces that clasp both doors
    diamond(buf, SUN, 0.26, 0.46, D, depth=0.13)
    diamond(buf, (0.0, 5.6), 0.22, 0.4, D, depth=0.1)
    return buf


# ---------------------------------------------------------------- lock
def rope(buf, ctrl, rho=0.04, pitch=0.22):
    path = resample(catmull(ctrl, 14), 0.03)
    t = tangents(path)
    normal = np.stack([-t[:, 1], t[:, 0]], axis=1)
    s = gt.arc_length(path)
    for phase in (0.0, math.pi):
        phi = 2 * math.pi * s / pitch + phase
        pts = np.stack([path[:, 0] + normal[:, 0] * rho * np.cos(phi), path[:, 1] + normal[:, 1] * rho * np.cos(phi),
                        rho * 1.15 + rho * np.sin(phi)], axis=1)
        tube3d(buf, D.world(pts), rho * 0.95, SILVER_D, k=5)


def build_lock():
    buf, half = Buf(), Buf()
    c = np.array(LOCK)
    prism(buf, ngon(c, [0.98, 0.72] * 8, rot=math.pi / 2), 0.0, 0.12, LEAD, D, bevel=0.03)
    prism(buf, ngon(c, [0.62] * 8, rot=math.pi / 8), 0.0, 0.2, SILVER_D, D, bevel=0.04)
    # escutcheon with a real keyhole recess
    top, floor, n = 0.31, 0.19, 28
    outer = ngon(c, [0.44] * n)
    arc = np.linspace(math.radians(-55), math.radians(235), 14)
    hole = np.vstack([[(-0.085, -0.2), (0.085, -0.2)],
                      np.stack([0.1 * np.cos(arc), 0.085 + 0.1 * np.sin(arc)], axis=1)]) + c
    k = len(hole)
    verts = np.vstack([np.column_stack([outer, np.full(n, top)]), np.column_stack([hole, np.full(k, top)]),
                       np.column_stack([outer, np.full(n, 0.0)]), np.column_stack([hole, np.full(k, floor)])])
    faces = []
    from mathutils import Vector
    from mathutils.geometry import tessellate_polygon
    flat = [Vector((p[0], p[1], 0.0)) for p in outer], [Vector((p[0], p[1], 0.0)) for p in hole]
    points = np.vstack([outer, hole])
    for tri in tessellate_polygon(flat):
        a, b, cc = (points[i] for i in tri)
        ccw = (b[0] - a[0]) * (cc[1] - a[1]) - (b[1] - a[1]) * (cc[0] - a[0]) > 0
        faces.append(tuple(tri) if ccw else tuple(tri[::-1]))
    for i in range(n):
        j = (i + 1) % n
        faces.append((j, i, n + k + i, n + k + j))
    wall = []
    for i in range(k):
        j = (i + 1) % k
        wall.append((n + i, n + j, 2 * n + k + j, 2 * n + k + i))
    buf.add(D.world(verts), faces, SILVER)
    buf.add(D.world(verts), wall, DARK)
    prism(buf, hole, floor - 0.01, floor, DARK, D)
    for i in range(4):
        a = math.pi / 2 * i
        gem(buf, c + 0.8 * np.array([math.cos(a), math.sin(a)]), 0.15, 0.3, GEM, lifted(0.11), depth=0.09,
            rot=a - math.pi / 2)
        a += math.pi / 4
        dome(buf, c + 0.86 * np.array([math.cos(a), math.sin(a)]), 0.045, SILVER, lifted(0.11), hs=0.9, segs=8, rings=3)
    # hasps reaching onto each door, and the ropes hanging from them
    prism(half, [(0.6, 6.69), (1.3, 6.69), (1.43, 6.8), (1.3, 6.91), (0.6, 6.91)], 0.0, 0.1, LEAD, D, bevel=0.025)
    for x in (0.86, 1.14):
        dome(half, (x, 6.8), 0.04, SILVER, lifted(0.09), hs=0.9, segs=8, rings=3)
    a = np.linspace(0, 2 * math.pi, 22)
    relief_tube(half, np.stack([1.5 + 0.12 * np.cos(a), 6.7 + 0.12 * np.sin(a)], axis=1), 0.035, SILVER_D, D, hs=1.0, k=4)
    rope(half, [(1.5, 6.6), (1.32, 5.7), (1.42, 4.85), (1.72, 4.3)])
    rope(half, [(1.72, 4.3), (2.5, 3.98), (3.4, 4.12), (3.98, 4.6)])
    relief_tube(half, np.stack([4.0 + 0.1 * np.cos(a), 4.68 + 0.1 * np.sin(a)], axis=1), 0.03, SILVER_D, D, hs=1.0, k=4)
    dome(half, (1.72, 4.3), 0.13, SILVER_D, D, hs=1.2)
    for tip in ((1.58, 3.75), (1.72, 3.68), (1.86, 3.75)):
        blade(half, (1.72, 4.24), tip, 0.045, SILVER_D, D, h=0.9)
    buf.extend(half)
    buf.extend(half, mirror_x=True)
    return buf


# ---------------------------------------------------------------- dragons
ORB_C, ORB_R = np.array([3.2, 10.02]), 0.5
HEAD = np.array([2.45, 11.05])
HEAD_D = unit((-0.74, -0.67))
HEAD_U = np.array([-0.67, 0.74])


def P(xz, h):
    return np.array([xz[0], DOOR_Y - h, xz[1]])


def build_dragon_organic():
    """Right dragon, full 3D pieces to be fused by a voxel remesh."""
    b = Buf()
    ctrl = [(1.95, 8.6, 0.03), (2.6, 8.42, 0.1), (3.25, 8.58, 0.17), (3.7, 9.1, 0.23), (3.85, 9.9, 0.26),
            (3.75, 10.7, 0.26), (3.4, 11.3, 0.24), (2.95, 11.52, 0.22), (2.6, 11.35, 0.2), (2.45, 11.05, 0.19)]
    body = resample(catmull(ctrl, 14), 0.03)
    s = gt.arc_length(body[:, :2])
    r = body[:, 2] * 1.14 * (1 + 0.08 * np.sin(2 * math.pi * s / 0.14) * np.clip(s / 0.8, 0, 1))
    tube3d(b, np.stack([body[:, 0], DOOR_Y - r * 0.5, body[:, 1]], axis=1), r, SILVER_D, k=12)
    # dorsal spikes, on the side away from the orb
    t = tangents(body[:, :2])
    for target in np.arange(0.7, s[-1] - 0.25, 0.21):
        i = int(np.searchsorted(s, target))
        p, out = body[i, :2], unit(body[i, :2] - ORB_C)
        length = 0.14 + 0.1 * math.sin(math.pi * target / s[-1])
        tip = p + out * (r[i] + length) - t[i] * length * 0.45
        tube3d(b, [P(p + out * r[i] * 0.6, r[i] * 0.5), P((p + out * r[i] + tip) / 2, r[i] * 0.45), P(tip, r[i] * 0.3)],
               [0.06, 0.04, 0.008], SILVER_D, k=5)
    # head
    d, u, depth = HEAD_D, HEAD_U, np.array([0.0, -1.0, 0.0])

    def axes(along, across, deep):
        return [np.array([d[0], 0.0, d[1]]) * along, np.array([u[0], 0.0, u[1]]) * across, depth * deep]

    ellipsoid(b, P(HEAD + d * 0.12, 0.15), axes(0.28, 0.21, 0.2), SILVER_D)
    tube3d(b, [P(HEAD + d * 0.2, 0.15), P(HEAD + d * 0.5, 0.13), P(HEAD + d * 0.84, 0.11)], [0.17, 0.14, 0.1],
           SILVER_D, k=10)
    ellipsoid(b, P(HEAD + d * 0.86 + u * 0.03, 0.12), axes(0.09, 0.1, 0.09), SILVER_D)
    ellipsoid(b, P(HEAD + d * 0.3 + u * 0.13, 0.2), axes(0.14, 0.07, 0.1), SILVER_D)
    tube3d(b, [P(HEAD + d * 0.1 - u * 0.15, 0.1), P(HEAD + d * 0.4 - u * 0.22, 0.1), P(HEAD + d * 0.68 - u * 0.25, 0.09)],
           [0.09, 0.07, 0.035], SILVER_D, k=8)
    for off, h, pts in ((0.17, 0.12, ((-0.2, 0.26), (-0.55, 0.32), (-0.9, 0.2))),
                        (0.12, 0.24, ((-0.25, 0.12), (-0.5, 0.1), (-0.72, -0.02)))):
        start = HEAD + d * 0.02 + u * off
        path = [P(start, h)] + [P(HEAD + d * a + u * c, h) for a, c in pts]
        horn = resample(catmull(path, 6), 0.05)
        tube3d(b, horn, np.linspace(0.065, 0.012, len(horn)), SILVER_D, k=6)
    for a, c, length in ((-0.3, -0.1, 0.3), (-0.22, -0.24, 0.26), (-0.05, -0.3, 0.2)):
        base = HEAD + d * a * 0.4 + u * c * 0.5
        tube3d(b, [P(base, 0.12), P(base + (d * a + u * c) * length / 0.35, 0.1)], [0.06, 0.01], SILVER_D, k=5)
    # legs clutching the orb
    for start, mid, grip in (((3.84, 10.3), (3.72, 10.22), (3.62, 10.16)), ((3.62, 9.0), (3.5, 9.3), (3.38, 9.56))):
        tube3d(b, [P(start, 0.14), P(mid, 0.2), P(grip, 0.24)], [0.11, 0.085, 0.07], SILVER_D, k=8)
        grip = np.array(grip)
        to_orb = unit(ORB_C - grip)
        for a in (-0.6, 0.0, 0.6):
            ca, sa = math.cos(a), math.sin(a)
            dd = np.array([to_orb[0] * ca - to_orb[1] * sa, to_orb[0] * sa + to_orb[1] * ca])
            tube3d(b, [P(grip, 0.25), P(grip + dd * 0.13, 0.3), P(grip + dd * 0.25, 0.27)], [0.045, 0.035, 0.008],
                   SILVER_D, k=5)
    for arr in b.v:  # shallower relief
        arr[:, 1] = DOOR_Y + (arr[:, 1] - DOOR_Y) * 0.85
    return b


def build_dragon_crisp():
    b = Buf()
    dome(b, ORB_C, ORB_R, ORB, D, hs=0.5, segs=28, rings=8)
    ellipsoid(b, P(HEAD + HEAD_D * 0.3 + HEAD_U * 0.07, 0.31), [(0.045, 0, 0), (0, 0.04, 0), (0, 0, 0.045)], GEM, 1)
    tip = HEAD + HEAD_D * 0.86
    for bend in (1, -1):
        path = [P(tip, 0.1), P(tip + HEAD_D * 0.2 + HEAD_U * 0.12 * bend, 0.08),
                P(tip + HEAD_D * 0.3 + HEAD_U * 0.34 * bend, 0.05), P(tip + HEAD_D * 0.18 + HEAD_U * 0.5 * bend, 0.03)]
        path = resample(catmull(path, 6), 0.05)
        tube3d(b, path, np.linspace(0.024, 0.006, len(path)), SILVER_D, k=5)
    return b


# ---------------------------------------------------------------- scroll work
def barbs(buf, path, side, start, stop, count, length, m=SILVER_D):
    """Leaflets along one side of a path (side=1: left of the direction of travel)."""
    t = tangents(path)
    for f in np.linspace(start, stop, count):
        i = int(f * (len(path) - 1))
        d = unit(left_of(t[i]) * side * 0.8 + t[i] * 0.6)
        size = length * (1 - 0.45 * (f - start) / max(stop - start, 1e-6))
        blade(buf, path[i], path[i] + d * size, size * 0.23, m, D, h=0.6, bend=0.25 * side)


def build_upper():
    """Right-hand scrolls between the moon and the dragons."""
    b = Buf()
    a = scroll_path([(0.5, 13.9), (1.25, 13.7), (2.0, 13.2), (2.3, 12.65)], 0.36, 1.15, -1)
    relief_tube(b, a, taper(len(a), 0.15, 0.05) * np.clip(np.linspace(0.2, 6.0, len(a)), 0, 1), SILVER, D)
    barbs(b, a, 1, 0.04, 0.5, 8, 0.48)
    barbs(b, a, -1, 0.08, 0.3, 3, 0.3)
    c = resample(catmull([(2.0, 13.2), (2.75, 13.1), (3.45, 12.75), (3.9, 12.2)], 12), 0.05)
    relief_tube(b, c, taper(len(c), 0.11, 0.015), SILVER, D)
    barbs(b, c, 1, 0.12, 0.88, 6, 0.36)
    barbs(b, c, -1, 0.25, 0.92, 5, 0.3)
    e = scroll_path([(0.42, 13.0), (0.9, 12.7), (1.15, 12.15)], 0.22, 1.0, -1)
    relief_tube(b, e, taper(len(e), 0.1, 0.035) * np.clip(np.linspace(0.15, 5.0, len(e)), 0, 1), SILVER, D)
    barbs(b, e, 1, 0.08, 0.5, 4, 0.3)
    for tip, bend in (((1.25, 14.28), 0.3), ((0.85, 14.45), 0.2), ((1.55, 14.0), 0.3)):
        blade(b, (0.5, 13.9), tip, 0.1, SILVER, D, h=0.6, bend=bend)
    return b


def build_lower():
    """Right-hand reliefs of the lower half: waves, tendrils, flower, compass rose, branch."""
    b = Buf()

    def crest_fingers(path, width, start, stop, count, length):
        t = tangents(path)
        for f in np.linspace(start, stop, count):
            i = int(f * (len(path) - 1))
            out = -left_of(t[i])
            p = path[i] + out * width[i] * 0.7
            blade(b, p, p + unit(out * 0.8 - t[i] * 0.55) * length, length * 0.25, SILVER, D, h=0.7, bend=0.5)
            dome(b, p + unit(out * 0.9 + t[i] * 0.35) * length * 0.6, length * 0.16, SILVER, D, hs=1.0, segs=8, rings=3)

    # big wave in the corner, with a second crest inside it
    wave = scroll_path([(1.7, 0.98), (2.6, 1.25), (3.4, 1.95), (3.85, 2.85), (3.8, 3.5), (3.45, 3.72)], 0.32, 1.0, 1)
    width = 0.09 + 0.15 * np.sin(np.linspace(0.15, 1.0, len(wave)) * math.pi) ** 0.8
    relief_tube(b, wave, width, SILVER, D)
    crest_fingers(wave, width, 0.4, 0.76, 10, 0.38)
    wave2 = scroll_path([(2.15, 1.55), (2.7, 2.3), (2.95, 3.05), (2.8, 3.55)], 0.22, 1.0, 1)
    width2 = 0.06 + 0.09 * np.sin(np.linspace(0.15, 1.0, len(wave2)) * math.pi) ** 0.8
    relief_tube(b, wave2, width2, SILVER, D)
    crest_fingers(wave2, width2, 0.4, 0.72, 6, 0.26)
    for ctrl, w0 in (([(2.25, 0.98), (3.0, 1.45), (3.5, 2.2), (3.62, 2.85)], 0.11),
                     ([(2.95, 0.98), (3.5, 1.3), (3.9, 1.85), (4.02, 2.4)], 0.1)):
        path = resample(catmull(ctrl, 12), 0.05)
        relief_tube(b, path, taper(len(path), w0, 0.02), SILVER_D, D)
    small = scroll_path([(0.95, 0.98), (1.4, 1.3), (1.55, 1.8)], 0.2, 0.9, 1)
    relief_tube(b, small, taper(len(small), 0.12, 0.04), SILVER, D)
    for x in np.arange(0.55, 4.05, 0.21):  # scalloped foam along the bottom rail
        dome(b, (x, 1.0), 0.1, SILVER_D, D, hs=0.6, segs=10, rings=3)
    # stem that climbs to the flower
    stem = resample(catmull([(0.5, 1.0), (1.15, 1.9), (1.7, 3.2), (1.95, 4.5), (1.9, 5.6), (1.85, 6.3), (2.0, 6.8)], 12), 0.05)
    relief_tube(b, stem, taper(len(stem), 0.09, 0.045), SILVER_D, D)
    barbs(b, stem, 1, 0.2, 0.55, 3, 0.38)
    barbs(b, stem, -1, 0.3, 0.9, 4, 0.38)
    flower = np.array([2.05, 7.15])
    star(b, flower, [0.5] * 8, SILVER, D, w=0.14, h=0.5, centre=False)
    star(b, flower, [0.26] * 8, SILVER, lifted(0.03), w=0.08, h=0.9, rot=math.pi / 8, centre=False)
    dome(b, flower, 0.1, SILVER, lifted(0.05), hs=1.0)
    # tendril up the outer edge, ending in a large spiral, with a row of scales
    tendril = scroll_path([(3.92, 3.95), (3.98, 5.0), (3.9, 6.1), (3.74, 6.75)], 0.4, 1.15, 1)
    relief_tube(b, tendril, taper(len(tendril), 0.13, 0.05), SILVER, D)
    for z in np.arange(4.1, 6.5, 0.19):
        i = int(np.argmin(np.abs(tendril[:60, 1] - z)))
        dome(b, (tendril[i, 0] - 0.19, z), 0.1, SILVER_D, D, hs=0.7, segs=8, rings=3, stretch=(0.8, 1.2))
    # cloud scales under the dragon
    for row, z in enumerate((7.58, 7.82, 8.06, 8.3)):
        for x in np.arange(3.3 + 0.13 * (row % 2), 4.1 - 0.14 * row, 0.26):
            dome(b, (x, z), 0.19, SILVER_D, D, hs=0.28, segs=12, rings=3, stretch=(1.0, 0.85))
    # compass rose with its pendant
    rose = np.array([2.85, 4.9])
    a = np.linspace(0, 2 * math.pi, 40)
    relief_tube(b, np.stack([rose[0] + 0.6 * np.cos(a), rose[1] + 0.6 * np.sin(a)], axis=1), 0.05, SILVER, D, hs=1.0, k=4)
    star(b, rose, [0.58, 0.3] * 4, SILVER, D, w=0.09, h=0.7)
    dome(b, rose, 0.05, GEM, lifted(0.07), hs=1.0, segs=8, rings=3)
    rect(b, rose[0] - 0.015, rose[0] + 0.015, rose[1] + 0.62, rose[1] + 1.25, 0.03, SILVER_D, D, bevel=0.008)
    gem(b, (rose[0], rose[1] + 1.36), 0.1, 0.2, GEM, D, depth=0.05)
    # small star hanging below the wing
    rect(b, 1.086, 1.114, 7.5, 8.05, 0.03, SILVER_D, D, bevel=0.008)
    star(b, (1.1, 7.36), [0.16, 0.08] * 4, SILVER, D, w=0.05, h=0.7)
    # thin branch beside the seam
    branch = resample(catmull([(0.47, 1.0), (0.6, 1.9), (0.85, 2.8), (0.8, 3.6), (0.95, 4.2)], 12), 0.05)
    relief_tube(b, branch, taper(len(branch), 0.065, 0.016), SILVER_D, D)
    barbs(b, branch, 1, 0.12, 0.92, 5, 0.36)
    barbs(b, branch, -1, 0.2, 0.85, 4, 0.36)
    star(b, (0.62, 4.62), [0.2] * 6, SILVER, D, w=0.06, h=0.6)
    return b


# ---------------------------------------------------------------- frozen vegetation
def build_vegetation(side, rng):
    b = Buf()

    def surface_normal(p):
        if abs(p[0]) > 6.8 and abs(p[1]) < 1.32:
            return np.array([math.copysign(1.0, p[0]), 0.0, 0.0])
        return np.array([0.0, math.copysign(1.0, p[1]), 0.0])

    def leaflet(p, d, length):
        tube3d(b, [p, p + d * length * 0.5, p + d * length], [0.012, 0.024, 0.004], FROST, k=3)

    def shoot(p0, d, normal, length):
        lateral = np.cross(d, normal)
        count = max(int(length / 0.1), 4)
        pts = np.array([p0 + d * length * f + np.array([0, 0, 0.12 * length * f * f]) - normal * 0.0 for f in
                        np.linspace(0, 1, count)])
        tube3d(b, pts, np.linspace(0.03, 0.008, count), FROST, k=4)
        for i in range(1, count):
            size = 0.18 * (1 - 0.6 * i / count)
            for sgn in (-1, 1):
                if rng.random() < 0.2:
                    continue
                leaflet(pts[i], unit(d * rng.uniform(0.45, 0.75) + lateral * sgn * 0.8 + normal * 0.08),
                        size * rng.uniform(0.75, 1.2))
        leaflet(pts[-1], d, 0.16)
        if rng.random() < 0.3:
            c = pts[0] + normal * 0.06
            ellipsoid(b, c, [(0.045, 0, 0), (0, 0.045, 0), (0, 0, 0.085)], ICE, 1)

    vines = [
        ([(7.35, -2.35, -0.25), (6.95, -2.0, 0.45), (6.45, -1.8, 1.25), (6.2, -1.5, 2.5), (6.5, -1.45, 3.9),
          (6.05, -1.45, 5.3), (5.5, -1.45, 6.7), (5.85, -1.45, 8.1), (6.3, -1.45, 9.3), (5.9, -1.45, 10.5), (6.2, -1.45, 11.6)], 0.1),
        ([(7.7, -1.1, -0.25), (7.3, -1.0, 0.9), (7.0, -1.0, 2.3), (6.92, -1.15, 3.7), (6.85, -1.4, 4.9),
          (6.35, -1.47, 5.9), (6.1, -1.47, 6.6)], 0.085),
        ([(4.1, -2.0, -0.25), (4.55, -1.75, 0.8), (4.95, -1.5, 2.1), (5.25, -1.45, 3.3), (5.0, -1.45, 4.3),
          (5.2, -1.45, 5.0)], 0.07),
        ([(6.9, 2.2, -0.25), (6.5, 1.75, 1.0), (6.1, 1.47, 2.4), (5.6, 1.45, 3.8), (6.0, 1.45, 5.2),
          (6.3, 1.45, 6.2)], 0.08),
    ]
    for ctrl, r0 in vines:
        ctrl = np.array(ctrl)
        ctrl[2:, 0] += [rng.uniform(-0.12, 0.12) for _ in range(len(ctrl) - 2)]
        ctrl[2:, 2] += [rng.uniform(-0.2, 0.2) for _ in range(len(ctrl) - 2)]
        ctrl[:, 0] *= side
        path = resample(catmull(ctrl, 10), 0.09)
        tube3d(b, path, taper(len(path), r0, 0.018, 0.8), FROST, k=6)
        s = gt.arc_length(path)
        t = tangents(path)
        flip = 1
        for target in np.arange(1.3, s[-1] - 0.05, rng.uniform(0.42, 0.55)):
            i = int(np.searchsorted(s, target))
            normal = surface_normal(path[i])
            lateral = np.cross(t[i], normal)
            d = unit(t[i] * rng.uniform(0.4, 0.8) + lateral * flip + normal * 0.03)
            shoot(path[i], d, normal, rng.uniform(0.5, 1.15) * (1 - 0.4 * target / s[-1]))
            flip = -flip
        normal = surface_normal(path[-1])
        shoot(path[-1], unit(t[-1]), normal, 0.5)
    # arching roots at the foot of the column
    for ctrl, r0 in (([(7.9, -1.9, -0.3), (7.55, -2.3, 0.35), (6.9, -2.55, 0.45), (6.2, -2.45, 0.1), (5.8, -2.2, -0.3)], 0.13),
                     ([(7.6, 0.6, -0.3), (7.9, -0.2, 0.5), (7.8, -1.0, 0.6), (7.5, -1.6, 0.2), (7.3, -2.0, -0.3)], 0.11)):
        ctrl = np.array(ctrl)
        ctrl[:, 0] *= side
        ctrl[1:-1, 2] += rng.uniform(-0.1, 0.15)
        path = resample(catmull(ctrl, 10), 0.12)
        tube3d(b, path, taper(len(path), r0, r0 * 0.55), FROST, k=7)
    # grass tufts
    spots = [(rng.uniform(4.0, 7.7), rng.uniform(-2.7, -2.0)) for _ in range(9)] + \
            [(rng.uniform(7.2, 7.8), rng.uniform(-1.6, 1.6)) for _ in range(3)] + \
            [(rng.uniform(4.6, 7.6), rng.uniform(2.0, 2.5)) for _ in range(4)]
    for x, y in spots:
        for _ in range(rng.randint(5, 8)):
            a, lean, length = rng.uniform(0, 2 * math.pi), rng.uniform(0.15, 0.6), rng.uniform(0.35, 0.95)
            d = np.array([math.cos(a) * lean, math.sin(a) * lean, 1.0])
            base = np.array([side * x + rng.uniform(-0.1, 0.1), y + rng.uniform(-0.1, 0.1), -0.15])
            pts = [base + d * length * f + np.array([d[0], d[1], -0.5]) * length * 0.35 * f * f for f in (0, 0.35, 0.7, 1.0)]
            tube3d(b, pts, [0.03, 0.026, 0.018, 0.004], FROST, k=3)
    return b


# ---------------------------------------------------------------- snow and ice
def build_snow(rng):
    b = Buf()

    def patch(x0, x1, y0, y1, zfn, thickness, nu, nv, power=4.0, seed=0.0):
        u, v = np.linspace(x0, x1, nu), np.linspace(y0, y1, nv)
        base = np.empty((nu, nv, 3))
        thick = np.empty((nu, nv))
        for i in range(nu):
            z = zfn(u[i]) if callable(zfn) else zfn
            for j in range(nv):
                base[i, j] = (u[i], v[j], float(z) - 0.01)
                t = thickness(u[i], v[j]) if callable(thickness) else thickness
                thick[i, j] = t * (0.75 + 0.5 * fbm(u[i] * 0.9 + seed, v[j] * 0.9, seed * 3.1 + 1.0))
        pillow(b, base, thick, SNOW, power=power)

    patch(-4.5, 4.5, -1.3, 1.3, arch_out, 0.3, 64, 10, seed=1.0)
    for s in (-1, 1):
        lo, hi = sorted((s * 4.52, s * 7.0))
        patch(lo, hi, -1.58, 1.58, 17.15, 0.34, 16, 16, seed=2.0 + s)
        lo, hi = sorted((s * 4.55, s * 6.95))
        for y0, y1 in ((-1.55, -1.2), (1.2, 1.55)):
            patch(lo, hi, y0, y1, 14.8, 0.13, 16, 5, power=3.0, seed=4.0 + s + y0)
            patch(lo, hi, y0 - 0.05 * np.sign(y0), y1 - 0.05 * np.sign(y0), 1.3, 0.3, 16, 6, power=3.0, seed=6.0 + s + y0)
        lo, hi = sorted((s * 6.7, s * 6.99))
        patch(lo, hi, -1.2, 1.2, 14.8, 0.12, 5, 14, power=3.0, seed=8.0 + s)
        patch(lo, hi, -1.45, 1.45, 1.3, 0.26, 5, 16, power=3.0, seed=9.0 + s)
        lo, hi = sorted((s * 6.8, s * 7.95))
        patch(lo, hi, -1.9, 1.9, -0.15, 0.5, 8, 18, seed=10.0 + s)
    for y0, y1, seed in ((-2.95, -1.5, 12.0), (1.5, 2.95, 13.0)):
        patch(-7.9, 7.9, y0, y1, -0.15, lambda x, y: 0.28 + 0.3 * min(max((abs(x) - 2.5) / 3.0, 0.0), 1.0), 72, 9,
              seed=seed)

    def icicle(x, y, z, length):
        drift = np.array([rng.uniform(-0.04, 0.04), rng.uniform(-0.03, 0.03), 0.0])
        pts = [np.array([x, y, z + 0.03]) + drift * f * f + np.array([0, 0, -length * f]) for f in np.linspace(0, 1, 5)]
        tube3d(b, pts, taper(5, 0.03 + length * 0.07, 0.004, 0.8), ICE, k=5)

    for s in (-1, 1):
        for y, n_up, n_low in ((-1.5, 9, 5), (1.5, 5, 3)):
            for x in np.linspace(4.62, 6.92, n_up):
                if rng.random() < 0.85:
                    edge = 1.6 if x > 6.6 or x < 4.9 else 1.0
                    icicle(s * (x + rng.uniform(-0.06, 0.06)), y, 16.8, rng.uniform(0.2, 0.55) * edge)
            for x in np.linspace(4.7, 6.9, n_low):
                if rng.random() < 0.8:
                    icicle(s * (x + rng.uniform(-0.08, 0.08)), y, 14.5, rng.uniform(0.15, 0.4))
        for x in (2.7, 3.2, 3.65, 4.05, 4.35):
            if rng.random() < 0.8:
                icicle(s * x, -1.08, float(CZ_OUT + math.sqrt((R_OUT - 0.52) ** 2 - x * x)), rng.uniform(0.15, 0.45))
        for y in (-0.9, 0.0, 0.9):
            icicle(s * 6.97, y + rng.uniform(-0.2, 0.2), 16.8, rng.uniform(0.2, 0.6))
    return b


# ---------------------------------------------------------------- assembly
def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    collection = bpy.data.collections.new("BossGate")
    scene.collection.children.link(collection)
    material = gt.procedural_material()
    made = {}

    def emit(name, buf, sharp=35.0):
        obj = buf.to_object(name, collection, sharp)
        made[name] = obj
        return obj

    emit("Architecture", build_architecture())
    door = build_door()
    emit("RightDoor", door)
    left = Buf()
    left.extend(door, mirror_x=True)
    emit("LeftDoor", left)
    emit("Moon", build_moon(), 40.0)
    emit("Constellations", build_constellations())
    emit("CentralOrnament", build_central())
    emit("Lock", build_lock())

    organic = build_dragon_organic().to_object("DragonOrganic", collection)
    gt.voxel_union(organic, 0.018, smooth=2)
    gt.cut_behind(organic, DOOR_Y)
    gt.decimate_to(organic, 8600)
    gt.remove_small_pieces(organic, 40)
    gt.fill_attributes(organic.data, SILVER_D)
    gt.finish_shading(organic, 50.0)
    extras = build_dragon_crisp().to_object("DragonExtras", collection)
    right = gt.join([organic, extras], "DragonRight")
    made["Dragons"] = gt.join([right, gt.mirrored_copy(right, collection)], "Dragons")

    half = build_upper()
    both = Buf()
    both.extend(half)
    both.extend(half, mirror_x=True)
    emit("UpperReliefs", both, 40.0)
    half = build_lower()  # one object per door: together they would pass 20,000 triangles
    emit("LowerReliefs_Right", half, 40.0)
    mirrored = Buf()
    mirrored.extend(half, mirror_x=True)
    emit("LowerReliefs_Left", mirrored, 40.0)

    rng = random.Random(17)
    emit("FrozenVegetation_Right", build_vegetation(1, rng), 50.0)
    emit("FrozenVegetation_Left", build_vegetation(-1, rng), 50.0)
    emit("SnowAndIce", build_snow(random.Random(23)), 60.0)

    low, high = np.full(3, np.inf), np.full(3, -np.inf)
    for name, obj in made.items():
        obj.data.materials.clear()
        obj.data.materials.append(material)
        co = np.array([v.co[:] for v in obj.data.vertices])
        low, high = np.minimum(low, co.min(axis=0)), np.maximum(high, co.max(axis=0))
        print(f"GATE {name}: {gt.tri_count(obj)} tris, {len(obj.data.vertices)} verts")
    print(f"GATE total {sum(gt.tri_count(o) for o in made.values())} tris, bbox {np.round(low, 2)} .. {np.round(high, 2)}")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "BossGate_geometry.blend"))
    print("GATE GEOMETRY DONE")


main()
