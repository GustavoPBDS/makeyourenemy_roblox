"""Exports the Wind texture library V1 for publication, and two preview boards for the owner.

Run:  D:\\Apps\\blender.exe --background --python assets/VfxLibrary/prototypes/wind/export_wind_v1.py
Writes assets/Wind/v1/publish/<Key>.png (one per Config/VfxAssets.Textures key), manifest.json,
assets/Wind/v1/preview_textures.png (each strip on the light arena floor and on dark, tiled twice to show
the seam) and assets/Wind/v1/preview_scenes.png (A, B, C mock-up: the kit's ribbon construction projected
flat with flat tones, NOT the Roblox).

Only two strips: the blade, currents, pressure arcs and vortex are geometry (tapered camera-facing Beam
polylines built by src/client/Vfx/Wind/WindRibbon.luau), so the textures only give the inside of a line
(strands with breaks) and of a band (pale body, bright edge, torn inner edge). Streaks, dust and debris reuse
published textures (LightningStudySpark, EarthDust, EarthChips). White masks: the kit tints them.
Original drawings; nothing copied from the references. Nothing here is published by this script.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
import mye_draw as d  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "Wind", "v1"))
PUBLISH = os.path.join(ROOT, "publish")

# Same tones as src/client/Vfx/Wind/WindPresets.luau (Common.colors).
EDGE = (250, 253, 255)
BODY = (214, 240, 226)
BAND = (226, 232, 236)
DUST = (196, 198, 194)
FLOOR = (196, 190, 178)
DARK = (34, 38, 48)


def uv(width, height):
    """u in 0..1 along the strip (tiles), v in 0..1 across (0 = top row)."""
    u = (np.arange(width) + 0.5) / width
    v = (np.arange(height) + 0.5) / height
    return np.meshgrid(u, v)


def wrap(x):
    return x - np.floor(x)


def periodic(u, v, terms, seed):
    """Smooth noise that tiles in u: a sum of sines with integer frequencies along u."""
    rng = np.random.default_rng(seed)
    out = np.zeros_like(u)
    for k in range(terms):
        fu = int(rng.integers(1, 6))
        fv = rng.uniform(2, 14)
        out += np.sin(2 * math.pi * (fu * u + rng.uniform())) * np.cos(fv * v * math.pi + rng.uniform(0, 6)) / (k + 1)
    return out / sum(1 / (k + 1) for k in range(terms))


def wind_strands():
    """Broken white strands at different heights: dashes with sharp ends (head sharper than tail), thin cores
    brighter than their halo, gaps between them (empty space is part of the drawing)."""
    width, height = 512, 64
    U, V = uv(width, height)
    alpha = np.zeros_like(U)
    rng = np.random.default_rng(31)
    lanes = [(0.22, 0.05, 1.0), (0.4, 0.035, 0.75), (0.55, 0.06, 0.95), (0.72, 0.03, 0.6), (0.84, 0.04, 0.8)]
    for lane, (center, radius, strength) in enumerate(lanes):
        dashes = int(rng.integers(2, 4))
        starts = np.sort(rng.uniform(0, 1, dashes))
        for s in starts:
            length = rng.uniform(0.18, 0.42)
            t = wrap(U - s) / length  # 0..1 inside the dash, tiles in u
            inside = t < 1
            head = np.clip(t / 0.12, 0, 1) ** 0.6  # sharp head
            tail = np.clip((1 - t) / 0.55, 0, 1) ** 1.4  # long thinning tail
            env = np.where(inside, head * tail, 0)
            bend = 0.025 * np.sin(2 * math.pi * (U * (lane % 2 + 1) + rng.uniform()))
            dist = np.abs(V - center - bend)
            r = radius * (0.25 + 0.75 * env)
            core = d.smoothstep(r * 0.45, 0, dist)
            halo = d.smoothstep(r, r * 0.3, dist) * 0.45
            alpha = np.maximum(alpha, np.maximum(core, halo) * env * strength)
    alpha = np.clip(alpha, 0, 1)
    rgb = np.ones(alpha.shape + (3,))
    return np.dstack([rgb, alpha])


def wind_band():
    """Pale band: a thin bright outer edge near the top, a body that thins inward with long striations, and an
    inner edge torn into uneven teeth pointing back along the strip (the crescent's serrations)."""
    width, height = 512, 128
    U, V = uv(width, height)
    edge_v = 0.16 + 0.015 * np.sin(2 * math.pi * (2 * U + 0.3))
    edge = d.smoothstep(0.03, 0.0, np.abs(V - edge_v))
    # the inner edge: a soft boundary, then serrations = horizontal points of uneven length leaving it in the
    # direction of the movement (long thin teeth along u, never drips across v)
    torn = 0.44 + 0.03 * np.sin(2 * math.pi * (3 * U + 0.1))
    body_mask = d.smoothstep(torn + 0.03, torn - 0.03, V) * d.smoothstep(edge_v - 0.01, edge_v + 0.04, V)
    fall = np.clip(1 - (V - edge_v) / np.maximum(torn - edge_v, 1e-3), 0, 1) ** 0.8
    streaks = 0.65 + 0.35 * periodic(U, V * 6, 6, 77)
    body = body_mask * (0.25 + 0.4 * fall) * streaks
    rng = np.random.default_rng(53)
    teeth = np.zeros_like(U)
    for lane in range(6):
        center = 0.47 + lane * 0.055 + rng.uniform(-0.01, 0.01)
        for s in rng.uniform(0, 1, 2):
            length = rng.uniform(0.12, 0.3) * (1 - lane * 0.1)
            tt = wrap(U - s) / length
            env = np.where(tt < 1, np.clip(tt / 0.08, 0, 1) * np.clip(1 - tt, 0, 1) ** 1.3, 0)
            r = 0.028 * (1 - lane * 0.08) * env
            teeth = np.maximum(teeth, d.smoothstep(r, r * 0.2, np.abs(V - center)) * env * (0.5 - lane * 0.05))
    # a few thin strands loose inside the body
    loose = np.zeros_like(U)
    for k, c in enumerate((0.3, 0.42)):
        t = wrap(U * (k + 1) + 0.37 * k)
        loose = np.maximum(loose, d.smoothstep(0.012, 0, np.abs(V - c - 0.02 * np.sin(2 * math.pi * U * 2))) * np.sin(math.pi * t) ** 2 * 0.55)
    alpha = np.clip(np.maximum.reduce([edge, body, teeth, loose * body_mask]), 0, 1)
    rgb = np.ones(alpha.shape + (3,))
    return np.dstack([rgb, alpha])


TEXTURES = {
    "WindStrands": (wind_strands, "the inside of every thin wind line: blade edge and echoes, pressure arcs, vortex strands, the current's strand trails",
                    "Beam TextureMode Wrap (TextureLength 6, TextureSpeed for the flow) and Trail Stretch; white mask, tinted", [512, 64]),
    "WindBand": (wind_band, "the inside of a broad pale band: blade body, the current's band, vortex bands",
                 "Beam Wrap / Trail Stretch; top = outer bright edge, bottom = torn inner edge; white mask, tinted", [512, 128]),
}


# ---------------------------------------------------------------- previews


class Camera:
    def __init__(self, eye, target, scale=3.4):
        self.eye = np.array(eye, float)
        f = np.array(target, float) - self.eye
        self.f = f / np.linalg.norm(f)
        self.r = np.cross(self.f, (0, 1, 0))
        self.r /= np.linalg.norm(self.r)
        self.u = np.cross(self.r, self.f)
        self.scale = scale

    def project(self, p):
        q = np.array(p, float) - self.eye
        z = max(q @ self.f, 0.1)
        return np.array([q @ self.r / z * self.scale, q @ self.u / z * self.scale, z])

    def screen_dir(self, a, b):
        pa, pb = self.project(a), self.project(b)
        v = pb[:2] - pa[:2]
        n = np.linalg.norm(v)
        return v / n if n > 1e-6 else np.array([1.0, 0.0])


def ribbon_quads(cam, points, widths, alphas, tone):
    """A camera-facing polyline like the kit's Beams: each segment a quad whose width is perpendicular to the
    segment on screen (FaceCamera), widths per vertex."""
    out = []
    for k in range(len(points) - 1):
        a, b = points[k], points[k + 1]
        pa, pb = cam.project(a), cam.project(b)
        dvec = cam.screen_dir(a, b)
        nrm = np.array([-dvec[1], dvec[0]])
        wa = widths[k] / pa[2] * cam.scale / 2
        wb = widths[k + 1] / pb[2] * cam.scale / 2
        if wa + wb < 1e-5:
            continue
        quad = [pa[:2] - nrm * wa, pb[:2] - nrm * wb, pb[:2] + nrm * wb, pa[:2] + nrm * wa]
        out.append(((pa[2] + pb[2]) / 2, quad, tone, (1 - (alphas[k] + alphas[k + 1]) / 2)))
    return out


def fill(img, X, Y, quad, tone, alpha):
    p = [np.array(q) for q in quad]
    area = sum(p[i][0] * p[(i + 1) % 4][1] - p[(i + 1) % 4][0] * p[i][1] for i in range(4))
    if abs(area) < 1e-8:
        return img
    if area < 0:
        p = p[::-1]
    field = np.maximum.reduce([d.side(X, Y, tuple(p[i]), tuple(p[(i + 1) % 4])) for i in range(4)])
    cover = d.smoothstep(0.003, -0.003, field)[..., None] * alpha
    return img * (1 - cover) + np.array(tone) / 255 * cover


def taper(n, peak, power):
    out = []
    for k in range(n + 1):
        t = k / n
        s = t / max(peak, 1e-3) if t <= peak else (1 - t) / max(1 - peak, 1e-3)
        out.append(min(max(s, 0), 1) ** power)
    return out


def arc(center, u, v, radius, depth, a0, a1, n):
    return [np.array(center) + np.array(u) * math.sin(math.radians(a0 + (a1 - a0) * k / n)) * radius + np.array(v) * math.cos(math.radians(a0 + (a1 - a0) * k / n)) * radius * depth for k in range(n + 1)]


def blade_items(cam, center):
    """Preset A at full size: edge, body behind it, two echoes; tilted 18 deg, bowed tips."""
    forward = np.array([0, 0, 1.0])
    right = np.array([1.0, 0, 0])
    up = np.array([0, 1.0, 0])
    tilt = math.radians(18)
    across = right * math.cos(tilt) + up * math.sin(tilt)
    bow = np.cross(across, forward)
    n = 8
    items = []

    def bent(points, radius):
        return [p + bow * (0.22 * radius * (2 * k / n - 1) ** 2) for k, p in enumerate(points)]

    e = taper(n, 0.42, 0.55)
    b = taper(n, 0.38, 0.85)
    for j, (behind, scale, width) in enumerate([(0.9 * 2, 0.72 ** 2, 0.12), (0.9, 0.72, 0.12)]):
        pts = bent(arc(np.array(center) - forward * (behind + 0.04 * 85), across, forward, 3.2 * scale, 0.45, -75, 75, n), 3.2 * scale)
        items += ribbon_quads(cam, pts, [width * x for x in e], [0.35 + 0.15 * (2 - j) + 0.5 * (1 - x) for x in e], EDGE)
    pts = bent(arc(np.array(center) - forward * 0.35, across, forward, 3.2 * 0.96, 0.45, -75, 75, n), 3.2)
    items += ribbon_quads(cam, pts, [0.95 * x for x in b], [0.45 + 0.45 * (1 - x) for x in b], BODY)
    pts = bent(arc(center, across, forward, 3.2, 0.45, -75, 75, n), 3.2)
    items += ribbon_quads(cam, pts, [0.24 * x for x in e], [0.05 + 0.6 * (1 - x) for x in e], EDGE)
    return items


def pressure_items(cam, at, normal, s=0.6):
    normal = np.array(normal, float)
    ref = np.array([0, 1.0, 0]) if abs(normal[1]) < 0.95 else np.array([1.0, 0, 0])
    u = np.cross(normal, ref)
    u /= np.linalg.norm(u)
    v = np.cross(normal, u)
    items = []
    for radius, sweep, width, tilt, start in [((1.2, 4.6), 130, 0.45, 12, 40), ((0.8, 3.4), 85, 0.3, -28, 220)]:
        pu = u * math.cos(math.radians(tilt)) + normal * math.sin(math.radians(tilt))
        r = radius[0] + (radius[1] - radius[0]) * s
        e = taper(10, 0.45, 0.6)
        pts = arc(np.array(at) + normal * 0.3, pu, v, r, 1, start, start + sweep, 10)
        items += ribbon_quads(cam, pts, [width * x * (1 - 0.6 * s) for x in e], [0.1 + 0.9 * max(s, 1 - x) for x in e], EDGE)
    return items


def current_items(cam, origin, travel):
    """Preset B: the camera-facing band + three strands winding around the path (trails left by a head)."""
    items = []
    forward = np.array([0, 0, 1.0])
    head = np.array(origin) + forward * travel
    life = 0.34 * 55
    n = 40
    band = [head - forward * life * k / n for k in range(n + 1)]
    items += ribbon_quads(cam, band, [1.8 * (1 - k / n) for k in range(n + 1)], [0.62 + 0.38 * k / n for k in range(n + 1)], BAND)
    for radius, turns, width, phase, tone in [(0.95, 2.2, 0.32, 0, EDGE), (1.35, -1.6, 0.22, 2.1, BODY), (0.6, 3.0, 0.16, 4.0, BODY)]:
        pts, ws, al = [], [], []
        for k in range(n + 1):
            age = 0.34 * k / n
            ang = phase + turns * 2 * math.pi * (travel / 55 - age)
            p = head - forward * 55 * age + np.array([math.cos(ang), math.sin(ang), 0]) * radius
            pts.append(p)
            ws.append(width * (1 - k / n))
            al.append(0.1 + 0.9 * k / n)
        items += ribbon_quads(cam, pts, ws, al, tone)
    return items


def vortex_items(cam, center, clock=1.2):
    specs = [(0.0, 0.35, (1.4, 2.2), 260, 5.5, 0.5, EDGE, 0.15), (0.15, 0.6, (1.8, 2.9), 220, 4.2, 0.85, BAND, 0.55),
             (0.35, 0.8, (2.4, 3.6), 240, 3.4, 0.4, EDGE, 0.2), (0.55, 1.0, (3.0, 4.6), 200, 2.6, 1.0, BAND, 0.6),
             (0.7, 1.0, (3.6, 5.0), 150, 2.1, 0.3, EDGE, 0.25)]
    rng = np.random.default_rng(5)
    items = []
    n = 10
    for index, (h0, h1, (r0, r1), sweep, speed, width, tone, alpha) in enumerate(specs):
        phase = rng.uniform(0, 2 * math.pi)
        shape = taper(n, rng.uniform(0.3, 0.7), 0.7)
        pts, ws, al = [], [], []
        for k in range(n + 1):
            t = k / n
            hgt = (h0 + (h1 - h0) * t) * 9
            rad = r0 + (r1 - r0) * t + 0.35 * math.sin(clock * 1.7 + k * 0.6 + index)
            ang = phase + speed * clock + math.radians(sweep) * t
            pts.append(np.array(center) + np.array([math.cos(ang) * rad, hgt, math.sin(ang) * rad]))
            ws.append(width * shape[k])
            al.append(alpha + (1 - alpha) * 0.6 * (1 - shape[k]))
        items += ribbon_quads(cam, pts, ws, al, tone)
    return items


def dust_items(cam, center, count, radius, seed):
    rng = np.random.default_rng(seed)
    items = []
    for _ in range(count):
        a = rng.uniform(0, 2 * math.pi)
        r = radius * rng.uniform(0.6, 1.3)
        p = cam.project(np.array(center) + np.array([math.cos(a) * r, rng.uniform(0, 0.6), math.sin(a) * r]))
        s = rng.uniform(0.5, 1.1) / p[2] * cam.scale
        items.append((p[2], ("circle", p[0], p[1], s), DUST, 0.35))
    return items


def draw(items, background, size=512):
    X, Y = d.grid(size)
    img = np.zeros((size, size, 3)) + np.array(background) / 255
    for depth, shape, tone, alpha in sorted(items, key=lambda it: -it[0]):
        if isinstance(shape, tuple) and shape[0] == "circle":
            cover = d.smoothstep(0.004, -0.004, d.circle(X, Y, shape[1], shape[2], shape[3]))[..., None] * alpha
            img = img * (1 - cover) + np.array(tone) / 255 * cover
        else:
            img = fill(img, X, Y, shape, tone, alpha)
    return img


def board_scenes():
    panels = []
    cam = Camera((7, 5, 6), (0, 1.2, 12.5))
    panels.append(("A blade, from the side and above", blade_items(cam, (0, 1.5, 12))))
    cam = Camera((0.6, 2.4, 3), (0, 1.5, 12))
    panels.append(("A blade, from behind the caster", blade_items(cam, (0, 1.5, 12))))
    cam = Camera((9, 5, 9), (0, 1.2, 15))
    items = current_items(cam, (0, 1.5, 0), 20) + pressure_items(cam, (0, 1.5, 21), (0, 0, -1), 0.55) + dust_items(cam, (0, -0.2, 21), 7, 2.5, 3)
    panels.append(("B current reaching the target, pressure opening", items))
    cam = Camera((0, 8, -13), (0, 3.5, 0))
    panels.append(("C vortex at 3/4 height", vortex_items(cam, (0, -0.5, 0)) + dust_items(cam, (0, -0.5, 0), 12, 2.4, 9)))
    images = [draw(items, FLOOR) for _, items in panels]
    rgb = np.concatenate([np.concatenate(images[:2], axis=1), np.concatenate(images[2:], axis=1)], axis=0)
    return np.dstack([rgb, np.ones(rgb.shape[:2])]), [title for title, _ in panels]


def board_textures(images):
    rows = []
    for background in (FLOOR, DARK):
        for key, rgba in images.items():
            tiled = np.concatenate([rgba, rgba], axis=1)  # twice: the seam must not show
            canvas = np.zeros(tiled.shape[:2] + (3,)) + np.array(background) / 255
            a = tiled[..., 3:4]
            rows.append(canvas * (1 - a) + tiled[..., :3] * a)
            rows.append(np.zeros((8, tiled.shape[1], 3)) + np.array(background) / 255)
    rgb = np.concatenate(rows, axis=0)
    return np.dstack([rgb, np.ones(rgb.shape[:2])])


def main():
    images, manifest = {}, {
        "library": "Wind",
        "version": "v1",
        "source": "docs/art-production/wind/STUDY_V1.md (references W-RAM-05, W-RAM-07, W-RAM-08, Yoshida p.140, p.166-167; original drawings)",
        "colours": "white masks (straight alpha); the kit tints them (WindPresets Common.colors)",
        "geometry": "no texture: blades, arcs and vortex ribbons are Beam polylines built by src/client/Vfx/Wind/WindRibbon.luau",
        "reused": {"LightningStudySpark": "streaks and concentration lines", "EarthDust": "thin dust", "EarthChips": "debris"},
        "textures": {},
    }
    for key, (make, use, mode, size) in TEXTURES.items():
        rgba = make()
        assert list(rgba.shape[1::-1]) == size, (key, rgba.shape)
        seam = np.abs(rgba[:, 0, 3] - rgba[:, -1, 3]).max()
        assert seam < 0.12, (key, "seam", seam)
        images[key] = rgba
        d.write_png(os.path.join(PUBLISH, key + ".png"), rgba)
        manifest["textures"][key] = {"file": key + ".png", "size": size, "use": use, "mode": mode}
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf8") as handle:
        json.dump(manifest, handle, indent=1)
    d.write_png(os.path.join(ROOT, "preview_textures.png"), board_textures(images))
    scenes, titles = board_scenes()
    d.write_png(os.path.join(ROOT, "preview_scenes.png"), scenes)
    print("Wind V1:", len(images), "textures;", "scenes:", "; ".join(titles))


main()
