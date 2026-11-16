"""Darkness: drawn by taking light away. Black masses with torn edges that exist by contrast,
so they carry a thin pale rim; grains are pulled INTO them.
Knowledge and evidence: docs/art-production/knowledge/Darkness.md.
"""
import math

import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS

RIM, BODY, DEPTH = (176, 126, 255), (14, 10, 26), (62, 32, 104)


@asset("dark_blot", style="Darkness", grid=4, mode="Loop", fps=8, kind="baked", config_key="DarkBlot",
       purpose="a living black mass: fat lobes ending in thin threads, grains drawn into it. Slow loop; never additive")
def dark_blot():
    X, Y = d.grid(frame_size(ASSETS["dark_blot"]), zoom=0.9)
    frames = []
    for index in range(16):  # two cycles of 8: two seconds at 8 per second
        variant, phase = index // 8, (index % 8) / 8
        setup = d.rng_for("blot", variant)
        jitter = d.rng_for("blot", variant, index)
        parts = [d.circle(X, Y, 0.03, -0.02, 0.3), d.circle(X, Y, -0.17, 0.1, 0.2), d.circle(X, Y, 0.15, -0.17, 0.18)]
        # Lobes at uneven angles and of very different reach, each one curling: a blot, never a star.
        for lobe, (heading, reach) in enumerate(((12, 0.86), (98, 0.5), (156, 0.74), (232, 0.44), (301, 0.66))):
            angle = math.radians(heading + setup.uniform(-20, 20)) + 0.3 * math.sin(2 * math.pi * (phase + lobe / 5))
            reach = reach * (0.82 + 0.18 * d.wave(phase, lobe / 5))
            direction = np.array((math.cos(angle), math.sin(angle)))
            normal = np.array((-direction[1], direction[0]))
            curl = setup.uniform(0.25, 0.5) * (1 if lobe % 2 else -1)
            points = [np.zeros(2), direction * reach * 0.45 - normal * curl * 0.35 + jitter.uniform(-0.02, 0.02, 2), direction * reach * 0.8 + normal * curl * 0.2, direction * reach + normal * curl * reach]
            parts.append(d.stroke(X, Y, points, setup.uniform(0.14, 0.2), 0.0, taper=1.5, belly=0.03))  # fat at the root, ending in a thread
        body = d.melt(parts, 0.055)
        grains = []
        for grain in range(7):  # grains fall inwards and are swallowed
            angle = setup.uniform(0, 2 * math.pi)
            travel = d.saw(phase, setup.uniform(0, 1))
            distance = 0.9 - 0.55 * travel
            grains.append(d.circle(X, Y, math.cos(angle) * distance, math.sin(angle) * distance, 0.035 * (1 - 0.7 * travel)))
        body = d.wobble(X, Y, d.union(body, *grains), 0.014, cells=7, seed=variant)
        depth = d.clip(d.union(d.crescent(X, Y, 0.06, 0.02, 0.2, 2 * math.pi * phase, 0.45), d.crescent(X, Y, -0.08, -0.05, 0.13, 2 * math.pi * phase + 2.4, 0.5)), d.inset(body, 0.06))
        frames.append(d.border_fade(X, Y, d.paint(X, [(d.inset(body, -0.03), RIM), (body, BODY), (depth, DEPTH)])))
    return frames
