"""mye_draw: a small kit for DRAWING effect frames with code (numpy only).

Why it exists: anime effects are flat shapes with crisp edges, 2-4 tones, redrawn 8-24 times
per second (docs/art-production/knowledge/README.md). Thresholded noise does not look like
that; shapes built from a few curved strokes do. So a frame here is a small drawing:

    shape   = signed distance field (negative inside) built from strokes, blobs and holes
    tones   = the same shape painted from the outside in, each tone a little further inside
    drawing = one frame; a sheet is 4, 16 or 64 drawings (Roblox flipbook grids)

Coordinates: x and y from -1 to 1 inside a frame, y up. Distances are in the same unit.

Typical asset (see styles/fire.py):

    X, Y = grid(256)
    body = smooth_union(circle(X, Y, 0, -0.4, 0.4), stroke(X, Y, [(0, -0.2), (0.2, 0.3), (0, 0.8)], 0.25, 0))
    frame = paint(X, [(body, RIM), (inset(body, 0.04), BODY), (clip(inner, inset(body, 0.04)), INNER)])

Rules of the library (assets/VfxLibrary/README.md): nothing touches the border of its frame;
edges are 1-2 px of anti-aliasing, never a soft gradient; a looping sheet must loop (use
`cycle` phases); every asset writes a preview on a light and a dark background.
"""
import itertools, math, os, struct, zlib
import numpy as np

# ---------------------------------------------------------------- canvas and helpers


def grid(width, height=None, zoom=1.0, shift=(0.0, 0.0)):
    """X, Y arrays in -1..1 (x left to right, y bottom to top) for an image whose row 0 is the top.
    zoom < 1 shrinks the drawing inside its frame (0.85 leaves a 15% margin) and `shift` moves it
    (in frame units), without touching any of its numbers: the way to fix "reaches the border"."""
    height = height or width
    xs = ((np.arange(width) + 0.5) / width * 2 - 1 - shift[0]) / zoom
    ys = (1 - (np.arange(height) + 0.5) / height * 2 - shift[1]) / zoom
    return np.meshgrid(xs, ys)


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


def ease_out(t, power=3):
    return 1 - (1 - np.clip(t, 0, 1)) ** power


def ease_in(t, power=3):
    return np.clip(t, 0, 1) ** power


def wave(phase, offset=0.0, times=1):
    """0..1..0 over one cycle; `times` whole repetitions keep a loop seamless."""
    return 0.5 - 0.5 * math.cos(2 * math.pi * (phase * times + offset))


def saw(phase, offset=0.0, times=1):
    """0 -> 1 ramp that snaps back: growth that ends by letting go (a tip that detaches)."""
    return (phase * times + offset) % 1.0


def rng_for(*key):
    """Deterministic random generator for a name / frame / part: the same asset is the same every run."""
    return np.random.default_rng(zlib.crc32(repr(key).encode()))


# ---------------------------------------------------------------- shapes (signed distance, negative inside)


def circle(X, Y, cx, cy, radius):
    return np.hypot(X - cx, Y - cy) - radius


def ellipse(X, Y, cx, cy, rx, ry, angle=0.0):
    """Approximate distance to an ellipse (exact on the axes); `angle` in radians, counter-clockwise."""
    c, s = math.cos(angle), math.sin(angle)
    x, y = (X - cx) * c + (Y - cy) * s, -(X - cx) * s + (Y - cy) * c
    k = np.hypot(x / rx, y / ry)
    return (k - 1) * min(rx, ry)


def bezier(points, samples=18):
    """Points along a quadratic (3 control points) or cubic (4) curve."""
    p = [np.array(q, dtype=float) for q in points]
    t = np.linspace(0, 1, samples + 1)[:, None]
    if len(p) == 3:
        return (1 - t) ** 2 * p[0] + 2 * (1 - t) * t * p[1] + t**2 * p[2]
    return (1 - t) ** 3 * p[0] + 3 * (1 - t) ** 2 * t * p[1] + 3 * (1 - t) * t**2 * p[2] + t**3 * p[3]


