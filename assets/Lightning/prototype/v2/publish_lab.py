"""Lightning study, VFX Lab implementation: the 8 definitive textures to publish, their manifest and a
small board to look at them. No render round: only the textures (owner, 2026-11-16).

Run:  blender --background --python assets/Lightning/prototype/v2/publish_lab.py
Writes assets/Lightning/publish/<Key>.png + manifest.json (keys = Config/VfxAssets.Textures, block
"Lightning study") and prototype/v2/out/lab_textures.png (each texture tinted cyan / amber, on the
light floor and on dark).

Tinting: Roblox multiplies a texture by Beam.Color / ImageLabel.ImageColor3. So every RIM texture is
white where the palette colour goes and dark grey where the contour goes (the contour then becomes a
very dark shade of the palette colour); every CORE texture is pure white (drawn untinted on top).
The drawings of the flipbooks are the approved iteration 2 (bolt2.crackle / bolt2.impact_shards),
split into those two layers. The numbers here mirror src/client/Vfx/Effects/LightningStudy/Settings.luau
(the source of truth for the game).
"""
import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import bolt2 as b2  # noqa: E402

PUBLISH = os.path.join(REPO, "assets", "Lightning", "publish")
OUT = os.path.join(HERE, "out")
CONTOUR = 0.16  # grey of the contour in a rim texture (x the palette colour in the game)
SUPER = 4  # supersampling of the procedural bands
BAND_INSET = 0.07  # the band's body spans V 0.07-0.93 (teeth and barbs reach the edges)
CORE_INSET = 0.04  # the core's body spans V 0.04-0.96
# Settings.CORE_TEXTURE_FIT: the core Beam is narrowed by this so the white keeps its share of the
# VISIBLE band (iteration 2: core = intensity.core x the rim's width).
CORE_FIT = (1 - 2 * BAND_INSET) / (1 - 2 * CORE_INSET)

# Two layers of every flipbook drawing (b2.draw_pieces composes outline, rim, core in that order).
b2.PALETTES["tint_rim"] = {"core": (255, 255, 255), "rim": (255, 255, 255), "outline": (round(CONTOUR * 255),) * 3, "glow": (255, 255, 255)}
b2.PALETTES["core_mask"] = {"core": (255, 255, 255), "rim": (0, 0, 0), "outline": (0, 0, 0), "glow": (255, 255, 255)}


def periodic_edge(width, nominal, depth, teeth, rng, barbs=0, barb_depth=0.0):
    """Edge offset (outward, in px) per column, periodic over `width` (Wrap repeats it seamlessly):
    angular teeth of uneven width and height (a sawtooth, not a sine), plus a few long thin barbs."""
    widths = rng.uniform(0.6, 1.4, teeth)
    widths = widths / widths.sum() * width
    bounds = np.concatenate([[0.0], np.cumsum(widths)])
    xs, ys = [], []
    barb_at = set(rng.choice(teeth, size=min(barbs, teeth), replace=False).tolist()) if barbs else set()
    for i in range(teeth):
        a, b = bounds[i], bounds[i + 1]
        if i in barb_at:  # a barb: narrow, leaning, much longer than a tooth
            peak = a + (b - a) * rng.uniform(0.6, 0.8)
            xs += [a, peak - (b - a) * 0.12, peak, peak + (b - a) * 0.08]
            ys += [0.0, depth * 0.4, barb_depth, depth * 0.3]
        else:
            xs += [a, a + (b - a) * rng.uniform(0.25, 0.75)]
            ys += [0.0, depth * rng.uniform(0.45, 1.0)]
    xs.append(width)
    ys.append(0.0)
    u = np.arange(width) + 0.5
    return nominal - np.interp(u, xs, ys)  # outward = towards the texture's edge


def band(width, height, seed, nominal, depth, teeth, barbs, barb_depth, contour):
    """A Wrap band: body between a top and a bottom edge (independent sawtooth), dark contour inside
    the edge (white body = the palette colour once tinted). Returns RGBA."""
    rng = np.random.default_rng(seed)
    W, H = width * SUPER, height * SUPER
    top = periodic_edge(W, nominal * H, depth * H, teeth, rng, barbs, barb_depth * H)
    bottom = H - periodic_edge(W, nominal * H, depth * H, teeth + 1, rng, barbs, barb_depth * H)
    v = np.arange(H)[:, None] + 0.5
    inside = (v >= top[None, :]) & (v <= bottom[None, :])
    colour = np.ones((H, W, 3))
    if contour > 0:  # distance to each edge curve, sampled with wrap along U: the contour is seamless too
        r = int(round(contour * H))
        near = np.full((H, W), np.inf)
        for du in range(-r, r + 1):
            for edge in (top, bottom):
                shifted = np.roll(edge, -du)[None, :]
                near = np.minimum(near, np.hypot(du, v - shifted))
        colour[inside & (near < r)] = CONTOUR
    rgba = np.dstack([colour, inside.astype(float)])
    small = rgba.reshape(height, SUPER, width, SUPER, 4)
    alpha = small[..., 3].mean(axis=(1, 3))
    rgb = (small[..., :3] * small[..., 3:4]).sum(axis=(1, 3)) / np.maximum(small[..., 3:4].sum(axis=(1, 3)), 1e-9)
    rgb[alpha <= 0] = 1.0  # transparent pixels carry white (no dark fringe when the GPU filters)
    return np.dstack([rgb, alpha])


