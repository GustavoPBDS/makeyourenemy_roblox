"""Shared by every style: the small things that really are particles.
White masks (tinted by the effect), because they have a single tone.
"""
import mye_draw as d
from library import asset, frame_size, ASSETS


@asset("spark_streak", style="General", grid=2, mode="Random", kind="mask", size=256, tint=(255, 196, 84), config_key="SparkStreak",
       purpose="embers, sparks, droplets, grit: a short streak, head up. Align the particle to its motion; four variants")
def spark_streak():
    X, Y = d.grid(frame_size(ASSETS["spark_streak"]), zoom=0.9)
    variants = [
        [(0.0, -0.75), (0.0, -0.1), (0.0, 0.55)],  # straight
        [(-0.18, -0.7), (0.12, -0.1), (0.0, 0.55)],  # curved one way
        [(0.2, -0.6), (-0.14, 0.0), (0.02, 0.5)],  # curved the other way
        [(0.0, -0.3), (0.0, 0.1), (0.0, 0.45)],  # short: a grain
    ]
    frames = []
    for points in variants:
        shape = d.stroke(X, Y, list(reversed(points)), 0.2, 0.0, taper=0.8)  # round head at the top, tail thinning down
        frames.append(d.border_fade(X, Y, d.mask(X, shape)))
    return frames
