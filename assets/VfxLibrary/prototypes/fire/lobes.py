"""Generation 2 fire: a fused mass of 3D lobes, shaded by how each bit of surface faces the viewer.

Why (docs/art-production/GENERATION_2.md): consecutive frames of the reference fire show no
outline and no flat vector shapes. They show a billowing mass of a FEW BIG overlapping lobes that
rearranges itself completely from one drawing to the next, with soft darker patches where the
surface faces the viewer, pale rims where it turns away, one dark focal core, big bays of empty
space between its arms, and a few thin chips torn off. That is a volume, so it is built as one.

The model has two halves, kept apart on purpose:

  1. MOTION  lobes(frame) -> list of Lobe, in 3D. The head sits at the origin, the flow runs to +y.
       head   one big lobe and two shoulders that boil in place
       arms   two to four flow lines leaving the head; lobes travel along each one, big near the
              head and thinning to a thread, stretched along the line. Each arm has its own length
              and its own whip, out of step with the others: the mass alternates between a clump
              and long arcs, and the gaps between arms are the empty bays
       chips  a few thin slivers thrown off
     Everything is periodic in LOOP drawings.
  2. LOOK    render(lobes, view) -> RGBA. An orthographic height field of the fused lobes; its
     slope says how much the surface faces the light; a soft ramp turns that into tones.
     No outline. Dark patches only where the mass is thick, and gathered around one focal point,
     so thin parts stay pale and no lobe gets a bullseye.

Views: "side" (flight axis up the image), "back" (the caster's view: the fire flies away from the
viewer, its arms come towards them) and "front" (the target's view).
The lobes of each frame can be written out (lobes_as_dicts) to build 3D meshes from the same
motion (perspective.py), so a flipbook and a mesh of one effect always agree.
"""
import math
import zlib
from collections import namedtuple

import numpy as np

LOOP = 16  # drawings in one loop (a 4x4 sheet)
Lobe = namedtuple("Lobe", "centre short long axis kind")  # spheroid: radius `short`, `long` along `axis`

# Reference-like palette: pale rim, saturated body, darker facing patches, one dark core.
PALETTE = {
    "rim": (255, 224, 70),
    "body": (255, 170, 28),
    "patch": (236, 74, 36),
    "core": (130, 26, 28),
    "edge": (210, 92, 12),  # the narrow falloff that closes the shape against a pale background
}
VIEWS = {  # screen x, screen y, towards the viewer
    "side": (np.array((1.0, 0, 0)), np.array((0, 1.0, 0)), np.array((0, 0, 1.0))),
    "back": (np.array((1.0, 0, 0)), np.array((0, 0, 1.0)), np.array((0, 1.0, 0))),
    "front": (np.array((-1.0, 0, 0)), np.array((0, 0, 1.0)), np.array((0, -1.0, 0))),
}


def _rng(*key):
    return np.random.default_rng(zlib.crc32(repr(key).encode()))


def lobes(frame, seed=0, head_radius=0.36, arms=4, per_arm=6, chips=3, length=1.2, gust=0.45, boil=0.03):
    """The lobes of one drawing."""
    out = []
    t = frame % LOOP
    phase = 2 * math.pi * t / LOOP
    jitter = _rng("boil", seed, t)
    up = np.array((0.0, 1.0, 0.0))

    # Head: one big lobe that breathes, and three shoulders circling behind it out of step.
    out.append(Lobe(jitter.uniform(-boil, boil, 3), head_radius * (1 + 0.05 * math.sin(2 * phase)), head_radius * 1.08, up, "head"))
    for index in range(3):
        angle = phase * (1 if index % 2 else -1) + index * 2.2 + _rng("shoulder", seed, index).uniform(0, 6)
        centre = np.array((math.cos(angle) * 0.3, 0.16 + 0.1 * index + 0.08 * math.sin(phase + index * 2), math.sin(angle) * 0.3)) + jitter.uniform(-boil, boil, 3)
        out.append(Lobe(centre, 0.27 * (1 + 0.12 * math.sin(phase * 2 + index * 1.7)), 0.33, up, "head"))

    # Arms: flow lines. Lobes ride each line outwards; the line itself whips and changes length.
    life = LOOP / 2  # a lobe travels its whole arm in half a loop
    for arm in range(arms):
        setup = _rng("arm", seed, arm)
        around = arm * 2 * math.pi / arms + setup.uniform(-0.5, 0.5) + 0.5 * math.sin(phase + arm * 2.3)
        radial = np.array((math.cos(around), 0.0, math.sin(around)))
        across = np.array((-math.sin(around), 0.0, math.cos(around)))
        reach = length * setup.uniform(0.7, 1.15) * (1 + gust * math.sin(phase + arm * 2.1))
        whip = setup.uniform(0.5, 0.9) * math.sin(phase + arm * 1.7 + setup.uniform(0, 6))
        thickness = head_radius * setup.uniform(0.7, 0.95)

        def point(s):
            return radial * (0.12 + 0.34 * s + 0.2 * whip * s * s) + up * (0.1 + reach * s**0.9) + across * whip * 0.7 * math.sin(math.pi * s) * (0.3 + s)

        for index in range(per_arm):
            s = ((index + setup.uniform(0, 1)) / per_arm + t / life) % 1.0
            size = thickness * (1 - s) ** 0.55 * (0.6 + 0.4 * math.sin(math.pi * min(1.0, s * 2.5)))
            if size < 0.02:
                continue
            tangent = point(min(1.0, s + 0.04)) - point(max(0.0, s - 0.04))
            tangent /= np.linalg.norm(tangent)
            out.append(Lobe(point(s) + jitter.uniform(-boil, boil, 3) * (0.5 + s), size, size * (1.25 + 1.5 * s), tangent, "arm"))

    # Chips: thin slivers thrown off the edge; each lives a quarter of the loop.
    for index in range(chips):
        setup = _rng("chip", seed, index)
        age = ((t / (LOOP / 4)) + setup.uniform(0, 1)) % 1.0
        around = setup.uniform(0, 2 * math.pi)
        heading = np.array((math.cos(around) * 0.75, 0.6, math.sin(around) * 0.75))
        heading /= np.linalg.norm(heading)
        centre = heading * (0.62 + 0.5 * age) + up * setup.uniform(0.1, 0.7)
        size = 0.03 * (1 - age) ** 0.6
        if size > 0.008:
            out.append(Lobe(centre, size, size * setup.uniform(3.0, 5.0), heading, "chip"))
    return out


