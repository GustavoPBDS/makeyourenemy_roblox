"""Fire particle textures for the Fireball (and every later Fire skill), plus reference boards.

Run:  blender --background --python assets/Fireball/generate_textures.py
(Blender is used only for its bundled numpy; nothing here touches bpy.)

Writes, next to this file:
  textures/flame_sheet.png   1024x1024, 4x4 flipbook: one tongue of flame burning in a loop (16 frames)
  textures/ember.png         128x128    one spark
  textures/smoke_sheet.png   512x512,   2x2 sheet: four different puffs
  textures/glow.png          256x256    soft round glow
  textures/shock_ring.png    512x512    broken ring of an impact wave
  textures/flame_trail.png   512x128    streaks for a Trail (tiles along its length)
  textures/fire_burst.png    512x512    radial burst of an explosion
  reference/textures_board.png   every texture tinted with the fire palette, on dark
  reference/stage_*.png          2D mock-ups of the four stages (charge, projectile, impact, burn)

Rules every texture follows (docs/ART_PIPELINE.md):
  * white on transparent: the color comes from the effect (ColorSequence), never from the file;
  * the shape lives in the alpha channel; RGB only says how hot a pixel is (1 = core);
  * RGB is never black where alpha is 0, so no dark fringe appears when Roblox filters it;
  * two or three hard-edged bands instead of a smooth gradient: the cel-shaded, drawn look;
  * nothing touches the border of its cell (flipbook cells must not bleed into each other).
The mock-ups use the same palette as src/client/Vfx/Palettes.luau and are only a
target to compare the game against: they are not screenshots.
"""
import itertools, math, os, struct, zlib
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
TEXTURES = os.path.join(HERE, "textures")
REFERENCE = os.path.join(HERE, "reference")

# src/client/Vfx/Palettes.luau, Fire
CORE, HOT, BODY, EDGE, ASH, SMOKE = [np.array(c) / 255.0 for c in ((255, 246, 222), (255, 214, 110), (255, 138, 44), (222, 60, 26), (96, 24, 14), (46, 38, 36))]
BACKDROP = np.array((18, 20, 28)) / 255.0


# ---------------------------------------------------------------- helpers
def write_png(path, rgba):
    """rgba: float array HxWx4 in 0..1, row 0 at the top."""
    data = (np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8)
    height, width, _ = data.shape
    raw = b"".join(b"\x00" + data[y].tobytes() for y in range(height))

    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    print("wrote", os.path.relpath(path, HERE), f"{width}x{height}")


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


def lattice_noise(coords, sizes, grid):
    """Value noise on a periodic lattice. coords: arrays in lattice units."""
    base = [np.floor(c).astype(int) for c in coords]
    frac = [c - np.floor(c) for c in coords]
    frac = [f * f * (3 - 2 * f) for f in frac]
    out = 0.0
    for corner in itertools.product((0, 1), repeat=len(coords)):
        weight, index = 1.0, []
        for axis, bit in enumerate(corner):
            weight = weight * (frac[axis] if bit else 1 - frac[axis])
            index.append((base[axis] + bit) % sizes[axis])
        out = out + weight * grid[tuple(index)]
    return out


def fbm(coords, sizes, octaves, seed, gain=0.5):
    """Fractal noise in 0..1, periodic with `sizes` lattice cells per axis."""
    total, amplitude, norm = 0.0, 1.0, 0.0
    for octave in range(octaves):
        scaled = [n * 2**octave for n in sizes]
        grid = np.random.default_rng(seed + octave * 101).random(scaled)
        total = total + amplitude * lattice_noise([c * 2**octave for c in coords], scaled, grid)
        norm += amplitude
        amplitude *= gain
    return total / norm


def grid(size_x, size_y=None):
    """x in -1..1 (left to right), y in -1..1 (bottom to top), for an image with row 0 at the top."""
    size_y = size_y or size_x
    xs = (np.arange(size_x) + 0.5) / size_x * 2 - 1
    ys = 1 - (np.arange(size_y) + 0.5) / size_y * 2
    return np.meshgrid(xs, ys)


def texture(heat, alpha):
    """White texture: RGB = how hot (never below 0.5), alpha = shape."""
    rgb = 0.5 + 0.5 * np.clip(heat, 0, 1)
    return np.dstack([rgb, rgb, rgb, np.clip(alpha, 0, 1)])


def bands(field, outer, inner, softness=0.035):
    """Two hard-edged bands (drawn look): returns (heat, alpha)."""
    outer_mask = smoothstep(outer, outer + softness, field)
    inner_mask = smoothstep(inner, inner + softness, field)
    return 0.55 * outer_mask + 0.45 * inner_mask, 0.9 * outer_mask + 0.1 * inner_mask


