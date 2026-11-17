"""Exports the Ice texture library V1 for publication, and two preview boards for the owner.

Run:  D:\\Apps\\blender.exe --background --python assets/VfxLibrary/prototypes/ice/export_ice_v1.py
Writes assets/Ice/v1/publish/<Key>.png (one per Config/VfxAssets.Textures key), manifest.json,
assets/Ice/v1/preview_textures.png (every texture on the light arena floor and on dark) and
assets/Ice/v1/preview_scenes.png (A, B, C mock-up: the kit's crystal construction drawn flat, NOT the Roblox).

Only the small layers are textures: the crystals themselves are geometry built by the Luau kit
(src/client/Vfx/Ice/IceCrystal.luau: triangle plates, one flat tone per face), so they need no image.
Original drawings (mye_draw); nothing copied from the references. Nothing here is published by this script.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
import mye_draw as d  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "Ice", "v1"))
PUBLISH = os.path.join(ROOT, "publish")

# Same tones as src/client/Vfx/Ice/IcePresets.luau (Common.palette).
FACET = (238, 251, 255)
LIGHT = (165, 221, 247)
MID = (92, 166, 222)
SHADOW = (44, 102, 170)
DEEP = (22, 54, 108)
MIST_OUT = (196, 226, 244)
MIST_IN = (244, 251, 255)
FLOOR = (196, 190, 178)
DARK = (34, 38, 48)


def convex(X, Y, points):
    """Convex polygon (counter-clockwise points) as a distance field, negative inside."""
    sides = [d.side(X, Y, points[i], points[(i + 1) % len(points)]) for i in range(len(points))]
    return np.maximum.reduce(sides)


# ---------------------------------------------------------------- textures


def shard_cell(seed):
    """One angular fragment: long irregular plate, a hard ridge splitting light / shadow, a narrow facet."""
    rng = d.rng_for("IceShard", seed)
    X, Y = d.grid(128)
    n = 4 + seed % 2
    angles = np.sort(rng.uniform(0, 2 * math.pi, n))
    stretch = rng.uniform(1.5, 2.1)
    tilt = rng.uniform(0, math.pi)
    pts = []
    for a in angles:
        r = rng.uniform(0.45, 0.8)
        x, y = math.cos(a) * r / stretch, math.sin(a) * r
        pts.append((x * math.cos(tilt) - y * math.sin(tilt), x * math.sin(tilt) + y * math.cos(tilt)))
    body = convex(X, Y, pts)
    i = int(rng.integers(0, n))
    a, b = pts[i], pts[(i + n // 2) % n]
    ridge = d.side(X, Y, a, b)
    inner = d.inset(body, 0.06)
    c = pts[(i + 1) % n]
    facet = d.clip(inner, np.abs(d.side(X, Y, a, c) + 0.07) - 0.035)
    return d.border_fade(X, Y, d.paint(X, [
        (body, DEEP),
        (d.clip(inner, ridge), LIGHT),
        (d.clip(inner, -ridge), SHADOW),
        (facet, FACET),
    ]))


def ice_shard():
    return d.sheet([shard_cell(k) for k in range(4)], 2)


def ice_mist():
    X, Y = d.grid(256, zoom=0.9)
    rng = d.rng_for("IceMist")
    lobes = [d.circle(X, Y, 0, -0.12, 0.42)]
    for k in range(7):
        a = k / 7 * 2 * math.pi + rng.uniform(-0.3, 0.3)
        r = rng.uniform(0.38, 0.5)
        lobes.append(d.circle(X, Y, math.cos(a) * r, math.sin(a) * r * 0.75 - 0.08, rng.uniform(0.2, 0.3)))
    cloud = d.union(*lobes)
    core = d.union(*[d.circle(X, Y, -0.1 + 0.18 * k, 0.05 + 0.06 * (k % 2), 0.2) for k in range(3)])
    return d.border_fade(X, Y, d.paint(X, [(cloud, MIST_OUT), (d.clip(d.inset(cloud, 0.06), core), MIST_IN)]))


def crack_lines(X, Y, seed, mains, branches, width):
    rng = d.rng_for("IceCrack", seed)
    lines = []
    for m in range(mains):
        a = m / mains * 2 * math.pi + rng.uniform(-0.4, 0.4)
        pts = [(rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15))]
        for _ in range(4):
            a += rng.uniform(-0.5, 0.5)
            step = rng.uniform(0.18, 0.28)
            pts.append((pts[-1][0] + math.cos(a) * step, pts[-1][1] + math.sin(a) * step))
        lines.append(d.polyline(X, Y, pts, width, width * 0.4))
        for _ in range(branches):
            j = int(rng.integers(1, len(pts) - 1))
            b = a + rng.choice([-1, 1]) * rng.uniform(0.6, 1.2)
            q = (pts[j][0] + math.cos(b) * rng.uniform(0.12, 0.25), pts[j][1] + math.sin(b) * rng.uniform(0.12, 0.25))
            lines.append(d.polyline(X, Y, [pts[j], q], width * 0.7, width * 0.2))
    return d.union(*lines)


def ice_crack(stage):
    X, Y = d.grid(512, zoom=0.92)
    lines = crack_lines(X, Y, 1, 4, 1, 0.016)
    if stage == 2:
        lines = d.union(lines, crack_lines(X, Y, 2, 6, 2, 0.011))
    shadow = crack_lines(X - 0.012, Y + 0.012, 1, 4, 1, 0.016)
    if stage == 2:
        shadow = d.union(shadow, crack_lines(X - 0.012, Y + 0.012, 2, 6, 2, 0.011))
    return d.border_fade(X, Y, d.paint(X, [(shadow, DEEP, 0.75), (lines, FACET)]))


def ice_frost():
    X, Y = d.grid(1024, zoom=0.92)
    rng = d.rng_for("IceFrost")
    n = 22
    pts = []
    for k in range(n):
        a = k / n * 2 * math.pi
        r = rng.uniform(0.62, 0.95) if k % 2 == 0 else rng.uniform(0.42, 0.62)
        pts.append((math.cos(a) * r, math.sin(a) * r))
    # star outline from triangles fanned around the centre (straight, rigid edges)
    patch = d.union(*[convex(X, Y, [(0.0, 0.0), pts[k], pts[(k + 1) % n]]) for k in range(n)])
    inner = d.inset(patch, 0.05)
    cells = d.noise(np.dstack([(X + 1) * 4, (Y + 1) * 4]).transpose(2, 0, 1), (8, 8), octaves=1, seed=5)
    light = d.clip(inner, 0.55 - cells)
    cracks = crack_lines(X, Y, 3, 7, 2, 0.008)
    return d.border_fade(X, Y, d.paint(X, [
        (patch, MID, 0.85),
        (inner, LIGHT, 0.7),
        (light, MIST_IN, 0.55),
        (d.clip(cracks, patch), FACET),
    ]))


def ice_glint():
    X, Y = d.grid(128, zoom=0.92)
    long = convex(X, Y, [(0, -0.95), (0.07, 0), (0, 0.95), (-0.07, 0)])
    short = convex(X, Y, [(-0.55, 0), (0, -0.06), (0.55, 0), (0, 0.06)])
    star = d.union(long, short, d.circle(X, Y, 0, 0, 0.1))
    return d.border_fade(X, Y, d.paint(X, [(d.inset(star, -0.025), LIGHT), (star, FACET)]))


def ice_streak():
    X, Y = d.grid(512, 64)
    Y = Y * 8  # the strip is 8x longer than tall: work in square units across
    lines = []
    for k, (y, length, r) in enumerate([(0.0, 1.9, 0.5), (-0.45, 1.3, 0.32), (0.5, 1.0, 0.28), (-0.15, 0.7, 0.22), (0.25, 1.55, 0.18)]):
        lines.append(d.stroke(X, Y / 8 * 8, [(-0.97, y * 5), (-0.97 + length, y * 5)], r, 0.0))
    body = d.union(*lines)
    rgba = d.paint(X, [(d.inset(body, -0.25), LIGHT, 0.7), (body, FACET)])
    fade = np.clip(1.15 - (X + 1) / 2, 0, 1)
    rgba[..., 3] *= fade
    return rgba


TEXTURES = {
    "IceShard": (ice_shard, "small angular fragments of a break", "ParticleEmitter flipbook Grid2x2, Loop at 0 fps with a random start: each particle keeps one shape", [256, 256]),
    "IceMist": (ice_mist, "cold mist in round lobes, low and slow", "ParticleEmitter, single image", [256, 256]),
    "IceFrost": (ice_frost, "frost patch seen from above: rigid star outline, cells, crack lines", "ParticleEmitter, single image, lies flat (VelocityPerpendicular); grows in held Size steps", [1024, 1024]),
    "IceCrack1": (lambda: ice_crack(1), "first crack drawing (sparse)", "Decal on a crystal face (the plate side facing out)", [512, 512]),
    "IceCrack2": (lambda: ice_crack(2), "second crack drawing (dense); also the cracked ground", "Decal on a crystal face; flat particle on the floor", [512, 512]),
    "IceGlint": (ice_glint, "four-point star on a facet tip, one short flash", "ParticleEmitter, single image", [128, 128]),
    "IceStreak": (ice_streak, "the lance's cold streak", "Trail, TextureMode Stretch: U 0 = head (left of the image), U 1 = tail; V across the width", [512, 64]),
}


# ---------------------------------------------------------------- scene mock-up (flat drawing of the kit's geometry)


def needle_faces(base, axis, height, radius, rng, tail=None):
    """Same construction as IceCrystal.needle: 5-point irregular section, one short edge (facet)."""
    axis = axis / np.linalg.norm(axis)
    ref = np.array([0, 1, 0]) if abs(axis[1]) < 0.95 else np.array([1, 0, 0])
    right = np.cross(axis, ref)
    right /= np.linalg.norm(right)
    back = np.cross(right, axis)
    turn = rng.uniform(0, 2 * math.pi)
    right, back = right * math.cos(turn) + back * math.sin(turn), back * math.cos(turn) - right * math.sin(turn)
    angles = [0, 0.32 + rng.uniform(0, 0.12)] + [a + rng.uniform(-0.25, 0.25) for a in (1.55, 2.95, 4.35)]
    pts = []
    for k, a in enumerate(angles):
        r = radius * (rng.uniform(0.9, 1.0) if k < 2 else rng.uniform(0.55, 1.0))
        pts.append(base + right * math.cos(a) * r + back * math.sin(a) * r)
    apex = base + axis * height + right * rng.uniform(-0.12, 0.12) * radius
    faces = [(pts[k], pts[(k + 1) % 5], apex, k == 0) for k in range(5)]
    if tail:
        end = base - axis * tail
        faces += [(pts[(k + 1) % 5], pts[k], end, k == 0) for k in range(5)]
    return faces


class Camera:
    def __init__(self, eye, target, fov=50, size=(640, 400)):
        self.eye = np.array(eye, float)
        f = np.array(target, float) - self.eye
        self.f = f / np.linalg.norm(f)
        self.r = np.cross(self.f, [0, 1, 0])
        self.r /= np.linalg.norm(self.r)
        self.u = np.cross(self.r, self.f)
        self.scale = 1 / math.tan(math.radians(fov) / 2)
        self.size = size

    def project(self, p):
        v = np.asarray(p) - self.eye
        z = v @ self.f
        w, h = self.size
        return (v @ self.r) / z * self.scale, (v @ self.u) / z * self.scale * w / h, z


LIGHT_DIR = np.array([-0.45, 0.85, 0.35]) / np.linalg.norm([-0.45, 0.85, 0.35])
TONE_ORDER = [LIGHT, MID, SHADOW, DEEP, DEEP]


def draw_scene(cam, needles, extras, background):
    w, h = cam.size
    X, Y = d.grid(w, h)
    Y = Y * h / w * (w / h)  # keep -1..1 both ways; project() already corrects the aspect
    img = np.zeros((h, w, 3)) + np.array(background) / 255
    polys = []
    for faces in needles:
        normals = []
        for a, b, c, _ in faces:
            n = np.cross(b - a, c - a)
            n /= np.linalg.norm(n) + 1e-9
            centroid = (a + b + c) / 3
            normals.append(n)
        lit = [n @ LIGHT_DIR for n in normals]
        order = sorted(range(len(faces)), key=lambda k: -lit[k])
        rank = {}
        counter = 0
        for k in order:
            if not faces[k][3]:
                rank[k] = counter
                counter += 1
        for k, (a, b, c, facet) in enumerate(faces):
            tone = (FACET if lit[k] > -0.1 else DEEP) if facet else TONE_ORDER[min(rank[k], 4)]
            pa, pb, pc = cam.project(a), cam.project(b), cam.project(c)
            depth = (pa[2] + pb[2] + pc[2]) / 3
            polys.append((depth, [(pa[0], pa[1]), (pb[0], pb[1]), (pc[0], pc[1])], tone))
    for depth, shape, tone, alpha in extras:
        polys.append((depth, shape, tone, alpha))
    polys.sort(key=lambda p: -p[0])
    for item in polys:
        depth, shape, tone = item[0], item[1], item[2]
        alpha = item[3] if len(item) > 3 else 1.0
        if callable(shape):
            field = shape(X, Y)
        else:
            p = shape
            area = (p[1][0] - p[0][0]) * (p[2][1] - p[0][1]) - (p[2][0] - p[0][0]) * (p[1][1] - p[0][1])
            if abs(area) < 1e-7:
                continue
            if area < 0:
                p = [p[0], p[2], p[1]]
            field = convex(X, Y, p)
        cover = d.smoothstep(0.003, -0.003, field)[..., None] * alpha
        img = img * (1 - cover) + np.array(tone) / 255 * cover
    return img


def floor_ellipse(cam, center, radius, tone, alpha, depth_bias=1e4):
    pts = [cam.project(np.array(center) + np.array([math.cos(a) * radius, 0, math.sin(a) * radius])) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
    poly = [(p[0], p[1]) for p in pts]

    def shape(X, Y):
        return convex(X, Y, poly if sum((poly[i][0] * poly[(i + 1) % 40][1] - poly[(i + 1) % 40][0] * poly[i][1]) for i in range(40)) > 0 else poly[::-1])

    return (depth_bias, shape, tone, alpha)


def mist(cam, center, size, alpha=0.75):
    x, y, z = cam.project(center)
    s = size / z * cam.scale

    def shape(X, Y):
        return d.union(*[d.circle(X, Y, x + dx * s, y + dy * s, r * s) for dx, dy, r in [(0, 0, 0.6), (0.6, 0.1, 0.45), (-0.55, 0.05, 0.42), (0.2, 0.4, 0.4)]])

    return (z - 0.5, shape, MIST_IN, alpha)


def scene_b(cam_eye):
    rng = np.random.default_rng(4)
    cam = Camera(cam_eye, (0, 2.5, 16))
    needles, extras = [], [floor_ellipse(cam, (0, 0, 22), 4.5, LIGHT, 0.55)]
    for k in range(1, 7):
        s = k / 7
        z = 3 + k * 2.4
        x = (0.9 if k % 2 else -0.9) * rng.uniform(0.6, 1.2)
        axis = np.array([np.sign(x) * 0.35, 1, 0.5])
        needles.append(needle_faces(np.array([x, -0.1, z]), axis, (0.9 + 1.9 * s) * rng.uniform(0.85, 1.15), rng.uniform(0.32, 0.56), rng))
        extras.append(mist(cam, (x, 0.2, z), 0.6, 0.5))
    heights = [7.8, 6.9, 6.0, 5.1, 4.3, 3.7, 3.2]
    for k, hgt in enumerate(heights):
        r = 1.05 if k == 0 else 3.0 * math.sqrt(k / 7) * rng.uniform(0.8, 1.2)
        a = k * 2.4
        out = np.array([math.cos(a), 0, math.sin(a)])
        lean = math.radians(6 + 28 * min(r / 3.0, 1))
        axis = np.array([0, math.cos(lean), 0]) + out * math.sin(lean) + np.array([0, 0, 0.1])
        needles.append(needle_faces(np.array([0, -0.3, 22]) + out * r, axis, hgt, 0.8 + 0.7 * (hgt - 3.2) / 4.6, rng))
    extras.append(mist(cam, (1.5, 0.3, 21), 1.4, 0.6))
    extras.append(mist(cam, (-1.8, 0.3, 23), 1.2, 0.6))
    return cam, needles, extras


def scene_c(cam_eye, broken=False):
    rng = np.random.default_rng(9)
    cam = Camera(cam_eye, (0, 1.5, 0))
    needles, extras = [], [floor_ellipse(cam, (0, 0, 0), 11, MID, 0.45), floor_ellipse(cam, (0, 0, 0), 9.5, LIGHT, 0.5)]
    for ring, (at, count, hr, rr) in enumerate([(0.12, 3, (4.2, 6.8), (0.9, 1.4)), (0.5, 6, (2.4, 4.2), (0.6, 0.95)), (0.86, 9, (0.9, 2.4), (0.36, 0.6))]):
        for k in range(count):
            a = ring * 0.7 + (k + rng.uniform(-0.25, 0.25)) / count * 2 * math.pi
            out = np.array([math.cos(a), 0, math.sin(a)])
            r = 11 * at * rng.uniform(0.85, 1.15)
            lean = math.radians(8 + 30 * at * rng.uniform(0.8, 1.2))
            axis = np.array([0, math.cos(lean), 0]) + out * math.sin(lean)
            faces = needle_faces(out * r + np.array([0, -0.2, 0]), axis, rng.uniform(*hr), rng.uniform(*rr), rng)
            if broken and ring < 2:
                # each face flies on its own, shrunk around its centre: the plates as shards
                center = out * r + axis * 1.5
                shards = []
                for a_, b_, c_, f in faces:
                    m = (a_ + b_ + c_) / 3
                    push = (m - center) * rng.uniform(0.8, 1.6) + np.array([0, rng.uniform(1.0, 2.5), 0])
                    shards.append(tuple(m + (p_ - m) * 0.55 + push for p_ in (a_, b_, c_)) + (f,))
                faces = shards
            needles.append(faces)
    for k in range(6):
        a = k * 1.05
        extras.append(mist(cam, (math.cos(a) * 7, 0.3, math.sin(a) * 7), 1.3, 0.55))
    return cam, needles, extras


def scene_a(cam_eye):
    rng = np.random.default_rng(2)
    cam = Camera(cam_eye, (0, 1.8, 15))
    forward = np.array([0, 0, 1.0])
    needles = [needle_faces(np.array([0, 1.6, 9]), forward, 4.5, 0.58, rng, tail=2.0)]
    extras = [(1e3, lambda X, Y: d.stroke(X, Y, [cam.project((0, 1.6, 6.8))[:2], cam.project((0, 1.6, 1.5))[:2]], 0.012, 0.0), FACET, 0.9)]
    wall = 22
    for k in range(5):
        a = k / 5 * 2 * math.pi + 0.3
        out = np.array([math.cos(a), math.sin(a), 0])
        axis = np.array([0, 0, -1.0]) * math.cos(0.7) + out * math.sin(0.7)
        needles.append(needle_faces(np.array([0, 1.6, wall]) + out * 0.8, axis, rng.uniform(1.6, 3.2), rng.uniform(0.36, 0.62), rng))
    needles.append(needle_faces(np.array([0, 1.6, wall - 4.6]), forward, 4.5, 0.58, rng, tail=2.0))
    extras.append(mist(cam, (0.8, 1.2, wall - 0.5), 1.0, 0.6))
    return cam, needles, extras


def board_scenes():
    panels = [
        ("A lance: flight (back) and stuck with its crown", scene_a((7.0, 4.5, 3.0))),
        ("B line of spikes + fan under the target", scene_b((-12.0, 8.0, 2.0))),
        ("C area: frost, rings of spikes", scene_c((0.0, 11.0, -21.0))),
        ("C break: the centre flies apart first", scene_c((0.0, 11.0, -21.0), broken=True)),
    ]
    images = [draw_scene(cam, needles, extras, FLOOR) for _, (cam, needles, extras) in panels]
    top = np.concatenate(images[:2], axis=1)
    bottom = np.concatenate(images[2:], axis=1)
    rgb = np.concatenate([top, bottom], axis=0)
    return np.dstack([rgb, np.ones(rgb.shape[:2])]), [title for title, _ in panels]


def board_textures(images):
    cell = 256
    rows = []
    for background in (FLOOR, DARK):
        row = []
        for key, rgba in images.items():
            h, w = rgba.shape[:2]
            scale = cell / max(h, w)
            small = d.resize(rgba, max(1, int(w * scale)), max(1, int(h * scale)))
            canvas = np.zeros((cell, cell, 3)) + np.array(background) / 255
            y, x = (cell - small.shape[0]) // 2, (cell - small.shape[1]) // 2
            a = small[..., 3:4]
            canvas[y:y + small.shape[0], x:x + small.shape[1]] = canvas[y:y + small.shape[0], x:x + small.shape[1]] * (1 - a) + small[..., :3] * a
            row.append(canvas)
        rows.append(np.concatenate(row, axis=1))
    rgb = np.concatenate(rows, axis=0)
    return np.dstack([rgb, np.ones(rgb.shape[:2])])


def main():
    images, manifest = {}, {
        "library": "Ice",
        "version": "v1",
        "source": "docs/art-production/ice/STUDY_V1.md (references KA-05, KA-08, ES-02, ES-05, ES-12; original drawings)",
        "colours": "in the file (straight alpha); the kit plays them with Color = white",
        "crystals": "no texture: geometry built by src/client/Vfx/Ice/IceCrystal.luau",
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
    scenes, titles = board_scenes()
    d.write_png(os.path.join(ROOT, "preview_scenes.png"), scenes)
    print("Ice V1:", len(images), "textures;", "scenes:", "; ".join(titles))


main()
