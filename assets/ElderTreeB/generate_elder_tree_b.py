"""ElderTreeB - wide, heavy, horizontally spreading elder tree (FrozenForest, Make Your Enemy!).

Run:  blender --background --factory-startup --python generate_elder_tree_b.py [-- --force]
Writes ElderTreeB.blend / .glb / _stats.json next to this file.
"""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "_shared"))
import frozen_tree_lib as ftl

CONFIG = {
    "name": "ElderTreeB",
    "seed": 21,
    "target_height": 38.0,
    "tri_budget": {"Bark": 15000, "Foliage": 16000, "Snow": 13000},
    "bark_voxel": 0.17,
    "foliage_voxel": 0.27,
    # short, very thick bole
    "trunk": {
        "points": [(0.0, 0.0, -0.9), (0.2, 0.1, 1.5), (-0.5, 0.4, 5.0), (0.4, -0.3, 9.0), (0.2, 0.3, 12.5)],
        "radii": [4.6, 4.4, 4.0, 3.8, 3.6],
        "segments": 96, "ridges": 11, "twist": 0.07, "ridge_amp": 0.12, "irregular": 0.05,
        "buttress_amp": 2.2, "buttress_height": 3.0, "buttress_width": 0.26,
    },
    "stubs": [{"z_frac": 0.5, "ang": 150, "len": 2.2, "r0": 1.2, "r1": 0.7}],
    "roots": {
        "angles": [5, 44, 85, 128, 170, 212, 251, 293, 330],
        "sizes": [1.2, 0.9, 1.1, 0.85, 1.25, 0.95, 1.1, 0.8, 1.0],
        "reach": (12.0, 16.0), "radius": 2.0, "rise": 4.2, "forks": 1,
    },
    # long, near-horizontal main limbs radiating from a low fork
    "limbs": [
        {"from_trunk_z": 11.5, "end": (20.5, 2.5, 21.5), "r0": 2.0, "r1": 0.5, "arch": 1.5},
        {"from_trunk_z": 11.0, "end": (-22.0, -3.5, 20.0), "r0": 2.1, "r1": 0.5, "arch": 2.5},
        {"from_trunk_z": 12.0, "end": (4.5, 19.0, 23.5), "r0": 1.8, "r1": 0.45, "arch": 2.0},
        {"from_trunk_z": 11.5, "end": (-6.0, -18.5, 22.5), "r0": 1.8, "r1": 0.45, "arch": 1.5},
        {"from_trunk_z": 12.5, "end": (11.0, -13.5, 26.5), "r0": 1.6, "r1": 0.45, "arch": 3.0},
        {"from_trunk_z": 12.5, "end": (-12.0, 13.5, 27.5), "r0": 1.6, "r1": 0.42, "arch": 3.0},
        {"from_trunk_z": 12.5, "end": (2.0, -1.0, 30.5), "r0": 1.7, "r1": 0.5, "arch": 0.0, "jitter": 0.05},
        {"from_trunk_z": 8.5, "end": (14.5, 9.5, 14.5), "r0": 1.2, "r1": 0.4, "arch": -1.0,
         "sec": {"t": (0.6, 0.9)}},
    ],
    "sec": {"t": (0.35, 0.5, 0.65, 0.8, 0.92), "angle": 58, "lift": 0.12, "grow_lift": 0.04,
            "len": (0.26, 0.38), "clump": (2.9, 3.5), "ter_clump": (2.1, 2.6), "flatten": 0.6},
    "tip_clump": (3.6, 4.2),
    # broad, lumpy pads lifted above the limbs so the boughs stay visible underneath
    "foliage": {"lift": 0.38, "sat_n": (4, 6), "sat_z": (-0.2, 0.65), "xy_stretch": 1.25,
                "squash": (0.78, 0.98), "under": 0.66, "lump_amp": 0.7},
    "snow_canopy": {"thickness": 1.6, "falloff": 1.9, "sink": 0.32},
    "snow_bark": {"thickness": 0.65, "falloff": 0.7, "sink": 0.14},
    "notes": [
        "Very wide footprint (about 57 x 51 studs): check spacing before reusing existing tree positions.",
        "Two front roots converge at their tips and read as a closed loop from some angles.",
        "Trunk grooves are shallower than ElderTreeA's; bark detail relies mostly on vertex colour.",
        "Foliage pokes through the canopy snow in small patches (same behaviour as ElderTreeA).",
        "No UVs or textures: colour is per-vertex only. Roblox Studio import not tested.",
    ],
}

ftl.run(CONFIG, HERE)
