"""Exports the Darkness texture library V1 for publication, and two preview boards for the owner.

Run:  D:\\Apps\\blender.exe --background --python assets/VfxLibrary/prototypes/darkness/export_darkness_v1.py
Writes assets/Darkness/v1/publish/<Key>.png (one per Config/VfxAssets.Textures key), manifest.json,
assets/Darkness/v1/preview_textures.png and assets/Darkness/v1/preview_scenes.png (A, B, C mock-up on the light
arena floor and on a dark floor, composited with the kit's own rule, drawn flat: NOT the Roblox).

The kit draws a shadow mass as several torn lobes laid over each other on a GUI canvas (camera-facing in the
air, flat on the ground), in three layers: every lobe's DILATED shape tinted with the rim colour, then every
lobe's BODY shape in deep violet, then every lobe's ERODED shape in near black. The union of the lobes reads
as one silhouette with a thin rim only on its outside and a deep-violet band inside the edge. So the mass
atlas holds each shape three times (white masks, tinted by the kit). Tendrils are Beam polylines: their strip
is a profile across the width only (no change along the length, so the Beam joints show no seam). Flecks are
particles, colours baked. Original drawings; nothing copied from the references. Nothing is published here.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
import mye_draw as d  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "Darkness", "v1"))
PUBLISH = os.path.join(ROOT, "publish")

# Same tones as src/client/Vfx/Darkness/DarknessPresets.luau (Common.colors).
CORE = (9, 7, 14)
BAND = (30, 17, 50)
RIM = (128, 88, 186)
RIM_HOT = (168, 128, 222)
FLOOR = (196, 190, 178)
DARK = (22, 24, 32)

CELL = 256
SHAPES = 5
DILATE = 0.055  # rim width, in cell units (the cell spans -1..1)
ERODE = 0.04  # deep-violet band width inside the edge


# ---------------------------------------------------------------- shapes


def blot(seed, X, Y):
    """One torn lobe: fat uneven bulges melted together, bites of negative space cut into the edge, tapered
    filaments curving out of it, some ending in a loose drop. Never round, never symmetric."""
    rng = d.rng_for("DarknessMass", seed)
    lobes = []
    count = 3 + seed % 3
    base = rng.uniform(0, 2 * math.pi)
    for index in range(count):
        a = base + index * 2.2 + rng.uniform(-0.4, 0.4)
        r = 0.0 if index == 0 else rng.uniform(0.14, 0.28)
        lobes.append(d.ellipse(X, Y, math.cos(a) * r, math.sin(a) * r, rng.uniform(0.27, 0.4), rng.uniform(0.2, 0.32), rng.uniform(0, math.pi)))
    body = d.melt(lobes, 0.12)
    for _ in range(2 + seed % 2):
        a = rng.uniform(0, 2 * math.pi)
        body = d.subtract(body, d.circle(X, Y, math.cos(a) * 0.47, math.sin(a) * 0.47, rng.uniform(0.08, 0.13)))
    for _ in range(2 + (seed * 7) % 3):
        a = rng.uniform(0, 2 * math.pi)
        length = rng.uniform(0.5, 0.66)
        bend = rng.uniform(-0.6, 0.6)
        start = (math.cos(a) * 0.18, math.sin(a) * 0.18)
        mid = (math.cos(a + bend * 0.5) * length * 0.62, math.sin(a + bend * 0.5) * length * 0.62)
        end = (math.cos(a + bend) * length, math.sin(a + bend) * length)
        body = d.smooth_union(body, d.stroke(X, Y, [start, mid, end], rng.uniform(0.07, 0.1), 0.0, taper=1.3), 0.05)
        if rng.random() < 0.6:
            gap = length + rng.uniform(0.06, 0.08)
            body = d.union(body, d.circle(X, Y, math.cos(a + bend * 1.08) * gap, math.sin(a + bend * 1.08) * gap, rng.uniform(0.028, 0.04)))
    # the edge is roughened, the inside is not: the raw shape pulled in a little fills any pinhole
    return np.minimum(d.wobble(X, Y, body, 0.014, cells=7, seed=seed), body + 0.035)


def fleck_shape(kind, X, Y):
    rng = d.rng_for("DarknessFleck", kind)
    if kind == 0:  # small blot with one filament
        body = d.melt([d.ellipse(X, Y, -0.08, 0.02, 0.36, 0.28, 0.4), d.ellipse(X, Y, 0.14, -0.1, 0.24, 0.2, 1.2)], 0.1)
        return d.smooth_union(body, d.stroke(X, Y, [(0.1, 0.1), (0.35, 0.3), (0.42, 0.58)], 0.09, 0.0, taper=1.2), 0.05)
    if kind == 1:  # angular sliver of shadow
        pts = [(-0.5, -0.12), (0.1, -0.3), (0.52, 0.06), (-0.06, 0.24)]
        sides = [d.side(X, Y, pts[i], pts[(i + 1) % 4]) for i in range(4)]
        return d.wobble(X, Y, np.maximum.reduce(sides), 0.02, cells=5, seed=3)
    if kind == 2:  # two drops pulling apart
        return d.smooth_union(d.circle(X, Y, -0.2, -0.08, 0.26), d.circle(X, Y, 0.26, 0.14, 0.17), 0.14)
    return d.subtract(d.ellipse(X, Y, 0.0, 0.0, 0.5, 0.3, 0.3), d.ellipse(X, Y, 0.1, 0.16, 0.42, 0.24, 0.3))  # crescent shred


# ---------------------------------------------------------------- textures


def darkness_mass():
    X, Y = d.grid(CELL)
    rims, bands, cores = [], [], []
    for shape in range(SHAPES):
        body = blot(shape, X, Y)
        rim = d.mask(X, d.inset(body, -DILATE))
        assert rim[..., 3][np.maximum(np.abs(X), np.abs(Y)) > 0.93].max() < 0.02, ("touches the cell border", shape)
        rims.append(d.border_fade(X, Y, rim))
        bands.append(d.border_fade(X, Y, d.mask(X, body)))
        cores.append(d.border_fade(X, Y, d.mask(X, d.inset(body, ERODE))))
    blank = np.zeros((CELL, CELL, 4))
    blank[..., :3] = 1
    return d.sheet(rims + bands + cores + [blank], 4)


def darkness_tendril():
    """Profile across the width (64 x 128, the same in every column): near-black core, deep-violet band, a thin
    violet rim on both edges; straight alpha, colours baked."""
    width, height = 64, 128
    v = (np.arange(height) + 0.5) / height
    dist = np.abs(v - 0.5) * 2  # 0 at the centre line, 1 at the edge
    alpha = d.smoothstep(0.97, 0.91, dist)
    band = d.smoothstep(0.54, 0.6, dist)
    rim = d.smoothstep(0.76, 0.82, dist)
    hot = d.smoothstep(0.8, 0.88, dist) * (1 - d.smoothstep(0.9, 0.96, dist))
    rgb = np.array(CORE) / 255
    rgb = rgb * (1 - band[:, None]) + np.array(BAND) / 255 * band[:, None]
    rgb = rgb * (1 - rim[:, None]) + np.array(RIM) / 255 * rim[:, None]
    rgb = rgb * (1 - 0.35 * hot[:, None]) + np.array(RIM_HOT) / 255 * 0.35 * hot[:, None]
    column = np.concatenate([rgb, alpha[:, None]], axis=1)
    return np.repeat(column[:, None, :], width, axis=1)


def darkness_fleck():
    X, Y = d.grid(128, zoom=0.92)
    cells = []
    for kind in range(4):
        body = fleck_shape(kind, X, Y)
        cells.append(d.border_fade(X, Y, d.paint(X, [(d.inset(body, -0.08), RIM), (body, BAND), (d.inset(body, 0.06), CORE)])))
    return d.sheet(cells, 2)


TEXTURES = {
    "DarknessMass": (darkness_mass, "every shadow mass of the kit: lobes composited in three layers (rim, band, core)",
                     "ImageLabel ImageRectOffset/ImageRectSize 256 cells (row by row): 0-4 dilated (rim), 5-9 body (band), 10-14 eroded (core), 15 empty; white masks tinted by ImageColor3", [1024, 1024]),
    "DarknessTendril": (darkness_tendril, "tendrils, shadow currents, vortex streams and branches",
                        "Beam (Wrap; the strip does not change along its length, so the joints of a polyline show no seam); colours baked, Beam Color white", [64, 128]),
    "DarknessFleck": (darkness_fleck, "dark fragments that converge, burst and fall back inward",
                      "ParticleEmitter flipbook Grid2x2, mode Loop, random start, 0 fps (each particle keeps one shape); colours baked, Color white", [256, 256]),
}


# ---------------------------------------------------------------- preview compositor (the kit's rule, flat)


def cells_of(atlas):
    out = []
    for index in range(16):
        row, column = divmod(index, 4)
        out.append(atlas[row * CELL:(row + 1) * CELL, column * CELL:(column + 1) * CELL, 3])
    return out


def lobe_alpha(X, Y, cell, cx, cy, size, angle, sx=1.0, sy=1.0):
    c, s = math.cos(-angle), math.sin(-angle)
    x, y = (X - cx), (Y - cy)
    u = (x * c - y * s) / (size * sx / 2)
    v = (x * s + y * c) / (size * sy / 2)
    inside = (np.abs(u) < 1) & (np.abs(v) < 1)
    size_px = cell.shape[0]
    col = np.clip(((u + 1) / 2 * size_px).astype(int), 0, size_px - 1)
    row = np.clip(((1 - v) / 2 * size_px).astype(int), 0, size_px - 1)
    return np.where(inside, cell[row, col], 0.0)


def layer_over(img, alpha, tone, opacity=1.0):
    a = (alpha * opacity)[..., None]
    return img * (1 - a) + np.array(tone) / 255 * a


def mass(img, X, Y, cells, lobes, rim_tone=RIM, alpha=1.0):
    """lobes: (shape, cx, cy, size, angle, sx, sy). Layers in the kit's order."""
    for version, tone, opacity in ((0, rim_tone, 0.75), (1, BAND, 0.95), (2, CORE, 1.0)):
        union = np.zeros(X.shape)
        for shape, cx, cy, size, angle, sx, sy in lobes:
            union = np.maximum(union, lobe_alpha(X, Y, cells[version * SHAPES + shape], cx, cy, size, angle, sx, sy))
        img = layer_over(img, union, tone, opacity * alpha)
    return img


