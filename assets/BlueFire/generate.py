"""Blue Fire, study V1 (experimental): the 4 images to publish, their manifest, and the previews.
A visual variation of Fire (not a new element). Art: docs/art-production/bluefire/STUDY_V1.md.

Run:  D:/Apps/blender.exe --background --python assets/BlueFire/generate.py
Writes assets/BlueFire/publish/<Key>.png + manifest.json, assets/BlueFire/preview/*.png

Reuse, not regeneration: the masses are drawn by the Fireball V2 kit (mye_mass + fire_c / fire_c2: fused 3D
lobes, impostor views, cel heat, wrap bands) under a BLUE PROFILE of its own, entered for the duration of a
call like fire_c2.active() (none of those files changes). What differs from Fireball V2, on purpose:
  - shape: thinner lobes, longer and sharper tongues, deeper torn notches, colder tongues biting into the hot
    face; a harder squeeze between "compress" and "stretch" (concentration, then release);
  - value order inverted: the CORE is white-blue (the hottest inside), the body azure, the hot face pale
    cyan, a deep-blue edge outside (it holds against the light floor); no yellow, no black;
  - rhythm: the flight loop is drawn to play on 1s (24 per second), twice V2's 12;
  - dissipation: the masses cool to a dark navy body with a bright cyan rim, torn open by holes (a dark
    silhouette with a glowing outline, FS-10), never into grey smoke.
"""
import contextlib
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
FIRE = os.path.join(REPO, "assets", "VfxLibrary", "prototypes", "fire")
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
sys.path.insert(0, FIRE)
import mye_draw as d  # noqa: E402
import mye_mass as m  # noqa: E402
import fire_c as fc  # noqa: E402
import fire_c2 as f2  # noqa: E402

PUBLISH = os.path.join(HERE, "publish")
PREVIEW = os.path.join(HERE, "preview")

# Tones (flat). HOT = compressed / concentrated; FLAME = the travelling mass; COOL = dissipating.
HOT = {"body": (150, 228, 255), "halo": (28, 86, 214), "hot": (236, 252, 255), "shade": (70, 166, 255), "streak": (64, 150, 250),
       "core": (255, 255, 255), "band": (240, 255, 255), "fragment": (205, 246, 255), "ember": (100, 196, 255)}
FLAME = {"body": (36, 138, 255), "halo": (16, 46, 168), "hot": (158, 234, 255), "shade": (22, 82, 208), "streak": (26, 98, 228),
         "core": (236, 252, 255), "band": (206, 246, 255), "fragment": (170, 238, 255), "ember": (58, 166, 255)}
COOL = {"body": (30, 46, 128), "halo": (88, 206, 255), "hot": (54, 112, 214), "shade": (22, 32, 100), "streak": (36, 64, 160),
        "core": (120, 196, 255), "band": (104, 204, 255), "fragment": (110, 214, 255), "ember": (56, 140, 240)}

BLUE = {
    "LOBE_RADIUS": 0.27,  # thinner than V2 (0.37): concentrated, not a ball
    "JAG_AMOUNT": 0.085,  # V2 0.032: deep torn notches, sharp irregular tongues
    "CONNECT_TOUCH": 0.86,
    "HEAT": {"above": 0.06, "wobble": 0.24, "tear": 0.14, "grain": (1.0, 0.3, 1.0)},  # cold tongues bite the hot face
    "SHADE": {"wobble": 0.14, "tear": 0.16, "grain": (1.0, 0.35, 1.0)},
    "CORE_SCALE": 1.25,
    "ROLE": {  # a harder squeeze and a longer release than V2
        "compress": dict(length=0.62, head=(0.5, 0.26), front=(1.2, 1.05), core=(0.18, 0.1), split=0.0, bend=0.03),
        "stretch": dict(length=1.7, head=(0.34, 0.46), front=(0.8, 0.66), core=(0.07, 0.32), split=0.0, bend=0.2),
        "rupture": dict(length=1.62, head=(0.33, 0.42), front=(0.85, 0.7), core=(0.07, 0.26), split=0.24, bend=0.3),
        "recover": dict(length=1.05, head=(0.44, 0.34), front=(1.0, 0.86), core=(0.12, 0.16), split=0.06, bend=0.12),
    },
}

