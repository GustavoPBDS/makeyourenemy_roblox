"""Fire: one boiling mass. Knowledge and evidence: docs/art-production/knowledge/Fire.md.

Shared construction (fire_mass): a round head melted with a few curved tongues; each tongue
lives its own cycle (grows, bends, lets its tip go as a loose drop, starts again shorter).
Four flat tones from the outside in: RIM, BODY, INNER, CORE. The INNER regions are crescents
that travel around the head and reach its edge: that is what makes it read as a volume.
Drawn head down, tongues up: a particle aligned to its motion flies head first.
"""
import math

import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS

RIM, BODY, INNER, CORE = (176, 30, 18), (245, 110, 30), (255, 208, 84), (255, 246, 214)
RIM_WIDTH = 0.035
BOIL = 0.03  # how far a control point jumps between two drawings: the "boil" of hand-drawn fire


def tongue_points(base, direction, length, curl, phase):
    """Control points of an S-curved tongue from `base` along `direction`."""
    normal = np.array((-direction[1], direction[0]))
    bend = math.sin(2 * math.pi * phase)
    return [base, base + direction * length * 0.35 + normal * curl * bend, base + direction * length * 0.7 - normal * curl * 0.8 * math.sin(2 * math.pi * phase + 1.0), base + direction * length]


def fire_mass(X, Y, key, phase, head, radius, tongues, lean=0.9, spread=(50, 130), max_length=0.9, drop_travel=0.18, girth=(0.5, 0.72), curls=(0.10, 0.22), blend=0.09):
    """Returns (body shape, inner-tone strokes inside the tongues).
    key: tuple that seeds this asset/variant; phase: 0..1 inside the cycle."""
    setup = d.rng_for(key)
    jitter = d.rng_for(key, round(phase * 1000))
    head = np.array(head, dtype=float)
    parts, drops, slivers = [d.circle(X, Y, head[0], head[1], radius)], [], []
    # Two bulges circle the head: its outline is never a clean circle, and never the same twice.
    for index, start in enumerate((200, 340)):
        angle = math.radians(start) + 2 * math.pi * phase * (1 if index == 0 else -1)
        parts.append(d.circle(X, Y, head[0] + 0.55 * radius * math.cos(angle), head[1] + 0.55 * radius * math.sin(angle), 0.52 * radius))
    for index in range(tongues):
        angle = math.radians(spread[0] + (spread[1] - spread[0]) * (index + 0.5) / tongues + setup.uniform(-8, 8))
        middle = 1 - abs((index + 0.5) / tongues - 0.5) * 2  # 1 for the central tongues
        full = max_length * (0.55 + 0.45 * middle) * setup.uniform(0.85, 1.0)
        width = radius * setup.uniform(*girth)
        curl = setup.uniform(*curls) * (1 if index % 2 else -1)
        offset = setup.uniform(0, 1)
        growth = d.saw(phase, offset)
        direction = np.array((0.5 * math.cos(angle), 0.5 * math.sin(angle) + lean))
        direction /= np.linalg.norm(direction)
        base = head + 0.7 * radius * np.array((math.cos(angle), math.sin(angle)))
        letting_go = max(0.0, (growth - 0.8) / 0.2)
        length = full * (0.35 + 0.65 * float(d.ease_out(growth / 0.8))) * (1 - 0.45 * letting_go)
        points = [p + jitter.uniform(-BOIL, BOIL, 2) * (i > 0) for i, p in enumerate(tongue_points(base, direction, length, curl, phase + offset))]
        parts.append(d.stroke(X, Y, points, width, 0.0, taper=1.4))
        if letting_go > 0:  # the old tip, now loose, keeps going and shrinks
            tip = base + direction * (full + drop_travel * letting_go)
            size = 0.11 * radius / 0.36 * (1 - 0.6 * letting_go)
            drops.append(d.stroke(X, Y, [tip - direction * size * 1.6, tip, tip + direction * size * 1.2], size, 0.0))
        if middle > 0.5:
            inner = [points[0] - direction * 0.1 * radius, points[1], points[2] - direction * length * 0.12, points[3] - direction * length * 0.3]
            slivers.append(d.stroke(X, Y, inner, width * 0.34, 0.0, taper=1.2))
    body = d.melt(parts, blend)
    if drops:
        body = d.union(body, *drops)
    return body, (d.union(*slivers) if slivers else None)


