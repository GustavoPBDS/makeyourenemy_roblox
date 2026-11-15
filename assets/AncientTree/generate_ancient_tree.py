"""AncientTree - colossal, centuries-old tree, the landmark of the FrozenForest (Make Your Enemy!).

Its own architecture: a huge irregular bole made of the main trunk fused with two secondary
stems that spiral around it, splitting into four co-dominant stems, plus one extraordinarily
thick low limb, broken limbs with exposed wood and a bare snag.

Run:  blender --background --factory-startup --python generate_ancient_tree.py [-- --force]
Writes AncientTree.blend / .glb / _stats.json next to this file.
"""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "_shared"))
import frozen_tree_lib as ftl

CONFIG = {
    "name": "AncientTree",
    "seed": 58,
    "target_height": 62.0,
    "tri_budget": {"Bark": 19500, "Foliage": 18500, "Snow": 15000},
    "bark_voxel": 0.20,
    "foliage_voxel": 0.34,
    "trunk": {
        "points": [(0.0, 0.0, -1.0), (0.3, 0.2, 2.5), (1.2, -0.5, 8.0), (-0.6, 0.8, 14.0), (0.5, 0.6, 19.0),
                   (1.0, 0.2, 22.0)],
        "radii": [7.7, 7.3, 6.7, 6.1, 5.4, 4.5],
        "segments": 128, "ridges": 11, "twist": 0.085, "ridge_amp": 0.20, "irregular": 0.10,
        "buttress_amp": 4.0, "buttress_height": 5.0, "buttress_width": 0.24,
    },
    "stubs": [{"z_frac": 0.5, "ang": 20, "len": 3.0, "r0": 1.6, "r1": 0.9},
              {"z_frac": 0.3, "ang": 265, "len": 2.4, "r0": 1.5, "r1": 0.9}],
    "roots": {
        "angles": [0, 33, 71, 104, 143, 178, 215, 252, 290, 326],
        "sizes": [1.25, 0.85, 1.1, 0.9, 1.3, 0.8, 1.15, 0.95, 1.2, 0.85],
        "reach": (17.0, 24.0), "radius": 2.9, "rise": 8.0, "forks": 2, "fork_min_size": 0.84,
    },
    "limbs": [
        # 0-3: co-dominant stems
        {"from_trunk_z": 19.0, "end": (7.0, 3.0, 41.0), "r0": 3.6, "r1": 1.5, "arch": 1.0, "jitter": 0.05,
         "ridges": 7, "ridge_amp": 0.15},
        # 1-2: secondary stems that rise from the ground fused to the bole, spiral with the bark
        # twist and lean out into the crown (one continuous path each, so there is no junction)
        {"ctrl": [(-4.5, -3.0, -1.0), (-5.5, 0.5, 7.0), (-4.0, 3.5, 14.0), (-5.5, 8.0, 22.0), (-8.0, 13.0, 31.0),
                  (-10.0, 17.0, 39.0)],
         "radii": [2.9, 2.7, 2.5, 2.1, 1.5, 1.0], "segments": 40, "ridges": 7, "ridge_amp": 0.2,
         "sec": {"t": (0.62, 0.78, 0.93), "len": (0.16, 0.22)}},
        {"ctrl": [(4.8, 2.5, -1.0), (5.0, -0.5, 6.0), (3.5, -3.5, 13.0), (4.0, -8.0, 21.0), (5.2, -13.5, 29.0),
                  (6.0, -18.0, 36.0)],
         "radii": [3.0, 2.8, 2.6, 2.1, 1.5, 1.0], "segments": 40, "ridges": 7, "ridge_amp": 0.2,
         "sec": {"t": (0.62, 0.78, 0.93), "len": (0.16, 0.22)}},
        {"from_trunk_z": 17.0, "end": (-17.0, -5.0, 35.0), "r0": 3.2, "r1": 1.1, "arch": 3.0,
         "ridges": 7, "ridge_amp": 0.15},
        # 4: the signature low limb, sweeping out and up
        {"from_trunk_z": 12.0, "end": (25.0, 9.0, 23.0), "r0": 2.4, "r1": 0.6, "arch": -2.5,
         "ridges": 6, "ridge_amp": 0.13, "sec": {"t": (0.5, 0.72, 0.9)}},
        # 5-13: crown limbs growing from the stems
        {"from_limb": (0, 1.0), "end": (12.0, 7.0, 55.0), "r0": 1.4, "r1": 0.45, "arch": 1.0},
        {"from_limb": (0, 1.0), "end": (-1.0, -2.0, 57.5), "r0": 1.5, "r1": 0.5, "arch": 0.5},
        {"from_limb": (0, 0.8), "end": (17.0, -5.0, 47.0), "r0": 1.2, "r1": 0.4, "arch": 1.5},
        {"from_limb": (1, 1.0), "end": (-16.0, 25.0, 46.0), "r0": 1.0, "r1": 0.4, "arch": 1.0},
        {"from_limb": (1, 1.0), "end": (-4.0, 20.0, 50.0), "r0": 1.0, "r1": 0.4, "arch": 0.5},
        {"from_limb": (2, 1.0), "end": (12.0, -27.0, 42.0), "r0": 1.0, "r1": 0.4, "arch": 1.0},
        {"from_limb": (2, 1.0), "end": (-1.0, -21.0, 47.0), "r0": 1.0, "r1": 0.4, "arch": 0.5},
        {"from_limb": (3, 1.0), "end": (-27.0, -10.0, 43.0), "r0": 1.1, "r1": 0.4, "arch": 1.0},
        {"from_limb": (3, 1.0), "end": (-19.0, 2.0, 49.0), "r0": 1.1, "r1": 0.4, "arch": 0.5},
        # broken limbs (exposed pale wood) and a bare snag
        {"from_trunk_z": 13.0, "end": (-10.0, 7.0, 19.0), "r0": 2.0, "r1": 1.35, "arch": 0.5, "broken": True,
         "sec": None},
        {"from_limb": (0, 0.55), "end_rel": (6.0, -6.0, 3.5), "r0": 1.0, "r1": 0.7, "broken": True, "sec": None},
        {"from_limb": (3, 0.9), "end": (-27.0, -15.0, 37.5), "r0": 0.6, "r1": 0.3, "arch": -0.8, "foliage": False,
         "sec": {"t": (0.5, 0.8), "len": (0.2, 0.3)}},
    ],
    "sec": {"clump": (3.0, 3.8), "ter_clump": (2.2, 2.8), "ter_len": (3.0, 4.5)},
    "tip_clump": (4.0, 4.8),
    "foliage": {"sat_n": (4, 6), "squash": (0.8, 1.02), "puff_freq": 0.36, "puff_amp": 0.7,
                "lump_freq": 0.11, "lump_amp": 0.8},
    "snow_canopy": {"thickness": 2.0, "falloff": 2.4, "sink": 0.4},
    "snow_bark": {"thickness": 0.8, "falloff": 0.9, "sink": 0.16},
    "notes": [
        "Bark and foliage meshes are close to the assumed 20,000-triangle per-mesh limit (19.5k / 18.5k).",
        "Largest footprint of the set (about 60 x 60 studs, roots included).",
        "The main leader stem shows a pitted bark pattern where its ridges were simplified.",
        "Exposed pale wood is only painted at the two broken limb ends; the bare snag keeps bark colour.",
        "Foliage pokes through the canopy snow in small patches (same behaviour as ElderTreeA).",
        "No UVs or textures: colour is per-vertex only. Roblox Studio import not tested.",
    ],
}

ftl.run(CONFIG, HERE)
