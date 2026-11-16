"""Opens selected pages of the local Yoshida PDF as images, for sessions without a PDF renderer.
Read-only on the PDF, no network. Project tool (not part of the ArtPipeline package).

With Blender (recommended: one image per page, so one read per page):
  blender --background --python yoshida_pages.py -- --id Y-F04 --out <temp dir>
  blender --background --python yoshida_pages.py -- --pages 4 21 22 --out <temp dir>
With plain Python (no decoder available: writes the 4-5 strips the scan stores per page):
  python -I -X utf8 yoshida_pages.py --id Y-F04 --out <temp dir>

  --id     ids of references/YOSHIDA_INDEX.md (comma separated); their page ranges are read from it
  --pages  physical page numbers (1-based), as shown by a PDF reader
  --max    with --id: open at most this many pages of the range, evenly spread (default 4)
  --pdf    the file; default MYE_YOSHIDA_PDF, else <ArtLibrary>/Books/Yoshida-Drawing-Anime-Effects.pdf
  --out    a temporary folder of the session. Refused inside a Git worktree.

Rules (references/YOSHIDA_INDEX.md, references/PROJECT.md): ask only for the pages the task
needs; delete the folder when the study is done; the pages are study material, never a texture,
never committed, never redistributed. In the brief, cite only pages that were really opened.
"""
import argparse, os, re, struct, sys, zlib
from pathlib import Path

try:
    import bpy  # noqa: F401
    import numpy as np
    IN_BLENDER = True
except ImportError:
    IN_BLENDER = False

HERE = Path(__file__).resolve().parent


def arguments():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ([] if IN_BLENDER else sys.argv[1:])
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--id', default='')
    parser.add_argument('--pages', type=int, nargs='*', default=[])
    parser.add_argument('--max', type=int, default=4)
    parser.add_argument('--pdf')
    parser.add_argument('--out', required=True)
    return parser.parse_args(argv)


def find_pdf(explicit):
    candidates = [explicit, os.environ.get('MYE_YOSHIDA_PDF')]
    library = os.environ.get('MYE_ART_LIBRARY')
    roots = [Path(library)] if library else [p / 'MakeYourEnemy-ArtLibrary' for p in (Path.cwd(), *Path.cwd().parents, *HERE.parents)]
    candidates += [r / 'Books' / 'Yoshida-Drawing-Anime-Effects.pdf' for r in roots]
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return Path(candidate)
    raise SystemExit('PDF não encontrado: use --pdf, MYE_YOSHIDA_PDF ou Books/ dentro da ArtLibrary.')


def pages_of(ids, limit):
    """Physical pages for index ids, read from YOSHIDA_INDEX.md ("| Y-F04 | 21–22 | ...")."""
    table = (HERE.parent / 'references' / 'YOSHIDA_INDEX.md').read_text(encoding='utf-8')
    pages = []
    for name in ids:
        row = re.search(r'\|\s*' + re.escape(name) + r'\s*\|\s*(\d+)(?:\s*[–-]\s*(\d+))?\s*\|', table)
        if not row:
            raise SystemExit(f'{name} não está em YOSHIDA_INDEX.md')
        first, last = int(row.group(1)), int(row.group(2) or row.group(1))
        span = list(range(first, last + 1))
        if len(span) > limit:  # evenly spread, always with the first page (heading and timing)
            span = sorted({span[round(i * (len(span) - 1) / (limit - 1))] for i in range(limit)}) if limit > 1 else span[:1]
        pages += span
    return pages