FLIGHT_ROWS = [0, 45, 90, 135, 180]
FLIGHT_CELL = 128
FLIGHT_WINDOW = (-2.0, 2.0, -2.0, 2.0)  # centred on the head: the sprite turns around its own centre
FLIGHT_STUDS = 4.6  # one cell in the world: the head is about 1.4 studs (V2: 8.8 / 3)
SHEET_CELL = 256
TONGUE_WINDOW = (-1.3, 1.3, -0.7, 1.9)
BURST_WINDOW = (-2.1, 2.1, -1.2, 3.0)
# The eruption: three masses fused into one silhouette (centre, left, right), offsets in lobe units.
BURST_MASSES = ((0.0, 0.0, 0.0, 1.0, 21), (-0.62, -0.18, 0.15, 0.72, 22), (0.58, -0.26, -0.1, 0.66, 23))


@contextlib.contextmanager
def blue():
    """fire_c with fire_c2's profile, then the blue profile on top (restored after the call)."""
    with f2.active():
        saved = {name: getattr(fc, name) for name in BLUE}
        try:
            for name, value in BLUE.items():
                setattr(fc, name, value)
            yield
        finally:
            for name, value in saved.items():
                setattr(fc, name, value)


def drawing(index, seed=0, scale=1.0, length=1.0, override=None, holes=0.0):
    with blue():
        out = fc.drawing(index, seed, length=length, override=override)
        out["bands"] = list(out["bands"]) + f2._wrap_bands(out, index % fc.LOOP)
    if holes > 0:  # cooling: the mass opens up from inside (lobes cut out of it)
        r = m.rng("blue holes", seed, index)
        body = out["body"]
        picks = r.choice(len(body), size=min(len(body), 5), replace=False)
        out["holes"] = [m.Lobe(body[k].centre + r.normal(0, 0.06, 3), body[k].short * holes, body[k].long * holes, body[k].axis) for k in picks]
    return m.transform(out, scale) if scale != 1.0 else out


def flight_atlas():
    """8x8 of 128: rows 0, 45, 90, 135, 180 (12 drawings each, cell = row * 12 + drawing); 60-63 empty."""
    cells = []
    for angle in FLIGHT_ROWS:
        for k in range(12):
            dr = drawing(k, seed=3)
            dr["halo"] = 0.03
            cells.append(m.render(dr, angle=angle, size=FLIGHT_CELL, palette=FLAME, window=FLIGHT_WINDOW, seed=3))
    while len(cells) < 64:
        cells.append(np.zeros((FLIGHT_CELL, FLIGHT_CELL, 4)))
    return d.sheet(cells, 8), cells


def tongue_sheet():
    """4x4 of 256, OneShot over a particle's life: born small and white-hot (0-2), licks and tears (3-11),
    cools and opens up (12-15). Tongues point to the top of the cell (= along the particle's velocity)."""
    cells = []
    for k in range(3):
        dr = drawing(k, seed=11, scale=0.45 + 0.2 * k, length=0.55 + 0.2 * k)
        cells.append(m.render(dr, angle=90, size=SHEET_CELL, palette=m.mix(HOT, FLAME, k / 3), window=TONGUE_WINDOW, seed=11))
    for k in range(3, 12):
        dr = drawing(k, seed=11, length=1.15)
        cells.append(m.render(dr, angle=90, size=SHEET_CELL, palette=FLAME, window=TONGUE_WINDOW, seed=11))
    for j in range(4):
        dr = drawing(12 + j, seed=11, scale=1.0 - 0.1 * j, length=1.25, holes=0.6 + 0.35 * j)
        cells.append(m.render(dr, angle=90, size=SHEET_CELL, palette=m.mix(FLAME, COOL, (j + 1) / 4), window=TONGUE_WINDOW, seed=11))
    return d.sheet(cells, 4), cells


