"""Water demonstrator (artistic prototype, NOT an official skill): a water current from the hand to a
target, and a short study of water used for healing. Previews at gameplay scale in the stand-in arena
(lib/mye_scene.py + water_kit.py), several cameras, day and night, as MP4.

Run:  D:\\Apps\\blender.exe --background --python assets/VfxLibrary/prototypes/water/water_demo.py [-- quick]
Writes prototypes/water/out/:
  water1_stream_<day|night>.mp4      current: caster | side / receiver | impact close-up (2x2 grid)
  water1_stream_gameplay.mp4         current from a high, far gameplay camera: day | night
  water1_stream_slow.mp4             impact close-up at 1/3 speed, day | night (to read every drawing)
  water1_heal_<day|night>.mp4        healing study: oblique | side / high | close-up
  water1_heal_gameplay.mp4           healing study, gameplay camera: day | night
  water1_approaches.mp4              the same current as a chain of round translucent particles (top, the
                                     thing to avoid) and as textured strips (bottom); caster | side
  water1_stream_frames_<camera>.png, water1_heal_frames_<camera>.png   consecutive frames (stills)
Timing (seconds) is PROVISIONAL drawing time for the demonstration: Water has no official skill, so
there is no castTime, speed, range or radius from the game. Nothing here defines gameplay.
Mock-up, not Roblox: no bloom, LightInfluence or transparency sorting.
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "lib")))
sys.path.insert(0, HERE)
import mye_draw as d  # noqa: E402
import mye_scene as ms  # noqa: E402
import mye_video as v  # noqa: E402
import water_art as wa  # noqa: E402
import water_kit as wk  # noqa: E402

OUT = os.path.join(HERE, "out")
FPS = 24
QUICK = "quick" in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else False
SIZE = (480, 270) if QUICK else (640, 360)
UP = np.array((0.0, 0.0, 1.0))
GRAVITY = 45.0  # stylised (studs/s^2), as a ParticleEmitter Acceleration would be


def _unit(x):
    x = np.asarray(x, float)
    return x / max(np.linalg.norm(x), 1e-9)


class Art:
    """Every drawing, built once."""

    def __init__(self):
        self.flow = wa.flow_texture()
        self.flow_heal = wa.flow_texture(wa.HEAL)
        self.wave_heal = wa.wave_texture(wa.HEAL)
        self.crown = wa.flipbook(wa.crown_drawing)
        self.crown_heal = wa.flipbook(wa.crown_drawing, pal=wa.HEAL, heal=True)
        self.burst = wa.flipbook(wa.burst_drawing, count=6)
        self.ring = wa.flipbook(wa.ring_drawing)
        self.ring_heal = wa.flipbook(wa.ring_drawing, pal=wa.HEAL, converge=True)
        self.foam = [wa.foam_cluster(seed=s) for s in range(4)]
        self.drop = wa.drop_sprite()
        self.drop_long = wa.drop_sprite(kind="long")
        self.drop_heal = wa.drop_sprite(wa.HEAL)
        # the anti-reference: a soft round neon blob (what the current must NOT become)
        X, Y = d.grid(64)
        r = np.hypot(X, Y)
        blob = np.zeros((64, 64, 4))
        blob[..., :3] = (0.35, 0.65, 1.0)
        blob[..., 3] = np.clip(1 - r, 0, 1) ** 1.5 * 0.55
        self.blob = blob


def play(frames, start, t, rate):
    """The drawing of a one-shot flipbook at time t (None before / after)."""
    if t < start:
        return None
    i = int((t - start) * rate)
    return frames[i] if i < len(frames) else None


CROWN_ANCHOR = (0.5, (1 + 0.80 * 0.92) / 2)  # crown base (y = -0.80 at zoom 0.92) sits on the floor


# ---------------------------------------------------------------- the current (stream) demonstrator


class Stream:
    T_REL = 0.45  # formation ends, the water leaves the hand (provisional)
    T_HIT = 1.10  # the head reaches the target (provisional)
    LAG = 0.32  # how far behind the head the tail is (body length ~ speed x LAG)
    END = 2.55
    K = 30
    HAND = np.array((1.0, 0.7, 3.3))
    IMPACT = np.array((0.0, 15.45, 2.6))
    FLOOR_SPLASH = np.array((0.0, 15.0, 0.0))

    def __init__(self, art):
        self.art = art
        self.ctrl = [self.HAND, self.HAND + np.array((2.6, 4.0, 2.4)), self.IMPACT + np.array((-3.2, -5.0, 1.2)), self.IMPACT]
        rng = np.random.default_rng(7)
        # formation: drops gathering from around the hand
        self.gather = [(self.HAND + _unit(rng.normal(size=3) * (1, 1, 0.6)) * rng.uniform(1.8, 2.8) + (0, 0, -0.6), rng.uniform(0.25, 0.42), rng.uniform(0.16, 0.3), rng.uniform(-2, 2)) for _ in range(10)]
        # drops shed by the head on the way
        self.shed = []
        for _ in range(11):
            ts = rng.uniform(self.T_REL + 0.12, self.T_HIT - 0.04)
            side = _unit(np.cross(self.velocity(ts), UP)) * rng.choice((-1, 1))
            self.shed.append((ts, rng.uniform(-0.3, 0.3, 3), side * rng.uniform(2.5, 5) + UP * rng.uniform(1.5, 4) + self.velocity(ts) * 0.3, rng.uniform(0.16, 0.3)))
        # drops thrown by the impact (mostly in the plane of the hit surface, some back toward the caster)
        self.thrown = []
        for _ in range(16):
            a = rng.uniform(0, 2 * math.pi)
            speed = rng.uniform(5, 11)
            vel = np.array((math.cos(a) * speed, -rng.uniform(1.5, 5), abs(math.sin(a)) * speed * 0.9 + 2))
            self.thrown.append((self.T_HIT + rng.uniform(0.0, 0.12), vel, rng.uniform(0.15, 0.34)))
        self.floor_drops = []
        for _ in range(10):
            a = rng.uniform(0, 2 * math.pi)
            speed = rng.uniform(3, 7)
            self.floor_drops.append((self.T_HIT + 0.33 + rng.uniform(0, 0.12), np.array((math.cos(a) * speed, math.sin(a) * speed * 0.7 - 1.0, rng.uniform(5, 9))), rng.uniform(0.13, 0.26)))

    # -- path of the head
    def head(self, t):
        s = float(np.clip((t - self.T_REL) / (self.T_HIT - self.T_REL), 0, 1))
        s = s ** 1.3  # the water starts heavy and arrives fast
        p = self.ctrl
        return (1 - s) ** 3 * p[0] + 3 * (1 - s) ** 2 * s * p[1] + 3 * (1 - s) * s ** 2 * p[2] + s ** 3 * p[3]

    def velocity(self, t):
        return (self.head(t + 0.01) - self.head(t - 0.01)) / 0.02

    def spine(self, t):
        """Points from the head (k = 0) to the tail: where the head was LAG*s seconds ago. Before the
        release that place is the hand (the current stays tied to it); after the hit it is the impact
        point (the body keeps arriving and drains into the splash)."""
        pts, alive = [], []
        for k in range(self.K):
            s = k / (self.K - 1)
            tau = t - self.LAG * s
            if tau <= self.T_REL:
                pts.append(self.HAND.copy())
                alive.append(1.0 if t < self.T_REL + self.LAG + 0.05 else 0.0)
            elif tau >= self.T_HIT:
                pts.append(self.IMPACT.copy())
                alive.append(0.0)
            else:
                pts.append(self.head(tau))
                alive.append(1.0)
        return np.array(pts), np.array(alive)

    def widths(self, t):
        s = np.linspace(0, 1, self.K)
        w = 0.3 + 1.55 * (1 - s) ** 1.3 + 0.45 * np.exp(-((s - 0.07) / 0.07) ** 2)
        w[0] *= 0.7
        w *= 1 + 0.16 * np.sin(2 * math.pi * (2.2 * s - 3.0 * t))  # swelling pulses travel along it
        return w * float(np.clip((t - self.T_REL) / 0.15, 0.25, 1))

    def elements(self, frame, t, cam):
        """(depth, draw) pairs for this frame, drawn far to near."""
        art, out = self.art, []

        def at(p):
            return cam.project(p)[2]

        # formation: drops gathering into the hand, and the curl winding up around it
        if t < self.T_REL + 0.06:
            for start, arrive, size, swirl in self.gather:
                k = float(np.clip(t / arrive, 0, 1))
                if k >= 1:
                    continue
                e = d.ease_in(k, 2)
                offset = (start - self.HAND) * (1 - e)
                c, s_ = math.cos(swirl * e), math.sin(swirl * e)
                offset = np.array((offset[0] * c - offset[1] * s_, offset[0] * s_ + offset[1] * c, offset[2]))
                pos = self.HAND + offset
                out.append((at(pos), lambda f, pos=pos, size=size, k=k: f.billboard(pos, art.drop, size * (1 - 0.5 * k))))
            grow = float(np.clip(t / self.T_REL, 0, 1))
            if grow > 0.05:
                span = 0.6 * math.pi + 1.4 * math.pi * grow
                rr = 0.75 - 0.25 * grow
                fwd = _unit(self.ctrl[1] - self.HAND)
                n1 = _unit(np.cross(fwd, UP))
                n2 = np.cross(n1, fwd)
                angles = np.linspace(0, span, 16) + 9.0 * t
                pts = np.array([self.HAND + (n1 * math.cos(a) + n2 * math.sin(a)) * rr * (1 - 0.3 * i / 15) for i, a in enumerate(angles)])
                w = np.linspace(0.15 + 0.5 * grow, 0.08, 16)
                fade = 1.0 if t < self.T_REL else max(0.0, 1 - (t - self.T_REL) / 0.06)
                us = np.linspace(0, span * rr / 5.0, 16) + 1.2 * t
                out.append((at(self.HAND), lambda f, pts=pts, w=w, us=us, fade=fade: wk.strip(f, *wk.facing_edges(cam, pts, w), us, art.flow, alpha=np.full(16, fade))))
                foam = art.foam[int(t * 12) % 4]
                out.append((at(self.HAND) - 0.1, lambda f, foam=foam, g=grow: f.billboard(self.HAND + (0, 0, 0.05), foam, 0.35 + 0.5 * g)))
        # the current
        if self.T_REL < t < self.T_HIT + self.LAG + 0.05:
            pts, alive = self.spine(t)
            w = self.widths(t)
            s = np.linspace(0, 1, self.K)
            alpha = alive * np.clip((1 - s) / 0.22, 0, 1)
            # merge points that collapsed on the hand or the impact (zero-length segments)
            seg = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
            us = seg / 6.0 + 1.2 * t  # TextureLength 6 studs, streaks running toward the head
            tang = wk.tangents(pts)
            n1 = np.array([_unit(UP - (UP @ tv) * tv) for tv in tang])
            n2 = np.cross(tang, n1)
            phi = 2 * math.pi * 1.6 * s - 7.0 * t
            film_pts = pts + (n1 * np.cos(phi)[:, None] + n2 * np.sin(phi)[:, None]) * (0.36 * w)[:, None]
            towards = np.array([(cam.eye - p) / max(np.linalg.norm(cam.eye - p), 1e-6) for p in pts])
            front = ((n1 * np.cos(phi)[:, None] + n2 * np.sin(phi)[:, None]) * towards).sum(axis=1) > 0
            film_alpha = alpha * 0.62
            mid = pts[min(4, self.K - 1)]
            depth = at(mid)
            out.append((depth + 0.02, lambda f, a=film_alpha * (~front), fp=film_pts, w=w, us=us: wk.strip(f, *wk.facing_edges(cam, fp, w * 0.55), us * 1.3, art.flow, alpha=a, v_range=(0.0, 0.5))))
            out.append((depth, lambda f, pts=pts, w=w, us=us, alpha=alpha: wk.strip(f, *wk.facing_edges(cam, pts, w), us, art.flow, alpha=alpha)))
            out.append((depth - 0.02, lambda f, a=film_alpha * front, fp=film_pts, w=w, us=us: wk.strip(f, *wk.facing_edges(cam, fp, w * 0.55), us * 1.3, art.flow, alpha=a, v_range=(0.0, 0.5))))
            if t < self.T_HIT:
                head = self.head(t)
                fwd = _unit(self.velocity(t))
                n1h = _unit(UP - (UP @ fwd) * fwd)
                n2h = np.cross(fwd, n1h)
                spin = 6.0 * t
                nrm = n1h * math.cos(spin) + n2h * math.sin(spin)
                a = np.linspace(0, 1.45 * math.pi, 14)
                rad = 0.85 * (1 - 0.4 * a / a[-1]) * float(np.clip((t - self.T_REL) / 0.2, 0.3, 1))
                lip = np.array([head - fwd * 0.45 + fwd * (r * math.sin(x)) + nrm * (r * (1 - math.cos(x))) for x, r in zip(a, rad)])
                lw = np.linspace(0.6, 0.12, 14) * float(np.clip((t - self.T_REL) / 0.2, 0.3, 1))
                out.append((at(head) - 0.03, lambda f, lip=lip, lw=lw: wk.strip(f, *wk.facing_edges(cam, lip, lw), np.linspace(0, 0.5, 14) + 1.5 * t, art.flow, alpha=np.linspace(1, 0.6, 14))))
                foam = art.foam[int(t * 12) % 4]
                foam2 = art.foam[(int(t * 12) + 2) % 4]
                out.append((at(head + fwd * 0.5) - 0.05, lambda f, p=head + fwd * 0.5 + nrm * 0.25, foam=foam: f.billboard(p, foam, 1.05)))
                out.append((at(lip[-1]) - 0.05, lambda f, p=lip[-1], foam=foam2: f.billboard(p, foam, 0.6)))
        # drops shed on the way
        for ts, jitter, vel, size in self.shed:
            age = t - ts
            if 0 <= age < 0.65:
                pos = wk.ballistic(self.head(ts) + jitter, vel, age, GRAVITY)
                if pos[2] > 0.05:
                    self._drop(out, cam, pos, vel - UP * GRAVITY * age, size * (1 - 0.3 * age), at)
        # impact
        if t >= self.T_HIT:
            age = t - self.T_HIT
            spr = play(art.burst, self.T_HIT, t, 14)
            if spr is not None:
                pos = self.IMPACT + np.array((0, -0.35, 0))
                out.append((at(pos) - 0.3, lambda f, spr=spr, pos=pos: f.billboard(pos, spr, 3.8)))
            # the water that hit runs down the front of the target as a falling sheet
            if age < 0.75:
                top = 2.6 - 0.5 * 40 * max(age - 0.22, 0) ** 2
                bottom = 2.6 - 0.5 * 40 * age ** 2
                if top > 0.05 and age > 0.04:
                    zs = np.linspace(max(top, 0.02), max(bottom, 0.02), 10)
                    pts = np.array([(0.0, 15.2 - 0.25 * (2.6 - z) / 2.6, z) for z in zs])
                    w = np.linspace(1.5, 0.9, 10) * (1 - 0.4 * age)
                    us = (2.6 - zs) / 4.0 - 3.0 * t
                    out.append((at(pts[-1]) - 0.1, lambda f, pts=pts, w=w, us=us: wk.strip(f, *wk.facing_edges(cam, pts, w), us, art.flow, alpha=np.full(len(pts), 0.95))))
            spr = play(art.crown, self.T_HIT + 0.3, t, 12)
            if spr is not None:
                out.append((at(self.FLOOR_SPLASH) - 0.2, lambda f, spr=spr: f.billboard(self.FLOOR_SPLASH, spr, 5.0, anchor=CROWN_ANCHOR)))
            spr = play(art.ring, self.T_HIT + 0.3, t, 10)
            if spr is not None:
                out.append((1e6, lambda f, spr=spr: wk.decal(f, self.FLOOR_SPLASH + (0, -0.6, 0), 8.0, spr, rotation=0.4)))
            for t0, vel, size in self.thrown:
                age2 = t - t0
                if 0 <= age2 < 0.9:
                    pos = wk.ballistic(self.IMPACT + (0, -0.4, 0), vel, age2, GRAVITY)
                    if pos[2] > 0.05:
                        self._drop(out, cam, pos, vel - UP * GRAVITY * age2, size, at)
            for t0, vel, size in self.floor_drops:
                age2 = t - t0
                if 0 <= age2 < 0.7:
                    pos = wk.ballistic(self.FLOOR_SPLASH + (0, -0.4, 0.3), vel, age2, GRAVITY)
                    if pos[2] > 0.05:
                        self._drop(out, cam, pos, vel - UP * GRAVITY * age2, size, at)
        return out

    def _drop(self, out, cam, pos, vel, size, at):
        speed = np.linalg.norm(vel)
        if speed > 7:
            rot = wk.screen_angle(cam, pos, vel)
            out.append((at(pos), lambda f, pos=pos, rot=rot, size=size: f.billboard(pos, self.art.drop_long, size * 1.7, rotation=rot)))
        else:
            out.append((at(pos), lambda f, pos=pos, size=size: f.billboard(pos, self.art.drop, size)))

    def naive(self, frame, t, cam):
        """The anti-reference: the same path as a chain of round soft blue particles."""
        out = []
        if self.T_REL < t < self.T_HIT + 0.1:
            pts, alive = self.spine(t)
            w = self.widths(t)
            for p, a, ww in zip(pts, alive, w):
                if a > 0:
                    out.append((cam.project(p)[2], lambda f, p=p, ww=ww: f.billboard(p, self.art.blob, ww * 1.8, additive=0.6)))
        if self.T_HIT <= t < self.T_HIT + 0.6:
            age = t - self.T_HIT
            for t0, vel, size in self.thrown:
                pos = wk.ballistic(self.IMPACT, vel, age, GRAVITY)
                if pos[2] > 0:
                    out.append((cam.project(pos)[2], lambda f, pos=pos: f.billboard(pos, self.art.blob, 0.9, additive=0.6)))
        return out


def stream_stage(palette):
    stage = ms.Stage(palette)
    stage.add_box((-0.9, -0.5, 0), (0.9, 0.5, 5.0))  # the caster
    stage.add_box((-1.2, 15.5, 0), (1.2, 16.7, 5.4), kind="target")  # the target
    return stage


STREAM_CAMERAS = {
    "caster": ((2.4, -6.5, 6.8), (0.0, 8.0, 2.4)),
    "side": ((17.0, 8.0, 4.5), (0.0, 8.0, 2.4)),
    "receiver": ((2.8, 21.5, 6.4), (0.0, 5.0, 2.4)),
    "close": ((6.5, 9.5, 3.6), (0.0, 14.6, 2.0)),
    "gameplay": ((9.0, -14.0, 16.0), (0.0, 8.0, 1.5)),
}


# ---------------------------------------------------------------- healing study


class Heal:
    """Water used for healing: a low wave ring that closes in on the ally while circling (current and
    spiral), meets at the feet, climbs around the body in two slow spirals, opens a bloom above the head
    and lets light beads rise. Same water grammar, told apart by direction (converging, rising), pace
    (slower) and value (lighter). No numbers of the game: Healing Wave has none yet."""
    END = 2.6
    ALLY = np.array((0.0, 0.0, 0.0))

    def __init__(self, art):
        self.art = art
        rng = np.random.default_rng(11)
        self.rise = []
        for _ in range(14):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(0.6, 1.4)
            self.rise.append((rng.uniform(1.0, 1.9), np.array((r * math.cos(a), r * math.sin(a), rng.uniform(0.6, 3.8))), rng.uniform(2.0, 3.6), rng.uniform(0.12, 0.22)))
        for _ in range(10):  # beads released by the open top of the spirals
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(1.6, 2.3)
            self.rise.append((rng.uniform(1.4, 2.0), np.array((r * math.cos(a), r * math.sin(a), rng.uniform(5.2, 5.8))), rng.uniform(1.5, 2.6), rng.uniform(0.14, 0.26)))

    def elements(self, frame, t, cam):
        art, out = self.art, []

        def at(p):
            return cam.project(p)[2]

        spr = play(art.ring_heal, 0.0, t, 9)
        if spr is not None:
            out.append((1e6, lambda f, spr=spr: wk.decal(f, self.ALLY, 12.5, spr, opacity=0.9)))
        # the converging wave wall
        if 0.1 < t < 1.02:
            k = float(np.clip((t - 0.1) / 0.85, 0, 1))
            radius = 5.6 - 4.7 * (k * k * (3 - 2 * k))
            height = 1.5 * math.sin(math.pi * min(k * 1.15, 1.0)) ** 0.8 + 0.25
            fade = min(1.0, (t - 0.1) / 0.12) * (1.0 if t < 0.9 else max(0.0, (1.02 - t) / 0.12))
            angles = np.linspace(0, 2 * math.pi, 49)
            ring = np.array([(radius * math.cos(a), radius * math.sin(a), 0.0) for a in angles])
            heights = height * (1 + 0.12 * np.sin(3 * angles + 4 * t))
            floor_pts, top_pts = wk.fixed_edges(ring, heights, UP, centred=False)
            us = angles / (2 * math.pi) * 3 + 0.5 * t  # the ring circles while it closes in: a spiral current
            out.append((at(self.ALLY) + 0.5, lambda f, a=top_pts, b=floor_pts, us=us, fade=fade: wk.strip(f, a, b, us, art.wave_heal, alpha=np.full(len(us), 0.95 * fade))))
        spr = play(art.crown_heal, 0.9, t, 12)
        if spr is not None and t < 1.35:
            out.append((at(self.ALLY) - 0.6, lambda f, spr=spr: f.billboard(self.ALLY + (0, -0.3, 0), spr, 3.0, anchor=CROWN_ANCHOR)))
        # two spirals climbing around the body
        if 0.92 < t < 2.4:
            top = 5.8 * d.ease_out(float(np.clip((t - 0.92) / 0.5, 0, 1)), 2)
            bottom = 5.8 * d.ease_in(float(np.clip((t - 1.65) / 0.7, 0, 1)), 2)
            if top - bottom > 0.1:
                for phase in (0.0, math.pi):
                    zs = np.linspace(bottom, top, 26)
                    ang = phase + 2 * math.pi * 0.9 * zs / 5.8 + 3.6 * t
                    top_open = np.clip((zs / 5.8 - 0.72) / 0.28, 0, 1)
                    rad = 1.25 + 1.1 * top_open ** 1.5  # the spirals open at the top like a fountain, not a crown
                    pts = np.stack([rad * np.cos(ang), rad * np.sin(ang), zs], axis=1)
                    w = 0.7 * (1 - 0.5 * (zs - bottom) / max(top - bottom, 1e-6)) + 0.1
                    seg = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
                    us = seg / 5.0 - 1.0 * t
                    alpha = np.clip((zs - bottom) / 0.6, 0, 1) * 0.9
                    behind = (pts[:, 1] > 0).mean() > 0.5
                    mid = pts[len(pts) // 2]
                    out.append((at(mid), lambda f, pts=pts, w=w, us=us, alpha=alpha: wk.strip(f, *wk.facing_edges(cam, pts, w), us, art.flow_heal, alpha=alpha)))
        for t0, p0, speed, size in self.rise:
            age = t - t0
            if 0 <= age < 0.95:
                pos = p0 + UP * (speed * (1 - math.exp(-2.2 * age)) / 2.2)
                fade = min(1.0, age / 0.1) * min(1.0, (0.95 - age) / 0.3)
                out.append((at(pos), lambda f, pos=pos, size=size, fade=fade: f.billboard(pos, art.drop_heal, size, opacity=fade)))
        return out


def heal_stage(palette):
    stage = ms.Stage(palette)
    stage.add_box((-0.9, -0.5, 0), (0.9, 0.5, 5.0), kind="box")  # the ally
    return stage


HEAL_CAMERAS = {
    "oblique": ((3.0, -11.0, 7.5), (0.0, 0.0, 2.2)),
    "side": ((11.5, 2.0, 3.4), (0.0, 0.0, 2.4)),
    "high": ((0.8, -6.5, 13.5), (0.0, 0.0, 1.0)),
    "close": ((2.6, -6.0, 3.2), (0.0, 0.0, 2.8)),
    "gameplay": ((9.0, -16.0, 14.0), (0.0, 0.0, 1.5)),
}


# ---------------------------------------------------------------- rendering


def render(demo, stage_fn, cameras, palette, times, extra=None):
    """frames[camera] = list of float RGB images."""
    frames = {}
    stage = stage_fn(palette)
    for name, (eye, target) in cameras.items():
        cam = ms.Camera(eye, target, size=SIZE)
        base = stage.render(cam)
        seq = []
        for t in times:
            frame = base.copy()
            elements = (extra or demo.elements)(frame, t, cam)
            for _, draw in sorted(elements, key=lambda e: -e[0]):
                draw(frame)
            seq.append(frame.rgb)
        frames[name] = seq
        print("rendered", type(demo).__name__, name, palette is ms.ARENA_NIGHT and "night" or "day", len(seq))
    return frames


def grid(panels, columns):
    rows = -(-len(panels) // columns)
    h, w = panels[0].shape[:2]
    out = np.zeros((rows * h + (rows - 1) * 4, columns * w + (columns - 1) * 4, 3))
    for i, p in enumerate(panels):
        r, c = divmod(i, columns)
        out[r * (h + 4):r * (h + 4) + h, c * (w + 4):c * (w + 4) + w] = p
    return out


def video(path, sequences, columns, hold_end=10):
    n = len(sequences[0])
    frames = [grid([s[i] for s in sequences], columns) for i in range(n)]
    frames += [frames[-1]] * hold_end
    v.write_mp4(path, frames, fps=FPS)
    print("wrote", os.path.basename(path), len(frames))


def strip_png(path, seq, start, count=12, step=1, cell=320):
    picks = [seq[min(start + i * step, len(seq) - 1)] for i in range(count)]
    small = [d.resize(np.dstack([p, np.ones(p.shape[:2])]), cell, int(cell * p.shape[0] / p.shape[1])) for p in picks]
    sheet = d.sheet(small, 6)
    d.write_png(path, sheet)
    print("wrote", os.path.basename(path))


def stills(art):
    """Quick check: key moments of both demos on one board each (day), no video."""
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    palette = ms.ARENA_NIGHT if "night" in args else ms.ARENA_DAY
    for demo, stage_fn, cams, moments, name in (
            (Stream(art), stream_stage, STREAM_CAMERAS, (0.25, 0.6, 0.85, 1.05, 1.2, 1.45, 1.8, 2.2), "stream"),
            (Heal(art), heal_stage, HEAL_CAMERAS, (0.3, 0.7, 0.98, 1.2, 1.5, 1.8, 2.1, 2.4), "heal")):
        frames = render(demo, stage_fn, {k: cams[k] for k in list(cams)[:4]}, palette, moments)
        rows = [grid(frames[k], 8) for k in list(cams)[:4]]
        d.write_png(os.path.join(OUT, f"water1_stills_{name}.png"), np.dstack([grid(rows, 1), np.ones(grid(rows, 1).shape[:2])]))
        print("wrote stills", name)


def main():
    os.makedirs(OUT, exist_ok=True)
    art = Art()
    if "--" in sys.argv and "stills" in sys.argv[sys.argv.index("--") + 1:]:
        stills(art)
        return
    stream = Stream(art)
    times = np.arange(0, Stream.END, 1 / FPS)
    four = ["caster", "side", "receiver", "close"]
    for label, palette in (("day", ms.ARENA_DAY), ("night", ms.ARENA_NIGHT)):
        frames = render(stream, stream_stage, STREAM_CAMERAS, palette, times)
        video(os.path.join(OUT, f"water1_stream_{label}.mp4"), [frames[c] for c in four], 2)
        if label == "day":
            day_frames = frames
            for c in ("caster", "side", "close"):
                strip_png(os.path.join(OUT, f"water1_stream_frames_{c}.png"), frames[c], start=int(0.2 * FPS), count=24, step=2)
        else:
            video(os.path.join(OUT, "water1_stream_gameplay.mp4"), [day_frames["gameplay"], frames["gameplay"]], 2)
            night_close = frames["close"]
    # slow close-up: every third frame repeated (1/3 speed) from just before the hit
    slow_t = np.arange(Stream.T_HIT - 0.25, Stream.END, 1 / FPS / 3)
    slow = {}
    for label, palette in (("day", ms.ARENA_DAY), ("night", ms.ARENA_NIGHT)):
        slow[label] = render(stream, stream_stage, {"close": STREAM_CAMERAS["close"]}, palette, slow_t)["close"]
    video(os.path.join(OUT, "water1_stream_slow.mp4"), [slow["day"], slow["night"]], 2)
    # approaches: naive particles against textured strips
    cams = {k: STREAM_CAMERAS[k] for k in ("caster", "side")}
    naive = render(stream, stream_stage, cams, ms.ARENA_DAY, times, extra=stream.naive)
    video(os.path.join(OUT, "water1_approaches.mp4"), [naive["caster"], naive["side"], day_frames["caster"], day_frames["side"]], 2)
    # healing study
    heal = Heal(art)
    times = np.arange(0, Heal.END, 1 / FPS)
    four = ["oblique", "side", "high", "close"]
    for label, palette in (("day", ms.ARENA_DAY), ("night", ms.ARENA_NIGHT)):
        frames = render(heal, heal_stage, HEAL_CAMERAS, palette, times)
        video(os.path.join(OUT, f"water1_heal_{label}.mp4"), [frames[c] for c in four], 2)
        if label == "day":
            heal_day = frames
            for c in ("oblique", "side"):
                strip_png(os.path.join(OUT, f"water1_heal_frames_{c}.png"), frames[c], start=0, count=24, step=2)
        else:
            video(os.path.join(OUT, "water1_heal_gameplay.mp4"), [heal_day["gameplay"], frames["gameplay"]], 2)


main()
