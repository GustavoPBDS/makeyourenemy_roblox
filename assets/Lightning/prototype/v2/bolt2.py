"""Lightning, iteration 2: the discharge as ANGULAR LIGHT SHAPES, not a glowing cable.

Iteration 1 (../lightning.py, kept) drew the bolt as a tube: parallel edges, round caps, a width that
changed gently, always there. The owner read it as an electric cable or a hose. Put next to the
references, the difference is in the silhouette (docs/art-production/lightning/ITERATION_2.md):

  references                                            iteration 1
  flat light shapes with SAWTOOTH, barbed edges         smooth parallel edges, round caps
  EXTREME width differences: wedges, knots, threads     a mild swell
  bright KNOTS of energy at turns, a broken white core   a continuous white core
  turns that snap (V shapes)                            soft course
  PULSES separated by dark frames                       continuous presence (a cable)
  [CLIPE LT-04 @8.45, LT-05 @18.85, @21.0, LD-13 @5.9; LIVRO p.252: "extreme differences of thickness
  give depth and force"; p.250: "breaking the lines increases the crackle"]

So the bolt is still procedural geometry (the same idea: a hierarchy of 3D polylines, a Beam per piece
in Roblox), but every piece is drawn as an angular polygon:
  path       slopes chosen per segment, uncorrelated: the turns snap; one or two V turns per drawing;
             the course is closed on the target and its sideways reach capped (caster's view)
  width      thin where it leaves the hand, knots (diamonds) at some turns, pinched threads between,
             strong where it lands; the white core exists only where the band is thick (bright knots
             along a darker band, never a continuous neon line)
  outline    mitred joins (sharp corners), sawtooth on both edges independently, a few barbs
  hierarchy  main channel > secondary discharges (own knot, may fork into legs at the target) > small
             arcs, some attached, some DETACHED from the channel (they appear and vanish every frame)
INTENSITY["A"|"B"|"C"] are artistic settings of the same generator (not power levels).
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
from mye_mass import _polygon, ramp, rng, unit  # noqa: E402  (shared kit, read-only use)

PALETTES = {
    "cyan": {"core": (255, 255, 255), "rim": (96, 206, 255), "outline": (14, 36, 88), "glow": (90, 190, 255)},
    "amber": {"core": (255, 255, 236), "rim": (255, 190, 64), "outline": (90, 30, 8), "glow": (255, 170, 60)},
    "violet": {"core": (255, 248, 255), "rim": (190, 120, 255), "outline": (44, 14, 80), "glow": (170, 110, 255)},
}
SHARE = {"outline": 1.0, "rim": 0.84}

INTENSITY = {
    # half: half-width of the main band (studs); knot: gain of a knot over the base; knots per drawing;
    # pinch: width of the threads between knots; core: white core share where the band is thick enough
    "A": dict(half=0.12, knot=1.8, knots=1, pinch=0.6, core=0.62, secondaries=(0, 1), sec_len=(0.22, 0.35), forks=0,
              small=(2, 3), detached=0.4, glow=0.1, flare=0, impact=0.75, crawl=2, floor=0, barbs=0.05),
    "B": dict(half=0.2, knot=2.1, knots=2, pinch=0.52, core=0.64, secondaries=(1, 2), sec_len=(0.3, 0.48), forks=1,
              small=(3, 5), detached=0.5, glow=0.22, flare=1, impact=1.0, crawl=3, floor=2, barbs=0.09),
    "C": dict(half=0.28, knot=2.5, knots=3, pinch=0.46, core=0.66, secondaries=(2, 3), sec_len=(0.34, 0.55), forks=2,
              small=(5, 7), detached=0.55, glow=0.34, flare=2, impact=1.3, crawl=4, floor=3, barbs=0.13),
}


def _frame(direction):
    d = unit(direction)
    helper = np.array((0.0, 0.0, 1.0)) if abs(d[2]) < 0.9 else np.array((1.0, 0.0, 0.0))
    u = unit(np.cross(d, helper))
    return d, u, np.cross(d, u)


# --------------------------------------------------------------------------------------- geometry

def path(a, b, seed, drawing, segments=(5, 8), v_turns=(1, 2), max_offset=1.4, steep=(0.12, 0.5), snap=(0.9, 1.5), course_share=0.35):
    """Vertices from a to b whose slopes are chosen per segment (uncorrelated): every turn snaps.
    Returns (points (n, 3), turn strength per vertex (n,), 0..1)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    length = float(np.linalg.norm(b - a))
    d, u, w = _frame(b - a)
    course = rng("course v2", seed)
    detail = rng("detail v2", seed, drawing)
    n = int(detail.integers(*segments))
    lens = detail.uniform(0.5, 1.7, n)
    lens = lens / lens.sum()
    v_count = int(detail.integers(v_turns[0], v_turns[1] + 1))
    v_at = set(detail.choice(np.arange(1, n - 1), size=min(v_count, max(n - 2, 0)), replace=False).tolist()) if n > 2 else set()
    slopes = []
    previous = np.zeros(2)
    for k in range(n):
        angle = course.uniform(0, 2 * math.pi) * course_share + detail.uniform(0, 2 * math.pi) * (1 - course_share)
        magnitude = detail.uniform(*steep)
        slope = np.array((math.cos(angle), math.sin(angle))) * magnitude
        if k in v_at:  # a V: the slope flips hard against the previous one
            back = -previous / (np.linalg.norm(previous) + 1e-9) if np.linalg.norm(previous) > 1e-6 else slope / (np.linalg.norm(slope) + 1e-9)
            slope = back * detail.uniform(*snap)
        slopes.append(slope)
        previous = slope
    offsets = [np.zeros(2)]
    for slope, share in zip(slopes, lens):
        offsets.append(offsets[-1] + slope * share * length)
    offsets = np.array(offsets)
    t = np.concatenate([[0.0], np.cumsum(lens)])
    offsets = offsets - t[:, None] * offsets[-1]  # land exactly on the target
    reach = float(np.max(np.linalg.norm(offsets, axis=1)))
    if reach > max_offset:
        offsets = offsets * (max_offset / reach)
    points = np.array([a + d * length * tk + u * o[0] + w * o[1] for tk, o in zip(t, offsets)])
    turn = np.zeros(len(points))
    for k in range(1, len(points) - 1):
        p, q = unit(points[k] - points[k - 1]), unit(points[k + 1] - points[k])
        turn[k] = math.acos(float(np.clip(p @ q, -1, 1))) / math.pi
    return points, turn


