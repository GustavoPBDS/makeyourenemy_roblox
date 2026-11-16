"""mye_scene: a small preview renderer for VFX at gameplay scale, in numpy only (no Cycles).

It draws what Roblox draws for effects, in a stand-in arena, through a perspective camera like
Roblox's default (70 degree vertical field of view):
  - the static scene (floor, sky, boxes for the character and the target) by ray casting, with depth
  - billboards: a sprite facing the camera, at a world position, sized in studs, turned on screen,
    hidden behind geometry (BillboardGui, ParticleEmitter particles)
  - ribbons: a strip through world points with width and colour per point, facing the camera
    (Trail, Beam)
  - local light: a point light that tints the floor and boxes around it (PointLight)
Fast enough to render every phase of a skill from several cameras, light and dark, as video.
It is a MOCK-UP: no Roblox lighting, bloom or sorting rules. What it shows must still be checked in
Studio / the VFX Lab.

    cam = Camera(eye=(1.5, -9, 7), target=(0, 8, 2.5), size=(640, 360))
    stage = Stage(ARENA_DAY)                               # or ARENA_NIGHT
    stage.add_box((-1, -0.5, 0), (1, 0.5, 5.2))            # a 5-stud character
    base = stage.render(cam)                               # once per camera position
    frame = base.copy()
    frame.light((0, 6, 3), (1.0, 0.45, 0.1), radius=10, strength=0.6)
    frame.billboard((0, 6, 3), sprite_rgba, size=6.4, rotation=0.3, anchor=(0.5, 0.64))
    frame.ribbon(points, widths, colours)                  # colours: (n, 4) RGBA
    image = frame.rgb
"""
import math

import numpy as np

ARENA_DAY = {"floor": (0.80, 0.81, 0.84), "sky": (0.87, 0.89, 0.93), "box": (0.18, 0.19, 0.24), "target": (0.30, 0.24, 0.27), "haze": 0.0}
ARENA_NIGHT = {"floor": (0.11, 0.12, 0.16), "sky": (0.05, 0.06, 0.10), "box": (0.24, 0.25, 0.32), "target": (0.30, 0.22, 0.26), "haze": 0.0}


def _norm(v):
    v = np.asarray(v, dtype=float)
    return v / (np.linalg.norm(v) + 1e-12)


class Camera:
    def __init__(self, eye, target, fov_y=70.0, size=(640, 360), up=(0.0, 0.0, 1.0)):
        self.eye = np.asarray(eye, dtype=float)
        self.forward = _norm(np.asarray(target, dtype=float) - self.eye)
        self.right = _norm(np.cross(self.forward, up))
        self.up = np.cross(self.right, self.forward)
        self.width, self.height = size
        self.focal = (self.height / 2) / math.tan(math.radians(fov_y) / 2)

    def project(self, point):
        """(screen x, screen y, depth along the view) of a world point; y grows downwards."""
        d = np.asarray(point, dtype=float) - self.eye
        z = float(d @ self.forward)
        return self.width / 2 + self.focal * float(d @ self.right) / z, self.height / 2 - self.focal * float(d @ self.up) / z, z

    def pixels_per_stud(self, depth):
        return self.focal / max(depth, 1e-6)

    def screen_direction(self, point, vector):
        """Unit 2D direction (x right, y down) of a world vector seen at a point, and its length in pixels per stud."""
        a = self.project(point)
        b = self.project(np.asarray(point, dtype=float) + _norm(vector) * 0.05)
        v = np.array((b[0] - a[0], b[1] - a[1]))
        length = np.linalg.norm(v)
        return (v / length if length > 1e-9 else np.array((0.0, -1.0))), length / 0.05

    def rays(self, supersample=1):
        w, h = self.width * supersample, self.height * supersample
        xs = (np.arange(w) + 0.5) / supersample - self.width / 2
        ys = self.height / 2 - (np.arange(h) + 0.5) / supersample
        X, Y = np.meshgrid(xs, ys)
        d = self.forward[None, None, :] * self.focal + X[..., None] * self.right + Y[..., None] * self.up
        return d / np.linalg.norm(d, axis=2, keepdims=True)