def fire_tones(X, Y, body, slivers, key, phase, head, radius, heat=1.0):
    """Paints the four tones. heat 0..1 scales the inner and core regions (a dying fire loses them first)."""
    head = np.array(head, dtype=float)
    setup = d.rng_for(key, "tones")
    turn = setup.uniform(0, 1)
    regions = []
    for index in range(3):  # crescents travelling around the head, thick side outwards, reaching its edge
        angle = 2 * math.pi * (phase + turn + index / 3)
        centre = head + 0.52 * radius * np.array((math.cos(angle), math.sin(angle)))
        regions.append(d.crescent(X, Y, centre[0], centre[1], radius * (0.40 + 0.08 * index) * heat, angle, 0.42))
    sway = 0.12 * radius * math.sin(2 * math.pi * phase)
    regions.append(d.ellipse(X, Y, head[0] + sway, head[1] - 0.14 * radius, 0.42 * radius * heat, 0.34 * radius * heat))
    if slivers is not None:
        regions.append(slivers)
    inner = d.clip(d.union(*regions), d.inset(body, RIM_WIDTH + 0.01))
    core = d.melt([
        d.ellipse(X, Y, head[0] + sway, head[1] - 0.16 * radius, 0.27 * radius * heat, 0.20 * radius * heat),
        d.circle(X, Y, head[0] - sway * 1.5, head[1] + 0.02 * radius, 0.10 * radius * heat),
    ], 0.05)
    core = d.clip(core, d.inset(body, RIM_WIDTH + 0.05))
    layers = [(body, RIM), (d.inset(body, RIM_WIDTH), BODY)]
    if heat > 0.05:
        layers += [(inner, INNER), (core, CORE)]
    return d.paint(X, layers)


@asset("fire_comet", style="Fire", grid=4, mode="Loop", fps=12, kind="baked", config_key="FireComet",
       purpose="body of a flying fireball: head first, tongues trailing (align the particle to its motion)")
def fire_comet():
    X, Y = d.grid(frame_size(ASSETS["fire_comet"]), zoom=0.84, shift=(0.0, -0.08))
    head, radius, frames = (0.0, -0.44), 0.40, []
    for index in range(16):  # two different cycles of 8 drawings: 1.33 s at 12 per second without repeating
        variant, phase = index // 8, (index % 8) / 8
        key = ("comet", variant)
        body, slivers = fire_mass(X, Y, key, phase, head, radius, tongues=5, lean=0.6, spread=(32, 148), max_length=0.98, girth=(0.34, 0.5), curls=(0.2, 0.34), blend=0.055)
        frames.append(d.border_fade(X, Y, fire_tones(X, Y, body, slivers, key, phase, head, radius)))
    return frames


@asset("fire_kindle", style="Fire", grid=4, mode="OneShot", seconds=0.45, kind="baked", config_key="FireKindle",
       purpose="fire being born in the palm: a lick that swells into a ball (play once over the cast time)")
def fire_kindle():
    X, Y = d.grid(frame_size(ASSETS["fire_kindle"]), zoom=0.9, shift=(0.0, -0.04))
    head, drawings = (0.0, -0.42), []
    for index in range(8):  # 8 drawings, each held twice
        progress = (index + 0.5) / 8
        radius = 0.06 + 0.30 * float(d.ease_out(progress, 2))
        body, slivers = fire_mass(X, Y, ("kindle",), progress, head, radius, tongues=3, max_length=0.55 + 0.35 * progress, spread=(55, 125), drop_travel=0.12, girth=(0.42, 0.6), curls=(0.14, 0.26), blend=0.06)
        heat = float(np.clip((progress - 0.15) / 0.5, 0, 1))
        drawings.append(d.border_fade(X, Y, fire_tones(X, Y, body, slivers, ("kindle",), progress, head, radius, heat)))
    return d.hold(drawings, 2)


@asset("fire_burst", style="Fire", grid=4, mode="OneShot", seconds=0.5, kind="baked", config_key="FireBlast",
       purpose="small explosion: uneven lobes thrown out, which then let go one after the other and curl away")
