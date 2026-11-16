"""Earth, and what every heavy impact shares: dust drawn in round lumps of two tones, and a
shock wave that is a broken line, not a glowing disc.
Knowledge and evidence: docs/art-production/knowledge/Earth.md.
"""
import math

import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS


@asset("dust_puff", style="Earth", grid=4, mode="OneShot", seconds=0.8, kind="mask", tint=(196, 178, 150), config_key="DustPuff",
       purpose="dust, smoke or cold mist in round lumps of two tones: rolls out, then breaks into small puffs. Tint it")
def dust_puff():
    X, Y = d.grid(frame_size(ASSETS["dust_puff"]), zoom=0.9, shift=(0.0, -0.05))
    setup = d.rng_for("dust")
    # (angle from the centre, distance, size, when it starts to shrink)
    lumps = [(math.radians(a + setup.uniform(-10, 10)), setup.uniform(0.25, 0.5), setup.uniform(0.2, 0.3), setup.uniform(0.35, 0.7)) for a in (15, 60, 100, 140, 180, 215, 330)]
    centre = np.array((0.0, -0.3))
    drawings = []
    for index in range(8):
        progress = (index + 0.5) / 8
        spread = float(d.ease_out(progress / 0.45, 2))
        circles, lit = [d.circle(X, Y, centre[0], centre[1] + 0.1 * spread, 0.3 * (1 - 0.9 * np.clip((progress - 0.5) / 0.5, 0, 1)) * (0.4 + 0.6 * spread))], []
        for angle, reach, size, fades in lumps:
            fade = float(np.clip((progress - fades) / (1 - fades), 0, 1))
            position = centre + np.array((math.cos(angle) * 1.25, math.sin(angle) * 0.8 + 0.25)) * reach * (0.3 + 0.9 * spread) + np.array((0.0, 0.18 * progress))
            radius = size * (0.45 + 0.55 * spread) * (1 - fade) ** 0.7
            if radius > 0.02:
                circles.append(d.circle(X, Y, position[0], position[1], radius))
                lit.append(d.circle(X, Y, position[0] - radius * 0.22, position[1] + radius * 0.26, radius * 0.72))  # light from the upper left
        body = d.melt(circles, 0.045)
        bright = d.clip(d.union(*lit), body) if lit else body
        heat = d.smoothstep(0.01, -0.01, bright)  # hard edge between the two tones
        drawings.append(d.border_fade(X, Y, d.mask(X, body, 0.25 + 0.75 * heat)))
    return d.hold(drawings, 2)


@asset("shock_burst", style="General", grid=4, mode="OneShot", seconds=0.35, kind="mask", tint=(255, 236, 200), config_key="ShockBurst",
       purpose="a shock wave as a drawn line: a ring that opens fast, thins and breaks into arcs. Lay it flat on the surface hit")
def shock_burst():
    X, Y = d.grid(frame_size(ASSETS["shock_burst"]), zoom=0.92)
    setup = d.rng_for("shock")
    gaps = sorted(setup.uniform(0, 2 * math.pi, 6))
    angle = np.arctan2(Y, X)
    drawings = []
    for index in range(8):
        progress = (index + 0.5) / 8
        radius = 0.12 + 0.72 * float(d.ease_out(progress, 3))
        uneven = 0.55 + 0.45 * np.sin(angle * 3 + 1.3) * np.sin(angle * 5 + 0.4)  # the line is thicker in places
        thickness = (0.075 * (1 - progress) ** 0.8 + 0.008) * uneven
        wave = d.ring(X, Y, 0, 0, radius, thickness)
        for gap in gaps:  # it does not stay whole: gaps open and widen
            width = 0.02 + 0.2 * progress**1.5
            wave = d.subtract(wave, d.stroke(X, Y, np.array([(0.0, 0.0), (math.cos(gap) * 1.3, math.sin(gap) * 1.3)]), 0.0, width))
        heat = d.smoothstep(-0.02, 0.01, np.hypot(X, Y) - radius)  # brightest on the leading (outer) edge
        drawings.append(d.border_fade(X, Y, d.mask(X, wave, 0.4 + 0.6 * heat)))
    return d.hold(drawings, 2)