def orb(rng, cx, cy, radius, count, spread=1.0, squash=1.0, trail=None):
    lobes = []
    base = rng.uniform(0, 2 * math.pi)
    for index in range(count):
        a = base + index * 2.39996 + rng.uniform(-0.3, 0.3)
        r = 0.08 if index == 0 else rng.uniform(0.3, 0.62)
        size = (1.05 if index == 0 else rng.uniform(0.6, 0.9)) * radius * 2
        x, y = cx + math.cos(a) * r * radius * spread, cy + math.sin(a) * r * radius * spread * squash
        sx, sy, angle = 1.0, squash, rng.uniform(0, 2 * math.pi)
        if trail is not None and index >= count - 3:
            j = index - (count - 4)
            x, y = cx + trail[0] * radius * (0.6 + 0.5 * j), cy + trail[1] * radius * (0.6 + 0.5 * j)
            sx, sy, angle = 1.0 + 0.5 * j, 0.75, math.atan2(trail[1], trail[0])
            size *= 1 - 0.12 * j
        lobes.append((int(rng.integers(0, SHAPES)), x, y, size, angle, sx, sy))
    return lobes


def varstroke(X, Y, path, radii):
    best = np.full(X.shape, 1e9)
    for (ax, ay), (bx, by), ra, rb in zip(path[:-1], path[1:], radii[:-1], radii[1:]):
        dx, dy = bx - ax, by - ay
        length = dx * dx + dy * dy
        h = np.clip(((X - ax) * dx + (Y - ay) * dy) / max(length, 1e-9), 0, 1)
        best = np.minimum(best, np.hypot(X - (ax + h * dx), Y - (ay + h * dy)) - (ra + (rb - ra) * h))
    return best