class Stage:
    """The static set: a floor at z = 0, a sky, and axis-aligned boxes."""

    def __init__(self, palette=ARENA_DAY):
        self.palette = palette
        self.boxes = []

    def add_box(self, low, high, colour=None, kind="box"):
        self.boxes.append((np.asarray(low, float), np.asarray(high, float), colour or self.palette[kind]))

    def render(self, camera, supersample=2):
        rays = camera.rays(supersample)
        h, w = rays.shape[:2]
        t_best = np.full((h, w), np.inf)
        colour = np.ones((h, w, 3)) * np.array(self.palette["sky"])
        normal = np.zeros((h, w, 3))
        # floor
        with np.errstate(divide="ignore", invalid="ignore"):
            t = -camera.eye[2] / rays[..., 2]
        hit = (t > 0) & np.isfinite(t)
        t_best = np.where(hit, t, t_best)
        colour[hit] = self.palette["floor"]
        normal[hit] = (0, 0, 1)
        # boxes (slab method)
        for low, high, box_colour in self.boxes:
            with np.errstate(divide="ignore", invalid="ignore"):
                inv = 1.0 / rays
                t1 = (low - camera.eye) * inv
                t2 = (high - camera.eye) * inv
            tmin = np.nanmax(np.minimum(t1, t2), axis=2)
            tmax = np.nanmin(np.maximum(t1, t2), axis=2)
            hit = (tmax >= tmin) & (tmin > 0) & (tmin < t_best)
            if not hit.any():
                continue
            t_best = np.where(hit, tmin, t_best)
            points = camera.eye + rays * tmin[..., None]
            # face normal: the axis whose slab produced tmin
            n = np.zeros((h, w, 3))
            for axis in range(3):
                on_low = np.abs(points[..., axis] - low[axis]) < 1e-4 * (1 + np.abs(low[axis]))
                on_high = np.abs(points[..., axis] - high[axis]) < 1e-4 * (1 + np.abs(high[axis]))
                n[on_low, axis] = -1
                n[on_high, axis] = 1
            shade = 0.82 + 0.18 * n[..., 2] + 0.08 * n[..., 0]  # tops lighter, one side darker: reads as a solid
            colour[hit] = np.asarray(box_colour)[None, :] * shade[hit][:, None]
            normal[hit] = n[hit]
        depth = t_best * (rays @ camera.forward)
        world = camera.eye + rays * np.where(np.isfinite(t_best), t_best, 0)[..., None]
        frame = Frame(camera, colour, depth, world, normal, supersample)
        return frame


