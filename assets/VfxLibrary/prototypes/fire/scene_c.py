"""Generation 2, iteration C: the whole Fireball at gameplay scale, in a stand-in arena (mye_scene).

Run:  blender --background --python assets/VfxLibrary/prototypes/fire/scene_c.py [-- quick] [-- only <camera>]
Reads the sheets written by make_fire_c.py (the files that would ship) and writes into out/:
  fire4_scene_<camera>_<day|night>.mp4   charge -> launch -> flight (impostor + two helical Trails with
                              the broken ribbon texture + fragments left behind + point light) ->
                              impact on the boss -> burn on the boss for 3 s. Real Fireball numbers
                              (Config/Abilities: castTime 0.45, speed 70, spawnOffset 2, blastRadius 6,
                              burn 3 s). Cameras: caster (over the shoulder), side, target (near the
                              boss); caster_zoom = the caster's eye with a narrow lens following the ball
  fire4_scene_strip_<camera>.png   key moments as stills, day above night
  fire4_scene_frames_<camera>.png  every frame from the throw to the smoke (day), six per row
  fire4_compare_flight_<camera>.mp4   the same flight, same light and camera, for generation 1,
                              iteration A, iteration B, C sprite alone, C with Trails and fragments
                              (top: day, bottom: night); .png = two moments of the pass, as stills
  fire4_compare_phases_caster.mp4   generation 1 (kindle, comet, burst, lick) and C, the whole skill
It is a MOCK-UP of Roblox (no bloom, no LightInfluence, no sorting rules, no motion blur): what it
shows must still be checked in the VFX Lab.
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
LIBRARY = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(LIBRARY, "lib"))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import mye_mass as m  # noqa: E402
import mye_scene as ms  # noqa: E402
import mye_video as v  # noqa: E402
import phases_c as ph  # noqa: E402
from impostor_c import Picker  # noqa: E402

OUT = os.path.join(HERE, "out")
FPS = 24
QUICK = "quick" in sys.argv
SIZE = (480, 270) if QUICK else (640, 360)
SCALE = 2.2  # studs per lobe unit, as iteration B: a ball about 3 studs across
CAST, SPEED, SPAWN, BLAST, BURN_TIME = 0.45, 70.0, 2.0, 6.0, 3.0
DISTANCE = 40.0  # caster to the boss's face
ROWS5 = [0, 45, 90, 135, 180]


def load(path):
    import bpy
    image = bpy.data.images.load(path)
    w, h = image.size
    px = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(px)
    bpy.data.images.remove(image)
    return px.reshape(h, w, 4)[::-1].astype(float)


def cells(path, grid):
    sheet = load(path)
    c = sheet.shape[0] // grid
    return [sheet[r * c:(r + 1) * c, k * c:(k + 1) * c] for r in range(grid) for k in range(grid)]


def unit(vec):
    vec = np.asarray(vec, dtype=float)
    return vec / (np.linalg.norm(vec) + 1e-12)


# ---------------------------------------------------------------------------------------- looks

class LookC:
    """Iteration C: the files of make_fire_c.py."""
    name = "C"

    def __init__(self, rows=ROWS5):
        self.rows = rows
        self.flight = {a: cells(os.path.join(OUT, f"fire4_flight_a{a}.png"), 4) for a in rows}
        self.hand = cells(os.path.join(OUT, "fire4_hand.png"), 4)
        self.impact = {a: cells(os.path.join(OUT, f"fire4_impact_a{a}.png"), 4) for a in (0, 45, 90)}
        self.burn = [cells(os.path.join(OUT, "fire4_burn.png"), 4), cells(os.path.join(OUT, "fire4_burn_b.png"), 4)]
        self.fragment = cells(os.path.join(OUT, "fire4_fragment.png"), 2)
        self.trail = load(os.path.join(OUT, "fire4_trail.png"))
        self.cell_studs = (m.WINDOW[1] - m.WINDOW[0]) * SCALE
        self.anchor = tuple(np.array(m.anchor_pixel(1.0)))
        self.impact_studs = (ph.IMPACT_WINDOW[1] - ph.IMPACT_WINDOW[0]) * BLAST / 0.9  # fire at its widest = blastRadius
        self.impact_anchor = tuple(np.array(m.anchor_pixel(1.0, ph.IMPACT_WINDOW)))
        self.burn_anchor = tuple(np.array(m.anchor_pixel(1.0, ph.BURN_WINDOW)))
        hold = [i for i, n in enumerate(ph.TIMING["charge"]) for _ in range(n)]
        self.charge_frames = hold  # cell per frame of the charge
        self.residue_frames = [8 + i for i, n in enumerate(ph.TIMING["residue"]) for _ in range(n)]
        self.impact_frames = [i for i, n in enumerate(ph.TIMING["impact"]) for _ in range(n)]
        self.picker = Picker(rows, True, 8.0)
        # knobs a refined look changes (scene_c2.py); these are iteration C's
        self.trails = [dict(phase=0.0, radius=0.75, life=0.2, width=1.1), dict(phase=math.pi * 0.9, radius=0.55, life=0.2, width=1.1)]
        self.trail_mode = "wrap"
        self.fragment_keep = 1.0
        self.impact_offset = 0.4
        self.burn_mode = "licks"
        self.hysteresis = 8.0

    def flight_sprite(self, frame_since_launch, angle):
        """(sprite, row) for a frame of the projectile: launch cells first, then the loop on 2s."""
        if frame_since_launch < 3:
            index, changed = frame_since_launch, True
        else:
            k = frame_since_launch - 3
            index, changed = 3 + (4 + k // 2) % 12, k % 2 == 0
        row = self.picker.pick(angle, changed)
        return self.flight[row][index], row


class LookGen1:
    """Generation 1 (rejected art direction), placed as perspective_b.py placed it."""
    name = "gen1"

    def __init__(self):
        t = os.path.join(LIBRARY, "textures")
        self.comet = cells(os.path.join(t, "fire_comet.png"), 4)
        self.kindle = cells(os.path.join(t, "fire_kindle.png"), 4)
        self.burst = cells(os.path.join(t, "fire_burst.png"), 4)
        self.lick = cells(os.path.join(t, "flame_lick.png"), 4)


class LookSheet:
    """Iterations A and B: flight sheets only. rows: {angle: (sheet path, cell window, turned to the wake)}."""

    def __init__(self, name, rows, count):
        self.name, self.count = name, count
        self.sheets = {a: cells(path, 4) for a, (path, _, _) in rows.items()}
        self.studs = {a: (w[1] - w[0]) * SCALE for a, (_, w, _) in rows.items()}
        self.anchor = {a: (0.5, w[3] / (w[3] - w[2])) for a, (_, w, _) in rows.items()}
        self.turned = {a: t for a, (_, _, t) in rows.items()}


# ---------------------------------------------------------------------------------------- skill

class Skill:
    """Positions and timeline of one cast: caster at the origin facing +y, the boss's face at DISTANCE."""

    def __init__(self, distance=DISTANCE):
        self.hand = np.array((1.3, 0.9, 3.3))
        self.start = np.array((0.6, SPAWN, 3.4))
        self.aim = np.array((0.0, distance, 4.0))
        self.direction = unit(self.aim - self.start)
        self.normal = np.array((0.0, -1.0, 0.0))
        self.distance = distance
        self.launch = int(round(CAST * FPS))  # frame the ball leaves the hand
        travel = (np.linalg.norm(self.aim - self.start) - 1.0) / SPEED
        self.hit = self.launch + int(math.ceil(travel * FPS))
        self.hit_point = self.start + self.direction * (self.hit - self.launch) / FPS * SPEED
        self.end = self.hit + int(BURN_TIME * FPS) + 10
        self.burns = self._burn_particles()
        self.fragments = self._flight_fragments()

    def ball(self, frame):
        return self.start + self.direction * SPEED * (frame - self.launch) / FPS

    def stage(self, palette):
        stage = ms.Stage(palette)
        stage.add_box((-1, -0.5, 0), (1, 0.5, 5.2))
        stage.add_box((-3, self.distance, 0), (3, self.distance + 5, 9), kind="target")
        return stage

    def _burn_particles(self):
        """Burning patches on the boss: random place, size, life, variant and tilt; fewer and fewer."""
        r = np.random.default_rng(7)
        out = []
        first = self.hit + 3
        for f in range(first, first + int(BURN_TIME * FPS)):
            u = (f - first) / (BURN_TIME * FPS)
            rate = 15 * (1 - u) ** 1.3 + 1.5  # per second
            for _ in range(r.poisson(rate / FPS)):
                if r.uniform() < 0.8:  # the face the fireball hit, more near the impact
                    x = float(np.clip(r.normal(0, 1.4), -2.6, 2.6))
                    z = float(np.clip(r.normal(4.0, 1.8), 0.6, 8.6))
                    where = np.array((x, self.distance - 0.15, z))
                else:  # the top
                    where = np.array((r.uniform(-2.6, 2.6), self.distance + r.uniform(0.2, 2.5), 9.0))
                out.append(dict(born=f, where=where, life=r.uniform(0.7, 1.0) * FPS, size=r.uniform(2.6, 3.8), variant=int(r.integers(2)), tilt=math.radians(r.uniform(-12, 12)), rise=r.uniform(0.8, 1.6)))
        return out

    def _flight_fragments(self):
        """Bits left behind by the tail: emitted with almost no speed of their own, so they stay where
        they tore off (the trail of fragments), drift, shrink and cool."""
        r = np.random.default_rng(11)
        out = []
        for f in range(self.launch + 2, self.hit):
            for _ in range(r.poisson(40 / FPS)):
                where = self.ball(f + r.uniform(0, 1)) - self.direction * 1.3 + unit(r.normal(size=3)) * r.uniform(0.2, 0.8)
                out.append(dict(born=f, where=where, velocity=unit(r.normal(size=3)) * r.uniform(1.5, 4.0) + np.array((0, 0, 1.0)), life=r.uniform(0.25, 0.45) * FPS, size=r.uniform(0.35, 0.55), spin=r.uniform(0, 4)))
        return out


