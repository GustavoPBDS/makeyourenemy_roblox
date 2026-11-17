"""Boards of the iteration-2 Water drawings, on the light arena floor and on dark.

Run:  D:\\Apps\\blender.exe --background --python assets/VfxLibrary/prototypes/water/make_board2.py
Writes prototypes/water/out/water2_board_<name>.png. Artistic prototype: nothing here is published.
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import water2_art as w2  # noqa: E402

OUT = os.path.join(HERE, "out")


def strips(textures):
    """Each strip texture once (no tiling: the body is one stretched image), on light and dark, stacked."""
    rows = []
    for tex in textures:
        h, w = tex.shape[:2]
        for ground in (d.LIGHT_GROUND, d.DARK_GROUND):
            area = np.ones((h, w, 3)) * ground
            d.over(area, tex)
            rows.append(area)
            rows.append(np.ones((6, w, 3)) * 0.15)
    out = np.concatenate(rows, axis=0)
    return np.dstack([out, np.ones(out.shape[:2])])


def main():
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    boards = {
        "body": lambda: strips([w2.body_texture(phase=k) for k in range(2)] + [w2.body_texture(heavy=0.6, strands=2, seed=8)]),
        "crest": lambda: strips([w2.crest_texture()]),
        "tongue": lambda: strips([w2.tongue_texture(stage=s) for s in range(3)]),
        "fan": lambda: d.preview([w2.fan_drawing(p) for p in np.linspace(0.05, 0.95, 8)], columns=8, cell=200),
        "fan_seeds": lambda: d.preview([w2.fan_drawing(0.3, seed=s) for s in range(1, 5)], columns=4, cell=220),
        "puddle": lambda: d.preview([w2.puddle_drawing(p) for p in np.linspace(0.05, 0.95, 8)], columns=8, cell=200),
        "small": lambda: d.preview([w2.drop2_sprite(kind=k, seed=s) for k in ("moving", "falling", "film") for s in (0, 1)]
                                   + [w2.foam_sprite(seed=s) for s in range(2)], columns=8, cell=128),
        "heal": lambda: strips([w2.heal_texture(presence=0.7), w2.heal_texture(presence=1.3, seed=12)]),
    }
    for name, make in boards.items():
        if only and name not in only:
            continue
        image = make()
        d.write_png(os.path.join(OUT, f"water2_board_{name}.png"), image)
        print("wrote", name, image.shape)


main()
