"""Fireball V2: storyboard in time, built from the real sheets of assets/VfxLibrary.

Run:  blender --background --python assets/Fireball/v2/storyboard.py
Writes assets/Fireball/v2/storyboard.png:
  rows 1-2  seven moments, side view, 22 px per stud, on the pale arena floor
  row 3     the same seven at 8 px per stud: about the size they have on screen in real play
            (measured on the owner's recording of V1). If a moment does not read there, it does not read.
Moments, left to right: charge 0.10 s | charge 0.35 s | throw 0.45 s | flight | impact, first drawings |
impact +0.25 s | burn.

A mock-up, not a screenshot: it shows the drawings, their size against a 5-stud character and
the order of events (docs/art-production/fireball/). Sizes in studs are the proposal's.
"""
import math, os, sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
LIBRARY = os.path.abspath(os.path.join(HERE, "..", "..", "VfxLibrary"))
sys.path.insert(0, os.path.join(LIBRARY, "lib"))
sys.path.insert(0, LIBRARY)

import mye_draw as d  # noqa: E402
from styles import common, fire  # noqa: E402

PANEL = (26, 12)  # studs
SKY, FLOOR, FIGURE, ENEMY = (np.array(c) / 255.0 for c in ((222, 227, 234), (203, 206, 214), (58, 62, 78), (74, 60, 66)))
EMBER, SMOKE = (255, 176, 60), (70, 60, 58)
# Proposed sizes, in studs (the sheet's whole frame, which is what ParticleEmitter.Size means):
# the comet's head comes out about 2.2 studs across, the burst about 5 (blast radius is 6).
COMET, KINDLE, BURST, LICK = 6.4, 4.6, 11.0, 4.4


def scene(scale):
    width, height = int(PANEL[0] * scale), int(PANEL[1] * scale)
    image = np.ones((height, width, 3)) * SKY
    image[int(height - 2 * scale):] = FLOOR
    return image


def box(image, scale, x0, y0, x1, y1, color):
    """Rectangle in studs; y measured up from the floor."""
    height = image.shape[0]
    floor = height - 2 * scale
    image[int(floor - y1 * scale):int(floor - y0 * scale), int(x0 * scale):int(x1 * scale)] = color


def figure(image, scale, x, arm):
    """A 5-stud block character facing right. arm: 'up' (charging beside the head) or 'out' (thrown)."""
    box(image, scale, x - 0.9, 0, x - 0.1, 2, FIGURE)
    box(image, scale, x + 0.1, 0, x + 0.9, 2, FIGURE)
    box(image, scale, x - 1, 2, x + 1, 4, FIGURE)
    box(image, scale, x - 0.6, 4, x + 0.6, 5.2, FIGURE)
    if arm == "up":
        box(image, scale, x + 1, 3.2, x + 1.7, 4.0, FIGURE)
        box(image, scale, x + 1.2, 4.0, x + 1.9, 5.0, FIGURE)
    else:
        box(image, scale, x + 1, 3.3, x + 3.2, 4.0, FIGURE)


def put(image, scale, frame, x, y, size, rotation=0.0, tint=None, opacity=1.0, emission=0.0):
    """A sheet frame centred at (x, y) studs, `size` studs across."""
    pixels = max(2, int(size * scale))
    sprite = d.resize(frame, pixels, rotation=rotation)
    floor = image.shape[0] - 2 * scale
    d.over(image, sprite, int(x * scale - pixels / 2), int(floor - y * scale - pixels / 2), tint=tint, opacity=opacity, emission=emission)