class Pdf:
    """Just enough PDF to reach the images of a page (uncompressed object table)."""

    def __init__(self, path):
        self.data = Path(path).read_bytes()
        self.offsets = {int(m.group(1)): m.end() for m in re.finditer(rb'(?<![0-9])(\d+)\s+0\s+obj\b', self.data)}
        root = int(re.search(rb'/Root\s+(\d+)\s+0\s+R', self.data).group(1))
        self.pages = []
        self._walk(int(re.search(rb'/Pages\s+(\d+)\s+0\s+R', self.head(root)).group(1)))

    def body(self, number):
        start = self.offsets[number]
        return self.data[start:self.data.find(b'endobj', start)]

    def head(self, number):
        chunk = self.body(number)
        stream = chunk.find(b'stream')
        return chunk if stream < 0 else chunk[:stream]

    def _walk(self, number):
        head = self.head(number)
        if re.search(rb'/Type\s*/Pages\b', head):
            for kid in re.findall(rb'(\d+)\s+0\s+R', re.search(rb'/Kids\s*\[(.*?)\]', head, re.S).group(1)):
                self._walk(int(kid))
        else:
            self.pages.append(number)

    def stream(self, number):
        chunk = self.body(number)
        head = chunk[:chunk.find(b'stream')]
        start = chunk.find(b'stream') + 6
        start += 2 if chunk[start:start + 2] == b'\r\n' else 1
        length = re.search(rb'/Length\s+(\d+)(\s+0\s+R)?', head)
        size = int(length.group(1))
        if length.group(2):
            size = int(re.search(rb'(\d+)', self.body(size)).group(1))
        return head, chunk[start:start + size]

    def images(self, page):
        """[(extension, bytes)] top to bottom, for a 1-based physical page."""
        head = self.head(self.pages[page - 1])
        resources = re.search(rb'/Resources\s+(\d+)\s+0\s+R', head)
        head = self.head(int(resources.group(1))) if resources else head
        inline = re.search(rb'/XObject\s*<<(.*?)>>', head, re.S)
        if inline:
            listing = inline.group(1)
        else:
            reference = re.search(rb'/XObject\s+(\d+)\s+0\s+R', head)
            listing = self.head(int(reference.group(1))) if reference else b''
        out = []
        for number in re.findall(rb'(\d+)\s+0\s+R', listing):
            info, data = self.stream(int(number))
            if not re.search(rb'/Subtype\s*/Image', info):
                continue
            if b'/DCTDecode' in info:
                out.append(('jpg', data))
            elif b'/FlateDecode' in info:
                width = int(re.search(rb'/Width\s+(\d+)', info).group(1))
                height = int(re.search(rb'/Height\s+(\d+)', info).group(1))
                out.append(('png', png(width, height, 1 if b'/DeviceGray' in info else 3, zlib.decompress(data))))
        return out


def png(width, height, channels, raw):
    def chunk(tag, payload):
        return struct.pack('>I', len(payload)) + tag + payload + struct.pack('>I', zlib.crc32(tag + payload) & 0xFFFFFFFF)
    stride = width * channels
    rows = b''.join(b'\x00' + raw[y * stride:(y + 1) * stride] for y in range(height))
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, {1: 0, 3: 2}[channels], 0, 0, 0)) + chunk(b'IDAT', zlib.compress(rows, 6)) + chunk(b'IEND', b'')


def stitch(files, target):
    """One image from the strips of a page (Blender only)."""
    strips = []
    for path in files:
        image = bpy.data.images.load(str(path))
        width, height = image.size
        pixels = np.empty(width * height * 4, dtype=np.float32)
        image.pixels.foreach_get(pixels)
        strips.append(pixels.reshape(height, width, 4))
        bpy.data.images.remove(image)
    width = max(s.shape[1] for s in strips)
    padded = [np.concatenate([s, np.ones((s.shape[0], width - s.shape[1], 4), dtype=np.float32)], axis=1) for s in strips]
    page = np.concatenate(list(reversed(padded)), axis=0)  # Blender rows run bottom to top
    result = bpy.data.images.new('page', width, page.shape[0], alpha=False)
    result.pixels.foreach_set(page.ravel())
    result.filepath_raw = str(target)
    result.file_format = 'JPEG'
    result.save()
    bpy.data.images.remove(result)


def main():
    args = arguments()
    out = Path(args.out).resolve()
    if any((parent / '.git').exists() for parent in (out, *out.parents)):
        raise SystemExit('--out fica dentro de um repositório Git: use uma pasta temporária da sessão.')
    pages = list(args.pages) + pages_of([i.strip() for i in args.id.split(',') if i.strip()], args.max)
    if not pages:
        raise SystemExit('use --id ou --pages')
    pdf = Pdf(find_pdf(args.pdf))
    out.mkdir(parents=True, exist_ok=True)
    for page in sorted(set(pages)):
        if not 1 <= page <= len(pdf.pages):
            raise SystemExit(f'página {page} fora do PDF ({len(pdf.pages)} páginas)')
        files = []
        for index, (extension, data) in enumerate(pdf.images(page), 1):
            path = out / f'page_{page:03d}_{index}.{extension}'
            path.write_bytes(data)
            files.append(path)
        if IN_BLENDER and files:
            target = out / f'page_{page:03d}.jpg'
            stitch(files, target)
            for path in files:
                path.unlink()
            print('page', page, '->', target)
        else:
            print('page', page, '->', ', '.join(p.name for p in files) or 'sem imagem')


main()
