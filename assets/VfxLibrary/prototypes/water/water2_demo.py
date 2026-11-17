"""Water demonstrator, iteration 2 (artistic study, NOT an official skill, NOT power levels).

Three currents made with the same technique (A fine and concentrated, B voluminous, C wide like a wave) and
two healing proposals (H1 soft and see-through, H2 enveloping), compared side by side with the same camera,
lighting and scale. Iteration 1 (water_demo.py, water_art.py) is kept as it was; this script reuses its
mock-up (lib/mye_scene.py + water_kit.py) and the parts the owner approved: the continuous current tied to
the hand, the volumous head, the tail that thins progressively, the curled lip at the head.

Run:  D:\\Apps\\blender.exe --background --python assets/VfxLibrary/prototypes/water/water2_demo.py [-- <job> ...]
jobs: stills (quick boards, no video) | gameplay | views | impact | heal  (default: all four videos)
Writes prototypes/water/out/water2_*.mp4 and water2_frames_*.png (list in README.md).
Timing is PROVISIONAL drawing time (no castTime, speed, range or radius of the game). Mock-up, not Roblox.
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
import water2_art as w2  # noqa: E402

OUT = os.path.join(HERE, "out")
FPS = 24
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SIZE = (480, 270)
UP = np.array((0.0, 0.0, 1.0))
GRAVITY = 45.0
FAN_ANCHOR = (0.5, (1 + 0.82 * 0.92) / 2)  # base line of fan_drawing (y = -0.82 at zoom 0.92)


def _unit(x):
    x = np.asarray(x, float)
    return x / max(np.linalg.norm(x), 1e-9)


def play(frames, start, t, rate):
    if t < start:
        return None
    i = int((t - start) * rate)
    return frames[i] if i < len(frames) else None


# ---------------------------------------------------------------- the three currents

VARIANTS = {
    # W = strip width at the head (studs); scale = size of everything the impact throws
    "A": dict(W=1.25, lag=0.26, heavy=0.6, strands=2, seed=8, scale=0.65, tongues=4, low=False, crest=False),
    "B": dict(W=2.3, lag=0.32, heavy=1.0, strands=3, seed=3, scale=1.0, tongues=6, low=False, crest=False),
    "C": dict(W=3.4, lag=0.40, heavy=1.25, strands=4, seed=5, scale=1.45, tongues=8, low=True, crest=True),
}


class Art:
    def __init__(self):
        self.film = w2.heal_texture(pal=dict(w2.WATER2, glint=w2.WATER2["rim"]), presence=0.6, seed=21)
        self.lip = wa.flow_texture(w2.WATER2)
        self.crest = w2.crest_texture()
        self.tongue = [w2.tongue_texture(stage=s, seed=7) for s in range(3)]
        self.tongue2 = [w2.tongue_texture(stage=s, seed=13) for s in range(3)]
        self.fans = [[w2.fan_drawing(p, seed=s, lean=0.0) for p in np.linspace(0.04, 0.98, 12)] for s in (1, 3)]
        self.floor_fan = [w2.fan_drawing(p, seed=4, lean=0.3) for p in np.linspace(0.04, 0.98, 12)]
        self.puddle = [w2.puddle_drawing(p, seed=2) for p in np.linspace(0.03, 0.98, 14)]
        self.foam = [w2.foam_sprite(seed=s) for s in range(3)]
        self.moving = [w2.drop2_sprite(kind="moving", seed=s) for s in range(2)]
        self.falling = [w2.drop2_sprite(kind="falling", seed=s) for s in range(2)]
        self.piece = [w2.drop2_sprite(kind="film", seed=s) for s in range(2)]
        self.body = {}
        for name, p in VARIANTS.items():
            self.body[name] = [w2.body_texture(phase=k, seed=p["seed"], heavy=p["heavy"], strands=p["strands"]) for k in range(4)]
        # healing
        self.heal_soft = [w2.heal_texture(phase=k, presence=0.8, seed=11) for k in range(4)]
        self.heal_full = [w2.heal_texture(phase=k, presence=1.3, seed=12) for k in range(4)]
        self.heal_puddle = [w2.puddle_drawing(p, pal=w2.HEAL2, seed=6) for p in np.linspace(0.03, 0.98, 14)]
        self.heal_drop = w2.drop2_sprite(w2.HEAL2, kind="falling", seed=3)
        self.heal_foam = w2.foam_sprite(w2.HEAL2, seed=5)


def drop(out, art, cam, pos, vel, size, at, kind=0):
    """A liquid piece turned along its motion while fast (stretched), rounder as it slows and falls."""
    speed = np.linalg.norm(vel)
    if kind == 2:
        rot = wk.screen_angle(cam, pos, vel)
        out.append((at(pos), lambda f, s=art.piece[kind % 2], pos=pos, rot=rot: f.billboard(pos, s, size * 1.8, rotation=rot)))
    elif speed > 8:
        rot = wk.screen_angle(cam, pos, vel)
        stretch = 1.4 + min(speed / 20, 1.0)
        out.append((at(pos), lambda f, s=art.moving[kind % 2], pos=pos, rot=rot: f.billboard(pos, s, size * stretch, rotation=rot)))
    else:
        out.append((at(pos), lambda f, s=art.falling[kind % 2], pos=pos: f.billboard(pos, s, size)))


class Stream:
    T_REL = 0.45
    T_HIT = 1.10
    END = 2.75
    K = 34

    def __init__(self, art, name):
        self.art, self.name = art, name
        p = self.p = VARIANTS[name]
        self.W, self.LAG, self.S = p["W"], p["lag"], p["scale"]
        self.HAND = np.array((1.0, 0.7, 3.3 if not p["low"] else 2.6))
        self.IMPACT = np.array((0.0, 15.45, 2.6 if not p["low"] else 1.9))
        rise = np.array((2.6, 4.0, 2.4 if not p["low"] else 0.8))
        self.ctrl = [self.HAND, self.HAND + rise, self.IMPACT + np.array((-3.2, -5.0, 1.2 if not p["low"] else 0.5)), self.IMPACT]
        self.normal = np.array((0.0, -1.0, 0.0))  # the target face looks back at the caster
        v_in = self.velocity(self.T_HIT - 0.02)
        tang = v_in - (v_in @ self.normal) * self.normal
        self.bias = _unit(tang)  # the flow keeps going this way along the surface
        self.v_in = v_in
        rng = np.random.default_rng(17 + ord(name))
        self.gather = [(self.HAND + _unit(rng.normal(size=3) * (1, 1, 0.6)) * rng.uniform(1.8, 2.8) + (0, 0, -0.6), rng.uniform(0.25, 0.42), rng.uniform(0.18, 0.3), rng.uniform(-2, 2)) for _ in range(8)]
        self.shed = []
        for _ in range(int(6 + 5 * self.S)):
            ts = rng.uniform(self.T_REL + 0.12, self.T_HIT - 0.04)
            side = _unit(np.cross(self.velocity(ts), UP)) * rng.choice((-1, 1))
            self.shed.append((ts, rng.uniform(-0.3, 0.3, 3) * self.S, side * rng.uniform(2.5, 5) + UP * rng.uniform(1.5, 4) + self.velocity(ts) * 0.3, rng.uniform(0.18, 0.32) * (0.6 + 0.4 * self.S), int(rng.integers(3))))
        # sheets thrown along the surface: uneven angles, more and longer ones along the flow
        e1 = _unit(np.cross(self.normal, UP))  # horizontal on the face
        self.tongues = []
        b_ang = math.atan2(self.bias @ UP, self.bias @ e1)
        for i in range(p["tongues"]):
            # not a star: most sheets go on along the flow (a fan of about +-70 degrees around it), one or
            # two go back against it, short; their roots are spread over the contact patch, not one point
            back = i == p["tongues"] - 1
            a = b_ang + (math.pi + rng.normal(0, 0.4) if back else rng.normal(0, 0.75))
            direction = _unit(math.cos(a) * e1 + math.sin(a) * UP)
            along = max(0.0, direction @ self.bias)
            length = (1.2 + 2.4 * along + rng.uniform(-0.2, 0.5)) * self.S * (0.6 if back else 1.0)
            root = direction * rng.uniform(0.05, 0.35) * self.S + e1 * rng.uniform(-0.2, 0.2) * self.S
            self.tongues.append((direction, length, rng.uniform(0.6, 1.3) * self.S, rng.uniform(0.0, 0.05), i % 2, rng.uniform(0.3, 0.42), root))
        # torn pieces and drops thrown out of the impact, along the reflected flow, of very different sizes
        reflected = v_in - 2 * (v_in @ self.normal) * self.normal
        self.thrown = []
        for _ in range(int(9 + 9 * self.S)):
            vel = _unit(reflected) * rng.uniform(4, 9) + self.bias * rng.uniform(1, 6) + rng.normal(size=3) * 3.0 + UP * rng.uniform(2, 6)
            self.thrown.append((self.T_HIT + rng.uniform(0.04, 0.3), vel, rng.uniform(0.14, 0.36) * (0.6 + 0.4 * self.S), int(rng.integers(3))))
        # water that runs down the face (2-3 runs at different speeds) and reaches the floor
        self.runs = []
        for i in range(2 if self.S < 1.2 else 3):
            self.runs.append((rng.uniform(-0.7, 0.7) * self.S + self.bias[0] * 0.6 * self.S, rng.uniform(26, 40), rng.uniform(0.38, 0.5), rng.uniform(0.0, 0.08), rng.uniform(0.4, 0.6)))
        self.FOOT = np.array((self.IMPACT[0] + self.bias[0] * 0.5 * self.S, 15.0, 0.0))
        z0 = self.IMPACT[2]
        g_fast = max(r[1] for r in self.runs)
        self.T_FLOOR = self.T_HIT + min(r[3] for r in self.runs) + math.sqrt(2 * z0 / g_fast) + 0.06
        self.floor_drops = []
        for _ in range(int(5 + 5 * self.S)):
            a = rng.uniform(0, 2 * math.pi)
            speed = rng.uniform(3, 7)
            self.floor_drops.append((self.T_FLOOR + rng.uniform(0, 0.15), np.array((math.cos(a) * speed, -abs(math.sin(a)) * speed, rng.uniform(5, 9))), rng.uniform(0.12, 0.26) * (0.6 + 0.4 * self.S), int(rng.integers(3))))

    def head(self, t):
        s = float(np.clip((t - self.T_REL) / (self.T_HIT - self.T_REL), 0, 1)) ** 1.3
        p = self.ctrl
        return (1 - s) ** 3 * p[0] + 3 * (1 - s) ** 2 * s * p[1] + 3 * (1 - s) * s ** 2 * p[2] + s ** 3 * p[3]

    def velocity(self, t):
        return (self.head(t + 0.01) - self.head(t - 0.01)) / 0.02

    def spine(self, t):
        """Head (k = 0) to tail: where the head was LAG*s ago (tied to the hand before the release, drained
        into the impact after the hit), then bent by a wave that runs down the body (more at the tail)."""
        pts, alive, free = [], [], []
        for k in range(self.K):
            s = k / (self.K - 1)
            tau = t - self.LAG * s
            if tau <= self.T_REL:
                pts.append(self.HAND.copy())
                alive.append(1.0 if t < self.T_REL + self.LAG + 0.05 else 0.0)
                free.append(0.0)
            elif tau >= self.T_HIT:
                pts.append(self.IMPACT.copy())
                alive.append(0.0)
                free.append(0.0)
            else:
                pts.append(self.head(tau))
                alive.append(1.0)
                free.append(min(1.0, (tau - self.T_REL) / 0.12, (self.T_HIT - tau) / 0.12))
        pts, alive, free = np.array(pts), np.array(alive), np.array(free)
        s = np.linspace(0, 1, self.K)
        tang = wk.tangents(pts)
        n1 = np.array([_unit(UP - (UP @ tv) * tv) for tv in tang])
        n2 = np.cross(tang, n1)
        sway = self.W * (0.22 * np.sin(2 * math.pi * (1.3 * s - 2.4 * t)) * s ** 0.8)
        heave = self.W * (0.12 * np.sin(2 * math.pi * (0.9 * s - 1.9 * t) + 1.0) * s)
        pts = pts + (n2 * sway[:, None] + n1 * heave[:, None]) * free[:, None]
        return pts, alive

    def widths(self, t):
        s = np.linspace(0, 1, self.K)
        bulb = 1 + 0.16 * math.sin(2 * math.pi * 2.3 * t)  # the head breathes: compress (wide) / stretch (narrow)
        w = self.W * (1.0 - 0.3 * s) * (1 + 0.10 * np.sin(2 * math.pi * (2.2 * s - 3.0 * t)))
        w *= 1 + (bulb - 1) * np.exp(-(s / 0.15) ** 2)
        return w * float(np.clip((t - self.T_REL) / 0.15, 0.3, 1)), bulb

    def us(self, t, bulb):
        """Stretch mapping (Trail TextureMode Stretch: the image spans head to tail). When the head swells, it
        takes a shorter part of the length (compressed); when it narrows, a longer one (stretched); faster
        means more stretched."""
        s = np.linspace(0, 1, self.K)
        speed = np.linalg.norm(self.velocity(min(t, self.T_HIT - 0.01))) / 40.0
        g = 1.0 - 1.6 * (bulb - 1) + 0.2 * min(speed, 1.0)
        return s ** g

    def elements(self, frame, t, cam):
        art, out, W = self.art, [], self.W

        def at(p):
            return cam.project(p)[2]

        body = art.body[self.name][int(t * 12) % 4]
        # formation: drops gathering, the water winding up around the hand
        if t < self.T_REL + 0.06:
            for start, arrive, size, swirl in self.gather:
                k = float(np.clip(t / arrive, 0, 1))
                if k >= 1:
                    continue
                e = d.ease_in(k, 2)
                off = (start - self.HAND) * (1 - e)
                c, s_ = math.cos(swirl * e), math.sin(swirl * e)
                pos = self.HAND + np.array((off[0] * c - off[1] * s_, off[0] * s_ + off[1] * c, off[2]))
                out.append((at(pos), lambda f, pos=pos, size=size, k=k: f.billboard(pos, art.falling[0], size * (1 - 0.4 * k))))
            grow = float(np.clip(t / self.T_REL, 0, 1))
            if grow > 0.05:
                span = 0.6 * math.pi + 1.4 * math.pi * grow
                rr = (0.45 + 0.3 * W / 2.3) * (1 - 0.3 * grow)
                fwd = _unit(self.ctrl[1] - self.HAND)
                n1 = _unit(np.cross(fwd, UP))
                n2 = np.cross(n1, fwd)
                angles = np.linspace(0, span, 16) + 9.0 * t
                pts = np.array([self.HAND + (n1 * math.cos(a) + n2 * math.sin(a)) * rr * (1 - 0.3 * i / 15) * (1 + 0.15 * math.sin(3 * a)) for i, a in enumerate(angles)])
                w = np.linspace(0.15 + 0.5 * grow, 0.08, 16) * (W / 2.3) ** 0.6
                fade = 1.0 if t < self.T_REL else max(0.0, 1 - (t - self.T_REL) / 0.06)
                out.append((at(self.HAND), lambda f, pts=pts, w=w, fade=fade: wk.strip(f, *wk.facing_edges(cam, pts, w), np.linspace(0, 0.4, 16) + 1.2 * t, art.lip, alpha=np.full(16, fade))))
        # the current
        if self.T_REL < t < self.T_HIT + self.LAG + 0.05:
            pts, alive = self.spine(t)
            w, bulb = self.widths(t)
            us = self.us(t, bulb)
            alpha = alive
            mid = pts[min(5, self.K - 1)]
            depth = at(mid)
            s = np.linspace(0, 1, self.K)
            tang = wk.tangents(pts)
            n1 = np.array([_unit(UP - (UP @ tv) * tv) for tv in tang])
            n2 = np.cross(tang, n1)
            # a thin film ribbon wound around the body, irregular turns (turns/s >= 0.5 / Lifetime, Fireball)
            phi = 2 * math.pi * 1.1 * s - 6.5 * t + 0.8 * np.sin(2 * math.pi * (0.6 * s - 1.1 * t))
            ring = n1 * np.cos(phi)[:, None] + n2 * np.sin(phi)[:, None]
            film_pts = pts + ring * (0.30 * w)[:, None]
            towards = np.array([_unit(cam.eye - q) for q in pts])
            front = (ring * towards).sum(axis=1) > 0
            fa = alpha * 0.55 * np.clip(s / 0.08, 0, 1)
            fus = np.clip(s * 1.15 - 0.05, 0, 1)
            out.append((depth + 0.02, lambda f, a=fa * (~front), fp=film_pts, w=w, fus=fus: wk.strip(f, *wk.facing_edges(cam, fp, w * 0.42), fus, art.film, alpha=a, wrap=False)))
            out.append((depth, lambda f, pts=pts, w=w, us=us, a=alpha: wk.strip(f, *wk.facing_edges(cam, pts, w), us, body, alpha=a, wrap=False)))
            out.append((depth - 0.02, lambda f, a=fa * front, fp=film_pts, w=w, fus=fus: wk.strip(f, *wk.facing_edges(cam, fp, w * 0.42), fus, art.film, alpha=a, wrap=False)))
            if self.p["crest"]:  # C: a crest standing on the current, foam on its edge, lower toward the tail
                top_side = n1
                crest_h = W * 0.55 * (1 - s) ** 0.7 * np.clip(s / 0.06, 0, 1) * float(np.clip((t - self.T_REL) / 0.2, 0, 1))
                base = pts + top_side * (0.18 * w)[:, None]
                tops = base + top_side * crest_h[:, None] + tang * (0.25 * crest_h)[:, None]
                out.append((depth - 0.01, lambda f, a=alpha, b=base, tp=tops: wk.strip(f, tp, b, np.clip(s, 0, 1), art.crest, alpha=a * 0.95, wrap=False)))
            if t < self.T_HIT:  # the curled lip and foam at the head (iteration 1, approved)
                head = pts[0]
                fwd = _unit(self.velocity(t))
                n1h = _unit(UP - (UP @ fwd) * fwd)
                n2h = np.cross(fwd, n1h)
                spin = 6.0 * t
                nrm = n1h * math.cos(spin) + n2h * math.sin(spin)
                a = np.linspace(0, 1.45 * math.pi, 14)
                grow = float(np.clip((t - self.T_REL) / 0.2, 0.3, 1))
                rad = 0.37 * W * (1 - 0.4 * a / a[-1]) * grow * bulb
                lip = np.array([head - fwd * 0.2 * W + fwd * (r * math.sin(x)) + nrm * (r * (1 - math.cos(x))) for x, r in zip(a, rad)])
                lw = np.linspace(0.26, 0.05, 14) * W * grow
                out.append((at(head) - 0.03, lambda f, lip=lip, lw=lw: wk.strip(f, *wk.facing_edges(cam, lip, lw), np.linspace(0, 0.5, 14) + 1.5 * t, art.lip, alpha=np.linspace(1, 0.6, 14))))
                foam = art.foam[int(t * 12) % 3]
                out.append((at(head) - 0.05, lambda f, p=head + fwd * 0.18 * W + nrm * 0.1 * W, foam=foam: f.billboard(p, foam, 0.42 * W)))
        for ts, jitter, vel, size, kind in self.shed:
            age = t - ts
            if 0 <= age < 0.65:
                pos = wk.ballistic(self.head(ts) + jitter, vel, age, GRAVITY)
                if pos[2] > 0.05:
                    drop(out, art, cam, pos, vel - UP * GRAVITY * age, size, at, kind)
        if t >= self.T_HIT:
            self.impact(out, t, cam, at)
        return out

    def impact(self, out, t, cam, at):
        art, S, W = self.art, self.S, self.W
        age = t - self.T_HIT
        C = self.IMPACT + self.normal * 0.05
        # 1. the mass flattens against the face and is thrown out as sheets along it, peeling off; the tips
        #    fall, the sheets open holes and tear into pieces (stage 0 -> 1 -> 2), the root drains away
        for direction, length, width, delay, which, life, root in self.tongues:
            a = age - delay
            if a <= 0 or a > life:
                continue
            grow = d.ease_out(min(a / 0.16, 1.0), 2)
            L = length * grow * (1 + 0.25 * max(0.0, a - 0.16))
            u = np.linspace(0, 1, 10)
            drain = float(np.clip((a - 0.22) / (life - 0.22), 0, 1))
            u = drain * 0.85 + u * (1 - drain * 0.85)
            peel = 0.22 * L * u ** 2  # they leave the face only a little: the water spreads ALONG it
            fall = 0.5 * 30 * max(0.0, a - 0.08) ** 2 * u ** 1.5
            pts = np.array([C + root + direction * L * uu + self.normal * pp - UP * ff for uu, pp, ff in zip(u, peel, fall)])
            pts[:, 2] = np.maximum(pts[:, 2], 0.04)  # what reaches the floor lies on it (the puddle takes over)
            stage = 0 if a < 0.14 else (1 if a < 0.26 else 2)
            tex = (art.tongue if which == 0 else art.tongue2)[stage]
            wv = width * (1.25 - 0.6 * u) * (1.3 - 0.5 * grow)  # short and wide first: the mass compressing
            out.append((at(pts[len(pts) // 2]) - 0.2, lambda f, pts=pts, wv=wv, u=u, tex=tex: wk.strip(f, *wk.facing_edges(cam, pts, wv), u, tex, wrap=False)))
        # 2. jets thrown back out of the contact, leaning along the reflected flow (they say where it came from)
        spr = play(art.fans[0], self.T_HIT + 0.02, t, 15)
        if spr is not None:
            reflected = self.v_in - 2 * (self.v_in @ self.normal) * self.normal
            lean = _unit(_unit(reflected) + UP * 0.8 + self.bias * 0.5)
            rot = wk.screen_angle(cam, C, lean) - math.pi / 2
            out.append((at(C) - 0.4, lambda f, spr=spr, rot=rot: f.billboard(C - UP * 0.3 * S, spr, 2.8 * S, rotation=rot, anchor=FAN_ANCHOR)))
        # 3. water that runs down the face as 2-3 runs (the body keeps arriving), then reaches the floor; the
        #    runs drain into the floor splash, so the current, the impact and the floor stay one water
        for x_off, g, release, delay, wfac in self.runs:
            a = age - delay
            if a <= 0:
                continue
            r_lo, r_hi = max(0.0, a - 0.30), min(a, release)
            if r_hi - r_lo < 0.01:
                continue
            rs = np.linspace(r_lo, r_hi, 12)
            z = np.maximum(self.IMPACT[2] - 0.5 * g * (a - rs) ** 2, 0.02)
            xs = self.IMPACT[0] + x_off * (1 - np.exp(-(a - rs) * 4)) + 0.12 * np.sin(z * 2.2 + x_off * 5)
            pts = np.stack([xs, np.full_like(z, 15.38), z], axis=1)
            us = np.linspace(0, 0.9, 12)  # rs[0] fell longest: the lowest point is the head of the run
            wv = W * wfac * np.linspace(0.8, 1.0, 12) * (1 - 0.4 * np.clip((a - release) / 0.3, 0, 1))
            out.append((at(pts[-1]) - 0.15, lambda f, pts=pts, wv=wv, us=us: wk.strip(f, *wk.facing_edges(cam, pts, wv), us, art.body[self.name][int(t * 12) % 4], wrap=False)))
        # 4. floor: jets thrown up toward the caster, a puddle that spreads, retracts and splits into islands
        spr = play(art.floor_fan, self.T_FLOOR, t, 13)
        if spr is not None:
            pos = self.FOOT + np.array((0, -0.3, 0))
            out.append((at(pos) - 0.3, lambda f, spr=spr, pos=pos: f.billboard(pos, spr, 3.6 * S, anchor=FAN_ANCHOR)))
        spr = play(art.puddle, self.T_FLOOR - 0.04, t, 9)
        if spr is not None:
            out.append((1e6, lambda f, spr=spr: wk.decal(f, self.FOOT + (0, -1.0 * S, 0), 5.5 * S, spr, rotation=0.5)))
        for t0, vel, size, kind in self.thrown:
            a = t - t0
            if 0 <= a < 0.9:
                pos = wk.ballistic(C, vel, a, GRAVITY)
                if pos[2] > 0.05:
                    drop(out, art, cam, pos, vel - UP * GRAVITY * a, size, at, kind)
        for t0, vel, size, kind in self.floor_drops:
            a = t - t0
            if 0 <= a < 0.7:
                pos = wk.ballistic(self.FOOT + (0, -0.4, 0.3), vel, a, GRAVITY)
                if pos[2] > 0.05:
                    drop(out, art, cam, pos, vel - UP * GRAVITY * a, size, at, kind)


def stream_stage(palette):
    stage = ms.Stage(palette)
    stage.add_box((-0.9, -0.5, 0), (0.9, 0.5, 5.0))
    stage.add_box((-1.2, 15.5, 0), (1.2, 16.7, 5.4), kind="target")
    return stage


STREAM_CAMERAS = {
    "caster": ((2.4, -6.5, 6.8), (0.0, 8.0, 2.4)),
    "side": ((17.0, 8.0, 4.5), (0.0, 8.0, 2.4)),
    "receiver": ((2.8, 21.5, 6.4), (0.0, 5.0, 2.4)),
    "close": ((6.0, 9.8, 3.4), (0.0, 14.8, 1.8)),
    "gameplay": ((9.0, -14.0, 16.0), (0.0, 8.0, 1.5)),
}


# ---------------------------------------------------------------- healing proposals


class Heal:
    """Currents that come in along the floor, wrap the body on paths that are NOT a helix (radius, height
    and turning speed all drift), widen and narrow, meet and part, and dissipate by stretching upward into
    strands and a few rising beads. Restorative language: converging and rising, slower, lighter, more
    see-through than the attack; cyan/turquoise; one controlled glint travelling along each ribbon.
    H1 soft: two thin translucent currents. H2 enveloping: three fuller currents plus a low wave that wraps
    the legs. No numbers of the game (Healing Wave has none)."""
    END = 2.9
    K = 34
    R_MIN = 1.35

    def __init__(self, art, name):
        self.art, self.name = art, name
        full = name == "H2"
        rng = np.random.default_rng(31 if full else 29)
        self.ribbons = []
        count = 3 if full else 2
        for i in range(count):
            self.ribbons.append(dict(
                start=rng.uniform(0.0, 0.25) + i * 0.12, theta0=2 * math.pi * i / count + rng.uniform(-0.4, 0.4),
                r_far=rng.uniform(3.6, 4.6), r_body=rng.uniform(1.55, 1.85) + (0.2 if full else 0), top=rng.uniform(4.6, 5.8),
                omega=rng.uniform(2.0, 2.8), wob=rng.uniform(0, 6), width=(1.6 if full else 1.3) * rng.uniform(0.85, 1.15),
                life=rng.uniform(1.85, 2.15), lag=0.8 if full else 0.7))
        if full:  # the low wave wrapping the legs
            self.ribbons.append(dict(start=0.3, theta0=1.0, r_far=3.2, r_body=2.0, top=1.4, omega=2.4, wob=2.0, width=2.2, life=1.9, lag=0.9, low=True))
        self.merge = (0, 1)  # the first two currents meet halfway up and part again
        self.drops = []
        for _ in range(10 if full else 5):
            self.drops.append((rng.uniform(1.6, 2.4), rng.uniform(0, 2 * math.pi), rng.uniform(1.0, 2.4), rng.uniform(3.8, 5.6), rng.uniform(1.2, 2.2), rng.uniform(0.12, 0.2)))
        self.alpha = 0.9 if full else 0.8
        self.tex = art.heal_full if full else art.heal_soft

    def _raw(self, rb, tau):
        """Head of a ribbon tau seconds after it started (tau <= 0: still in the floor at its start)."""
        tau = max(tau, 0.0)
        come = d.ease_out(min(tau / 0.55, 1.0), 2)
        r = rb["r_far"] + (rb["r_body"] - rb["r_far"]) * come
        r += 0.28 * math.sin(2.3 * tau + rb["wob"]) + 0.15 * math.sin(4.1 * tau + 2 * rb["wob"])
        theta = rb["theta0"] + rb["omega"] * tau + 0.5 * math.sin(1.7 * tau + rb["wob"])
        if rb.get("low"):
            z = 0.25 + (rb["top"] - 0.25) * (0.5 + 0.5 * math.sin(3.0 * tau + rb["wob"])) * come
        else:
            climb = float(np.clip((tau - 0.35) / 1.25, 0, 1))
            z = 0.2 + (rb["top"] - 0.2) * (climb * climb * (3 - 2 * climb)) + 0.25 * math.sin(2.9 * tau + rb["wob"]) * climb
        leave = float(np.clip((tau - (rb["life"] - 0.45)) / 0.45, 0, 1))  # dissipation: opens out and shoots up
        r += 1.3 * leave ** 1.5
        z += 2.2 * leave ** 2
        return np.array((r * math.cos(theta), r * math.sin(theta), z))

    def head(self, i, tau):
        p = self._raw(self.ribbons[i], tau)
        if i in self.merge:  # meet and part: blended around the body (angle, radius, height), never through it
            j = self.merge[1] if i == self.merge[0] else self.merge[0]
            m = 0.5 * math.exp(-((tau - 1.05) / 0.25) ** 2)
            q = self._raw(self.ribbons[j], tau + self.ribbons[i]["start"] - self.ribbons[j]["start"])
            ra, rb_ = math.hypot(p[0], p[1]), math.hypot(q[0], q[1])
            ta, tb = math.atan2(p[1], p[0]), math.atan2(q[1], q[0])
            dt = (tb - ta + math.pi) % (2 * math.pi) - math.pi
            r, th, z = ra + (rb_ - ra) * m, ta + dt * m, p[2] + (q[2] - p[2]) * m
            p = np.array((r * math.cos(th), r * math.sin(th), z))
        r = math.hypot(p[0], p[1])
        if r < self.R_MIN:  # keep clear of the ally's body
            p[:2] *= self.R_MIN / max(r, 1e-6)
        return p

    def elements(self, frame, t, cam):
        art, out = self.art, []

        def at(p):
            return cam.project(p)[2]

        spr = play(art.heal_puddle, 0.05, t, 7)
        if spr is not None:  # water gathering at the feet (spreads, retracts, splits)
            out.append((1e6, lambda f, spr=spr: wk.decal(f, (0, 0, 0), 5.0 if self.name == "H1" else 6.2, spr, opacity=1.0)))
        tex = self.tex[int(t * 12) % 4]
        s = np.linspace(0, 1, self.K)
        for i, rb in enumerate(self.ribbons):
            tau = t - rb["start"]
            if tau <= 0 or tau > rb["life"] + rb["lag"]:
                continue
            pts = np.array([self.head(i, tau - rb["lag"] * ss) for ss in s])
            emerging = np.array([1.0 if tau - rb["lag"] * ss > 0 else 0.0 for ss in s])
            leave = float(np.clip((tau - (rb["life"] - 0.45)) / (0.45 + rb["lag"]), 0, 1))
            breathe = 1 + 0.3 * np.sin(2 * math.pi * (1.4 * s - 1.1 * t) + rb["wob"])
            w = rb["width"] * breathe * min(1.0, tau / 0.3) * (1 - 0.75 * leave)  # thins as it stretches away
            # Stretch mapping; while it dissipates the image slides toward its tail (strands, then nothing)
            us = np.clip(s * (1 - 0.35 * leave) + 0.45 * leave ** 1.3, 0, 1)
            alpha = self.alpha * emerging * (1 - leave ** 3)
            mid = pts[len(pts) // 3]
            out.append((at(mid), lambda f, pts=pts, w=w, us=us, a=alpha: wk.strip(f, *wk.facing_edges(cam, pts, w), us, tex, alpha=a, wrap=False)))
        for t0, ang, r, z, speed, size in self.drops:
            a = t - t0
            if 0 <= a < 0.9:
                pos = np.array((r * math.cos(ang + 0.6 * a), r * math.sin(ang + 0.6 * a), z + speed * (1 - math.exp(-2.0 * a)) / 2.0))
                k = min(1.0, a / 0.12) * (1 - max(0.0, a - 0.55) / 0.35)  # beads shrink away (volume), no glow
                out.append((at(pos), lambda f, pos=pos, size=size * max(k, 0.05): f.billboard(pos, art.heal_drop, size)))
        return out


def heal_stage(palette):
    stage = ms.Stage(palette)
    stage.add_box((-0.9, -0.5, 0), (0.9, 0.5, 5.0), kind="box")
    return stage


HEAL_CAMERAS = {
    "oblique": ((3.0, -11.0, 7.5), (0.0, 0.0, 2.4)),
    "close": ((4.8, -5.4, 3.2), (0.0, 0.0, 2.7)),
    "gameplay": ((9.0, -16.0, 14.0), (0.0, 0.0, 1.5)),
}


# ---------------------------------------------------------------- rendering (one sequence at a time, float32)


def render_seq(demo, stage_fn, camera, palette, times):
    stage = stage_fn(palette)
    cam = ms.Camera(*camera, size=SIZE)
    base = stage.render(cam)
    seq = []
    for t in times:
        frame = base.copy()
        for _, draw in sorted(demo.elements(frame, t, cam), key=lambda e: -e[0]):
            draw(frame)
        seq.append(np.asarray(frame.rgb, np.float16))  # half precision: the V1 full run ran out of memory
    print("rendered", getattr(demo, "name", "?"), len(seq), flush=True)
    return seq


def grid(panels, columns):
    rows = -(-len(panels) // columns)
    h, w = panels[0].shape[:2]
    out = np.zeros((rows * h + (rows - 1) * 4, columns * w + (columns - 1) * 4, 3), np.float32)
    for i, p in enumerate(panels):
        r, c = divmod(i, columns)
        out[r * (h + 4):r * (h + 4) + h, c * (w + 4):c * (w + 4) + w] = p
    return out


class LazyGrid:
    """The video frames, each grid built only when the writer asks for it (keeps memory flat)."""

    def __init__(self, sequences, columns, hold_end):
        self.seqs, self.columns = sequences, columns
        self.n = min(len(s) for s in sequences)
        self.total = self.n + hold_end

    def __len__(self):
        return self.total

    def __getitem__(self, i):
        if i >= self.total:
            raise IndexError(i)
        k = min(i, self.n - 1)
        return grid([np.asarray(s[k], np.float32) for s in self.seqs], self.columns)


def video(path, sequences, columns, hold_end=10):
    frames = LazyGrid(sequences, columns, hold_end)
    v.write_mp4(path, frames, fps=FPS)
    print("wrote", os.path.basename(path), len(frames), flush=True)


def strip_png(path, seq, start, count=12, step=1, cell=300, columns=6):
    picks = [np.asarray(seq[min(start + i * step, len(seq) - 1)], np.float32) for i in range(count)]
    small = [d.resize(np.dstack([p, np.ones(p.shape[:2])]), cell, int(cell * p.shape[0] / p.shape[1])) for p in picks]
    d.write_png(path, d.sheet(small, columns))
    print("wrote", os.path.basename(path), flush=True)


def stills(art):
    moments = (0.3, 0.7, 0.95, 1.16, 1.3, 1.5, 1.8, 2.3)
    rows = []
    for name in "ABC":
        st = Stream(art, name)
        for cam in ("side", "close"):
            rows.append(grid(render_seq(st, stream_stage, STREAM_CAMERAS[cam], ms.ARENA_DAY, moments), 8))
    img = grid(rows, 1)
    d.write_png(os.path.join(OUT, "water2_stills_stream.png"), np.dstack([img, np.ones(img.shape[:2])]))
    rows = []
    for name in ("H1", "H2"):
        h = Heal(art, name)
        for cam in ("oblique", "close"):
            rows.append(grid(render_seq(h, heal_stage, HEAL_CAMERAS[cam], ms.ARENA_DAY, (0.3, 0.6, 0.9, 1.2, 1.5, 1.8, 2.1, 2.5)), 8))
    img = grid(rows, 1)
    d.write_png(os.path.join(OUT, "water2_stills_heal.png"), np.dstack([img, np.ones(img.shape[:2])]))
    print("wrote stills", flush=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    art = Art()
    if "stills" in ARGS:
        stills(art)
        return
    jobs = [j for j in ("gameplay", "views", "impact", "heal") if j in ARGS] or ["gameplay", "views", "impact", "heal"]
    times = np.arange(0, Stream.END, 1 / FPS)
    streams = {n: Stream(art, n) for n in "ABC"}
    if "gameplay" in jobs:  # A | B | C, day over night, high gameplay camera
        seqs = [render_seq(streams[n], stream_stage, STREAM_CAMERAS["gameplay"], pal, times) for pal in (ms.ARENA_DAY, ms.ARENA_NIGHT) for n in "ABC"]
        video(os.path.join(OUT, "water2_ABC_gameplay.mp4"), seqs, 3)
        del seqs
    if "views" in jobs:  # A | B | C; caster, side, receiver (day)
        seqs = [render_seq(streams[n], stream_stage, STREAM_CAMERAS[c], ms.ARENA_DAY, times) for c in ("caster", "side", "receiver") for n in "ABC"]
        video(os.path.join(OUT, "water2_ABC_views.mp4"), seqs, 3)
        for i, n in enumerate("ABC"):  # side view: the body deforming in flight
            strip_png(os.path.join(OUT, f"water2_frames_{n}_side.png"), seqs[3 + i], start=int(0.45 * FPS), count=12, step=1)
        del seqs
    if "impact" in jobs:  # A | B | C impact close-up at half speed, day over night
        slow = np.arange(Stream.T_HIT - 0.15, Stream.END, 1 / FPS / 2)
        seqs = [render_seq(streams[n], stream_stage, STREAM_CAMERAS["close"], pal, slow) for pal in (ms.ARENA_DAY, ms.ARENA_NIGHT) for n in "ABC"]
        video(os.path.join(OUT, "water2_ABC_impact.mp4"), seqs, 3)
        for i, n in enumerate("ABC"):
            strip_png(os.path.join(OUT, f"water2_frames_{n}_impact.png"), seqs[i], start=2, count=18, step=3)
        del seqs
    if "heal" in jobs:  # H1 | H2; oblique day, close day, gameplay night
        heals = {n: Heal(art, n) for n in ("H1", "H2")}
        ht = np.arange(0, Heal.END, 1 / FPS)
        seqs = [render_seq(heals[n], heal_stage, HEAL_CAMERAS[c], pal, ht)
                for c, pal in (("oblique", ms.ARENA_DAY), ("close", ms.ARENA_DAY), ("gameplay", ms.ARENA_NIGHT)) for n in ("H1", "H2")]
        video(os.path.join(OUT, "water2_heal_H1_H2.mp4"), seqs, 2)
        for i, n in enumerate(("H1", "H2")):
            strip_png(os.path.join(OUT, f"water2_frames_{n}.png"), seqs[i], start=0, count=18, step=4)
        del seqs


main()