def tendril(img, X, Y, path, width, peak=0.15, anchored=True):
    n = len(path) - 1
    radii = []
    for k in range(n + 1):
        u = k / n
        if u < peak:
            e = (0.85 + 0.15 * u / peak) if anchored else (u / peak) ** 0.6
        else:
            e = ((1 - u) / (1 - peak)) ** 0.8
        radii.append(width / 2 * e)
    for share, tone, opacity in ((1.0, RIM, 0.9), (0.76, BAND, 0.95), (0.5, CORE, 1.0)):
        field = varstroke(X, Y, path, [r * share for r in radii])
        img = layer_over(img, d.smoothstep(0.004, -0.004, field), tone, opacity)
    return img


def wave_path(a, b, amp, waves, phase, n=24, bow=0.0):
    a, b = np.array(a), np.array(b)
    t = b - a
    normal = np.array([-t[1], t[0]]) / (np.linalg.norm(t) + 1e-9)
    pts = []
    for k in range(n + 1):
        s = k / n
        pts.append(a + t * s + normal * (bow * math.sin(math.pi * s) + amp * s * math.sin(2 * math.pi * waves * s + phase)))
    return pts


def flecks(img, X, Y, cells_fleck, points, size):
    for (cx, cy), kind in points:
        cell = cells_fleck[kind]
        img_alpha = lobe_alpha(X, Y, cell[..., 3], cx, cy, size, kind * 1.3)
        rgb = np.zeros(X.shape + (3,))
        for ch in range(3):
            rgb[..., ch] = lobe_alpha(X, Y, cell[..., ch], cx, cy, size, kind * 1.3)
        img = img * (1 - img_alpha[..., None]) + rgb * img_alpha[..., None]
    return img


