"""Generation 2, iteration C: still comparison boards, the same conditions for every version.

Run:  blender --background --python assets/VfxLibrary/prototypes/fire/compare_c.py [-- <review folder> <reference folder>]
Writes into prototypes/fire/out/:
  compare_iterations_c.png   8 consecutive drawings per row, light floor (top half) and dark (bottom):
                             side view: generation 1 comet, iteration A, iteration B flight, C flight;
                             caster's view (from behind): A back, B flight 0, C flight 0
  compare_phases_c.png       generation 1 against C, phase by phase: charge (kindle), impact (burst)
                             from the caster and from the side, burn (lick)
With a review folder and a reference folder (both OUTSIDE Git), also writes there
  reference_vs_c.png         the ArtLibrary reference contact sheets next to C's matching phase.
Reference frames are study material: they never go into the repository.
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
LIBRARY = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(LIBRARY, "lib"))
import mye_draw as d  # noqa: E402

OUT = os.path.join(HERE, "out")
TEX = os.path.join(LIBRARY, "textures")
LIGHT = np.array((0.80, 0.81, 0.84))
DARK = np.array((0.11, 0.12, 0.16))
CELL = 128


def load(path):
    import bpy
    image = bpy.data.images.load(path)
    w, h = image.size
    px = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(px)
    bpy.data.images.remove(image)
    return px.reshape(h, w, 4)[::-1].astype(float)


def cells(path, grid=4):
    sheet = load(path)
    c = sheet.shape[0] // grid
    return [sheet[r * c:(r + 1) * c, k * c:(k + 1) * c] for r in range(grid) for k in range(grid)]


def fit(image, height):
    """Resize (nearest-free box filter via mye_draw.resize when square, else simple sampling)."""
    h, w = image.shape[:2]
    width = max(1, int(round(w * height / h)))
    ys = (np.arange(height) + 0.5) * h / height
    xs = (np.arange(width) + 0.5) * w / width
    return image[ys.astype(int)][:, xs.astype(int)]


def row(frames, ground, size=CELL):
    out = []
    for f in frames:
        f = fit(f, size)
        a = f[..., 3:4] if f.shape[2] == 4 else np.ones(f.shape[:2] + (1,))
        out.append(ground * (1 - a) + f[..., :3] * a)
    return np.concatenate(out, axis=1)


def board(rows, size=CELL, gap=6):
    """rows: lists of RGBA frames. Light half on top, dark below."""
    width = max(len(r) for r in rows) * size
    halves = []
    for ground in (LIGHT, DARK):
        lines = []
        for frames in rows:
            line = row(frames, ground, size)
            if line.shape[1] < width:
                line = np.concatenate([line, np.ones((size, width - line.shape[1], 3)) * ground], axis=1)
            lines.append(line)
            lines.append(np.ones((2, width, 3)) * ground)
        halves.append(np.concatenate(lines, axis=0))
    image = np.concatenate([halves[0], np.ones((gap, width, 3)), halves[1]], axis=0)
    return np.dstack([image, np.ones(image.shape[:2])])


def main():
    comet = cells(os.path.join(TEX, "fire_comet.png"))
    kindle = cells(os.path.join(TEX, "fire_kindle.png"))
    burst = cells(os.path.join(TEX, "fire_burst.png"))
    lick = cells(os.path.join(TEX, "flame_lick.png"))
    a_side, a_back = cells(os.path.join(OUT, "fire2_side.png")), cells(os.path.join(OUT, "fire2_back.png"))
    b90, b0 = cells(os.path.join(OUT, "fire3_flight_a90.png")), cells(os.path.join(OUT, "fire3_flight_a0.png"))
    c90, c0 = cells(os.path.join(OUT, "fire4_flight_a90.png")), cells(os.path.join(OUT, "fire4_flight_a0.png"))
    hand = cells(os.path.join(OUT, "fire4_hand.png"))
    impact0, impact90 = cells(os.path.join(OUT, "fire4_impact_a0.png")), cells(os.path.join(OUT, "fire4_impact_a90.png"))
    burn = cells(os.path.join(OUT, "fire4_burn.png"))

    d.write_png(os.path.join(OUT, "compare_iterations_c.png"), board([
        comet[:8], a_side[:8], b90[:8], c90[3:11],
        a_back[:8], b0[:8], c0[3:11],
    ]))
    d.write_png(os.path.join(OUT, "compare_phases_c.png"), board([
        kindle[::2], hand[:8],
        burst[::2], impact0[:8], impact90[:8], impact0[4:12],
        lick[::2], burn[::2],
    ]))

    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) >= 2:
        review, refs = args[0], args[1]
        os.makedirs(review, exist_ok=True)
        sheets = [
            ("ref2/wide2/clip_05_t6_n12.jpg", [c90[3:15]]),            # held ball reference vs C flight (side)
            ("ref2/flight/clip_05_t10.9_n12.jpg", [c0[3:15], c90[3:15]]),
            ("refC/op_charge/clip_05_t0.6_n12.jpg", [hand[:8]]),
            ("refC/op_impact/clip_05_t13.6_n12.jpg", [impact0[:12]]),
            ("refC/op_impact2/clip_05_t14.45_n12.jpg", [impact90[:12]]),
            ("refC/ff_impact/clip_04_t45.4_n12.jpg", [impact0[:12]]),
        ]
        width = 12 * CELL
        lines = []
        for name, ours in sheets:
            path = os.path.join(refs, name)
            if not os.path.isfile(path):
                continue
            ref = load(path)
            ref = fit(ref, int(ref.shape[0] * width / ref.shape[1]))[..., :3][:, :width]
            if ref.shape[1] < width:
                ref = np.concatenate([ref, np.ones((ref.shape[0], width - ref.shape[1], 3))], axis=1)
            lines.append(ref)
            for frames in ours:
                lines.append(np.concatenate([row(frames, LIGHT), np.ones((CELL, width - len(frames) * CELL, 3)) * LIGHT], axis=1) if len(frames) * CELL < width else row(frames, LIGHT))
                lines.append(np.concatenate([row(frames, DARK), np.ones((CELL, width - len(frames) * CELL, 3)) * DARK], axis=1) if len(frames) * CELL < width else row(frames, DARK))
            lines.append(np.ones((10, width, 3)))
        image = np.concatenate(lines, axis=0)
        d.write_png(os.path.join(review, "reference_vs_c.png"), np.dstack([image, np.ones(image.shape[:2])]))
    print("boards written")


if __name__ == "__main__":
    main()