# ---------------------------------------------------------------- textures
def flame_frame(size, frame, frames, seed=7):
    x, y = grid(size)
    v = np.clip(((y + 1) / 2 - 0.09) / 0.84, 0, 1)  # 0 at the base, 1 at the tip, with a margin inside the cell
    phase = frame / frames
    # Noise that climbs one full period per loop, and changes in time: the loop is seamless.
    cells = (3, 3, 4)
    u_cells = (x + 1) / 2 * cells[0]
    v_cells = (v - phase) * cells[1]
    t_cells = np.full_like(x, phase * cells[2])
    sway = fbm([u_cells, v_cells, t_cells], cells, 3, seed) - 0.5
    lick = fbm([u_cells * 2, v_cells * 2 - phase * cells[1] * 2, t_cells], (cells[0] * 2, cells[1] * 2, cells[2]), 3, seed + 50)

    bent = x + sway * 0.75 * v**1.1  # the higher, the more it wanders
    lowered = v**0.72  # widest in the lower third, round at the base
    half_width = 0.46 * np.sqrt(np.clip(4 * lowered * (1 - lowered), 0, 1)) * (1 - 0.25 * v)
    body = 1 - np.abs(bent) / np.maximum(half_width, 1e-4)
    field = body - lick * (0.2 + 0.95 * v)  # eaten away towards the tip: licks and loose wisps
    heat, alpha = bands(field, 0.02, 0.34)
    inside = ((y + 1) / 2 > 0.09) & ((y + 1) / 2 < 0.93)
    border = smoothstep(1.0, 0.9, np.maximum(np.abs(x), np.abs(y)))
    return texture(heat, alpha * border * inside)


def flame_sheet(cell=256, columns=4):
    frames = columns * columns
    sheet = np.zeros((cell * columns, cell * columns, 4))
    for frame in range(frames):
        row, column = divmod(frame, columns)
        sheet[row * cell:(row + 1) * cell, column * cell:(column + 1) * cell] = flame_frame(cell, frame, frames)
    return sheet


def ember(size=128):
    x, y = grid(size)
    r = np.hypot(x, y * 0.8)
    core = np.exp(-((r / 0.2) ** 2))
    halo = np.exp(-((r / 0.5) ** 2))
    return texture(core, np.clip(core + 0.45 * halo, 0, 1) * smoothstep(1.0, 0.8, np.hypot(x, y)))


def glow(size=256):
    x, y = grid(size)
    r = np.clip(np.hypot(x, y), 0, 1)
    return texture(1 - r, (1 - r) ** 2.2)


def smoke_puff(size, seed):
    x, y = grid(size)
    cells = (4, 4)
    cloud = fbm([(x + 1) / 2 * cells[0], (y + 1) / 2 * cells[1]], cells, 4, seed)
    warp = fbm([(x + 1) / 2 * cells[0], (y + 1) / 2 * cells[1]], cells, 2, seed + 9) - 0.5
    r = np.hypot(x + warp * 0.5, y - warp * 0.4)
    field = (1 - r / 0.85) + (cloud - 0.5) * 0.9
    return texture(0.3 + 0.7 * cloud, smoothstep(0.05, 0.6, field) * smoothstep(1.0, 0.82, np.hypot(x, y)))


def smoke_sheet(cell=256):
    sheet = np.zeros((cell * 2, cell * 2, 4))
    for index in range(4):
        row, column = divmod(index, 2)
        sheet[row * cell:(row + 1) * cell, column * cell:(column + 1) * cell] = smoke_puff(cell, 300 + index * 17)
    return sheet


def polar(size):
    x, y = grid(size)
    return np.hypot(x, y), (np.arctan2(y, x) / (2 * math.pi)) % 1.0


def shock_ring(size=512):
    r, turn = polar(size)
    wobble = fbm([turn * 12], (12,), 3, 21) - 0.5
    breaks = fbm([turn * 16, r * 6], (16, 8), 3, 22)
    radius = 0.8 + wobble * 0.06
    outer = smoothstep(radius + 0.012, radius - 0.012, r)  # crisp leading edge
    inner = smoothstep(radius - 0.2, radius - 0.01, r)  # soft wake behind it
    ring = outer * inner**2.2
    haze = 0.22 * smoothstep(0.25, radius, r) * outer
    alpha = ring * smoothstep(0.3, 0.55, breaks) + haze
    return texture(ring, alpha)


