"""Generation 2 fire prototype: sheets, previews, animation and the comparison with generation 1.

Run:  blender --background --python assets/VfxLibrary/prototypes/fire/make_fire.py
Writes into prototypes/fire/out/:
  fire2_side.png / fire2_back.png   4x4 sheets of the same 16 drawings seen from the side and from behind (the caster's view)
  fire2_side_anim.png, fire2_back_anim.png   the loops playing at 12 drawings per second (open in a web browser)
  compare_gen1_gen2.png              generation 1 (fire_comet) above generation 2, same scale, light floor and dark
  fire2_lobes.json                   the lobes of every drawing, for the 3D prototype (perspective.py)
Nothing here is registered in the library or in Config/VfxAssets: it is a prototype under evaluation.
"""
import json, os, sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
LIBRARY = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(LIBRARY, "lib"))
sys.path.insert(0, LIBRARY)
sys.path.insert(0, HERE)

import mye_draw as d  # noqa: E402
import lobes as fire2  # noqa: E402

OUT = os.path.join(HERE, "out")
SIDE_WINDOW = (-1.25, 1.25, -0.5, 2.0)
BACK_WINDOW = (-0.95, 0.95, -0.95, 0.95)


def main():
    side, axial, data = [], [], []
    for frame in range(fire2.LOOP):
        parts = fire2.lobes(frame)
        side.append(fire2.render(parts, 256, "side", SIDE_WINDOW))
        axial.append(fire2.render(parts, 256, "back", BACK_WINDOW, light=(0.45, 0.4, 0.8), focus=(0.1, 0.1), focus_reach=0.9))
        data.append(fire2.lobes_as_dicts(frame))
        print("drawing", frame)
    d.write_png(os.path.join(OUT, "fire2_side.png"), d.sheet(side, 4))
    d.write_png(os.path.join(OUT, "fire2_back.png"), d.sheet(axial, 4))
    d.write_apng(os.path.join(OUT, "fire2_side_anim.png"), d.playback(side, 256), 1 / 12)
    d.write_apng(os.path.join(OUT, "fire2_back_anim.png"), d.playback(axial, 256), 1 / 12)
    with open(os.path.join(OUT, "fire2_lobes.json"), "w", encoding="utf-8") as handle:
        json.dump({"loop": fire2.LOOP, "frames": data}, handle)

    # Generation 1 against generation 2: eight consecutive drawings of each, light floor and dark.
    from styles import fire as gen1
    rows = [gen1.fire_comet()[:8], side[:8], axial[:8]]
    cell = 190
    board = np.ones((len(rows) * cell * 2 + 8, 8 * cell, 3))
    for band, ground in enumerate((d.LIGHT_GROUND, d.DARK_GROUND)):
        top = band * (len(rows) * cell + 8)
        board[top:top + len(rows) * cell] = ground
        for row, frames in enumerate(rows):
            for column, frame in enumerate(frames):
                d.over(board, d.resize(frame, cell), column * cell, top + row * cell)
    d.write_png(os.path.join(OUT, "compare_gen1_gen2.png"), np.dstack([board, np.ones(board.shape[:2])]))
    print("wrote", OUT)


main()