def stroke(X, Y, points, start_radius, end_radius=0.0, taper=1.0, samples=18, belly=0.0):
    """A brush stroke along a curve: wide at the start, `end_radius` at the end (0 = sharp tip).
    taper > 1 keeps it wide for longer and sharpens late; < 1 thins early.
    belly > 0 swells the middle (a drop, a lobe). This is the workhorse: tongues of flame,
    arcs of wind, lobes of an explosion, limbs of a splash are all strokes."""
    path = bezier(points, samples) if len(points) in (3, 4) and not isinstance(points, np.ndarray) else np.asarray(points, dtype=float)
    t = np.linspace(0, 1, len(path))
    radii = end_radius + (start_radius - end_radius) * (1 - t**taper) + belly * np.sin(t * math.pi)
    best = np.full(X.shape, 1e9)
    for (ax, ay), (bx, by), ra, rb in zip(path[:-1], path[1:], radii[:-1], radii[1:]):
        dx, dy = bx - ax, by - ay
        length = dx * dx + dy * dy
        h = np.clip(((X - ax) * dx + (Y - ay) * dy) / max(length, 1e-9), 0, 1)
        best = np.minimum(best, np.hypot(X - (ax + h * dx), Y - (ay + h * dy)) - (ra + (rb - ra) * h))
    return best


def polyline(X, Y, points, start_radius, end_radius=None):
    """Straight segments with sharp corners (lightning, cracks, shards)."""
    return stroke(X, Y, np.asarray(points, dtype=float), start_radius, start_radius if end_radius is None else end_radius)


def ring(X, Y, cx, cy, radius, thickness):
    """A circle line: `thickness` is half its width (shock waves, halos, magic circles)."""
    return np.abs(np.hypot(X - cx, Y - cy) - radius) - thickness


def side(X, Y, a, b):
    """Signed distance to the straight line a -> b: negative on its left. Clip a shape with it
    to split it along an edge: the two faces of a crystal, the lit and the shaded side."""
    ax, ay = a
    dx, dy = b[0] - ax, b[1] - ay
    length = math.hypot(dx, dy) or 1.0
    return -((X - ax) * -dy + (Y - ay) * dx) / length


def union(*shapes):
    return np.minimum.reduce(shapes)


