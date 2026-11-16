"""Water: one connected mass of round outlines; when it breaks it becomes beads, never barbs.
White is foam and reflection, not glow. Knowledge and evidence: docs/art-production/knowledge/Water.md.
"""
import math

import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS

SHADOW, BODY, FOAM = (30, 86, 172), (76, 156, 232), (240, 250, 255)
RIM = 0.035


@asset("splash_crown", style="Water", grid=4, mode="OneShot", seconds=0.55, kind="baked", config_key="SplashCrown",
       purpose="a splash seen from the side: a crown that grows from a small seed, beads off its tips and falls back")
def splash_crown():
    X, Y = d.grid(frame_size(ASSETS["splash_crown"]), zoom=0.8, shift=(0.0, -0.1))
    setup = d.rng_for("splash")
    base = np.array((0.0, -0.72))
    arms = [(math.radians(angle + setup.uniform(-6, 6)), setup.uniform(0.6, 0.85), setup.uniform(0.13, 0.17), setup.uniform(0.0, 0.12)) for angle in (150, 118, 90, 62, 30)]
    drawings = []
    for index in range(8):
        progress = (index + 0.5) / 8
        rise = float(d.ease_out(progress / 0.4, 2))
        fall = float(np.clip((progress - 0.5) / 0.5, 0, 1))
        parts, beads, foam = [d.ellipse(X, Y, base[0], base[1], 0.16 + 0.5 * rise, 0.09 * (1 - 0.6 * fall))], [], []
        for angle, reach, girth, delay in arms:
            grown = float(np.clip((rise - delay) / (1 - delay), 0, 1))
            direction = np.array((math.cos(angle), math.sin(angle)))
            length = reach * (0.2 + 0.8 * grown) * (1 - 0.7 * fall)
            width = girth * (0.5 + 0.5 * grown) * (1 - 0.6 * fall)
            droop = np.array((direction[0] * 0.35, -0.3)) * length * (0.4 + fall)  # arms arc outwards and down
            tip = base + direction * length + droop
            parts.append(d.stroke(X, Y, [base, base + direction * length * 0.6, tip], width, width * 0.72, belly=width * 0.15))  # round ends: water never ends in a point
            foam.append(d.circle(X, Y, tip[0] - direction[0] * 0.02, tip[1] + 0.01, width * 0.42))
            if progress > 0.3:  # the tip lets go as a bead and follows its own arc
                age = (progress - 0.3) / 0.7
                bead = base + direction * reach * (1.0 + 0.45 * age) + np.array((direction[0] * 0.3 * age, -1.3 * age * age + 0.12))
                size = girth * 0.78 * (1 - 0.5 * age)
                if abs(bead[0]) < 0.98 and bead[1] > -0.92:  # a bead that left the frame is simply gone
                    beads.append(d.circle(X, Y, bead[0], bead[1], size))
                    foam.append(d.circle(X, Y, bead[0] - size * 0.25, bead[1] + size * 0.25, size * 0.3))
        body = d.melt(parts, 0.08)
        if beads:
            body = d.union(body, *beads)
        inside = d.inset(body, RIM)
        highlights = d.clip(d.union(*foam), d.inset(body, RIM * 0.6))
        drawings.append(d.border_fade(X, Y, d.paint(X, [(body, SHADOW), (inside, BODY), (highlights, FOAM)])))
    return d.hold(drawings, 2)
