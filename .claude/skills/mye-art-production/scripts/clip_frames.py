"""Consecutive frames of a local reference clip as one contact sheet, to study TIMING.
The sheets of the ArtLibrary sample one frame every 0.2-0.6 s: they show shapes, not motion.
This shows every frame (or every Nth) of a short stretch, so holds, spacing and the number of
drawings per second can be counted. Uses Blender's own video decoder; installs nothing.

  blender --background --python clip_frames.py -- --clip <file.mp4> --start 5.65 --frames 24 --out <temp dir>
  blender --background --python clip_frames.py -- --id FS-12 --start 5.65 --frames 24 --out <temp dir>

  --clip    video file; or --id: an ArtLibrary id whose record has a clip (found like select_refs.py)
  --start   seconds from the start of the clip (the sheet labels of the library give them)
  --frames  how many frames (default 24 = one second of anime); --step N takes every Nth frame
  --columns cells per row (default 8); --width of one cell in pixels (default 320)
  --crop    x0,y0,x1,y1 in 0..1 of the frame, to enlarge the effect (default: whole frame)
  --save-frames  also write each cropped frame as its own PNG (input of form_metrics.py)
  --out     temporary folder of the session. Refused inside a Git worktree.
Writes <out>/<name>_t<start>_n<frames>.jpg and prints the clip's frames per second.
Each cell has a mark in its top-left corner: white where the picture changed from the previous
cell, dark where it is (almost) the same drawing held. Count the marks to read "on 1s/2s/3s".

Study material only: never a texture, never committed, never redistributed; delete after use.
"""
import argparse, json, os, sys
from pathlib import Path

import bpy
import numpy as np


def arguments():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--clip')
    parser.add_argument('--id')
    parser.add_argument('--start', type=float, default=0.0)
    parser.add_argument('--frames', type=int, default=24)
    parser.add_argument('--step', type=int, default=1)
    parser.add_argument('--columns', type=int, default=8)
    parser.add_argument('--width', type=int, default=320)
    parser.add_argument('--crop', default='0,0,1,1')
    parser.add_argument('--save-frames', action='store_true', help='also write every cropped frame as its own PNG (for form_metrics.py)')
    parser.add_argument('--out', required=True)
    return parser.parse_args(argv)


def library_root():
    explicit = os.environ.get('MYE_ART_LIBRARY')
    for p in ([Path(explicit)] if explicit else [q / 'MakeYourEnemy-ArtLibrary' for q in (Path.cwd(), *Path.cwd().parents, *Path(__file__).resolve().parents)]):
        if (p / 'INDEX.json').is_file():
            return p
    raise SystemExit('ArtLibrary não encontrada; use --clip ou MYE_ART_LIBRARY.')


def clip_of(identifier):
    root = library_root()
    for index in [root / 'INDEX.json', *sorted(root.glob('elements/*/*/INDEX.json'))]:
        data = json.loads(index.read_text(encoding='utf-8-sig'))
        items = data if isinstance(data, list) else next((v for v in data.values() if isinstance(v, list)), [])
        for item in items:
            if isinstance(item, dict) and item.get('id') == identifier and item.get('clip'):
                for base in (index.parent, root):
                    if (base / item['clip']).is_file():
                        return base / item['clip']
    raise SystemExit(f'{identifier}: sem clipe local no índice.')


def main():
    args = arguments()
    out = Path(args.out).resolve()
    if any((parent / '.git').exists() for parent in (out, *out.parents)):
        raise SystemExit('--out fica dentro de um repositório Git: use uma pasta temporária da sessão.')
    clip = Path(args.clip) if args.clip else clip_of(args.id)
    out.mkdir(parents=True, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    editor = scene.sequence_editor_create()
    strips = editor.strips if hasattr(editor, 'strips') else editor.sequences
    strip = strips.new_movie('clip', str(clip), channel=1, frame_start=1)
    fps = strip.fps
    source_width, source_height = strip.elements[0].orig_width, strip.elements[0].orig_height
    scene.render.fps = max(1, round(fps))
    scene.render.fps_base = scene.render.fps / fps
    x0, y0, x1, y1 = (float(v) for v in args.crop.split(','))
    scale = args.width / (source_width * (x1 - x0))
    scene.render.resolution_x = max(8, round(source_width * scale))
    scene.render.resolution_y = max(8, round(source_height * scale))
    scene.render.resolution_percentage = 100
    # The video must be scaled to the render size. Without this Blender keeps it at 1:1 and the render
    # shows only the centre of the frame: every study made with this tool before 2026-11-16 saw a
    # centre crop at native resolution, not the whole picture (docs/art-production/GENERATION_2.md).
    strip.transform.scale_x = strip.transform.scale_y = scene.render.resolution_x / source_width
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'Standard'
    scene.render.use_sequencer = True

    cells = []
    first = 1 + round(args.start * fps)
    for index in range(args.frames):
        frame = first + index * args.step
        scene.frame_set(frame)
        path = out / f'_frame_{index:03d}.png'
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(str(path))
        width, height = image.size
        pixels = np.empty(width * height * 4, dtype=np.float32)
        image.pixels.foreach_get(pixels)
        bpy.data.images.remove(image)
        path.unlink()
        full = pixels.reshape(height, width, 4)[::-1]  # top row first
        cells.append(full[round(y0 * height):round(y1 * height), round(x0 * width):round(x1 * width), :3].copy())
        if args.save_frames:
            cell = cells[-1]
            saved = bpy.data.images.new('frame', cell.shape[1], cell.shape[0], alpha=False)
            saved.pixels.foreach_set(np.dstack([cell[::-1], np.ones(cell.shape[:2], dtype=np.float32)]).ravel())
            saved.filepath_raw = str(out / f'{clip.stem}_t{args.start:g}_{index:03d}.png')
            saved.file_format = 'PNG'
            saved.save()
            bpy.data.images.remove(saved)

    # Mark each cell: did the picture change from the previous one?
    changes = []
    for index, cell in enumerate(cells):
        changed = index == 0 or float(np.abs(cell - cells[index - 1]).mean()) > 0.004
        changes.append(changed)
        cell[2:14, 2:14] = 1.0 if changed else 0.15
    height, width = cells[0].shape[:2]
    rows = -(-len(cells) // args.columns)
    sheet = np.full((rows * (height + 4), args.columns * (width + 4), 3), 0.07, dtype=np.float32)
    for index, cell in enumerate(cells):
        row, column = divmod(index, args.columns)
        sheet[row * (height + 4):row * (height + 4) + height, column * (width + 4):column * (width + 4) + width] = cell
    result = bpy.data.images.new('sheet', sheet.shape[1], sheet.shape[0], alpha=False)
    result.pixels.foreach_set(np.dstack([sheet[::-1], np.ones(sheet.shape[:2], dtype=np.float32)]).ravel())
    target = out / f'{clip.stem}_t{args.start:g}_n{args.frames}.jpg'
    result.filepath_raw = str(target)
    result.file_format = 'JPEG'
    result.save()
    drawings = sum(changes)
    seconds = args.frames * args.step / fps
    print(f'CLIP {clip.name}: {fps:.3f} fps, {source_width}x{source_height}')
    print(f'SHEET {target}')
    print(f'CHANGES {"".join("X" if c else "." for c in changes)}  ({drawings} pictures in {seconds:.2f} s = {drawings / seconds:.1f} per second)')


main()