def smooth_union(a, b, k=0.08):
    """Union that melts the two shapes into one mass over a distance k (fire, liquid)."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def melt(shapes, k=0.08):
    out = shapes[0]
    for shape in shapes[1:]:
        out = smooth_union(out, shape, k)
    return out


def subtract(a, b):
    """a with b cut out of it."""
    return np.maximum(a, -b)


def clip(a, b):
    """The part of a that is inside b."""
    return np.maximum(a, b)


def inset(shape, amount):
    """The same shape, `amount` further inside (a rim of that width stays outside it)."""
    return shape + amount


def crescent(X, Y, cx, cy, radius, toward, thickness=0.55):
    """A curved sliver hugging a round form: the highlight that follows a curved surface.
    `toward` (radians): which side is the thick, outer side."""
    shift = radius * (1 - thickness)
    return subtract(circle(X, Y, cx, cy, radius), circle(X, Y, cx - math.cos(toward) * shift, cy - math.sin(toward) * shift, radius * 0.96))


# ---------------------------------------------------------------- noise (for restrained edge wobble, never for the shape itself)


def _lattice(coords, sizes, values):
    base = [np.floor(c).astype(int) for c in coords]
    frac = [c - np.floor(c) for c in coords]
    frac = [f * f * (3 - 2 * f) for f in frac]
    out = 0.0
    for corner in itertools.product((0, 1), repeat=len(coords)):
        weight, index = 1.0, []
        for axis, bit in enumerate(corner):
            weight = weight * (frac[axis] if bit else 1 - frac[axis])
            index.append((base[axis] + bit) % sizes[axis])
        out = out + weight * values[tuple(index)]
    return out


def noise(coords, sizes, octaves=3, seed=0, gain=0.5):
    """Fractal value noise in 0..1, periodic with `sizes` cells per axis (coords in cell units)."""
    total, amplitude, norm = 0.0, 1.0, 0.0
    for octave in range(octaves):
        scaled = [n * 2**octave for n in sizes]
        values = np.random.default_rng(seed + octave * 101).random(scaled)
        total = total + amplitude * _lattice([c * 2**octave for c in coords], scaled, values)
        norm += amplitude
        amplitude *= gain
    return total / norm


def wobble(X, Y, shape, amount, cells=5, seed=0):
    """Roughens an edge by `amount`: hand-drawn irregularity. Keep it small (0.01-0.03)."""
    n = noise([(X + 1) / 2 * cells, (Y + 1) / 2 * cells], (cells, cells), 2, seed)
    return shape + (n - 0.5) * 2 * amount


# ---------------------------------------------------------------- painting


def paint(X, layers, edge=None, background=None):
    """Paints tones back to front. layers: [(shape, (r, g, b) in 0..255 or 0..1, opacity=1), ...].
    The silhouette (alpha) is everything any layer covers. Edges are anti-aliased over `edge`
    (default: about 1.5 px). Returns float RGBA, row 0 at the top."""
    edge = edge or 1.5 * abs(float(X[0, 1] - X[0, 0]))
    first = layers[0][1]
    color0 = np.array(first, dtype=float) / (255.0 if max(first) > 1 else 1.0)
    rgba = np.zeros(X.shape + (4,))
    rgba[..., :3] = color0 if background is None else background  # RGB stays defined outside: no dark fringe
    alpha = np.zeros(X.shape)
    for index, layer in enumerate(layers):
        shape, color = layer[0], np.array(layer[1], dtype=float)
        opacity = layer[2] if len(layer) > 2 else 1.0
        color = color / (255.0 if color.max() > 1 else 1.0)
        cover = smoothstep(edge / 2, -edge / 2, shape) * opacity
        rgba[..., :3] = rgba[..., :3] * (1 - cover[..., None]) + color * cover[..., None]
        alpha = np.maximum(alpha, cover)
    rgba[..., 3] = alpha
    return rgba


def mask(X, shape, heat=None, edge=None):
    """White texture for effects that are tinted in the game: alpha = shape, RGB = heat (0.5..1)."""
    edge = edge or 1.5 * abs(float(X[0, 1] - X[0, 0]))
    alpha = smoothstep(edge / 2, -edge / 2, shape)
    value = 0.5 + 0.5 * (np.ones(X.shape) if heat is None else np.clip(heat, 0, 1))
    return np.dstack([value, value, value, alpha])


def border_fade(X, Y, rgba, margin=0.06):
    """Guarantees an empty margin: flipbook frames must not bleed into their neighbours."""
    rgba = rgba.copy()
    FX, FY = grid(X.shape[1], X.shape[0])  # the frame itself, whatever zoom the drawing used
    rgba[..., 3] *= smoothstep(1.0, 1.0 - margin, np.maximum(np.abs(FX), np.abs(FY)))
    return rgba


# ---------------------------------------------------------------- sheets, files, previews


def sheet(frames, columns):
    """Packs equal frames row by row (the order Roblox plays a flipbook)."""
    rows = -(-len(frames) // columns)
    height, width = frames[0].shape[:2]
    out = np.zeros((rows * height, columns * width, 4))
    for index, frame in enumerate(frames):
        row, column = divmod(index, columns)
        out[row * height:(row + 1) * height, column * width:(column + 1) * width] = frame
    return out


def hold(frames, each):
    """Repeats every drawing `each` times: 8 drawings held 2 fill a 4x4 sheet ("on 2s")."""
    return [frame for frame in frames for _ in range(each)]


def write_png(path, rgba):
    data = (np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8)
    height, width, channels = data.shape
    raw = b"".join(b"\x00" + data[y].tobytes() for y in range(height))

    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6 if channels == 4 else 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def write_apng(path, frames, seconds_per_frame, pause_frames=0):
    """Animated PNG (plays in any web browser: drag the file into one). frames: float RGB(A)
    images of equal size. This is how a flipbook is watched at its real speed before publishing."""
    images = [(np.clip(f[..., :3], 0, 1) * 255 + 0.5).astype(np.uint8) for f in frames]
    images += [images[-1]] * pause_frames
    height, width = images[0].shape[:2]

    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)

    out = [b"\x89PNG\r\n\x1a\n", chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)), chunk(b"acTL", struct.pack(">II", len(images), 0))]
    sequence = 0
    for index, image in enumerate(images):
        out.append(chunk(b"fcTL", struct.pack(">IIIIIHHBB", sequence, width, height, 0, 0, max(1, round(seconds_per_frame * 1000)), 1000, 0, 0)))
        sequence += 1
        data = zlib.compress(b"".join(b"\x00" + image[y].tobytes() for y in range(height)), 6)
        if index == 0:
            out.append(chunk(b"IDAT", data))
        else:
            out.append(chunk(b"fdAT", struct.pack(">I", sequence) + data))
            sequence += 1
    out.append(chunk(b"IEND", b""))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(b"".join(out))


LIGHT_GROUND = np.array((203, 206, 214)) / 255.0  # the pale arena floor of the real map
DARK_GROUND = np.array((20, 22, 30)) / 255.0


def over(background, rgba, x=0, y=0, tint=None, opacity=1.0, emission=0.0):
    """Composites a frame on a background image at pixel (x, y) the way Roblox blends a particle:
    emission 0 = normal alpha, 1 = additive. Clips at the borders. In place."""
    height, width = rgba.shape[:2]
    x0, y0 = max(x, 0), max(y, 0)
    x1, y1 = min(x + width, background.shape[1]), min(y + height, background.shape[0])
    if x1 <= x0 or y1 <= y0:
        return
    part = rgba[y0 - y:y1 - y, x0 - x:x1 - x]
    alpha = part[..., 3:4] * opacity
    color = part[..., :3] * (1.0 if tint is None else np.array(tint, dtype=float) / (255.0 if max(tint) > 1 else 1.0))
    background[y0:y1, x0:x1] = background[y0:y1, x0:x1] * (1 - alpha * (1 - emission)) + color * alpha


def resize(rgba, width, height=None, rotation=0.0):
    """Bilinear resample (and rotation in radians, counter-clockwise) for previews and mock-ups."""
    height = height or width
    source_height, source_width = rgba.shape[:2]
    X, Y = grid(width, height)
    c, s = math.cos(rotation), math.sin(rotation)
    sx, sy = X * c + Y * s, -X * s + Y * c
    px = np.clip((sx + 1) / 2 * source_width - 0.5, 0, source_width - 1.001)
    py = np.clip((1 - sy) / 2 * source_height - 0.5, 0, source_height - 1.001)
    x0, y0 = px.astype(int), py.astype(int)
    fx, fy = (px - x0)[..., None], (py - y0)[..., None]
    out = (rgba[y0, x0] * (1 - fx) + rgba[y0, x0 + 1] * fx) * (1 - fy) + (rgba[y0 + 1, x0] * (1 - fx) + rgba[y0 + 1, x0 + 1] * fx) * fy
    out[..., 3] *= (np.abs(sx) <= 1) & (np.abs(sy) <= 1)
    return out


def playback(frames, cell=256, tint=None):
    """Each drawing on the light floor (left) and on dark (right), for write_apng."""
    out = []
    for frame in frames:
        image = np.ones((cell, cell * 2, 3))
        image[:, :cell], image[:, cell:] = LIGHT_GROUND, DARK_GROUND
        sprite = resize(frame, cell)
        over(image, sprite, 0, 0, tint=tint)
        over(image, sprite, cell, 0, tint=tint)
        out.append(image)
    return out


def preview(frames, columns=8, cell=160, tint=None):
    """Every drawing of an asset in play order, on the light arena floor (top) and on dark
    (bottom): what a reviewer looks at. `tint` for white (mask) assets."""
    rows = -(-len(frames) // columns)
    width, height = columns * cell, rows * cell
    out = np.ones((height * 2 + 8, width, 3))
    for band, ground in enumerate((LIGHT_GROUND, DARK_GROUND)):
        area = np.ones((height, width, 3)) * ground
        for index, frame in enumerate(frames):
            row, column = divmod(index, columns)
            over(area, resize(frame, cell), column * cell, row * cell, tint=tint)
        out[band * (height + 8):band * (height + 8) + height] = area
    return np.dstack([out, np.ones(out.shape[:2])])