def moments(scale):
    comet, kindle, burst, lick = fire.fire_comet(), fire.fire_kindle(), fire.fire_burst(), fire.flame_lick()
    sparks = common.spark_streak()
    rng = np.random.default_rng(3)
    right = math.pi / 2  # the sheets are drawn head down; turned a quarter, the head leads to the right
    panels = []

    def embers(image, centre, count, reach, inward=False, fall=0.0):
        for _ in range(count):
            angle = rng.uniform(0, 2 * math.pi)
            distance = rng.uniform(0.5, 1.0) * reach
            x, y = centre[0] + math.cos(angle) * distance, centre[1] + math.sin(angle) * distance - fall * rng.uniform(0, 1)
            heading = angle + (math.pi if inward else 0)
            put(image, scale, sparks[rng.integers(4)], x, y, rng.uniform(0.6, 1.0), rotation=heading - math.pi / 2, tint=EMBER)

    for index, size in ((3, 1.0), (11, 1.0)):  # charge: embers pulled in, the fire is born and swells
        image = scene(scale)
        figure(image, scale, 5, "up")
        embers(image, (6.6, 5.9), 7, 2.4, inward=True)
        put(image, scale, kindle[index], 6.6, 6.3, KINDLE * size)
        panels.append(image)

    image = scene(scale)  # throw: the body leaves the hand already stretched along the flight
    figure(image, scale, 5, "out")
    put(image, scale, comet[2], 10.6, 3.7, COMET, rotation=right)
    panels.append(image)

    image = scene(scale)  # flight: the body and the embers it sheds, which fall behind it. No smoke: nothing to hide the shape
    for _ in range(10):
        behind = rng.uniform(0.5, 6.0)
        put(image, scale, sparks[rng.integers(3)], 12.6 - behind, 3.7 + rng.normal(0, 0.3) - 0.12 * behind, rng.uniform(0.6, 1.0) * (1 - behind / 9), rotation=right, tint=EMBER)
    put(image, scale, comet[13], 14.5, 3.7, COMET, rotation=right)
    panels.append(image)

    for index, late in ((2, False), (10, True)):  # impact: flash and uneven lobes, then the lobes let go
        image = scene(scale)
        box(image, scale, 19.5, 0, 23.5, 7, ENEMY)
        put(image, scale, burst[index], 18.6, 3.9, BURST, rotation=0.6)
        embers(image, (18.6, 3.9), 12, 4.5 if late else 2.6, fall=2.2 if late else 0.0)
        panels.append(image)

    image = scene(scale)  # burn: loose tongues clinging to the enemy, different phases and sizes
    box(image, scale, 11, 0, 15, 7, ENEMY)
    for x, y, size, frame in ((11.3, 6.4, 1.0, 1), (13.1, 7.0, 1.25, 6), (14.7, 5.8, 0.9, 11), (11.1, 3.2, 0.8, 14), (14.9, 2.4, 1.0, 4), (12.7, 4.4, 0.7, 9), (13.9, 3.6, 0.6, 12)):
        put(image, scale, lick[frame], x, y + LICK * size * 0.3, LICK * size)
    panels.append(image)
    return panels


def main():
    big, small = moments(22), moments(8)
    gap = 6
    width = 4 * big[0].shape[1] + 3 * gap
    rows = [np.concatenate([np.concatenate([p, np.ones((p.shape[0], gap, 3))], axis=1) for p in big[:4]], axis=1)[:, :width]]
    second = np.concatenate([np.concatenate([p, np.ones((p.shape[0], gap, 3))], axis=1) for p in big[4:]], axis=1)
    rows.append(np.concatenate([second, np.ones((second.shape[0], width - second.shape[1], 3))], axis=1))
    third = np.concatenate([np.concatenate([p, np.ones((p.shape[0], gap, 3))], axis=1) for p in small], axis=1)
    rows.append(np.concatenate([third, np.ones((third.shape[0], width - third.shape[1], 3))], axis=1))
    image = np.concatenate([np.concatenate([row, np.ones((gap, width, 3))], axis=0) for row in rows], axis=0)
    d.write_png(os.path.join(HERE, "storyboard.png"), np.dstack([image, np.ones(image.shape[:2])]))
    print("wrote storyboard.png", image.shape[1], "x", image.shape[0])


main()