def layers(pieces, size, window):
    """(rim RGBA, core RGBA) of one flipbook drawing."""
    rim = b2.sprite(pieces, size, window, "tint_rim", "B")
    mask = b2.sprite(pieces, size, window, "core_mask", "B")
    core_alpha = np.clip(mask[..., 0], 0, 1)
    core = np.dstack([np.ones(core_alpha.shape + (3,)), core_alpha])
    rim[..., :3] = np.where(rim[..., 3:4] > 1e-4, rim[..., :3] / np.maximum(rim[..., 3:4], 1e-4), 1.0)  # un-premultiply
    return np.clip(rim, 0, 1), core


def spark(width=32, height=128):
    """A straight spark along V (VelocityParallel turns V along the velocity): thin, pointed."""
    X, Y = np.meshgrid(np.linspace(-1, 1, width), np.linspace(0, 1, height))
    taper = np.sin(np.pi * np.clip(Y, 0, 1)) ** 0.7
    a = np.clip(1 - np.abs(X) / (0.28 * taper + 1e-6), 0, 1) ** 1.5 * taper
    return np.dstack([np.ones((height, width, 3)), a])


def glow(size=256):
    """Soft local glow, white (tinted in the game), the falloff of iteration 2."""
    X, Y = np.meshgrid(np.linspace(-1, 1, size), np.linspace(-1, 1, size))
    a = np.clip(1 - np.hypot(X, Y), 0, 1) ** 2.2
    return np.dstack([np.ones((size, size, 3)), a])


def tinted(rgba, colour, background):
    rgb = rgba[..., :3] * np.array(colour) / 255.0
    return background * (1 - rgba[..., 3:4]) + rgb * rgba[..., 3:4]