def widths(points, turn, half, seed, drawing, knots=2, knot=2.5, pinch=0.5, start=0.3, land=1.3):
    """Half-width per vertex: thin at the hand, knots (diamonds, at the sharpest turns), threads between,
    strong at the landing. Linear between vertices: knots are angular, not round swells."""
    r = rng("widths v2", seed, drawing)
    n = len(points)
    h = np.full(n, half * pinch) * r.uniform(0.75, 1.25, n)
    # knots only from 35% of the way on: near the hand (the caster's camera is right there) the bolt stays
    # thin; thin near and strong far is what gives depth and force (Yoshida p.252)
    along = np.cumsum(np.r_[0, np.linalg.norm(np.diff(points, axis=0), axis=1)])
    along = along / max(along[-1], 1e-9)
    order = [k for k in np.argsort(-turn) if 0 < k < n - 1 and along[k] > 0.35]
    for k in order[:knots]:
        h[k] = half * knot * r.uniform(0.85, 1.15)
    h[0] = half * start
    h[-1] = half * land
    return h


def localize(points, half, knot_size):
    """Make every knot a SHORT diamond: insert a pinched point on each side of a vertex wider than its
    neighbours, knot_size (studs, per unit of its half-width) away along the segments."""
    out_p, out_h = [points[0]], [half[0]]
    for k in range(1, len(points)):
        a, b = points[k - 1], points[k]
        ha, hb = half[k - 1], half[k]
        seg = float(np.linalg.norm(b - a))
        thin = min(ha, hb)
        if ha > thin * 1.4 and seg > ha * knot_size * 2.2:  # leaving a knot
            t = ha * knot_size / seg
            out_p.append(a + (b - a) * t)
            out_h.append(thin)
        if hb > thin * 1.4 and seg > hb * knot_size * 2.2:  # arriving at a knot
            t = 1 - hb * knot_size / seg
            out_p.append(a + (b - a) * t)
            out_h.append(thin)
        out_p.append(b)
        out_h.append(hb)
    return np.array(out_p), np.array(out_h)


