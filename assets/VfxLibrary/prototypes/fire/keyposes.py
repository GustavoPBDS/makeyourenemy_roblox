"""Generation 2, iteration B: a fireball as a CYCLE OF CONTRASTING KEY POSES, drawn flat.

Iteration A (lobes.py, kept for comparison) moved the lobes continuously and shaded them like a 3D
surface. Two things measured on the reference contradicted it (docs/art-production/GENERATION_2.md,
section 9):
  1. The reference fireball (FS-12, wide shot, consecutive frames) is not a continuous motion. It
     cycles through about FOUR very different key drawings (cumulus, diagonal stretch, compact ball,
     umbrella arc with a bay under it), about 0.33 s per cycle, and repeats them with small changes.
     Yoshida draws his fireball the same way: 3-4 key drawings repeated, "on 2s" [LIVRO p.21].
     Measured: 1 - overlap between consecutive drawings = 0.40 in the reference, 0.19 in iteration A.
  2. The body is FLAT colour. The volume comes from the lobed silhouette and from soft, elongated
     darker petals that point from one off-centre focus into the big lobes, with a dark core at the
     focus [CLIPE FS-12 @6.0]. Surface shading made iteration A look like a gummy sweet.

So, two halves as before, both new:

  MOTION  drawing(index) -> list of Lobe in 3D. The same seven lobes ("identities") are re-arranged
          by a pose: spread, stretch along an axis, bend into an arc, swirl around the axis. ORDER
          lists the poses of one cycle; each cycle of the loop repeats them with different tilts and
          sizes, so nothing repeats exactly but the rhythm is a cycle, as in the reference.
          The flow (wake) is +y: in flight, stretching goes backwards and the umbrella opens to the back.
  LOOK    render(lobes, angle) -> RGBA. Silhouette of the fused lobes seen at `angle` (0 = from the
          caster, behind the fireball; 90 = from the side; 180 = from the target), with a hand-drawn
          wobble, flicks on the edge and a soft halo outside it. Inside: flat body, petals, core.
          PALETTES["idle"] is the reference look (yellow body, red petals); PALETTES["flight"] is
          the inverted look the reference uses at speed (red body, near-black core, yellow rim and
          ribbons peeling off the trailing side), which also contrasts far more with the pale arena.

Every drawing of every angle comes from the same lobes, so the sheets of different angles agree and
can be cross-faded (impostor atlas, make_keyposes.py). The lobes can also be built as meshes.
"""
import math
import os
import sys
import zlib
from collections import namedtuple

import numpy as np

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib")))
import mye_draw as d  # noqa: E402

LOOP = 12  # drawings in the loop: 3 cycles of 4 key poses; at 12 per second, one second (the longest flight)
ORDER = ["cumulus", "diagonal", "compact", "umbrella"]
POSES = {
    # spread: lobes' distance from the heart. stretch: along the pose axis (volume kept).
    # bend: lobes far from the axis are pushed back, near ones forward -> an arc with a bay behind.
    # swirl: turn around the axis, growing towards the back. heart: size of the central lobe.
    "cumulus": dict(spread=0.62, stretch=1.0, bend=0.0, swirl=0.6, heart=1.0, tilt=0.35),
    "diagonal": dict(spread=0.6, stretch=1.7, bend=0.15, swirl=0.25, heart=0.9, tilt=0.6),
    "compact": dict(spread=0.36, stretch=0.82, bend=0.0, swirl=0.9, heart=1.1, tilt=0.2),
    # The umbrella is built differently (_umbrella): the lobes ride an arc that bulges forwards, and
    # the inside of the arc, behind it, is the empty bay. spread = radius of the arc.
    "umbrella": dict(spread=0.86, stretch=1.0, bend=0.0, swirl=0.1, heart=0.6, tilt=0.3, arc=True),
}
IDENTITIES = [0.43, 0.39, 0.35, 0.32, 0.29, 0.26, 0.22]  # radii of the seven lobes around the heart
HEART = 0.39
TOUCH = 0.82  # a lobe is pulled in until it overlaps a lobe already placed by this share of their radii
FOCUS = np.array((0.0, 0.1, 0.0))  # where the petals converge: a little behind the head
Lobe = namedtuple("Lobe", "centre short long axis kind")

