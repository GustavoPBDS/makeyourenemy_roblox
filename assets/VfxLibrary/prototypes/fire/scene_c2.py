"""Generation 2, iteration C refined (C2): previews of the files to publish, in the same mock-up and the
same conditions as iteration C (scene_c.py), and C against C2.

Run:  blender --background --python assets/VfxLibrary/prototypes/fire/scene_c2.py [-- quick]
Reads assets/Fireball/v2/publish/ (written by make_fire_c2.py) and iteration C's fire4_* sheets; writes
into prototypes/fire/out/:
  fire5_scene_<caster|side|target>_<day|night>.mp4, fire5_scene_caster_zoom_<day|night>.mp4
                              the whole skill with the files to publish, played as the manifest says
  fire5_scene_strip_<camera>.png, fire5_scene_frames_<camera>.png   stills and consecutive frames
  fire5_c_vs_c2_<camera>.mp4  C (left) and C2 (right), same cast, camera and light; day above night
  fire5_c_vs_c2.png           the same drawings of C and C2 side by side, phase by phase (stills)
  fire5_turntable.mp4         the view angle sweeping 0 -> 180 -> 0 in 8 s with the loop playing:
                              exact view | 5 rows, hysteresis 8 | 7 rows, hysteresis 6 (light and dark)
  fire5_impostor_error.json   row error for 5 and 7 rows, against the change between drawings
Mock-up, not Roblox: no bloom, no LightInfluence, no sorting rules.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import mye_mass as m  # noqa: E402
import mye_scene as ms  # noqa: E402
import mye_video as v  # noqa: E402
import fire_c2 as f2  # noqa: E402
import phases_c2 as p2  # noqa: E402
import scene_c as sc  # noqa: E402
from impostor_c import Picker, difference, nearest  # noqa: E402
from make_fire_c2 import FLIGHT_WINDOW, ROWS5, ROWS7  # noqa: E402

OUT = os.path.join(HERE, "out")
PUBLISH = os.path.join(REPO, "assets", "Fireball", "v2", "publish")
FPS = sc.FPS


class LookC2:
    """The published files of C2, used the way manifest.json says."""
    name = "C2"

    def __init__(self, rows=ROWS5, hysteresis=8.0):
        with open(os.path.join(PUBLISH, "manifest.json"), encoding="utf-8") as handle:
            self.manifest = man = json.load(handle)["textures"]
        P = lambda name: os.path.join(PUBLISH, name)  # noqa: E731
        self.rows, self.hysteresis = rows, hysteresis
        self.flight = {a: sc.cells(P(f"FireballV2FlightA{a}.png"), 4) for a in rows}
        self.hand = sc.cells(P("FireballV2Hand.png"), 4)
        self.impact = {a: sc.cells(P(f"FireballV2ImpactA{a}.png"), 4) for a in (0, 45, 90)}
        self.burn_loop = sc.cells(P("FireballV2BurnLoop.png"), 4)
        self.burn_lick = sc.cells(P("FireballV2BurnLick.png"), 4)
        self.fragment = sc.cells(P("FireballV2Fragment.png"), 2)
        self.trail = sc.load(P("FireballV2Trail.png"))
        self.cell_studs = man["FireballV2FlightA0"]["sizeStuds"]
        self.anchor = tuple(man["FireballV2FlightA0"]["anchor"])
        self.hand_studs = man["FireballV2Hand"]["sizeStuds"]
        self.hand_anchor = tuple(man["FireballV2Hand"]["anchor"])
        self.impact_studs = man["FireballV2ImpactA0"]["sizeStuds"]
        self.impact_anchor = tuple(man["FireballV2ImpactA0"]["anchor"])
        self.impact_offset = man["FireballV2ImpactA0"]["centreStuds"]
        self.burn_studs = man["FireballV2BurnLoop"]["sizeStuds"]
        self.burn_anchor = tuple(man["FireballV2BurnLoop"]["anchor"])
        self.lick_anchor = tuple(man["FireballV2BurnLick"]["anchor"])
        self.charge_frames = [i for i, n in enumerate(p2.TIMING["charge"]) for _ in range(n)]
        self.residue_frames = [8 + i for i, n in enumerate(p2.TIMING["residue"]) for _ in range(n)]
        self.impact_frames = [i for i, n in enumerate(p2.TIMING["impact"]) for _ in range(n)]
        trail = man["FireballV2Trail"]["trail"]
        self.trails = [
            dict(phase=math.radians(t["phaseDeg"]), radius=t["orbitRadiusStuds"], life=t["Lifetime"], width=t["widthStuds"], turns=t["turnsPerSecond"], breathe=t["breathe"])
            for t in (trail["main"], trail["second"])
        ]
        self.trail_mode = "stretch"
        self.fragment_keep = 0.45  # 18 per second instead of 40
        self.burn_mode = "clinging"
        self.full = True
        self.picker = Picker(rows, True, hysteresis)
        self._licks = None

    def flight_sprite(self, frame_since_launch, angle):
        if frame_since_launch < 3:
            index, changed = frame_since_launch, True
        else:
            k = frame_since_launch - 3
            index, changed = 3 + (4 + k // 2) % 12, k % 2 == 0
        row = self.picker.pick(angle, changed)
        return self.flight[row][index], row

    def licks(self, skill):
        """A few loose licks near the clinging fire, fewer and fewer (about 6 per second down to 1)."""
        if self._licks is None or self._licks[0] is not skill:
            r = np.random.default_rng(5)
            out = []
            first = skill.hit + 3
            for f in range(first, first + int(sc.BURN_TIME * FPS)):
                u = (f - first) / (sc.BURN_TIME * FPS)
                for _ in range(r.poisson((6 * (1 - u) + 1) / FPS)):
                    offset = np.array((r.normal(0, 1.1), 0.0, r.normal(0.4, 0.9)))
                    out.append(dict(born=f, where=skill.hit_point + skill.normal * 0.15 + offset, life=r.uniform(0.7, 1.0) * FPS, size=r.uniform(2.4, 3.6), tilt=math.radians(r.uniform(-12, 12)), rise=r.uniform(0.8, 1.6)))
            self._licks = (skill, out)
        return self._licks[1]

    def draw_burn(self, f, skill, frame):
        first = skill.hit + 3
        k = frame - first
        if k < 0:
            return
        loop_frames = int(sc.BURN_TIME * FPS)
        where = skill.hit_point + skill.normal * 0.2 + np.array((0.0, 0.0, -0.6))
        if k < loop_frames:
            cell, scale = (k // 2) % 12, 1.0 - 0.4 * k / loop_frames
        else:
            holds = [c for c, n in zip(range(12, 16), p2.TIMING["burn_end"]) for _ in range(n)]
            if k - loop_frames >= len(holds):
                return
            cell, scale = holds[k - loop_frames], 0.6
        for lick in self.licks(skill):
            age = frame - lick["born"]
            if 0 <= age < lick["life"]:
                f.billboard(lick["where"] + np.array((0, 0, lick["rise"] * age / FPS)), self.burn_lick[int(age / lick["life"] * 16)], lick["size"], rotation=lick["tilt"], anchor=self.lick_anchor)
        f.billboard(where, self.burn_loop[cell], self.burn_studs * scale, anchor=self.burn_anchor)


def c_look():
    look = sc.LookC()
    look.full = True
    return look


def compare_versions(name):
    """C and C2 in the same cast, camera and light, side by side; day above night."""
    skill = sc.Skill()
    halves = []
    for palette in (ms.ARENA_DAY, ms.ARENA_NIGHT):
        stage = skill.stage(palette)
        camera = sc.CAMERAS[name](skill)
        base = stage.render(camera)
        left, right = c_look(), LookC2()
        state_l, state_r, frames = {}, {}, []
        for frame in range(skill.end):
            a = sc.draw_frame(base, camera, skill, left, frame, state_l)
            b = sc.draw_frame(base, camera, skill, right, frame, state_r)
            frames.append(np.concatenate([a, np.ones((a.shape[0], 4, 3)), b], axis=1))
        halves.append(frames)
    video = [np.concatenate([day, night], axis=0) for day, night in zip(*halves)]
    v.write_mp4(os.path.join(OUT, f"fire5_c_vs_c2_{name}.mp4"), video, fps=FPS)


def stills():
    """Same drawings of C and C2, phase by phase, light and dark."""
    import compare_c as cc
    P = lambda name: os.path.join(PUBLISH, name)  # noqa: E731
    O = lambda name: os.path.join(OUT, name)  # noqa: E731
    c0, c90, c180 = (cc.cells(O(f"fire4_flight_a{a}.png")) for a in (0, 90, 180))
    n0, n90, n180 = (cc.cells(P(f"FireballV2FlightA{a}.png")) for a in (0, 90, 180))
    board = cc.board([
        c0[3:11], n0[3:11], c90[3:11], n90[3:11], c180[3:11], n180[3:11],
        cc.cells(O("fire4_hand.png"))[:8], cc.cells(P("FireballV2Hand.png"))[:8],
        cc.cells(O("fire4_impact_a0.png"))[:8], cc.cells(P("FireballV2ImpactA0.png"))[:8],
        cc.cells(O("fire4_impact_a90.png"))[2:10], cc.cells(P("FireballV2ImpactA90.png"))[2:10],
        cc.cells(O("fire4_burn.png"))[::2], cc.cells(P("FireballV2BurnLoop.png"))[0:16:2],
    ])
    d.write_png(O("fire5_c_vs_c2.png"), board)


def turntable_and_error():
    size = 160
    drawings = [f2.drawing(i) for i in range(f2.LOOP)]
    for drawing in drawings:
        drawing["halo"] = 0.014
    cache = {}

    def cell(i, angle):
        key = (i, round(angle, 2))
        if key not in cache:
            cache[key] = m.render(drawings[i], angle=angle, size=size, palette=f2.FLIGHT, window=FLIGHT_WINDOW)
        return cache[key]

    sample = [0, 1, 2, 3, 5, 9]
    change = [difference(cell(i, a), cell((i + 1) % f2.LOOP, a))[0] for i in sample for a in (0, 45, 90, 135, 180)]
    report = {"drawing_change_mean": float(np.mean(change)), "rows": {}}
    for label, rows in (("5", ROWS5), ("7 dense near the axis", ROWS7)):
        errors = []
        for a in [k * 15.0 for k in range(13)]:
            r = nearest(rows, a)
            errors += [(a, difference(cell(i, a), cell(i, r))[0]) for i in sample]
        report["rows"][label] = {"angles": rows, "shape_error_mean": float(np.mean([e for _, e in errors])), "shape_error_max": float(np.max([e for _, e in errors])),
                                 "near_axis_0_30_mean": float(np.mean([e for a, e in errors if a <= 30]))}
    with open(os.path.join(OUT, "fire5_impostor_error.json"), "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)

    light, dark = np.array((0.80, 0.81, 0.84)), np.array((0.11, 0.12, 0.16))

    def floors(rgba):
        a = rgba[..., 3:4]
        return np.concatenate([light * (1 - a) + rgba[..., :3] * a, dark * (1 - a) + rgba[..., :3] * a], axis=0)

    pickers = [Picker(ROWS5, True, 8.0), Picker(ROWS7, True, 6.0)]
    frames = []
    total = 8 * FPS
    for t in range(total):
        angle = 180 * (1 - abs(1 - 2 * t / total))
        i = (t // 2) % f2.LOOP
        panels = [cell(i, round(angle / 3) * 3)] + [cell(i, p.pick(angle, t % 2 == 0)) for p in pickers]
        frames.append(np.concatenate([floors(p) for p in panels], axis=1))
    v.write_mp4(os.path.join(OUT, "fire5_turntable.mp4"), frames, fps=FPS)
    print(json.dumps(report, indent=1))


def main():
    look = LookC2()
    for name in ("caster", "side", "target"):
        sc.skill_video(name, look, prefix="fire5")
    sc.zoom_video(look, prefix="fire5")
    for name in ("caster", "side", "target"):
        compare_versions(name)
    stills()
    turntable_and_error()
    print("C2 scene written to", OUT)


if __name__ == "__main__":
    main()