def secondary(root, direction, length, half, seed, drawing, fork=False, knot=1.7):
    """A secondary discharge with presence of its own: a short channel with one knot, tapering; at the
    target it may fork into two legs (Yoshida E-2)."""
    end = np.asarray(root) + unit(direction) * length
    pts, turn = path(root, end, seed, drawing, segments=(3, 5), v_turns=(0, 1), max_offset=length * 0.25)
    h = np.linspace(half, half * 0.08, len(pts))
    if len(pts) > 2:
        k = 1 + int(np.argmax(turn[1:-1]))
        h[k] = max(h[k], half * knot * 0.8)
    out = [(pts, h)]
    if fork and len(pts) > 2:
        r = rng("fork", seed, drawing)
        base = pts[-2]
        side = unit(np.cross(unit(direction), r.normal(size=3)))
        for sign in (1, -1):
            leg_end = base + unit(unit(direction) + side * sign * r.uniform(0.4, 0.8)) * length * r.uniform(0.2, 0.35)
            lp, _ = path(base, leg_end, (seed, "leg", sign), drawing, segments=(2, 3), v_turns=(0, 1), max_offset=length * 0.1)
            out.append((lp, np.linspace(h[-2] * 0.8, half * 0.05, len(lp))))
    return out


def small_arc(anchor, direction, length, half, seed, detached=False):
    """A small arc near the channel: 2-3 snapping segments; detached ones start a little away from the
    channel and do not touch it (they appear for one frame and vanish)."""
    r = rng("small", seed)
    start = np.asarray(anchor, float)
    if detached:
        start = start + unit(r.normal(size=3)) * r.uniform(0.25, 0.6)
    end = start + unit(np.asarray(direction) + r.normal(size=3) * 0.6) * length
    pts, _ = path(start, end, seed, 0, segments=(2, 4), v_turns=(0, 1), max_offset=length * 0.4, steep=(0.2, 0.7))
    h = half * np.concatenate([[0.5 if detached else 0.8], r.uniform(0.7, 1.2, len(pts) - 2), [0.05]])
    return pts, h


def bolt(a, b, seed, drawing, intensity="B", fade=1.0):
    """One drawing of the discharge: [(points, half-widths, level)], level 0 = main, 1 = secondary, 2 = small."""
    p = INTENSITY[intensity]
    pts, turn = path(a, b, seed, drawing)
    h = widths(pts, turn, p["half"], seed, drawing, knots=p["knots"], knot=p["knot"], pinch=p["pinch"])
    knot_vertices = [pts[k] for k in range(1, len(pts) - 1) if h[k] > p["half"] * p["pinch"] * 1.6]
    pts_main, h_main = localize(pts, h, knot_size=1.6)
    out = [(pts_main, h_main * fade, 0)]
    r = rng("hierarchy v2", seed, drawing)
    main_dir = unit(np.asarray(b, float) - np.asarray(a, float))
    length = float(np.linalg.norm(np.asarray(b, float) - np.asarray(a, float)))
    knots_at = [k for k in np.argsort(-h) if 0 < k < len(pts) - 1]  # secondaries leave from the knots
    count = int(r.integers(p["secondaries"][0], p["secondaries"][1] + 1))
    for j in range(count):
        if j >= len(knots_at):
            break
        k = knots_at[j]
        outward = unit(np.cross(main_dir, r.normal(size=3)))
        direction = unit(main_dir * math.cos(math.radians(r.uniform(25, 48))) + outward * math.sin(math.radians(r.uniform(25, 48))))
        sl = length * r.uniform(*p["sec_len"])
        for sp, sh in secondary(pts[k], direction, sl, max(h[k] * 0.45, p["half"] * 0.6), (seed, "sec", j), drawing, fork=j < p["forks"]):
            sp, sh = localize(sp, sh, knot_size=2.0)
            out.append((sp, sh * fade, 1))
    small = int(r.integers(p["small"][0], p["small"][1] + 1))
    for j in range(small):
        k = int(r.integers(1, len(pts) - 1))
        sp, sh = small_arc(pts[k], unit(r.normal(size=3)), r.uniform(0.5, 1.6), p["half"] * 0.32, (seed, "small", drawing, j), detached=r.uniform() < p["detached"])
        out.append((sp, sh * fade, 2))
    return out


# ------------------------------------------------------------------------------------- 2D outline