def merge(parts):
    """Several drawings as one mass (their lobes fuse in mye_mass): the eruption is a few big masses."""
    out = dict(parts[0])
    for key in ("body", "core", "bands", "fragments", "holes"):
        out[key] = [item for part in parts for item in part.get(key, [])]
    out["heat"] = dict(parts[0]["heat"], directions=[v for part in parts for v in part["heat"]["directions"]])
    return out


def burst_sheet():
    """4x4 of 256, OneShot: squeezed white-hot (0-1), three masses expand (2-4), tongues tear outward and up
    (5-8), the masses cool and open up (9-12), a dark navy rim with a cyan outline breaking apart (13-15)."""
    plan = [  # scale, length, palette (a, b, t), holes, override role
        (0.34, 0.3, (HOT, HOT, 0), 0, "compress"), (0.52, 0.4, (HOT, HOT, 0), 0, "compress"),
        (0.78, 0.6, (HOT, FLAME, 0.4), 0, "recover"), (0.95, 0.85, (HOT, FLAME, 0.8), 0, None), (1.05, 1.0, (FLAME, FLAME, 0), 0, None),
        (1.1, 1.2, (FLAME, FLAME, 0), 0, None), (1.14, 1.35, (FLAME, FLAME, 0), 0, None), (1.16, 1.45, (FLAME, FLAME, 0), 0.25, None), (1.18, 1.5, (FLAME, COOL, 0.2), 0.4, None),
        (1.2, 1.5, (FLAME, COOL, 0.4), 0.55, None), (1.2, 1.5, (FLAME, COOL, 0.6), 0.7, None), (1.2, 1.5, (FLAME, COOL, 0.8), 0.8, None), (1.2, 1.5, (COOL, COOL, 0), 0.9, None),
        (1.2, 1.45, (COOL, COOL, 0), 1.0, None), (1.18, 1.4, (COOL, COOL, 0), 1.1, None), (1.15, 1.35, (COOL, COOL, 0), 1.2, None),
    ]
    cells = []
    for k, (scale, length, (a, b, t), holes, role) in enumerate(plan):
        override = dict(BLUE["ROLE"][role]) if role else None
        spread = min(1.0, k / 4)  # the side masses come out of the centre as it expands
        parts = []
        for x, y, z, size, seed in BURST_MASSES:
            dr = drawing(k + seed, seed=seed, scale=scale * (size if seed != 21 else 1.0), length=length, override=override, holes=holes)
            parts.append(m.transform(dr, 1.0, (x * spread * scale, y * spread * scale, z * spread)))
        cells.append(m.render(merge(parts), angle=90, size=SHEET_CELL, palette=m.mix(a, b, t), window=BURST_WINDOW, seed=21))
    return d.sheet(cells, 4), cells


def trail_strip(width=512, height=128):
    """A combustion trail for a Trail in Stretch (U = 0 at the newest end): a sharp root, a long taper with a
    torn edge (deep notches, not V2's smooth one), a white-cyan core running a third of the way, azure body
    cooling to deep blue, two tears near the old end (it burns out, never dotted)."""
    X, Y = np.meshgrid((np.arange(width) + 0.5) / width, (np.arange(height) + 0.5) / height)
    u = X
    half = 0.4 * np.clip(u / 0.14, 0, 1) ** 0.8 * (1 - 0.86 * np.clip((u - 0.14) / 0.86, 0, 1) ** 0.75)
    centre = 0.5 + 0.06 * np.sin(2 * math.pi * (1.4 * u + 0.15)) * np.clip(u * 3, 0, 1)
    notch = 0.055 * np.abs(np.sin(2 * math.pi * 6.3 * u + 0.6) * np.sin(2 * math.pi * 2.1 * u + 1.9)) ** 2 + 0.03 * np.abs(np.sin(2 * math.pi * 17.7 * u + 0.3)) ** 6
    distance = np.abs(Y - centre)
    edge = half - notch * np.clip(u * 4, 0, 1)
    alpha = np.clip((edge - distance) * height * 0.7, 0, 1)
    gaps = ((u > 0.72) & (u < 0.745)) | ((u > 0.86) & (u < 0.895)) | (u > 0.975)
    alpha = alpha * (~gaps)
    hot = np.clip((half * 0.3 * np.clip(1 - u / 0.3, 0, 1) ** 0.6 - distance) * height * 0.7, 0, 1)
    rim = np.clip((distance - (edge - 0.035)) * height * 0.7, 0, 1) * (u > 0.1)
    flame, cool = np.array(FLAME["body"]) / 255, np.array(FLAME["shade"]) / 255
    deep, white = np.array(FLAME["halo"]) / 255, np.array(FLAME["core"]) / 255
    base = flame * (1 - m.ramp(0.35, 0.8, u))[..., None] + cool * m.ramp(0.35, 0.8, u)[..., None]
    base = base * (1 - rim[..., None]) + deep * rim[..., None]
    rgb = base * (1 - hot[..., None]) + white * hot[..., None]
    return np.dstack([rgb, alpha])


