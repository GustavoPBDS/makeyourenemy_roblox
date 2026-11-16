"""Generates the VFX library: textures, previews and MANIFEST.json.

Run (Blender only lends its numpy; any Python with numpy works):
  blender --background --python assets/VfxLibrary/generate.py                 everything
  blender --background --python assets/VfxLibrary/generate.py -- fire_comet   only the named assets

Writes next to this file:
  textures/<name>.png    what gets published to Roblox
  preview/<name>.png     every drawing in play order, on the light arena floor and on dark
  preview/<name>_anim.png  the flipbook playing at its real speed (animated PNG: open it in a web browser)
  MANIFEST.json          one entry per asset: file, grid, mode, fps, kind, purpose, status
Assets are declared in styles/*.py (see lib/library.py and README.md).
"""
import importlib, json, os, sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
sys.path.insert(0, HERE)

import mye_draw as d  # noqa: E402
from library import ASSETS, frame_size  # noqa: E402

GRID_NAMES = {1: "None", 2: "Grid2x2", 4: "Grid4x4", 8: "Grid8x8"}


def main():
    for module in sorted(os.listdir(os.path.join(HERE, "styles"))):
        if module.endswith(".py") and not module.startswith("_"):
            importlib.import_module("styles." + module[:-3])
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    unknown = [name for name in wanted if name not in ASSETS]
    if unknown:
        raise SystemExit("unknown asset(s): " + ", ".join(unknown) + "\nknown: " + ", ".join(sorted(ASSETS)))

    manifest_path = os.path.join(HERE, "MANIFEST.json")
    manifest = {}
    if os.path.isfile(manifest_path):
        manifest = {entry["name"]: entry for entry in json.load(open(manifest_path, encoding="utf-8"))["assets"]}

    for name in sorted(wanted or ASSETS):
        meta = ASSETS[name]
        frames = meta["build"]()
        cell = frame_size(meta)
        expected = meta["grid"] ** 2
        assert len(frames) == expected, f"{name}: {len(frames)} frames, the grid needs {expected}"
        assert all(f.shape[:2] == (cell, cell) for f in frames), f"{name}: frames must be {cell}x{cell}"
        # A flipbook frame that touches its border bleeds into the next one.
        # Checked a little inside the border too, where border_fade would otherwise hide a cut-off drawing.
        m = max(1, round(cell * 0.045))
        worst = max(float(max(f[m, :, 3].max(), f[-m - 1, :, 3].max(), f[:, m, 3].max(), f[:, -m - 1, 3].max())) for f in frames)
        assert worst < 0.05, f"{name}: a drawing reaches the border of its frame (alpha {worst:.2f}): it would be cut. Shrink it"
        d.write_png(os.path.join(HERE, "textures", name + ".png"), d.sheet(frames, meta["grid"]))
        columns = 8 if expected > 4 else expected
        d.write_png(os.path.join(HERE, "preview", name + ".png"), d.preview(frames, columns, 160 if expected > 4 else 320, meta.get("tint")))
        if expected > 1 and meta["mode"] in ("Loop", "OneShot"):  # the flipbook at its real speed
            one_shot = meta["mode"] == "OneShot"
            pace = meta["seconds"] / expected if one_shot else 1.0 / meta["fps"]
            d.write_apng(os.path.join(HERE, "preview", name + "_anim.png"), d.playback(frames, 256, meta.get("tint")), pace, pause_frames=round(0.6 / pace) if one_shot else 0)
        manifest[name] = {
            "name": name, "file": f"textures/{name}.png", "style": meta["style"], "purpose": meta["purpose"],
            "size": meta["size"], "layout": GRID_NAMES[meta["grid"]], "frames": expected, "frame_px": cell,
            "mode": meta["mode"], "fps": meta.get("fps"), "seconds": meta.get("seconds"), "kind": meta["kind"], "status": meta["status"],
            "config_key": meta.get("config_key", ""),
        }
        print(f"wrote {name}: {expected} frame(s) of {cell}px, {meta['mode']}, {meta['kind']}")

    if not wanted:  # the whole library at a glance: four drawings of each asset, light floor and dark
        cell, names = 150, sorted(ASSETS)
        board = np.ones((len(names) * cell, 8 * cell, 3))
        for row, name in enumerate(names):
            frames = ASSETS[name]["build"]()
            picks = [frames[round(i * (len(frames) - 1) / 3)] for i in range(4)]
            for band, ground in enumerate((d.LIGHT_GROUND, d.DARK_GROUND)):
                board[row * cell:(row + 1) * cell, band * 4 * cell:(band + 1) * 4 * cell] = ground
                for column, frame in enumerate(picks):
                    d.over(board, d.resize(frame, cell), (band * 4 + column) * cell, row * cell, tint=ASSETS[name].get("tint"))
        d.write_png(os.path.join(HERE, "preview", "_overview.png"), np.dstack([board, np.ones(board.shape[:2])]))
        print("wrote preview/_overview.png, rows:", ", ".join(names))

    for name in list(manifest):
        if name not in ASSETS:
            del manifest[name]  # an asset that no longer exists
    with open(manifest_path, "w", encoding="utf-8", newline="\n") as handle:
        json.dump({"assets": [manifest[name] for name in sorted(manifest)]}, handle, ensure_ascii=False, indent=2)
        handle.write("\n")


main()