def outline(pts, half, seed, jag=0.35, barbs=0.08, barb_len=(1.4, 2.6), core=False):
    """Quads (4 corners, in the same 2D units as pts) of an angular band: mitred joins, independent
    sawtooth on each edge, a few barbs. pts (n, 2), half (n,) half-widths. The core variant has no barbs
    and a softer sawtooth."""
    pts = np.asarray(pts, float)
    half = np.asarray(half, float)
    r = rng("outline", seed)
    samples, halves, normals = [], [], []
    mean_half = max(float(np.mean(half)), 1e-6)
    for k in range(len(pts) - 1):
        a, b = pts[k], pts[k + 1]
        seg = b - a
        seg_len = float(np.linalg.norm(seg))
        if seg_len < 1e-9:
            continue
        t = seg / seg_len
        n = np.array((-t[1], t[0]))
        m = max(1, min(int(seg_len / max(mean_half * 1.4, seg_len / 12, 1e-6)), 12))  # bounded: a nearly zero half must not explode
        for j in range(m):
            s = j / m
            samples.append(a + seg * s)
            halves.append(half[k] + (half[k + 1] - half[k]) * s)
            normals.append(n)
    samples.append(pts[-1])
    halves.append(half[-1])
    normals.append(normals[-1] if normals else np.array((0.0, 1.0)))
    samples, halves, normals = np.array(samples), np.array(halves), np.array(normals)
    # mitred normals at the original vertices (sharp corners)
    for i in range(1, len(samples) - 1):
        a, b = normals[i - 1], normals[i]
        if float(a @ b) < 0.999:
            miter = a + b
            length = np.linalg.norm(miter)
            if length > 1e-6:
                miter = miter / length
                scale = min(1.0 / max(float(miter @ b), 0.35), 2.6)
                normals[i] = miter * scale
    left, right = [], []
    for i, (p, hh, n) in enumerate(zip(samples, halves, normals)):
        saw_l = 1 + jag * (r.uniform(-0.5, 0.5) if not core else r.uniform(-0.25, 0.25))
        saw_r = 1 + jag * (r.uniform(-0.5, 0.5) if not core else r.uniform(-0.25, 0.25))
        if not core and 0 < i < len(samples) - 1 and r.uniform() < barbs:
            if r.uniform() < 0.5:
                saw_l *= r.uniform(*barb_len)
            else:
                saw_r *= r.uniform(*barb_len)
        left.append(p + n * hh * saw_l)
        right.append(p - n * hh * saw_r)
    quads = []
    for i in range(len(samples) - 1):
        quads.append(np.array([left[i], left[i + 1], right[i + 1], right[i]]))
    return quads


def core_pieces(pts, half, threshold):
    """The white core only where the band is thick enough: a list of (pts, half) runs (bright knots
    along the band; where the band pinches, the core breaks)."""
    runs, run_p, run_h = [], [], []
    for p, h in zip(pts, half):
        if h >= threshold:
            run_p.append(p)
            run_h.append(h)
        else:
            if len(run_p) >= 2:
                runs.append((np.array(run_p), np.array(run_h)))
            elif len(run_p) == 1:
                runs.append((np.array([run_p[0], run_p[0] + 1e-3]), np.array([run_h[0], 0.0])))
            run_p, run_h = [], []
    if len(run_p) >= 2:
        runs.append((np.array(run_p), np.array(run_h)))
    # extend each run a little into its thin neighbours with a point (knot = diamond of light)
    return runs


# ------------------------------------------------------------------------------------- rasterizing

class Layer:
    """Coverage accumulated over many small quads (max), then composited once in one tone. `grow`
    dilates every quad (pixels): the dark contour is the rim's own quads grown by a constant, so it is
    a thin even line, and a small overlap closes the seams between neighbouring quads."""

    def __init__(self, shape, grow=0.7):
        self.cover = np.zeros(shape)
        self.grow = grow

    def add_quad(self, quad, pixel=1.0, depth_ok=None, offset=(0, 0)):
        g = self.grow + 2
        x0 = int(max(0, math.floor(quad[:, 0].min() - g)))
        x1 = int(min(self.cover.shape[1], math.ceil(quad[:, 0].max() + g)))
        y0 = int(max(0, math.floor(quad[:, 1].min() - g)))
        y1 = int(min(self.cover.shape[0], math.ceil(quad[:, 1].max() + g)))
        if x1 <= x0 or y1 <= y0:
            return
        X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        sd = _polygon(X, Y, quad) - self.grow
        c = ramp(pixel, -pixel, sd)
        if depth_ok is not None:
            c = c * depth_ok[y0:y1, x0:x1]
        self.cover[y0:y1, x0:x1] = np.maximum(self.cover[y0:y1, x0:x1], c)