# ------------------------------------------------------------------------------------------- previews
W, H, HORIZON = 640, 720, 330


def panel(night):
    img = np.zeros((H, W, 3))
    sky, floor = ((0.08, 0.09, 0.14), (0.14, 0.14, 0.17)) if night else ((0.80, 0.83, 0.87), (0.80, 0.76, 0.70))
    img[:HORIZON] = sky
    img[HORIZON:] = floor
    return img


def put(img, frame, x, y, w, rotation=0.0, emission=0.15, opacity=1.0):
    d.over(img, d.resize(frame, int(w), int(w), rotation), int(x - w / 2), int(y - w / 2), opacity=opacity, emission=emission)


def glow(img, x, y, rx, ry, strength):
    """Residual light on the floor (one PointLight): cold, wide, weak."""
    PY, PX = np.mgrid[0:H, 0:W]
    fall = np.clip(1 - ((PX - x) / rx) ** 2 - ((PY - y) / ry) ** 2, 0, 1) ** 2
    img += fall[..., None] * np.array((0.2, 0.45, 0.9)) * strength


def pose_a(night, flight, trail, burst):
    img = panel(night)
    strip = d.resize(trail[:, ::-1], 330, 56)  # root (U = 0) at the head, on the right
    d.over(img, strip, 150, 452, emission=0.15)
    d.over(img, d.resize(trail[:, ::-1], 220, 34), 230, 440, opacity=0.8, emission=0.15)  # the second, thinner trail
    put(img, flight[2 * 12 + 4], 480, 478, 110, rotation=math.radians(-90))  # side row: the trail (cell up) to the left
    put(img, burst[5], 600, 470, 190, rotation=math.radians(90))  # directional impact on a wall: the flow back to the left
    if night:
        glow(img, 590, 560, 150, 55, 0.35)
    return img


def pose_b(night, tongue):
    img = panel(night)
    rng = np.random.default_rng(4)
    for k in range(9):  # overlapping masses along the stream, older (cooler, larger) further out
        s = k / 8
        x, y = 110 + 470 * s, 470 - 120 * s + rng.uniform(-14, 14)
        cell = tongue[min(15, 3 + int(s * 12))]
        put(img, cell, x, y, 90 + 170 * s, rotation=math.radians(-62 + rng.uniform(-12, 12)))
    if night:
        glow(img, 420, 560, 220, 70, 0.3)
    return img


def pose_c(night, tongue, burst):
    img = panel(night)
    put(img, burst[6], 320, 380, 430)
    for k, (x, dx) in enumerate(((190, -10), (440, 12), (260, -4), (380, 6))):
        put(img, tongue[5 + 2 * k], x + dx, 330 - 30 * (k % 2), 150, rotation=math.radians(dx))
    if night:
        glow(img, 320, 600, 240, 80, 0.4)
    return img


