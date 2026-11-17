"""Lightning (visual branch of Fire): the procedural discharge and its drawings. Art study, not a skill.

The bolt is GEOMETRY, not a drawing: a hierarchy of polylines in 3D with a width at every vertex,
regenerated for every drawing. In Roblox each segment is a Beam between two Attachments (Width0 /
Width1 = the widths of its two vertices, FaceCamera, a band texture across V). Seen from any camera the
Beams stay camera-facing, so no impostor is needed. This module is the reference implementation of
that generator; the rules come from the references (docs/art-production/lightning/STUDY.md):

  CHANNEL   few long STRAIGHT segments (5-7) with ABRUPT changes of direction: lengths uneven, most
            turns small, one or two sharp; never a uniform zigzag [LIVRO p.187-192; CLIPE LD-13 @5.9].
            Both ends fixed (it leaves the hand and lands on the target); the course between them is a
            family: drawings of one strike share the low-frequency course and differ in the details
            [LIVRO p.188-189, C-1..C-3].
  WIDTH     changes along the channel: thick where it leaves and lands, thinner in between, a little
            irregular per vertex; the manga style is a band, not a line [LIVRO p.187, p.191 E-1..E-3].
  BRANCHES  1-3, only from turns, on the outer side of the turn, angled forwards, half the width and
            tapering to a point; a rare twig on a branch. Branches never cross the channel or each other
            (crossing thin parts reads as a break and kills the motion) [LIVRO p.186]. Later drawings of
            a strike may have more branches than the first [LIVRO p.190, D-1 -> D-2].
  TIMING    nothing, then the whole bolt at once (it does not grow); 3 different drawings, then the last
            holds and fades [LIVRO p.187-188 time sheets].
  CRAWL     electricity running over a surface or a body: smooth thick wavy bands that hug it, redrawn
            every frame, with bright beads [CLIPE LT-03 @23.4, LD-13 @5.9].
  PREP      short jagged arcs jumping between charge points around the emitter [NOTA LT-01, LT-07].

    b = bolt(a, b_end, strike_seed=1, drawing=0)      # -> {"channel": (points, widths), "branches": [...]}
    for points, widths in polylines(b): ...           # every polyline of the hierarchy
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
from mye_mass import _chain, ramp, rng, unit  # noqa: E402  (shared kit, read-only use)

# Three tones: core, rim, outline (the outline holds the bolt against the light arena floor).
# Colour is NOT the identity of Lightning (owner, 2026-11-16): each skill chooses its palette.
PALETTES = {
    "cyan": {"core": (255, 255, 255), "rim": (110, 214, 255), "outline": (18, 44, 96)},
    "amber": {"core": (255, 255, 240), "rim": (255, 196, 70), "outline": (96, 34, 10)},
    "violet": {"core": (255, 250, 255), "rim": (196, 132, 255), "outline": (48, 16, 84)},
}
BAND = {"outline": 1.0, "rim": 0.82, "core": 0.48}  # share of the full width each tone covers (white dominates)


def _frame(direction):
    d = unit(direction)
    helper = np.array((0.0, 0.0, 1.0)) if abs(d[2]) < 0.9 else np.array((1.0, 0.0, 0.0))
    u = unit(np.cross(d, helper))
    return d, u, np.cross(d, u)


def channel(a, b, strike_seed, drawing, segments=None, amplitude=0.12, sharp=1, max_offset=None):
    """Vertices of the main channel from a to b. The strike seed fixes the course (low frequency); the
    drawing changes the details. Returns points (n, 3).
    max_offset (studs) caps the sideways excursion of a long bolt: seen from behind the caster, depth
    shortens the bolt but not its sideways offsets, and a 3-stud detour reads as a hook."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    length = float(np.linalg.norm(b - a))
    if max_offset is not None:
        amplitude = min(amplitude, max_offset / max(length, 1e-6))
    d, u, w = _frame(b - a)
    course = rng("course", strike_seed)
    detail = rng("detail", strike_seed, drawing)
    n = segments or int(course.integers(5, 8))
    # uneven segment lengths: some long, some short (not a uniform zigzag)
    weights = course.uniform(0.5, 1.6, n) * detail.uniform(0.8, 1.25, n)
    t = np.concatenate([[0.0], np.cumsum(weights) / weights.sum()])
    # the course: one broad bend for the whole strike
    bend_dir = course.normal(size=2)
    bend_dir /= np.linalg.norm(bend_dir) + 1e-9
    bend = course.uniform(0.04, 0.1) * length * (amplitude / 0.12)
    points = []
    previous = np.zeros(2)
    # where the abrupt turns are belongs to the strike (the drawings of one strike share it)
    kick_at = set(rng("kick", strike_seed).choice(np.arange(1, n), size=min(sharp, n - 1), replace=False).tolist()) if n > 2 else set()
    for k, tk in enumerate(t):
        if k == 0 or k == n:
            offset = np.zeros(2)
        else:
            taper = math.sin(math.pi * tk) ** 0.6  # the ends stay on the hand and on the target
            jitter = course.normal(size=2) * amplitude * length * 0.6 + detail.normal(size=2) * amplitude * length * 0.12
            offset = previous * 0.35 + jitter * taper  # correlated: not a back-and-forth zigzag; the course is the strike's
            if k in kick_at:  # one abrupt change of direction
                kick = rng("kick dir", strike_seed, k).normal(size=2) + detail.normal(size=2) * 0.15
                offset = offset + kick / (np.linalg.norm(kick) + 1e-9) * amplitude * length * 0.9 * taper
            offset = offset + bend_dir * bend * math.sin(math.pi * tk)
        previous = offset
        points.append(a + d * length * tk + u * offset[0] + w * offset[1])
    return jag(np.array(points), (strike_seed, drawing), length * 0.022)


