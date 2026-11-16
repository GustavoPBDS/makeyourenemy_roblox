"""Generation 2, iteration C: tests of the view-angle impostor (docs/art-production/methods/IMPOSTOR.md).

Run:  blender --background --python assets/VfxLibrary/prototypes/fire/impostor_c.py
Writes into prototypes/fire/out/:
  fire4_impostor_error.json   how far the nearest row is from the exact view, for 5, 7 and 9 rows,
                              against how much consecutive drawings differ (the change the eye
                              already accepts at every drawing)
  fire4_impostor_error.png    the worst cases: exact view | nearest row, for each row count
  fire4_impostor_switching.json  row switches per second and worst angle error, for three ways of
                              picking the row, on a slow sweep and on a camera wobbling at a boundary
  fire4_turntable.mp4         the view sweeping 0 -> 180 -> 0 in 8 s while the loop plays at 12 per
                              second. Panels, left to right: the exact view (what a 3D model would
                              show) | 5 rows, nearest, switched only when the drawing changes | the same
                              with hysteresis (+-8 degrees) | 7 rows dense near the axis, hysteresis
                              6 degrees. Light floor on top, dark below.
The game picks the row by the angle between the camera direction and the flight direction, and
turns the sprite so its up is the wake on screen. Nothing here is checked in Roblox: the switch
must still be watched in the VFX Lab.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import mye_mass as m  # noqa: E402
import mye_video as v  # noqa: E402
import fire_c as fc  # noqa: E402

OUT = os.path.join(HERE, "out")
ROWS = {
    "5": [0, 45, 90, 135, 180], "7": [0, 30, 60, 90, 120, 150, 180], "9": [0, 22.5, 45, 67.5, 90, 112.5, 135, 157.5, 180],
    # denser where the shape changes fastest: near the flight axis (the tail swings in and out of view)
    "6 dense near the axis": [0, 20, 45, 90, 135, 180], "7 dense near the axis": [0, 15, 32, 55, 90, 135, 165],
}
SIZE = 160
LIGHT = np.array((0.80, 0.81, 0.84))
DARK = np.array((0.11, 0.12, 0.16))
BAND = 8.0  # degrees of hysteresis


def silhouette(rgba):
    return rgba[..., 3] > 0.5


def difference(a, b):
    """1 - overlap of the silhouettes (form_metrics' 'change'), and the mean colour difference
    where either is drawn."""
    sa, sb = silhouette(a), silhouette(b)
    union = sa | sb
    iou = (sa & sb).sum() / max(union.sum(), 1)
    colour = np.abs(a[..., :3] - b[..., :3]).mean(axis=-1)[union].mean() if union.any() else 0.0
    return float(1 - iou), float(colour)


def nearest(rows, angle):
    return min(rows, key=lambda r: abs(r - angle))


class Picker:
    """Row choice in the game: nearest row; optionally only when the drawing changes; optionally
    keeping the current row until the angle is BAND degrees past the midpoint to the next."""

    def __init__(self, rows, at_drawing_change=True, band=0.0):
        self.rows, self.at_change, self.band, self.row, self.switches = rows, at_drawing_change, band, None, 0

    def pick(self, angle, drawing_changed):
        if self.row is None:
            self.row = nearest(self.rows, angle)
            return self.row
        if self.at_change and not drawing_changed:
            return self.row
        candidate = nearest(self.rows, angle)
        if candidate != self.row:
            # past the midpoint towards the neighbour on that side, by more than the band
            index = self.rows.index(self.row)
            neighbour = self.rows[min(index + 1, len(self.rows) - 1)] if angle > self.row else self.rows[max(index - 1, 0)]
            if abs(angle - self.row) > abs(neighbour - self.row) / 2 + self.band:
                self.row = candidate
                self.switches += 1
        return self.row


def on_floors(rgba):
    a = rgba[..., 3:4]
    return np.concatenate([LIGHT * (1 - a) + rgba[..., :3] * a, DARK * (1 - a) + rgba[..., :3] * a], axis=0)


def main():
    os.makedirs(OUT, exist_ok=True)
    drawings = [fc.drawing(i) for i in range(fc.LOOP)]
    cache = {}

    def cell(i, angle):
        key = (i, round(angle, 2))
        if key not in cache:
            cache[key] = m.render(drawings[i], angle=angle, size=SIZE, palette=fc.FLIGHT)
        return cache[key]

    # 1. Error of the nearest row against the exact view.
    test_angles = [a * 7.5 for a in range(25)]
    sample = [0, 1, 2, 3, 5, 9]
    change = [difference(cell(i, a), cell((i + 1) % fc.LOOP, a))[0] for i in sample for a in (0, 45, 90, 135, 180)]
    report = {"drawing_change_mean": float(np.mean(change)), "rows": {}}
    worst_pairs = []
    for count, rows in ROWS.items():
        rows = sorted(rows)
        errors = []
        worst = (0, None)
        for a in test_angles:
            r = nearest(rows, a)
            for i in sample:
                e, c = difference(cell(i, a), cell(i, r))
                errors.append((a, e, c))
                if e > worst[0]:
                    worst = (e, (i, a, r))
        shape = [e for _, e, _ in errors]
        report["rows"][str(count)] = {
            "angles": rows, "shape_error_mean": float(np.mean(shape)), "shape_error_max": float(np.max(shape)),
            "colour_error_mean": float(np.mean([c for _, _, c in errors])),
            "worst": {"drawing": worst[1][0], "exact_angle": worst[1][1], "row": worst[1][2], "shape_error": worst[0]},
            "shape_error_by_angle": {str(a): float(np.mean([e for b, e, _ in errors if b == a])) for a in test_angles},
        }
        i, a, r = worst[1]
        worst_pairs.append(np.concatenate([on_floors(cell(i, a)), on_floors(cell(i, r))], axis=1))
    with open(os.path.join(OUT, "fire4_impostor_error.json"), "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)
    board = np.concatenate(worst_pairs, axis=1)
    d.write_png(os.path.join(OUT, "fire4_impostor_error.png"), np.dstack([board, np.ones(board.shape[:2])]))

    # 2. Switching: a slow sweep and a camera wobbling around a row boundary.
    fps = 24
    paths = {
        "sweep_0_180_in_6s": [180 * t / (6 * fps) for t in range(6 * fps)],
        "wobble_22.5_pm5deg_1.5hz": [22.5 + 5 * math.sin(2 * math.pi * 1.5 * t / fps) for t in range(6 * fps)],
        "wobble_67.5_pm12deg_0.7hz": [67.5 + 12 * math.sin(2 * math.pi * 0.7 * t / fps) for t in range(6 * fps)],
    }
    policies = {
        "nearest_every_frame": dict(rows=ROWS["5"], at_drawing_change=False, band=0.0),
        "nearest_at_drawing_change": dict(rows=ROWS["5"], at_drawing_change=True, band=0.0),
        "hysteresis_8deg_at_drawing_change": dict(rows=ROWS["5"], at_drawing_change=True, band=BAND),
        "7rows_hysteresis_8deg": dict(rows=ROWS["7"], at_drawing_change=True, band=BAND),
        "7rows_dense_axis_hysteresis_6deg": dict(rows=ROWS["7 dense near the axis"], at_drawing_change=True, band=6.0),
    }
    switching = {}
    for path_name, angles in paths.items():
        switching[path_name] = {}
        for name, settings in policies.items():
            picker = Picker(**settings)
            worst = 0.0
            for t, a in enumerate(angles):
                row = picker.pick(a, t % 2 == 0)
                worst = max(worst, abs(a - row))
            switching[path_name][name] = {"switches_per_second": picker.switches / 6.0, "worst_angle_error": worst}
    with open(os.path.join(OUT, "fire4_impostor_switching.json"), "w", encoding="utf-8") as handle:
        json.dump(switching, handle, indent=2)

    # 3. Turntable video.
    frames = []
    total = 8 * fps
    pickers = [Picker(ROWS["5"], True, 0.0), Picker(ROWS["5"], True, BAND), Picker(ROWS["7 dense near the axis"], True, 6.0)]
    for t in range(total):
        phase = t / total
        angle = 180 * (1 - abs(1 - 2 * phase))
        i = (t // 2) % fc.LOOP
        changed = t % 2 == 0
        exact = cell(i, round(angle / 3) * 3)  # exact within 3 degrees (cached)
        panels = [exact] + [cell(i, p.pick(angle, changed)) for p in pickers]
        frames.append(np.concatenate([on_floors(p) for p in panels], axis=1))
    v.write_mp4(os.path.join(OUT, "fire4_turntable.mp4"), frames, fps=fps)
    print(json.dumps(report, indent=1))
    print(json.dumps(switching, indent=1))


if __name__ == "__main__":
    main()
