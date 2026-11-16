"""mye_mass: draws a fused 3D mass (fire, smoke, water, lava, dark matter...) seen from any angle, in
a flat anime language. Reusable kit of generation 2, iteration C (docs/art-production/GENERATION_2.md,
docs/art-production/methods/IMPOSTOR.md).

What the effect IS lives in 3D, so every view of one drawing shows the same thing at the same instant:
    body       Lobe spheroids, fused (smooth union) into one silhouette
    core       lobes of the dark interior; drawn where little of the body lies in front of them
               (seen from the side or into an open tail, hidden behind a thick front); "core_behind"
               (a +y value) also hides it wherever the visible surface is in front of that (the hot face)
    bands      3D curves riding the surface (mode "surface"): drawn only where that surface faces the
               viewer, thinning as it turns away (the flat drawing's main cue of volume), never on the
               silhouette (they would become an outline). Mode "free": a strip in the air (ribbon roots).
               tone "band" (bright, on the crests of the flow) or "streak" (dark, in its grooves).
    fragments  torn pieces: angular polygons, long along their heading
    holes      lobes cut out of the body (negative space: smoke opening up, a mass breaking apart)
    shade      cel split of the body by temperature: beyond `at` along `axis` the body takes the "shade"
               tone (a flame cools along its flow), with a wobbly but crisp border
    jag        incisive edge where the dynamics tear the mass (torn paper, Yoshida p.29): between `start`
               and `end` along `axis` the edge gets pointed notches up to `amount`; elsewhere it is round
    frame      {"turn": radians around +y, "shift": 3D offset}: where the noise of edges and borders is
               anchored. Give it the drawing's roll and flow advance, so notches travel with the matter
               instead of crawling over it or being redrawn at random.
    heat       {"directions": one per body lobe, "above": cosine}: each lobe's faces turned towards its
               direction take the "hot" tone (cel shading by heat: volume and direction in flat tones).
               "grain" scales the noise of the border per axis (< 1 along the flow: the border streaks
               with the flow); "tear" bites pointed tongues of the colder tone into it.
How it LOOKS is a palette: body, halo, hot, shade, streak, core, band, fragment, ember (None = not drawn).

    rgba = render(drawing, angle=90, size=256, palette=PALETTE)
    rgba = render_layers([(smoke, SMOKE), (fire, FIRE)], angle=90, size=256)   # back to front

Views: `angle` = degrees between "towards the viewer" and the +y axis of the mass (its flow: the wake of
a projectile, up for a standing flame, the surface normal for an impact). Screen up is always +y as
projected, so a sprite turned to match the flow on screen shows the right side. 0 = looking along +y
from behind, 90 = side, 180 = from the front. `roll` turns the camera around +y.
"""
import math
import zlib
from collections import namedtuple

import numpy as np

Lobe = namedtuple("Lobe", "centre short long axis")
Band = namedtuple("Band", "points widths tone mode normals", defaults=(None,))
Fragment = namedtuple("Fragment", "centre heading size sides seed tone")
WINDOW = (-1.5, 1.5, -1.0, 2.0)  # lobe units; the origin (head, anchor) falls at the same pixel in every view
Y_AXIS = np.array((0.0, 1.0, 0.0))


def rng(*key):
    return np.random.default_rng(zlib.crc32(repr(key).encode()))


def unit(v):
    v = np.asarray(v, dtype=float)
    return v / (np.linalg.norm(v) + 1e-12)


def rotate(v, axis, angle):
    axis = unit(axis)
    v = np.asarray(v, dtype=float)
    return v * math.cos(angle) + np.cross(axis, v) * math.sin(angle) + axis * float(axis @ v) * (1 - math.cos(angle))


def view(angle, roll=0.0):
    """Screen x, screen y (= +y projected) and towards-the-viewer, for a view `angle` degrees from +y."""
    a, r = math.radians(angle), math.radians(roll)
    ex = np.array((math.cos(r), 0.0, math.sin(r)))
    ez = np.array((-math.sin(r) * math.sin(a), math.cos(a), math.cos(r) * math.sin(a)))
    return ex, np.cross(ez, ex), ez


def anchor_pixel(size, window=WINDOW):
    """Pixel of the origin in a cell of `size`: the anchor the game places on the effect's position."""
    x0, x1, y0, y1 = window
    return ((0 - x0) / (x1 - x0) * size, (y1 - 0) / (y1 - y0) * size)