def trail_points(skill, frame, phase, radius, texture, life=0.2, width=1.1, mode="wrap", hot=False, turns=1.0, breathe=0.0):
    """A Trail on an attachment turning around the flight axis behind the head (the spin of the
    ball): world points, widths and colours, with the broken texture in Wrap mode (anchored in the
    world, 6 studs per repeat) and colour/transparency over its lifetime."""
    now = min(frame, skill.hit) / FPS
    if frame / FPS - now > life:
        return None
    e1 = unit(np.cross(skill.direction, (0, 0, 1)))
    e2 = np.cross(e1, skill.direction)
    start_time = (skill.launch + 2) / FPS
    taus = np.linspace(max(start_time, frame / FPS - life), now, 40)
    if len(taus) < 2 or taus[-1] - taus[0] < 1 / 120:
        return None
    alpha_col = texture[..., 3].max(axis=0)
    width_col = (texture[..., 3] > 0.5).mean(axis=0)
    hot_col = texture[texture.shape[0] // 2, :, :3]
    yellowish = (texture[..., 1] > 0.6) & (texture[..., 3] > 0.5)
    hot_width = yellowish.mean(axis=0)
    solid = texture[..., 3] > 0.5
    rim_col = np.array([texture[solid[:, k], k, :3].mean(axis=0) if solid[:, k].any() else np.zeros(3) for k in range(texture.shape[1])])
    points, widths, colours = [], [], []
    for tau in taus:
        age = (frame / FPS - tau) / life
        angle = phase + 2 * math.pi * turns * tau  # C: one turn per second (the ball's spin)
        orbit = radius * (1 + breathe * math.sin(2 * math.pi * 1.7 * tau + phase))  # C2: the orbit breathes
        offset = (math.cos(angle) * e1 + math.sin(angle) * e2) * orbit - skill.direction * 0.8
        p = skill.start + skill.direction * SPEED * (tau - skill.launch / FPS) + offset
        travelled = SPEED * (tau - skill.launch / FPS)
        if mode == "stretch":
            # the refined trail (manifest of make_fire_c2): texture stretched over the ribbon, U = age;
            # WidthScale, Color and Transparency over the lifetime; width = distance between the attachments
            u = int(min(age, 0.999) * (texture.shape[1] - 1))
            scale = np.interp(age, (0, 0.15, 1), (0.8, 1.0, 0.3))
            tint = np.array([np.interp(age, (0, 0.6, 1), c) for c in ((1, 1, 0.62), (1, 0.8, 0.34), (1, 0.68, 0.3))])
            transparency = np.interp(age, (0, 0.55, 1), (0, 0.12, 1))
            base = (hot_col[u] if hot else rim_col[u]) * tint
            points.append(p)
            widths.append(width * scale * (hot_width[u] if hot else width_col[u]) * 1.05)
            colours.append((*base, alpha_col[u] * (1 - transparency) * (1.0 if not hot or hot_width[u] > 0 else 0.0)))
            continue
        u = int((travelled / 6.0) % 1.0 * (texture.shape[1] - 1))
        seq = np.array((1.0, 0.85, 0.3)) * (1 - age) + np.array((0.55, 0.1, 0.07)) * age
        colour = 0.5 * seq + 0.5 * hot_col[u] * (1 - 0.6 * age)
        points.append(p)
        widths.append((1.0 - 0.85 * age) * width * width_col[u] * 1.7)
        colours.append((*colour, alpha_col[u] * (1 - age ** 1.5) * 0.95))
    return np.array(points), np.array(widths), np.array(colours)


def view_angle(eye, position, wake):
    return math.degrees(math.acos(float(np.clip(unit(eye - position) @ unit(wake), -1, 1))))


def wake_rotation(camera, position, wake, last):
    direction, per_stud = camera.screen_direction(position, wake)
    if per_stud < camera.pixels_per_stud(camera.project(position)[2]) * 0.25:
        return last  # looking straight along the flight: keep the turn instead of spinning
    return math.atan2(-direction[0], -direction[1])


def draw_frame(base, camera, skill, look, frame, state, full=True):
    """One frame of the skill with a given look (LookC or LookGen1)."""
    f = base.copy()
    eye = camera.eye
    if isinstance(look, LookGen1):
        return _draw_gen1(f, camera, skill, look, frame, state)
    # charge and residue at the hand
    if frame < skill.launch:
        k = min(frame, len(look.charge_frames) - 1)
        f.light(skill.hand, (1.0, 0.6, 0.2), 8, 0.12 + 0.4 * frame / skill.launch)
        f.billboard(skill.hand, look.hand[look.charge_frames[k]], getattr(look, "hand_studs", look.cell_studs), anchor=getattr(look, "hand_anchor", look.anchor))
    elif full and frame - skill.launch < len(look.residue_frames):
        f.billboard(skill.hand, look.hand[look.residue_frames[frame - skill.launch]], getattr(look, "hand_studs", look.cell_studs), anchor=getattr(look, "hand_anchor", look.anchor))
    # Trails (sorted against the ball: behind it when they are farther from the camera)
    trails = []
    if full and skill.launch + 2 <= frame:
        for spec in look.trails:
            layers = (False, True) if look.trail_mode == "stretch" else (False,)
            for hot in layers:  # the refined ribbon: red body, then its hot yellow core over it
                trail = trail_points(skill, frame, spec["phase"], spec["radius"], look.trail, spec["life"], spec["width"], look.trail_mode, hot, spec.get("turns", 1.0), spec.get("breathe", 0.0))
                if trail is not None:
                    trails.append(trail)
    ball_depth = camera.project(skill.ball(min(frame, skill.hit - 1)))[2]
    behind = [t for t in trails if np.mean([camera.project(q)[2] for q in t[0]]) > ball_depth]
    for trail in behind:
        f.ribbon(*trail)
    # flight
    if skill.launch <= frame < skill.hit:
        p = skill.ball(frame)
        wake = -skill.direction
        angle = view_angle(eye, p, wake)
        sprite, row = look.flight_sprite(frame - skill.launch, angle)
        state["rotation"] = wake_rotation(camera, p, wake, state.get("rotation", 0.0))
        flicker = 1 + 0.15 * math.sin(2 * math.pi * 7.3 * frame / FPS) + 0.08 * math.sin(2 * math.pi * 13.1 * frame / FPS)
        f.light(p, (1.0, 0.5, 0.15), 12, 0.55 * flicker)
        if full:
            for number, fragment in enumerate(skill.fragments):
                if (number * 0.618) % 1.0 >= look.fragment_keep:
                    continue
                age = frame - fragment["born"]
                if 0 <= age < fragment["life"]:
                    t = age / fragment["life"]
                    where = fragment["where"] + fragment["velocity"] * (age / FPS) * (1 - 0.5 * t)
                    cell = look.fragment[int(fragment["spin"] + age / 2) % 4].copy()
                    cell[..., :3] *= np.array((1.0, 0.85 - 0.5 * t, 0.7 - 0.55 * t))
                    f.billboard(where, cell, fragment["size"] * (1 - 0.7 * t) * 2.2)
        f.billboard(p, sprite, look.cell_studs, rotation=state["rotation"], anchor=look.anchor)
        state.setdefault("rows", []).append(row)
    for trail in trails:
        if not any(trail is b for b in behind):
            f.ribbon(*trail)
    # impact and burn
    k = frame - skill.hit
    if 0 <= k:
        n = skill.normal
        flat = unit(np.array(((eye - skill.hit_point)[0], (eye - skill.hit_point)[1], 0.0)))
        side = math.degrees(math.atan2(flat[0] * -n[1] - flat[1] * -n[0], flat @ n))
        row = min((0, 45, 90), key=lambda a: abs(a - abs(side)))
        if k < 26:
            strength = [1.5, 1.15, 0.9][k] if k < 3 else 0.8 * math.exp(-(k - 3) / 6)  # brief: a contrast, not a glare
            colour = (1.0, 0.9, 0.6) if k < 3 else (1.0, 0.55, 0.2)
            f.light(skill.hit_point + n * 1.5, colour, 16, strength)
        if k < len(look.impact_frames):
            sprite = look.impact[row][look.impact_frames[k]]
            if side < 0:
                sprite = sprite[:, ::-1]
            f.billboard(skill.hit_point + n * look.impact_offset, sprite, look.impact_studs, anchor=look.impact_anchor)
        if k > 3:
            f.light(skill.hit_point + n * 1.0 + np.array((0, 0, 1.0)), (1.0, 0.5, 0.15), 9, 0.25 * (1 + 0.2 * math.sin(frame * 1.7)) * max(0.0, 1 - k / (BURN_TIME * FPS + 6)))
        if look.burn_mode == "clinging":
            look.draw_burn(f, skill, frame)
        else:
            for burn in skill.burns:
                age = frame - burn["born"]
                if 0 <= age < burn["life"]:
                    cell = int(age / burn["life"] * 16)
                    where = burn["where"] + np.array((0, 0, burn["rise"] * age / FPS))
                    f.billboard(where, look.burn[burn["variant"]][cell], burn["size"] * 1.0, rotation=burn["tilt"], anchor=look.burn_anchor)
    return f.rgb


def _draw_gen1(f, camera, skill, look, frame, state):
    if frame < skill.launch:
        cell = look.kindle[min(15, int(frame / skill.launch * 16))]
        f.light(skill.hand, (1.0, 0.6, 0.2), 8, 0.12 + 0.4 * frame / skill.launch)
        f.billboard(skill.hand, cell, 4.0)
    if skill.launch <= frame < skill.hit:
        p = skill.ball(frame)
        wake = -skill.direction
        state["rotation"] = wake_rotation(camera, p, wake, state.get("rotation", 0.0))
        f.light(p, (1.0, 0.5, 0.15), 12, 0.55)
        cell = look.comet[((frame - skill.launch) // 2) % 16]
        f.billboard(p - skill.direction * 1.6, cell, 6.4, rotation=state["rotation"])
    k = frame - skill.hit
    if 0 <= k:
        if k < 16:
            f.light(skill.hit_point + skill.normal * 1.5, (1.0, 0.7, 0.3), 16, 1.6 * math.exp(-k / 6))
            f.billboard(skill.hit_point + skill.normal * 0.4, look.burst[k], 2 * BLAST)
        for burn in skill.burns:
            age = frame - burn["born"]
            if 0 <= age < burn["life"]:
                f.billboard(burn["where"] + np.array((0, 0, 0.5 + burn["rise"] * age / FPS)), look.lick[(age // 2) % 16], burn["size"] * 0.8)
    return f.rgb


def _draw_sheet_flight(f, camera, skill, look, frame, state):
    """Iterations A and B in flight only (they had no other phases)."""
    if skill.launch <= frame < skill.hit:
        p = skill.ball(frame)
        wake = -skill.direction
        angle = view_angle(camera.eye, p, wake)
        row = min(look.sheets, key=lambda a: abs(a - angle))
        state["rotation"] = wake_rotation(camera, p, wake, state.get("rotation", 0.0))
        f.light(p, (1.0, 0.5, 0.15), 12, 0.55)
        sprite = look.sheets[row][((frame - skill.launch) // 2) % look.count]
        f.billboard(p, sprite, look.studs[row], rotation=state["rotation"] if look.turned[row] else 0.0, anchor=look.anchor[row])
    return f.rgb


CAMERAS = {
    "caster": lambda s: ms.Camera((3.2, -8.5, 7.2), (0, 16, 3.6), size=SIZE),
    "side": lambda s: ms.Camera((28, s.distance * 0.5, 5.5), (0, s.distance * 0.5, 3.8), size=SIZE),
    "target": lambda s: ms.Camera((12, s.distance - 5, 6), (0, s.distance - 8, 4), size=SIZE),  # beside the boss, in front of its face
}


def skill_video(name, look_c, prefix="fire4"):
    skill = Skill()
    strips = []
    for palette_name, palette in (("day", ms.ARENA_DAY), ("night", ms.ARENA_NIGHT)):
        stage = skill.stage(palette)
        camera = CAMERAS[name](skill)
        base = stage.render(camera)
        look_c.picker = Picker(look_c.rows, True, look_c.hysteresis)
        state, frames = {}, []
        for frame in range(skill.end):
            frames.append(draw_frame(base, camera, skill, look_c, frame, state))
        v.write_mp4(os.path.join(OUT, f"{prefix}_scene_{name}_{palette_name}.mp4"), frames, fps=FPS)
        keys = [4, skill.launch - 1, skill.launch + 1, (skill.launch + skill.hit) // 2, skill.hit, skill.hit + 6, skill.hit + 14, skill.hit + 40]
        strips.append(np.concatenate([frames[k] for k in keys], axis=1))
        if palette_name == "day":
            # every frame from just before the throw to the smoke, cropped to the action: to judge
            # continuity frame by frame (what follows what), not only the key moments
            consecutive = frames[skill.launch - 2: skill.hit + 14]
            h, w = consecutive[0].shape[:2]
            crop = [f_[h // 6: h * 5 // 6] for f_ in consecutive]
            columns = 6
            rows_ = [np.concatenate(crop[i:i + columns] + [np.ones_like(crop[0])] * (columns - len(crop[i:i + columns])), axis=1) for i in range(0, len(crop), columns)]
            sheet = np.concatenate(rows_, axis=0)
            d.write_png(os.path.join(OUT, f"{prefix}_scene_frames_{name}.png"), np.dstack([sheet, np.ones(sheet.shape[:2])]))
    strip = np.concatenate(strips, axis=0)
    d.write_png(os.path.join(OUT, f"{prefix}_scene_strip_{name}.png"), np.dstack([strip, np.ones(strip.shape[:2])]))


def zoom_video(look_c, prefix="fire4"):
    """The caster's eye with a narrow lens that follows the action (the detail at the real angle)."""
    skill = Skill()
    for palette_name, palette in (("day", ms.ARENA_DAY), ("night", ms.ARENA_NIGHT)):
        stage = skill.stage(palette)
        look_c.picker = Picker(look_c.rows, True, look_c.hysteresis)
        state, frames = {}, []
        eye = np.array((3.2, -8.5, 7.2))
        for frame in range(skill.end):
            if frame < skill.launch:
                focus = skill.hand + np.array((0, 0, 0.6))
            elif frame < skill.hit:
                focus = skill.ball(frame)
            else:
                focus = skill.hit_point + np.array((0, -1, 1.5))
            camera = ms.Camera(eye, focus, fov_y=24, size=SIZE)
            base = stage.render(camera, supersample=2)
            frames.append(draw_frame(base, camera, skill, look_c, frame, state))
        v.write_mp4(os.path.join(OUT, f"{prefix}_scene_caster_zoom_{palette_name}.mp4"), frames, fps=FPS)


def compare_flight(name, looks):
    """Every look in the same flight (a longer one: 60 studs), same camera and light, side by side."""
    skill = Skill(distance=60.0)
    size = (400, 225)
    rows = []
    frames_by_palette = []
    for palette in (ms.ARENA_DAY, ms.ARENA_NIGHT):
        stage = skill.stage(palette)
        cam = CAMERAS[name](skill)
        camera = ms.Camera(cam.eye, cam.eye + cam.forward, size=size)
        base = stage.render(camera)
        panels = []
        for look in looks:
            state, frames = {}, []
            if isinstance(look, LookC):
                look.picker = Picker(look.rows, True, 8.0)
            for frame in range(skill.launch, skill.hit):
                if isinstance(look, LookC):
                    frames.append(draw_frame(base, camera, skill, look, frame, state, full=look.full))
                elif isinstance(look, LookGen1):
                    frames.append(_draw_gen1(base.copy(), camera, skill, look, frame, state))
                else:
                    frames.append(_draw_sheet_flight(base.copy(), camera, skill, look, frame, state))
            panels.append(frames)
        frames_by_palette.append([np.concatenate([p[i] for p in panels], axis=1) for i in range(len(panels[0]))])
    video = [np.concatenate([day, night], axis=0) for day, night in zip(*frames_by_palette)]
    still = np.concatenate([video[len(video) // 3], video[2 * len(video) // 3]], axis=0)  # two moments of the pass
    d.write_png(os.path.join(OUT, f"fire4_compare_flight_{name}.png"), np.dstack([still, np.ones(still.shape[:2])]))
    video = video * 4  # loop the pass
    v.write_mp4(os.path.join(OUT, f"fire4_compare_flight_{name}.mp4"), video, fps=FPS)


def compare_phases(look_c, gen1):
    skill = Skill()
    out = []
    for palette in (ms.ARENA_DAY, ms.ARENA_NIGHT):
        stage = skill.stage(palette)
        camera = CAMERAS["caster"](skill)
        base = stage.render(camera)
        look_c.picker = Picker(look_c.rows, True, 8.0)
        state_a, state_b, frames = {}, {}, []
        for frame in range(skill.end):
            a = draw_frame(base, camera, skill, gen1, frame, state_a)
            b = draw_frame(base, camera, skill, look_c, frame, state_b)
            frames.append(np.concatenate([a, b], axis=1))
        out.append(frames)
    video = [np.concatenate([day, night], axis=0) for day, night in zip(*out)]
    v.write_mp4(os.path.join(OUT, "fire4_compare_phases_caster.mp4"), video, fps=FPS)


def main():
    look_c = LookC()
    look_c.full = True
    if "only" in sys.argv:  # -- only <camera>: redo one camera's skill videos
        skill_video(sys.argv[sys.argv.index("only") + 1], look_c)
        return
    for name in ("caster", "side", "target"):
        skill_video(name, look_c)
    zoom_video(look_c)
    gen1 = LookGen1()
    compare_phases(look_c, gen1)
    a = LookSheet("A", {0: (os.path.join(OUT, "fire2_back.png"), (-0.95, 0.95, -0.95, 0.95), False), 90: (os.path.join(OUT, "fire2_side.png"), (-1.25, 1.25, -0.5, 2.0), True)}, 16)
    b = LookSheet("B", {ang: (os.path.join(OUT, f"fire3_flight_a{ang}.png"), (-1.45, 1.45, -1.05, 1.85), True) for ang in ROWS5}, 12)
    c_sprite = LookC()
    c_sprite.full = False
    for name in ("caster", "side"):
        compare_flight(name, [gen1, a, b, c_sprite, look_c])
    print("scene videos written to", OUT)


if __name__ == "__main__":
    main()
