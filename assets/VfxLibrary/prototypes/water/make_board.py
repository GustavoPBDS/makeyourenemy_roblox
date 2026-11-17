"""Board of every Water drawing on the light arena floor and on dark (what a reviewer checks first).

Run:  D:\\Apps\\blender.exe --background --python assets/VfxLibrary/prototypes/water/make_board.py
Writes prototypes/water/out/water1_board_<name>.png. Artistic prototype: nothing here is published.
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import water_art as wa  # noqa: E402

OUT = os.path.join(HERE, "out")


def strip_board(texture, repeat=2):
    """A strip texture tiled `repeat` times, on light (top) and dark (bottom)."""
    tiled = np.concatenate([texture] * repeat, axis=1)
    h, w = tiled.shape[:2]
    out = np.ones((h * 2 + 8, w, 3))
    for band, ground in enumerate((d.LIGHT_GROUND, d.DARK_GROUND)):
        area = np.ones((h, w, 3)) * ground
        d.over(area, tiled)
        out[band * (h + 8):band * (h + 8) + h] = area
    return np.dstack([out, np.ones(out.shape[:2])])


def main():
    boards = {
        "flow": strip_board(wa.flow_texture()),
        "flow_heal": strip_board(wa.flow_texture(wa.HEAL)),
        "wave": strip_board(wa.wave_texture()),
        "wave_heal": strip_board(wa.wave_texture(wa.HEAL)),
        "crown": d.preview(wa.flipbook(wa.crown_drawing), columns=8, cell=180),
        "bloom_heal": d.preview(wa.flipbook(wa.crown_drawing, pal=wa.HEAL, heal=True), columns=8, cell=180),
        "burst": d.preview(wa.flipbook(wa.burst_drawing, count=6), columns=6, cell=200),
        "ring": d.preview(wa.flipbook(wa.ring_drawing), columns=8, cell=180),
        "ring_heal": d.preview(wa.flipbook(wa.ring_drawing, pal=wa.HEAL, converge=True), columns=8, cell=180),
        "small": d.preview([wa.foam_cluster(seed=s) for s in range(4)] + [wa.drop_sprite(kind="round"), wa.drop_sprite(kind="long"),
                            wa.drop_sprite(wa.HEAL, "round"), wa.foam_cluster(wa.HEAL, 9)], columns=8, cell=128),
    }
    for name, image in boards.items():
        d.write_png(os.path.join(OUT, f"water1_board_{name}.png"), image)
        print("wrote", name, image.shape)


main()
