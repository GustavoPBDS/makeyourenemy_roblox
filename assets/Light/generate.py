"""Light kit (study V1): the 4 new textures of the Light demonstrators, plus images to judge them.

Run:  D:\\Apps\\blender.exe --background --python assets/Light/generate.py   (Blender only for numpy)
Writes
  assets/Light/publish/<Key>.png       LightStar, LightRay, LightBeam, LightRing (keys = Config/VfxAssets.Textures)
  assets/Light/publish/manifest.json   what each file is and how the game uses it
  assets/Light/preview/*.png           texture board; A / B / C key poses, day (left) and night (right)
Reused (already published): IceGlint (small four-point sparkles). The numbers that move things live in
src/client/Vfx/Light/LightPresets.luau; art decisions: docs/art-production/light/STUDY_V1.md.

Tones (knowledge/Light.md): white core, pale yellow, gold, a narrow amber contour outside, baked in every
texture so the light still reads over the light arena floor by day (additive alone vanishes there).
Flat tones with crisp edges, no soft glow: light is exact geometry [LIVRO p.250].
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
import mye_draw as d  # noqa: E402

PUBLISH = os.path.join(HERE, "publish")
PREVIEW = os.path.join(HERE, "preview")

AMBER = (232, 150, 52)  # outside contour (holds against the light floor)
GOLD = (255, 206, 96)
PALE = (255, 238, 170)  # soft yellow
WHITE = (255, 255, 248)
TONES = (AMBER, GOLD, PALE, WHITE)
SHARES = (1.0, 0.72, 0.46, 0.24)  # width of each tone, share of the outside


def frames_sheet(frames):
    return d.sheet(d.hold(frames, 2), 4)


def star():
    """4x4 one-shot (8 drawings on 2s): a four-point star, the vertical axis longer. A point, opens in 1
    drawing, holds with thin diagonals, then closes by THINNING its rays (it does not fade) [knowledge/Light]."""
    X, Y = d.grid(256, zoom=0.94)
    draws = [  # vertical, horizontal, ray width, diagonal length, core
        (0.24, 0.16, 0.06, 0.0, 0.07), (0.96, 0.62, 0.085, 0.0, 0.1), (1.0, 0.68, 0.08, 0.36, 0.11), (0.98, 0.66, 0.07, 0.38, 0.1),
        (0.9, 0.58, 0.05, 0.26, 0.08), (0.76, 0.48, 0.032, 0.0, 0.06), (0.52, 0.32, 0.018, 0.0, 0.04), (0.22, 0.14, 0.011, 0.0, 0.025)]
    frames = []
    for vertical, horizontal, width, diagonal, core in draws:
        def shape(f):
            parts = [d.circle(X, Y, 0, 0, core * f)]
            for ax, ay, length in ((0, 1, vertical), (0, -1, vertical), (1, 0, horizontal), (-1, 0, horizontal)):
                parts.append(d.stroke(X, Y, [(0, 0), (ax * length, ay * length)], width * f, 0.0))
            if diagonal > 0:
                for a in (45, 135, 225, 315):
                    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
                    parts.append(d.stroke(X, Y, [(0, 0), (c * diagonal, s * diagonal)], width * 0.45 * f, 0.0))
            return d.union(*parts)
        layers = [(shape(1.0) - 0.012, AMBER)] + [(shape(f), tone) for f, tone in zip(SHARES[1:], TONES[1:])]
        frames.append(d.border_fade(X, Y, d.paint(X, layers), 0.03))
    return frames_sheet(frames)


def ray_strip():
    """512x64 tiling strip (U along, V across): flat bands amber / gold / pale / white. The Beams that use it
    (WindRibbon) taper it to sharp tips by their widths: rays, trails, refraction arcs."""
    X, Y = d.grid(512, 64)
    a = np.abs(Y)
    return d.paint(X, [(a - 0.92, AMBER), (a - 0.66, GOLD), (a - 0.4, PALE), (a - 0.17, WHITE)], edge=0.06)


def beam_strip():
    """512x128 tiling strip for the beam body: NOT a plain laser. Inside the gold body: a white core with
    3 lens-shaped nodes per tile (pulses when the texture scrolls), two dashed pale filaments that wave a
    little, and thin diagonal highlights wrapped like tape [LIVRO p.196]. Seamless along U."""
    X, Y = d.grid(512, 128)
    u = (X + 1) / 2
    a = np.abs(Y)
    node = 0.5 + 0.5 * np.cos(2 * math.pi * u * 3)
    core = a - (0.12 + 0.13 * node ** 4)
    halo = a - (0.27 + 0.1 * node ** 2)
    body = a - (0.64 + 0.05 * node ** 2)
    filaments = []
    for sign, phase in ((1, 0.0), (-1, 0.37)):
        centre = sign * (0.45 + 0.04 * np.sin(2 * math.pi * (u * 2 + phase)))
        dashed = np.sin(2 * math.pi * (u * 4 + phase)) > -0.3
        filaments.append(np.where(dashed, np.abs(Y - centre) - 0.035, 1.0))
    t = (u * 2 - Y * 0.1) % 1.0
    tape = np.maximum(np.abs(t - 0.5) * 2 - 0.035, body + 0.06)  # thin diagonal strokes, inside the body
    return d.paint(X, [(a - 0.94, AMBER), (body, GOLD), (d.union(*filaments), PALE), (tape, PALE, 0.8), (halo, PALE), (core, WHITE)], edge=0.045)


def ring():
    """4x4 one-shot (8 drawings on 2s): an expansion wave. A thin ring with a fainter inner line (refraction)
    and four small sparkles on it; it thins, breaks into four arcs (refraction arcs) and closes on the
    sparkles. The game grows it (Size); the drawing keeps its radius."""
    X, Y = d.grid(256, zoom=0.94)
    r = np.hypot(X, Y)
    angle = np.arctan2(Y, X)
    R = 0.82
    frames = []
    for k in range(8):
        p = k / 7
        width = 0.07 * (1 - p) ** 1.2 + 0.012
        band = np.abs(r - R) - width / 2
        inner = np.abs(r - (R - width - 0.06)) - width * 0.22
        if p > 0.3:
            gap = (p - 0.3) * 1.05  # radians: half-width of the 4 gaps between the arcs
            off = np.abs(((angle - math.pi / 4) % (math.pi / 2)) - math.pi / 4)  # distance to the nearest gap centre
            cut = (gap - (math.pi / 4 - off)) * r
            band = np.maximum(band, cut)
            inner = np.maximum(inner, cut + 0.1)
        sparkles = []
        size = 0.1 * (1 - p) + 0.035
        for a in (0, 90, 180, 270):
            cx, cy = math.cos(math.radians(a)) * R, math.sin(math.radians(a)) * R
            for ax, ay in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                sparkles.append(d.stroke(X, Y, [(cx, cy), (cx + ax * size, cy + ay * size * 1.5)], 0.018, 0.0))
        shape = d.union(band, *sparkles)
        layers = [(shape - 0.01, AMBER), (shape, GOLD)]
        if p < 0.75:
            layers.append((inner, PALE, 0.85))
        layers.append((d.inset(shape, width * 0.3), WHITE))
        frames.append(d.border_fade(X, Y, d.paint(X, layers), 0.03))
    return frames_sheet(frames)


# ---------------------------------------------------------------- mock-ups (2D, day | night)


W, H = 640, 720
PX, PY = np.meshgrid(np.arange(W) + 0.5, np.arange(H) + 0.5)
HORIZON = 330


def panel(night):
    img = np.zeros((H, W, 3))
    sky, floor = ((0.08, 0.09, 0.14), (0.14, 0.14, 0.17)) if night else ((0.80, 0.83, 0.87), (0.80, 0.76, 0.70))
    img[:HORIZON] = sky
    img[HORIZON:] = floor
    return img


def ray(img, points, r0, r1, emission=0.4, opacity=1.0):
    draw = d.polyline if len(points) > 3 else d.stroke  # a long curve: segment by segment, not one Bezier
    layers = [(draw(PX, PY, points, r0 * f, r1 * f), tone) for f, tone in zip(SHARES, TONES)]
    d.over(img, d.paint(PX, layers), 0, 0, opacity=opacity, emission=emission)


def put(img, frame, x, y, w, h=None, rotation=0.0, tint=None, emission=0.4, opacity=1.0):
    h = h or w
    d.over(img, d.resize(frame, int(w), int(h), rotation), int(x - w / 2), int(y - h / 2), tint=tint, opacity=opacity, emission=emission)


def glow(img, x, y, rx, ry, strength):
    """Residual light on the floor (what a PointLight gives): warm, wide, weak."""
    fall = np.clip(1 - ((PX - x) / rx) ** 2 - ((PY - y) / ry) ** 2, 0, 1) ** 2
    img += fall[..., None] * np.array((0.9, 0.62, 0.25)) * strength


def cell(sheet, index, columns):
    size = sheet.shape[1] // columns
    row, column = divmod(index, columns)
    return sheet[row * size:(row + 1) * size, column * size:(column + 1) * size]


def pose_a(night, S, R, ray_img, glint):
    img = panel(night)
    d.over(img, np.dstack([np.full((240, 70, 3), 0.42), np.ones((240, 70))]), 520, 300)  # target
    if night:
        glow(img, 520, 560, 220, 70, 0.5)
    for dy, r0, alpha in ((0, 7, 1.0), (-16, 3.5, 0.8), (14, 3, 0.7)):  # main trail and two thinner, tapered
        ray(img, [(110, 470 + dy * 0.3), (330, 420 + dy * 0.7), (505, 390 + dy * 0.15)], 0.0, r0, opacity=alpha)
    put(img, cell(S, 4, 4), 515, 390, 300)  # the impact star, held
    put(img, cell(R, 2, 4), 512, 392, 120, 200)  # a ring standing on the target face
    rng = np.random.default_rng(3)
    for _ in range(9):
        put(img, glint, 515 + rng.uniform(-110, 40), 390 + rng.uniform(-110, 110), rng.uniform(14, 30), tint=PALE)
    put(img, cell(S, 12, 4), 110, 470, 70)  # what is left at the hand
    return img


def pose_b(night, S, R, beam_img, glint):
    img = panel(night)
    if night:
        glow(img, 330, 560, 330, 80, 0.45)
    hand = (90, 430)
    for k in range(8):  # converging rays: they start out and close on the hand
        a = math.radians(-160 + k * 40 + 10)
        start = (hand[0] + math.cos(a) * 120, hand[1] + math.sin(a) * 120)
        ray(img, [start, ((start[0] + hand[0]) / 2, (start[1] + hand[1]) / 2 - 6), hand], 2.4, 0.4, opacity=0.8)
    length, width = 470, 56
    strip = d.resize(beam_img, length, width)
    d.over(img, strip, hand[0] + 30, hand[1] - width // 2, emission=0.4)
    for phase, amplitude in ((0.0, 40), (math.pi, 34)):  # two refraction arcs winding around it
        pts = [(hand[0] + 30 + t * length, hand[1] + amplitude * math.sin(t * 9 + phase) * (1 - t * 0.6)) for t in np.linspace(0, 1, 40)]
        ray(img, pts, 2.2, 0.5, opacity=0.75)
    for x in (230, 380):  # rings around the beam, seen from the side
        put(img, cell(R, 4, 4), x, hand[1], 50, 120)
    put(img, cell(R, 1, 4), hand[0] + 30, hand[1], 70, 150)  # the opening at the hand
    end = (hand[0] + 30 + length, hand[1])
    put(img, cell(S, 4, 4), end[0], end[1], 220)
    for a in (-150, -120, 140, 165, -170):  # directional impact: rays thrown back from the surface
        rad = math.radians(a)
        ray(img, [end, (end[0] + math.cos(rad) * 120, end[1] + math.sin(rad) * 120)], 4, 0.0, opacity=0.9)
    rng = np.random.default_rng(5)
    for _ in range(8):
        put(img, glint, end[0] + rng.uniform(-120, 10), end[1] + rng.uniform(-90, 90), rng.uniform(12, 26), tint=PALE)
    return img


def pose_c(night, S, R, ray_img, glint):
    img = panel(night)
    centre = (320, 500)
    if night:
        glow(img, centre[0], centre[1], 300, 90, 0.6)
    put(img, cell(R, 2, 4), centre[0], centre[1], 560, 140)  # the wave on the floor
    put(img, cell(R, 6, 4), centre[0], centre[1], 330, 84, opacity=0.8)  # the second, inner and later
    rng = np.random.default_rng(7)
    for k in range(12):  # divergent rays, long and short, never a full circle of equal spikes
        a = math.radians(-180 + k * 15 + rng.uniform(-4, 4))
        length = rng.uniform(140, 300) if k % 2 == 0 else rng.uniform(70, 150)
        tip = (centre[0] + math.cos(a) * length, centre[1] - 60 + math.sin(a) * length * 0.9)
        ray(img, [(centre[0], centre[1] - 60), tip], 6 if k % 2 == 0 else 3.5, 0.0)
    put(img, cell(S, 6, 4), centre[0], centre[1] - 60, 260)
    for _ in range(16):
        put(img, glint, centre[0] + rng.uniform(-240, 240), centre[1] - rng.uniform(20, 300), rng.uniform(12, 30), tint=PALE)
    return img


def main():
    os.makedirs(PUBLISH, exist_ok=True)
    os.makedirs(PREVIEW, exist_ok=True)
    star_sheet, ray_img, beam_img, ring_sheet = star(), ray_strip(), beam_strip(), ring()
    d.write_png(os.path.join(PUBLISH, "LightStar.png"), star_sheet)
    d.write_png(os.path.join(PUBLISH, "LightRay.png"), ray_img)
    d.write_png(os.path.join(PUBLISH, "LightBeam.png"), beam_img)
    d.write_png(os.path.join(PUBLISH, "LightRing.png"), ring_sheet)
    glint = d.read_png(os.path.join(REPO, "assets", "Ice", "v1", "publish", "IceGlint.png")) if hasattr(d, "read_png") else None
    if glint is None:
        import bpy  # the reused IceGlint, read through Blender
        image = bpy.data.images.load(os.path.join(REPO, "assets", "Ice", "v1", "publish", "IceGlint.png"))
        gw, gh = image.size
        glint = np.array(image.pixels[:], dtype=float).reshape(gh, gw, 4)[::-1].copy()

    # board: every drawing on light and on dark
    board = np.full((760, 1700, 3), 0.86)
    board[380:] = 0.12
    for k in range(8):
        for top in (10, 390):
            d.over(board, d.resize(cell(star_sheet, k * 2, 4), 150), 10 + k * 155, top, emission=0.4)
            d.over(board, d.resize(cell(ring_sheet, k * 2, 4), 110), 10 + k * 155, top + 160, emission=0.4)
    for top in (10, 390):
        d.over(board, d.resize(ray_img, 380, 48), 1260, top + 20, emission=0.4)
        d.over(board, d.resize(beam_img, 420, 104), 1250, top + 100, emission=0.4)
        for k in range(4):
            d.over(board, d.resize(glint, 40), 1270 + k * 60, top + 240, tint=PALE, emission=0.4)
    d.write_png(os.path.join(PREVIEW, "textures.png"), board)

    for name, pose in (("A_projectile", pose_a), ("B_beam", pose_b), ("C_expansion", pose_c)):
        image = np.concatenate([pose(False, star_sheet, ring_sheet, beam_img if name == "B_beam" else ray_img, glint),
                                pose(True, star_sheet, ring_sheet, beam_img if name == "B_beam" else ray_img, glint)], axis=1)
        d.write_png(os.path.join(PREVIEW, f"{name}.png"), np.clip(image, 0, 1))

    manifest = {
        "library": "Light",
        "version": "study-v1",
        "source": "assets/Light/generate.py (procedural, original); art: docs/art-production/light/STUDY_V1.md",
        "tones": {"white": WHITE, "pale": PALE, "gold": GOLD, "amber": AMBER},
        "textures": {
            "LightStar": {"file": "LightStar.png", "size": [1024, 1024], "use": "concentration point, impact star, flashes (ParticleEmitter, FacingCamera, no rotation)",
                          "mode": "Grid4x4 OneShot over the lifetime (8 drawings on 2s): opens, holds, closes by thinning; colours baked, Color white"},
            "LightRay": {"file": "LightRay.png", "size": [512, 64], "use": "rays, trails, refraction arcs (WindRibbon Beams, tapered by their widths)", "mode": "Beam Wrap; colours baked"},
            "LightBeam": {"file": "LightBeam.png", "size": [512, 128], "use": "body of the continuous beam (Beam Wrap, TextureSpeed: the core nodes travel)",
                          "mode": "Beam Wrap, seamless along U; colours baked"},
            "LightRing": {"file": "LightRing.png", "size": [1024, 1024], "use": "expansion waves, the opening at the hand, rings along the beam (ParticleEmitter; flat = VelocityPerpendicular)",
                          "mode": "Grid4x4 OneShot (8 drawings on 2s): thin ring, inner refraction line, breaks into 4 arcs; colours baked"},
        },
        "reused": {"IceGlint": "small four-point sparkles (particles), tinted pale yellow"},
    }
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, indent=1)
    print("LIGHT OK")


main()