def smooth_max(a, b, k):
    h = np.clip(k - np.abs(a - b), 0, None) / k
    return np.maximum(a, b) + h * h * k * 0.25


def ramp(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ----------------------------------------------------------------------------------------- 3D helpers

def inside3d(lobes, points):
    """> 0 inside the union of the lobes (approximate distance, lobe units). Points: (3,) or (m, 3)."""
    p = np.atleast_2d(np.asarray(points, dtype=float))
    best = np.full(len(p), -9.0)
    for lobe in lobes:
        d = p - lobe.centre
        along = d @ lobe.axis
        across = np.linalg.norm(d - along[:, None] * lobe.axis, axis=1)
        k = np.sqrt((across / lobe.short) ** 2 + (along / lobe.long) ** 2)
        best = np.maximum(best, (1 - k) * lobe.short)
    return best if np.ndim(points) > 1 else float(best[0])


def surface(lobes, origins, directions, reach=3.0, steps=24):
    """Where rays from inside the mass leave it (bisection). How bands are laid on the surface."""
    o = np.atleast_2d(np.asarray(origins, dtype=float))
    d = np.atleast_2d(np.asarray(directions, dtype=float))
    d = d / (np.linalg.norm(d, axis=1, keepdims=True) + 1e-12)
    low, high = np.zeros(len(o)), np.full(len(o), reach)
    for _ in range(steps):
        mid = (low + high) / 2
        inside = inside3d(lobes, o + d * mid[:, None]) > 0
        low, high = np.where(inside, mid, low), np.where(inside, high, mid)
    return o + d * low[:, None]


def normals(lobes, points, h=0.01):
    p = np.atleast_2d(np.asarray(points, dtype=float))
    g = np.zeros_like(p)
    for axis in range(3):
        e = np.zeros(3)
        e[axis] = h
        g[:, axis] = inside3d(lobes, p - e) - inside3d(lobes, p + e)
    return g / (np.linalg.norm(g, axis=1, keepdims=True) + 1e-12)


def surface_band(lobes, origins, directions, widths, tone="band"):
    """A band on the surface: rays from `origins` along `directions` (one per point) find the surface."""
    points = surface(lobes, origins, directions)
    return Band(points, np.asarray(widths, dtype=float), tone, "surface", normals(lobes, points))


def _nearest_on(lobe, point):
    half = max(0.0, lobe.long - lobe.short)
    t = float(np.clip((point - lobe.centre) @ lobe.axis, -half, half))
    return lobe.centre + lobe.axis * t


def connect(lobes, touch=0.82, fixed=1):
    """Chain connectivity: from the first `fixed` lobes outwards, each lobe must overlap one already
    placed, or it slides towards the nearest. Arcs and long tongues survive; loose balls do not.
    (Pieces that should be loose - a tongue tip tearing off - are added after this.)"""
    placed = list(lobes[:fixed])
    for lobe in sorted(lobes[fixed:], key=lambda l: float(np.linalg.norm(l.centre))):
        best, gap, anchor = None, None, None
        for other in placed:
            q = _nearest_on(other, lobe.centre)
            distance = float(np.linalg.norm(lobe.centre - q))
            limit = touch * (min(other.short, other.long) + lobe.short)
            if best is None or distance - limit < gap:
                best, gap, anchor = other, distance - limit, q
        if gap > 0:
            direction = unit(lobe.centre - anchor)
            lobe = lobe._replace(centre=anchor + direction * touch * (min(best.short, best.long) + lobe.short))
        placed.append(lobe)
    return placed


def extent(drawing, angles=range(0, 181, 15), roll=0.0):
    """Largest reach of a drawing on screen over the views, as (left, right, down, up) in lobe units."""
    reach = np.array((0.0, 0.0, 0.0, 0.0))
    for angle in angles:
        ex, ey, _ = view(angle, roll)
        for lobe in drawing.get("body", []):
            r = max(lobe.short, lobe.long)
            x, y = float(lobe.centre @ ex), float(lobe.centre @ ey)
            reach = np.maximum(reach, (-(x - r), x + r, -(y - r), y + r))
        for band in drawing.get("bands", []):
            if band.mode == "free":
                for p, w in zip(band.points, band.widths):
                    x, y = float(p @ ex), float(p @ ey)
                    reach = np.maximum(reach, (-(x - w), x + w, -(y - w), y + w))
        for f in drawing.get("fragments", []):
            x, y = float(f.centre @ ex), float(f.centre @ ey)
            r = f.size * 2.6
            reach = np.maximum(reach, (-(x - r), x + r, -(y - r), y + r))
    return reach


# --------------------------------------------------------------------------------------- 2D drawing

def _mass_field(lobes, X, Y, ex, ey, ez, blend, want_owner=False):
    """Signed inside distance of the projected silhouette and the height (towards the viewer) of its
    front surface. Each lobe is computed only in its own box."""
    field = np.full(X.shape, -9.0)
    height = np.full(X.shape, -9.0)
    owner = np.full(X.shape, -1, dtype=int)
    pixel = abs(X[0, 1] - X[0, 0])
    for number, lobe in enumerate(lobes):
        cx, cy, cz = float(lobe.centre @ ex), float(lobe.centre @ ey), float(lobe.centre @ ez)
        ax, ay, az = float(lobe.axis @ ex), float(lobe.axis @ ey), float(lobe.axis @ ez)
        seen = math.sqrt(lobe.long ** 2 * (1 - az * az) + lobe.short ** 2 * az * az)
        depth = math.sqrt(lobe.long ** 2 * az * az + lobe.short ** 2 * (1 - az * az))
        tilt = math.atan2(-ax, ay) if abs(ax) + abs(ay) > 1e-6 else 0.0
        c, s = math.cos(tilt), math.sin(tilt)
        rows, cols = _box(X, Y, cx, cy, max(lobe.short, seen) * 1.7 + blend, pixel)
        x, y = X[rows, cols] - cx, Y[rows, cols] - cy
        u, v = x * c + y * s, -x * s + y * c
        k = np.sqrt((u / lobe.short) ** 2 + (v / seen) ** 2)
        field[rows, cols] = smooth_max(field[rows, cols], (1 - k) * lobe.short, blend)
        bump = np.where(k < 1, cz + depth * np.sqrt(np.clip(1 - k * k, 0, None)), cz - depth * (k - 1) * 3)
        h = height[rows, cols]
        top = (k < 1.6) & (bump > h)
        height[rows, cols] = np.where(top, bump, h)
        owner[rows, cols] = np.where(top, number, owner[rows, cols])
    if want_owner:
        return field, height, owner
    return field, height


def _box(X, Y, cx, cy, reach, pixel):
    """Index window of the grid around a point (to draw small things cheaply)."""
    xs, ys = X[0], Y[:, 0]
    i0 = int(np.searchsorted(xs, cx - reach - 2 * pixel))
    i1 = int(np.searchsorted(xs, cx + reach + 2 * pixel))
    j0 = int(np.searchsorted(-ys, -(cy + reach + 2 * pixel)))
    j1 = int(np.searchsorted(-ys, -(cy - reach - 2 * pixel)))
    return slice(max(j0, 0), min(j1, len(ys))), slice(max(i0, 0), min(i1, len(xs)))


def _local(P, frame):
    """Points in the frame of the matter (see `frame` in the module notes)."""
    if not frame:
        return P
    turn, shift = frame.get("turn", 0.0), np.asarray(frame.get("shift", (0, 0, 0)), dtype=float)
    c, s = math.cos(-turn), math.sin(-turn)
    x, y, z = P[..., 0], P[..., 1], P[..., 2]
    return np.stack([c * x + s * z, y, -s * x + c * z], axis=-1) - shift


def _cusps(P, seed):
    """Ridged noise in [-1, 1] over 3D points: sharp crests, round troughs. Subtracted from an edge
    it bites pointed notches and leaves pointed bits: a torn edge. Anchored in 3D, so every view of
    the same drawing shows the same notches."""
    r = rng("cusps", seed)
    total = 0.0
    for octave, frequency in enumerate((5.0, 11.0, 19.0)):  # finer notches only blur at cell size
        d, phase = unit(r.normal(size=3)), r.uniform(0, 2 * math.pi)
        total = total + (0.55 ** octave) * (1 - 2 * np.abs(np.sin(frequency * (P @ d) + phase)))
    return total / 1.6


def _wave(P, seed, amount):
    r = rng("wave", seed)
    total = 0.0
    for octave, frequency in enumerate((3.0, 7.0, 13.0)):
        d, phase = unit(r.normal(size=3)), r.uniform(0, 2 * math.pi)
        total = total + (0.6 ** octave) * np.sin(frequency * (P @ d) + phase)
    return amount * total


def _chain(X, Y, points, radii):
    """Signed distance (negative inside) to a chain of capsules with a radius per point."""
    best = np.full(X.shape, 9.0)
    for (ax, ay), (bx, by), ra, rb in zip(points[:-1], points[1:], radii[:-1], radii[1:]):
        dx, dy = bx - ax, by - ay
        length = dx * dx + dy * dy
        h = np.clip(((X - ax) * dx + (Y - ay) * dy) / max(length, 1e-12), 0, 1)
        best = np.minimum(best, np.hypot(X - (ax + h * dx), Y - (ay + h * dy)) - (ra + (rb - ra) * h))
    return best


def _polygon(X, Y, points):
    """Signed distance to a closed polygon (negative inside)."""
    points = np.asarray(points, float)
    d = np.full(X.shape, 9.0)
    inside = np.zeros(X.shape, dtype=bool)
    for i in range(len(points)):
        a, b = points[i], points[(i + 1) % len(points)]
        e = b - a
        h = np.clip(((X - a[0]) * e[0] + (Y - a[1]) * e[1]) / max(e @ e, 1e-12), 0, 1)
        d = np.minimum(d, np.hypot(X - (a[0] + h * e[0]), Y - (a[1] + h * e[1])))
        inside ^= ((a[1] > Y) != (b[1] > Y)) & (X < (b[0] - a[0]) * (Y - a[1]) / (b[1] - a[1] + 1e-12) + a[0])
    return np.where(inside, -d, d)


def render(drawing, angle=90.0, size=256, palette=None, window=WINDOW, oversample=2, seed=0, roll=0.0, blend=0.055, halo=0.04, basis=None):
    """Float RGBA image (row 0 at the top) of one drawing seen at `angle` (or along an explicit
    `basis` = (screen x, screen y, towards the viewer), for effects whose screen up is not their flow,
    such as an impact on a wall whose smoke rises)."""
    tones = {k: (np.array(v, float) / 255.0 if v is not None else None) for k, v in palette.items()}
    ex, ey, ez = basis if basis is not None else view(angle, roll)
    n = size * oversample
    x0, x1, y0, y1 = window
    X, Y = np.meshgrid(x0 + (np.arange(n) + 0.5) / n * (x1 - x0), y1 - (np.arange(n) + 0.5) / n * (y1 - y0))
    pixel = (x1 - x0) / n
    frame = drawing.get("frame")
    halo = drawing.get("halo", halo)

    body = drawing.get("body", [])
    if body:
        field, height, owner = _mass_field(body, X, Y, ex, ey, ez, blend, want_owner=True)
    else:
        field, height, owner = np.full(X.shape, -9.0), np.full(X.shape, -9.0), np.full(X.shape, -1)
    holes = drawing.get("holes", [])
    if holes and body:
        # negative space: lobes cut out of the mass (smoke opening up, a ring tearing): seen through
        hole_field, _ = _mass_field(holes, X, Y, ex, ey, ez, blend * 0.6)
        field = -smooth_max(-field, hole_field, blend * 0.5)
    H = np.where(height > -8, height, 0.0)
    P = X[..., None] * ex + Y[..., None] * ey + H[..., None] * ez  # 3D point of the front surface
    L = _local(P, frame)
    field = field + _wave(L, ("body", seed), drawing.get("wobble", 0.012))

    jag = drawing.get("jag")
    if jag and body:
        weight = ramp(jag["start"], jag["end"], P @ unit(jag["axis"]))
        bite = jag["amount"] * weight * np.clip(_cusps(L, ("jag", seed)), 0, None)
        field = np.where(np.abs(field) < jag["amount"] * 3, field - bite, field)

    inside = ramp(-pixel, pixel, field)
    has_halo = tones.get("halo") is not None
    glow = ramp(-halo, 0.0, field) * 0.8 if has_halo else np.zeros(X.shape)
    rgb = np.ones((n, n, 3)) * (tones["halo"] if has_halo else tones["body"])
    rgb = rgb * (1 - inside[..., None]) + tones["body"] * inside[..., None]
    alpha = np.maximum(inside, glow)

    def paint(mask, tone):
        nonlocal rgb
        rgb = rgb * (1 - mask[..., None]) + tones[tone] * mask[..., None]

    heat = drawing.get("heat")
    if heat and body and tones.get("hot") is not None:
        # Cel split of every lobe by the direction its surface faces: the faces that meet the oncoming
        # air (or the heat) are hot. Gives each lobe a volume and a direction, in two flat tones.
        centres = np.array([l.centre for l in body])
        axes = np.array([l.axis for l in body])
        shorts = np.array([l.short for l in body])
        longs = np.array([l.long for l in body])
        towards = np.array([unit(v) for v in heat["directions"]])
        o = np.clip(owner, 0, None)
        dvec = P - centres[o]
        along = (dvec * axes[o]).sum(axis=-1)
        acr = dvec - along[..., None] * axes[o]
        normal = acr / (shorts[o] ** 2)[..., None] + along[..., None] * axes[o] / (longs[o] ** 2)[..., None]
        normal = normal / (np.linalg.norm(normal, axis=-1, keepdims=True) + 1e-12)
        grain = L * np.asarray(heat.get("grain", (1.0, 1.0, 1.0)))  # < 1 along the flow: shapes streak with it
        facing = (normal * towards[o]).sum(axis=-1) + _wave(grain, ("heat", seed), heat.get("wobble", 0.12)) - heat.get("tear", 0.0) * np.clip(_cusps(grain, ("heat", seed)), 0, None)
        limit = heat.get("above", 0.3)
        paint(ramp(limit - 0.02, limit + 0.02, facing) * inside * (owner >= 0), "hot")

    shade = drawing.get("shade")
    if shade and tones.get("shade") is not None:
        grain = L * np.asarray(shade.get("grain", (1.0, 1.0, 1.0)))
        w = P @ unit(shade["axis"]) + _wave(grain, ("shade", seed), shade.get("wobble", 0.07)) - shade.get("tear", 0.0) * np.clip(_cusps(grain, ("shade", seed)), 0, None)
        paint(ramp(shade["at"] - 1.5 * pixel, shade["at"] + 1.5 * pixel, w) * inside, "shade")

    def draw_bands(tone):
        nonlocal alpha
        for band in drawing.get("bands", []):
            if band.tone != tone or tones.get(tone) is None:
                continue
            pts = np.array([(float(p @ ex), float(p @ ey)) for p in band.points])
            depth = np.array([float(p @ ez) for p in band.points])
            ii = np.clip(((pts[:, 0] - x0) / (x1 - x0) * n).astype(int), 0, n - 1)
            jj = np.clip(((y1 - pts[:, 1]) / (y1 - y0) * n).astype(int), 0, n - 1)
            front = depth >= H[jj, ii] - 0.06
            widths = np.asarray(band.widths, dtype=float).copy()
            if band.mode == "surface":
                facing = np.clip(band.normals @ ez, 0, 1) if band.normals is not None else np.ones(len(pts))
                widths = widths * (0.3 + 0.7 * facing) * ramp(0.12, 0.4, facing)  # thins as it turns away
                ok = front & (widths > pixel * 0.6)
            else:
                ok = front | (field[jj, ii] < 0)
            run = []
            for i in range(len(pts) + 1):
                if i < len(pts) and ok[i]:
                    run.append(i)
                    continue
                if len(run) >= 2:
                    seg, radii = pts[run], widths[run] / 2
                    cx, cy = seg[:, 0].mean(), seg[:, 1].mean()
                    span = float(np.max(np.hypot(seg[:, 0] - cx, seg[:, 1] - cy))) + float(radii.max())
                    rows, cols = _box(X, Y, cx, cy, span, pixel)
                    cover = ramp(pixel, -pixel, _chain(X[rows, cols], Y[rows, cols], seg, radii))
                    if band.mode == "surface":
                        cover = cover * ramp(0.0, 3 * pixel, field[rows, cols])  # never reaches the silhouette
                    mask = np.zeros(X.shape)
                    mask[rows, cols] = cover
                    paint(mask, tone)
                    if band.mode == "free":
                        alpha = np.maximum(alpha, mask)
                run = []

    draw_bands("streak")

    core = drawing.get("core", [])
    if core and tones.get("core") is not None:
        core_field, core_height = _mass_field(core, X, Y, ex, ey, ez, blend * 0.7)
        core_field = core_field + _wave(L, ("core", seed), 0.014) + 0.012 * _cusps(L, ("core", seed))
        cover = ramp(-1.5 * pixel, 1.5 * pixel, core_field) * ramp(0.0, 0.05, field)
        thickness = H - core_height  # how much body lies in front of the core here
        limit = drawing.get("core_depth", 0.45)
        cover = cover * ramp(limit + 0.012, limit - 0.012, thickness)  # a crisp region, never a soft spot
        behind = drawing.get("core_behind")
        if behind is not None:  # only where the visible surface is the back of the mass (not through a hot front)
            cover = cover * ramp(behind - 0.02, behind + 0.02, P @ Y_AXIS)
        paint(cover, "core")

    draw_bands("band")

    for fragment in drawing.get("fragments", []):
        if tones.get(fragment.tone) is None:
            continue
        c2 = np.array((float(fragment.centre @ ex), float(fragment.centre @ ey)))
        h2 = np.array((float(fragment.heading @ ex), float(fragment.heading @ ey)))
        stretch = float(np.linalg.norm(h2))
        h2 = h2 / stretch if stretch > 1e-3 else np.array((0.0, 1.0))
        side = np.array((-h2[1], h2[0]))
        r = rng("fragment", fragment.seed)
        corners = []
        for k in range(fragment.sides):
            a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / fragment.sides
            radius = fragment.size * r.uniform(0.55, 1.0)
            corners.append(c2 + h2 * math.cos(a) * radius * (1.0 + 1.4 * stretch) + side * math.sin(a) * radius)
        rows, cols = _box(X, Y, c2[0], c2[1], fragment.size * 2.6, pixel)
        mask = np.zeros(X.shape)
        mask[rows, cols] = ramp(pixel, -pixel, _polygon(X[rows, cols], Y[rows, cols], corners))
        paint(mask, fragment.tone)
        alpha = np.maximum(alpha, mask)

    rgba = np.dstack([rgb, alpha])
    if oversample > 1:
        rgba = rgba.reshape(size, oversample, size, oversample, 4).mean(axis=(1, 3))
    return rgba


def transform(drawing, scale=1.0, offset=(0.0, 0.0, 0.0)):
    """The same drawing scaled around the origin and moved (positions and sizes; directions kept)."""
    offset = np.asarray(offset, dtype=float)
    out = dict(drawing)
    for key in ("body", "core", "holes"):
        if key in drawing:
            out[key] = [l._replace(centre=l.centre * scale + offset, short=l.short * scale, long=l.long * scale) for l in drawing[key]]
    if "bands" in drawing:
        out["bands"] = [b._replace(points=np.asarray(b.points) * scale + offset, widths=np.asarray(b.widths) * scale) for b in drawing["bands"]]
    if "fragments" in drawing:
        out["fragments"] = [f._replace(centre=f.centre * scale + offset, size=f.size * scale) for f in drawing["fragments"]]
    for key, field in (("jag", ("start", "end", "amount")), ("shade", ("at",))):
        if key in drawing:
            spec = dict(drawing[key])
            axis = unit(spec["axis"])
            for name in field:
                spec[name] = spec[name] * scale + (float(offset @ axis) if name != "amount" else 0.0)
            out[key] = spec
    return out


def mix(palette_a, palette_b, t):
    """A palette between two (per tone, in RGB): for a colour change across a few drawings."""
    out = {}
    for key in set(palette_a) | set(palette_b):
        a, b = palette_a.get(key), palette_b.get(key)
        if a is None or b is None:
            out[key] = b if t >= 0.5 else a
        else:
            out[key] = tuple(float(x + (y - x) * t) for x, y in zip(a, b))
    return out


def render_layers(layers, **settings):
    """Several masses with their own palettes, composited back to front: [(drawing, palette), ...]."""
    out = None
    for drawing, palette in layers:
        image = render(drawing, palette=palette, **settings)
        if out is None:
            out = image
            continue
        a = image[..., 3:4]
        out = np.dstack([out[..., :3] * (1 - a) + image[..., :3] * a, 1 - (1 - out[..., 3]) * (1 - image[..., 3])])
    return out
