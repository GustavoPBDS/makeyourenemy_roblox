"""ElderTreeC - tall, elegant, upward-reaching elder tree (FrozenForest, Make Your Enemy!).

Run:  blender --background --factory-startup --python generate_elder_tree_c.py [-- --force]
Writes ElderTreeC.blend / .glb / _stats.json next to this file.
"""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "_shared"))
import frozen_tree_lib as ftl

CONFIG = {
    "name": "ElderTreeC",
    "seed": 33,
    "target_height": 50.0,
    "tri_budget": {"Bark": 13000, "Foliage": 14000, "Snow": 11000},
    # long, tapering bole with a discreet S-curve
    "trunk": {
        "points": [(0.0, 0.0, -0.9), (0.1, 0.0, 1.5), (1.3, 0.4, 8.0), (0.6, 1.4, 16.0), (-1.0, 0.8, 24.0),
                   (-0.3, -0.4, 31.0), (0.6, 0.1, 36.0)],
        "radii": [3.0, 2.7, 2.2, 1.9, 1.6, 1.3, 0.95],
        "segments": 64, "ridges": 7, "twist": 0.06, "ridge_amp": 0.12,
        "buttress_amp": 1.2, "buttress_height": 2.4, "buttress_width": 0.32,
    },
    "stubs": [{"z_frac": 0.30, "ang": 80, "len": 1.5, "r0": 0.7, "r1": 0.4},
              {"z_frac": 0.42, "ang": 250, "len": 1.3, "r0": 0.6, "r1": 0.35}],
    "roots": {
        "angles": [15, 70, 118, 172, 225, 280, 328],
        "sizes": [1.0, 0.8, 1.1, 0.85, 1.0, 0.9, 0.75],
        "reach": (8.0, 11.0), "radius": 1.4, "rise": 3.2, "forks": 1,
    },
    # ascending limbs leaving the bole at staggered heights, sweeping up (negative arch = concave up)
    "limbs": [
        {"from_trunk_z": 31.0, "end": (1.8, 1.0, 46.5), "r0": 1.3, "r1": 0.4, "arch": 0.0, "jitter": 0.05,
         "tip_clump": (3.0, 3.4)},
        {"from_trunk_z": 22.0, "end": (-9.5, 3.5, 34.0), "r0": 1.0, "r1": 0.32, "arch": -1.5},
        {"from_trunk_z": 19.0, "end": (8.5, -5.0, 30.5), "r0": 1.05, "r1": 0.32, "arch": -1.5},
        {"from_trunk_z": 26.0, "end": (3.5, 9.5, 38.0), "r0": 0.95, "r1": 0.3, "arch": -1.2},
        {"from_trunk_z": 29.0, "end": (-7.0, -7.0, 41.0), "r0": 0.9, "r1": 0.3, "arch": -1.2},
        {"from_trunk_z": 32.0, "end": (8.0, 3.5, 43.5), "r0": 0.85, "r1": 0.3, "arch": -1.0},
        {"from_trunk_z": 33.5, "end": (-6.0, 4.5, 45.5), "r0": 0.8, "r1": 0.28, "arch": -0.8},
        {"from_trunk_z": 24.0, "end": (8.5, 5.5, 35.0), "r0": 0.95, "r1": 0.3, "arch": -1.3},
        {"from_trunk_z": 30.5, "end": (-2.0, -8.5, 42.0), "r0": 0.85, "r1": 0.3, "arch": -1.0},
        {"from_trunk_z": 14.0, "end": (-7.0, -5.5, 22.0), "r0": 0.75, "r1": 0.25, "arch": -1.0,
         "sec": {"t": (0.55, 0.85)}, "tip_clump": (2.2, 2.6)},
    ],
    "sec": {"t": (0.4, 0.6, 0.78, 0.92), "angle": 36, "lift": 0.5, "grow_lift": 0.14, "len": (0.24, 0.34),
            "clump": (2.2, 2.8), "ter_clump": (1.6, 2.1), "ter_len": (1.8, 2.6)},
    "tip_clump": (2.7, 3.2),
    # taller-than-wide clusters at different heights, with air between them
    "foliage": {"sat_n": (3, 5), "sat_z": (-0.5, 1.0), "xy_stretch": 0.9, "squash": (1.0, 1.28), "under": 0.8},
    "notes": [
        "The lowest foliage cluster sits close to the trunk and can look skewered by it from the three-quarter view.",
        "Trunk grooves are subtle on the long bole; bark detail relies mostly on vertex colour.",
        "Foliage pokes through the canopy snow in small patches (same behaviour as ElderTreeA).",
        "No UVs or textures: colour is per-vertex only. Roblox Studio import not tested.",
    ],
}

ftl.run(CONFIG, HERE)