def panel_a(bg, cells, cf):
    X, Y = d.grid(320)
    img = np.zeros((320, 320, 3)) + np.array(bg) / 255
    rng = np.random.default_rng(3)
    img = mass(img, X, Y, cells, orb(rng, -0.68, 0.0, 0.13, 5, spread=1.8), alpha=0.7)  # gathering at the hand
    pts = [((-0.68 + math.cos(a) * 0.32, math.sin(a) * 0.32), k % 4) for k, a in enumerate(np.linspace(0, 6.2, 7))]
    img = flecks(img, X, Y, cf, pts, 0.07)
    for j, (amp, ph, end) in enumerate(((0.06, 0.0, (-0.38, -0.05)), (0.1, 2.1, (-0.2, 0.16)), (0.07, 4.0, (-0.08, -0.17)))):
        path = wave_path((0.3, 0.02 * (j - 1)), end, amp, 1.6, ph, 14)
        img = tendril(img, X, Y, path, 0.07)
    img = mass(img, X, Y, cells, orb(rng, 0.34, 0.0, 0.2, 8, trail=(-1, 0)))
    return img


def panel_impact(bg, cells, cf):
    X, Y = d.grid(320)
    img = np.zeros((320, 320, 3)) + np.array(bg) / 255
    rng = np.random.default_rng(5)
    img = mass(img, X, Y, cells, orb(rng, 0.0, -0.45, 0.42, 8, spread=1.2, squash=0.38))  # the stain on the floor
    for k in range(5):
        a = -0.2 + k * 0.85 + rng.uniform(-0.2, 0.2)
        end = (math.cos(a) * 0.72, -0.25 + math.sin(a) * 0.5)
        img = tendril(img, X, Y, wave_path((0.0, -0.18), end, 0.08, 1.0, k, 12, bow=0.06), 0.09)
    img = mass(img, X, Y, cells, orb(rng, 0.0, -0.15, 0.3, 8, spread=2.0))
    pts = [((math.cos(a) * 0.55, -0.1 + math.sin(a) * 0.4), k % 4) for k, a in enumerate(np.linspace(0.3, 6.0, 8))]
    return flecks(img, X, Y, cf, pts, 0.06)


def panel_b(bg, cells, cf):
    X, Y = d.grid(320)
    img = np.zeros((320, 320, 3)) + np.array(bg) / 255
    rng = np.random.default_rng(8)
    img = mass(img, X, Y, cells, orb(rng, -0.62, -0.62, 0.2, 7, squash=0.45))
    img = mass(img, X, Y, cells, orb(rng, 0.55, 0.45, 0.26, 8, squash=0.45))
    for j, bow in enumerate((-0.35, -0.12, 0.15, 0.36)):
        path = wave_path((-0.6, -0.6), (0.52 + 0.08 * math.cos(j * 1.6), 0.45 + 0.04 * math.sin(j * 1.6)), 0.03, 2.2, j * 1.7, 22, bow=bow)
        img = tendril(img, X, Y, path, 0.075)
        k = 9 + j
        root = path[k]
        side = 1 if j % 2 else -1
        branch = [root + np.array([0.02 * i, side * 0.035 * i + 0.004 * i * i]) for i in range(7)]
        img = tendril(img, X, Y, branch, 0.035)
    for j in range(3):  # coils rising around the target
        coil = [(0.55 + math.cos(j * 2.1 + u * 7) * 0.09, 0.45 + u * 0.38 + math.sin(j * 2.1 + u * 7) * 0.03) for u in np.linspace(0, 1, 12)]
        img = tendril(img, X, Y, coil, 0.06, peak=0.4, anchored=False)
    return mass(img, X, Y, cells, orb(rng, 0.55, 0.72, 0.13, 5))