PALETTES = {
    "idle": {"body": (255, 212, 20), "halo": (236, 126, 22), "petal": (238, 86, 40), "core": (118, 20, 24), "rim": None, "detail": (255, 212, 20)},
    "flight": {"body": (236, 66, 34), "halo": (255, 184, 36), "petal": (156, 24, 22), "core": (44, 8, 12), "rim": (255, 206, 46), "detail": (255, 206, 46)},
}


def rng(*key):
    return np.random.default_rng(zlib.crc32(repr(key).encode()))


def _unit(v):
    return v / np.linalg.norm(v)


def _rotate(v, axis, angle):
    axis = _unit(axis)
    return v * math.cos(angle) + np.cross(axis, v) * math.sin(angle) + axis * float(axis @ v) * (1 - math.cos(angle))


def drawing(index, seed=0, flow=True):
    """The lobes of one drawing of the loop."""
    cycle, key = divmod(index % LOOP, len(ORDER))
    pose = POSES[ORDER[key]]
    setup = rng("identities", seed)
    variant = rng("cycle", seed, cycle)
    jitter = rng("drawing", seed, index)
    wake = np.array((0.0, 1.0, 0.0))

    # The pose axis: the wake, tilted a little differently every time (or anywhere, when idle).
    side = _unit(np.array((math.cos(variant.uniform(0, 2 * math.pi)), 0.0, math.sin(variant.uniform(0, 2 * math.pi)))))
    if flow:
        axis = _unit(_rotate(wake, np.cross(wake, side), pose["tilt"] * variant.choice([-1, 1]) * variant.uniform(0.6, 1.0)))
    else:
        axis = _unit(jitter.normal(size=3))
    swirl = pose["swirl"] * variant.choice([-1, 1])
    if pose.get("arc"):
        return _umbrella(pose, axis, variant, jitter, cycle)

    # Fixed directions of the identities, biased towards the back (a fireball trails).
    golden = math.pi * (3 - math.sqrt(5))
    k = pose["stretch"]
    # The heart stretches with the pose, so a stretched drawing stays one body (no snowman).
    heart = HEART * pose["heart"] * variant.uniform(0.9, 1.1)
    out = [Lobe(axis * (k - 1) * 0.18 + jitter.uniform(-0.02, 0.02, 3), heart / k**0.3, heart * k**0.85, axis, "heart")]
    for i, radius in enumerate(IDENTITIES):
        y = 1 - (i + 0.5) / len(IDENTITIES) * 1.6  # from the back (+y) round to the front
        r = math.sqrt(max(0.0, 1 - y * y))
        theta = golden * i + setup.uniform(0, 2 * math.pi)
        direction = _unit(np.array((r * math.cos(theta), 0.35 + 0.65 * y, r * math.sin(theta))) + setup.normal(0, 0.15, 3))
        p = direction * pose["spread"] * variant.uniform(0.75, 1.15)
        along = float(p @ axis)
        across = p - along * axis
        # Stretch along the axis, keeping the head in place (only the back stretches), thin across.
        along = along * k + (k - 1) * 0.15
        across = across / math.sqrt(k)
        # Bend: far lobes back, near ones forward -> an arc open to the back, with a bay.
        reach = float(np.linalg.norm(across)) / max(pose["spread"], 1e-6)
        along += pose["bend"] * pose["spread"] * (0.9 * reach * reach - 0.45)
        p = across + along * axis
        p = _rotate(p, axis, swirl * (0.4 + along))
        size = radius * variant.uniform(0.75, 1.25) * (1.1 if pose["bend"] > 0.5 and reach > 0.6 else 1.0)
        out.append(Lobe(p + jitter.uniform(-0.03, 0.03, 3), size / k**0.25, size * k**0.55, _unit(axis + jitter.normal(0, 0.25, 3)), "lobe"))
    return _fit(_connect(out))


MARGIN = 0.3  # room left in the cell for the flicks and ribbons drawn on top of the lobes


