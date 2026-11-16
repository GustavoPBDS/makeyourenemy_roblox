"""Generation 2, iteration C: sheets, atlas, phase sheets, textures and their animated previews.

Run:  blender --background --python assets/VfxLibrary/prototypes/fire/make_fire_c.py
Writes into prototypes/fire/out/ (iteration A = fire2_*, iteration B = fire3_*, kept as they are):
  fire4_flight_a<angle>.png   one 4x4 sheet (256 px cells) per view angle 0, 45, 90, 135, 180, and
                              15, 32, 55, 165 for the 7-row alternative (0, 15, 32, 55, 90, 135, 165):
                              cells 0-2 the launch (compress, release, settle), 3-14 the flight loop
                              (12 drawings, 12 per second), 15 empty. Up = the wake on screen.
  fire4_flight_atlas.png      the compact impostor: 8x8, 128 px; cell = angle_row * 12 + drawing
                              (rows 0..4 = 0, 45, 90, 135, 180 degrees); cells 60-63 empty
  fire4_hand.png              4x4: the charge (cells 0-7) then what keeps burning at the hand after the
                              throw (8-13). Seen from the side, up = world up, anchor = the hand.
  fire4_impact_a<angle>.png   4x4: 12 impact drawings (fire and smoke), seen 0 (from the caster, facing
                              the wall), 45, 90 degrees around the vertical; up = world up
  fire4_burn.png, fire4_burn_b.png   one burning patch's life, 16 cells with the holds built in (a
                              particle flipbook plays its cells evenly over its lifetime), two variants
  fire4_trail.png             ribbon texture for the Trails (U along the trail, V across), broken
  fire4_fragment.png          2x2 flipbook of a torn fragment tumbling (ParticleEmitter)
  fire4_*.mp4                 the same, animated at their timing, on the light and the dark floor
  fire4_lobes.json            the drawings' lobes (flight), for the scene and impostor tools
Nothing here is registered in the library or in Config/VfxAssets: a prototype under evaluation.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.abspath(os.path.join(HERE, "..", "..", "lib"))
sys.path.insert(0, LIB)
sys.path.insert(0, HERE)

import mye_draw as d  # noqa: E402
import mye_mass as m  # noqa: E402
import mye_video as v  # noqa: E402
import fire_c as fc  # noqa: E402
import phases_c as ph  # noqa: E402

OUT = os.path.join(HERE, "out")
ANGLES = [0, 45, 90, 135, 180]  # the 5-row impostor (and the compact atlas)
DENSE = [0, 15, 32, 55, 90, 135, 165]  # the 7-row alternative, dense near the flight axis (impostor_c.py)
SHEET_ANGLES = sorted(set(ANGLES) | set(DENSE))
IMPACT_ANGLES = [0, 45, 90]
CELL = 256
LIGHT = np.array((0.80, 0.81, 0.84))
DARK = np.array((0.11, 0.12, 0.16))


def empty(size=CELL):
    return np.zeros((size, size, 4))


def flight_cells(angle):
    cells = []
    for i in range(3):
        drawing, palette = ph.launch(i)
        cells.append(m.render(drawing, angle=angle, size=CELL, palette=palette))
    for i in range(fc.LOOP):
        cells.append(m.render(fc.drawing(i), angle=angle, size=CELL, palette=fc.FLIGHT))
    return cells


def on_floors(rgba):
    """A cell on the light floor and on the dark one, side by side (RGB)."""
    a = rgba[..., 3:4]
    return np.concatenate([LIGHT * (1 - a) + rgba[..., :3] * a, DARK * (1 - a) + rgba[..., :3] * a], axis=1)


def held(cells, holds):
    """Frames at 24 per second from drawings and how many frames each is held."""
    return [cell for cell, n in zip(cells, holds) for _ in range(n)]


def downsample(rgba, factor):
    h, w = rgba.shape[:2]
    return rgba.reshape(h // factor, factor, w // factor, factor, 4).mean(axis=(1, 3))


def trail_texture(width=512, height=128):
    """A broken flame ribbon: three tapering segments of different lengths with gaps between them (a
    discontinuous trail), a wavy hot middle, torn red edges. Seamless along U (Wrap mode)."""
    X, Y = np.meshgrid((np.arange(width) + 0.5) / width, (np.arange(height) + 0.5) / height)
    hot = np.array((255, 206, 60)) / 255.0
    body = np.array((232, 62, 30)) / 255.0
    alpha = np.zeros(X.shape)
    inner = np.zeros(X.shape)
    for start, end, w, phase in ((0.02, 0.44, 0.36, 0.0), (0.52, 0.8, 0.28, 1.7), (0.86, 0.97, 0.18, 3.1)):
        t = np.clip((X - start) / (end - start), 0, 1)
        inside = (X >= start) & (X <= end)
        half = w * (1 - t) ** 0.55 * np.sqrt(np.clip(t / 0.07, 0, 1))  # round head, long tapering tail
        centre = 0.5 + 0.08 * np.sin(2 * math.pi * (X * 3 + phase / 6.28))
        torn = 0.035 * (1 - 2 * np.abs(np.sin(31 * X + phase))) + 0.02 * np.sin(57 * X + 2 * phase)
        distance = np.abs(Y - centre)
        alpha = np.maximum(alpha, inside * np.clip((half - distance + torn) * height * 0.7, 0, 1))
        inner = np.maximum(inner, inside * np.clip((half * 0.45 * (1 - t) - distance) * height * 0.7, 0, 1))
    rgb = body * (1 - inner[..., None]) + hot * inner[..., None]
    return np.dstack([rgb, alpha])


def fragment_frames(size=128):
    out = []
    for k in range(4):
        piece = {"fragments": [m.Fragment(np.zeros(3), m.unit(np.array((math.cos(k * 0.8), math.sin(k * 0.8) * 0.4, 0.3))), 0.55, 5, ("frag", 0), "fragment"),
                               m.Fragment(np.zeros(3), m.unit(np.array((math.cos(k * 0.8), math.sin(k * 0.8) * 0.4, 0.3))), 0.3, 5, ("frag", 1), "hot")]}
        palette = {"body": (232, 62, 30), "halo": None, "fragment": (236, 84, 32), "hot": (255, 214, 70)}
        out.append(m.render(piece, angle=90 - 25 * k, size=size, palette=palette, window=(-1.4, 1.4, -1.4, 1.4)))
    return out


def write_mp4(name, frames):
    v.write_mp4(os.path.join(OUT, name), frames, fps=24)


def main():
    os.makedirs(OUT, exist_ok=True)
    flights = {}
    for angle in SHEET_ANGLES:
        cells = flight_cells(angle)
        flights[angle] = cells
        d.write_png(os.path.join(OUT, f"fire4_flight_a{angle}.png"), d.sheet(cells + [empty()], 4))
    atlas = [downsample(flights[a][3 + i], 2) for a in ANGLES for i in range(fc.LOOP)]
    d.write_png(os.path.join(OUT, "fire4_flight_atlas.png"), d.sheet(atlas + [empty(128)] * 4, 8))

    hand = [m.render(ph.charge(i), angle=90, size=CELL, palette=fc.CHARGE) for i in range(ph.CHARGE_DRAWINGS)]
    hand += [m.render(ph.residue(i), angle=90, size=CELL, palette=fc.CHARGE) for i in range(6)]
    d.write_png(os.path.join(OUT, "fire4_hand.png"), d.sheet(hand + [empty(), empty()], 4))

    impacts = {}
    for angle in IMPACT_ANGLES:
        cells = []
        for i in range(ph.IMPACT_DRAWINGS):
            layers = ph.impact(i)
            cells.append(m.render_layers(layers, size=CELL, basis=ph.impact_view(angle), window=ph.IMPACT_WINDOW) if layers else empty())
        impacts[angle] = cells
        d.write_png(os.path.join(OUT, f"fire4_impact_a{angle}.png"), d.sheet(cells + [empty()] * 4, 4))

    burns = []
    for variant, name in ((0, "fire4_burn.png"), (1, "fire4_burn_b.png")):
        drawings = [m.render(ph.burn(i, variant), angle=90, size=CELL, palette=ph.BURN, window=ph.BURN_WINDOW) for i in range(10)]
        burns.append(drawings)
        d.write_png(os.path.join(OUT, name), d.sheet([drawings[c] for c in ph.BURN_CELLS], 4))

    d.write_png(os.path.join(OUT, "fire4_trail.png"), trail_texture())
    d.write_png(os.path.join(OUT, "fire4_fragment.png"), d.sheet(fragment_frames(), 2))

    with open(os.path.join(OUT, "fire4_lobes.json"), "w", encoding="utf-8") as handle:
        frames = []
        for i in range(fc.LOOP):
            drawing = fc.drawing(i)
            frames.append({"role": drawing["role"], "body": [{"centre": [float(x) for x in l.centre], "short": float(l.short), "long": float(l.long), "axis": [float(x) for x in l.axis]} for l in drawing["body"]]})
        json.dump({"loop": fc.LOOP, "roles": fc.ROLES, "window": m.WINDOW, "anchor_pixel_256": m.anchor_pixel(256), "frames": frames}, handle)

    # Animated previews (MP4, double click to play), every view of a phase side by side.
    flight_frames = []
    for loop in range(3):
        for i in range(fc.LOOP):
            row = np.concatenate([on_floors(flights[a][3 + i]) for a in ANGLES], axis=1)
            flight_frames += [row, row]  # on 2s
    write_mp4("fire4_flight_views.mp4", flight_frames)
    launch_frames = []
    for loop in range(4):
        for i in list(range(3)) + list(range(3, 15)):
            row = np.concatenate([on_floors(flights[a][i]) for a in ANGLES], axis=1)
            launch_frames += [row] * (1 if i < 3 else 2)
    write_mp4("fire4_launch_views.mp4", launch_frames)
    hand_frames = []
    for loop in range(4):
        hand_frames += [on_floors(c) for c in held(hand[:8], ph.TIMING["charge"])]
        hand_frames += [on_floors(c) for c in held(hand[8:], ph.TIMING["residue"])]
        hand_frames += [on_floors(empty())] * 8
    write_mp4("fire4_hand.mp4", hand_frames)
    impact_frames = []
    for loop in range(3):
        for i in range(ph.IMPACT_DRAWINGS):
            row = np.concatenate([on_floors(impacts[a][i]) for a in IMPACT_ANGLES], axis=1)
            impact_frames += [row] * ph.TIMING["impact"][i]
        impact_frames += [np.concatenate([on_floors(empty())] * len(IMPACT_ANGLES), axis=1)] * 10
    write_mp4("fire4_impact_views.mp4", impact_frames)
    burn_frames = []
    for loop in range(4):
        for c in range(16):
            row = np.concatenate([on_floors(burns[0][ph.BURN_CELLS[c]]), on_floors(burns[1][ph.BURN_CELLS[(c + 5) % 16]])], axis=1)
            burn_frames += [row, row]
    write_mp4("fire4_burn.mp4", burn_frames)
    print("fire4 written to", OUT)


if __name__ == "__main__":
    main()