def main():
    os.makedirs(PUBLISH, exist_ok=True)
    os.makedirs(PREVIEW, exist_ok=True)
    atlas, flight = flight_atlas()
    tongue_img, tongue = tongue_sheet()
    burst_img, burst = burst_sheet()
    trail = trail_strip()
    d.write_png(os.path.join(PUBLISH, "BlueFireFlight.png"), atlas)
    d.write_png(os.path.join(PUBLISH, "BlueFireTongue.png"), tongue_img)
    d.write_png(os.path.join(PUBLISH, "BlueFireBurst.png"), burst_img)
    d.write_png(os.path.join(PUBLISH, "BlueFireTrail.png"), trail)

    board = np.full((900, 1600, 3), 0.84)
    board[450:] = 0.12
    for top in (10, 460):
        for k in range(8):
            d.over(board, d.resize(flight[2 * 12 + k], 100), 10 + k * 100, top, emission=0.15)
            d.over(board, d.resize(flight[0 * 12 + k], 100), 10 + k * 100, top + 105, emission=0.15)
            d.over(board, d.resize(tongue[k * 2], 190), 820 + (k % 4) * 190, top + (k // 4) * 200, emission=0.15)
        for k in range(8):
            d.over(board, d.resize(burst[k * 2], 100), 10 + k * 100, top + 215, emission=0.15)
        d.over(board, d.resize(trail, 780, 120), 10, top + 320, emission=0.15)
    d.write_png(os.path.join(PREVIEW, "textures.png"), board)
    for name, left, right in (
        ("A_projectile", pose_a(False, flight, trail, burst), pose_a(True, flight, trail, burst)),
        ("B_stream", pose_b(False, tongue), pose_b(True, tongue)),
        ("C_eruption", pose_c(False, tongue, burst), pose_c(True, tongue, burst)),
    ):
        d.write_png(os.path.join(PREVIEW, f"{name}.png"), np.clip(np.concatenate([left, right], axis=1), 0, 1))

    manifest = {
        "library": "BlueFire",
        "version": "study-v1",
        "element": "Fire (visual variation, not a new element)",
        "source": "assets/BlueFire/generate.py: the Fireball V2 mass kit (mye_mass, fire_c, fire_c2) under a blue profile; art: docs/art-production/bluefire/STUDY_V1.md",
        "tones": {"hot": HOT, "flame": FLAME, "cool": COOL},
        "textures": {
            "BlueFireFlight": {"file": "BlueFireFlight.png", "size": [1024, 1024], "use": "body of the projectile (Vfx/Impostor, Packed 8x8 of 128)",
                               "rows": FLIGHT_ROWS, "cellsPerAngle": 12, "cell": "row * 12 + drawing; 60-63 empty", "fps": 24, "holds": "1 (on 1s)",
                               "sizeStuds": FLIGHT_STUDS, "anchor": [0.5, 0.5], "up": "the trail (sprite turned to it)"},
            "BlueFireTongue": {"file": "BlueFireTongue.png", "size": [1024, 1024], "use": "stream masses, rising tongues, residual combustion (ParticleEmitter)",
                               "mode": "Grid4x4 OneShot over the lifetime: born 0-2, licks 3-11, cools 12-15; tongues to the top of the cell (VelocityParallel = along the velocity)"},
            "BlueFireBurst": {"file": "BlueFireBurst.png", "size": [1024, 1024], "use": "impact (A), the eruption mass (C), the end of the stream (B)",
                              "mode": "Grid4x4 OneShot: squeeze 0-1, expansion 2-4, tearing 5-8, cooling 9-12, dark rim breaking 13-15; up = the flow (FacingCamera: world up; VelocityParallel: along the velocity)"},
            "BlueFireTrail": {"file": "BlueFireTrail.png", "size": [512, 128], "use": "combustion trails (Trail, TextureMode Stretch, FaceCamera); U = 0 at the newest end"},
        },
        "reused": {"EarthChips": "incandescent blue fragments (white/grey mask, tinted)", "EarthDust": "thin residual soot of the eruption (tinted deep blue-grey)"},
        "colours": "baked in every new image: Color stays white; LightEmission low (flat colour is the identity)",
    }
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, indent=1)
    print("BLUEFIRE OK")


main()