def lobes_as_dicts(frame, **settings):
    return [{"centre": [float(v) for v in l.centre], "short": float(l.short), "long": float(l.long), "axis": [float(v) for v in l.axis], "kind": l.kind} for l in lobes(frame, **settings)]


def _smooth_max(a, b, k):
    h = np.clip(k - np.abs(a - b), 0, None) / k
    return np.maximum(a, b) + h * h * k * 0.25


def render(parts, size=256, view="side", window=(-1.25, 1.25, -0.5, 2.0), palette=None, blend=0.065, falloff=0.04, oversample=2, light=(0.3, -0.42, 1.0), patch=0.7, focus=(0.0, 0.05), focus_reach=1.5):
    """RGBA drawing (float, row 0 at the top) of the fused lobes.
    window       (x0, x1, y0, y1) of the image in lobe units; the same for every frame of a sheet.
    blend        how far apart two lobes still melt into one surface. Large = few big forms.
    light        direction the tones are measured against, in screen space (viewer is +z). Tilted
                 away from the viewer so the dark patches sit off the centre of each lobe.
    patch        how much the surface must face the light before the dark patch tone starts.
    focus        screen point the patches gather around; beyond focus_reach there are none.
    """
    palette = palette or PALETTE
    ex, ey, ez = VIEWS[view]
    n = size * oversample
    x0, x1, y0, y1 = window
    X, Y = np.meshgrid(x0 + (np.arange(n) + 0.5) / n * (x1 - x0), y1 - (np.arange(n) + 0.5) / n * (y1 - y0))
    height = np.full((n, n), -9.0)
    field = np.full((n, n), -9.0)  # signed distance-like: > 0 inside the silhouette
    chips = np.full((n, n), -9.0)
    for lobe in sorted(parts, key=lambda l: float(l.centre @ ez)):
        cx, cy, cz = float(lobe.centre @ ex), float(lobe.centre @ ey), float(lobe.centre @ ez)
        ax, ay, az = float(lobe.axis @ ex), float(lobe.axis @ ey), float(lobe.axis @ ez)
        seen = math.sqrt(lobe.long**2 * (1 - az * az) + lobe.short**2 * az * az)  # the long radius as the viewer sees it
        depth = math.sqrt(lobe.long**2 * az * az + lobe.short**2 * (1 - az * az))
        tilt = math.atan2(-ax, ay) if abs(ax) + abs(ay) > 1e-6 else 0.0
        c, s = math.cos(tilt), math.sin(tilt)
        u, v = (X - cx) * c + (Y - cy) * s, -(X - cx) * s + (Y - cy) * c
        d = np.sqrt((u / lobe.short) ** 2 + (v / seen) ** 2)
        inside = (1 - d) * lobe.short
        if lobe.kind == "chip":
            chips = np.maximum(chips, inside)
            continue
        bump = np.where(d < 1, cz + depth * np.sqrt(np.clip(1 - d * d, 0, None)), cz - depth * (d - 1) * 3)
        height = np.where(d < 1.5, _smooth_max(height, bump, blend), height)
        field = _smooth_max(field, inside, blend)

    pixel = (x1 - x0) / n
    gy, gx = np.gradient(height, pixel)
    normal = np.dstack([-gx, gy, np.ones_like(gx)])  # image rows run downwards
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    direction = np.array(light, dtype=float)
    direction /= np.linalg.norm(direction)
    facing = np.clip(normal @ direction, 0, 1)

    def ramp(a, b, x):
        t = np.clip((x - a) / (b - a), 0, 1)
        return (t * t * (3 - 2 * t))[..., None]

    def tone(name):
        return np.array(palette[name], dtype=float) / 255.0

    # Patches need thickness (thin arms and loose bits stay pale) and nearness to the focus.
    thick = ramp(0.07, 0.2, field)
    near = 1 - ramp(0.25 * focus_reach, focus_reach, np.hypot(X - focus[0], Y - focus[1]))
    color = tone("rim") * (1 - ramp(0.25, 0.6, facing)) + tone("body") * ramp(0.25, 0.6, facing)
    dark = ramp(patch, patch + 0.16, facing) * thick * near
    color = color * (1 - dark) + tone("patch") * dark
    deep = ramp(0.95, 0.995, facing) * ramp(0.2, 0.32, field) * near
    color = color * (1 - deep) + tone("core") * deep

    body = ramp(-pixel, pixel, field)[..., 0]
    edge = ramp(-falloff, 0.0, field)[..., 0] * 0.9  # the narrow falloff outside the body
    sliver = ramp(-pixel, pixel, chips)[..., 0] * (field < -0.02)  # chips only where there is no body
    rgb = tone("edge") * (1 - body[..., None]) + color * body[..., None]
    rgb = rgb * (1 - sliver[..., None]) + tone("rim") * sliver[..., None]
    rgba = np.dstack([rgb, np.maximum(np.maximum(body, edge), sliver)])
    if oversample > 1:
        rgba = rgba.reshape(size, oversample, size, oversample, 4).mean(axis=(1, 3))
    return rgba
