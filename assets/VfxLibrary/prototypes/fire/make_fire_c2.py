"""Generation 2, iteration C refined (C2): the files to PUBLISH for Fireball V2 (experimental), their
manifest, and the animated previews.

Run:  blender --background --python assets/VfxLibrary/prototypes/fire/make_fire_c2.py
Writes
  assets/Fireball/v2/publish/<Key>.png   exactly the images to publish; <Key> = the key expected in
                                         Config/VfxAssets.Textures (docs/art-production/fireball/V2_ASSET_CONTRACT.md)
  assets/Fireball/v2/publish/manifest.json   machine-readable contract: grid, cells, order, timing,
                                         anchor, size in studs, rows, trail and particle parameters
  assets/Fireball/v2/publish/reference/FireballV2TrailReversed.png   the trail texture mirrored, ONLY if the
                                         Lab shows the ribbon's head at the old end (not in the list)
  prototypes/fire/out/fire5_*.mp4         previews of every sheet at its timing, light floor and dark
Iteration C's files (fire4_*) are not touched.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import mye_mass as m  # noqa: E402
import mye_video as v  # noqa: E402
import fire_c2 as f2  # noqa: E402
import phases_c2 as p2  # noqa: E402
from make_fire_c import downsample, empty, fragment_frames, held, on_floors  # noqa: E402

OUT = os.path.join(HERE, "out")
PUBLISH = os.path.join(REPO, "assets", "Fireball", "v2", "publish")
CELL = 256
FLIGHT_WINDOW = (-2.0, 2.0, -2.0, 2.0)  # centred on the head: the sprite turns around its own centre
ROWS5 = [0, 45, 90, 135, 180]
ROWS7 = [0, 15, 32, 55, 90, 135, 165]
SHEET_ANGLES = sorted(set(ROWS5) | set(ROWS7))
STUDS_PER_UNIT = 2.2  # the ball is about 3 studs across, as in iterations B and C


def flight_cells(angle):
    cells = []
    for i in range(3):
        drawing, palette = p2.launch(i)
        cells.append(m.render(drawing, angle=angle, size=CELL, palette=palette, window=FLIGHT_WINDOW))
    for i in range(f2.LOOP):
        drawing = f2.drawing(i)
        drawing["halo"] = 0.014
        cells.append(m.render(drawing, angle=angle, size=CELL, palette=f2.FLIGHT, window=FLIGHT_WINDOW))
    return cells


def trail_texture(width=512, height=128):
    """A continuous ribbon of fire for a Trail in Stretch mode (U = 0 at the newest end, where the ball
    is): a root that swells, a long smooth taper, a gentle S, a hot yellow core that runs out half way
    with a pointed end, and only near the old end one break (it dissipates; it
    is never a dotted line). Width and colour over the lifetime come from the Trail itself."""
    X, Y = np.meshgrid((np.arange(width) + 0.5) / width, (np.arange(height) + 0.5) / height)
    u = X
    half = 0.44 * (0.55 + 0.45 * np.clip(u / 0.12, 0, 1)) * np.where(u > 0.12, 1 - 0.8 * ((u - 0.12) / 0.88) ** 0.9, 1.0)
    half = half * np.sqrt(np.clip(u / 0.02, 0, 1))  # a round root
    centre = 0.5 + 0.07 * np.sin(2 * math.pi * (1.25 * u + 0.1)) * np.clip(u * 3, 0, 1)
    wave = 0.022 * np.sin(2 * math.pi * 5.5 * u + 1.3) + 0.012 * np.sin(2 * math.pi * 11 * u)
    distance = np.abs(Y - centre)
    inside = np.clip((half + wave - distance) * height * 0.6, 0, 1)
    gaps = ((u > 0.8) & (u < 0.835)) | (u > 0.975)  # one break near the old end: it tears, it is not dotted
    alpha = inside * (~gaps)
    hot_half = half * 0.48 * np.clip(1 - u / 0.55, 0, 1) ** 0.7
    hot = np.clip((hot_half - distance) * height * 0.6, 0, 1)
    body = np.array((238, 80, 32)) / 255.0
    cool = np.array((186, 40, 26)) / 255.0
    yellow = np.array((255, 212, 66)) / 255.0
    base = body * (1 - m.ramp(0.45, 0.85, u))[..., None] + cool * m.ramp(0.45, 0.85, u)[..., None]
    rgb = base * (1 - hot[..., None]) + yellow * hot[..., None]
    return np.dstack([rgb, alpha])


def manifest():
    flight_anchor = [0.5, 0.5]
    impact_anchor = list(m.anchor_pixel(1.0, p2.IMPACT_WINDOW))
    hand_anchor = list(m.anchor_pixel(1.0, m.WINDOW))
    burn_anchor = list(m.anchor_pixel(1.0, p2.BURN_WINDOW))
    lick_anchor = list(m.anchor_pixel(1.0, p2.ph.BURN_WINDOW))
    entries = {}
    for angle in SHEET_ANGLES:
        entries[f"FireballV2FlightA{angle}"] = {
            "file": f"FireballV2FlightA{angle}.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256,
            "viewAngle": angle, "rowSets": [name for name, rows in (("5", ROWS5), ("7", ROWS7)) if angle in rows],
            "cells": {"launch": [0, 1, 2], "loop": list(range(3, 15)), "empty": [15]},
            "play": "launch cells 0,1,2 one frame each (24 fps), then loop 3..14 from cell 7 (drawing 4), 12 drawings per second, each held 2 frames at 24 fps",
            "anchor": flight_anchor, "pivot": "centre of the cell (anchor = centre: turn the image around its centre)",
            "sizeStuds": round((FLIGHT_WINDOW[1] - FLIGHT_WINDOW[0]) * STUDS_PER_UNIT, 2),
            "up": "the wake (opposite of the flight direction) as seen on screen",
        }
    entries["FireballV2FlightAtlas5"] = {
        "file": "FireballV2FlightAtlas5.png", "size": [1024, 1024], "grid": [8, 8], "cell": 128,
        "cells": "cell = row * 12 + drawing; rows 0..4 = view angles 0, 45, 90, 135, 180; drawings = the 12 loop drawings; cells 60..63 empty",
        "use": "low-memory / low-quality fallback of the 5-row impostor (no launch cells: use the loop from drawing 0)",
        "anchor": flight_anchor, "sizeStuds": round((FLIGHT_WINDOW[1] - FLIGHT_WINDOW[0]) * STUDS_PER_UNIT, 2),
    }
    entries["FireballV2Hand"] = {
        "file": "FireballV2Hand.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256,
        "cells": {"charge": list(range(0, 8)), "residue": list(range(8, 14)), "empty": [14, 15]},
        "holdsFrames24": {"charge": p2.TIMING["charge"], "residue": p2.TIMING["residue"]},
        "play": "charge 0..7 over castTime (0.45 s: holds 2,2,2,1,1,1,1,1 frames at 24 fps), then at the release the residue 8..13 (holds 2,2,2,3,3,3 = 0.63 s) at the hand while the ball flies",
        "anchor": hand_anchor, "pivot": "none (no rotation); up = world up", "sizeStuds": round((m.WINDOW[1] - m.WINDOW[0]) * STUDS_PER_UNIT, 2),
        "attach": "the palm (RightHand attachment of the cast)",
    }
    for angle in (0, 45, 90):
        entries[f"FireballV2ImpactA{angle}"] = {
            "file": f"FireballV2ImpactA{angle}.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256,
            "viewAngle": angle, "viewAngleIs": "horizontal angle between (camera - impact) and the surface normal; > 90 uses 90; the other side: mirror the image (flip U)",
            "cells": {"impact": list(range(0, 12)), "empty": [12, 13, 14, 15]},
            "holdsFrames24": p2.TIMING["impact"],
            "play": "OneShot: 6 drawings on 2s then 6 on 3s = 30 frames = 1.25 s. Fire and smoke are in the same cells (the smoke is drawn over the fire from cell 3)",
            "anchor": impact_anchor, "anchorIs": "the CENTRE of the burst, which is placed in front of the surface: position = contact point + normal * centreStuds",
            "centreStuds": round(p2.IMPACT_CENTRE * 6.0 / 0.9, 2),
            "sizeStuds": round((p2.IMPACT_WINDOW[1] - p2.IMPACT_WINDOW[0]) * 6.0 / 0.9, 2),
            "pivot": "none; up = world up", "blastRadiusStuds": 6,
        }
    entries["FireballV2BurnLoop"] = {
        "file": "FireballV2BurnLoop.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256,
        "cells": {"loop": list(range(0, 12)), "end": [12, 13, 14, 15]},
        "play": "the clinging fire on the target: loop 0..11 at 12 per second (each held 2 frames at 24 fps) for the status duration (3 s), its size going from 1.0 to 0.6 over that time; then the end 12..15 (holds 2,2,3,3 = 0.42 s)",
        "anchor": burn_anchor, "pivot": "none; up = world up", "sizeStuds": round((p2.BURN_WINDOW[1] - p2.BURN_WINDOW[0]) * 4.4, 2),
        "attach": "the point of impact on the target (one per burning target)",
    }
    entries["FireballV2BurnLick"] = {
        "file": "FireballV2BurnLick.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256,
        "cells": "16 cells with the holds built in (growth 3 cells, peak and death 13): a particle flipbook OneShot over its lifetime",
        "particle": {"FlipbookLayout": "Grid4x4", "FlipbookMode": "OneShot", "Lifetime": [0.7, 1.0], "Size": [2.4, 3.6], "Rotation": [-12, 12], "Speed": [0.8, 1.6], "SpreadAngle": [10, 10], "Rate": "about 6 per second at the start, falling to 1 by the end of the status", "LightInfluence": 0, "Orientation": "FacingCamera", "emitFrom": "within 2 studs of the clinging fire"},
        "anchor": lick_anchor,
    }
    entries["FireballV2Trail"] = {
        "file": "FireballV2Trail.png", "size": [512, 128],
        "trail": {
            "TextureMode": "Stretch", "U": "0 at the newest end (the ball). If the Lab shows the head at the old end, publish reference/FireballV2TrailReversed.png instead",
            "count": 2, "FaceCamera": True, "LightInfluence": 0, "LightEmission": 0,
            "main": {"Lifetime": 0.22, "widthStuds": 1.25, "orbitRadiusStuds": 0.9, "breathe": 0.25, "turnsPerSecond": 2.5, "behindHeadStuds": 0.8, "phaseDeg": 0},
            "second": {"Lifetime": 0.16, "widthStuds": 0.85, "orbitRadiusStuds": 0.65, "breathe": 0.25, "turnsPerSecond": 2.5, "behindHeadStuds": 0.7, "phaseDeg": 160},
            "orbit": "the two attachments of each Trail turn around the flight axis at turnsPerSecond (2.5: about half a turn along a 0.22 s ribbon, so the S shows; at 1 turn per second the ribbons came out almost straight, like a laser), the radius breathing by +-breathe at 1.7 Hz so the S is not regular; width = distance between the two attachments of the Trail",
            "WidthScale": [[0, 0.8], [0.15, 1.0], [1, 0.3]],
            "Color": [[0, [1, 1, 1]], [0.6, [1, 0.8, 0.68]], [1, [0.62, 0.34, 0.3]]],
            "Transparency": [[0, 0], [0.55, 0.12], [1, 1]],
            "atImpact": "set Enabled = false and let the ribbon fade over its lifetime (do not destroy it at once)",
        },
    }
    entries["FireballV2Fragment"] = {
        "file": "FireballV2Fragment.png", "size": [256, 256], "grid": [2, 2], "cell": 128,
        "particle": {"FlipbookLayout": "Grid2x2", "FlipbookMode": "Loop", "FlipbookFramerate": 12, "Lifetime": [0.25, 0.45], "Size": [[0, 0.55], [1, 0.15]], "Speed": [1.5, 4], "Drag": 3, "Acceleration": [0, 0, 1], "Rate": 18, "Color": [[0, [1, 1, 1]], [1, [1, 0.35, 0.2]]], "VelocityInheritance": 0, "LightInfluence": 0, "emitFrom": "1.3 studs behind the head (the torn tips): the bits stay where they tore off"},
    }
    return {
        "skill": "Fireball", "version": "v2 (experimental, iteration C2)", "fps": 24,
        "timing": {"castTime": 0.45, "speedStudsPerSecond": 70, "spawnOffset": 2, "blastRadius": 6, "burnSeconds": 3},
        "impostor": {
            "rowSets": {"5": ROWS5, "7": ROWS7},
            "viewAngle": "degrees between (camera - ball) and the wake (= -flight direction): 0 from behind (the caster), 180 from the front",
            "pick": "nearest row of the set, switched ONLY when the drawing changes (every 2 frames at 24 fps), with hysteresis: keep the row until the angle is past the midpoint to the next row by 8 degrees (5 rows) or 6 degrees (7 rows)",
            "rotation": "turn the image so its up is the wake projected on the screen; when the projected wake is shorter than a quarter of the sprite (looking along the flight), keep the last rotation",
            "crossFade": "never",
        },
        "light": {
            "ball": {"Color": [1, 0.5, 0.15], "Range": 12, "Brightness": "0.55 x (1 + 0.15 sin(2 pi 7.3 t) + 0.08 sin(2 pi 13.1 t))"},
            "charge": {"Color": [1, 0.6, 0.2], "Range": 8, "Brightness": "0.12 -> 0.52 over castTime"},
            "impact": {"Color": [[0, [1, 0.9, 0.6]], [3, [1, 0.55, 0.2]]], "Range": 16, "BrightnessByFrame24": [1.5, 1.15, 0.9, "then 0.8 * exp(-(frame - 3) / 6) until frame 26"], "position": "contact + normal * 1.5"},
            "burn": {"Color": [1, 0.5, 0.15], "Range": 9, "Brightness": "0.25 with a slow flicker, fading to 0 over the status"},
        },
        "textures": entries,
    }


def write_mp4(name, frames):
    v.write_mp4(os.path.join(OUT, name), frames, fps=24)


def main():
    os.makedirs(PUBLISH, exist_ok=True)
    os.makedirs(os.path.join(PUBLISH, "reference"), exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    flights = {}
    for angle in SHEET_ANGLES:
        cells = flight_cells(angle)
        flights[angle] = cells
        d.write_png(os.path.join(PUBLISH, f"FireballV2FlightA{angle}.png"), d.sheet(cells + [empty()], 4))
    atlas = [downsample(flights[a][3 + i], 2) for a in ROWS5 for i in range(f2.LOOP)]
    d.write_png(os.path.join(PUBLISH, "FireballV2FlightAtlas5.png"), d.sheet(atlas + [empty(128)] * 4, 8))

    hand = [m.render(p2.charge(i), angle=90, size=CELL, palette=p2.CHARGE) for i in range(p2.CHARGE_DRAWINGS)]
    hand += [m.render(p2.residue(i), angle=90, size=CELL, palette=p2.CHARGE) for i in range(6)]
    d.write_png(os.path.join(PUBLISH, "FireballV2Hand.png"), d.sheet(hand + [empty(), empty()], 4))

    impacts = {}
    for angle in (0, 45, 90):
        cells = []
        for i in range(p2.IMPACT_DRAWINGS):
            layers = p2.impact(i)
            cells.append(m.render_layers(layers, size=CELL, basis=p2.impact_view(angle), window=p2.IMPACT_WINDOW) if layers else empty())
        impacts[angle] = cells
        d.write_png(os.path.join(PUBLISH, f"FireballV2ImpactA{angle}.png"), d.sheet(cells + [empty()] * 4, 4))

    loop = [m.render(p2.burn_loop(i), angle=90, size=CELL, palette=p2.BURN, window=p2.BURN_WINDOW) for i in range(12)]
    end = [m.render(p2.burn_end(i), angle=90, size=CELL, palette=p2.BURN, window=p2.BURN_WINDOW) for i in range(4)]
    d.write_png(os.path.join(PUBLISH, "FireballV2BurnLoop.png"), d.sheet(loop + end, 4))
    licks = [m.render(p2.burn_lick(i, 0), angle=90, size=CELL, palette=p2.BURN, window=p2.ph.BURN_WINDOW) for i in range(10)]
    d.write_png(os.path.join(PUBLISH, "FireballV2BurnLick.png"), d.sheet([licks[c] for c in p2.ph.BURN_CELLS], 4))

    trail = trail_texture()
    d.write_png(os.path.join(PUBLISH, "FireballV2Trail.png"), trail)
    d.write_png(os.path.join(PUBLISH, "reference", "FireballV2TrailReversed.png"), trail[:, ::-1])
    d.write_png(os.path.join(PUBLISH, "FireballV2Fragment.png"), d.sheet(fragment_frames(), 2))
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest(), handle, indent=2)

    # previews
    frames = []
    for _ in range(3):
        for i in range(f2.LOOP):
            row = np.concatenate([on_floors(flights[a][3 + i]) for a in ROWS5], axis=1)
            frames += [row, row]
    write_mp4("fire5_flight_views5.mp4", frames)
    frames = []
    for _ in range(3):
        for i in range(f2.LOOP):
            row = np.concatenate([on_floors(flights[a][3 + i]) for a in ROWS7], axis=1)
            frames += [row, row]
    write_mp4("fire5_flight_views7.mp4", frames)
    frames = []
    for _ in range(4):
        frames += [on_floors(c) for c in held(hand[:8], p2.TIMING["charge"])]
        frames += [on_floors(c) for c in held(hand[8:], p2.TIMING["residue"])]
        frames += [on_floors(empty())] * 8
    write_mp4("fire5_hand.mp4", frames)
    frames = []
    for _ in range(3):
        for i in range(p2.IMPACT_DRAWINGS):
            frames += [np.concatenate([on_floors(impacts[a][i]) for a in (0, 45, 90)], axis=1)] * p2.TIMING["impact"][i]
        frames += [np.concatenate([on_floors(empty())] * 3, axis=1)] * 10
    write_mp4("fire5_impact_views.mp4", frames)
    frames = []
    for _ in range(3):
        frames += [np.concatenate([on_floors(c), on_floors(licks[p2.ph.BURN_CELLS[k % 16]])], axis=1) for k, c in enumerate(held(loop, [2] * 12))]
    frames += [np.concatenate([on_floors(c), on_floors(empty())], axis=1) for c in held(end, p2.TIMING["burn_end"])]
    write_mp4("fire5_burn.mp4", frames)
    print("C2 written to", PUBLISH, "and", OUT)


if __name__ == "__main__":
    main()