def jag(points, seed, size):
    """The second scale of the references: small irregular teeth along each long straight run (the
    lines of Yoshida p.188-192 and LD-13 are jagged in detail, straight in the large). Each run is
    split into 2-4 pieces with small offsets; long runs stay mostly straight."""
    r = rng("jag", seed)
    out = [points[0]]
    for a, b in zip(points[:-1], points[1:]):
        d = b - a
        run = float(np.linalg.norm(d))
        if run < 1e-6:
            continue
        _, u, w = _frame(d)
        pieces = int(np.clip(round(run / (size * 9)), 1, 4))
        for k in range(1, pieces):
            s = k / pieces + r.uniform(-0.12, 0.12) / pieces
            offset = (u * r.normal() + w * r.normal()) * size
            out.append(a + d * s + offset)
        out.append(b)
    return np.array(out)


def widths_along(points, base, strike_seed, drawing, end_scale=1.0, start_scale=1.0):
    """Thick where it leaves and where it lands, thinner in between, uneven: a band that swells and
    pinches (the manga lightning of Yoshida p.191-192), not a tube of constant width."""
    r = rng("widths", strike_seed, drawing)
    t = np.linspace(0, 1, len(points))
    profile = 0.55 + 0.45 * (np.abs(2 * t - 1) ** 1.4)
    swell = 1 + 0.35 * np.sin(2 * math.pi * (t * r.uniform(1.2, 2.2) + r.uniform(0, 1)))
    profile = profile * swell * r.uniform(0.8, 1.2, len(points))
    profile[-1] *= end_scale
    profile[0] *= start_scale
    return base * profile


def _turns(points):
    """Turning angle (radians) at every inner vertex, and the outward side of the turn."""
    out = []
    for k in range(1, len(points) - 1):
        a, b = unit(points[k] - points[k - 1]), unit(points[k + 1] - points[k])
        angle = math.acos(float(np.clip(a @ b, -1, 1)))
        outward = unit(a - b) if angle > 1e-3 else unit(np.cross(a, np.array((0.0, 0.0, 1.0))))
        out.append((k, angle, outward))
    return out


def _crosses(p, q, polylines, skip=None):
    """Whether segment p-q passes within a hair of any other polyline segment (3D, coarse)."""
    for points, _ in polylines:
        for k in range(len(points) - 1):
            a, b = points[k], points[k + 1]
            if skip is not None and (np.allclose(a, p) or np.allclose(b, p)):
                continue
            # closest distance between the two segments, sampled
            for s in np.linspace(0.15, 1.0, 6):
                x = p + (q - p) * s
                h = np.clip(((x - a) @ (b - a)) / max((b - a) @ (b - a), 1e-9), 0, 1)
                if np.linalg.norm(x - (a + (b - a) * h)) < 0.04 * np.linalg.norm(q - p) + 0.05:
                    return True
    return False


def branch(root, direction, length, width, seed, segments=3, amplitude=0.18):
    """A branch: a short channel from `root` along `direction`, tapering to a point."""
    end = root + unit(direction) * length
    points = channel(root, end, seed, 0, segments=segments, amplitude=amplitude, sharp=0)
    widths = width * np.linspace(1.0, 0.05, len(points)) ** 0.7
    return points, widths


