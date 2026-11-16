"""Generation 2, iteration C: the fireball as ONE PHENOMENON in 3D, with circulation.

Iteration B (keyposes.py, kept) found the rhythm (a cycle of contrasting key drawings, on 2s) and the
impostor (one sheet per view angle). Its weak points, from the owner's review (docs/art-production/
fireball/ITERATION_C.md): rounded flower/cloud shapes, a blurred dark spot for a core, petals that do
not circulate, a yellow edge that outlines instead of showing direction, thin hooks for ribbons, and a
direction that came only from turning the sprite.

C builds the flight as a flow you can follow, and gives every part a reason:
  HEAD       a blunt front, compressed by the push: one main lobe plus three smaller front lobes of
             different sizes that boil (lumpy, never a disc). The hottest place.
  STREAMS    four chains of lobes of different sizes and lengths. Each lobe swells out of the front
             side (budding), travels back along a spiral (the spin of the ball), thins and stretches
             into a tongue, and tears off at the tip as a FRAGMENT that keeps flying back and cools.
             Different lengths and the spaces between the chains make the concavities and the forked,
             torn tail; the front stays round.
  HEAT       every lobe is cel-split by the way its surface faces: the faces that meet the oncoming air
             are hot (yellow), the rest red. The border streaks backwards along the flow and is torn by
             pointed red notches. One flat split per lobe gives volume AND direction (each lobe shows
             its hot face forwards, like chevrons along the flow) without gradients or outlines.
  SHADE      the back of the body is a deeper red than the front (the flame cools along its flow).
  CORE       2-3 dark lobes in the cavity behind the head, off-centre, between the roots of the
             tongues; they squash, stretch and split with the body. Seen from the side and into the tail,
             hidden by the hot front: a region of the body, not a spot.
  RIBBONS    wide band roots peeling off the side of the two longest tongues (the long ribbons are
             Trails in the world, starting where these roots end).
The key-pose cycle of B is kept as ROLES: compress -> stretch (a neck forms on one tongue: what is about
to tear) -> rupture (that tongue tears, the core splits) -> recover (the body gathers, the torn piece
flies off as fragments). The ball spins 30 degrees per drawing (120 per cycle), so the three cycles of
the loop show three different silhouettes, and the loop closes after 360.

Everything is defined in 3D (mye_mass), so the impostor rows show the same instant from each side.
    drawing(index) -> dict for mye_mass.render;  FLIGHT / CHARGE palettes.
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
import mye_mass as m  # noqa: E402
from mye_mass import Band, Fragment, Lobe, rng, rotate, unit  # noqa: E402

Y = np.array((0.0, 1.0, 0.0))
LOOP = 12
ROLES = ["compress", "stretch", "rupture", "recover"]
ROLE = {
    # length: of the streams. head: (across, along) radii of the main lobe. front: size of the front
    # lobes and how far they spread from the pole. core: (across, along) of the main core lobe;
    # split: gap between the core lobes. bend: how far the tail swings to one side.
    "compress": dict(length=0.95, head=(0.47, 0.32), front=(1.15, 1.0), core=(0.15, 0.12), split=0.0, bend=0.06),
    "stretch": dict(length=1.42, head=(0.42, 0.38), front=(0.9, 0.75), core=(0.09, 0.24), split=0.0, bend=0.16),
    "rupture": dict(length=1.34, head=(0.41, 0.37), front=(0.95, 0.8), core=(0.09, 0.2), split=0.15, bend=0.2),
    "recover": dict(length=1.12, head=(0.45, 0.35), front=(1.05, 0.9), core=(0.12, 0.16), split=0.05, bend=0.1),
}
SPIN = math.radians(30)  # roll of the whole ball per drawing
FLOW = 1.0 / LOOP  # how far a lobe travels along its stream per drawing (stream length = 1)
LOBES_PER_STREAM = 4
FRONT_LOBES = 3
RIBBONS_IN_CELL = False  # S ribbons drawn in the cell read as hooks (C, second pass): the ribbons are Trails

FLIGHT = {"body": (232, 62, 30), "halo": (246, 112, 36), "hot": (255, 200, 50), "shade": (186, 34, 26), "streak": (226, 58, 30), "core": (52, 8, 14), "band": (255, 204, 52), "fragment": (255, 210, 64), "ember": (226, 78, 32)}
CHARGE = {"body": (255, 204, 36), "halo": (238, 118, 24), "hot": (255, 244, 186), "shade": (248, 134, 36), "streak": (238, 92, 36), "core": (132, 24, 22), "band": (255, 244, 186), "fragment": (255, 214, 70), "ember": (240, 112, 30)}
HEAT = {"above": 0.12, "wobble": 0.16, "tear": 0.06, "grain": (1.0, 0.4, 1.0)}
GAPS = 4  # red gaps in the hot skin along the flow lines: petals seen from the front, streaks from the side
SHADE = {"wobble": 0.08, "tear": 0.1, "grain": (1.0, 0.5, 1.0)}
# Values a profile may change (fire_c2.py, the refined iteration). These defaults ARE iteration C.
LOBE_RADIUS = 0.3  # base radius of a stream lobe
GAP_WIDTH = (0.09, 0.18)  # red gaps in the hot skin
GAP_START = (14, 55)  # degrees from the front pole where a gap starts
CONNECT_TOUCH = 0.8  # how much lobes overlap when chained (higher = more fused)
JAG_AMOUNT = 0.045  # depth of the torn notches at the back
CORE_DEPTH = 0.4  # how much body may lie in front of the core for it to show
CORE_SCALE = 1.0
REACH_FRONT = 0.95  # how far from the axis a stream starts, in head radii (lower = buds stay inside the head)
CORE_BEHIND = None  # C2: the core only shows where the visible surface is this far back (no dark "pupil" from the front)


def streams(seed=0):
    """The four streams: where they leave the head, how big and how long, and their phases."""
    r = rng("streams", seed)
    twist = r.choice([-1, 1]) * r.uniform(0.75, 1.0)
    base = r.uniform(0, 2 * math.pi)
    sizes = r.permutation([1.0, 0.84, 0.7, 0.92])
    lengths = r.permutation([1.0, 0.82, 0.64, 0.5])
    flares = r.permutation([0.55, 0.42, 0.2, 0.12])  # two tongues spread out, two stay close: asymmetric
    out = []
    for j in range(4):
        out.append(dict(
            azimuth=base + j * math.pi / 2 + r.uniform(-0.4, 0.4), size=float(sizes[j]), length=float(lengths[j]),
            phase=r.uniform(0, 1), flare=float(flares[j]), twist=twist, index=j))
    return out


def _radial(phi):
    return np.array((math.cos(phi), 0.0, math.sin(phi)))


def _bend(index, role):
    """The tail does not trail straight: it swings to one side, in a direction that turns slowly."""
    return _radial(1.3 + index * 0.55) * ROLE[role]["bend"]


def path(stream, s, role, index, extra=1.0):
    """Point of a stream at s (0 = front side, 1 = tip) and its azimuth."""
    length = ROLE[role]["length"] * stream["length"] * extra
    across = ROLE[role]["head"][0]
    phi = stream["azimuth"] + SPIN * index + stream["twist"] * s
    reach = across * (REACH_FRONT - (REACH_FRONT - 0.59) * s) + stream["flare"] * m.ramp(0.35, 1.0, s) * 0.9
    centre = _radial(phi) * reach + Y * (-0.08 + s * length * 1.15) + _bend(index, role) * s * s
    return centre, phi


def tangent(stream, s, role, index, extra=1.0):
    a, _ = path(stream, max(s - 0.02, 0), role, index, extra)
    b, _ = path(stream, s + 0.02, role, index, extra)
    return unit(b - a)


def radius(stream, s, role):
    budding = 0.45 + 0.55 * m.ramp(0.0, 0.18, s)  # a lobe swells out of the front side
    return LOBE_RADIUS * stream["size"] * (1 - 0.68 * min(s, 1.0)) * budding


def stretch(s, role):
    return 1.1 + 1.5 * s * ROLE[role]["length"] / 1.1


def _extra(stream, torn, role):
    if stream is torn and role == "stretch":
        return 1.12  # the tongue that will tear is drawn out
    if stream is torn and role in ("rupture", "recover"):
        return 0.86  # what is left of it after the tear
    return 1.0


def _front(role, index, seed, head):
    """Front lobes: three bumps of different sizes on the front half that boil from drawing to drawing."""
    identities = rng("front", seed)
    boil = rng("boil", seed, index)
    size_k, spread_k = ROLE[role]["front"]
    out = []
    for k in range(FRONT_LOBES):
        azimuth = identities.uniform(0, 2 * math.pi) + SPIN * index
        polar = identities.uniform(0.45, 1.05) * spread_k + boil.uniform(-0.12, 0.12)
        size = identities.uniform(0.15, 0.26) * size_k * boil.uniform(0.85, 1.15)
        direction = math.cos(polar) * -Y + math.sin(polar) * _radial(azimuth)
        on_head = m.surface([head], head.centre, direction)[0]
        out.append(Lobe(on_head - direction * size * 0.8, size, size * 0.62, unit(direction)))
    return out


def drawing(index, seed=0, scale=1.0, length=1.0, override=None):
    """One drawing of the flight loop. `length` scales the tongues (a held or launching ball is the
    same phenomenon with less flow), `override` replaces values of the role (launch poses), `scale`
    scales the whole drawing."""
    index %= LOOP
    cycle, key = divmod(index, len(ROLES))
    role = ROLES[key]
    if override or length != 1.0:
        ROLE["_custom"] = dict(ROLE[role], **(override or {}))
        ROLE["_custom"]["length"] = ROLE["_custom"]["length"] * length
        role_name = "_custom"
    else:
        role_name = role
    out = _drawing(index, seed, cycle, role, role_name)
    return m.transform(out, scale) if scale != 1.0 else out


def _drawing(index, seed, cycle, role, geo):
    # role: what happens in this drawing (neck, tear...); geo: the ROLE entry that shapes it
    spec = ROLE[geo]
    all_streams = streams(seed)
    by_length = sorted(all_streams, key=lambda st: -st["length"])
    torn = by_length[cycle % 3]  # the tongue that necks, tears and flies off in this cycle
    jitter = rng("drawing", seed, index)

    across, along = spec["head"]
    spin = SPIN * index
    head = Lobe(rotate(np.array((0.035, 0.0, 0.0)), Y, spin * 0.5), across, along, Y)
    front = _front(geo, index, seed, head)
    body, loose, fragments = [head] + front, [], []
    for stream in all_streams:
        extra = _extra(stream, torn, role)
        positions = [((stream["phase"] + k / LOBES_PER_STREAM + FLOW * index) % 1.0, stream["phase"] + k / LOBES_PER_STREAM + FLOW * index) for k in range(LOBES_PER_STREAM)]
        last = max(p[0] for p in positions)
        for s, u in positions:
            centre, phi = path(stream, s, geo, index, extra)
            t = tangent(stream, s, geo, index, extra)
            rho = radius(stream, s, geo) * jitter.uniform(0.9, 1.1)
            if stream is torn and role == "stretch" and 0.35 < s < last:
                rho *= 0.7  # the neck: what is about to tear
            lobe = Lobe(centre, rho, rho * stretch(s, geo), t)
            if stream is torn and role == "rupture" and s > 0.6:
                loose.append(lobe._replace(centre=centre + t * 0.17))  # the tongue tip, torn off
            else:
                body.append(lobe)
            # Tips torn off in the last drawings keep flying back, shrink and cool.
            age = (u % 1.0) / FLOW
            if age < 2.5 and stream["length"] >= 0.6:
                where, _ = path(stream, 1.0 + (u % 1.0) * 1.7, geo, index, extra)
                size = radius(stream, 1.0, geo) * (1.05 - 0.28 * age)
                fragments.append(Fragment(where, tangent(stream, 1.0, geo, index, extra), size, 5, (seed, stream["index"], int(u)), "fragment" if age < 1 else "ember"))
        # The tip: a small, long lobe past the last one, so a tongue ends in a point (fire tapers and
        # tears at its tips, Yoshida p.33), not in a round sausage end. None where the tongue just tore.
        if not (stream is torn and role == "rupture"):
            tip_s = min(last + 0.14, 1.08)
            centre, _ = path(stream, tip_s, geo, index, extra)
            rho = radius(stream, min(tip_s, 1.0), role) * 0.62
            body.append(Lobe(centre, rho, rho * stretch(tip_s, geo) * 1.5, tangent(stream, min(tip_s, 1.0), role, index, extra)))
        if stream is torn and role == "recover":
            for piece in range(2):  # the piece torn in the previous drawing, now two cooling bits
                where, _ = path(stream, 1.22 + 0.16 * piece, geo, index, extra)
                side = _radial(stream["azimuth"] + spin + 1.5) * (0.07 if piece else -0.05)
                fragments.append(Fragment(where + side, tangent(stream, 1.0, geo, index, extra), 0.075 - 0.02 * piece, 6, (seed, "torn", cycle, piece), "ember" if piece else "fragment"))
    body = m.connect(body, touch=CONNECT_TOUCH, fixed=1 + FRONT_LOBES) + loose

    # The core: in the cavity behind the head, between the roots of the tongues; leans towards the
    # tongue that tears, squashes, stretches and splits with the body.
    # Its lobes reach out-and-back into two of the grooves between tongues, so from behind it is a
    # branching dark region and from the side an elongated one, never a round spot.
    toward = _radial(torn["azimuth"] + spin + torn["twist"] * 0.4)
    other = _radial(torn["azimuth"] + spin + 2.4)
    ca, cl = (v * CORE_SCALE for v in spec["core"])
    c0 = rotate(np.array((0.06, 0.4, 0.03)), Y, spin + 0.6)
    core = [
        Lobe(c0, ca, cl, unit(Y + toward * 0.25)),
        Lobe(c0 + toward * (0.12 + spec["split"] * 0.5) + Y * (cl * 0.7 + spec["split"]), ca * 0.62, cl * 1.1, unit(Y * 0.7 + toward * 0.7)),
        Lobe(c0 + other * 0.1 + Y * 0.08, ca * 0.5, cl * 0.9, unit(Y * 0.6 + other * 0.8)),
    ]

    return {
        "body": body, "core": core, "bands": _gaps(body, head, geo, index, seed, all_streams) + (_ribbons(all_streams, role, index, torn, jitter) if RIBBONS_IN_CELL else []),
        "fragments": [f for f in fragments if _in_cell(f.centre, f.size)],
        "heat": dict(HEAT, directions=[_heat_of(l, spin) for l in body]),
        "shade": dict(SHADE, axis=Y, at=0.25 + 0.22 * spec["length"]),
        "jag": {"axis": Y, "start": 0.3, "end": 1.0, "amount": JAG_AMOUNT},
        "frame": {"turn": spin, "shift": (0.0, FLOW * index * 1.2, 0.0)},
        "core_depth": CORE_DEPTH, "core_behind": CORE_BEHIND, "halo": 0.022, "role": role, "geo": geo, "streams": all_streams, "spin": spin, "torn": torn,
    }


def _heat_of(lobe, spin):
    """Which way a lobe's hot face looks: the head straight forwards; a front lobe forwards and out; a
    stream lobe forwards and against its own travel (so the hot faces follow the spiral)."""
    along = float(lobe.axis @ Y)
    if along > 0.999:
        return unit(-Y + 0.4 * _radial(1.3 * spin + 0.7))  # the head: tilted, turning, so the hot cap is never a level cut
    if along < 0:
        return unit(-0.7 * Y + 0.3 * lobe.axis)  # a front lobe (its axis points forwards and out)
    return unit(-0.65 * Y - 0.35 * lobe.axis)


def _in_cell(point, size, margin=0.05):
    x0, x1, y0, y1 = m.WINDOW
    reach = math.hypot(point[0], point[2]) + size * 2.6
    return reach < x1 - margin and y0 + margin < point[1] - size * 2.6 and point[1] + size * 2.6 < y1 - margin


def _gaps(body, head, role, index, seed, all_streams):
    """Red gaps in the hot skin, along the flow lines: from near the front pole, over the head and back
    past its equator, spiralling with the spin. Narrow where they start, widest in the middle, pointed
    at the end (a petal). Seen along the flow (from the front) they converge like the petals of the
    reference; seen from the side they run backwards: one 3D structure, both readings."""
    identities = rng("gaps", seed)
    twist = all_streams[0]["twist"] * 0.45
    cluster = identities.uniform(0, 2 * math.pi)  # not spread evenly around the pole (that is a flower)
    boil = rng("gaps", seed, index)
    stretch_k = ROLE[role]["length"] / 1.15
    out = []
    for k in range(GAPS):
        phi0 = cluster + k * identities.uniform(1.1, 1.8) + SPIN * index
        start = math.radians(identities.uniform(*GAP_START))
        end = math.radians(identities.uniform(95, 150)) * min(1.0, 0.75 + 0.25 * stretch_k)
        width = identities.uniform(*GAP_WIDTH) * boil.uniform(0.85, 1.15)
        u = np.linspace(0, 1, 14)
        theta = start + (end - start) * u
        bow = identities.choice([-1, 1]) * identities.uniform(0.2, 0.4)
        phi = phi0 + twist * u + bow * np.sin(np.pi * u)  # curved like the lobe under it [LIVRO p.22]
        directions = [math.cos(t) * -Y + math.sin(t) * _radial(p) for t, p in zip(theta, phi)]
        origins = [head.centre + Y * 0.12 * max(0.0, float(t - math.pi / 2)) for t in theta]
        widths = width * np.sin(np.pi * (0.08 + 0.84 * u)) ** 0.8
        out.append(m.surface_band(body, origins, directions, widths, tone="streak"))
    return out


def _ribbons(all_streams, role, index, torn, jitter):
    """Ribbons peeling off the hot skin of the two longest tongues, in an S: first along the body, then
    out, then curling back (bands that keep their width and point only at the end, not hooks). In the
    game a Trail continues each of them from where it leaves the cell."""
    out = []
    for stream in sorted(all_streams, key=lambda st: -st["length"])[:2]:
        extra = _extra(stream, torn, role)
        length = 1.0 if role in ("stretch", "rupture") else 0.8
        points, widths = [], []
        for u in np.linspace(0, 1, 12):
            s = 0.2 + 0.75 * u
            centre, phi = path(stream, s, role, index, extra)
            peel = 0.05 + 0.3 * m.ramp(0.25, 0.75, u) - 0.12 * m.ramp(0.75, 1.0, u)  # out, then curling back
            lag = _radial(phi - stream["twist"] * 0.5 * u)  # it lags behind the spin as it leaves
            points.append(centre + lag * (radius(stream, s, role) + peel) + Y * (length - 1.0) * u * 0.5)
            widths.append(0.13 * (1 - m.ramp(0.55, 1.0, u)) + 0.006)
        keep = []
        for i, p in enumerate(points):
            if not _in_cell(p, widths[i] / 2.6, 0.08):
                break
            keep.append(i)
        if len(keep) >= 4:
            out.append(Band(np.array([points[i] for i in keep]), np.array([widths[i] for i in keep]), "band", "free"))
    return out


def render(index, angle, size=256, palette=FLIGHT, seed=0, oversample=2):
    return m.render(drawing(index, seed), angle=angle, size=size, palette=palette, seed=seed, oversample=oversample)
