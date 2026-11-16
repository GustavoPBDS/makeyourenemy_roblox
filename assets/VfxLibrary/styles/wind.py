"""Wind: line and empty space. A crescent with a crisp bright outer edge and a feathered,
serrated inner edge. Knowledge and evidence: docs/art-production/knowledge/Wind.md.
"""
import math

import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS

RADIUS = 0.8


def crescent_cut(X, Y, progress, key):
    """The slash at `progress` 0..1: opens in two drawings, holds, then thins and breaks up.
    It moves towards +x (its convex side). Returns (shape, heat)."""
    rng = d.rng_for(key)
    opening = float(d.ease_out(progress / 0.22, 2))
    closing = float(np.clip((progress - 0.45) / 0.55, 0, 1))
    thickness = 0.04 + 0.13 * opening * (1 - 0.85 * closing)
    cx = -0.28 + 0.12 * progress  # it travels a little while it lives
    outer = d.circle(X, Y, cx, 0.0, RADIUS)
    blade = d.subtract(outer, d.circle(X, Y, cx - thickness - 0.07, 0.0, RADIUS * 1.07))
    # The slash does not start at full length: it opens from the middle, and dies from its ends.
    span = math.radians(28 + 40 * opening - 30 * closing)
    angle = np.arctan2(Y, X - cx)
    blade = d.clip(blade, (np.abs(angle) - span) * RADIUS)
    teeth = []
    for index in range(6):  # the feathered inner edge: uneven teeth dragged behind the cut
        at = (index + 0.5) / 6 * 2 - 1
        theta = at * span * 0.85 + rng.uniform(-0.04, 0.04)
        root = np.array((cx + (RADIUS - thickness * 0.8) * math.cos(theta), (RADIUS - thickness * 0.8) * math.sin(theta)))
        length = rng.uniform(0.12, 0.3) * opening * (1 - 0.6 * closing)
        tip = root + np.array((-math.cos(theta) * 0.75 - 0.25, -math.sin(theta) * 0.5)) * length
        teeth.append(d.stroke(X, Y, [root, (root + tip) / 2, tip], 0.035 * (1 - 0.5 * closing), 0.0))
    shape = d.union(blade, *teeth)
    if closing > 0.55:  # at the end it comes apart into dashes
        for cut in (-0.45, 0.2, 0.62):
            theta = cut * span
            shape = d.subtract(shape, d.stroke(X, Y, [(cx, 0), (cx + math.cos(theta) * 1.2, math.sin(theta) * 1.2)], 0.0, 0.05 * closing, taper=1.0))
    heat = d.smoothstep(-0.05, -0.005, outer)  # white only along the outer edge
    return shape, 0.35 + 0.65 * heat


@asset("wind_crescent", style="Wind", grid=4, mode="OneShot", seconds=0.3, kind="mask", tint=(205, 255, 226), config_key="WindCrescent",
       purpose="a cut of wind (and any energy slash): opens, travels, thins away. Orient it by the direction of the blow")
def wind_crescent():
    X, Y = d.grid(frame_size(ASSETS["wind_crescent"]), zoom=0.9)
    drawings = []
    for index in range(8):
        shape, heat = crescent_cut(X, Y, (index + 0.5) / 8, ("crescent",))
        drawings.append(d.border_fade(X, Y, d.mask(X, shape, heat)))
    return d.hold(drawings, 2)
