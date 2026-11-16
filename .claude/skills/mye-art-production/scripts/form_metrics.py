"""Measures the FORM of an effect so a drawing can be compared with the reference by numbers, not
only by eye. Same measures for a reference (consecutive frames of a clip) and for our sheets.

  blender --background --python form_metrics.py -- \
      --set ref    "<folder of frames from clip_frames.py --save-frames>" --key notblue --exclude 0.6,0.6,1,1 \
      --set gen1   assets/VfxLibrary/textures/fire_comet.png --grid 4 \
      --set proto  assets/VfxLibrary/prototypes/fire/out/fire3_view90.png --grid 4 --count 12       --set protoC assets/VfxLibrary/prototypes/fire/out/fire4_flight_a90.png --grid 4 --first 3 --count 12 \
      --out <temp folder>

Per set (one silhouette per drawing; the biggest connected mass, holes filled):
  solidity     area / area of its convex hull. Low = big bays and arms (negative space).
  symmetry     best overlap of the silhouette with its own mirror image, over axes every 15 degrees
               through its centre (1 = perfectly symmetric). Lower = more asymmetric.
  change       1 - overlap between consecutive drawings, centres aligned (translation removed).
               How much the shape is redrawn from one drawing to the next.
  patches      share of the interior (edge excluded) clearly darker than the body. The internal shapes.
  elongation   short / long axis of the silhouette (1 = round, low = stretched). Its RANGE over a
               cycle shows squash and stretch.
  touches      drawings whose silhouette touches the frame border: their solidity is not reliable.
Keys: "alpha" (our sheets), "notblue" (a reference on a blue sky: fire = not blue), "notwhite".
--exclude x0,y0,x1,y1 (0..1, several allowed) blanks a region first: the character, a logo.
--first N skips the first N cells of a sheet (iteration C sheets start with 3 launch cells).
Writes <out>/form_metrics.json and <out>/form_masks.png (every silhouette, one row per set).
Reference frames are study material: keep --out outside Git.
"""
import argparse, json, math, os, sys
from collections import deque
from pathlib import Path

import bpy
import numpy as np

WORK = 128  # silhouettes are measured on a 128 px square


def arguments():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    sets, current, rest = [], None, []
    index = 0
    while index < len(argv):
        token = argv[index]
        if token == '--set':
            current = {'label': argv[index + 1], 'path': argv[index + 2], 'key': None, 'grid': 1, 'count': None, 'first': 0, 'exclude': []}
            sets.append(current)
            index += 3
        elif token in ('--key', '--grid', '--count', '--first', '--exclude') and current is not None:
            value = argv[index + 1]
            if token == '--exclude':
                current['exclude'].append([float(v) for v in value.split(',')])
            elif token == '--key':
                current['key'] = value
            else:
                current[token[2:]] = int(value)
            index += 2
        else:
            rest.append(token)
            index += 1
    parser = argparse.ArgumentParser()
    parser.add_argument('--out', required=True)
    return sets, parser.parse_args(rest)


def load(path):
    image = bpy.data.images.load(str(path))
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    return pixels.reshape(height, width, 4)[::-1]  # top row first


def frames_of(spec):
    path = Path(spec['path']).resolve()  # Blender reads relative paths from its own folder, not the cwd
    if path.is_dir():
        return [load(p) for p in sorted(path.glob('*.png'))]
    sheet = load(path)
    grid = spec['grid']
    cell = sheet.shape[0] // grid
    frames = [sheet[r * cell:(r + 1) * cell, c * cell:(c + 1) * cell] for r in range(grid) for c in range(grid)]
    frames = frames[spec['first']:]
    return frames[:spec['count'] or len(frames)]


def resize(image, size):
    height, width = image.shape[:2]
    ys = (np.arange(size) + 0.5) * height / size
    xs = (np.arange(size) + 0.5) * width / size
    return image[np.clip(ys.astype(int), 0, height - 1)][:, np.clip(xs.astype(int), 0, width - 1)]


def raw_mask(frame, key):
    r, g, b, a = frame[..., 0], frame[..., 1], frame[..., 2], frame[..., 3]
    if key == 'notblue':
        return (r > b + 0.05) & (r > 0.35)
    if key == 'notwhite':
        return (np.minimum(np.minimum(r, g), b) < 0.85)
    return a > 0.5


def flood(mask, seeds):
    """Pixels of `mask` connected (4-neighbours) to any seed."""
    reached = np.zeros_like(mask)
    queue = deque()
    for y, x in seeds:
        if mask[y, x] and not reached[y, x]:
            reached[y, x] = True
            queue.append((y, x))
    height, width = mask.shape
    while queue:
        y, x = queue.popleft()
        for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
            if 0 <= ny < height and 0 <= nx < width and mask[ny, nx] and not reached[ny, nx]:
                reached[ny, nx] = True
                queue.append((ny, nx))
    return reached


def largest_component(mask):
    remaining, best = mask.copy(), np.zeros_like(mask)
    while remaining.any():
        y, x = np.argwhere(remaining)[0]
        part = flood(remaining, [(y, x)])
        if part.sum() > best.sum():
            best = part
        remaining &= ~part
    return best


def fill_holes(mask):
    height, width = mask.shape
    border = [(y, x) for y in range(height) for x in (0, width - 1)] + [(y, x) for x in range(width) for y in (0, height - 1)]
    outside = flood(~mask, border)
    return ~outside


def hull_area(points):
    points = sorted(set(map(tuple, points)))
    if len(points) < 3:
        return 0.0

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in points:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(points):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    hull = lower[:-1] + upper[:-1]
    return 0.5 * abs(sum(hull[i][0] * hull[i - 1][1] - hull[i - 1][0] * hull[i][1] for i in range(len(hull))))