class Frame:
    """One image being composed. Everything is drawn at the supersampled size; `rgb` averages it down."""

    def __init__(self, camera, colour, depth, world, normal, supersample):
        self.camera, self.colour, self.depth, self.world, self.normal, self.ss = camera, colour, depth, world, normal, supersample

    def copy(self):
        return Frame(self.camera, self.colour.copy(), self.depth.copy(), self.world, self.normal, self.ss)

    @property
    def rgb(self):
        h, w = self.colour.shape[:2]
        s = self.ss
        return np.clip(self.colour.reshape(h // s, s, w // s, s, 3).mean(axis=(1, 3)), 0, 1)

    def light(self, position, colour, radius, strength):
        """A point light: tints the set around it, fading with distance and with the surface facing away."""
        to_light = np.asarray(position, float) - self.world
        distance = np.linalg.norm(to_light, axis=2)
        facing = np.clip((self.normal * to_light).sum(axis=2) / (distance + 1e-9), 0, 1)
        falloff = np.clip(1 - distance / radius, 0, 1) ** 2 * facing * strength
        lit = np.isfinite(self.depth)
        self.colour[lit] = self.colour[lit] * (1 + falloff[lit][:, None] * np.asarray(colour) * 1.2) + falloff[lit][:, None] * np.asarray(colour) * 0.35

    def billboard(self, position, sprite, size, rotation=0.0, anchor=(0.5, 0.5), opacity=1.0, additive=0.0, flip=False):
        """A camera-facing sprite (float RGBA, row 0 at the top), `size` studs across, turned by
        `rotation` radians on screen (counter-clockwise), with the sprite pixel `anchor` (0..1 of its
        width and height) placed on `position`. Hidden where the set is nearer."""
        sx, sy, z = self.camera.project(position)
        if z <= 0.1:
            return
        s = self.ss
        scale = self.camera.pixels_per_stud(z) * size * s  # sprite width in supersampled pixels
        if scale < 1:
            return
        sh, sw = sprite.shape[:2]
        cx, cy = sx * s, sy * s
        c, n = math.cos(rotation), math.sin(rotation)
        # bounding box of the turned sprite
        corners = []
        for u, v in ((0, 0), (1, 0), (0, 1), (1, 1)):
            dx, dy = (u - anchor[0]) * scale, (v - anchor[1]) * scale * sh / sw
            corners.append((cx + dx * c + dy * n, cy - dx * n + dy * c))
        xs, ys = [p[0] for p in corners], [p[1] for p in corners]
        H, W = self.colour.shape[:2]
        x0, x1 = max(int(min(xs)), 0), min(int(max(xs)) + 2, W)
        y0, y1 = max(int(min(ys)), 0), min(int(max(ys)) + 2, H)
        if x1 <= x0 or y1 <= y0:
            return
        X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        dx, dy = X - cx, Y - cy
        u = (dx * c - dy * n) / scale + anchor[0]
        v = (dx * n + dy * c) / (scale * sh / sw) + anchor[1]
        if flip:
            u = 1 - u
        inside = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
        px = np.clip(u * sw - 0.5, 0, sw - 1.001)
        py = np.clip(v * sh - 0.5, 0, sh - 1.001)
        ix, iy = px.astype(int), py.astype(int)
        fx, fy = (px - ix)[..., None], (py - iy)[..., None]
        sample = (sprite[iy, ix] * (1 - fx) + sprite[iy, ix + 1] * fx) * (1 - fy) + (sprite[iy + 1, ix] * (1 - fx) + sprite[iy + 1, ix + 1] * fx) * fy
        alpha = sample[..., 3] * inside * opacity * (self.depth[y0:y1, x0:x1] > z)
        region = self.colour[y0:y1, x0:x1]
        a = alpha[..., None]
        self.colour[y0:y1, x0:x1] = region * (1 - a * (1 - additive)) + sample[..., :3] * a

    def ribbon(self, points, widths, colours, softness=0.8):
        """A camera-facing strip through world `points` (n, 3), `widths` in studs (n,), `colours`
        RGBA per point (n, 4). Drawn as one layer (overlaps do not darken), hidden behind the set."""
        projected = [self.camera.project(p) for p in points]
        if len(projected) < 2:
            return
        s = self.ss
        H, W = self.colour.shape[:2]
        pts = np.array([(p[0] * s, p[1] * s) for p in projected])
        depths = np.array([p[2] for p in projected])
        if (depths <= 0.1).any():
            return
        radii = np.array([self.camera.pixels_per_stud(d) * w * s / 2 for d, w in zip(depths, widths)])
        x0, x1 = max(int((pts[:, 0] - radii).min()) - 2, 0), min(int((pts[:, 0] + radii).max()) + 3, W)
        y0, y1 = max(int((pts[:, 1] - radii).min()) - 2, 0), min(int((pts[:, 1] + radii).max()) + 3, H)
        if x1 <= x0 or y1 <= y0:
            return
        X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        cover = np.zeros(X.shape)
        layer = np.zeros(X.shape + (3,))
        layer_depth = np.full(X.shape, np.inf)
        colours = np.asarray(colours, dtype=float)
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            ab = b - a
            length = ab @ ab
            if length < 1e-9:
                continue
            h = np.clip(((X - a[0]) * ab[0] + (Y - a[1]) * ab[1]) / length, 0, 1)
            distance = np.hypot(X - (a[0] + h * ab[0]), Y - (a[1] + h * ab[1]))
            radius = radii[i] + (radii[i + 1] - radii[i]) * h
            coverage = np.clip((radius - distance) / (softness * s) + 0.5, 0, 1)
            colour = colours[i] + (colours[i + 1] - colours[i]) * h[..., None]
            coverage = coverage * colour[..., 3]
            better = coverage > cover
            cover = np.where(better, coverage, cover)
            layer[better] = colour[..., :3][better]
            layer_depth = np.where(better, depths[i] + (depths[i + 1] - depths[i]) * h, layer_depth)
        visible = cover * (self.depth[y0:y1, x0:x1] > layer_depth)
        region = self.colour[y0:y1, x0:x1]
        self.colour[y0:y1, x0:x1] = region * (1 - visible[..., None]) + layer * visible[..., None]
