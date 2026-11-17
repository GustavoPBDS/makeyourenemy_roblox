"""Exports the Water texture library V1 (iteration 2b drawings) for publication.

Run:  D:\\Apps\\blender.exe --background --python assets/VfxLibrary/prototypes/water/export_water_v1.py
Writes assets/Water/v1/publish/<Key>.png (one per Config/VfxAssets.Textures key), manifest.json,
reference/ (reversed strips, only if a Trail shows the image backwards) and preview_board.png.

A LIBRARY, not one skill's set: the same images serve the offensive variants A/B/C and the healing H1/H2
(width, transparency, colour and count change in the Luau presets, src/client/Vfx/Water/WaterPresets.luau).
Contract: docs/art-production/water/V1_ASSET_CONTRACT.md. Nothing here is published by this script.
"""
import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import water_art as wa  # noqa: E402
import water2_art as w2  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "Water", "v1"))
PUBLISH = os.path.join(ROOT, "publish")
REFERENCE = os.path.join(PUBLISH, "reference")

STRIP_STRETCH = "Trail/Beam, TextureMode Stretch: U 0 = head (left of the image), U 1 = tail; V across the width"
STRIP_WRAP = "Beam/Trail, TextureMode Wrap: tiles along its length"
SHEET = "ParticleEmitter flipbook Grid4x4, OneShot: cells left to right, top to bottom"


def grid4(frames):
    return d.sheet(frames, 4)


def build():
    """{key: (rgba, entry)}; entry = manifest fields."""
    out = {}
    for k in range(4):
        out[f"WaterFlow{k + 1}"] = (w2.body_texture(phase=k, seed=3, heavy=1.0, strands=3), {
            "use": "body of a current (Trail on the moving head)", "mode": STRIP_STRETCH, "swap": "WaterFlow1..4 in turn, 12 per second (one cycle = 1/3 s)",
            "sharedBy": ["A", "B", "C"], "reversible": True})
    out["WaterFilm"] = (w2.heal_texture(pal=dict(w2.WATER2, glint=w2.WATER2["rim"]), presence=0.6, seed=21), {
        "use": "thin film wound around the body (second Trail on an orbiting attachment)", "mode": STRIP_STRETCH, "sharedBy": ["A", "B", "C"], "reversible": True})
    out["WaterCurl"] = (wa.flow_texture(w2.WATER2), {
        "use": "crest at the head and the water winding up in the hand (curved Beam)", "mode": STRIP_WRAP, "sharedBy": ["A", "B", "C"]})
    out["WaterCrest"] = (w2.crest_texture(), {
        "use": "wave crest standing on a wide current (Beam, not facing the camera)", "mode": STRIP_STRETCH + "; V 0 = top of the crest, V 1 = where it meets the current", "sharedBy": ["C"]})
    for s in range(3):
        out[f"WaterSheet{s + 1}"] = (w2.tongue_texture(stage=s, seed=7), {
            "use": "sheet thrown along the hit surface: 1 intact, 2 opening slits, 3 torn (Beam, texture swapped by age)", "mode": "Beam, TextureMode Stretch: U 0 = root at the contact, U 1 = torn tip",
            "sharedBy": ["A", "B", "C"]})
    out["WaterJets"] = (grid4([w2.fan_drawing(p, seed=1, lean=0.0) for p in np.linspace(0.03, 0.98, 16)]), {
        "use": "jets thrown out of a contact and up from the floor", "mode": SHEET, "grid": [4, 4], "cell": 256, "frames": 16,
        "anchor": [0.5, 0.877], "pivot": "base line of the jets at 87.7 % of the cell height: offset the particle so the base sits on the contact", "up": "the jets rise toward the top of the cell",
        "sharedBy": ["A", "B", "C"]})
    out["WaterPuddle"] = (grid4([w2.puddle_drawing(p, seed=2) for p in np.linspace(0.03, 0.98, 16)]), {
        "use": "puddle seen from above: spreads, retracts, splits into islands; broken ripples", "mode": SHEET + "; the particle lies flat on the floor", "grid": [4, 4], "cell": 256, "frames": 16,
        "sharedBy": ["A", "B", "C"]})
    out["WaterDropMoving"] = (w2.drop2_sprite(kind="moving", seed=0, size=128), {
        "use": "fast drop, head at +x (ParticleEmitter Orientation VelocityParallel)", "mode": "ParticleEmitter, single image", "sharedBy": ["A", "B", "C", "H1", "H2"]})
    out["WaterDropRound"] = (w2.drop2_sprite(kind="falling", seed=0, size=128), {
        "use": "slow or falling drop, rounded but uneven (healing tints it turquoise with Color)", "mode": "ParticleEmitter, single image", "sharedBy": ["A", "B", "C", "H1", "H2"]})
    out["WaterPiece"] = (w2.drop2_sprite(kind="film", seed=0, size=128), {
        "use": "torn piece of film", "mode": "ParticleEmitter, single image", "sharedBy": ["A", "B", "C"]})
    out["WaterFoam"] = (w2.foam_sprite(seed=0, size=256), {
        "use": "irregular foam mass at the head of a current", "mode": "ParticleEmitter, single image", "sharedBy": ["A", "B", "C"]})
    for k in range(4):
        out[f"HealFlow{k + 1}"] = (w2.heal_texture(phase=k, presence=1.0, seed=12), {
            "use": "healing current (Trail on a head that wraps the body)", "mode": STRIP_STRETCH, "swap": "HealFlow1..4 in turn, 12 per second",
            "sharedBy": ["H1", "H2"], "reversible": True})
    out["HealPuddle"] = (grid4([w2.puddle_drawing(p, pal=w2.HEAL2, seed=6) for p in np.linspace(0.03, 0.98, 16)]), {
        "use": "water gathering at the feet (spreads, retracts, splits)", "mode": SHEET + "; the particle lies flat on the floor", "grid": [4, 4], "cell": 256, "frames": 16, "sharedBy": ["H1", "H2"]})
    out["HealGlint"] = (w2.glint_texture(), {
        "use": "closing reflection that runs over the water and the character (short Trail)", "mode": STRIP_STRETCH, "sharedBy": ["H2"]})
    return out