def corners(mask):
    """Pixel corner points of the mask (so the hull encloses whole pixels)."""
    ys, xs = np.nonzero(mask)
    return np.concatenate([np.stack([xs + dx, ys + dy], axis=1) for dx in (0, 1) for dy in (0, 1)])


def shifted(mask, dy, dx):
    out = np.zeros_like(mask)
    height, width = mask.shape
    ys, xs = np.nonzero(mask)
    ys, xs = ys + dy, xs + dx
    keep = (ys >= 0) & (ys < height) & (xs >= 0) & (xs < width)
    out[ys[keep], xs[keep]] = True
    return out


def iou(a, b):
    union = (a | b).sum()
    return float((a & b).sum() / union) if union else 1.0


def mirrored(mask, angle):
    ys, xs = np.nonzero(mask)
    cy, cx = ys.mean(), xs.mean()
    c, s = math.cos(2 * angle), math.sin(2 * angle)
    dx, dy = xs - cx, ys - cy
    mx, my = np.round(cx + dx * c + dy * s).astype(int), np.round(cy + dx * s - dy * c).astype(int)
    out = np.zeros_like(mask)
    keep = (mx >= 0) & (mx < mask.shape[1]) & (my >= 0) & (my < mask.shape[0])
    out[my[keep], mx[keep]] = True
    return out


def measure(frame, key, exclude):
    frame = resize(frame, WORK)
    mask = raw_mask(frame, key)
    for x0, y0, x1, y1 in exclude:
        mask[round(y0 * WORK):round(y1 * WORK), round(x0 * WORK):round(x1 * WORK)] = False
    mask = fill_holes(largest_component(mask))
    area = float(mask.sum())
    solidity = area / max(hull_area(corners(mask)), 1.0)
    symmetry = max(iou(mask, mirrored(mask, math.radians(a))) for a in range(0, 180, 15))
    touches = bool(mask[0].any() or mask[-1].any() or mask[:, 0].any() or mask[:, -1].any())
    inner = mask.copy()
    for _ in range(3):  # leave the edge and its falloff out of the interior
        inner = inner & np.roll(inner, 1, 0) & np.roll(inner, -1, 0) & np.roll(inner, 1, 1) & np.roll(inner, -1, 1)
    lum = 0.299 * frame[..., 0] + 0.587 * frame[..., 1] + 0.114 * frame[..., 2]
    patches = float((lum[inner] < 0.8 * np.median(lum[inner])).mean()) if inner.any() else 0.0
    ys, xs = np.nonzero(mask)
    spread = np.linalg.eigvalsh(np.cov(np.stack([xs, ys]).astype(float)))
    elongation = float(math.sqrt(max(spread[0], 1e-9) / max(spread[1], 1e-9)))  # 1 = round, low = stretched
    return mask, {'solidity': solidity, 'symmetry': symmetry, 'patches': patches, 'elongation': elongation, 'touches': touches, 'area': area}


def summary(values):
    return {'mean': float(np.mean(values)), 'min': float(np.min(values)), 'max': float(np.max(values))} if values else None


def main():
    sets, args = arguments()
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    report, rows = {}, []
    for spec in sets:
        frames = frames_of(spec)
        key = spec['key'] or ('alpha' if Path(spec['path']).suffix == '.png' and not Path(spec['path']).is_dir() else 'notblue')
        masks, per = [], []
        for frame in frames:
            mask, values = measure(frame, key, spec['exclude'])
            masks.append(mask)
            per.append(values)
        changes = []
        for a, b in zip(masks, masks[1:]):
            ya, xa = np.argwhere(a).mean(axis=0)
            yb, xb = np.argwhere(b).mean(axis=0)
            changes.append(1 - iou(a, shifted(b, round(ya - yb), round(xa - xb))))
        clean = [p for p in per if not p['touches']]
        report[spec['label']] = {
            'drawings': len(frames),
            'solidity': summary([p['solidity'] for p in clean]),
            'symmetry': summary([p['symmetry'] for p in per]),
            'change': summary(changes),
            'patches': summary([p['patches'] for p in per]),
            'elongation': summary([p['elongation'] for p in per]),
            'touching_border': sum(p['touches'] for p in per),
        }
        rows.append(masks)
        r = report[spec['label']]
        line = f"{spec['label']:<10} n={len(frames):<3}"
        for name in ('solidity', 'symmetry', 'change', 'patches', 'elongation'):
            line += f"  {name} {r[name]['mean']:.2f} [{r[name]['min']:.2f}-{r[name]['max']:.2f}]" if r[name] else f'  {name} -'
        print(line + f"  touching {r['touching_border']}")
    with open(out / 'form_metrics.json', 'w', encoding='utf-8') as handle:
        json.dump(report, handle, indent=2)
    columns = max(len(r) for r in rows)
    cell = 72
    board = np.full((len(rows) * (cell + 4), columns * (cell + 4)), 0.12, dtype=np.float32)
    for row, masks in enumerate(rows):
        for column, mask in enumerate(masks):
            board[row * (cell + 4):row * (cell + 4) + cell, column * (cell + 4):column * (cell + 4) + cell] = resize(mask.astype(np.float32)[..., None], cell)[..., 0]
    image = bpy.data.images.new('masks', board.shape[1], board.shape[0], alpha=False)
    rgba = np.dstack([board[::-1]] * 3 + [np.ones_like(board)])
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw = str(out / 'form_masks.png')
    image.file_format = 'PNG'
    image.save()
    print('wrote', out / 'form_metrics.json', 'and form_masks.png')


main()
