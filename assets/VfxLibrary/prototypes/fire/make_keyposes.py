"""Generation 2, iteration B: sheets, impostor atlas, previews and comparisons.

Run:  blender --background --python assets/VfxLibrary/prototypes/fire/make_keyposes.py
Writes into prototypes/fire/out/ (iteration A's files, fire2_*, are left as they are):
  fire3_<palette>_a<angle>.png   one 4x4 sheet per palette and view angle (12 drawings + 4 empty cells)
                                 angles: 0 caster (behind), 45, 90 side, 135, 180 target (in front)
  fire3_atlas.png                IMPOSTOR ATLAS: 8x8, 128 px cells, flight palette. Cell = angle_row * 12
                                 + drawing, angle rows 0..4 = 0, 45, 90, 135, 180 degrees. 4 cells empty.
  fire3_<palette>_a<angle>_anim.png   the loop at 12 drawings per second (open in a web browser)
  fire3_turntable_anim.png       the view angle sweeping 0 -> 180 -> 0 while the loop plays, the way the
                                 game script would pick the atlas row: the nearest one, switched only when
                                 the drawing changes (recommended)
  fire3_turntable.png            the same sweep as a still strip (12 steps of 15 degrees)
  fire3_turntable_crossfade*.png the alternative: the two nearest rows blended (shows ghost edges)
  compare_iterations.png         8 consecutive drawings: generation 1, iteration A, iteration B idle,
                                 iteration B flight (side views), on the light arena floor and on dark
  fire3_lobes.json               the lobes of every drawing (for perspective_b.py)
Nothing here is registered in the library or in Config/VfxAssets: it is a prototype under evaluation.
"""
import json, math, os, sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
LIBRARY = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(LIBRARY, "lib"))
sys.path.insert(0, LIBRARY)
sys.path.insert(0, HERE)

import mye_draw as d  # noqa: E402
import keyposes as kp  # noqa: E402

OUT = os.path.join(HERE, "out")
ANGLES = [0, 45, 90, 135, 180]
CELL = 256


def pad(frames, total):
    empty = np.zeros_like(frames[0])
    return frames + [empty] * (total - len(frames))


def crossfade(a, b, t):
    """The game's cross-fade: the 'from' image fully drawn, the 'to' image over it at opacity t
    (no see-through dip in the middle, unlike fading both)."""
    out = a.copy()
    alpha = b[..., 3:4] * t
    out[..., :3] = out[..., :3] * (1 - alpha) + b[..., :3] * alpha
    out[..., 3:4] = np.maximum(out[..., 3:4], alpha)
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    lobes = [kp.drawing(i) for i in range(kp.LOOP)]
    with open(os.path.join(OUT, "fire3_lobes.json"), "w", encoding="utf-8") as handle:
        json.dump({"loop": kp.LOOP, "order": kp.ORDER, "window": kp.WINDOW, "frames": [kp.as_dicts(l) for l in lobes]}, handle)

    rendered = {}
    for palette in ("flight", "idle"):
        for angle in ANGLES if palette == "flight" else [90]:
            frames = [kp.render(lobes[i], angle, CELL, palette, index=i) for i in range(kp.LOOP)]
            rendered[(palette, angle)] = frames
            d.write_png(os.path.join(OUT, f"fire3_{palette}_a{angle}.png"), d.sheet(pad(frames, 16), 4))
            d.write_apng(os.path.join(OUT, f"fire3_{palette}_a{angle}_anim.png"), d.playback(frames, CELL), 1 / 12)
            print("sheet", palette, angle)

    # Impostor atlas: 5 angle rows of 12 drawings, 128 px cells, one 1024 image.
    atlas = []
    for angle in ANGLES:
        atlas += [d.resize(f, 128) for f in rendered[("flight", angle)]]
    d.write_png(os.path.join(OUT, "fire3_atlas.png"), d.sheet(pad(atlas, 64), 8))

    # Turntable: what the game would show while the camera goes round the fireball, two ways.
    #   snap       the nearest angle row, chosen only when the drawing changes (12 times a second).
    #              Consecutive drawings already differ by ~40% of their silhouette, so the switch hides
    #              inside a change that happens anyway. Nothing is drawn twice.
    #   crossfade  the two nearest rows blended by the angle: ghost edges where the silhouettes differ.
    steps = 48
    for method in ("snap", "crossfade"):
        turntable = []
        for step in range(steps):
            sweep = 180 * (1 - abs(1 - 2 * step / steps))  # 0 -> 180 -> 0
            drawing = step % kp.LOOP
            if method == "snap":
                nearest = min(range(len(ANGLES)), key=lambda i: abs(ANGLES[i] - sweep))
                frame = rendered[("flight", ANGLES[nearest])][drawing]
            else:
                row = min(int(sweep // 45), len(ANGLES) - 2)
                t = (sweep - ANGLES[row]) / 45
                frame = crossfade(rendered[("flight", ANGLES[row])][drawing], rendered[("flight", ANGLES[row + 1])][drawing], t)
            turntable.append(frame)
        suffix = "" if method == "snap" else "_crossfade"
        d.write_apng(os.path.join(OUT, f"fire3_turntable{suffix}_anim.png"), d.playback(turntable, CELL), 1 / 12)
        # As a still: 12 evenly spaced steps of the sweep 0 -> 180 -> 0 (15 degrees each), light floor.
        still = turntable[::4]
        strip = np.ones((CELL, CELL * len(still), 3)) * d.LIGHT_GROUND
        for column, frame in enumerate(still):
            d.over(strip, frame, column * CELL, 0)
        d.write_png(os.path.join(OUT, f"fire3_turntable{suffix}.png"), np.dstack([strip, np.ones(strip.shape[:2])]))

    # Iterations side by side: 8 consecutive drawings each.
    from styles import fire as gen1
    import lobes as iteration_a
    rows = [
        gen1.fire_comet()[:8],
        [iteration_a.render(iteration_a.lobes(i), 256, "side", (-1.25, 1.25, -0.5, 2.0)) for i in range(8)],
        rendered[("idle", 90)][:8],
        rendered[("flight", 90)][:8],
    ]
    cell = 190
    board = np.ones((len(rows) * cell * 2 + 8, 8 * cell, 3))
    for band, ground in enumerate((d.LIGHT_GROUND, d.DARK_GROUND)):
        top = band * (len(rows) * cell + 8)
        board[top:top + len(rows) * cell] = ground
        for row, frames in enumerate(rows):
            for column, frame in enumerate(frames):
                d.over(board, d.resize(frame, cell), column * cell, top + row * cell)
    d.write_png(os.path.join(OUT, "compare_iterations.png"), np.dstack([board, np.ones(board.shape[:2])]))
    print("wrote", OUT, "head pixel in a", CELL, "cell:", kp.head_pixel(CELL))


main()