def flame_trail(width=512, height=128):
    x, y = grid(width, height)
    cells = (4, 8)
    u, v = (x + 1) / 2 * cells[0], (y + 1) / 2 * cells[1]
    streaks = fbm([u, v], cells, 3, 31)
    fine = fbm([u * 2, v * 2], (cells[0] * 2, cells[1] * 2), 2, 32)
    envelope = np.sin(np.clip((y + 1) / 2, 0, 1) * math.pi) ** 1.4  # fades to both edges of the ribbon
    field = envelope * (0.2 + 1.5 * streaks) - 0.5 - 0.3 * fine
    heat, alpha = bands(field, 0.0, 0.3, 0.06)
    return texture(heat, alpha * envelope**0.5)


def fire_burst(size=512):
    r, turn = polar(size)
    spikes = fbm([turn * 18], (18,), 3, 41) ** 2.4
    erosion = fbm([turn * 28, r * 5], (28, 8), 2, 42)
    reach = 0.24 + 1.9 * spikes  # how far each tongue goes
    field = 1 - r / np.clip(reach, 0.05, 0.94) - erosion * 0.3 * r
    heat, alpha = bands(field, 0.02, 0.4)
    return texture(heat, alpha * smoothstep(1.0, 0.9, r))


# ---------------------------------------------------------------- reference boards
def sprite(tex, size, rotation=0.0):
    """Texture resampled to size x size and rotated (radians), bilinear."""
    height, width, _ = tex.shape
    x, y = grid(size)
    cos, sin = math.cos(rotation), math.sin(rotation)
    sx, sy = x * cos - y * sin, x * sin + y * cos
    px = np.clip((sx + 1) / 2 * width - 0.5, 0, width - 1.001)
    py = np.clip((1 - sy) / 2 * height - 0.5, 0, height - 1.001)
    x0, y0 = px.astype(int), py.astype(int)
    fx, fy = (px - x0)[..., None], (py - y0)[..., None]
    out = (tex[y0, x0] * (1 - fx) + tex[y0, x0 + 1] * fx) * (1 - fy) + (tex[y0 + 1, x0] * (1 - fx) + tex[y0 + 1, x0 + 1] * fx) * fy
    out[..., 3] *= (np.hypot(sx, sy) <= 1.42) & (np.abs(sx) <= 1) & (np.abs(sy) <= 1)
    return out


def stamp(canvas, tex, centre, size, color, opacity=1.0, emission=1.0, rotation=0.0):
    """Draws a tinted particle the way Roblox blends it: emission 1 = additive, 0 = normal alpha."""
    size = max(2, int(size))
    particle = sprite(tex, size, rotation)
    left, top = int(centre[0] - size / 2), int(centre[1] - size / 2)
    x0, y0 = max(left, 0), max(top, 0)
    x1, y1 = min(left + size, canvas.shape[1]), min(top + size, canvas.shape[0])
    if x1 <= x0 or y1 <= y0:
        return
    part = particle[y0 - top:y1 - top, x0 - left:x1 - left]
    alpha = part[..., 3:4] * opacity
    region = canvas[y0:y1, x0:x1]
    canvas[y0:y1, x0:x1] = region * (1 - alpha * (1 - emission)) + part[..., :3] * color * alpha


def cell_of(sheet, index, columns):
    cell = sheet.shape[0] // columns
    row, column = divmod(index, columns)
    return sheet[row * cell:(row + 1) * cell, column * cell:(column + 1) * cell]


def ramp(t, stops):
    """Color along a list of (time, color)."""
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            k = 0 if t1 == t0 else (t - t0) / (t1 - t0)
            return c0 * (1 - k) + c1 * k
    return stops[-1][1]


def canvas(width, height):
    return np.ones((height, width, 3)) * BACKDROP


def save_board(name, image):
    write_png(os.path.join(REFERENCE, name), np.dstack([np.clip(image, 0, 1), np.ones(image.shape[:2])]))


