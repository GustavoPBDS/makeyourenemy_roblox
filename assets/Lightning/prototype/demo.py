"""Lightning study: a directional discharge (preparation, release, branches, impact, surface crawl,
pulses, dissipation) at gameplay scale, in the stand-in arena (mye_scene), as MP4. An art study, not a
skill: no damage, no timing from Config/Abilities (there is no Lightning skill yet).

Run:  blender --background --python assets/Lightning/prototype/demo.py [-- quick]
Writes into assets/Lightning/prototype/out/:
  lt_demo_<caster|side|target>_<day|night>.mp4, lt_demo_caster_zoom_<day|night>.mp4   (palette cyan)
  lt_demo_caster_amber_<day|night>.mp4      the same strike in another palette: colour is a parameter
  lt_demo_frames_<camera>.png               every frame of the strike, to judge what follows what
  lt_techniques.png                         the techniques compared on one strike (see TECHNIQUES)
  lt_textures.png                           the textures, on light and dark
Mock-up of Roblox (no bloom, no LightInfluence, no sorting rules): what it shows must be checked in the
VFX Lab. Timeline in frames at 24 per second:

  0-8    PREPARATION  short jagged arcs jump between charge points around the hand, redrawn every
                      2 frames, more of them as it charges; 6-8: one or two thin leaders reach forwards
  9-14   RELEASE      the bolt is there at once (it never grows): drawing 1 (channel only), 2 (with
                      branches), 3 (more branches), each held 2 frames; the light pulses on/off
  15-20  HOLD + FADE  drawing 3 stays and thins (Yoshida's F.O)
  22-23  RE-STRIKE    a thinner second pulse along the same course
  9-34   IMPACT       burst flipbook at the target, arcs crawling over its face (every frame, then every
                      2), a few straight sparks, the target lit in pulses
  24-36  DISSIPATION  2-3 residual arcs flicker at the target and one at the hand, then nothing
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "VfxLibrary", "lib"))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import mye_scene as ms  # noqa: E402
import mye_video as v  # noqa: E402
import lightning as lt  # noqa: E402
from mye_mass import rng, unit  # noqa: E402

OUT = os.path.join(HERE, "out")
FPS = 24
QUICK = "quick" in sys.argv
SIZE = (480, 270) if QUICK else (640, 360)
HAND = np.array((1.3, 0.9, 3.3))
TARGET_FACE_Y = 26.0
TARGET = np.array((0.0, TARGET_FACE_Y - 0.05, 4.2))
NORMAL = np.array((0.0, -1.0, 0.0))
SURFACE_U, SURFACE_V = np.array((1.0, 0.0, 0.0)), np.array((0.0, 0.0, 1.0))
WIDTH = 0.85  # studs: the main band where it leaves and lands
END = 40
STRIKE = 7

CAMERAS = {
    "caster": lambda: ms.Camera((3.2, -8.5, 7.2), (0, 14, 3.6), size=SIZE),
    "side": lambda: ms.Camera((24, 13, 5.5), (0, 13, 3.8), size=SIZE),
    "target": lambda: ms.Camera((12, 21, 6), (0, 17, 4), size=SIZE),  # beside the target, in front of its face
}


def stage(palette):
    s = ms.Stage(palette)
    s.add_box((-1, -0.5, 0), (1, 0.5, 5.2))
    s.add_box((-3, TARGET_FACE_Y, 0), (3, TARGET_FACE_Y + 5, 9), kind="target")
    return s


def tone_rgba(palette, tone, alpha=1.0):
    return np.array([*np.array(lt.PALETTES[palette][tone]) / 255.0, alpha])


def band(frame, points, widths, palette, alpha=1.0, scale=1.0):
    """A polyline as the three-tone band of the Beam texture (outline, rim, core)."""
    n = len(points)
    for tone in ("outline", "rim", "core"):
        frame.ribbon(points, np.asarray(widths) * lt.BAND[tone] * scale, np.tile(tone_rgba(palette, tone, alpha), (n, 1)), softness=0.6)


def schedule(f):
    """What the strike shows at frame f."""
    out = {"prep": None, "leaders": False, "bolt": None, "fade": 1.0, "impact": None, "crawl": None, "residual": None, "light_hand": 0.0, "light_target": 0.0}
    if f <= 8:
        out["prep"] = f // 2
        out["leaders"] = f >= 6
        out["light_hand"] = (0.12 + 0.05 * f) * (1.0 if f % 3 else 0.6)
    if 9 <= f <= 14:
        out["bolt"] = (f - 9) // 2  # drawings 0, 1, 2 on 2s
        on = (f - 9) % 3 != 2  # intermittence: lit, lit, dim
        out["light_hand"] = 0.9 if on else 0.35
        out["light_target"] = 1.6 if on else 0.6
    if 15 <= f <= 20:
        out["bolt"], out["fade"] = 2, 1 - (f - 14) / 7
        out["light_target"] = 0.5 * out["fade"]
    if 22 <= f <= 23:
        out["bolt"], out["fade"] = 3, 0.85
        out["light_target"] = 1.1 if f == 22 else 0.5
    if 9 <= f <= 20:
        out["impact"] = (f - 9) // 2
    if 9 <= f <= 32:
        out["crawl"] = f if f < 15 else (f // 2) * 2
    if 24 <= f <= 36 and f % 4 < 2:
        out["residual"] = f // 4
        out["light_target"] = max(out["light_target"], 0.25)
    return out


def strike_drawing(k):
    if k == 3:  # the re-strike: thinner, fewer branches, same course
        return lt.bolt(HAND, TARGET, STRIKE, 3, width=WIDTH * 0.6, branches=(0, 1), branch_growth=0.6)
    return lt.bolt(HAND, TARGET, STRIKE, k, width=WIDTH * (0.75, 1.0, 1.1)[k], branches=((0, 0), (1, 2), (2, 3))[k], branch_growth=(0.0, 0.8, 1.0)[k])


def draw(base, camera, f, palette, burst, sparks):
    frame = base.copy()
    s = schedule(f)
    if s["light_hand"]:
        frame.light(HAND, np.array(lt.PALETTES[palette]["rim"]) / 255.0, 9, s["light_hand"])
    if s["light_target"]:
        frame.light(TARGET + NORMAL * 1.2, np.array(lt.PALETTES[palette]["rim"]) / 255.0, 14, s["light_target"])
    if s["prep"] is not None:
        count = 2 + min(2, s["prep"])
        for points, widths in lt.prep_arcs(HAND, 0.95, (STRIKE, "prep", s["prep"]), count=count, width=0.16):
            band(frame, points, widths, palette)
        if s["leaders"]:
            for k in range(1 + (f >= 8)):
                end = HAND + unit(TARGET - HAND + rng("lead", f, k).normal(size=3) * 3) * (2.0 + 1.2 * k + 0.6 * (f - 6))
                b = lt.bolt(HAND, end, (STRIKE, "lead", k), f, width=0.18, branches=(0, 0))
                band(frame, *b["channel"], palette)
    if s["bolt"] is not None:
        b = strike_drawing(s["bolt"])
        for points, widths in lt.polylines(b):
            band(frame, points, widths, palette, scale=s["fade"] ** 0.7, alpha=min(1.0, s["fade"] * 1.6))
    if s["crawl"] is not None:
        count = 4 if f < 15 else (3 if f < 24 else 2)
        fade = 1.0 if f < 20 else 1 - (f - 20) / 14
        for k in range(count):
            points, widths = lt.crawl_arc(TARGET, SURFACE_U, SURFACE_V, NORMAL, (STRIKE, "crawl", s["crawl"], k), length=2.2 + 0.8 * k, width=0.3 * fade + 0.05)
            band(frame, points, widths, palette)
    if s["residual"] is not None:
        for k in range(2):
            points, widths = lt.crawl_arc(TARGET, SURFACE_U, SURFACE_V, NORMAL, (STRIKE, "residual", s["residual"], k), length=1.2, width=0.16)
            band(frame, points, widths, palette)
        if s["residual"] % 2 == 0:
            for points, widths in lt.prep_arcs(HAND, 0.6, (STRIKE, "residual hand", s["residual"]), count=1, width=0.1):
                band(frame, points, widths, palette)
    if s["impact"] is not None:
        frame.billboard(TARGET + NORMAL * 0.3, burst[s["impact"]], 6.0)
    for spark in sparks:
        age = f - spark["born"]
        if 0 <= age < spark["life"]:
            p0 = spark["where"] + spark["velocity"] * age / FPS
            p1 = p0 - unit(spark["velocity"]) * spark["length"]
            frame.ribbon(np.array([p1, p0]), np.array([0.02, 0.09]), np.array([tone_rgba(palette, "rim", 0.9), tone_rgba(palette, "core", 1.0)]), softness=0.6)
    return frame.rgb


def make_sparks():
    r = rng("sparks", STRIKE)
    out = []
    for k in range(12):
        direction = unit(SURFACE_U * r.normal() + SURFACE_V * r.normal() * 0.7 + NORMAL * r.uniform(0.3, 1.2))
        out.append(dict(born=9 + int(r.integers(0, 3)), where=TARGET.copy(), velocity=direction * r.uniform(14, 26), life=int(r.integers(3, 6)), length=r.uniform(0.6, 1.2)))
    return out


def video(name, camera_fn, palette="cyan", tag=""):
    burst = [lt.impact_burst(i, seed=STRIKE, palette=palette) for i in range(6)]
    sparks = make_sparks()
    halves = []
    for scene_palette, label in ((ms.ARENA_DAY, "day"), (ms.ARENA_NIGHT, "night")):
        camera = camera_fn()
        base = stage(scene_palette).render(camera)
        frames = [draw(base, camera, f, palette, burst, sparks) for f in range(END)]
        v.write_mp4(os.path.join(OUT, f"lt_demo_{name}{tag}_{label}.mp4"), frames * 3, fps=FPS)  # three times
        halves.append(frames)
    sheet_frames = [f_[SIZE[1] // 8: SIZE[1] * 7 // 8] for f_ in halves[0][4:28]]
    rows = [np.concatenate(sheet_frames[i:i + 6], axis=1) for i in range(0, len(sheet_frames), 6)]
    sheet = np.concatenate(rows, axis=0)
    d.write_png(os.path.join(OUT, f"lt_demo_frames_{name}{tag}.png"), np.dstack([sheet, np.ones(sheet.shape[:2])]))


def zoom(palette="cyan"):
    burst = [lt.impact_burst(i, seed=STRIKE, palette=palette) for i in range(6)]
    sparks = make_sparks()
    for scene_palette, label in ((ms.ARENA_DAY, "day"), (ms.ARENA_NIGHT, "night")):
        camera = ms.Camera((3.2, -8.5, 7.2), (0.6, 13, 3.9), fov_y=30, size=SIZE)
        base = stage(scene_palette).render(camera)
        frames = [draw(base, camera, f, palette, burst, sparks) for f in range(END)]
        v.write_mp4(os.path.join(OUT, f"lt_demo_caster_zoom_{label}.mp4"), frames * 3, fps=FPS)


def textures():
    light, dark = np.array((0.80, 0.81, 0.84)), np.array((0.08, 0.09, 0.13))
    rows = []
    for palette in ("cyan", "amber", "violet"):
        for beads in (False, True):
            t = lt.band_texture(palette=palette, beads=beads)
            rows.append(np.concatenate([light * (1 - t[..., 3:4]) + t[..., :3] * t[..., 3:4], dark * (1 - t[..., 3:4]) + t[..., :3] * t[..., 3:4]], axis=1))
    img = np.concatenate(rows, axis=0)
    d.write_png(os.path.join(OUT, "lt_textures.png"), np.dstack([img, np.ones(img.shape[:2])]))


def techniques():
    """One strike drawn with each candidate technique, side view and from behind the caster (the camera
    that decides), light floor. A: Beam chain (this study). B: one straight Beam with a zigzag texture
    (the usual neon bolt). C: a Trail pulled from the hand to the target (it GROWS: three moments).
    D: one flat flipbook sprite stretched between the two points (seen from behind it collapses)."""
    panels = []
    for cam_name in ("side", "caster"):
        camera = CAMERAS[cam_name]()
        base = stage(ms.ARENA_DAY).render(camera)
        row = []
        # A
        fa = base.copy()
        for points, widths in lt.polylines(strike_drawing(2)):
            band(fa, points, widths, "cyan")
        row.append(fa.rgb)
        # B: a straight beam with a regular zigzag inside
        fb = base.copy()
        n = 40
        pts = np.array([HAND + (TARGET - HAND) * t for t in np.linspace(0, 1, n)])
        side = unit(np.cross(unit(TARGET - HAND), np.array((0, 0, 1.0))))
        zig = np.array([p + side * (0.35 if k % 2 else -0.35) for k, p in enumerate(pts)])
        band(fb, pts, np.full(n, 1.2), "cyan", alpha=0.35)
        band(fb, zig, np.full(n, 0.2), "cyan")
        row.append(fb.rgb)
        # C: a trail growing (three moments side by side in one image: it is not there at once)
        fc = base.copy()
        main = strike_drawing(2)["channel"]
        for share, alpha in ((0.35, 0.35), (0.7, 0.6), (1.0, 1.0)):
            k = max(2, int(len(main[0]) * share))
            band(fc, main[0][:k], np.linspace(0.2, WIDTH, k)[::-1], "cyan", alpha=alpha)
        row.append(fc.rgb)
        # D: one flat sprite of a bolt between the two points, in the plane facing the side camera
        fd = base.copy()
        flat = strike_drawing(2)["channel"][0].copy()
        flat[:, 0] = HAND[0] + (flat[:, 1] - HAND[1]) * 0.0  # squashed into the x = const plane
        fdpts = flat
        band(fd, fdpts, strike_drawing(2)["channel"][1], "cyan")
        row.append(fd.rgb)
        panels.append(np.concatenate(row, axis=1))
    img = np.concatenate(panels, axis=0)
    d.write_png(os.path.join(OUT, "lt_techniques.png"), np.dstack([img, np.ones(img.shape[:2])]))


STUDY = os.path.abspath(os.path.join(HERE, "..", "study"))


def study_assets(palette="cyan"):
    """The few textures this technique needs (study files: there is no skill, nothing to publish):
      LightningBand.png   Beam texture of the channel and branches: U along the segment, V across
      LightningArc.png    Beam texture of the crawling and residual arcs: the band with bright beads
      LightningBurst.png  4x4 flipbook of the burst where the bolt lands: 6 drawings, each in 2 cells,
                          then 4 empty cells (a particle plays cells evenly: 16 cells over 0.67 s = on 2s)
      LightningSpark.png  a straight spark for a ParticleEmitter (Orientation VelocityParallel)
    In the palette of the study (cyan); another palette = the same generator with another argument."""
    os.makedirs(STUDY, exist_ok=True)
    d.write_png(os.path.join(STUDY, "LightningBand.png"), lt.band_texture(palette=palette))
    d.write_png(os.path.join(STUDY, "LightningArc.png"), lt.band_texture(palette=palette, beads=True))
    cells = [lt.impact_burst(i, seed=STRIKE, palette=palette) for i in range(6)]
    empty = np.zeros_like(cells[0])
    d.write_png(os.path.join(STUDY, "LightningBurst.png"), d.sheet([c for c in cells for _ in range(2)] + [empty] * 4, 4))
    spark = lt.raster([(np.array([(0.0, -1.0), (0.0, 1.0)]), np.array([0.05, 0.28]))], 128, (-1.2, 1.2, -1.2, 1.2), lt.PALETTES[palette])
    d.write_png(os.path.join(STUDY, "LightningSpark.png"), spark)


def main():
    os.makedirs(OUT, exist_ok=True)
    study_assets()
    textures()
    techniques()
    for name, fn in CAMERAS.items():
        video(name, fn)
    video("caster", CAMERAS["caster"], palette="amber", tag="_amber")
    zoom()
    print("lightning demo written to", OUT)


if __name__ == "__main__":
    main()
