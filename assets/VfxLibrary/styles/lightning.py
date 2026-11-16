"""Lightning (visual branch of Fire): straight segments, hard kinks, never the same twice.
Knowledge and evidence: docs/art-production/knowledge/Lightning.md.
"""
import numpy as np

import mye_draw as d
from library import asset, frame_size, ASSETS

# Colour is NOT part of what makes this a bolt: shape, motion and behaviour are, and each skill
# picks its own hue. So the sheet is neutral: three greys, tinted in the game (core = the tint,
# band and line darker shades of it). A skill that needs a white core bakes its own palette here.
CORE, BAND, LINE = (255, 255, 255), (176, 176, 176), (70, 70, 70)


def bolt(X, Y, key, thickness=0.036, pieces=None):
    """One drawing of a bolt from the top of the frame to the bottom: a channel of a few long
    straight segments, and one to three thinner branches leaving from its kinks."""
    rng = d.rng_for(key)
    count = rng.integers(4, 7)
    ys = np.linspace(0.86, -0.86, count + 1) + np.concatenate([[0], rng.uniform(-0.07, 0.07, count - 1), [0]])
    xs = np.concatenate([[rng.uniform(-0.1, 0.1)], rng.uniform(0.14, 0.42, count - 1) * np.where(np.arange(count - 1) % 2 == 0, 1, -1) * rng.choice([-1, 1]), [rng.uniform(-0.12, 0.12)]])
    channel = np.stack([xs, ys], axis=1)
    shapes = []
    if pieces is None:
        shapes.append(d.polyline(X, Y, channel, thickness, thickness * 0.55))
    else:  # what is left of a bolt: a few thin, disconnected stretches
        for start in pieces:
            shapes.append(d.polyline(X, Y, channel[start:start + 2], thickness * 0.4, 0.0))
    for kink in rng.choice(np.arange(1, count), size=min(count - 1, rng.integers(1, 4)), replace=False):
        if pieces is not None:
            continue
        direction = np.sign(channel[kink][0]) or 1.0
        points = [channel[kink]]
        for _ in range(rng.integers(2, 4)):
            points.append(np.clip(points[-1] + np.array((direction * rng.uniform(0.1, 0.24), -rng.uniform(0.08, 0.22))), -0.9, 0.9))
        shapes.append(d.polyline(X, Y, np.array(points), thickness * 0.5, 0.0))
    return d.union(*shapes)


@asset("bolt_strike", style="Lightning", grid=2, mode="OneShot", seconds=0.33, kind="mask", tint=(255, 226, 120), config_key="BoltStrike",
       purpose="a short discharge: three different bolts, then a thin remainder. Play once; fade only at the end")
def bolt_strike():
    X, Y = d.grid(frame_size(ASSETS["bolt_strike"]), zoom=0.84)
    frames = []
    for index in range(4):
        shape = bolt(X, Y, ("bolt", index)) if index < 3 else bolt(X, Y, ("bolt", 2), pieces=(0, 2, 3))
        frames.append(d.border_fade(X, Y, d.paint(X, [(d.inset(shape, -0.05), LINE), (d.inset(shape, -0.024), BAND), (shape, CORE)])))
    return frames
