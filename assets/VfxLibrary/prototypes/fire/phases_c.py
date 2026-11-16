"""Generation 2, iteration C: the other phases of the Fireball, as 3D phenomena drawn with mye_mass.

Every phase is a sequence of drawings with its own timing (`TIMING`, in frames at 24 per second, the
way Yoshida counts: "on 2s" = each drawing held 2 frames). Principles and pages:
docs/art-production/methods/IMPACTS_AND_EXPLOSIONS.md and fireball/ITERATION_C.md.

  CHARGE   at the hand, flow up. Small torn flamelets catch around the hand (ignition like fluttering
           torn paper, Yoshida p.29), lean in, converge and merge into a ragged mass that grows lumpy
           and unstable (more tongues, sparks) until it is the ball. The cadence accelerates (on 2s ->
           on 1s): the instability grows. Not a growing sphere.
  LAUNCH   flight frame (+y = wake), five views like the flight: compress (the ball squashed by the
           push) -> release (stretched, head shot forwards, tail still reaching back to the hand) ->
           first flight drawing. Colour goes from the held ball's to the flight's.
  RESIDUE  at the hand after the throw, flow up: what is left burns out (shrinks, splits, tears).
  IMPACT   wall frame (+y = surface normal, +z = up), views around the vertical. Contact flash: the
           ball flattens against the target into a jagged pale lens with red cracks and shards
           (Yoshida p.270, B-1) -> fast asymmetric expansion of lobes of different sizes, mostly out
           of the surface and along it -> the yellow recedes into the pockets between the masses
           (transmitted light, p.271-273) -> smoke clumps appear on top "like fruit on a tree"
           (p.266-268), grow, swallow the fire, which shrinks to the base -> the smoke opens into
           bigger, thinner clumps with holes and drifts up (p.261, p.275). On 2s, then on 3s.
  BURN     one tongue's life on the target (Yoshida p.27, p.33, p.35): born ragged, grows and sways,
           at its highest the tip tears off, it splits as it dies, shrinks to an ember. Dying takes
           longer than growing. 16 cells with the holds built in (a particle plays them evenly).
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_mass as m  # noqa: E402
from mye_mass import Band, Fragment, Lobe, rng, unit  # noqa: E402
import fire_c as fc  # noqa: E402

Y = np.array((0.0, 1.0, 0.0))
Z = np.array((0.0, 0.0, 1.0))
X = np.array((1.0, 0.0, 0.0))

FLASH = {"body": (255, 232, 130), "halo": (255, 214, 96), "hot": (255, 252, 228), "shade": (255, 196, 70), "streak": (232, 76, 32), "core": None, "fragment": (255, 248, 206), "ember": (255, 168, 60)}
IMPACT = dict(fc.FLIGHT, hot=(255, 212, 76))
SMOKE = {"body": (90, 78, 86), "halo": None, "hot": (168, 100, 70), "shade": (62, 54, 66), "streak": None, "core": None, "fragment": (90, 78, 86), "ember": (70, 62, 72)}
BURN = {"body": (255, 176, 36), "halo": (240, 108, 26), "hot": (255, 236, 160), "shade": (232, 88, 30), "streak": (232, 88, 30), "core": None, "fragment": (255, 214, 70), "ember": (224, 78, 30)}
BURN_WINDOW = (-0.6, 0.6, -0.25, 0.95)  # a standing tongue fills its cell; anchor at its base
IMPACT_WINDOW = (-1.6, 1.6, -1.0, 2.2)  # room above for the smoke; anchor = the point of impact

TIMING = {
    # frames (24 per second) each drawing is held
    "charge": [2, 2, 2, 1, 1, 1, 1, 1],  # 11 frames = 0.46 s = castTime 0.45
    "launch": [1, 1, 1],
    "residue": [2, 2, 2, 3, 3, 3],
    "impact": [2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3],  # on 2s, then on 3s: 1.25 s
    "burn": [2, 2, 2, 2, 2, 2, 3, 3, 3, 3],
}
BURN_CELLS = [0, 1, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9]  # growth 3 cells, peak and death 13


def _radial(phi):
    return np.array((math.cos(phi), 0.0, math.sin(phi)))


# ------------------------------------------------------------------------------- standing flames

def flamelet(base, height, lean, seed, width=1.0, split=0.0):
    """A tongue standing on `base` and rising along +y: lobes thinning upwards, leaning by `lean` (a
    horizontal vector), bending more at the top (sway), ending in a point. `split` forks the top."""
    r = rng("flamelet", seed)
    up = unit(Y + lean)
    lobes = []
    for k in range(4):
        t = k / 3
        centre = base + up * height * (0.16 + 0.66 * t) + lean * height * 0.7 * t * t
        rho = height * 0.25 * width * (1 - 0.66 * t) * r.uniform(0.9, 1.1)
        lobes.append(Lobe(centre, rho, rho * (1.3 + 1.3 * t), unit(up + lean * 1.4 * t)))
    top = lobes[-1]
    if split > 0:
        lobes.pop()
        side = _radial(r.uniform(0, 2 * math.pi))
        for sign, k in ((1, 1.0), (-1, 0.72)):
            axis = unit(top.axis + side * sign * split * 0.7)
            centre = top.centre + side * sign * split * height * 0.14 + axis * top.long * 0.35 * k
            lobes.append(Lobe(centre, top.short * 0.72 * k, top.long * 1.15 * k, axis))
            lobes.append(Lobe(centre + axis * top.long * 0.95 * k, top.short * 0.4 * k, top.long * 0.9 * k, axis))
    else:
        lobes.append(Lobe(top.centre + top.axis * top.long * 0.95, top.short * 0.45, top.long * 1.1, top.axis))
    return lobes


def standing(lobes, fragments=(), seed=0, height=1.0, shift=0.0, hot=0.2, tear=0.07, core=None):
    """A drawing dict for flames that rise along +y (hot at the base, cooler and torn at the tips)."""
    return {
        "body": list(lobes), "core": list(core or []), "fragments": list(fragments),
        "heat": dict(fc.HEAT, above=hot, tear=tear, directions=[unit(-0.75 * Y - 0.25 * l.axis) for l in lobes]),
        "shade": dict(fc.SHADE, axis=Y, at=height * 0.62),
        "jag": {"axis": Y, "start": height * 0.25, "end": height * 0.9, "amount": 0.045 * min(1.0, height + 0.3)},
        "frame": {"turn": 0.0, "shift": (0.0, shift, 0.0)}, "halo": 0.022,
    }


# ------------------------------------------------------------------------------------------ charge

CHARGE_DRAWINGS = 8
_FLAMELETS = [  # azimuth, distance from the hand, drawing it catches, size
    (0.4, 0.62, 0, 0.56), (2.6, 0.55, 0, 0.44), (4.4, 0.7, 1, 0.5), (1.5, 0.66, 2, 0.42), (5.5, 0.6, 3, 0.36),
]


def charge(i, seed=0):
    """Drawing i (0-7) of the charge, at the hand (origin), flow up."""
    p = i / (CHARGE_DRAWINGS - 1)
    jitter = rng("charge", seed, i)
    lobes, fragments = [], []
    mass_radius = 0.0 if i < 3 else 0.2 + 0.3 * (i - 3) / 4  # the merged mass appears at drawing 3
    for k, (azimuth, distance, born, size) in enumerate(_FLAMELETS):
        if i < born:
            continue
        age = i - born
        converge = min(1.0, age / 3.5) ** 1.3  # they lean in and slide to the hand
        reach = distance * (1 - converge)
        if reach < mass_radius * 0.75:
            continue  # swallowed by the mass
        height = size * (0.55 + 0.25 * min(age, 2)) * (1 + 0.4 * p)
        flutter = 0.18 + 0.3 * p  # unstable, more so as the charge grows
        lean = -_radial(azimuth) * 0.35 + _radial(jitter.uniform(0, 2 * math.pi)) * jitter.uniform(0, flutter)
        base = _radial(azimuth + 0.5 * converge) * reach + Y * (-0.12 - 0.1 * (1 - converge))
        lobes += flamelet(base, height, lean, (seed, "charge", k, i), width=1.1 - 0.3 * p, split=0.6 if (age == 1 and k % 2) else 0.0)
    if mass_radius > 0:
        ball = fc.drawing(i + 4, seed=seed + 3, length=0.32 + 0.3 * p, scale=mass_radius / 0.47)
        lobes += ball["body"]
        core = ball["core"]
        bands = ball["bands"]
    else:
        core, bands = [], []
    if i >= 5:  # sparks spat out of the unstable mass
        for k in range(i - 3):
            phi = jitter.uniform(0, 2 * math.pi)
            where = _radial(phi) * mass_radius * jitter.uniform(0.9, 1.4) + Y * mass_radius * jitter.uniform(0.6, 1.8)
            fragments.append(Fragment(where, unit(Y + _radial(phi) * 0.5), 0.028, 5, (seed, "spark", i, k), "fragment"))
    drawing = standing(lobes, fragments, seed, height=max(0.5, mass_radius * 2.4), shift=0.05 * i, hot=0.25 - 0.1 * p)
    drawing["core"], drawing["bands"] = core, bands
    drawing["core_depth"] = 0.25
    return drawing


# ------------------------------------------------------------------------------------------ launch

def launch(i, seed=0):
    """Drawing i (0-2) of the launch, in the flight frame (+y = wake); with its palette."""
    if i == 0:  # compress: the push squashes the ball against the air
        return fc.drawing(0, seed, length=0.42, override={"head": (0.56, 0.26), "front": (1.2, 1.15), "core": (0.17, 0.1)}), fc.CHARGE
    if i == 1:  # release: shot forwards, stretched back towards the hand
        d = fc.drawing(1, seed, length=1.15, override={"head": (0.36, 0.5), "front": (0.8, 0.6), "core": (0.08, 0.3)})
        return m.transform(d, 1.0, (0.0, -0.1, 0.0)), m.mix(fc.CHARGE, fc.FLIGHT, 0.55)
    return fc.drawing(3, seed, length=1.08), fc.FLIGHT  # settles into the flight (joins the loop at drawing 4)


def residue(i, seed=0):
    """Drawing i (0-5) of what keeps burning at the hand after the throw, flow up."""
    heights = [(0.5, 0.36, 0.3), (0.42, 0.28, 0.2), (0.32, 0.2, 0.0), (0.22, 0.12, 0.0), (0.12, 0.0, 0.0), (0.05, 0.0, 0.0)][i]
    jitter = rng("residue", seed, i)
    lobes, fragments = [], []
    for k, h in enumerate(heights):
        if h <= 0:
            continue
        base = _radial(1.1 + 2.1 * k) * 0.2 * k + Y * -0.05
        lean = _radial(jitter.uniform(0, 2 * math.pi)) * jitter.uniform(0.1, 0.3) + Z * -0.15
        lobes += flamelet(base, h, lean, (seed, "residue", k, i), width=1.0, split=0.7 if (i in (1, 3) and k == 0) else 0.0)
        if i >= 1 and k == 0:  # the tip that tore off in this drawing
            tip = base + Y * h * 1.25 + lean * h
            fragments.append(Fragment(tip, Y, 0.03 + 0.01 * (3 - min(i, 3)), 5, (seed, "res", i), "fragment" if i < 3 else "ember"))
    return standing(lobes, fragments, seed, height=max(0.3, heights[0] * 1.4), shift=0.06 * i, hot=0.25 + 0.06 * i, tear=0.09)


# ------------------------------------------------------------------------------------------ impact

IMPACT_DRAWINGS = 12
_FIRE_REACH = [0.36, 0.62, 0.8, 0.9, 0.78, 0.58, 0.4, 0.26, 0.15, 0.07, 0.0, 0.0]
_POCKETS = [-1.0, -0.25, 0.05, 0.3, 0.48, 0.6, 0.7, 0.78, 0.85, 0.9, 1.0, 1.0]  # heat threshold: yellow recedes


def impact_view(angle):
    """Basis for an impact seen `angle` degrees around the vertical from the surface normal (0 = from
    the caster, facing the wall), with screen up = world up (the smoke rises up the screen)."""
    t = math.radians(angle)
    ez = np.array((math.sin(t), math.cos(t), 0.0))
    ex = np.array((-math.cos(t), math.sin(t), 0.0))
    return ex, Z.copy(), ez


def _impact_identities(seed):
    r = rng("impact", seed)
    out = []
    sizes = [1.0, 0.86, 0.74, 0.66, 0.58, 0.5, 0.44, 0.36, 0.3]
    for k, size in enumerate(sizes):
        # out of the surface and along it; more up than down (buoyancy), one side more than the other
        phi = r.uniform(0, 2 * math.pi)
        along = np.array((math.cos(phi), 0.0, math.sin(phi) * 0.8 + 0.25))
        direction = unit(along * r.uniform(0.6, 1.0) + Y * r.uniform(0.15, 0.85) + X * 0.18)
        out.append(dict(direction=direction, size=size, reach=r.uniform(0.35, 0.8), wobble=r.uniform(0, 2 * math.pi)))
    return out


def impact_fire(i, seed=0):
    """Fire layer of impact drawing i, and its palette."""
    reach = _FIRE_REACH[i]
    if reach <= 0:
        return None, IMPACT
    jitter = rng("impact fire", seed, i)
    centre = Y * 0.12 * reach + Z * 0.06 * i * reach
    lobes, bands = [], []
    if i == 0:
        # Contact: the ball flattens against the wall into a lens, jagged spikes shoot along the
        # surface and a few out of it; red cracks run across the pale mass.
        for k, ident in enumerate(_impact_identities(seed)[:6]):
            d = ident["direction"]
            flat = unit(np.array((d[0], 0.25 * d[1], d[2])))
            lobes.append(Lobe(centre + flat * 0.26 * ident["reach"] + Y * 0.08, 0.27 * ident["size"], 0.11, Y))
        for k in range(3):  # three spikes of different lengths, to one side: a splash, not a star
            phi = 0.6 + k * jitter.uniform(0.9, 1.5)
            direction = unit(np.array((math.cos(phi), jitter.uniform(0.0, 0.5), math.sin(phi))))
            length = jitter.uniform(0.45, 0.85)
            for j, (t, rho) in enumerate(((0.35, 0.09), (0.6, 0.055), (0.85, 0.028))):
                lobes.append(Lobe(centre + direction * length * t, rho, rho * 2.6, direction))
        for k in range(4):  # cracks: from the middle of the face towards the rim, zigzagging
            phi = jitter.uniform(0, 2 * math.pi)
            u = np.linspace(0.05, 1, 9)
            dirs = [unit(Y * (1.0 - 0.85 * t) + _radial(phi + 0.28 * math.sin(9 * t + k)) * t) for t in u]
            bands.append(m.surface_band(lobes, [centre + Y * 0.05] * len(u), dirs, 0.04 * (1 - 0.6 * u), tone="streak"))
        palette = FLASH
    else:
        for k, ident in enumerate(_impact_identities(seed)):
            grow = ident["reach"] * (1 + 0.15 * math.sin(ident["wobble"] + i))
            where = centre + ident["direction"] * reach * grow
            if i >= 4:  # the fire recedes to the base: lobes sink back towards the wall
                where = where * (0.75 + 0.25 * reach) - Y * 0.04 * (i - 3)
            size = reach * ident["size"] * 0.5 * jitter.uniform(0.88, 1.12)
            axis = unit(ident["direction"] + Z * 0.4)
            lobes.append(Lobe(where, size, size * (1.25 if i < 4 else 1.5), axis))
        lobes = m.connect(lobes, touch=0.85)
        palette = m.mix(FLASH, IMPACT, 0.4) if i == 1 else IMPACT
    fragments = _impact_fragments(i, seed)
    drawing = {
        "body": lobes, "bands": bands, "fragments": fragments,
        # yellow = light coming through from inside: it shows in the crevices between the masses and
        # recedes into ever smaller pockets
        "heat": dict(fc.HEAT, above=_POCKETS[i], tear=0.1, grain=(1.0, 1.0, 0.6), directions=[unit(centre - l.centre + Y * 0.3) for l in lobes]),
        "shade": dict(fc.SHADE, axis=unit(Z + Y * 0.3), at=0.55 * reach + 0.1),
        "jag": {"axis": unit(Z + Y * 0.2), "start": -0.2, "end": 0.6, "amount": 0.05 if i < 6 else 0.035},
        "frame": {"turn": 0.0, "shift": (0.0, 0.0, 0.05 * i)}, "halo": 0.03 if i < 2 else 0.02,
    }
    return drawing, palette


def _impact_fragments(i, seed):
    """Shards thrown by the contact: mostly along the surface and out of it, decelerating (drag),
    shrinking and cooling; directional, not a uniform spray."""
    if i > 6:
        return []
    r = rng("shards", seed)
    out = []
    travel = 2.0 * (1 - math.exp(-(i + 0.6) / 2.2))
    for k in range(11):
        phi = r.uniform(-0.9, 2.6)  # a sector, not all round
        direction = unit(np.array((math.cos(phi), r.uniform(0.1, 0.9), math.sin(phi) * 0.7 + 0.2)))
        speed = r.uniform(0.3, 0.55)
        where = direction * speed * travel + Z * -0.03 * i * i * 0.5  # they fall a little
        size = 0.04 * r.uniform(0.6, 1.2) * (1 - i / 8)
        if size <= 0.01:
            continue
        tone = "fragment" if i < 2 else "ember"
        out.append(Fragment(where, direction * (1.4 - i * 0.15), size, r.integers(4, 7), (seed, "shard", k), tone))
    x0, x1, y0, y1 = IMPACT_WINDOW
    return [f for f in out if abs(f.centre[0]) < x1 - 0.1 and abs(f.centre[1]) < x1 - 0.1 and y0 + 0.1 < f.centre[2] < y1 - 0.1]


_SMOKE = [  # drawing it appears, where on the fire (direction), size
    (2, (0.1, 0.3, 1.0), 0.15), (2, (-0.6, 0.4, 0.75), 0.12), (3, (0.7, 0.3, 0.7), 0.14), (3, (-0.2, 0.6, 1.0), 0.13),
    (3, (0.35, 0.2, 1.1), 0.1), (4, (-0.85, 0.2, 0.3), 0.12), (4, (0.9, 0.35, 0.1), 0.11), (5, (0.0, 0.7, 0.5), 0.12),
    (5, (-0.4, 0.1, 1.2), 0.09),
]


def impact_smoke(i, seed=0):
    """Smoke layer of impact drawing i: clumps born on top of the fire grow, rise and merge, swallow
    it, then open: the mass parts into a few big torn pieces with holes between them that stretch
    out, thin and drift up. Small dense clumps first, large thin ones later (Yoshida p.261); no
    clump shrinks into a dot (that reads as bubbles)."""
    jitter = rng("impact smoke", seed, i)
    lobes, holes = [], []
    for k, (born, direction, size) in enumerate(_SMOKE):
        if i < born:
            continue
        age = i - born
        d = unit(np.array(direction))
        base_reach = _FIRE_REACH[born] * 0.8
        rise = Z * (0.05 * age + 0.003 * age * age)
        drift = np.array((d[0], d[1], 0.0)) * (0.05 * age)  # spreads sideways; only the heat lifts it
        grow = size * (1 + 0.5 * min(age, 5))
        centre = d * base_reach + rise + drift + Y * 0.1
        if i >= 9 and (k + i) % 3 == 0:
            continue  # the thinnest pieces are gone
        lobes.append(Lobe(centre, grow * jitter.uniform(0.9, 1.1), grow * jitter.uniform(1.0, 1.25), unit(Z + d * 0.3)))
        if i >= 6:
            # opening up: holes appear inside the clump and grow until only torn pieces of it remain
            # (the smoke thins into negative space instead of shrinking into balls)
            opening = (i - 5) / 6
            for h in range(1 if i == 6 else 2):
                phi = jitter.uniform(0, 2 * math.pi)
                spot = centre + np.array((math.cos(phi), 0.0, math.sin(phi))) * grow * jitter.uniform(0.1, 0.6) + Y * grow * 0.5
                lean = np.array((math.cos(phi + 1.2), 0.0, math.sin(phi + 1.2)))
                size = grow * (0.22 + 0.55 * opening) * jitter.uniform(0.7, 1.1)
                holes.append(Lobe(spot, size, size * jitter.uniform(1.5, 2.2), unit(lean + Z * 0.3)))  # torn, not round
    if not lobes:
        return None
    fire_alive = _FIRE_REACH[i] > 0.1
    return {
        "body": lobes, "holes": holes,
        "heat": {"above": 0.35 + 0.08 * i if fire_alive else 2.0, "wobble": 0.12, "tear": 0.0, "grain": (1.0, 1.0, 0.7), "directions": [unit(-Z * 0.8 - l.centre * 0.6) for l in lobes]},
        "shade": {"axis": Z, "at": 0.5 + 0.05 * i, "wobble": 0.1, "tear": 0.0},
        "jag": {"axis": Z, "start": -1.0, "end": 0.0, "amount": 0.0 if i < 7 else 0.03 * (i - 6)},  # torn as it thins
        "frame": {"turn": 0.0, "shift": (0.0, 0.0, 0.06 * i)}, "wobble": 0.02,
    }


def impact(i, seed=0):
    """Both layers of impact drawing i, back to front: [(drawing, palette), ...]. While the fire is
    young it is in front; once the smoke swallows it, the smoke is drawn over it."""
    fire, palette = impact_fire(i, seed)
    smoke = impact_smoke(i, seed)
    layers = []
    if smoke is not None and i < 3:
        layers.append((smoke, SMOKE))
    if fire is not None:
        layers.append((fire, palette))
    if smoke is not None and i >= 3:
        layers.append((smoke, SMOKE))
    return layers


# -------------------------------------------------------------------------------------------- burn

_BURN = [  # height, sway, split
    (0.2, 0.0, 0.0), (0.38, 0.1, 0.0), (0.54, 0.2, 0.0), (0.66, -0.16, 0.0), (0.52, -0.24, 0.5),
    (0.44, 0.06, 1.0), (0.34, 0.16, 0.8), (0.25, -0.06, 0.4), (0.15, 0.08, 0.0), (0.07, 0.0, 0.0),
]


def burn(i, variant=0):
    """Drawing i (0-9) of a burning patch on the target: a main tongue and two smaller ones a little
    out of phase (one ahead, one behind in their own life), on a flat base that clings to the surface
    (a lone tongue with a round bottom reads as a floating drop, an emoji flame). Variant changes the
    sway and where it forks."""
    height, sway, split = _BURN[i]
    r = rng("burn", variant)
    side = _radial(r.uniform(0, 2 * math.pi))
    sign = 1 if variant % 2 == 0 else -1
    lean = side * sway * sign
    lobes = flamelet(np.zeros(3), height, lean, ("burn", variant, i), width=1.0, split=split)
    across = X * sign  # the patch spreads over the surface (seen from the side, as a burn always is)
    for offset, lag, share in ((0.16, -2, 0.66), (-0.13, 3, 0.5)):
        h2 = _BURN[min(max(i + lag, 0), 9)][0] * share
        if h2 > 0.05:
            lobes += flamelet(across * offset, h2, lean * 1.2 + across * offset * 0.9, ("burn side", variant, i, lag), width=0.95)
    if height > 0.1:  # a low base joining them, held on to the body
        lobes.append(Lobe(np.array((0.0, 0.02, 0.0)), 0.09 + 0.1 * height, 0.045, Y))
    fragments = []
    if i in (4, 5, 6):  # the tip that tore off at the highest sway keeps rising and cools
        tip = Y * (0.74 + 0.06 * (i - 4)) + side * -0.12 * sign * (i - 3) * 0.5
        fragments.append(Fragment(tip, Y, 0.035 - 0.007 * (i - 4), 5, ("burn tip", variant), "fragment" if i == 4 else "ember"))
    d = standing(lobes, fragments, variant, height=max(0.25, height), shift=0.07 * i, hot=0.3 + 0.04 * max(0, i - 4), tear=0.14)
    d["jag"]["amount"] = 0.05
    d["jag"]["start"] = 0.06
    if i >= 8:
        d["heat"]["above"] = 2.0  # an ember: no hot face left
    return d