def panel_c(bg, cells, cf, hot=True):
    X, Y = d.grid(320)
    img = np.zeros((320, 320, 3)) + np.array(bg) / 255
    rng = np.random.default_rng(11)
    pool = orb(rng, 0.0, -0.55, 0.45, 10, spread=1.3, squash=0.36)
    img = mass(img, X, Y, cells, pool)
    for j in range(6):
        a0 = j * 1.047
        pts = []
        for u in np.linspace(0, 1, 16):
            r = 0.85 * (1 - u) ** 1.3 + 0.06
            a = a0 + 2.6 * u
            h = (0.15 + 0.12 * (j % 3)) * (1 - u) + 0.12 * u
            pts.append((math.cos(a) * r, -0.5 + math.sin(a) * r * 0.36 + h + 0.5 * u))
        seg = [np.array(p) + np.array([0.025 * math.sin(i * 1.9 + j), 0.02 * math.cos(i * 1.4 + j)]) for i, p in enumerate(pts[3 + j % 2:13 + j % 3])]
        img = tendril(img, X, Y, seg, 0.045 + 0.01 * (j % 3), peak=0.7, anchored=False)
    for k in range(3):
        a = 0.6 + k * 2.1
        img = mass(img, X, Y, cells, orb(rng, math.cos(a) * 0.55, 0.05 + math.sin(a) * 0.2, 0.07, 4))
    core = orb(rng, 0.0, 0.0, 0.2, 8, spread=0.6)
    img = mass(img, X, Y, cells, core, rim_tone=RIM_HOT if hot else RIM)
    pts = [((math.cos(a) * 0.62, math.sin(a) * 0.3 - 0.2), k % 4) for k, a in enumerate(np.linspace(0, 6.0, 9))]
    return flecks(img, X, Y, cf, pts, 0.05)


def board_scenes(images):
    cells = cells_of(images["DarknessMass"])
    fleck = images["DarknessFleck"]
    cf = [fleck[r * 128:(r + 1) * 128, c * 128:(c + 1) * 128] for r in range(2) for c in range(2)]
    rows = []
    for bg in (FLOOR, DARK):
        rows.append(np.concatenate([panel_a(bg, cells, cf), panel_impact(bg, cells, cf), panel_b(bg, cells, cf), panel_c(bg, cells, cf)], axis=1))
    rgb = np.concatenate(rows, axis=0)
    return np.dstack([rgb, np.ones(rgb.shape[:2])])


def board_textures(images):
    rows = []
    for bg in (FLOOR, DARK):
        atlas = images["DarknessMass"]
        small = d.resize(atlas, 512, 512)
        canvas = np.zeros((512, 512 + 32 + 256, 3)) + np.array(bg) / 255
        a = small[..., 3:4]
        canvas[:, :512] = canvas[:, :512] * (1 - a) + small[..., :3] * np.array(RIM) / 255 * a
        fl = images["DarknessFleck"]
        canvas[:256, 544:800] = canvas[:256, 544:800] * (1 - fl[..., 3:4]) + fl[..., :3] * fl[..., 3:4]
        td = d.resize(images["DarknessTendril"], 256, 128)
        canvas[320:448, 544:800] = canvas[320:448, 544:800] * (1 - td[..., 3:4]) + td[..., :3] * td[..., 3:4]
        rows.append(canvas)
    rgb = np.concatenate(rows, axis=0)
    return np.dstack([rgb, np.ones(rgb.shape[:2])])


def main():
    images, manifest = {}, {
        "library": "Darkness",
        "version": "v1",
        "source": "docs/art-production/darkness/STUDY_V1.md (references LD-08, DK-01, DK-02, DK-03, Yoshida p.261; original drawings)",
        "colours": "DarknessMass: white masks tinted by the kit (Common.colors rim / band / core); DarknessTendril, DarknessFleck: baked (straight alpha), played with Color white",
        "composite": "a mass = lobes in three layers on one GUI canvas: dilated cells (rim) under body cells (band) under eroded cells (core)",
        "reused": {"LightningStudySpark": "suction lines (tinted dark violet)"},
        "textures": {},
    }
    for key, (make, use, mode, size) in TEXTURES.items():
        rgba = make()
        assert list(rgba.shape[1::-1]) == size, (key, rgba.shape)
        images[key] = rgba
        d.write_png(os.path.join(PUBLISH, key + ".png"), rgba)
        manifest["textures"][key] = {"file": key + ".png", "size": size, "use": use, "mode": mode}
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf8") as handle:
        json.dump(manifest, handle, indent=1)
    d.write_png(os.path.join(ROOT, "preview_textures.png"), board_textures(images))
    d.write_png(os.path.join(ROOT, "preview_scenes.png"), board_scenes(images))
    print("Darkness V1:", len(images), "textures")


main()
