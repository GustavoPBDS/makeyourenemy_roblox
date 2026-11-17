"""water2_art: drawings of the Water demonstrator, iteration 2 (artistic study, not an official skill).

What changed from iteration 1 (water_art.py, kept as it was), after the owner's review and a second look at
the references (docs/art-production/water/ITERATION_2.md):
  - the body of the current is ONE stretched image from head to tail (Trail TextureMode Stretch), not a short
    tile repeated along it: no visible repetition, a volumous head, swells that travel toward the head, dark
    masses of different sizes, reflections that follow the edges (so they bend with the strip), a tail that
    parts into strands ending in beads. Four drawings, swapped at 12/s (redrawn, not scrolled).
  - impacts are 3D sheets (strips) thrown along the surface and jets thrown up in the flow direction
    (Katara KA-13 frames, Yoshida p.102 and p.122-123), not a face-on flower.
  - films tear into IRREGULAR PIECES (Yoshida p.102 B-5, p.123 A-7) and small varied drops, not glossy beads.
  - foam is irregular masses with gaps, never a chain of equal balls.
  - puddles spread, retract and split into islands; ripples thin out. Nothing fades out by opacity alone.
Images are float RGBA, row 0 at the top. Strip textures: U along the image width (0 = head / root), V across.
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import water_art as wa  # noqa: E402  (helpers of iteration 1: _cover, _lay, over_rgba, polygon, _shift)

TAU = 2 * math.pi

# More value contrast than iteration 1: the dark side carries the read from the high gameplay camera.
WATER2 = {
    "deep": (0.04, 0.15, 0.36),
    "body": (0.11, 0.37, 0.67),
    "film": (0.47, 0.75, 0.90),
    "rim": (0.89, 0.97, 1.00),
    "foam": (0.96, 0.985, 1.00),
    "foam_shadow": (0.62, 0.80, 0.92),
}
# Healing: soft cyan / turquoise, same grammar, lighter and more see-through; `glint` = controlled light.
HEAL2 = {
    "deep": (0.07, 0.36, 0.45),
    "body": (0.16, 0.60, 0.67),
    "film": (0.55, 0.89, 0.88),
    "rim": (0.88, 1.00, 0.97),
    "foam": (0.96, 1.00, 0.99),
    "foam_shadow": (0.66, 0.89, 0.88),
    "glint": (1.00, 1.00, 0.97),
}

cover, lay, over = wa._cover, wa._lay, wa.over_rgba


def _smooth(a, b, x):
    return d.smoothstep(a, b, x)


def _uv(width, height):
    return np.meshgrid((np.arange(width) + 0.5) / width, (np.arange(height) + 0.5) / height)


def _streak(U, V, ua, length, centre_fn, half_px, H):
    """A highlight that runs along the flow between ua and ua+length, its centre line given by a function of
    U (so it follows the edges and bends with the strip), tapering at both ends. Returns a coverage mask."""
    t = (U - ua) / max(length, 1e-6)
    on = (t > 0) & (t < 1)
    tt = np.clip(t, 0, 1)
    half = half_px * np.sin(math.pi * tt) ** 0.6
    return cover(np.abs(V - centre_fn(U)) * H - half) * on


# ---------------------------------------------------------------- body of the current (Stretch, 4 drawings)


def body_texture(pal=WATER2, phase=0, phases=4, seed=3, width=1024, height=192, strands=3, split=0.6, heavy=1.0):
    """The whole current, head (U = 0) to tail (U = 1). `phase` = which of the 4 drawings: swells and dark masses
    travel toward the head by one period over the cycle (loops), highlights are redrawn with a small jitter.
    heavy < 1 thins the dark masses (a fine current), > 1 adds weight."""
    rng = d.rng_for("body2", seed)
    U, V = _uv(width, height)
    H = height
    P = 0.21  # period of the travelling swells (in U)
    sh = (phase / phases) * P
    centre = 0.5 + 0.03 * np.sin(TAU * (1.1 * U + 0.3)) + 0.015 * np.sin(TAU * (2.7 * U + 0.8))
    head_cap = 0.44 * np.sqrt(np.clip((U - 0.008) / 0.075, 0, 1))
    env = 0.36 * (1 - U) ** 0.7 + 0.07 * np.exp(-((U - 0.09) / 0.05) ** 2)
    static = 1 + 0.10 * np.sin(TAU * (2.3 * U + 0.1)) + 0.06 * np.sin(TAU * (5.1 * U + 0.7))
    swell = (0.5 + 0.5 * np.cos(TAU * (U + sh) / P)) ** 2
    hw = np.minimum(head_cap, env * static * (1 + 0.16 * swell * (1 - U)))
    hw_main = hw * (1 - _smooth(split, split + 0.14, U))
    top, bot = centre - hw_main, centre + hw_main * 0.88
    dist = np.maximum(top - V, V - bot) * H
    dist = np.where(hw_main > 1e-4, dist, 1e9)
    # the tail parts into strands that thin to points and end in a couple of long beads
    hs0 = 0.36 * (1 - split) ** 0.7
    strand_masks = []
    offsets = np.linspace(-1, 1, strands) * 0.55 + rng.uniform(-0.12, 0.12, strands)
    for i in range(strands):
        tip = rng.uniform(0.84, 0.97)
        wid = rng.uniform(0.6, 1.0)
        t = np.clip((U - (split - 0.06)) / (tip - split + 0.06), 0, 1)
        wave = 0.035 * np.sin(TAU * (2.2 * U + rng.uniform(0, 1) + phase / phases)) * t
        c = centre + offsets[i] * hs0 * (t * t * (3 - 2 * t)) * 1.35 + wave
        h = hs0 * wid / strands * 1.6 * (1 - t) ** 0.8
        valid = (U > split - 0.06) & (U < tip)
        di = np.where(valid, (np.abs(V - c) - h) * H, 1e9)
        strand_masks.append((di, c, h))
        dist = np.minimum(dist, di)
        cend = 0.5 + 0.03 * math.sin(TAU * (1.1 * tip + 0.3)) + offsets[i] * hs0 * 1.35
        for j, gap in enumerate((0.022, 0.05)):
            if tip + gap < 0.995:
                bead = np.hypot((U - (tip + gap)) * width / (9 - 3 * j), (V - cend) * H / (3.2 - j)) - 1
                dist = np.minimum(dist, bead * 3)
    rough = d.noise([U * 24, V * 6], (24, 6), 2, seed) - 0.5
    dist = dist + rough * 2 * 3.0 * _smooth(0.45, 1.0, U)  # ragged edges only toward the tail
    inside = cover(dist)
    main = (hw_main > 1e-4) * cover(np.maximum(top - V, V - bot) * H)  # the undivided body only
    rgba = np.zeros((height, width, 4))
    rgba[..., :3] = pal["deep"]
    q = np.clip((V - top) / np.maximum(bot - top, 1e-6), 0, 1)
    lay(rgba, inside, pal["deep"], 0.93)
    body_line = 0.62 + 0.08 * np.sin(TAU * (1.7 * U + 0.2))
    lay(rgba, inside * cover((q - body_line) * (bot - top) * H), pal["body"], 0.88)
    # dark masses of different sizes travelling with the swells (more of them near the head)
    masses = np.full(U.shape, 1e9)
    for k in range(-1, int(1 / P) + 2):
        uk = k * P - sh + 0.07
        if not (0.14 < uk < split + 0.05):  # none in the head: a dark spot there reads as an eye
            continue
        hk = float(np.interp(uk, U[0], hw[0, :] if hw.ndim == 2 else hw))
        ck = float(np.interp(uk, U[0], centre[0]))
        vk = ck - hk * (0.25 + 0.30 * math.sin(TAU * 1.9 * uk + 0.4))  # inside the lit body, at varied depths
        rx = (0.03 + 0.06 * (1 - uk)) * width * heavy
        ry = hk * H * (0.30 + 0.18 * math.sin(TAU * 2.6 * uk)) * heavy
        e1 = np.hypot((U - uk) * width / max(rx, 1), (V - vk) * H / max(ry, 1)) - 1
        e2 = np.hypot((U - uk - rx / width * 0.7) * width / max(rx * 0.55, 1), (V - vk + ry / H * 0.35) * H / max(ry * 0.6, 1)) - 1
        masses = np.minimum(masses, np.minimum(e1, e2) * min(rx, ry))
    lay(rgba, main * cover(masses), pal["deep"], 0.85)
    # thin film along the lit edge, thicker on the swells, lighter all over the tail
    film_px = hw * H * (0.40 + 0.2 * np.sin(TAU * (2.1 * U + 0.5)))
    lay(rgba, main * cover((V - top) * H - film_px), pal["film"], 0.80)
    for di, c, h in strand_masks:  # only where they leave the body (their start is hidden inside it)
        lay(rgba, cover(di) * (1 - main), pal["film"], 0.8)
        lay(rgba, cover(di) * (1 - main) * cover((np.abs(V - c) - 0.3 * h) * H), pal["body"], 0.85)
    # rim: thicker where the body swells; a broken reflected line on the shadow edge
    rim_px = 1.7 + 2.4 * swell * (1 - U)  # iteration 2b: thicker, so the silhouette holds on a dark floor
    lay(rgba, main * cover((V - top) * H - rim_px), pal["rim"], 1.0)
    broken = np.sin(TAU * (3.3 * U + 0.4)) > 0.35
    lay(rgba, main * cover((bot - V) * H - 1.6) * broken, pal["rim"], 0.85)
    # highlights: few, of different lengths and widths, crowded near the head, none in some stretches; each one
    # drifts across the body (from the lit edge toward the middle) so they never form parallel bands
    prng = d.rng_for("body2-streaks", seed, phase)
    for k in range(7):
        ua = float(rng.beta(1.4, 3.2)) * 0.75 + prng.uniform(-0.008, 0.008)
        length = rng.uniform(0.05, 0.28) * (1.25 - ua)
        f0, f1 = rng.uniform(0.06, 0.25), rng.uniform(0.2, 0.55)
        thick = rng.uniform(0.8, 2.6)
        ua = ua - sh * 0.5  # rides toward the head with the swells (boils back at the loop, like redrawn anime water)

        def line(Uq, ua=ua, length=length, f0=f0, f1=f1):
            f = f0 + (f1 - f0) * np.clip((Uq - ua) / length, 0, 1)
            return top + f * (bot - top)
        lay(rgba, main * _streak(U, V, ua, length, line, thick, H), pal["rim"], 1.0)
    # one lens of transmitted light (KA-13): a long soft light shape on the thick part, no outline (a ring of
    # outline in a row reads as bubbles or eyes)
    lens_line = (top + 0.45 * (bot - top)).mean(axis=0)
    uc = rng.uniform(0.2, 0.4) - sh * 0.3
    vc = float(np.interp(uc, U[0], lens_line))
    rx, ry = rng.uniform(50, 80), float(np.interp(uc, U[0], hw[0])) * H * 0.18
    k_ = np.hypot((U - uc) * width / rx, (V - vc) * H / max(ry, 1)) + (d.noise([U * 30, V * 4], (30, 4), 1, seed + 9) - 0.5) * 0.5
    lay(rgba, main * cover((k_ - 1) * min(rx, ry)), pal["film"], 0.55)
    rgba[..., 3] = np.where(dist < 1e8, rgba[..., 3], 0)
    return rgba


def crest_texture(pal=WATER2, seed=5, width=1024, height=224):
    """Wave crest for the wide current (C): a sheet standing on the current, U head -> tail, V top -> bottom.
    The crest lowers toward the tail; foam rides it in irregular masses, dense at the head, in patches further
    back, with gaps; streaks lean back from the bottom into the crest."""
    rng = d.rng_for("crest", seed)
    U, V = _uv(width, height)
    H = height
    crest = 0.12 + 0.55 * U ** 1.3 + 0.03 * np.sin(TAU * (3.2 * U + 0.4)) + 0.015 * np.sin(TAU * (9 * U))
    inside = cover((crest - V) * H)
    rgba = np.zeros((height, width, 4))
    rgba[..., :3] = pal["foam"]
    lay(rgba, inside, pal["deep"], 0.9)
    n_mass = d.noise([U * 5, V * 2], (5, 2), 2, seed + 3)  # thick and thin stretches, not parallel bands
    lay(rgba, inside * cover((V - (0.62 + 0.30 * n_mass + 0.04 * np.sin(TAU * 2.2 * U))) * H), pal["body"], 0.86)
    lay(rgba, inside * cover((V - (crest + 0.06 + 0.22 * d.noise([U * 7], (7,), 2, seed + 4))) * H), pal["film"], 0.75)
    for k in range(7):
        ua, length = rng.uniform(0, 0.8), rng.uniform(0.06, 0.25)
        lean = rng.uniform(0.03, 0.08)
        top, bottom = rng.uniform(0.0, 0.25), rng.uniform(0.55, 0.85)
        t = np.clip((V - top) / (bottom - top), 0, 1)
        cline = ua + lean * t
        mask = cover(np.abs(U - cline) * width - 1.2 * np.sin(math.pi * t)) * (V > crest + 0.05) * (V < bottom) * (U < ua + length)
        lay(rgba, inside * mask, pal["rim"], 1.0)
    # foam riding the crest: one band whose depth follows a slow noise (thick at the head, patches and empty
    # stretches further back), a ragged lower edge that drags streaks down, torn bits thrown above the crest
    n_slow = d.noise([U * 6], (6,), 2, seed + 1)
    depth = (0.20 * (1 - U) ** 1.5 + 0.10 * np.clip(n_slow - 0.45, 0, 1) * 4) * _smooth(0.33 + 0.25 * U, 0.45 + 0.25 * U, n_slow)
    n_edge = d.noise([U * 48, V * 6], (48, 6), 2, seed + 2) - 0.5
    below = (V - crest) / np.maximum(depth, 1e-4)
    foam = np.maximum(-(V - crest) * H - 4, (below - 1 - n_edge * 1.4) * depth * H)
    foam = np.where(depth > 0.01, foam, 1e9)
    bits = []
    for k in range(9):
        u = float(rng.beta(1.2, 2.5))
        vc = 0.12 + 0.55 * u ** 1.3 - rng.uniform(0.03, 0.10)
        r = rng.uniform(2, 6) * (1.2 - u)
        bits.append((np.hypot((U - u) * width / (r * rng.uniform(1.5, 3)), (V - vc) * H / r) - 1) * r)
    foam = np.minimum(foam, np.min(bits, axis=0))
    lay(rgba, cover(foam), pal["foam_shadow"], 1.0)
    lay(rgba, cover(foam + 2.5) * cover((V - crest) * H - depth * H * 0.5), pal["foam"], 1.0)
    rgba[..., 3] = np.maximum(rgba[..., 3] * (inside > 0), cover(foam))
    return rgba


# ---------------------------------------------------------------- impact sheets (strips thrown along the surface)


def tongue_texture(pal=WATER2, stage=0, seed=7, width=512, height=160):
    """A sheet thrown out of the contact point, U = 0 at the root (thick, dark) to 1 at the torn tip (thin,
    light). stage 0 intact, 1 opening irregular holes, 2 torn into pieces (Yoshida p.102 B-5)."""
    rng = d.rng_for("tongue", seed)
    U, V = _uv(width, height)
    H = height
    centre = 0.5 + 0.06 * np.sin(TAU * (0.8 * U + 0.2))
    hw = (0.26 + 0.20 * np.sin(math.pi * np.clip(U / 0.85, 0, 1)) ** 0.8) * (1 - _smooth(0.8, 1.0, U) * 0.85)
    top, bot = centre - hw, centre + hw * 0.92
    rough = (d.noise([U * 18, V * 5], (18, 5), 2, seed) - 0.5) * 2
    dist = np.maximum(top - V, V - bot) * H + rough * (2 + 10 * _smooth(0.6, 1.0, U))
    dist = np.maximum(dist, (U - 0.985) * width)
    # torn hooks at the tip: two or three small lobes past the end
    for k in range(3):
        uc, vc = rng.uniform(0.9, 0.99), 0.5 + rng.uniform(-0.3, 0.3)
        hook = np.hypot((U - uc) * width / rng.uniform(10, 18), (V - vc) * H / rng.uniform(4, 8)) - 1
        dist = np.minimum(dist, hook * 6)
    if stage >= 1:
        hrng = d.rng_for("tongue-holes", seed)
        for k in range(4 if stage == 1 else 6):
            uc, vc = hrng.uniform(0.35, 0.85), 0.5 + hrng.uniform(-0.18, 0.18)
            r = hrng.uniform(4, 9) * (1.0 if stage == 1 else 1.6)
            bend = hrng.uniform(-0.04, 0.04)
            hole = np.hypot((U - uc) * width / (r * 3.6), (V - vc - bend * np.sin((U - uc) * 40)) * H / (r * 0.7)) - 1
            hole = hole + rough * 0.25
            dist = np.maximum(dist, -hole * r)
    if stage >= 2:  # cut across at two places: the sheet parts into pieces
        for uc in (rng.uniform(0.45, 0.55), rng.uniform(0.7, 0.78)):
            gap = np.abs(U - uc - 0.02 * np.sin(TAU * 3 * V)) * width - 7
            dist = np.maximum(dist, -gap)
    inside = cover(dist)
    rgba = np.zeros((height, width, 4))
    rgba[..., :3] = pal["film"]
    lay(rgba, inside, pal["film"], 0.80)
    lay(rgba, inside * cover((U - (0.42 + 0.06 * np.sin(TAU * 2 * V) + 0.10 * (rough + 1) * 0.5)) * width), pal["body"], 0.9)
    lay(rgba, inside * cover((U - (0.05 + 0.04 * np.sin(TAU * (1.5 * V + 0.3)) + 0.03 * rough)) * width), pal["deep"], 0.92)
    lay(rgba, inside * cover((V - top) * H - (1.0 + 1.5 * (1 - U))), pal["rim"], 1.0)
    for k in range(2):  # iteration 2b: few short streaks; many long parallel ones read as a feather
        ua, length, f = rng.uniform(0.1, 0.45), rng.uniform(0.08, 0.2), rng.uniform(0.2, 0.7)
        mask = _streak(U, V, ua, length, lambda _u, f=f: top + f * (bot - top), rng.uniform(0.8, 1.6), H)
        lay(rgba, inside * mask, pal["rim"], 1.0)
    if stage <= 1:  # foam masses only on part of the torn edge
        frng = d.rng_for("tongue-foam", seed)
        shapes = [np.hypot((U - uc) * width / (r * 1.6), (V - vc) * H / r) - 1 for uc, vc, r in
                  [(frng.uniform(0.8, 0.97), 0.5 + frng.uniform(-0.35, 0.35), frng.uniform(4, 9)) for _ in range(5)]]
        foam = np.min(shapes, axis=0) * 5 + rough * 2
        lay(rgba, cover(foam) * inside, pal["foam_shadow"], 1.0)
        lay(rgba, cover(foam + 2.5) * inside, pal["foam"], 1.0)
    return rgba


# ---------------------------------------------------------------- floor splash: jets thrown up in the flow direction


def fan_drawing(p, pal=WATER2, seed=0, lean=0.35, size=256):
    """Floor splash seen from the side (vertical billboard). A few jets of film of different heights, widths and
    leans, unevenly spaced, thrown up in the direction of the flow that arrives (KA-13: the sheet that strikes
    the floor bursts up in ragged vertical fans), merged at the base into a low sheet. Their tops tear into
    irregular pieces that stretch while they rise and round off while they fall; the jets sink back and the
    base spreads (the puddle takes over). No central column, no row of equal points."""
    X, Y = d.grid(size, zoom=0.92)
    rng = d.rng_for("fan", seed)
    base = -0.82
    n = int(rng.integers(3, 5))
    xs = np.sort(rng.uniform(-0.45, 0.45, n))
    for i in range(1, n):  # uneven but not overlapping
        xs[i] = max(xs[i], xs[i - 1] + 0.12)
    heights = rng.uniform(0.4, 1.0, n)
    heights[int(rng.integers(n))] = 1.0
    widths = rng.uniform(0.08, 0.16, n)
    leans = lean + rng.uniform(-0.3, 0.3, n)
    bends = rng.uniform(-0.25, 0.25, n)
    rise = d.ease_out(min(p / 0.32, 1.0), 2)
    sink = float(np.clip((p - 0.30) / 0.70, 0, 1)) ** 0.8  # iteration 2b: collapse earlier, change every frame
    jets, cores, tips = [], [], []
    for x0, h0, w0, a, b in zip(xs, heights, widths, leans, bends):
        h = 1.25 * h0 * rise * (1 - 0.95 * sink)
        a = a + (0.9 * sink * (1 if x0 >= 0 else -1))  # the jets open out as they fall
        if h < 0.03:
            continue
        ts = np.linspace(0, 1, 10)
        path = np.stack([x0 + math.sin(a) * h * ts + b * h * ts ** 2, base + math.cos(a) * h * ts], axis=1)
        # a sheet that WIDENS as it rises (KA-13: narrow root, fanned top), then splits into 2-3 soft fingers
        # that bend apart and end in rounded bulbs (surface tension, Yoshida p.87) - never a sharp point
        jets.append(d.stroke(X, Y, path, w0 * 0.75, w0 * (1.25 - 0.5 * sink), taper=1.0))
        cores.append(d.stroke(X, Y, path[:6], w0 * 0.3, 0.004))
        tx, ty = path[-1]
        ang = math.atan2(path[-1][1] - path[-2][1], path[-1][0] - path[-2][0])
        nf = int(rng.integers(2, 4))
        fl = w0 * rng.uniform(1.6, 2.6) * rise * (1 - sink)
        for f in range(nf):
            spread_a = ang + (f - (nf - 1) / 2) * rng.uniform(0.35, 0.6) + rng.uniform(-0.1, 0.1)
            L = fl * rng.uniform(0.6, 1.2)
            ex, ey = tx + math.cos(spread_a) * L, ty + math.sin(spread_a) * L
            mx, my = tx + math.cos(spread_a - 0.25) * L * 0.5, ty + math.sin(spread_a - 0.25) * L * 0.5
            jets.append(d.stroke(X, Y, [(tx, ty), (mx, my), (ex, ey)], w0 * 0.55, w0 * 0.2, taper=1.0))
            bulb = w0 * rng.uniform(0.28, 0.42) * (1 - 0.5 * sink)
            jets.append(d.ellipse(X, Y, ex, ey, bulb * 1.2, bulb, spread_a))
            tips.append(((ex, ey), (math.cos(spread_a), math.sin(spread_a)), w0 * 0.5, h))
    spread = 0.5 + 0.6 * sink
    mound = d.ellipse(X, Y, (xs.mean() if len(xs) else 0) + 0.08 * lean, base + 0.01, spread, 0.08 * (1 - sink) + 0.02)
    shape = d.melt(jets + [mound], k=0.06) if jets else mound
    shape = d.wobble(X, Y, shape, 0.012, cells=9, seed=seed)
    if p > 0.28:  # the films open irregular holes as they thin
        hrng = d.rng_for("fan-holes", seed)
        for (tip, direction, w0, h) in tips:
            if hrng.random() < 0.3:  # not every jet: a slit along the jet, never a round hole
                t = hrng.uniform(0.5, 0.8)
                hx = tip[0] - direction[0] * h * (1 - t) * 0.7
                hy = base + (tip[1] - base) * t
                r = w0 * min(p - 0.28, 0.4) * hrng.uniform(1.0, 1.8)
                ang = math.atan2(direction[1], direction[0])
                shape = d.subtract(shape, d.ellipse(X, Y, hx, hy, r * 2.4, r * 0.7, ang))
    inner = d.inset(shape, 0.018)
    lower = np.maximum(inner, Y - (base + 0.16 + 0.05 * np.sin(X * 7 + seed)))
    floor = np.maximum(inner, Y - (base + 0.04 + 0.025 * np.sin(X * 11 + seed * 2)))
    core = d.clip(d.union(*cores), inner) if cores else np.ones_like(X)
    out = d.paint(X, [(shape, pal["rim"]), (inner, pal["film"], 0.80), (core, pal["body"], 0.9), (lower, pal["body"], 0.9),
                      (floor, pal["deep"], 0.9)])
    # flow lines along the jets (not on all of them)
    lines = []
    for (tip, direction, w0, h) in tips[::2]:
        ts = np.linspace(0.15, 0.85, 8)
        path = np.stack([tip[0] - direction[0] * h * (1 - ts) * 0.9 + w0 * 0.4, base + (tip[1] - base) * ts], axis=1)
        lines.append(d.stroke(X, Y, path, 0.007, 0.002))
    if lines:
        out = over(d.paint(X, [(d.clip(d.union(*lines), inner), pal["rim"])]), out)
    # foam masses on some tips (irregular, with gaps) and on the base
    frng = d.rng_for("fan-foam", seed, round(p * 8))
    foam_parts = []
    for (tip, direction, w0, h) in tips:  # torn white on one or two tips only, small, along the jet
        if frng.random() < 0.25 and sink < 0.5:
            foam_parts.append(foam_field(X, Y, tip[0] - direction[0] * 0.03, tip[1] - 0.03, w0 * 0.8 * (1 - sink), frng, holes=False))
    if sink < 0.7:  # a broken line of foam where the sheet meets the floor
        foam_parts.append(foam_field(X, Y, xs[0] - 0.02, base + 0.03, 0.05, frng, holes=False, flat=3.0))
    if foam_parts:
        out = over(paint_foam(X, d.union(*foam_parts), pal), out)
    # torn pieces leaving the tips: long while they rise, round while they fall
    if p > 0.25:
        pieces = []
        prng = d.rng_for("fan-pieces", seed)
        for (tip, direction, w0, h) in tips:
            for k in range(int(prng.integers(0, 3))):
                age = (p - 0.25) * prng.uniform(0.8, 1.2)
                vx, vy = direction[0] * prng.uniform(0.8, 1.6) + prng.uniform(-0.4, 0.4), direction[1] * prng.uniform(1.0, 2.2)
                g = 4.2
                x, y = tip[0] + vx * age, tip[1] + vy * age - g * age * age
                svy = vy - 2 * g * age
                speed = math.hypot(vx, svy)
                r = prng.uniform(0.012, 0.035) * (1 - 0.4 * sink)
                stretch = 1 + min(speed, 2.5) * 0.9 * (svy > 0)
                ang = math.atan2(svy, vx)
                if y > base:
                    pieces.append(piece_field(X, Y, x, y, r, stretch, ang, prng))
        if pieces:
            pf = d.union(*pieces)
            out = over(d.paint(X, [(pf, pal["body"]), (d.clip(pf, wa._shift(pf, 2)), pal["film"], 0.95)]), out)
    return d.border_fade(X, Y, out)


def piece_field(X, Y, x, y, r, stretch, angle, rng):
    """An irregular piece of torn film or a drop: two or three melted ellipses, long along its motion."""
    parts = [d.ellipse(X, Y, x, y, r * stretch, r, angle)]
    for _ in range(int(rng.integers(1, 3))):
        ox, oy = rng.uniform(-1, 1) * r * stretch * 0.7, rng.uniform(-1, 1) * r * 0.6
        c, s = math.cos(angle), math.sin(angle)
        parts.append(d.ellipse(X, Y, x + ox * c - oy * s, y + ox * s + oy * c, r * rng.uniform(0.4, 0.8) * stretch, r * rng.uniform(0.4, 0.7), angle + rng.uniform(-0.4, 0.4)))
    return d.melt(parts, 0.012)


def foam_field(X, Y, x, y, size, rng, holes=True, flat=1.0):
    """Irregular foam mass: a dense lump with ragged strands and torn bits around it (dense and empty zones),
    never a chain of equal balls. `flat` > 1 stretches it sideways (a line of foam). Holes are long slits."""
    lump = d.ellipse(X, Y, x, y, size * 0.6 * flat, size * 0.38, rng.uniform(-0.3, 0.3))
    parts = [lump]
    for _ in range(int(rng.integers(2, 5))):  # ragged strands leaving the lump
        a = rng.uniform(0, math.tau)
        L = size * rng.uniform(0.6, 1.3)
        parts.append(d.stroke(X, Y, [(x, y), (x + math.cos(a) * L * 0.5 * flat, y + math.sin(a) * L * 0.4), (x + math.cos(a + 0.4) * L * flat, y + math.sin(a + 0.4) * L * 0.6)],
                              size * rng.uniform(0.15, 0.3), size * 0.02, taper=1.3))
    shape = d.melt(parts, size * 0.15)
    for _ in range(int(rng.integers(1, 4))):  # torn bits off to one side, of very different sizes
        a = rng.uniform(0, math.tau)
        rr = size * rng.uniform(1.1, 1.6)
        shape = d.union(shape, d.ellipse(X, Y, x + math.cos(a) * rr * flat, y + math.sin(a) * rr * 0.6, size * rng.uniform(0.06, 0.2), size * rng.uniform(0.04, 0.12), a))
    if holes:
        for _ in range(int(rng.integers(0, 2))):
            shape = d.subtract(shape, d.ellipse(X, Y, x + rng.uniform(-0.3, 0.3) * size, y + rng.uniform(-0.15, 0.15) * size, size * 0.3, size * 0.05, rng.uniform(0, 3)))
    return d.wobble(X, Y, shape, size * 0.1, cells=13, seed=int(rng.integers(1000)))


def paint_foam(X, shape, pal):
    lit = d.clip(shape, wa._shift(shape, max(2, X.shape[0] // 96)))
    return d.paint(X, [(shape, pal["foam_shadow"]), (lit, pal["foam"])])


# ---------------------------------------------------------------- small sprites for particles


def drop2_sprite(pal=WATER2, kind="moving", seed=0, size=64):
    """Drops that are liquid, not emoji: no dark outline, no round shine. moving = long irregular body with a
    tail (turned along the velocity, head at +x); falling = rounded but uneven; film = a torn curved piece."""
    rng = d.rng_for("drop2", kind, seed)
    X, Y = d.grid(size, zoom=0.92)
    if kind == "moving":
        shape = d.melt([d.stroke(X, Y, [(0.45, rng.uniform(-0.05, 0.05)), (-0.1, rng.uniform(-0.1, 0.1)), (-0.85, rng.uniform(-0.15, 0.15))], 0.30, 0.03, taper=1.4),
                        d.ellipse(X, Y, -0.7, rng.uniform(-0.3, 0.3), 0.08, 0.06)], 0.04)
        streak = d.stroke(X, Y, [(0.3, 0.1), (-0.05, 0.08), (-0.45, 0.05)], 0.035, 0.005)
    elif kind == "falling":
        shape = d.melt([d.ellipse(X, Y, 0, 0, 0.5, 0.42, rng.uniform(0, 3)), d.ellipse(X, Y, rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 0.3, 0.28, 0)], 0.08)
        shape = d.wobble(X, Y, shape, 0.04, cells=5, seed=seed)
        streak = d.stroke(X, Y, [(-0.25, 0.22), (0.05, 0.3), (0.2, 0.2)], 0.035, 0.008)
    else:  # a torn piece of film: uneven ragged sliver with one thick end, no crescent
        a = rng.uniform(-0.4, 0.4)
        shape = d.melt([d.stroke(X, Y, [(-0.7, rng.uniform(-0.2, 0.2)), (-0.1, rng.uniform(-0.25, 0.1)), (0.6, rng.uniform(-0.1, 0.25))], 0.07, 0.24, taper=0.8),
                        d.ellipse(X, Y, 0.45, 0.1, 0.18, 0.14, a)], 0.06)
        shape = d.wobble(X, Y, shape, 0.05, cells=9, seed=seed)
        streak = d.stroke(X, Y, [(-0.4, -0.08), (0.1, -0.15), (0.45, -0.02)], 0.025, 0.006)
    # no outline and no round shine: light film over most of it, a darker belly on the side away from the light,
    # one thin streak along the motion (thin film = light, thick = dark, Yoshida p.101)
    lit = d.clip(shape, wa._shift(shape, max(2, size // 7)))
    rgba = d.paint(X, [(shape, pal["body"], 0.95), (lit, pal["film"], 0.95), (d.clip(streak, shape), pal["rim"])])
    return d.border_fade(X, Y, rgba, 0.04)


def foam_sprite(pal=WATER2, seed=0, size=128):
    X, Y = d.grid(size, zoom=0.9)
    rng = d.rng_for("foam2", seed)
    shape = foam_field(X, Y, 0, 0, 0.42, rng, holes=False)
    if rng.random() < 0.7:  # a detached torn bit, never a ball
        shape = d.union(shape, piece_field(X, Y, rng.uniform(0.5, 0.7) * rng.choice((-1, 1)), rng.uniform(0.3, 0.6), 0.06, 1.6, rng.uniform(0, 3), rng))
    return d.border_fade(X, Y, paint_foam(X, shape, pal))


# ---------------------------------------------------------------- puddle and ripples (flat on the floor)


def puddle_drawing(p, pal=WATER2, seed=0, size=256):
    """Top view. The water spreads (blobs move out and grow), then RETRACTS and splits into islands that shrink
    to nothing (volume lost, not opacity); a wet rim catches the light in broken pieces; ripples are broken arcs
    that thin out to zero width; a little irregular foam rides the edge and dries."""
    X, Y = d.grid(size, zoom=0.94)
    rng = d.rng_for("puddle", seed)
    spread = d.ease_out(min(p / 0.4, 1.0), 2)
    retract = d.ease_in(float(np.clip((p - 0.35) / 0.65, 0, 1)), 1.6)
    field = np.zeros_like(X)
    n = 8
    for i in range(n):
        a = rng.uniform(0, TAU)
        r0 = rng.uniform(0.05, 0.6)
        r = r0 * (0.35 + 0.9 * spread)
        size_ = rng.uniform(0.12, 0.28) * (0.55 + 0.6 * spread) * (1 - 0.55 * retract)
        field += np.exp(-((X - r * math.cos(a)) ** 2 + (Y - r * math.sin(a) * 0.85) ** 2) / max(size_ * size_, 1e-6))
    thr = 0.45 + 0.6 * retract
    field = field + (d.noise([(X + 1) * 6, (Y + 1) * 6], (12, 12), 2, seed) - 0.5) * 0.25
    puddle = np.clip((field - thr) / 0.05 + 0.5, 0, 1)
    edge = np.clip((field - thr) / 0.05 + 0.5, 0, 1) * np.clip((thr + 0.12 - field) / 0.05 + 0.5, 0, 1)
    broken = d.noise([(X + 1) * 4, (Y + 1) * 4], (8, 8), 1, seed + 3) > 0.5
    rgba = np.zeros(X.shape + (4,))
    rgba[..., :3] = pal["film"]
    lay(rgba, puddle, pal["film"], 0.5)
    lay(rgba, np.clip((field - thr - 0.45) / 0.08 + 0.5, 0, 1), pal["body"], 0.45)
    lay(rgba, edge * broken, pal["rim"], 0.9)
    R = np.hypot(X, Y / 0.85)
    A = np.arctan2(Y, X)
    for k, delay in enumerate((0.0, 0.22)):
        q = p - delay
        if q <= 0:
            continue
        radius = 0.25 + 0.75 * d.ease_out(min(q / 0.8, 1.0), 1.8)
        thick = 0.014 * max(0.0, 1 - q / 0.75)
        if thick <= 0.0005:
            continue
        arcs = d.noise([(A + math.pi) / TAU * 7], (7,), 1, seed + 10 + k) > 0.42
        ring = np.abs(R - radius * (1 + 0.04 * np.sin(5 * A + k))) - thick
        lay(rgba, cover(ring * size / 2) * arcs, pal["foam_shadow"] if k else pal["rim"], 0.9)
    if p < 0.7:
        frng = d.rng_for("puddle-foam", seed)
        parts = [foam_field(X, Y, rng.uniform(-0.5, 0.5) * spread, rng.uniform(-0.4, 0.4) * spread, 0.06 * (1 - p), frng) for _ in range(3)]
        foam = d.union(*parts)
        f = paint_foam(X, foam, pal)
        f[..., 3] *= puddle
        rgba = over(f, rgba)
    return d.border_fade(X, Y, rgba)


# ---------------------------------------------------------------- healing ribbon (Stretch, 4 drawings)


def heal_texture(pal=HEAL2, phase=0, phases=4, seed=11, width=1024, height=128, presence=1.0):
    """A healing current: thin and see-through, both ends tapering, swells travelling, a thin body line, rims on
    both edges in broken pieces and ONE glint that travels along it over the cycle (controlled light).
    presence < 1: more film, less body (H1); > 1: more body (H2)."""
    rng = d.rng_for("heal2", seed)
    U, V = _uv(width, height)
    H = height
    P = 0.25
    sh = (phase / phases) * P
    centre = 0.5 + 0.05 * np.sin(TAU * (0.9 * U + 0.1))
    swell = (0.5 + 0.5 * np.cos(TAU * (U + sh) / P)) ** 2
    centre = centre - 0.16 * _smooth(0.7, 0.98, U) ** 2  # iteration 2b: the tail bends (no straight needle)
    hw = 0.40 * np.sqrt(np.clip(U / 0.05, 0, 1)) * np.maximum(1 - U / 0.9, 0) ** 0.45 * (0.8 + 0.3 * swell) * (1 + 0.1 * np.sin(TAU * (2.4 * U + 0.3)))
    top, bot = centre - hw, centre + hw
    dist = np.maximum(top - V, V - bot) * H + (d.noise([U * 20, V * 4], (20, 4), 2, seed) - 0.5) * 3 * _smooth(0.6, 1, U)
    bead_v = 0.5 + 0.05 * math.sin(TAU * (0.9 * 0.93 + 0.1)) - 0.16 * float(_smooth(0.7, 0.98, 0.93)) ** 2
    dist = np.minimum(dist, (np.hypot((U - 0.925) * width / 14, (V - bead_v) * H / 9) - 1) * 9)  # rounded end
    inside = cover(dist)
    rgba = np.zeros((height, width, 4))
    rgba[..., :3] = pal["film"]
    lay(rgba, inside, pal["film"], 0.70 if presence < 1 else 0.78)
    core = np.abs(V - (centre + 0.2 * hw)) * H - hw * H * (0.45 * presence)  # the thicker water, not a line
    lay(rgba, inside * cover(core), pal["body"], 0.72 * min(presence, 1.3))
    broken_top = np.sin(TAU * (2.7 * U + 0.2)) > -0.2
    broken_bot = np.sin(TAU * (3.4 * U + 0.9)) > 0.4
    lay(rgba, inside * cover((V - top) * H - 1.4) * broken_top, pal["rim"], 1.0)
    lay(rgba, inside * cover((bot - V) * H - 1.1) * broken_bot, pal["rim"], 0.9)
    for k in range(4):
        ua, length, f = rng.uniform(0.05, 0.7), rng.uniform(0.06, 0.22), rng.uniform(0.2, 0.6)
        lay(rgba, inside * _streak(U, V, ua, length, lambda _u, f=f: top + f * (bot - top), rng.uniform(0.8, 1.8), H), pal["rim"], 1.0)
    g = (0.08 + (phase / phases) * 0.7)
    lay(rgba, inside * _streak(U, V, g, 0.07, lambda _u: top + 0.3 * (bot - top), 2.2, H), pal["glint"], 1.0)
    return rgba


def glint_texture(pal=HEAL2, width=256, height=64):
    """Iteration 2b, H2's closing reflection: a soft light streak (bright thin core, cyan halo, both ends
    tapering), for a short Trail or Beam that runs over the water and the character. No round glow."""
    U, V = _uv(width, height)
    t = np.clip(U, 0, 1)
    env = np.sin(math.pi * t) ** 1.2
    d_ = np.abs(V - 0.5 - 0.06 * np.sin(TAU * U))
    rgba = np.zeros((height, width, 4))
    halo = np.clip(1 - d_ / (0.42 * env + 1e-4), 0, 1) ** 2 * env
    core = np.clip(1 - d_ / (0.10 * env + 1e-4), 0, 1) * env
    rgba[..., :3] = np.array(pal["film"]) * (1 - core[..., None]) + np.array(pal["glint"]) * core[..., None]
    rgba[..., 3] = np.clip(halo * 0.45 + core, 0, 1)
    return rgba
