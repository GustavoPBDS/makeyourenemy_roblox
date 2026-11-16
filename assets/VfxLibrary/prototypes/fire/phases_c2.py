"""Generation 2, iteration C refined ("C2"): the other phases. phases_c.py (iteration C) is kept and
reproducible; this module reuses its machinery and changes what the owner rejected
(docs/art-production/fireball/ITERATION_C2.md):

  CHARGE   C's standing flamelets read as horns or tentacles. Now small, ROUND fire masses circle the
           hand on a tightening spiral (they circulate), each with a short flame swept back along its
           own motion, grow as they close in, touch and fuse into the ball. The hot faces look at the
           hand (the heat gathers there). Same timing: 0.46 s for castTime 0.45.
  RESIDUE  what stays at the hand: two or three small masses that rise, shrink and tear apart.
  LAUNCH   as C, with the C2 ball.
  IMPACT   composed in front of the surface: the fire expands mostly out of the wall and over its
           edges, and the drawing's anchor is the CENTRE of the burst, which the game places in front
           of the wall (by the burst's own depth). From the side, what the target hides is what is
           really behind it; the mass stays readable. No see-through: the sprite is where the fire is.
  SMOKE    a middle value (reads on the light floor and on the dark one) with a warm underside lit by
           the fire while it lives.
  BURN     one organic mass that clings to the target (a LOOP of tongues in different phases on one
           base, shrinking over the 3 s, then dying) plus a few licks of different sizes around it:
           not a scatter of small independent flames.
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
from mye_mass import Fragment, Lobe, rng, unit  # noqa: E402
import fire_c2 as f2  # noqa: E402
import phases_c as ph  # noqa: E402

Y, Z, X = ph.Y, ph.Z, ph.X
FLIGHT, CHARGE = f2.FLIGHT, f2.CHARGE
FLASH, IMPACT = ph.FLASH, ph.IMPACT
SMOKE = {"body": (124, 110, 114), "halo": None, "hot": (198, 128, 84), "shade": (94, 84, 94), "streak": None, "core": None, "fragment": (124, 110, 114), "ember": (100, 90, 98)}
BURN = dict(ph.BURN)
BURN_WINDOW = (-0.75, 0.75, -0.3, 1.2)  # a patch of fire, wider than one tongue; anchor at its base
IMPACT_WINDOW = ph.IMPACT_WINDOW
IMPACT_CENTRE = 0.32  # lobe units in front of the wall where the burst's centre (the anchor) is

TIMING = dict(ph.TIMING)
TIMING["burn_loop"] = [2] * 12  # 12 drawings on 2s = 1 s, looped while the status lasts
TIMING["burn_end"] = [2, 2, 3, 3]
CHARGE_DRAWINGS = 8


def _radial(phi):
    return np.array((math.cos(phi), 0.0, math.sin(phi)))


# ------------------------------------------------------------------------------------------ charge

_MASSES = [  # angle on the spiral, starting distance, drawing it catches, size
    (0.3, 0.78, 0, 0.18), (2.5, 0.7, 0, 0.14), (4.3, 0.82, 1, 0.17), (1.4, 0.74, 2, 0.13),
]
SPIRAL = 0.85  # radians per drawing: the masses circle the hand


def fire_mass(centre, size, heading, seed):
    """A small round fire mass with a short flame swept back along its motion (not a standing tongue)."""
    r = rng("mass", seed)
    back = -unit(heading)
    lobes = [
        Lobe(centre, size, size * 0.9, unit(heading)),
        Lobe(centre + back * size * 0.55 + r.normal(0, 0.15, 3) * size, size * 0.72, size * 0.7, unit(heading)),
        Lobe(centre + back * size * 1.15 + Y * size * 0.25, size * 0.38, size * 0.75, unit(back + Y * 0.4)),
    ]
    return lobes


def charge(i, seed=0):
    """Drawing i (0-7) of the charge at the hand (origin), seen from the side, up = world up."""
    p = i / (CHARGE_DRAWINGS - 1)
    jitter = rng("charge c2", seed, i)
    lobes = []
    mass_radius = 0.0 if i < 2 else 0.16 + 0.31 * (i - 2) / 5  # the gathering mass appears early and grows
    for k, (angle, distance, born, size) in enumerate(_MASSES):
        if i < born:
            continue
        age = i - born
        reach = distance * max(0.0, 1 - age / 4.2) ** 1.15
        if reach < mass_radius * 0.8:
            continue  # it has fused into the mass
        phi = angle + SPIRAL * age
        centre = _radial(phi) * reach + Y * (0.05 * math.sin(phi * 1.3) + 0.04 * age)
        heading = unit(_radial(phi + math.pi / 2) - _radial(phi) * 0.35)  # along the spiral, curving in
        grown = size * (0.8 + 0.25 * age) * jitter.uniform(0.9, 1.1)
        lobes += fire_mass(centre, grown, heading, (seed, "charge mass", k, i))
        if age >= 1 and reach < 0.55:  # a bridge of fire towards the mass: they are about to fuse
            bridge = centre * 0.55
            lobes.append(Lobe(bridge, grown * 0.55, grown * 1.1, unit(-centre)))
    core, bands = [], []
    if mass_radius > 0:
        # short tongues: a held ball gathers and circulates, it does not stream (long ones read as horns)
        ball = f2.drawing(i + 4, seed=seed + 3, length=0.12 + 0.16 * p, scale=mass_radius / 0.47)
        lobes += ball["body"]
        core = ball["core"]
        bands = ball["bands"]
    fragments = []
    if i >= 5:  # the unstable ball spits a couple of sparks
        for k in range(i - 4):
            phi = jitter.uniform(0, 2 * math.pi)
            where = _radial(phi) * mass_radius * jitter.uniform(1.0, 1.5) + Y * mass_radius * jitter.uniform(0.4, 1.4)
            fragments.append(Fragment(where, unit(Y + _radial(phi + 1.2) * 0.6), 0.03, 5, (seed, "spark c2", i, k), "fragment"))
    return {
        "body": lobes, "core": core, "bands": bands, "fragments": fragments,
        # the hot faces look at the hand: the heat gathers in the middle
        "heat": {"above": 0.15 - 0.1 * p, "wobble": 0.18, "tear": 0.0, "grain": (1.0, 0.6, 1.0), "directions": [unit(-l.centre + Y * 0.05) if np.linalg.norm(l.centre) > 0.05 else -Y for l in lobes]},
        "shade": {"axis": Y, "at": max(0.35, mass_radius * 1.4), "wobble": 0.08, "tear": 0.0},
        "jag": {"axis": Y, "start": 0.1, "end": 0.8, "amount": 0.025},
        "frame": {"turn": SPIRAL * i * 0.5, "shift": (0.0, 0.04 * i, 0.0)}, "halo": 0.016,
        "core_depth": 0.3, "core_behind": None,
    }


def residue(i, seed=0):
    """Drawing i (0-5): what keeps burning at the hand after the throw: a few masses that rise, shrink
    and tear apart (dying takes longer than growing, Yoshida p.35)."""
    sizes = [(0.15, 0.11, 0.08), (0.12, 0.08, 0.05), (0.09, 0.05, 0.0), (0.07, 0.03, 0.0), (0.045, 0.0, 0.0), (0.025, 0.0, 0.0)][i]
    jitter = rng("residue c2", seed, i)
    lobes, fragments = [], []
    for k, size in enumerate(sizes):
        if size <= 0:
            continue
        phi = 0.7 + 2.3 * k
        centre = _radial(phi) * (0.12 + 0.05 * i) + Y * (0.05 + 0.09 * i + 0.04 * k)
        lobes += fire_mass(centre, size, unit(Y * -1 + _radial(phi) * 0.3), (seed, "res c2", k, i))
        if i in (1, 3) and k == 0:
            fragments.append(Fragment(centre + Y * size * 2.2, Y, size * 0.35, 5, (seed, "res tear", i), "ember"))
    return {
        "body": lobes, "fragments": fragments,
        "heat": {"above": 0.2 + 0.08 * i, "wobble": 0.15, "tear": 0.0, "grain": (1.0, 0.6, 1.0), "directions": [unit(-Y * 0.8 - l.axis * 0.2) for l in lobes]},
        "shade": {"axis": Y, "at": 0.2 + 0.05 * i, "wobble": 0.06, "tear": 0.0},
        "jag": {"axis": Y, "start": 0.0, "end": 0.6, "amount": 0.02},
        "frame": {"turn": 0.0, "shift": (0.0, 0.05 * i, 0.0)}, "halo": 0.014,
    }


# ------------------------------------------------------------------------------------------ launch

def launch(i, seed=0):
    if i == 0:
        return f2.drawing(0, seed, length=0.42, override={"head": (0.56, 0.26), "front": (1.2, 1.15), "core": (0.17, 0.1)}), CHARGE
    if i == 1:
        d = f2.drawing(1, seed, length=0.95, override={"head": (0.36, 0.5), "front": (0.8, 0.6), "core": (0.08, 0.3)})
        return m.transform(d, 1.0, (0.0, -0.1, 0.0)), m.mix(CHARGE, FLIGHT, 0.55)
    return f2.drawing(3, seed, length=1.08), FLIGHT


# ------------------------------------------------------------------------------------------ impact

def _forward_identities(seed):
    """Lobes of the burst: mostly OUT of the wall (towards whoever threw it) and over its edges, fewer
    along the face (that part is what the target hides from the side). Sizes as in C."""
    r = rng("impact c2", seed)
    out = []
    for size in [1.0, 0.86, 0.74, 0.66, 0.58, 0.5, 0.44, 0.36, 0.3]:
        phi = r.uniform(0, 2 * math.pi)
        along = np.array((math.cos(phi), 0.0, math.sin(phi) * 0.8 + 0.35))
        direction = unit(along * r.uniform(0.35, 0.7) + Y * r.uniform(0.55, 1.0) + X * 0.15)
        out.append(dict(direction=direction, size=size, reach=r.uniform(0.35, 0.8), wobble=r.uniform(0, 2 * math.pi)))
    return out


@contextlib.contextmanager
def _impact_profile():
    saved = ph._impact_identities
    try:
        ph._impact_identities = _forward_identities
        yield
    finally:
        ph._impact_identities = saved


def impact(i, seed=0):
    """Layers of impact drawing i, back to front, with the anchor moved to the burst's centre (the
    game places it IMPACT_CENTRE lobe units in front of the wall)."""
    with _impact_profile():
        fire, palette = ph.impact_fire(i, seed)
        smoke = ph.impact_smoke(i, seed)
    shift = (0.0, -IMPACT_CENTRE, 0.0)
    layers = []
    if smoke is not None:
        smoke = m.transform(smoke, 1.0, shift)
    if fire is not None:
        fire = m.transform(fire, 1.0, shift)
        fire["halo"] = 0.02 if i >= 2 else fire.get("halo", 0.03)
    if smoke is not None and i < 3:
        layers.append((smoke, SMOKE))
    if fire is not None:
        layers.append((fire, palette))
    if smoke is not None and i >= 3:
        layers.append((smoke, SMOKE))
    return layers


impact_view = ph.impact_view
IMPACT_DRAWINGS = ph.IMPACT_DRAWINGS


# -------------------------------------------------------------------------------------------- burn

_TONGUES = [  # offset across the patch, height, phase (drawings), lean (outwards: a crown, not a cone)
    (0.03, 0.66, 0, 0.08), (0.22, 0.44, 4, 0.16), (-0.2, 0.5, 8, -0.14), (0.4, 0.24, 2, 0.22), (-0.38, 0.28, 6, -0.2),
]


def _tongue_height(phase):
    """Life of one tongue over the 12-drawing loop: rises, sways at its highest, tears, sinks, rises again."""
    t = (phase % 12) / 12
    return 0.35 + 0.65 * math.sin(math.pi * min(1.0, t / 0.85)) ** 0.8


def burn_loop(i, variant=0, strength=1.0):
    """Drawing i (0-11) of the clinging fire: tongues in different phases on one low base, merged into
    one mass. strength < 1 for the dying drawings."""
    r = rng("burn loop", variant)
    sign = 1 if variant % 2 == 0 else -1
    lobes, fragments = [], []
    for k, (offset, height, phase, lean) in enumerate(_TONGUES):
        h = height * _tongue_height(i + phase) * strength * r.uniform(0.9, 1.1)
        if h < 0.05:
            continue
        sway = lean * sign * (1 + 0.6 * math.sin(2 * math.pi * (i + phase) / 12))
        base = X * offset * sign * (0.85 + 0.15 * strength)
        lobes += ph.flamelet(base, h, X * sway * sign, ("burn loop", variant, k, i), width=1.0, split=0.6 if (i + phase) % 12 == 7 else 0.0)
        if (i + phase) % 12 == 8:  # the tip tore off at the highest sway
            fragments.append(Fragment(base + Y * h * 1.3 + X * sway * h, Y, 0.03, 5, ("burn tip", variant, k), "fragment"))
    for k in range(4):  # the base: low, wide, uneven: the fire holds on to the target
        lobes.append(Lobe(X * (k - 1.5) * 0.21 * sign + Y * 0.03, (0.15 - 0.02 * abs(k - 1.5)) * (0.6 + 0.4 * strength), 0.06, X))
    d = ph.standing(lobes, fragments, variant, height=0.6 * strength + 0.1, shift=0.07 * i, hot=0.35, tear=0.0)
    # the hot faces look at the root of the patch: one hot source at the bottom the tongues rise from,
    # not a light rim under every lobe (that read as a row of bricks)
    root = np.array((0.0, -0.15, 0.0))
    d["heat"]["directions"] = [unit(root - l.centre) for l in lobes]
    d["jag"]["amount"] = 0.035
    d["halo"] = 0.014
    return d


def burn_end(i, variant=0):
    """Drawings 0-3 of the clinging fire dying: it sinks to embers."""
    return burn_loop(8 + i, variant, strength=[0.7, 0.48, 0.3, 0.15][i])


def burn_lick(i, variant=0):
    """A loose lick near the main mass (C's tongue life, on a slightly wider base)."""
    d = ph.burn(i, variant)
    d["halo"] = 0.014
    return d