def draw_pieces(colour_img, alpha_img, pieces, palette, intensity="B", seed=0, depth_ok_fn=None, scale=1.0):
    """pieces: [(pts2 (n,2) px, half (n,) px, level)] already in pixels. Draws outline, rim and the
    broken core, in that order, onto colour_img (H, W, 3) (and alpha_img if given)."""
    p = INTENSITY[intensity]
    tones = {k: np.array(v, float) / 255.0 for k, v in PALETTES[palette].items()}
    shape = colour_img.shape[:2]
    rim_quads = []
    for idx, (pts, half, level) in enumerate(pieces):
        jag = {0: 0.38, 1: 0.38, 2: 0.45, 3: 0.15}[level]  # 3 = arcs over a surface: smooth waves, as in iteration 1
        rim_quads.append(outline(pts, half * scale, (seed, idx), jag=jag, barbs=p["barbs"] if level < 2 else 0.0, barb_len=(1.3, 2.0)))
    for tone in ("outline", "rim", "core"):
        layer = Layer(shape, grow=2.2 if tone == "outline" else 0.7)
        for idx, (pts, half, level) in enumerate(pieces):
            depth_ok = depth_ok_fn(idx) if depth_ok_fn else None
            if tone == "core":
                if level >= 2:  # small arcs and surface arcs: a thin white line all along
                    runs = [(pts, half)]
                    share = 0.45
                else:  # bright knots: the core only where the band is thick, pointed at both ends
                    threshold = np.percentile(half, 25 if level == 0 else 40)  # white dominates; it breaks only at the thinnest threads
                    runs = core_pieces(pts, half, threshold)
                    share = p["core"]
                for run_p, run_h in runs:
                    run_h = np.asarray(run_h, float).copy()
                    if level < 2 and len(run_h) >= 2:
                        run_h[0] = 0.0
                        run_h[-1] = 0.0
                    for q in outline(run_p, run_h * share * scale, (seed, idx, "core"), jag=0.15, core=True):
                        layer.add_quad(q, depth_ok=depth_ok)
                continue
            for q in rim_quads[idx]:
                layer.add_quad(q, depth_ok=depth_ok)
        c = layer.cover[..., None]
        colour_img[:] = colour_img * (1 - c) + tones[tone] * c
        if alpha_img is not None:
            alpha_img[:] = np.maximum(alpha_img, layer.cover)


def sprite(pieces2d, size, window, palette, intensity="B", seed=0, oversample=2):
    """RGBA sprite from 2D pieces in world units of `window` (x0, x1, y0, y1)."""
    n = size * oversample
    x0, x1, y0, y1 = window
    sx = n / (x1 - x0)
    px = []
    for pts, half, level in pieces2d:
        q = np.asarray(pts, float)
        px.append((np.stack([(q[:, 0] - x0) * sx, (y1 - q[:, 1]) * sx], axis=1), np.asarray(half) * sx, level))
    colour = np.zeros((n, n, 3))
    alpha = np.zeros((n, n))
    draw_pieces(colour, alpha, px, palette, intensity, seed)
    rgba = np.dstack([colour, alpha])
    return rgba.reshape(size, oversample, size, oversample, 4).mean(axis=(1, 3))


def glow_sprite(size=128, palette="cyan"):
    """A soft local glow (added, low opacity): it lights around the knots and the impact; it never
    defines the shape of the bolt."""
    tone = np.array(PALETTES[palette]["glow"], float) / 255.0
    X, Y = np.meshgrid(np.linspace(-1, 1, size), np.linspace(-1, 1, size))
    a = np.clip(1 - np.hypot(X, Y), 0, 1) ** 2.2
    return np.dstack([np.ones((size, size, 3)) * tone, a])


def flare_pieces(centre2, length, half, seed):
    """A four-point star of energy at a strong knot (LT-05): two thin crossed diamonds, uneven."""
    r = rng("flare", seed)
    angle = r.uniform(-0.3, 0.3)
    out = []
    for k, scale in ((0, 1.0), (1, r.uniform(0.55, 0.8))):
        a = angle + k * math.pi / 2
        d = np.array((math.cos(a), math.sin(a))) * length * scale
        pts = np.array([centre2 - d, centre2, centre2 + d])
        out.append((pts, np.array([0.0, half, 0.0]), 0))
    return out


