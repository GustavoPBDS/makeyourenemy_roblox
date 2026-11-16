"""Lightning, iteration 2: the few textures the technique needs, and a board of them.

Run:  blender --background --python assets/Lightning/prototype/v2/study2.py
Writes assets/Lightning/study/v2/ (study files, nothing to publish: there is no skill yet):
  LightningBand2.png     Beam texture of a THICK piece (U along, V across): white-dominant core, rim,
                         dark contour, sawtooth edges with a few barbs along U (Wrap, ~1.5 studs a repeat)
  LightningThread2.png   the same band WITHOUT the white core, for the pinched pieces between knots (the
                         core breaks where the band is thin: choose the texture by the piece's width)
  LightningCrackle2.png  4x4 flipbook of the preparation: 8 drawings x 2 cells (broken fragments that
                         gather and tighten, a small angular knot in the last ones)
  LightningShards2.png   4x4 flipbook of the impact: cells 0,1,2 one drawing each (fast expansion), then
                         3,3,4,4,5,5 (break-up), then empty (a particle plays its cells evenly)
  LightningGlow2.png     the soft local glow (added at low opacity on knots and impact; never the shape)
and prototype/v2/out/textures2.png (all of them on the light floor and on dark).
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import bolt2 as b2  # noqa: E402

STUDY = os.path.join(REPO, "assets", "Lightning", "study", "v2")
OUT = os.path.join(HERE, "out")


def band(width=256, height=64, palette="cyan", core=True):
    """One straight piece drawn by the same outline as the bolt, spanning the texture: what a Beam
    stretches (TextureMode Wrap keeps the sawtooth at a constant size)."""
    n = 25
    pts = np.stack([np.linspace(-3.0, 3.0, n), np.zeros(n)], axis=1)  # longer than the texture: no tapered ends inside it
    half = np.full(n, 0.4)
    pieces = [(pts, half, 0 if core else 1)]
    scale_x = width / 4.0
    px = [(np.stack([(p[:, 0] + 2.0) * scale_x, (0.5 - p[:, 1]) * height], axis=1), h * height, lv) for p, h, lv in pieces]
    colour = np.zeros((height, width, 3))
    alpha = np.zeros((height, width))
    intensity = "B" if core else "A"
    b2.draw_pieces(colour, alpha, px, palette, intensity, seed=("band", core))
    if not core:  # a thread: no white core at all
        tones = b2.PALETTES[palette]
        mask = (colour.sum(axis=-1) > 2.6)
        colour[mask] = np.array(tones["rim"]) / 255.0
    return np.dstack([colour, alpha])


def main():
    os.makedirs(STUDY, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    tex = {
        "LightningBand2": band(core=True),
        "LightningThread2": band(core=False),
        "LightningGlow2": b2.glow_sprite(128),
    }
    crackle = [b2.sprite(b2.crackle(i, 3), 256, (-1.3, 1.3, -1.3, 1.3), "cyan", "B") for i in range(8)]
    tex["LightningCrackle2"] = d.sheet([c for c in crackle for _ in range(2)], 4)
    shards = [b2.sprite(b2.impact_shards(i, 3), 256, (-3.2, 3.2, -3.2, 3.2), "cyan", "B") for i in range(6)]
    order = [0, 1, 2, 3, 3, 4, 4, 5, 5]
    empty = np.zeros_like(shards[0])
    tex["LightningShards2"] = d.sheet([shards[k] for k in order] + [empty] * (16 - len(order)), 4)
    for name, img in tex.items():
        d.write_png(os.path.join(STUDY, name + ".png"), img)
    light, dark = np.array((0.80, 0.81, 0.84)), np.array((0.08, 0.09, 0.13))
    rows = []
    for name in ("LightningBand2", "LightningThread2"):
        t = tex[name]
        rows.append(np.concatenate([light * (1 - t[..., 3:4]) + t[..., :3] * t[..., 3:4], dark * (1 - t[..., 3:4]) + t[..., :3] * t[..., 3:4]], axis=1))
    strip = []
    for c in crackle[::2] + shards[:4]:
        small = c.reshape(128, 2, 128, 2, 4).mean(axis=(1, 3))
        strip.append(dark * (1 - small[..., 3:4]) + small[..., :3] * small[..., 3:4])
    rows.append(np.concatenate(strip, axis=1)[:, :512])
    rows.append(np.concatenate(strip, axis=1)[:, 512:1024])
    board = np.concatenate(rows, axis=0)
    d.write_png(os.path.join(OUT, "textures2.png"), np.dstack([board, np.ones(board.shape[:2])]))
    print("study v2 written to", STUDY)


if __name__ == "__main__":
    main()