def _fit(lobes):
    """Shrinks a drawing around the head if, seen from any angle, it would leave the cell. Every
    angle is a row of the same atlas, so a drawing must fit all of them."""
    x0, x1, y0, y1 = WINDOW
    scale = 1.0
    for angle in range(0, 181, 15):
        ex, ey, _ = view(angle)
        for lobe in lobes:
            reach = lobe.long
            cx, cy = float(lobe.centre @ ex), float(lobe.centre @ ey)
            for limit, value in ((x1 - MARGIN, cx + reach), (-(x0 + MARGIN), -(cx - reach)), (y1 - MARGIN, cy + reach), (-(y0 + MARGIN), -(cy - reach))):
                if value > limit:
                    scale = min(scale, limit / value)
    if scale >= 1.0:
        return lobes
    return [l._replace(centre=l.centre * scale, short=l.short * scale, long=l.long * scale) for l in lobes]


ARC_PLANES = [10, 75, 160]  # degrees around the flight axis, one per cycle (see _umbrella)


def _umbrella(pose, axis, variant, jitter, cycle):
    """The arc drawing of the cycle: an arch of lobes, apex at the head, both ends swept back, and
    nothing inside the arch. An arch seen edge-on is just a blob, so its plane is turned on purpose,
    one angle per cycle (ARC_PLANES): wide from the side in two cycles, wide from the caster in the
    other. Every camera gets the bay at some point of the loop."""
    beta = math.radians(ARC_PLANES[cycle % len(ARC_PLANES)] + variant.uniform(-10, 10))
    wanted = np.array((math.cos(beta), 0.0, math.sin(beta)))
    across = _unit(wanted - float(wanted @ axis) * axis)
    radius = pose["spread"] * variant.uniform(0.9, 1.1)
    centre = axis * radius * 0.92  # the circle the arc belongs to sits behind the head
    span = math.radians(variant.uniform(68, 82))
    lean = variant.uniform(-0.25, 0.25)  # one end longer than the other
    out = [Lobe(jitter.uniform(-0.02, 0.02, 3), HEART * pose["heart"], HEART * pose["heart"] * 1.15, axis, "heart")]
    count = len(IDENTITIES)
    for i, size in enumerate(IDENTITIES):
        side = 1 if i % 2 else -1
        step = (i // 2 + 1) / ((count + 1) // 2)
        angle = side * span * step * (1 + lean * side)
        point = centre - axis * radius * math.cos(angle) + across * radius * math.sin(angle)
        tangent = _unit(axis * math.sin(angle) * side + across * math.cos(angle) * side)
        thin = 1 - 0.62 * step  # the arch thins to tongues at its ends: that is what opens the bay
        out.append(Lobe(point + jitter.uniform(-0.03, 0.03, 3), size * thin * variant.uniform(0.85, 1.1), size * thin * 1.9, tangent, "lobe"))
    return _fit(_connect(out))


def _nearest_on(lobe, point):
    """Nearest point to `point` on the segment that runs along a lobe's long axis."""
    half = max(0.0, lobe.long - lobe.short)
    t = float(np.clip((point - lobe.centre) @ lobe.axis, -half, half))
    return lobe.centre + lobe.axis * t


def _connect(lobes):
    """Chain connectivity: placed from the heart outwards, each lobe must overlap a lobe already
    placed; if it does not, it slides towards the nearest one. Arcs and stretches survive, loose
    balls do not (the reference body is always one piece)."""
    placed = [lobes[0]]
    for lobe in sorted(lobes[1:], key=lambda l: float(np.linalg.norm(l.centre))):
        best, gap, anchor = None, None, None
        for other in placed:
            q = _nearest_on(other, lobe.centre)
            distance = float(np.linalg.norm(lobe.centre - q))
            limit = TOUCH * (other.short + lobe.short)
            if best is None or distance - limit < gap:
                best, gap, anchor = other, distance - limit, q
        if gap > 0:
            direction = (lobe.centre - anchor) / (np.linalg.norm(lobe.centre - anchor) + 1e-9)
            lobe = lobe._replace(centre=anchor + direction * TOUCH * (best.short + lobe.short))
        placed.append(lobe)
    return placed


def as_dicts(lobes):
    return [{"centre": [float(v) for v in l.centre], "short": float(l.short), "long": float(l.long), "axis": [float(v) for v in l.axis], "kind": l.kind} for l in lobes]


def view(angle):
    """Screen x, screen y and towards-the-viewer, for a view `angle` degrees from the wake.
    Screen y is always the wake projected on the screen (so a sprite can be turned to match it)."""
    a = math.radians(angle)
    return np.array((1.0, 0, 0)), np.array((0, math.sin(a), -math.cos(a))), np.array((0, math.cos(a), math.sin(a)))


WINDOW = (-1.45, 1.45, -1.05, 1.85)  # the same for every angle: the head is always at the same pixel


def head_pixel(size):
    """Where the head (origin) falls in a cell of `size` pixels: the anchor for the game."""
    x0, x1, y0, y1 = WINDOW
    return ((0 - x0) / (x1 - x0) * size, (y1 - 0) / (y1 - y0) * size)


def _smooth_max(a, b, k):
    h = np.clip(k - np.abs(a - b), 0, None) / k
    return np.maximum(a, b) + h * h * k * 0.25


def _ramp(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _inside(base, points, margin):
    """Shrinks a stroke towards its base until every point is `margin` inside the cell.
    (The fraction is measured from the base: measuring it from the centre of the cell, as a first
    version did, lets strokes that start near the edge still leave it.)"""
    x0, x1, y0, y1 = WINDOW
    keep = 1.0
    for p in points:
        for value, low, high, start in ((p[0], x0 + margin, x1 - margin, base[0]), (p[1], y0 + margin, y1 - margin, base[1])):
            if value > high and value > start:
                keep = min(keep, max(0.0, (high - start) / (value - start)))
            if value < low and value < start:
                keep = min(keep, max(0.0, (start - low) / (start - value)))
    return [base + (np.asarray(p) - base) * keep for p in points]


def _wobble(X, Y, seed, amount):
    r = rng("wobble", seed)
    total = 0.0
    for octave, scale in enumerate((3.0, 7.0, 13.0)):
        angle, phase = r.uniform(0, 2 * math.pi), r.uniform(0, 2 * math.pi)
        total = total + (0.6 ** octave) * np.sin(scale * (X * math.cos(angle) + Y * math.sin(angle)) + phase)
    return amount * total


def render(lobes, angle=90.0, size=256, palette="flight", index=0, seed=0, oversample=2, blend=0.06, halo=0.075, petals=True):
    """RGBA drawing (float, row 0 at the top)."""
    tones = {name: (np.array(c, dtype=float) / 255.0 if c is not None else None) for name, c in PALETTES[palette].items()}
    ex, ey, ez = view(angle)
    n = size * oversample
    x0, x1, y0, y1 = WINDOW
    X, Y = np.meshgrid(x0 + (np.arange(n) + 0.5) / n * (x1 - x0), y1 - (np.arange(n) + 0.5) / n * (y1 - y0))
    pixel = (x1 - x0) / n

    field = np.full((n, n), -9.0)
    projected = []
    for lobe in lobes:
        cx, cy = float(lobe.centre @ ex), float(lobe.centre @ ey)
        ax, ay, az = float(lobe.axis @ ex), float(lobe.axis @ ey), float(lobe.axis @ ez)
        seen = math.sqrt(lobe.long**2 * (1 - az * az) + lobe.short**2 * az * az)
        tilt = math.atan2(-ax, ay) if abs(ax) + abs(ay) > 1e-6 else 0.0
        c, s = math.cos(tilt), math.sin(tilt)
        u, v = (X - cx) * c + (Y - cy) * s, -(X - cx) * s + (Y - cy) * c
        inside = (1 - np.sqrt((u / lobe.short) ** 2 + (v / seen) ** 2)) * lobe.short
        field = _smooth_max(field, inside, blend)
        projected.append((cx, cy, lobe.short, seen, tilt, lobe.kind))
    field = field + _wobble(X, Y, (seed, index), 0.012)

    wake2 = np.array((float(np.array((0, 1.0, 0)) @ ex), float(np.array((0, 1.0, 0)) @ ey)))
    draw = rng("details", seed, index)

    # Tongues: short, blunt, curling bulges on the edge, leaning back with the flow. Their tips stay
    # round: sharp tips read as thorns (seen against the reference, iteration B, third pass).
    gy, gx = np.gradient(field, pixel)
    edge_points = np.argwhere((np.abs(field) < pixel * 1.5))
    flicks = np.full((n, n), -9.0)
    if len(edge_points):
        for _ in range(draw.integers(2, 5)):
            py, px = edge_points[draw.integers(len(edge_points))]
            base = np.array((X[py, px], Y[py, px]))
            normal = -np.array((gx[py, px], -gy[py, px]))
            normal = normal / (np.linalg.norm(normal) + 1e-9)
            heading = _unit(normal + 1.1 * wake2 + draw.normal(0, 0.3, 2))
            length = draw.uniform(0.1, 0.2)
            width = draw.uniform(0.06, 0.09)
            curl = np.array((-heading[1], heading[0])) * draw.uniform(-0.09, 0.09)
            points = _inside(base, [base - heading * 0.06, base + heading * length * 0.55 + curl, base + heading * length + curl * 1.8], width + 0.04)
            stroke = d.stroke(X, Y, points, width, width * 0.45, taper=1.0)
            flicks = np.maximum(flicks, -stroke)
    body_field = np.maximum(field, flicks)

    body = _ramp(-pixel, pixel, body_field)
    glow = _ramp(-halo, 0.0, body_field) * 0.85  # soft halo outside: a falloff, not an outline
    rgb = np.ones((n, n, 3)) * tones["halo"]
    rgb = rgb * (1 - body[..., None]) + tones["body"] * body[..., None]

    # Petals: soft, elongated, curved; from the focus towards each big lobe. Only where it is thick.
    fx, fy = float(FOCUS @ ex), float(FOCUS @ ey)
    thick = _ramp(0.02, 0.1, field)
    petal = np.zeros((n, n))
    if petals:
        # The five biggest lobes get a petal: broad soft shapes spread over the mass, like the
        # blossom of the reference, not a starburst and not a single spot in the middle.
        big = sorted([p for p in projected if p[5] == "lobe"], key=lambda p: -p[2])[:5]
        for cx, cy, short, seen, _, kind in big:
            dx, dy = cx - fx, cy - fy
            length = math.hypot(dx, dy)
            if length < 0.1:
                continue
            ux, uy = dx / length, dy / length
            mid = 0.56 + draw.uniform(-0.06, 0.1)
            px_, py_ = fx + dx * mid, fy + dy * mid
            # Sized so the dark share of the interior matches the reference (form_metrics "patches"
            # ~0.2): spread out like a blossom, but not bigger.
            a = length * draw.uniform(0.44, 0.56) + 0.13
            b = short * draw.uniform(0.46, 0.64)
            curve = draw.uniform(-0.8, 0.8)  # petals follow the curvature of the lobe [LIVRO p.22]
            u = (X - px_) * ux + (Y - py_) * uy
            v = -(X - px_) * uy + (Y - py_) * ux - curve * u * u
            taper = 1 - 0.45 * np.clip(-u / a, 0, 1)  # narrower towards the focus: a petal, not an ellipse
            e = 1 - np.sqrt((u / a) ** 2 + (v / (b * taper)) ** 2)
            petal = np.maximum(petal, _ramp(0.0, 0.55, e) * draw.uniform(0.8, 1.0))
        petal = petal * thick
        rgb = rgb * (1 - petal[..., None]) + tones["petal"] * petal[..., None]
        core_r = 0.13 if palette == "idle" else 0.2
        core = _ramp(core_r, core_r * 0.25, np.hypot(X - fx - draw.uniform(-0.03, 0.03), (Y - fy) * 0.85)) * thick
        rgb = rgb * (1 - core[..., None]) + tones["core"] * core[..., None]

    alpha = np.maximum(body, glow)
    if tones["rim"] is not None:
        # A rim of varying width, thick on the trailing side, nothing at the front: not an outline.
        normal_x, normal_y = -gx, gy
        norm = np.hypot(normal_x, normal_y) + 1e-9
        trailing = np.clip((normal_x * wake2[0] + normal_y * wake2[1]) / norm, -1, 1)
        # Where the wake points at the viewer (angle near 0 or 180) there is no trailing side on the
        # screen: the rim then goes to the outer edge all round, thin, broken by the wobble.
        facing_wake = float(np.linalg.norm(wake2))
        lean = trailing * facing_wake + (1 - facing_wake) * 0.05  # seen along the flight: a broken rim, not a ring
        width = 0.13 * np.clip(lean + 0.05, 0, None) + _wobble(X, Y, (seed, index, "rim"), 0.03)
        rim = body * (1 - _ramp(width * 0.75, width, body_field)) * (width > 0.008)
        rgb = rgb * (1 - rim[..., None]) + tones["rim"] * rim[..., None]
        # Ribbons: crisp tapering bands that first hug the mass along its edge, then peel off to the
        # back in an S [CLIPE FS-12 @10.9]. The long ones behind the fireball are Trails in the game.
        ribbon = np.full((n, n), -9.0)
        candidates = [p for p in edge_points[draw.permutation(len(edge_points))[:300]] if lean[p[0], p[1]] > 0.2] if len(edge_points) else []
        if candidates:  # one or two, from the same side: a pair would read as horns
            first = candidates[0]
            same_side = [p for p in candidates if (X[p[0], p[1]] - X[first[0], first[1]]) * (X[first[0], first[1]] + 1e-6) >= 0 and np.hypot(X[p[0], p[1]] - X[first[0], first[1]], Y[p[0], p[1]] - Y[first[0], first[1]]) > 0.15]
            candidates = [first] + same_side[:draw.integers(0, 2)]
        for py, px in candidates:
            base = np.array((X[py, px], Y[py, px]))
            outward = np.array((normal_x[py, px], normal_y[py, px])) / norm[py, px]
            tangent = np.array((-outward[1], outward[0])) * draw.choice([-1, 1])
            back = wake2 / facing_wake if facing_wake > 0.2 else outward
            length = draw.uniform(0.45, 0.85)
            points = [
                base - tangent * 0.12 - outward * 0.02,  # starts on the body, along the edge
                base + tangent * length * 0.25 + outward * 0.04,
                base + _unit(tangent + 1.4 * back) * length * 0.6 + outward * 0.1,
                base + _unit(0.4 * tangent + back) * length + _unit(np.array((-back[1], back[0]))) * draw.uniform(-0.12, 0.12),
            ]
            # A ribbon must end inside the cell (a cut ribbon bleeds into the next flipbook frame).
            band = draw.uniform(0.07, 0.1)
            points = _inside(base, points, band + 0.05)
            # A band, not a horn: it keeps its width most of the way (taper < 1) and only then points.
            ribbon = np.maximum(ribbon, -d.stroke(X, Y, points, band, 0.0, taper=0.55, belly=0.015))
        strip = _ramp(-pixel, pixel, ribbon)
        rgb = rgb * (1 - strip[..., None]) + tones["rim"] * strip[..., None]
        alpha = np.maximum(alpha, strip)

    # Dabs: a few small IRREGULAR bits torn off the edge and carried back: two or three tiny blobs
    # melted together and roughened, so none is a ball and none is a needle.
    chips = np.full((n, n), -9.0)
    if len(edge_points):
        for _ in range(draw.integers(2, 6)):
            py, px = edge_points[draw.integers(len(edge_points))]
            heading = _unit(np.array((X[py, px], Y[py, px])) * 0.6 + wake2 + draw.normal(0, 0.4, 2))
            start = np.array((X[py, px], Y[py, px])) + heading * draw.uniform(0.08, 0.22)
            dab = draw.uniform(0.018, 0.032)
            if abs(start[0]) > x1 - 0.12 or start[1] > y1 - 0.12 or start[1] < y0 + 0.12:
                continue  # it would leave the cell: a loose bit is simply not drawn
            parts = [d.circle(X, Y, *(start + heading * dab * k + draw.normal(0, dab * 0.6, 2)), dab * draw.uniform(0.6, 1.0)) for k in range(draw.integers(2, 4))]
            chips = np.maximum(chips, -d.melt(parts, dab * 0.6) - _wobble(X, Y, (seed, index, "dab", float(start[0])), dab * 0.25))
    sliver = _ramp(-pixel, pixel, chips) * (body_field < 0)
    rgb = rgb * (1 - sliver[..., None]) + tones["detail"] * sliver[..., None]
    alpha = np.maximum(alpha, sliver)

    rgba = np.dstack([rgb, alpha])
    if oversample > 1:
        rgba = rgba.reshape(size, oversample, size, oversample, 4).mean(axis=(1, 3))
    return rgba