def fire_burst():
    X, Y = d.grid(frame_size(ASSETS["fire_burst"]))
    setup = d.rng_for("burst")
    centre = np.array((0.0, -0.05))
    # Four lobes of clearly different size, unevenly spaced, each dying at its own time:
    # (angle, reach, girth, curl, when it starts to die). Never a regular star.
    lobes = [(math.radians(a + setup.uniform(-10, 10)), reach, girth, curl, dies)
             for a, reach, girth, curl, dies in ((38, 0.62, 0.28, 0.22, 0.50), (112, 0.40, 0.22, -0.30, 0.30), (205, 0.56, 0.26, 0.26, 0.42), (298, 0.48, 0.23, -0.24, 0.36))]
    shards = [(setup.uniform(0, 2 * math.pi), setup.uniform(0.4, 0.62), setup.uniform(0.055, 0.09)) for _ in range(7)]
    drawings = []
    for index in range(8):
        progress = (index + 0.5) / 8
        jitter = d.rng_for("burst", index)
        swell = float(d.ease_out(progress / 0.28, 3))
        heart = float(np.clip((progress - 0.3) / 0.45, 0, 1))  # the middle empties: the lobes come apart
        parts = []
        if heart < 1:
            parts.append(d.circle(X, Y, centre[0], centre[1], 0.34 * swell * (1 - heart)))
        for angle, reach, girth, curl, dies in lobes:
            fade = float(np.clip((progress - dies) / (1 - dies), 0, 1))
            direction = np.array((math.cos(angle), math.sin(angle)))
            normal = np.array((-direction[1], direction[0]))
            length = reach * swell * (1 + 0.12 * fade)
            width = girth * (1 - 0.8 * fade)
            bend = curl * (1 + 1.6 * fade)  # a dying lobe curls into a hook
            start = centre + direction * length * 0.55 * fade  # ...and lets go of the centre
            tip = centre + direction * length + normal * bend * length + np.array((0.0, 0.04 * fade))
            middle = (start + tip) / 2 - normal * bend * length * 0.7 + jitter.uniform(-BOIL, BOIL, 2)
            if width > 0.02:
                parts.append(d.stroke(X, Y, [start, middle, tip], width, width * 0.4 * (1 - fade), belly=width * 0.35 * (1 - fade)))
                for side in (-1, 1):  # two wisps at the end of each lobe
                    wisp = tip + (direction * 0.14 + normal * side * 0.13) * (0.6 + 0.8 * fade) + jitter.uniform(-BOIL, BOIL, 2)
                    parts.append(d.stroke(X, Y, [tip - direction * 0.05, tip + normal * side * 0.09, wisp], width * 0.5, 0.0))
        body = d.melt(parts, 0.07) if parts else np.full(X.shape, 1.0)
        loose = []
        for angle, reach, size in shards:  # pieces torn off: they keep flying and shrink
            direction = np.array((math.cos(angle), math.sin(angle)))
            position = centre + direction * (0.22 + reach * float(d.ease_out(progress, 2)))
            scale = size * (1 - progress) ** 0.6 * swell
            if scale > 0.012:
                loose.append(d.stroke(X, Y, [position - direction * scale * 2.2, position, position + direction * scale], scale, 0.0))
        if loose:
            body = d.union(body, *loose)
        cooling = float(np.clip((progress - 0.25) / 0.5, 0, 1))
        inner = d.inset(body, RIM_WIDTH + 0.04 + 0.22 * cooling)
        core = d.inset(body, RIM_WIDTH + 0.09 + 0.30 * cooling + 0.05 * progress)
        drawings.append(d.border_fade(X, Y, d.paint(X, [(body, RIM), (d.inset(body, RIM_WIDTH), BODY), (inner, INNER), (core, CORE)])))
    return d.hold(drawings, 2)


@asset("flame_lick", style="Fire", grid=4, mode="Loop", fps=12, kind="baked", config_key="FlameLick",
       purpose="one loose tongue of flame, for fire that clings to something (burn) and secondary flames")
def flame_lick():
    X, Y = d.grid(frame_size(ASSETS["flame_lick"]), zoom=0.84, shift=(0.0, -0.06))
    head, radius, frames = (0.0, -0.62), 0.2, []
    for index in range(16):
        variant, phase = index // 8, (index % 8) / 8
        key = ("lick", variant)
        body, slivers = fire_mass(X, Y, key, phase, head, radius, tongues=2, spread=(70, 110), max_length=1.25, lean=1.6, drop_travel=0.14)
        frames.append(d.border_fade(X, Y, fire_tones(X, Y, body, slivers, key, phase, head, radius, heat=0.85)))
    return frames
