"""Lightning, iteration 2: the discharge in the arena mock-up, three intensities (A, B, C), three
exposures (on 1s, 2s, 3s), against iteration 1. Art study only (no skill, no game numbers).

Run:  blender --background --python assets/Lightning/prototype/v2/demo2.py [-- quick] [-- only <job>]
Writes into assets/Lightning/prototype/v2/out/ (iteration 1's out/ is kept):
  abc_caster.mp4, abc_side.mp4       A | B | C, the same strike, camera, distance and light; day above night
  b_<caster|side|target>_<day|night>.mp4, b_caster_zoom_<day|night>.mp4   intensity B, every view
  exposure_caster.mp4               B on 1s | on 2s | on 3s (pulse and gap lengths); day above night
  v1_vs_v2_<caster|side>.mp4        iteration 1 (left) and iteration 2 B (right), same scene
  b_frames_<camera>.png, abc_keys_<camera>.png   consecutive frames and key moments as stills
Mock-up of Roblox (no bloom, no LightInfluence, no sorting rules).

Timeline (on 2s, frames at 24 per second):
  0-9    PREPARATION  broken fragments of line gather and tighten in front of the hand (a flipbook),
                      redrawn every 2 frames, then every frame (agitation); a small angular knot at 7-9
  10-11  PULSE 1      the bolt (drawing 1) + the impact begins
  12     gap          nothing between hand and target (it is not a cable)
  13-14  PULSE 2      another silhouette (drawing 2), secondary discharges
  15     gap
  16-17  PULSE 3      the strongest (drawing 3), forks at the target
  18-20  break-up     drawing 3 thins and loses pieces
  11-34  surface      arcs run over the target's face and (B, C) over the floor at its foot
  24-36  residual     2 arcs at the target and 1 at the hand flicker, then nothing
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROTO = os.path.abspath(os.path.join(HERE, ".."))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
sys.path.insert(0, HERE)
sys.path.insert(0, PROTO)
import mye_draw as d  # noqa: E402
import mye_scene as ms  # noqa: E402
import mye_video as v  # noqa: E402
import bolt2 as b2  # noqa: E402
import lightning as lt  # noqa: E402  (iteration 1: crawl arcs and the comparison)
import demo as demo1  # noqa: E402
from mye_mass import rng, unit  # noqa: E402

OUT = os.path.join(HERE, "out")
FPS = 24
QUICK = "quick" in sys.argv
SIZE = (480, 270) if QUICK else (640, 360)
HAND, TARGET, NORMAL = demo1.HAND, demo1.TARGET, demo1.NORMAL
SU, SV = demo1.SURFACE_U, demo1.SURFACE_V
FOCUS = HAND + unit(TARGET - HAND) * 0.55
FLOOR_ORIGIN = np.array((TARGET[0], demo1.TARGET_FACE_Y - 0.35, 0.06))
STRIKE = 11
END = 40
CAMERAS = {
    "caster": lambda size=SIZE: ms.Camera((3.2, -8.5, 7.2), (0, 14, 3.6), size=size),
    "side": lambda size=SIZE: ms.Camera((24, 13, 5.5), (0, 13, 3.8), size=size),
    "target": lambda size=SIZE: ms.Camera((12, 21, 6), (0, 17, 4), size=size),
}
EXPOSURE = {  # frames each pulse is held, frames of each gap, break-up frames
    "on1": dict(hold=1, gap=1, breakup=2),
    "on2": dict(hold=2, gap=1, breakup=3),
    "on3": dict(hold=3, gap=2, breakup=3),
}


def schedule(f, exposure="on2"):
    e = EXPOSURE[exposure]
    s = {"crackle": None, "knot": False, "bolt": None, "fade": 1.0, "impact": None, "crawl": None, "floor": None, "residual": None,
         "light_hand": 0.0, "light_target": 0.0, "glow_target": 0.0}
    if f <= 9:
        s["crackle"] = (min(7, f * 8 // 10), f if f >= 6 else f // 2)
        s["knot"] = f >= 7
        s["light_hand"] = (0.1 + 0.06 * f) * (1.0 if f % 3 else 0.55)
    start = 10
    pulses = []
    t = start
    for k in range(3):
        pulses.append((t, t + e["hold"], k))
        t += e["hold"] + (e["gap"] if k < 2 else 0)
    breakup_start = t
    for a, b, k in pulses:
        if a <= f < b:
            s["bolt"] = k
            s["light_hand"] = 0.9
            s["light_target"] = 1.8 if k < 2 else 2.1
            s["glow_target"] = 0.55
    if s["bolt"] is None and start <= f < breakup_start:  # a gap: nothing joins hand and target
        s["light_hand"], s["light_target"], s["glow_target"] = 0.2, 0.35, 0.2
    if breakup_start <= f < breakup_start + e["breakup"]:
        s["bolt"] = 2
        s["fade"] = 1 - (f - breakup_start + 1) / (e["breakup"] + 1)
        s["light_target"] = 0.6 * s["fade"]
        s["glow_target"] = 0.25 * s["fade"]
    cells = [0, 1, 2, 2, 3, 3, 4, 4, 5, 5]
    if start <= f < start + len(cells):
        s["impact"] = cells[f - start]
    if start + 1 <= f <= 34:
        s["crawl"] = f if f <= breakup_start + 2 else (f // 2) * 2
    if start + 3 <= f <= 28:
        s["floor"] = f if f <= breakup_start + 2 else (f // 2) * 2
    if 24 <= f <= 36 and f % 4 < 2:
        s["residual"] = f // 4
        s["light_target"] = max(s["light_target"], 0.22)
    return s


class Strike:
    """Everything drawn for one look (intensity, palette) of the strike: cached drawings and sprites."""

    def __init__(self, intensity="B", palette="cyan", seed=STRIKE):
        self.intensity, self.palette, self.seed = intensity, palette, seed
        self.p = b2.INTENSITY[intensity]
        self.bolts = {k: b2.bolt(HAND, TARGET, seed, k, intensity) for k in range(3)}
        self.crackle = {}
        self.shards = [b2.sprite(b2.impact_shards(i, seed, 1.0), 256, (-3.2, 3.2, -3.2, 3.2), palette, intensity) for i in range(6)]
        self.glow = b2.glow_sprite(palette=palette)

    def crackle_sprite(self, i, variant):
        key = (i, variant)
        if key not in self.crackle:
            pieces = b2.crackle(i, (self.seed, variant))
            self.crackle[key] = b2.sprite(pieces, 192, (-1.3, 1.3, -1.3, 1.3), self.palette, self.intensity)
        return self.crackle[key]


def project_pieces(camera, pieces3d, ss):
    """3D pieces -> pixel pieces (supersampled) and their mean depths. Pieces reaching behind the camera
    are dropped."""
    out, depths = [], []
    for pts, half, level in pieces3d:
        proj = [camera.project(p) for p in pts]
        if any(z <= 0.3 for _, _, z in proj):
            continue
        xy = np.array([(x * ss, y * ss) for x, y, _ in proj])
        hp = np.array([camera.pixels_per_stud(z) * h * ss for (_, _, z), h in zip(proj, half)])
        out.append((xy, hp, level))
        depths.append(float(np.mean([z for _, _, z in proj])))
    return out, depths


def draw_3d(frame, pieces3d, strike, seed):
    pieces, depths = project_pieces(frame.camera, pieces3d, frame.ss)
    if not pieces:
        return
    depth = frame.depth
    b2.draw_pieces(frame.colour, None, pieces, strike.palette, strike.intensity, seed, depth_ok_fn=lambda idx: (depth > depths[idx]).astype(float))


def breakup(pieces, fade, seed):
    """Drawing 3 losing pieces: thinner, and some pieces gone."""
    r = rng("breakup", seed, round(fade, 2))
    out = []
    for idx, (pts, half, level) in enumerate(pieces):
        if level > 0 and r.uniform() > fade:
            continue
        if level == 0 and fade < 0.6:  # the channel breaks in two
            cut = len(pts) // 2
            keep = slice(0, cut) if r.uniform() < 0.5 else slice(cut, len(pts))
            pts, half = pts[keep], half[keep]
            if len(pts) < 2:
                continue
        out.append((pts, half * fade ** 0.8, level))
    return out


def draw(base, f, strike, exposure="on2", sparks=None):
    frame = base.copy()
    s = schedule(f, exposure)
    tone = np.array(b2.PALETTES[strike.palette]["glow"]) / 255.0
    if s["light_hand"]:
        frame.light(HAND, tone, 9, s["light_hand"])
    if s["light_target"]:
        frame.light(TARGET + NORMAL * 1.2, tone, 14, s["light_target"])
    if s["glow_target"]:
        frame.billboard(TARGET + NORMAL * 0.4, strike.glow, 6.0 * strike.p["impact"], additive=1.0, opacity=s["glow_target"] * (0.6 + strike.p["glow"]))
    if s["crackle"] is not None:
        i, variant = s["crackle"]
        frame.billboard(FOCUS, strike.crackle_sprite(i, variant), 2.6)
        if s["knot"]:
            frame.billboard(FOCUS, strike.glow, 1.6, additive=1.0, opacity=0.25 + strike.p["glow"])
    pieces3d = []
    if s["bolt"] is not None:
        pieces3d = list(strike.bolts[s["bolt"]])
        # small arcs are redrawn every frame (they appear and vanish), the rest follows the drawing
        main = pieces3d[0][0]
        r = rng("frame arcs", strike.seed, f)
        pieces3d = [p for p in pieces3d if p[2] < 2]
        for j in range(int(r.integers(*strike.p["small"]) if strike.p["small"][1] > strike.p["small"][0] else strike.p["small"][0])):
            k = int(r.integers(1, len(main) - 1))
            sp, sh = b2.small_arc(main[k], unit(r.normal(size=3)), r.uniform(0.5, 1.6), strike.p["half"] * 0.32, (strike.seed, "frame", f, j), detached=r.uniform() < strike.p["detached"])
            pieces3d.append((sp, sh, 2))
        if s["fade"] < 1:
            pieces3d = breakup(pieces3d, s["fade"], (strike.seed, f))
        # local glow on the knots of the channel
        main_pts, main_half, _ = pieces3d[0] if pieces3d else (None, None, None)
        if main_pts is not None and strike.p["glow"] > 0:
            for p, h in zip(main_pts, main_half):
                if h > strike.p["half"] * 1.5:
                    frame.billboard(p, strike.glow, h * 9, additive=1.0, opacity=strike.p["glow"] * s["fade"])
    if s["crawl"] is not None:
        count = strike.p["crawl"] if f < 24 else max(1, strike.p["crawl"] - 1)
        fade = 1.0 if f < 22 else 1 - (f - 22) / 14
        for k in range(count):
            pts, w = lt.crawl_arc(TARGET, SU, SV, NORMAL, (strike.seed, "crawl", s["crawl"], k), length=2.0 + 0.7 * k, width=(0.16 + 0.1 * strike.p["half"] / 0.2) * fade + 0.03)
            pieces3d.append((pts, w / 2, 3))
    if s["floor"] is not None and strike.p["floor"]:
        for k in range(strike.p["floor"]):
            pts, w = lt.crawl_arc(FLOOR_ORIGIN, np.array((1.0, 0, 0)), np.array((0, -1.0, 0)), np.array((0, 0, 1.0)), (strike.seed, "floor", s["floor"], k), length=2.5 + 1.2 * k, width=0.22, lift=0.04)
            pieces3d.append((pts, w / 2, 3))
    if s["residual"] is not None:
        for k in range(2):
            pts, w = lt.crawl_arc(TARGET, SU, SV, NORMAL, (strike.seed, "residual", s["residual"], k), length=1.2, width=0.14)
            pieces3d.append((pts, w / 2, 3))
        if s["residual"] % 2 == 0:
            for pts, w in lt.prep_arcs(HAND, 0.6, (strike.seed, "residual hand", s["residual"]), count=1, width=0.08):
                pieces3d.append((pts, w / 2, 2))
    if pieces3d:
        draw_3d(frame, pieces3d, strike, (strike.seed, f))
    if s["impact"] is not None:
        frame.billboard(TARGET + NORMAL * 0.35, strike.shards[s["impact"]], 6.4 * strike.p["impact"])
    for spark in sparks or []:
        age = f - spark["born"]
        if 0 <= age < spark["life"]:
            p0 = spark["where"] + spark["velocity"] * age / FPS
            p1 = p0 - unit(spark["velocity"]) * spark["length"]
            col = b2.PALETTES[strike.palette]
            frame.ribbon(np.array([p1, p0]), np.array([0.02, 0.08]), np.array([(*np.array(col["rim"]) / 255, 0.9), (*np.array(col["core"]) / 255, 1.0)]), softness=0.6)
    return frame.rgb


def stage(palette):
    return demo1.stage(palette)


def sparks_for(strike):
    out = demo1.make_sparks()
    for spark in out:
        spark["born"] += 1
    return out


def frames_for(camera, palette_scene, strike, exposure="on2", end=END):
    base = stage(palette_scene).render(camera)
    sparks = sparks_for(strike)
    return [draw(base, f, strike, exposure, sparks) for f in range(end)]


def stack(day, night):
    return [np.concatenate([a, b], axis=0) for a, b in zip(day, night)]


def side_by_side(*columns):
    gap = np.ones((columns[0][0].shape[0], 4, 3))
    return [np.concatenate(sum(([c[i], gap] for c in columns), [])[:-1], axis=1) for i in range(len(columns[0]))]


def sheet(frames, columns=6, crop=True):
    h = frames[0].shape[0]
    cells = [f_[h // 8: h * 7 // 8] if crop else f_ for f_ in frames]
    rows = [np.concatenate(cells[i:i + columns] + [np.ones_like(cells[0])] * (columns - len(cells[i:i + columns])), axis=1) for i in range(0, len(cells), columns)]
    img = np.concatenate(rows, axis=0)
    return np.dstack([img, np.ones(img.shape[:2])])


def job_abc():
    strikes = {k: Strike(k) for k in "ABC"}
    keys = [8, 10, 12, 13, 16, 19, 26]
    for cam in ("caster", "side"):
        halves = []
        key_rows = []
        for palette in (ms.ARENA_DAY, ms.ARENA_NIGHT):
            camera = CAMERAS[cam]()
            columns = [frames_for(camera, palette, strikes[k]) for k in "ABC"]
            halves.append(side_by_side(*columns))
            if palette is ms.ARENA_DAY:
                for col in columns:
                    key_rows.append(np.concatenate([col[k][SIZE[1] // 8: SIZE[1] * 7 // 8] for k in keys], axis=1))
        v.write_mp4(os.path.join(OUT, f"abc_{cam}.mp4"), stack(*halves) * 3, fps=FPS)
        img = np.concatenate(key_rows, axis=0)
        d.write_png(os.path.join(OUT, f"abc_keys_{cam}.png"), np.dstack([img, np.ones(img.shape[:2])]))


def job_b():
    strike = Strike("B")
    for cam, fn in CAMERAS.items():
        for palette, label in ((ms.ARENA_DAY, "day"), (ms.ARENA_NIGHT, "night")):
            frames = frames_for(fn(), palette, strike)
            v.write_mp4(os.path.join(OUT, f"b_{cam}_{label}.mp4"), frames * 3, fps=FPS)
            if label == "day":
                d.write_png(os.path.join(OUT, f"b_frames_{cam}.png"), sheet(frames[6:30]))
    for palette, label in ((ms.ARENA_DAY, "day"), (ms.ARENA_NIGHT, "night")):
        camera = ms.Camera((3.2, -8.5, 7.2), (0.6, 13, 3.9), fov_y=30, size=SIZE)
        frames = frames_for(camera, palette, strike)
        v.write_mp4(os.path.join(OUT, f"b_caster_zoom_{label}.mp4"), frames * 3, fps=FPS)
        if label == "day":
            d.write_png(os.path.join(OUT, "b_frames_caster_zoom.png"), sheet(frames[6:30], crop=False))


def job_exposure():
    strike = Strike("B")
    halves = []
    for palette in (ms.ARENA_DAY, ms.ARENA_NIGHT):
        camera = CAMERAS["caster"]()
        columns = [frames_for(camera, palette, strike, exposure=e, end=46) for e in ("on1", "on2", "on3")]
        halves.append(side_by_side(*columns))
    v.write_mp4(os.path.join(OUT, "exposure_caster.mp4"), stack(*halves) * 3, fps=FPS)


def job_v1():
    strike = Strike("B")
    burst = [lt.impact_burst(i, seed=demo1.STRIKE, palette="cyan") for i in range(6)]
    sparks1 = demo1.make_sparks()
    for cam in ("caster", "side"):
        halves = []
        for palette in (ms.ARENA_DAY, ms.ARENA_NIGHT):
            camera = CAMERAS[cam]()
            base = stage(palette).render(camera)
            left = [demo1.draw(base, camera, f, "cyan", burst, sparks1) for f in range(END)]
            right = frames_for(camera, palette, strike)
            halves.append(side_by_side(left, right))
        v.write_mp4(os.path.join(OUT, f"v1_vs_v2_{cam}.mp4"), stack(*halves) * 3, fps=FPS)


JOBS = {"abc": job_abc, "b": job_b, "exposure": job_exposure, "v1": job_v1}


def main():
    os.makedirs(OUT, exist_ok=True)
    if "only" in sys.argv:
        JOBS[sys.argv[sys.argv.index("only") + 1]]()
        return
    for job in JOBS.values():
        job()
    print("lightning v2 written to", OUT)


if __name__ == "__main__":
    main()
