"""water_kit: what the Water prototypes need on top of lib/mye_scene.py, without changing it.

mye_scene draws ribbons with one colour per point. Water's body is a TEXTURED strip: Roblox `Beam`
(and `Trail`) stretch or repeat an image along the strip and scroll it (`TextureSpeed`). To judge a
flow texture at gameplay scale the mock-up must sample that image, so this module adds:

  strip(frame, left, right, us, texture, tint, alpha)    a quad strip between two rows of world points,
                                                         texture U along the strip, V from left (0) to right (1)
  facing_edges(camera, spine, widths)                    left/right rows of a camera-facing strip (Beam with
                                                         FaceCamera = true, Trail)
  fixed_edges(spine, widths, side)                       rows of a strip with a fixed side vector (Beam with
                                                         FaceCamera = false: walls, rings, floor decals)
  decal(frame, centre, size, texture, ...)               a flat image lying on the floor (a horizontal particle
                                                         / a decal on a thin part)

Perspective-correct texture sampling, depth test against the set, alpha blending in call order.
Still a MOCK-UP: no Roblox lighting, bloom, LightInfluence or transparency sorting.
"""
import math

import numpy as np


def _norm(v):
    v = np.asarray(v, dtype=float)
    n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(n, 1e-9)


def sample(texture, u, v, wrap=True):
    """Bilinear sample of a float RGBA image (row 0 = v 0). u wraps (Beam TextureMode Wrap) or clamps."""
    h, w = texture.shape[:2]
    if wrap:
        px = (np.mod(u, 1.0)) * w - 0.5
        x0 = np.floor(px).astype(int)
        fx = (px - x0)[..., None]
        xa, xb = np.mod(x0, w), np.mod(x0 + 1, w)
    else:
        px = np.clip(u, 0, 1) * w - 0.5
        px = np.clip(px, 0, w - 1.001)
        xa = px.astype(int)
        fx = (px - xa)[..., None]
        xb = np.minimum(xa + 1, w - 1)
    py = np.clip(np.clip(v, 0, 1) * h - 0.5, 0, h - 1.001)
    ya = py.astype(int)
    fy = (py - ya)[..., None]
    yb = np.minimum(ya + 1, h - 1)
    top = texture[ya, xa] * (1 - fx) + texture[ya, xb] * fx
    bottom = texture[yb, xa] * (1 - fx) + texture[yb, xb] * fx
    return top * (1 - fy) + bottom * fy


def _triangle(frame, P, UV, A, T, texture, wrap, opacity):
    s = frame.ss
    H, W = frame.colour.shape[:2]
    xs, ys, zs = P[:, 0] * s, P[:, 1] * s, P[:, 2]
    if (zs <= 0.1).any():
        return
    x0, x1 = max(int(xs.min()), 0), min(int(xs.max()) + 2, W)
    y0, y1 = max(int(ys.min()), 0), min(int(ys.max()) + 2, H)
    if x1 <= x0 or y1 <= y0:
        return
    (xa, xb, xc), (ya, yb, yc) = xs, ys
    den = (yb - yc) * (xa - xc) + (xc - xb) * (ya - yc)
    if abs(den) < 1e-9:
        return
    X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
    l1 = ((yb - yc) * (X - xc) + (xc - xb) * (Y - yc)) / den
    l2 = ((yc - ya) * (X - xc) + (xa - xc) * (Y - yc)) / den
    l3 = 1 - l1 - l2
    eps = -1e-4
    inside = (l1 >= eps) & (l2 >= eps) & (l3 >= eps)
    if not inside.any():
        return
    inv = l1 / zs[0] + l2 / zs[1] + l3 / zs[2]
    z = 1.0 / np.maximum(inv, 1e-9)
    w1, w2, w3 = l1 / zs[0] * z, l2 / zs[1] * z, l3 / zs[2] * z
    u = w1 * UV[0, 0] + w2 * UV[1, 0] + w3 * UV[2, 0]
    v = w1 * UV[0, 1] + w2 * UV[1, 1] + w3 * UV[2, 1]
    a = w1 * A[0] + w2 * A[1] + w3 * A[2]
    tint = w1[..., None] * T[0] + w2[..., None] * T[1] + w3[..., None] * T[2]
    texel = sample(texture, u, v, wrap)
    alpha = texel[..., 3] * a * inside * (frame.depth[y0:y1, x0:x1] > z) * opacity
    region = frame.colour[y0:y1, x0:x1]
    frame.colour[y0:y1, x0:x1] = region * (1 - alpha[..., None]) + texel[..., :3] * tint * alpha[..., None]