def bolt(a, b, strike_seed, drawing, width=0.55, branches=(1, 3), branch_growth=1.0, sharp=1, max_offset=1.3, start_scale=0.55):
    """The whole hierarchy for one drawing of a strike. start_scale thins the end at the emitter (the
    camera behind the caster is right there: a thick start would be a white tube in its face)."""
    points = channel(a, b, strike_seed, drawing, sharp=sharp, max_offset=max_offset)
    widths = widths_along(points, width, strike_seed, drawing, start_scale=start_scale)
    r = rng("branches", strike_seed, drawing)
    length = float(np.linalg.norm(np.asarray(b, float) - np.asarray(a, float)))
    main_dir = unit(np.asarray(b, float) - np.asarray(a, float))
    turns = sorted(_turns(points), key=lambda x: -x[1])
    count = int(r.integers(branches[0], branches[1] + 1)) if branches[1] > 0 else 0
    hierarchy = [(points, widths)]
    made = []
    for k, angle, outward in turns:
        if len(made) >= count:
            break
        if k < 1 or k > len(points) - 2:
            continue
        # forwards and out of the turn, never back across the channel
        direction = unit(main_dir * math.cos(math.radians(r.uniform(28, 50))) + outward * math.sin(math.radians(r.uniform(28, 50))))
        blen = length * r.uniform(0.14, 0.3) * branch_growth
        bp, bw = branch(points[k], direction, blen, widths[k] * 0.7, (strike_seed, "branch", k, drawing))
        if _crosses(bp[1], bp[-1], hierarchy, skip=points[k]):
            continue
        hierarchy.append((bp, bw))
        made.append((bp, bw))
        if r.uniform() < 0.3 and len(bp) > 2:  # a rare twig on a branch
            tw_dir = unit(unit(bp[-1] - bp[0]) + outward * 0.8)
            tp, tw = branch(bp[1], tw_dir, blen * 0.4, bw[1] * 0.6, (strike_seed, "twig", k, drawing), segments=2)
            if not _crosses(tp[1], tp[-1], hierarchy, skip=bp[1]):
                hierarchy.append((tp, tw))
                made.append((tp, tw))
    return {"channel": (points, widths), "branches": made}


def polylines(b):
    return [b["channel"]] + list(b["branches"])


def crawl_arc(origin, tangent_u, tangent_v, normal, seed, length=3.0, width=0.32, lift=0.12, samples=14):
    """Electricity running over a surface: a smooth wavy band hugging it (a curved Beam in Roblox:
    CurveSize0/1), from near `origin` outwards. Returns points (n, 3) and widths (n,)."""
    r = rng("crawl", seed)
    angle = r.uniform(0, 2 * math.pi)
    direction = math.cos(angle) * np.asarray(tangent_u) + math.sin(angle) * np.asarray(tangent_v)
    side = np.cross(np.asarray(normal), direction)
    waves = r.uniform(0.8, 1.8)
    amp = r.uniform(0.15, 0.35) * length / 3.0
    start = np.asarray(origin) + direction * r.uniform(0.0, 0.5)
    t = np.linspace(0, 1, samples)
    points = [start + direction * length * s + side * amp * math.sin(2 * math.pi * waves * s + r.uniform(0, 6.28)) * math.sin(math.pi * s) + np.asarray(normal) * lift for s in t]
    widths = width * np.sin(np.pi * np.clip(t * 0.92 + 0.04, 0, 1)) ** 0.6
    return np.array(points), widths


def prep_arcs(centre, radius, seed, count=3, width=0.12):
    """Short jagged arcs jumping between charge points around the emitter."""
    r = rng("prep", seed)
    out = []
    for k in range(count):
        p = unit(r.normal(size=3)) * radius * r.uniform(0.6, 1.0)
        q = unit(p + r.normal(size=3) * 0.9) * radius * r.uniform(0.6, 1.0)
        pts = channel(np.asarray(centre) + p, np.asarray(centre) + q, (seed, k), 0, segments=int(r.integers(2, 4)), amplitude=0.25, sharp=1)
        w = width * np.concatenate([[0.6], np.full(len(pts) - 2, 1.0), [0.6]])
        out.append((pts, w))
    return out


# ------------------------------------------------------------------------------------- 2D sprites

def raster(polylines2d, size, window, palette, oversample=2, beads=None):
    """RGBA sprite of 2D polylines drawn as three-tone bands (outline, rim, core), crisp. Used for the
    impact burst flipbook and for texture previews. polylines2d: [(points (n,2), widths (n,)), ...]."""
    tones = {k: np.array(v, float) / 255.0 for k, v in palette.items()}
    n = size * oversample
    x0, x1, y0, y1 = window
    X, Y = np.meshgrid(x0 + (np.arange(n) + 0.5) / n * (x1 - x0), y1 - (np.arange(n) + 0.5) / n * (y1 - y0))
    pixel = (x1 - x0) / n
    rgb = np.zeros((n, n, 3))
    alpha = np.zeros((n, n))
    for tone in ("outline", "rim", "core"):
        cover = np.zeros((n, n))
        for points, widths in polylines2d:
            pts = np.asarray(points, float)
            radii = np.asarray(widths, float) / 2 * BAND[tone] + (pixel if tone == "outline" else 0.0)
            d = _chain(X, Y, pts, radii)
            cover = np.maximum(cover, ramp(pixel, -pixel, d))
        rgb = rgb * (1 - cover[..., None]) + tones[tone] * cover[..., None]
        alpha = np.maximum(alpha, cover)
    rgba = np.dstack([rgb, alpha])
    if oversample > 1:
        rgba = rgba.reshape(size, oversample, size, oversample, 4).mean(axis=(1, 3))
    return rgba


