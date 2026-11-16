"""Generation 2, iteration C refined ("C2"): the same phenomenon as iteration C (fire_c.py, kept and
reproducible), drawn with FEWER, BIGGER, CONNECTED masses. A profile of fire_c, not a new generator.

What the owner saw in C (docs/art-production/fireball/ITERATION_C2.md): too many small shapes and
internal details; the front view read as red popcorn; the view from behind (the caster's) was too
compact. The reference (Sabo, FS-12) has few main masses with expressive changes. So C2:
  - three streams of three big lobes instead of four of four, more fused (they read as two or three
    large tongues, not a bunch);
  - one embedded front lobe instead of three bumps (the popcorn);
  - two wide gaps in the hot skin instead of four narrow ones; no small torn notches in the hot border;
    shallower torn edges;
  - TWO WIDE YELLOW BANDS that wrap the body along the spiral, from the hot front over the shoulder to
    the back of the tongues (the yellow skin wrapping red masses of the reference). They sit a little
    to the back of each tongue's crest, so the caster, looking from behind, sees them too;
  - a bigger core, shown with more body in front of it: from behind it is a large dark region inside
    the red mass with the yellow bands around, not a compact red ball.
The motion (circulation, roles compress-stretch-rupture-recover, 30 degree spin per drawing) and the
impostor conventions (window, anchor, views) are exactly those of C.
"""
import contextlib
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_mass as m  # noqa: E402
from mye_mass import rng, unit  # noqa: E402
import fire_c as fc  # noqa: E402

Y = fc.Y
LOOP = fc.LOOP
ROLES = fc.ROLES
FLIGHT = dict(fc.FLIGHT)
CHARGE = dict(fc.CHARGE)

PROFILE = {
    "LOBES_PER_STREAM": 3,
    "FRONT_LOBES": 1,
    "GAPS": 2,
    "LOBE_RADIUS": 0.37,
    "GAP_WIDTH": (0.2, 0.3),
    "GAP_START": (26, 48),
    "CONNECT_TOUCH": 0.9,
    "JAG_AMOUNT": 0.032,
    "CORE_DEPTH": 0.75,
    "CORE_BEHIND": 0.12,
    "REACH_FRONT": 0.72,
    "CORE_SCALE": 1.45,
    # Stronger contrast between the roles than C: with fewer masses, the transformation has to come
    # from how much the few masses change (measured: change between drawings fell from 0.40 to 0.33
    # with C's roles; the reference has 0.40).
    "ROLE": {
        "compress": dict(length=0.78, head=(0.56, 0.3), front=(1.25, 1.1), core=(0.16, 0.1), split=0.0, bend=0.04),
        "stretch": dict(length=1.42, head=(0.41, 0.45), front=(0.85, 0.7), core=(0.08, 0.28), split=0.0, bend=0.17),
        "rupture": dict(length=1.4, head=(0.4, 0.42), front=(0.9, 0.75), core=(0.08, 0.22), split=0.2, bend=0.26),
        "recover": dict(length=1.02, head=(0.5, 0.36), front=(1.05, 0.9), core=(0.12, 0.15), split=0.06, bend=0.1),
    },
    "HEAT": {"above": 0.1, "wobble": 0.2, "tear": 0.0, "grain": (1.0, 0.4, 1.0)},
    "SHADE": {"wobble": 0.1, "tear": 0.0, "grain": (1.0, 0.5, 1.0)},
}
BANDS = 2  # wide yellow bands wrapping the body
BAND_WIDTH = 0.3  # at the front, times the stream's size
BAND_BACK = math.radians(32)  # how far behind the crest of a tongue the band runs (seen from behind)


def streams(seed=0):
    """Three streams: one big long tongue, one medium, one short; flaring differently."""
    r = rng("streams c2", seed)
    twist = r.choice([-1, 1]) * r.uniform(0.4, 0.55)  # less twist and flare than C: a mass, not a pinwheel
    base = r.uniform(0, 2 * math.pi)
    out = []
    for j, (size, length, flare) in enumerate(((1.0, 1.0, 0.4), (0.84, 0.76, 0.24), (0.72, 0.55, 0.1))):
        out.append(dict(azimuth=base + j * 2 * math.pi / 3 + r.uniform(-0.35, 0.35), size=size, length=length,
                        phase=r.uniform(0, 1), flare=flare, twist=twist, index=j))
    return out


@contextlib.contextmanager
def active():
    """fire_c with this profile, for the duration of a call (fire_c itself is not changed)."""
    saved = {name: getattr(fc, name) for name in PROFILE}
    saved_streams = fc.streams
    try:
        for name, value in PROFILE.items():
            setattr(fc, name, value)
        fc.streams = streams
        yield
    finally:
        for name, value in saved.items():
            setattr(fc, name, value)
        fc.streams = saved_streams


def drawing(index, seed=0, scale=1.0, length=1.0, override=None):
    with active():
        d = fc.drawing(index, seed, length=length, override=override)
        d["bands"] = list(d["bands"]) + _wrap_bands(d, index % LOOP)
    return m.transform(d, scale) if scale != 1.0 else d


def _wrap_bands(d, index):
    """The yellow skin: a wide band per big stream, from near the front pole over the shoulder and
    back along the tongue, a little behind its crest, thinning towards the tip."""
    body = d["body"]
    head = body[0]
    role = d["geo"]  # the ROLE entry that shaped this drawing (a launch pose uses its own)
    out = []
    for stream in sorted(d["streams"], key=lambda st: -st["size"])[:BANDS]:
        phi0 = stream["azimuth"] + d["spin"]
        extra = fc._extra(stream, d["torn"], d["role"])
        origins, directions, widths = [], [], []
        for th in np.linspace(0.55, 1.4, 5):
            origins.append(head.centre)
            directions.append(math.cos(th) * -Y + math.sin(th) * fc._radial(phi0))
            widths.append(BAND_WIDTH * stream["size"])
        candidates = [l for l in body if float(l.centre @ Y) > -0.2]
        for s in np.linspace(0.08, 0.85, 9):
            centre, phi = fc.path(stream, s, role, index, extra)
            outward = math.cos(BAND_BACK) * fc._radial(phi) + math.sin(BAND_BACK) * Y
            target = centre + outward * fc.radius(stream, s, role)
            origin = min(candidates, key=lambda l: float(np.linalg.norm(l.centre - target))).centre
            origins.append(origin)
            directions.append(target - origin)
            widths.append(BAND_WIDTH * stream["size"] * (1 - 0.75 * s))
        out.append(m.surface_band(body, origins, directions, widths, tone="band"))
    return out


def render(index, angle, size=256, palette=FLIGHT, seed=0, oversample=2):
    return m.render(drawing(index, seed), angle=angle, size=size, palette=palette, seed=seed, oversample=oversample)
