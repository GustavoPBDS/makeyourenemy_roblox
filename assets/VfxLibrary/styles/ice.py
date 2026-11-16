"""Ice (visual branch of Water): straight edges and faces. It grows in steps from a base,
stands still, then cracks. Knowledge and evidence: docs/art-production/knowledge/Ice.md.
"""
import math

import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS

LINE, SHADE, FACE, GLINT, MIST = (30, 70, 150), (86, 150, 232), (160, 212, 250), (238, 250, 255), (214, 232, 246)
RIM = 0.028


@asset("ice_spikes", style="Ice", grid=4, mode="OneShot", seconds=0.6, kind="baked", config_key="IceSpikes",
       purpose="a cluster of ice needles shooting up from a base, one after the other, then shattering. Keep it upright")
def ice_spikes():
    X, Y = d.grid(frame_size(ASSETS["ice_spikes"]), zoom=0.76, shift=(0.0, -0.06))
    setup = d.rng_for("ice")
    # (base x, lean in degrees from straight up, height, half width, delay): no two alike, the tallest off centre
    needles = [(-0.34, 40, 0.74, 0.12, 0.30), (-0.2, 17, 1.0, 0.15, 0.10), (0.0, -5, 1.22, 0.17, 0.0), (0.2, -24, 0.9, 0.14, 0.18), (0.34, -46, 0.68, 0.12, 0.36), (0.1, 8, 0.5, 0.1, 0.45), (-0.1, -14, 0.44, 0.1, 0.5)]
    shards = [(setup.uniform(-0.6, 0.6), setup.uniform(0.0, 0.7), setup.uniform(0, math.pi), setup.uniform(0.07, 0.13)) for _ in range(9)]
    ground = -0.74
    drawings = []
    for index in range(8):
        progress = (index + 0.5) / 8
        growth = min(progress / 0.62, 1.0)
        shatter = float(np.clip((progress - 0.76) / 0.24, 0, 1))
        outline, shade, face, glint = [], [], [], []
        for x, lean, height, width, delay in needles:
            grown = float(d.ease_out(np.clip((growth - delay) / 0.3, 0, 1), 2)) * (1 - 0.55 * shatter)
            if grown <= 0.02:
                continue
            angle = math.radians(90 + lean)  # positive lean tips the needle to the left: the cluster opens like a fan
            base = np.array((x, ground))
            tip = base + np.array((math.cos(angle), math.sin(angle))) * height * grown
            needle = d.stroke(X, Y, np.array([base, tip]), width * (0.5 + 0.5 * grown), 0.0)
            outline.append(needle)
            inner = d.inset(needle, RIM)
            shade.append(inner)
            face.append(d.clip(inner, d.side(X, Y, base, tip)))  # one face lit, split along the needle's edge
            glint.append(d.clip(d.inset(needle, RIM * 2.4), d.side(X, Y, base + np.array((-width * 0.28, 0)), tip + np.array((-width * 0.05, 0)))))
        puffs = [d.circle(X, Y, px, ground - 0.02 + 0.03 * math.sin(index + px * 9), radius * (0.6 + 0.4 * growth)) for px, radius in ((-0.66, 0.17), (-0.36, 0.14), (-0.05, 0.16), (0.3, 0.14), (0.62, 0.17))]
        mist = d.melt(puffs, 0.05)
        layers = [(mist, MIST)]
        if outline:
            layers += [(d.union(*outline), LINE), (d.union(*shade), SHADE), (d.union(*face), FACE), (d.union(*glint), GLINT)]
        if shatter > 0:  # angular pieces thrown off and falling
            pieces = []
            for x, y, turn, size in shards:
                centre = np.array((x * (1 + 0.5 * shatter), ground + 0.3 + y + 0.25 * shatter - 0.9 * shatter * shatter))
                heading = np.array((math.cos(turn + 3 * shatter), math.sin(turn + 3 * shatter)))
                pieces.append(d.stroke(X, Y, np.array([centre - heading * size, centre + heading * size]), size * 0.42, 0.0))
            layers += [(d.union(*pieces), LINE), (d.inset(d.union(*pieces), RIM * 0.8), FACE)]
        drawings.append(d.border_fade(X, Y, d.paint(X, layers)))
    return d.hold(drawings, 2)
