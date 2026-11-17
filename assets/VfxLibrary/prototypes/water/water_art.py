"""water_art: the drawings of the Water demonstrator (artistic prototype, not an official skill).

Visual language (docs/art-production/knowledge/Water.md): ONE continuous mass that follows a gesture;
round edges (surface tension); thin film = light and see-through, thick body = dark and dense
(Yoshida p.101: the thin membrane is the light part, the thick part or the foam is white);
white is never glow: it is rim, flow streak, oval reflection and foam; when it breaks it becomes
round beads and ribbons, never shards.

Every image here is float RGBA with row 0 at the top. Textures for strips (Beam/Trail) put U along the
image width and V across its height (v = 0: the lit edge). Flipbook drawings are square cells.
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
import mye_draw as d  # noqa: E402

# Palettes (0..1). Healing keeps the same hues lifted in value: it is still water, told apart by motion.
WATER = {
    "deep": (0.07, 0.20, 0.43),
    "body": (0.14, 0.40, 0.70),
    "film": (0.45, 0.73, 0.89),
    "rim": (0.85, 0.95, 1.00),
    "foam": (0.96, 0.985, 1.00),
    "foam_shadow": (0.60, 0.78, 0.91),
}
HEAL = {
    "deep": (0.12, 0.39, 0.60),
    "body": (0.25, 0.60, 0.80),
    "film": (0.62, 0.88, 0.93),
    "rim": (0.92, 1.00, 0.99),
    "foam": (0.98, 1.00, 0.995),
    "foam_shadow": (0.70, 0.89, 0.93),
}


def _cover(distance_px):
    """Coverage of a signed distance in pixels (negative inside): a 1 px anti-aliased edge."""
    return np.clip(0.5 - distance_px, 0.0, 1.0)


def _wrap(x):
    return np.mod(x + 0.5, 1.0) - 0.5


def _lay(rgba, cover, colour, opacity=1.0):
    a = (cover * opacity)[..., None]
    rgba[..., :3] = rgba[..., :3] * (1 - a) + np.asarray(colour) * a
    rgba[..., 3] = np.maximum(rgba[..., 3], cover * opacity)


def over_rgba(top, bottom):
    """Porter-Duff 'over' of two straight-alpha images."""
    at, ab = top[..., 3:4], bottom[..., 3:4]
    a = at + ab * (1 - at)
    rgb = (top[..., :3] * at + bottom[..., :3] * ab * (1 - at)) / np.maximum(a, 1e-6)
    return np.concatenate([rgb, a], axis=-1)


# ---------------------------------------------------------------- strip textures (Beam / Trail)


def flow_texture(pal=WATER, width=512, height=128, seed=1):
    """Body of a stream, tileable along U (Beam TextureMode Wrap, scrolled by TextureSpeed).
    Across V: lit rim line, light film band, body, dark deep side, faint rim on the shadow edge.
    White flow streaks run along the flow and taper at both ends; two oval reflections sit in the film."""
    rng = d.rng_for("flow", seed)
    U, V = np.meshgrid((np.arange(width) + 0.5) / width, (np.arange(height) + 0.5) / height)
    tau = 2 * math.pi
    e0 = 0.10 + 0.035 * np.sin(tau * (2 * U + 0.13)) + 0.018 * np.sin(tau * (5 * U + 0.4))
    e1 = 0.90 + 0.030 * np.sin(tau * (3 * U + 0.7)) + 0.015 * np.sin(tau * (7 * U + 0.2))
    span = (e1 - e0) * height  # body thickness in pixels
    q = (V - e0) / (e1 - e0)
    rgba = np.zeros((height, width, 4))
    rgba[..., :3] = pal["deep"]
    outside = np.maximum(e0 - V, V - e1) * height
    body = _cover(outside)
    film_b = 0.30 + 0.06 * np.sin(tau * (2 * U + 0.5))
    deep_b = 0.70 + 0.05 * np.sin(tau * (3 * U + 0.1))
    _lay(rgba, body, pal["deep"], 0.92)
    _lay(rgba, body * _cover((q - deep_b) * span), pal["body"], 0.86)
    _lay(rgba, body * _cover((q - film_b) * span), pal["film"], 0.74)
    _lay(rgba, body * _cover((q - 0.075) * span), pal["rim"], 1.0)
    _lay(rgba, body * _cover((0.955 - q) * span), tuple(0.5 * (np.array(pal["body"]) + np.array(pal["film"]))), 0.9)
    # flow streaks
    for k in range(9):
        uc, vc = rng.uniform(0, 1), rng.uniform(0.24, 0.80)
        length, thick = rng.uniform(0.10, 0.30), rng.uniform(1.4, 2.6)
        bend = rng.uniform(-0.05, 0.05)
        t = _wrap(U - uc) / length + 0.5
        on = (t > 0) & (t < 1)
        tt = np.clip(t, 0, 1)
        centre = vc + bend * np.sin(math.pi * tt)
        half = thick * np.sin(math.pi * tt) ** 0.7
        dist = np.abs(V - centre) * height - half
        _lay(rgba, body * _cover(dist) * on, pal["rim"], 1.0)
    # oval reflections (long along the flow)
    for k in range(2):
        uc, vc = rng.uniform(0, 1), rng.uniform(0.17, 0.26)
        dx, dy = _wrap(U - uc) * width, (V - vc) * height
        k_ = np.hypot(dx / 20.0, dy / 4.0)
        _lay(rgba, body * _cover((k_ - 1) * 4.0), pal["rim"], 1.0)
    return rgba


def wave_texture(pal=WATER, width=512, height=160, seed=2):
    """Standing wave wall (a Beam/strip with a fixed side vector, v = 0 at the top, 1 on the floor),
    tileable along U. Crest of scalloped foam, film below it, body, deep near the floor, foam line where
    it meets the floor, and streaks rising from the floor into the crest."""
    rng = d.rng_for("wave", seed)
    U, V = np.meshgrid((np.arange(width) + 0.5) / width, (np.arange(height) + 0.5) / height)
    tau = 2 * math.pi
    crest = 0.20 + 0.07 * np.sin(tau * (3 * U + 0.2)) + 0.04 * np.sin(tau * (7 * U + 0.6))
    rgba = np.zeros((height, width, 4))
    rgba[..., :3] = pal["foam"]
    inside = _cover((crest - V) * height)
    _lay(rgba, inside, pal["deep"], 0.9)
    _lay(rgba, inside * _cover((V - (0.80 + 0.04 * np.sin(tau * (4 * U)))) * height), pal["body"], 0.86)
    _lay(rgba, inside * _cover((V - (crest + 0.30 + 0.05 * np.sin(tau * (2 * U + 0.3)))) * height), pal["film"], 0.72)
    # foam: a band below the crest with a scalloped lower edge, plus blobs riding above the crest
    scallop = crest + 0.10 + 0.035 * np.abs(np.sin(tau * 11 * U + 0.5))
    foam_band = inside * _cover((V - scallop) * height)
    _lay(rgba, foam_band, pal["foam_shadow"], 1.0)  # the lower edge of the band stays in shadow
    _lay(rgba, foam_band * _cover((V - (scallop - 0.035)) * height), pal["foam"], 1.0)
    for k in range(14):
        uc = rng.uniform(0, 1)
        r = rng.uniform(4, 9)
        vc = 0.20 + 0.07 * math.sin(tau * (3 * uc + 0.2)) + 0.04 * math.sin(tau * (7 * uc + 0.6)) - rng.uniform(0.0, 0.08)
        dist = np.hypot(_wrap(U - uc) * width, (V - vc) * height) - r
        _lay(rgba, _cover(dist), pal["foam_shadow"], 1.0)
        _lay(rgba, _cover(np.hypot(_wrap(U - uc) * width + 1.5, (V - vc) * height + 1.5) - r * 0.82), pal["foam"], 1.0)
    # floor foam line
    _lay(rgba, inside * _cover((0.93 - V) * height), pal["foam_shadow"], 0.95)
    # streaks rising from the floor and bending forward into the crest (the water climbs and rolls over)
    for k in range(6):
        uc = rng.uniform(0, 1)
        lean = rng.uniform(0.03, 0.06)
        top, bottom = rng.uniform(0.34, 0.48), rng.uniform(0.70, 0.86)
        t = np.clip((V - top) / (bottom - top), 0, 1)
        on = (V > top) & (V < bottom)
        centre = uc + lean * (1 - t) ** 2
        half = 1.1 * np.sin(math.pi * t) ** 0.8
        _lay(rgba, inside * on * _cover(np.abs(_wrap(U - centre)) * width - half), pal["rim"], 1.0)
    return rgba


# ---------------------------------------------------------------- small sprites


def foam_cluster(pal=WATER, seed=0, size=128):
    """A clump of foam: scalloped round blobs (Yoshida p.87: foam drawn as scallops), shadow underneath."""
    rng = d.rng_for("foam", seed)
    X, Y = d.grid(size, zoom=0.9)
    blobs = [d.circle(X, Y, rng.uniform(-0.38, 0.38), rng.uniform(-0.25, 0.3), rng.uniform(0.13, 0.28)) for _ in range(rng.integers(6, 9))]
    shape = d.melt(blobs, k=0.04)
    lit = d.clip(shape, _shift(shape, max(2, size // 32)))  # the blob moved up-left: shadow left at the lower right
    rgba = d.paint(X, [(shape, pal["foam_shadow"]), (lit, pal["foam"])])
    for _ in range(rng.integers(3, 6)):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0.62, 0.8)
        dot = d.circle(X, Y, r * math.cos(a), r * math.sin(a) * 0.8, rng.uniform(0.03, 0.06))
        rgba = over_rgba(d.paint(X, [(dot, pal["foam"])]), rgba)
    return d.border_fade(X, Y, rgba)


def _shift(shape, pixels):
    """The same distance field moved up-left by a few pixels (the lit part of a blob)."""
    out = np.ones_like(shape)
    out[:-pixels, :-pixels] = shape[pixels:, pixels:]
    return out


def drop_sprite(pal=WATER, kind="round", size=64):
    """A drop: dark edge, body, light transmitted at the bottom, oval reflection at the top.
    `long`: a teardrop with the head at +x (turned along the velocity on screen)."""
    X, Y = d.grid(size, zoom=0.92)
    if kind == "round":
        body = d.circle(X, Y, 0, 0, 0.62)
        light = d.clip(d.circle(X, Y, 0.05, -0.2, 0.42), d.inset(body, 0.1))
        spot = d.ellipse(X, Y, -0.2, 0.24, 0.2, 0.11, 0.5)
    else:
        body = d.stroke(X, Y, [(0.5, 0.0), (-0.1, 0.0), (-0.9, 0.0)], 0.38, 0.05, taper=1.5)
        light = d.clip(d.ellipse(X, Y, 0.25, -0.14, 0.32, 0.16), d.inset(body, 0.08))
        spot = d.ellipse(X, Y, 0.38, 0.16, 0.16, 0.08, 0.0)
    rgba = d.paint(X, [(body, pal["deep"]), (d.inset(body, 0.045), pal["body"]), (light, pal["film"]), (spot, pal["rim"])])
    return d.border_fade(X, Y, rgba, 0.04)


# ---------------------------------------------------------------- flipbooks


def polygon(X, Y, points):
    """Signed distance to a closed polygon (negative inside): even-odd crossing + nearest edge."""
    P = np.asarray(points, dtype=float)
    Q = np.roll(P, -1, axis=0)
    best = np.full(X.shape, 1e9)
    inside = np.zeros(X.shape, dtype=bool)
    for (ax, ay), (bx, by) in zip(P, Q):
        dx, dy = bx - ax, by - ay
        length = dx * dx + dy * dy
        h = np.clip(((X - ax) * dx + (Y - ay) * dy) / max(length, 1e-12), 0, 1)
        best = np.minimum(best, np.hypot(X - (ax + h * dx), Y - (ay + h * dy)))
        crosses = ((ay > Y) != (by > Y)) & (X < (bx - ax) * (Y - ay) / (by - ay + 1e-12) + ax)
        inside ^= crosses
    return np.where(inside, -best, best)


def _bead_chain(X, Y, start, direction, count, r0, spacing, gravity=0.0, age=0.0, seed=0):
    """Round beads continuing a torn edge: the water left after a sheet tears (never shards).
    Sizes and gaps vary (Yoshida p.129: different drop sizes give the depth)."""
    rng = d.rng_for("beads", seed)
    shapes = []
    dx, dy = direction
    s = 0.0
    for i in range(count):
        s += spacing * rng.uniform(0.7, 1.5) * (1 + 0.3 * i)
        x = start[0] + dx * s
        y = start[1] + dy * s - gravity * (age + 0.05 * i) ** 2
        shapes.append(d.circle(X, Y, x, y, max(r0 * rng.uniform(0.55, 1.1) * (1 - 0.12 * i), 0.01)))
    return shapes


def _scallops(X, Y, points, rng, rmin, rmax):
    """Foam drawn as scallops riding an edge (Yoshida p.87, p.101): circles of different sizes."""
    return d.union(*[d.circle(X, Y, x, y, rng.uniform(rmin, rmax)) for x, y in points])


def _paint_foam(X, shape, pal):
    lit = d.clip(shape, _shift(shape, max(2, X.shape[0] // 96)))
    return d.paint(X, [(shape, pal["foam_shadow"]), (lit, pal["foam"])])


def _paint_beads(X, shapes, pal):
    if not shapes:
        return np.zeros(X.shape + (4,))
    s = d.union(*shapes)
    return d.paint(X, [(s, pal["body"]), (d.inset(s, 0.009), pal["film"]), (d.inset(s, 0.02) + 0.004, pal["rim"], 0.0)])


def crown_drawing(p, pal=WATER, heal=False, size=256):
    """Floor crown seen from the side (vertical axis: a FacingCameraWorldUp billboard reads from every
    horizontal angle). p = progress 0..1.
    ONE membrane (Yoshida p.100-101): a cup that flares outward like an opening bud (p.106), its top edge
    an irregular row of lobes with scalloped foam; folds are a few thin lines, not separate fingers. The
    thin wall is light (film), the base is thick and dark. Later the dips between lobes run down and the
    wall splits into tongues that tear into beads; holes open in the film (negative space); the central
    column stands vertical and breaks into beads (p.102-104). heal=True: symmetric bloom, rounder lobes,
    no foam, beads that rise."""
    X, Y = d.grid(size, zoom=0.92)
    rng = d.rng_for("crown", heal)
    base = -0.80
    rise = d.ease_out(min(p / 0.42, 1.0), 2)
    fall = float(np.clip((p - 0.42) / 0.58, 0, 1))
    H = (0.20 + 0.88 * rise) * (1 - 0.5 * fall)
    w0 = 0.30 + 0.12 * rise
    W = 0.42 + 0.52 * d.ease_out(min(p / 0.6, 1.0), 2)
    # lobes on the top edge: positions, widths and heights (asymmetric for water, even for healing)
    n_lobes = 5
    lx = np.linspace(-0.9, 0.9, n_lobes) + (rng.uniform(-0.04, 0.04, n_lobes) if heal else rng.uniform(-0.12, 0.12, n_lobes))
    lh = rng.uniform(0.92, 1.0, n_lobes) if heal else rng.uniform(0.62, 1.0, n_lobes)
    lw = rng.uniform(0.15, 0.2, n_lobes) if heal else rng.uniform(0.11, 0.2, n_lobes)
    split = 0.25 + 0.75 * fall  # how far the dips between lobes run down the wall (tongues)

    def top_y(xn):
        bumps = np.max([h * np.exp(-((xn - c) / w) ** 2) for c, h, w in zip(lx, lh, lw)], axis=0)
        return base + H * ((1 - split) + split * bumps)

    def flank(t, sign, height):
        flare = t ** 1.7
        return sign * (w0 + (W - w0) * flare), base + t * height

    pts = []
    ts = np.linspace(0, 1, 18)
    left_h = top_y(np.array([-1.0]))[0] - base
    right_h = top_y(np.array([1.0]))[0] - base
    for t in ts:  # left flank, upwards
        pts.append(flank(t, -1, left_h))
    hook = 0.12 + 0.35 * rise  # the outer tips curl outward and droop (bud opening)
    pts += [(-W - hook * 0.5 * H, base + left_h + 0.03), (-W - hook * 0.8 * H, base + left_h - 0.06 * H)]
    pts += [(-W - hook * 0.55 * H, base + left_h - 0.12 * H)]
    xs = np.linspace(-1, 1, 70)
    for xn, y in zip(xs, top_y(xs)):  # the top edge, left to right
        pts.append((xn * W, y))
    pts += [(W + hook * 0.55 * H, base + right_h - 0.12 * H), (W + hook * 0.8 * H, base + right_h - 0.06 * H),
            (W + hook * 0.5 * H, base + right_h + 0.03)]
    for t in ts[::-1]:  # right flank, downwards
        pts.append(flank(t, 1, right_h))
    for xn in np.linspace(1, -1, 16):  # the front of the base, a shallow arc
        pts.append((xn * w0, base - 0.05 * (1 - xn * xn)))
    wall = polygon(X, Y, pts)
    if p > 0.36:  # the film thins: irregular holes that grow and merge
        hrng = d.rng_for("crown-holes", heal)
        for j in range(5):
            hx, hy = hrng.uniform(-0.6, 0.6) * W, base + hrng.uniform(0.5, 0.85) * H
            hr = (p - 0.36) * hrng.uniform(0.12, 0.26)
            hole = d.melt([d.ellipse(X, Y, hx, hy, hr * 1.5, hr), d.ellipse(X, Y, hx + hr, hy - hr * 0.5, hr, hr * 0.8)], 0.03)
            wall = d.subtract(wall, hole)
    inner = d.inset(wall, 0.02)
    lower = np.maximum(inner, Y - (base + 0.30 * H + 0.03 * np.sin(X * 7 + 1)))
    deepest = np.maximum(inner, Y - (base + 0.06))
    folds = []
    for u in ((-0.6, -0.12, 0.34, 0.7) if not heal else (-0.55, -0.2, 0.2, 0.55)):
        line = [(u * (w0 + (W - w0) * t ** 1.7), base + t * H * 0.82) for t in np.linspace(0.12, 0.85, 12)]
        folds.append(d.stroke(X, Y, np.array(line), 0.008, 0.003))
    fold = d.clip(d.union(*folds), inner)
    film_alpha = 0.70 if heal else 0.80
    crown = d.paint(X, [(wall, pal["rim"]), (inner, pal["film"], film_alpha), (lower, pal["body"], 0.9),
                        (deepest, pal["deep"], 0.95), (fold, pal["body"])])
    tips = [(c * W, top_y(np.array([c]))[0]) for c in lx]
    frng = d.rng_for("crown-foam", heal, round(p * 8))
    if not heal and fall < 0.75:  # scalloped foam along the top edge, thicker on the lobes
        edge = [(x * W, y) for x, y in zip(xs[::4], top_y(xs[::4]))]
        foam = _scallops(X, Y, edge + tips, frng, 0.02, 0.05 + 0.03 * (1 - fall))
        crown = over_rgba(_paint_foam(X, d.subtract(foam, d.inset(wall, 0.05)), pal), crown)
    beads = []
    if p > 0.26:
        age = p - 0.26
        g = -0.8 if heal else 1.5
        for i, (tip, c) in enumerate(zip(tips, lx)):
            beads += _bead_chain(X, Y, tip, (0.55 * c, 0.85), 3 if heal else 4, 0.032, 0.06 + 0.22 * age, gravity=g, age=age, seed=(heal, i))
    if beads:
        crown = over_rgba(_paint_beads(X, beads, pal), crown)
    column = np.zeros_like(crown)
    if 0.26 < p < 0.96:
        colrise = d.ease_out(min((p - 0.26) / 0.3, 1.0), 2)
        colbreak = float(np.clip((p - 0.56) / 0.34, 0, 1))
        shapes = []
        if not heal:
            top = base + 1.35 * colrise * (1 - 0.4 * colbreak)
            solid = base + (top - base) * (1 - colbreak)
            if solid > base + 0.05:
                shapes.append(d.stroke(X, Y, [(0, base), (0.015, (base + solid) / 2), (0.02, solid)], 0.08, 0.05, belly=0.012))
                shapes.append(d.circle(X, Y, 0.02, solid, 0.058))
            if colbreak > 0:
                shapes += _bead_chain(X, Y, (0.02, solid), (0.04, 1.0), 4, 0.05, (top - solid) / 5 + 0.02, seed="col")
        else:  # healing: beads rise slowly out of the bloom
            for i in range(6):
                t = (i + 0.5) / 6
                y = base + 0.15 + (1.25 * colrise + 0.25 * colbreak) * t
                shapes.append(d.circle(X, Y, 0.05 * math.sin(i * 2.3), y, max(0.045 * (1 - 0.5 * t) * (1 - 0.5 * colbreak), 0.012)))
        if shapes:
            col = d.union(*shapes)
            column = d.paint(X, [(col, pal["rim"]), (d.inset(col, 0.016), pal["body"], 0.95), (d.clip(d.inset(col, 0.016), X - 0.015), pal["film"])])
    out = over_rgba(crown, column)
    if p > 0.82:
        out[..., 3] *= float(np.clip((1.0 - p) / 0.18, 0, 1)) ** 0.7
    return d.border_fade(X, Y, out)


def burst_drawing(p, pal=WATER, size=256):
    """Splash against a surface, seen face-on (camera-facing billboard at the contact point).
    The same grammar as the crown, seen along its axis: a cup of film opening toward the viewer, its rim
    irregular with scalloped foam, folds as thin lines that turn slightly (the incoming current swirls),
    the thick incoming water dark in the middle. Then the middle empties (negative space), the rim parts
    into arcs and the lower half sags with gravity into tongues and beads. Not a radial star."""
    X, Y = d.grid(size, zoom=0.92)
    rng = d.rng_for("burst")
    grow = d.ease_out(min(p / 0.42, 1.0), 2.5)
    R = 0.24 + 0.6 * grow
    sag = 0.45 * p * p
    n_lobes = 8
    centres = np.linspace(0, 2 * math.pi, n_lobes, endpoint=False) + rng.uniform(-0.3, 0.3, n_lobes)
    reach = rng.uniform(0.15, 0.45, n_lobes)
    split = float(np.clip((p - 0.45) / 0.45, 0, 1))  # dips between lobes run inward: the rim parts
    thetas = np.linspace(0, 2 * math.pi, 240, endpoint=False)

    def radius(th):
        lob = np.max([r * np.exp(-(np.angle(np.exp(1j * (th - c))) / 0.26) ** 2) for c, r in zip(centres, reach)], axis=0)
        dips = split * 0.35 * (1 - np.max([np.exp(-(np.angle(np.exp(1j * (th - c))) / 0.3) ** 2) for c in centres], axis=0))
        return R * (0.78 + lob - dips)

    def drop(x, y):
        # gravity pulls the lower part further down as the sheet ages
        return x, y - sag * (0.4 + 0.6 * max(0.0, -y / max(R, 1e-6))) * (x * x + y * y) ** 0.5 / max(R, 1e-6)

    rs = radius(thetas)
    pts = [drop(r * math.cos(t), r * math.sin(t)) for r, t in zip(rs, thetas)]
    sheet = polygon(X, Y, pts)
    hole_r = 0.0 if p < 0.26 else 0.66 * R * (p - 0.26) / 0.74
    if hole_r > 0:
        hrng = d.rng_for("burst-hole")
        cy = -sag * 0.25
        hole = d.melt([d.ellipse(X, Y, hrng.uniform(-0.04, 0.04) * R, cy + hrng.uniform(-0.04, 0.04) * R, hole_r * hrng.uniform(0.85, 1.2),
                                 hole_r * hrng.uniform(0.75, 1.0), hrng.uniform(0, 3)) for _ in range(3)], 0.05)
        sheet = d.subtract(sheet, hole)
    inner = d.inset(sheet, 0.02)
    core = d.melt([d.ellipse(X, Y, -0.08 * R, 0.02 - sag * 0.2, 0.5 * R * (1 - p) ** 1.2 + 0.02, 0.26 * R * (1 - p) ** 1.2 + 0.015, 0.5),
                   d.ellipse(X, Y, 0.18 * R, 0.1 * R - sag * 0.2, 0.22 * R * (1 - p) + 0.01, 0.14 * R * (1 - p) + 0.01, -0.3)], 0.05)  # off-centre and long: a round dark centre reads as an eye
    folds = []
    for k in range(5):
        a0 = k / 5 * 2 * math.pi + 0.3
        line = [drop(rr * math.cos(a0 + 0.25 * (rr / R)), rr * math.sin(a0 + 0.25 * (rr / R))) for rr in np.linspace(0.5 * R, 0.95 * R, 10)]
        folds.append(d.stroke(X, Y, np.array(line), 0.007, 0.003))
    fold = d.clip(d.union(*folds), inner)
    out = d.paint(X, [(sheet, pal["rim"]), (inner, pal["film"], 0.8), (fold, pal["body"]),
                      (d.clip(core, inner), pal["body"], 0.95)])
    frng = d.rng_for("burst-foam", round(p * 6))
    if p < 0.8:
        edge = [pts[i] for i in range(0, 240, 7)]
        foam = _scallops(X, Y, edge, frng, 0.016, 0.04 * (1 - p) + 0.018)
        out = over_rgba(_paint_foam(X, d.subtract(foam, d.inset(sheet, 0.04)), pal), out)
    if p > 0.2:
        beads = []
        for i in np.argsort(-reach)[:4]:
            c = centres[i]
            r = radius(np.array([c]))[0]
            tip = drop(r * math.cos(c), r * math.sin(c))
            beads += _bead_chain(X, Y, tip, (math.cos(c), math.sin(c) - 0.35 * p), 4, 0.03, 0.05 + 0.2 * (p - 0.2), gravity=1.3, age=p - 0.2, seed=int(i))
        out = over_rgba(_paint_beads(X, beads, pal), out)
    if p > 0.8:
        out[..., 3] *= float(np.clip((1.0 - p) / 0.2, 0, 1)) ** 0.7
    return d.border_fade(X, Y, out)


def ring_drawing(p, pal=WATER, size=256, converge=False):
    """Floor ring seen from above (a flat decal). Expands (or, converge=True, closes in), thins, and parts
    into arcs with ROUND ends that shrink into beads; the film inside is faint and dries out through
    irregular merging holes, with a little foam lace left on it."""
    X, Y = d.grid(size, zoom=0.94)
    rng = d.rng_for("ring", converge)
    if converge:
        r = 0.88 - 0.68 * d.ease_in(p, 1.6)
    else:
        r = 0.2 + 0.68 * d.ease_out(p, 2.2)
    thick = 0.075 * (1 - p) + 0.018

    def at(a):
        rr = r * (1 + 0.05 * math.sin(5 * a + 0.7) + 0.03 * math.sin(9 * a + 2.1))
        return rr * math.cos(a), rr * math.sin(a)

    gaps = np.sort(rng.uniform(0, 2 * math.pi, 5))
    gap = 0.0 if p < 0.3 else 0.9 * (p - 0.3)  # radians removed around each gap centre
    arcs = []
    bounds = list(gaps) + [gaps[0] + 2 * math.pi]
    for a0, a1 in zip(bounds[:-1], bounds[1:]):
        s, e = a0 + gap / 2, a1 - gap / 2
        if e - s < 0.08:
            continue
        line = np.array([at(a) for a in np.linspace(s, e, max(int((e - s) * 24), 3))])
        arcs.append(d.stroke(X, Y, line, thick * 0.6, thick * 0.4))
        arcs.append(_scallops(X, Y, line[::2], rng, thick * 0.5, thick * 1.15))  # foam rides the line in scallops
    ring = d.union(*arcs) if arcs else np.ones(X.shape)
    R = np.hypot(X, Y)
    A = np.arctan2(Y, X)
    rr_field = r * (1 + 0.05 * np.sin(5 * A + 0.7) + 0.03 * np.sin(9 * A + 2.1))
    film = R - rr_field * 0.95
    if p > 0.2:
        hrng = d.rng_for("ring-holes", converge)
        holes = []
        for j in range(5):
            a, rad = hrng.uniform(0, 2 * math.pi), hrng.uniform(0.15, 0.75)
            hr = 0.04 + 0.5 * (p - 0.2) * hrng.uniform(0.5, 1.1)
            cx, cy = rad * r * math.cos(a), rad * r * math.sin(a)
            holes.append(d.melt([d.ellipse(X, Y, cx, cy, hr * 1.4, hr, a), d.ellipse(X, Y, cx + hr * 0.6, cy + hr * 0.5, hr, hr * 0.7, a + 1)], 0.04))
        film = d.subtract(film, d.union(*holes))
    lace_rng = d.rng_for("ring-lace", converge)
    lace = _scallops(X, Y, [(lace_rng.uniform(-0.6, 0.6) * r, lace_rng.uniform(-0.6, 0.6) * r) for _ in range(7)], lace_rng, 0.012, 0.03)
    out = d.paint(X, [(film, pal["film"], 0.22 * (1 - 0.6 * p))])
    out = over_rgba(_paint_foam(X, d.clip(lace, film + 0.01), pal) * np.array([1, 1, 1, 0.8 * (1 - p)]), out)
    out = over_rgba(_paint_foam(X, ring, pal), out)
    if p > 0.85:
        out[..., 3] *= float(np.clip((1.0 - p) / 0.15, 0, 1))
    return d.border_fade(X, Y, out)


def flipbook(fn, count=8, **kw):
    return [fn((i + 0.5) / count, **kw) for i in range(count)]