def strip(frame, left, right, us, texture, tint=None, alpha=None, wrap=True, opacity=1.0, v_range=(0.0, 1.0)):
    """Textured quad strip. left/right: (n, 3) world points; us: (n,) texture U per row;
    tint: (n, 3) multiplier (Beam/Trail `Color`), alpha: (n,) opacity (1 - `Transparency`)."""
    left, right = np.asarray(left, float), np.asarray(right, float)
    n = len(left)
    if n < 2:
        return
    tint = np.ones((n, 3)) if tint is None else np.asarray(tint, float)
    alpha = np.ones(n) if alpha is None else np.asarray(alpha, float)
    cam = frame.camera
    PL = np.array([cam.project(p) for p in left])
    PR = np.array([cam.project(p) for p in right])
    v0, v1 = v_range
    for i in range(n - 1):
        if alpha[i] <= 0.002 and alpha[i + 1] <= 0.002:
            continue
        quad = [(PL[i], (us[i], v0), alpha[i], tint[i]), (PR[i], (us[i], v1), alpha[i], tint[i]),
                (PR[i + 1], (us[i + 1], v1), alpha[i + 1], tint[i + 1]), (PL[i + 1], (us[i + 1], v0), alpha[i + 1], tint[i + 1])]
        for tri in ((0, 1, 2), (0, 2, 3)):
            P = np.array([quad[k][0] for k in tri])
            UV = np.array([quad[k][1] for k in tri], float)
            A = np.array([quad[k][2] for k in tri], float)
            T = np.array([quad[k][3] for k in tri], float)
            _triangle(frame, P, UV, A, T, texture, wrap, opacity)


def tangents(spine):
    spine = np.asarray(spine, float)
    t = np.zeros_like(spine)
    t[1:-1] = spine[2:] - spine[:-2]
    t[0] = spine[1] - spine[0]
    t[-1] = spine[-1] - spine[-2]
    return _norm(t)


def facing_edges(camera, spine, widths):
    """Camera-facing strip (Beam FaceCamera / Trail): the width is always across the screen."""
    spine = np.asarray(spine, float)
    t = tangents(spine)
    view = _norm(camera.eye[None, :] - spine)
    side = _norm(np.cross(t, view))
    half = np.asarray(widths, float)[:, None] / 2
    return spine - side * half, spine + side * half


def fixed_edges(spine, widths, side, centred=True):
    """Strip with a given side vector per point (n, 3) or one vector. centred=False: the spine is the
    left edge (a wall standing on the floor: spine on the floor, side = up)."""
    spine = np.asarray(spine, float)
    side = np.broadcast_to(_norm(np.asarray(side, float)), spine.shape)
    w = np.asarray(widths, float)[:, None]
    if centred:
        return spine - side * w / 2, spine + side * w / 2
    return spine, spine + side * w


def decal(frame, centre, size, texture, rotation=0.0, opacity=1.0, height=0.03, tint=(1, 1, 1)):
    """A square image lying flat on the floor, `size` studs across (horizontal particle / decal)."""
    c, s = math.cos(rotation), math.sin(rotation)
    ax, ay = np.array((c, s, 0.0)) * size / 2, np.array((-s, c, 0.0)) * size / 2
    o = np.array((centre[0], centre[1], height))
    rows = 8  # a few rows keep the perspective interpolation exact enough on big decals
    ts = np.linspace(-1, 1, rows)
    left = np.array([o - ax + ay * t for t in ts])
    right = np.array([o + ax + ay * t for t in ts])
    us = (ts + 1) / 2
    # strip U runs along `ay` and V along `ax`: the transposed image puts image x on `ax`, image y on `ay`
    strip(frame, left, right, us, texture.transpose(1, 0, 2),
          tint=np.tile(tint, (rows, 1)), alpha=np.full(rows, opacity), wrap=False, opacity=1.0)


def ballistic(p0, v0, t, gravity=45.0, drag=0.0):
    """Position of a drop after t seconds (stylised gravity, studs/s^2; Roblox particles use `Acceleration`)."""
    p0, v0 = np.asarray(p0, float), np.asarray(v0, float)
    if drag > 0:
        k = (1 - math.exp(-drag * t)) / drag
        pos = p0 + v0 * k
    else:
        pos = p0 + v0 * t
    pos = pos.copy()
    pos[2] -= 0.5 * gravity * t * t
    return pos


def screen_angle(camera, point, vector):
    """Rotation (radians, counter-clockwise on screen) that points a sprite's +x along a world vector."""
    direction, _ = camera.screen_direction(point, vector)
    return math.atan2(-direction[1], direction[0])