def main():
    os.makedirs(REFERENCE, exist_ok=True)
    textures = build()
    manifest = {
        "library": "Water", "version": "v1", "source": "iteration 2b (docs/art-production/water/ITERATION_2.md)",
        "colours": "in the file (straight alpha): tint with Color = white for water; healing reuses the drops with a turquoise Color",
        "fps": {"strips": 12, "sheets": "see each preset (src/client/Vfx/Water/WaterPresets.luau)"},
        "textures": {},
    }
    previews = []
    for key, (rgba, entry) in textures.items():
        path = os.path.join(PUBLISH, key + ".png")
        d.write_png(path, rgba)
        h, w = rgba.shape[:2]
        manifest["textures"][key] = dict({"file": key + ".png", "size": [w, h]}, **entry)
        if entry.get("reversible"):
            d.write_png(os.path.join(REFERENCE, key + "_reversed.png"), rgba[:, ::-1])
        thumb = d.resize(rgba, 256, max(32, int(256 * h / w)))
        tile = np.ones((thumb.shape[0], 256, 3)) * d.DARK_GROUND
        d.over(tile, thumb)
        light = np.ones((thumb.shape[0], 256, 3)) * d.LIGHT_GROUND
        d.over(light, thumb)
        previews.append(np.concatenate([light, tile], axis=1))
        print("wrote", key, w, h, flush=True)
    with open(os.path.join(PUBLISH, "manifest.json"), "w", encoding="utf8") as handle:
        json.dump(manifest, handle, indent=1)
    rows = []
    for p in previews:
        rows.append(p)
        rows.append(np.ones((4, 512, 3)) * 0.15)
    board = np.concatenate(rows, axis=0)
    d.write_png(os.path.join(ROOT, "preview_board.png"), np.dstack([board, np.ones(board.shape[:2])]))
    print("wrote manifest and preview", len(textures), flush=True)


main()