# --------------------------------------------------------------------------------- 2D flipbooks

def crackle(i, seed=0, count=None):
    """Drawing i (0-7) of the preparation at the hand, seen from the front, unit = 1 stud around the
    focus: broken, crumpled fragments of line ("like scraps of thread", Yoshida p.250) that gather
    and tighten around the focus; a small angular knot appears at the end. Not a sphere."""
    r = rng("crackle", seed, i)
    radius = 1.05 - 0.08 * i
    n = count or (3 + i)
    pieces = []
    for k in range(n):
        ang = r.uniform(0, 2 * math.pi)
        dist = radius * r.uniform(0.35, 1.0)
        centre = np.array((math.cos(ang), math.sin(ang))) * dist
        tangent = np.array((-math.sin(ang), math.cos(ang))) * (1 if r.uniform() < 0.5 else -1)
        inward = -centre / (np.linalg.norm(centre) + 1e-9)
        direction = unit(np.array((*(tangent * 0.7 + inward * 0.5 + r.normal(0, 0.3, 2)), 0.0)))
        length = r.uniform(0.25, 0.6) * (1.2 - 0.05 * i)
        pts, _ = path(np.array((*centre, 0.0)), np.array((*centre, 0.0)) + direction * length, (seed, "crackle", i, k), 0, segments=(2, 4), v_turns=(1, 1), max_offset=length * 0.6, steep=(0.4, 1.0))
        h = np.full(len(pts), 0.028 + 0.004 * i) * r.uniform(0.7, 1.3, len(pts))
        h[-1] *= 0.2
        pieces.append((pts[:, :2], h, 2))
    if i >= 5:  # the knot of gathered energy: angular, flickering, not a disc
        for q in range(2):
            a = r.uniform(0, math.pi)
            d = np.array((math.cos(a), math.sin(a))) * (0.12 + 0.05 * (i - 5))
            pieces.append((np.array([-d, d * 0.2, d]), np.array([0.0, 0.07 + 0.02 * (i - 5), 0.0]), 0))
    return pieces


def impact_shards(i, seed=0, scale=1.0):
    """Drawing i (0-5) of the electric impact, seen from the front of the surface: angular wedges of
    light of uneven length, more along the surface than out of it, expanding fast (drawings 0-2), then
    breaking into fragments that scatter (3-5; Yoshida p.255). Unit = studs."""
    r = rng("shards", seed)
    j = rng("shards", seed, i)
    grow = [0.55, 1.0, 1.18, 1.25, 1.3, 1.32][i] * scale
    pieces = []
    count = 7
    angles = np.sort(r.uniform(0, 2 * math.pi, count))
    for k in range(count):
        ang = angles[k] + j.uniform(-0.08, 0.08)
        along = 0.6 + 0.4 * abs(math.cos(ang))  # longer sideways, along the surface
        length = r.uniform(0.9, 2.4) * along * grow
        d = np.array((math.cos(ang), math.sin(ang)))
        width = r.uniform(0.16, 0.3) * scale * (1.0 if i < 2 else 0.7)
        if i <= 2:
            start = d * 0.12 * grow
            pts = np.array([start, start + d * length * 0.35 + np.array((-d[1], d[0])) * j.uniform(-0.1, 0.1), start + d * length])
            pieces.append((pts, np.array([width, width * 0.8, 0.0]), 0))
        else:  # broken: pieces of the wedge fly off and shrink
            for piece in range(2):
                s0 = 0.35 + 0.3 * piece + 0.1 * (i - 3)
                a0 = d * length * s0
                a1 = d * length * (s0 + 0.18 - 0.03 * (i - 3))
                w = width * (0.6 - 0.15 * (i - 3))
                if w > 0.02 and (k + piece + i) % 3:
                    pieces.append((np.array([a0, (a0 + a1) / 2, a1]), np.array([0.0, w, 0.0]), 1))
    if i <= 2:  # the knot of the contact: an angular polygon of light
        knot = [np.array((math.cos(a), math.sin(a))) * r.uniform(0.25, 0.45) * grow for a in np.linspace(0, 2 * math.pi, 6)[:-1] + r.uniform(0, 1)]
        for a, b in zip(knot, knot[1:] + knot[:1]):
            pieces.append((np.array([np.zeros(2), (a + b) / 2]), np.array([0.35 * grow * (1 if i < 2 else 0.6), 0.0]), 0))
    return pieces