def boards(tex):
    rng = np.random.default_rng(5)
    flames = [cell_of(tex["flame_sheet"], i, 4) for i in range(16)]
    puffs = [cell_of(tex["smoke_sheet"], i, 2) for i in range(4)]
    flame_ramp = [(0, HOT), (0.4, BODY), (0.8, EDGE), (1, ASH)]

    # Every texture, tinted, on dark.
    board = canvas(256 * 7, 256 * 2)
    for index, (item, color) in enumerate([(flames[0], BODY), (flames[5], HOT), (flames[10], EDGE), (tex["ember"], HOT), (puffs[0], SMOKE * 3.2), (puffs[2], SMOKE * 3.2), (tex["glow"], CORE)]):
        stamp(board, item, (128 + 256 * index, 128), 236, color, emission=0.8)
    for index, (item, color) in enumerate([(tex["shock_ring"], HOT), (tex["fire_burst"], BODY)]):
        stamp(board, item, (256 + 512 * index, 384), 250, color, emission=0.8)
    trail = tex["flame_trail"]
    tinted = canvas(512, 128)
    tinted = tinted * (1 - trail[..., 3:4] * 0.2) + trail[..., :3] * BODY * trail[..., 3:4]
    board[320:448, 1088:1600] = tinted
    save_board("textures_board.png", board)

    # Stage 1: charge. Embers pulled into the palm, a kindling flame, the ball growing.
    for step, growth in enumerate((0.25, 0.6, 1.0)):
        image = canvas(512, 512)
        centre = np.array((256.0, 280.0))
        for _ in range(int(26 * growth) + 8):  # embers on their way in
            angle, distance = rng.uniform(0, 2 * math.pi), rng.uniform(60, 190)
            position = centre + distance * np.array((math.cos(angle), math.sin(angle)))
            stamp(image, tex["ember"], position, rng.uniform(10, 22), ramp(1 - distance / 190, [(0, EDGE), (0.5, BODY), (1, HOT)]))
        stamp(image, tex["glow"], centre, 190 * growth, ramp(growth, [(0, BODY), (0.5, HOT), (1, CORE)]), opacity=0.7)
        for _ in range(int(9 * growth) + 3):
            age = rng.uniform(0, 1)
            offset = np.array((rng.normal(0, 16 * growth + 4), -age * 70 * growth + rng.normal(0, 10)))
            stamp(image, flames[rng.integers(16)], centre + offset, (50 + 60 * growth) * (1 - 0.6 * age), ramp(age, [(0, HOT), (0.5, BODY), (1, EDGE)]), opacity=0.8 - 0.5 * age, emission=0.5, rotation=rng.normal(0, 0.3))
        save_board(f"stage_1_charge_{step + 1}.png", image)

    # Stage 2: projectile, flying to the right. Core, ragged shell, tail, embers, a little smoke.
    image = canvas(1024, 384)
    head = np.array((800.0, 192.0))
    for _ in range(9):  # smoke first: it sits behind everything
        age = rng.uniform(0.3, 1)
        stamp(image, puffs[rng.integers(4)], head - np.array((age * 560, rng.normal(0, 16) - age * 14)), 90 + 110 * age, SMOKE * 2.2, opacity=0.3 * (1 - age) + 0.06, emission=0.0, rotation=rng.uniform(0, 6))
    strip = tex["flame_trail"]
    for index in range(7):  # the trail narrows and cools behind the sphere
        age = index / 7
        stamp(image, strip[:, 96:224], head - np.array((60 + index * 62, 0)), 128 * (1 - 0.8 * age), ramp(age, [(0, HOT), (0.4, BODY), (1, EDGE)]), opacity=0.28 * (1 - age), emission=0.85)
    for _ in range(46):
        age = rng.uniform(0, 1)
        position = head - np.array((30 + age * 420 + rng.normal(0, 12), rng.normal(0, 14 + 20 * age) + age * 16))
        stamp(image, flames[rng.integers(16)], position, 120 * (1 - 0.75 * age) + 14, ramp(age, flame_ramp), opacity=0.8 * (1 - age) ** 0.7, emission=0.5, rotation=-math.pi / 2 + rng.normal(0, 0.5))
    for _ in range(40):
        age = rng.uniform(0, 1)
        position = head - np.array((age * 560 + rng.normal(0, 10), rng.normal(0, 30 + 40 * age) - age * age * 120))
        stamp(image, tex["ember"], position, rng.uniform(8, 18) * (1 - 0.5 * age), ramp(age, [(0, HOT), (0.5, BODY), (1, EDGE)]), opacity=1 - 0.6 * age)
    for _ in range(11):  # the shell: flames wrapped around the core and swept back
        lean = rng.normal(0, 0.55)
        offset = np.array((-18 + rng.normal(0, 10), -math.sin(lean) * 34))
        stamp(image, flames[rng.integers(16)], head + offset, rng.uniform(96, 128), ramp(rng.uniform(0, 1), [(0, HOT), (1, BODY)]), opacity=0.8, emission=0.45, rotation=-math.pi / 2 + lean)
    stamp(image, tex["glow"], head + np.array((14, 0)), 120, CORE, opacity=0.9)
    save_board("stage_2_projectile.png", image)

    # Stage 3: impact, three moments. Flash, fire thrown out, ring, embers falling, smoke.
    for step, age in enumerate((0.08, 0.35, 0.8)):
        image = canvas(640, 640)
        centre = np.array((320.0, 320.0))
        reach = 1 - (1 - age) ** 3  # fast out, then stopped by the drag
        for _ in range(7):
            angle = rng.uniform(0, 2 * math.pi)
            position = centre + (40 + 120 * reach) * np.array((math.cos(angle), math.sin(angle))) - np.array((0, age * 50))
            stamp(image, puffs[rng.integers(4)], position, 150 + 170 * age, SMOKE * 2.4, opacity=0.32 * (1 - age * 0.6) * smoothstep(0.05, 0.3, age), emission=0.0, rotation=rng.uniform(0, 6))
        stamp(image, tex["shock_ring"], centre, 120 + 500 * reach, ramp(age, [(0, CORE), (1, BODY)]), opacity=max(0.0, 0.9 - 2.2 * age), emission=0.6)
        stamp(image, tex["fire_burst"], centre, 150 + 380 * reach, ramp(age, [(0, HOT), (1, BODY)]), opacity=max(0.0, 0.9 - 2.4 * age), emission=0.6, rotation=1.1)
        for index in range(20):  # tongues of fire thrown outwards, tips leading
            angle = index / 20 * 2 * math.pi + rng.normal(0, 0.2)
            position = centre + rng.uniform(50, 190) * reach * np.array((math.cos(angle), math.sin(angle)))
            stamp(image, flames[rng.integers(16)], position, 70 + 90 * math.sin(min(age * 2.2, 1) * math.pi / 2) * (1 - 0.5 * age), ramp(age, [(0, CORE), (0.15, HOT), (0.45, BODY), (0.8, EDGE), (1, ASH)]), opacity=max(0.0, 0.85 - age**1.5), emission=0.5, rotation=angle + math.pi / 2)
        for _ in range(34):
            angle = rng.uniform(0, 2 * math.pi)
            distance = rng.uniform(120, 330) * reach
            position = centre + distance * np.array((math.cos(angle), math.sin(angle))) + np.array((0, age * age * 150))
            stamp(image, tex["ember"], position, rng.uniform(10, 22) * (1 - 0.5 * age), ramp(age, [(0, CORE), (0.2, HOT), (0.6, BODY), (1, EDGE)]), opacity=1 - 0.5 * age)
        stamp(image, tex["glow"], centre, 420, CORE, opacity=max(0.0, 0.9 - age * 9))
        save_board(f"stage_3_impact_{step + 1}.png", image)

    # Stage 4: burn on an enemy. Small flames and rising embers; the body stays readable.
    image = canvas(512, 640)
    body = np.array((0.16, 0.17, 0.22))
    for left, top, right, bottom in ((196, 110, 316, 220), (166, 226, 346, 420), (110, 232, 160, 410), (352, 232, 402, 410), (176, 426, 250, 600), (262, 426, 336, 600)):
        image[top:bottom, left:right] = body
    for left, top, right, bottom in ((166, 226, 346, 420), (196, 110, 316, 220), (110, 232, 160, 410), (262, 426, 336, 600)):
        for _ in range(7):
            age = rng.uniform(0, 1)
            position = np.array((rng.uniform(left, right), rng.uniform(top, bottom) - age * 46))
            stamp(image, flames[rng.integers(16)], position, 74 * (1 - 0.5 * age), ramp(age, [(0, HOT), (0.4, BODY), (1, EDGE)]), opacity=0.7 * (1 - 0.6 * age), emission=0.7, rotation=rng.normal(0, 0.25))
        for _ in range(5):
            age = rng.uniform(0, 1)
            stamp(image, tex["ember"], (rng.uniform(left, right), rng.uniform(top, bottom) - age * 110), rng.uniform(8, 14), ramp(age, [(0, HOT), (1, EDGE)]), opacity=1 - 0.6 * age)
    save_board("stage_4_burn.png", image)


def main():
    tex = {
        "flame_sheet": flame_sheet(),
        "ember": ember(),
        "smoke_sheet": smoke_sheet(),
        "glow": glow(),
        "shock_ring": shock_ring(),
        "flame_trail": flame_trail(),
        "fire_burst": fire_burst(),
    }
    for name, image in tex.items():
        write_png(os.path.join(TEXTURES, name + ".png"), image)
    boards(tex)


main()