def main():
    os.makedirs(PUBLISH, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    tex = {
        "LightningStudyBand": band(512, 128, 11, nominal=BAND_INSET, depth=0.055, teeth=9, barbs=2, barb_depth=0.065, contour=0.045),
        "LightningStudyCore": band(512, 64, 12, nominal=CORE_INSET, depth=0.035, teeth=7, barbs=0, barb_depth=0.0, contour=0.0),
        "LightningStudySpark": spark(),
        "LightningStudyGlow": glow(),
    }
    # Charge: cells 0-7 = drawings 0-7, cells 8-15 = a second drawing of each (alternated on 2s).
    crackle = [layers(b2.crackle(i, seed), 256, (-1.3, 1.3, -1.3, 1.3)) for seed in (3, 4) for i in range(8)]
    tex["LightningStudyCrackle"] = d.sheet([rim for rim, _ in crackle], 4)
    tex["LightningStudyCrackleCore"] = d.sheet([core for _, core in crackle], 4)
    # Impact: cells 0-5 = drawings 0-5 (the game plays 0,1,2,2,3,3,4,4,5,5), cells 6-15 empty.
    shards = [layers(b2.impact_shards(i, 3), 256, (-3.2, 3.2, -3.2, 3.2)) for i in range(6)]
    empty = np.zeros((256, 256, 4))
    tex["LightningStudyShards"] = d.sheet([rim for rim, _ in shards] + [empty] * 10, 4)
    tex["LightningStudyShardsCore"] = d.sheet([core for _, core in shards] + [empty] * 10, 4)
    for name, img in tex.items():
        d.write_png(os.path.join(PUBLISH, name + ".png"), img)

    manifest = {
        "study": "Lightning (visual branch of Fire), VFX Lab implementation - experimental, not a skill",
        "effect": "src/client/Vfx/Effects/LightningStudy (key LightningStudy[/A|B|C|B-on1|B-on3|C-amber|C-violet|B-low|C-low])",
        "configKeys": "Config/VfxAssets.Textures, block 'Lightning study'; ids file tools/vfx/ids/LightningStudy.txt",
        "fps": 24,
        "tinting": "rim textures: white = palette colour, grey %.2f = contour (multiplied by the colour); core textures: white, never tinted" % CONTOUR,
        "textures": {
            "LightningStudyBand": {"file": "LightningStudyBand.png", "size": [512, 128], "use": "Beam.Texture of every piece (rim layer)", "TextureMode": "Wrap", "TextureLength": 1.6, "tint": "Beam.Color = palette rim", "seamless": "U (left-right)", "body": "V 0.07-0.93 with teeth out to 0.015 and 2 barbs out to 0.005; contour 4.5% of the height inside the edge"},
            "LightningStudyCore": {"file": "LightningStudyCore.png", "size": [512, 64], "use": "Beam.Texture of the white core over the thick parts (knots, landing, arcs)", "TextureMode": "Wrap", "TextureLength": 1.2, "tint": "none (white)", "seamless": "U (left-right)", "ZOffset": "+0.05 over the band", "width": "2 x half x intensity.core x %.3f (Settings.CORE_TEXTURE_FIT)" % CORE_FIT},
            "LightningStudyCrackle": {"file": "LightningStudyCrackle.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256, "use": "BillboardGui ImageLabel (rim layer) at the hand, ImageRectOffset per cell", "tint": "ImageColor3 = palette rim", "cells": {"drawings": list(range(8)), "second drawing of each": list(range(8, 16))}, "play": "frames 0-9: drawing min(7, frame*8/10); on 2s until frame 6 (alternating cell and cell+8), then on 1s", "sizeStuds": 4.2, "window": "2.6 studs of drawing in a cell (shown 1.6x bigger: read from the gameplay camera)"},
            "LightningStudyCrackleCore": {"file": "LightningStudyCrackleCore.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256, "use": "same BillboardGui, core layer over the rim layer", "tint": "none (white)", "cells": "same as LightningStudyCrackle"},
            "LightningStudyShards": {"file": "LightningStudyShards.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256, "use": "BillboardGui ImageLabel (rim layer) at the landing point", "tint": "ImageColor3 = palette rim", "cells": {"expansion": [0, 1, 2], "break-up": [3, 4, 5], "empty": list(range(6, 16))}, "play": "from the first pulse: cells 0,1,2,2,3,3,4,4,5,5 (24 fps); size x1.3 / x1.12 / x1.2 on the frame each pulse lands", "sizeStuds": "7.0 x intensity impact (A 0.85, B 1.1, C 1.4)"},
            "LightningStudyShardsCore": {"file": "LightningStudyShardsCore.png", "size": [1024, 1024], "grid": [4, 4], "cell": 256, "use": "same BillboardGui, core layer", "tint": "none (white)", "cells": "same as LightningStudyShards"},
            "LightningStudySpark": {"file": "LightningStudySpark.png", "size": [32, 128], "use": "ParticleEmitter.Texture, Orientation VelocityParallel", "tint": "Color white -> palette rim", "burst": "High 16, Medium 10, Low none (pulse 1; half on pulse 3)"},
            "LightningStudyGlow": {"file": "LightningStudyGlow.png", "size": [256, 256], "use": "BillboardGui ImageLabel behind the charge and the impact", "tint": "ImageColor3 = palette light", "opacity": "at most 0.55 (it lights around the shape, it never draws it)"},
        },
    }
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, indent=2)

    # Board: each texture tinted cyan and amber, on the light floor and on dark.
    light, dark = np.array((0.80, 0.81, 0.84)), np.array((0.08, 0.09, 0.13))
    cyan, amber = b2.PALETTES["cyan"]["rim"], b2.PALETTES["amber"]["rim"]
    rows = []
    for name in ("LightningStudyBand",):
        t = tex[name]
        core = np.zeros_like(t)
        c = tex["LightningStudyCore"]
        span = int(round(128 * 0.64 * CORE_FIT))  # intensity B core share
        rows_idx = np.clip(((np.arange(span) + 0.5) / span * c.shape[0]).astype(int), 0, c.shape[0] - 1)
        core[64 - span // 2:64 - span // 2 + span] = c[rows_idx]
        def compose(colour, background):
            base = tinted(t, colour, background)
            return base * (1 - core[..., 3:4]) + core[..., 3:4]
        rows.append(np.concatenate([compose(cyan, light), compose(amber, dark)], axis=1))
    for sheet_name, core_name in (("LightningStudyCrackle", "LightningStudyCrackleCore"), ("LightningStudyShards", "LightningStudyShardsCore")):
        rim, core = tex[sheet_name], tex[core_name]
        cells = []
        for k in (0, 2, 5, 7) if "Crackle" in sheet_name else (0, 1, 3, 5):
            r0, c0 = divmod(k, 4)
            cell_rim = rim[r0 * 256:(r0 + 1) * 256, c0 * 256:(c0 + 1) * 256]
            cell_core = core[r0 * 256:(r0 + 1) * 256, c0 * 256:(c0 + 1) * 256]
            for colour, background in ((cyan, light), (amber, dark)):
                img = tinted(cell_rim, colour, background)
                img = img * (1 - cell_core[..., 3:4]) + cell_core[..., 3:4]
                cells.append(img.reshape(128, 2, 128, 2, 3).mean(axis=(1, 3)))
        rows.append(np.concatenate(cells, axis=1)[:, :1024])
    board = np.concatenate(rows, axis=0)
    d.write_png(os.path.join(OUT, "lab_textures.png"), np.dstack([board, np.ones(board.shape[:2])]))
    print("published set written to", PUBLISH, "core fit %.4f" % CORE_FIT)


if __name__ == "__main__":
    main()
