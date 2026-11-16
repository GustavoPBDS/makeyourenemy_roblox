"""Lava (visual branch of Earth): thick, clinging, with DARK pieces of crust inside the hot
mass (fire is the opposite: its inner regions are the brightest).
Knowledge and evidence: docs/art-production/knowledge/Lava.md.
"""
import math

import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS

EDGE, BODY, VEIN, CRUST = (124, 22, 10), (240, 98, 22), (255, 204, 74), (44, 20, 18)
RIM = 0.04


@asset("lava_splat", style="Lava", grid=4, mode="OneShot", seconds=1.0, kind="baked", config_key="LavaSplat",
       purpose="magma hitting a surface: fat lobes spread and stick, then the crust closes over it. Align it to the surface")
def lava_splat():
    X, Y = d.grid(frame_size(ASSETS["lava_splat"]), zoom=0.9)
    setup = d.rng_for("lava")
    lobes = [(math.radians(a + setup.uniform(-14, 14)), reach, setup.uniform(0.17, 0.24)) for a, reach in ((20, 0.66), (82, 0.48), (140, 0.7), (205, 0.52), (262, 0.62), (318, 0.44))]
    drips = [(setup.uniform(0, 2 * math.pi), setup.uniform(0.72, 0.9), setup.uniform(0.05, 0.085)) for _ in range(6)]
    plates = [(setup.uniform(-0.45, 0.45), setup.uniform(-0.45, 0.45), setup.uniform(0.1, 0.2), setup.uniform(0.6, 1.0), setup.uniform(0, math.pi)) for _ in range(11)]
    drawings = []
    for index in range(8):  # 8 drawings in a second: heavy, "on 3s"
        progress = (index + 0.5) / 8
        spread = float(d.ease_out(progress / 0.3, 3))
        cooling = float(np.clip((progress - 0.2) / 0.8, 0, 1))
        parts = [d.circle(X, Y, 0, 0, 0.3 * (0.5 + 0.5 * spread))]
        for angle, reach, girth in lobes:
            direction = np.array((math.cos(angle), math.sin(angle)))
            tip = direction * reach * (0.25 + 0.75 * spread) * (1 + 0.06 * cooling)
            parts.append(d.stroke(X, Y, [np.zeros(2), tip * 0.55 + np.array((-direction[1], direction[0])) * 0.06, tip], girth, girth * 0.62, belly=girth * 0.3))
        body = d.melt(parts, 0.13)  # a wide blend: it is one gooey mass
        loose = []
        for angle, reach, size in drips:  # fat drops thrown ahead of it; they land and stay
            position = np.array((math.cos(angle), math.sin(angle))) * reach * (0.45 + 0.55 * spread)
            loose.append(d.ellipse(X, Y, position[0], position[1], size * 1.25, size, angle))
        body = d.wobble(X, Y, d.union(body, *loose), 0.012, cells=6, seed=3)
        inside = d.inset(body, RIM)
        veins = d.inset(body, RIM + 0.07 + 0.2 * cooling)  # the heat retreats to the middle
        crust = d.union(*[d.ellipse(X, Y, px, py, size * (0.25 + 1.1 * cooling), size * squash * (0.25 + 1.1 * cooling), turn) for px, py, size, squash, turn in plates])
        crust = d.clip(d.wobble(X, Y, crust, 0.02, cells=8, seed=5), d.inset(body, RIM + 0.02))
        drawings.append(d.border_fade(X, Y, d.paint(X, [(body, EDGE), (inside, BODY), (veins, VEIN), (crust, CRUST)])))
    return d.hold(drawings, 2)