def band_texture(width=256, height=64, palette="cyan", beads=False, seed=0):
    """Beam texture: U along the segment, V across. Three crisp tones across the band; the edges are
    not perfectly parallel (small notches along U, so a straight segment never reads as a neon tube).
    beads=True adds bright dots along the core (the crawling arcs of the references)."""
    tones = {k: np.array(v, float) / 255.0 for k, v in PALETTES[palette].items()}
    r = rng("band", palette, beads, seed)
    U, V = np.meshgrid((np.arange(width) + 0.5) / width, (np.arange(height) + 0.5) / height)
    across = np.abs(V - 0.5) * 2  # 0 in the middle, 1 at the edge
    notch = 0.06 * np.abs(np.sin(2 * math.pi * (3 * U + r.uniform()))) + 0.04 * np.abs(np.sin(2 * math.pi * (7 * U + r.uniform())))
    edge = 0.92 - notch
    pixel = 1.0 / height
    out = np.zeros((height, width, 4))
    for tone in ("outline", "rim", "core"):
        limit = edge * BAND[tone]
        cover = ramp(limit + 2 * pixel, limit - 2 * pixel, across)
        out[..., :3] = out[..., :3] * (1 - cover[..., None]) + tones[tone] * cover[..., None]
        out[..., 3] = np.maximum(out[..., 3], cover)
    if beads:
        for k in range(5):
            c = (k + 0.5) / 5 + r.uniform(-0.05, 0.05)
            dot = ramp(0.36, 0.3, np.hypot((U - c) * width / height * 0.7, (V - 0.5)))  # swells into the rim: a bright bead
            out[..., :3] = out[..., :3] * (1 - dot[..., None]) + tones["core"] * dot[..., None]
            out[..., 3] = np.maximum(out[..., 3], dot)
    return out


def impact_burst(i, seed=0, palette="cyan", size=256, window=(-3.0, 3.0, -3.0, 3.0)):
    """Drawing i (0-5) of the electric burst where the bolt lands, seen from the front of the surface:
    a bright angular core and short angular arcs of uneven length, more along the surface (sideways)
    than out of it; then they break and only a few residual arcs remain. Not a regular star."""
    r = rng("burst", seed)
    jitter = rng("burst", seed, i)
    arcs = []
    reach = [1.2, 2.2, 2.6, 2.0, 1.4, 0.9][i]
    width = [0.42, 0.34, 0.24, 0.16, 0.12, 0.09][i]
    count = [6, 7, 6, 4, 3, 2][i]
    angles = np.sort(r.uniform(0, 2 * math.pi, 8))
    for k in range(count):
        ang = angles[k % 8] + jitter.uniform(-0.25, 0.25)
        sideways = 0.55 + 0.45 * abs(math.cos(ang))  # longer along the surface (screen x)
        length = reach * sideways * r.uniform(0.55, 1.0)
        start = np.array((math.cos(ang), math.sin(ang))) * (0.15 if i < 3 else jitter.uniform(0.3, 0.9))
        end = start + np.array((math.cos(ang), math.sin(ang))) * length
        pts3 = channel(np.array((*start, 0.0)), np.array((*end, 0.0)), (seed, "burst", k), i, segments=int(jitter.integers(2, 4)), amplitude=0.2, sharp=1)
        pts = pts3[:, :2]
        w = width * np.linspace(1.0, 0.1, len(pts))
        if i >= 3 and k % 2:  # broken: a piece of the arc has gone
            pts, w = pts[1:], w[1:]
        arcs.append((pts, w))
    if i < 2:  # the bright core of the contact, angular, not a disc
        core = [np.array((math.cos(a), math.sin(a))) * (0.32 if i == 0 else 0.2) * jitter.uniform(0.6, 1.0) for a in np.linspace(0, 2 * math.pi, 7)]
        for p, q in zip(core, core[1:] + core[:1]):
            arcs.append((np.array([p, q]), np.array([0.32, 0.32]) * (1.2 if i == 0 else 0.8)))
    return raster(arcs, size, window, PALETTES[palette])
