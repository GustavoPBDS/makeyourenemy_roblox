"""Light: exact geometry. Thin straight rays, a ring, a four-pointed cross. It lights up,
marks, and withdraws to its centre. Knowledge and evidence: docs/art-production/knowledge/Light.md.
"""
import math

import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS

CORE, GOLD, AMBER = (255, 255, 244), (255, 216, 98), (204, 124, 22)


@asset("light_flash", style="Light", grid=4, mode="OneShot", seconds=0.25, kind="baked", config_key="LightFlash",
       purpose="a strike of light: a point, a four-pointed cross and a thin ring; the rays then narrow back to the centre. Keep it upright")
def light_flash():
    X, Y = d.grid(frame_size(ASSETS["light_flash"]), zoom=0.92)
    # (angle, relative length, relative width): one axis longer than the other, short diagonals
    rays = [(90, 1.0, 1.0), (270, 0.82, 1.0), (0, 0.62, 0.85), (180, 0.62, 0.85), (45, 0.28, 0.5), (135, 0.28, 0.5), (225, 0.24, 0.5), (315, 0.24, 0.5)]
    drawings = []
    for index in range(8):
        progress = (index + 0.5) / 8
        opened = float(d.ease_out(progress / 0.2, 2))
        closing = float(np.clip((progress - 0.4) / 0.6, 0, 1))
        width = 0.085 * opened * (1 - closing) ** 1.4 + 0.004
        length = 0.86 * (0.25 + 0.75 * opened) * (1 - 0.35 * closing)
        shapes = [d.circle(X, Y, 0, 0, 0.14 * opened * (1 - 0.8 * closing) + 0.02)]
        for angle, reach, girth in rays:
            direction = np.array((math.cos(math.radians(angle)), math.sin(math.radians(angle))))
            shapes.append(d.stroke(X, Y, np.array([np.zeros(2), direction * length * reach]), width * girth, 0.0))
        star = d.union(*shapes)
        halo_radius = 0.1 + 0.6 * float(d.ease_out(progress, 2))
        halo = d.ring(X, Y, 0, 0, halo_radius, 0.02 * (1 - progress) ** 1.5)
        shape = d.union(star, halo) if progress < 0.8 else star
        drawings.append(d.border_fade(X, Y, d.paint(X, [(d.inset(shape, -0.032), AMBER), (d.inset(shape, -0.013), GOLD), (shape, CORE)])))
    return d.hold(drawings, 2)
