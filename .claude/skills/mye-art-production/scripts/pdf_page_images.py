"""Opens selected pages of the Yoshida PDF for viewing when the session has no PDF renderer.
Project addition to ArtPipeline 1.1 (not part of the package). Read-only on the PDF, no network,
standard library only.

usage: python -I pdf_page_images.py <pdf> <out_dir> <page> [<page> ...]   (physical pages, 1-based)

It writes the image strips the scan stores for each page (page_021_1.jpg, _2, ... top to bottom)
into <out_dir>. Rules (references/YOSHIDA_INDEX.md, references/PROJECT.md):
  * <out_dir> is a temporary folder of the session, never inside a Git worktree;
  * ask only for the 2-4 pages the task needs, and delete the folder when the study is done;
  * the pages are study material: never a texture, never committed, never redistributed.
Handles uncompressed object tables and DCT / Flate image streams (enough for this edition).
"""
import re, struct, sys, zlib
from pathlib import Path

data = Path(sys.argv[1]).read_bytes()
out = Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
pages_wanted = [int(p) for p in sys.argv[3:]]

offsets = {int(m.group(1)): m.end() for m in re.finditer(rb"(?<![0-9])(\d+)\s+0\s+obj\b", data)}


def body(num):
    start = offsets[num]
    end = data.find(b"endobj", start)
    return data[start:end]


def dictionary(num):
    chunk = body(num)
    stream = chunk.find(b"stream")
    return chunk if stream < 0 else chunk[:stream]


def refs(text):
    return [int(n) for n in re.findall(rb"(\d+)\s+0\s+R", text)]


root = int(re.search(rb"/Root\s+(\d+)\s+0\s+R", data).group(1))
pages_root = int(re.search(rb"/Pages\s+(\d+)\s+0\s+R", dictionary(root)).group(1))
ordered = []


def walk(num):
    d = dictionary(num)
    if re.search(rb"/Type\s*/Pages\b", d):
        kids = re.search(rb"/Kids\s*\[(.*?)\]", d, re.S)
        for kid in refs(kids.group(1)):
            walk(kid)
    else:
        ordered.append(num)


walk(pages_root)
print("pages in tree:", len(ordered))


def stream_of(num):
    chunk = body(num)
    head = chunk[:chunk.find(b"stream")]
    start = chunk.find(b"stream") + 6
    if chunk[start:start + 2] == b"\r\n":
        start += 2
    elif chunk[start:start + 1] in (b"\n", b"\r"):
        start += 1
    length = re.search(rb"/Length\s+(\d+)(\s+0\s+R)?", head)
    size = int(length.group(1))
    if length.group(2):
        size = int(re.search(rb"(\d+)", body(size)).group(1))
    return head, chunk[start:start + size]


def png(width, height, channels, raw):
    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
    stride = width * channels
    rows = b"".join(b"\x00" + raw[y * stride:(y + 1) * stride] for y in range(height))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, {1: 0, 3: 2}[channels], 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b"")


for page in pages_wanted:
    d = dictionary(ordered[page - 1])
    resources = d
    inline = re.search(rb"/Resources\s+(\d+)\s+0\s+R", d)
    if inline:
        resources = dictionary(int(inline.group(1)))
    xobjects = re.search(rb"/XObject\s*<<(.*?)>>", resources, re.S)
    if not xobjects:
        ref = re.search(rb"/XObject\s+(\d+)\s+0\s+R", resources)
        xobjects_text = dictionary(int(ref.group(1))) if ref else b""
    else:
        xobjects_text = xobjects.group(1)
    count = 0
    for num in refs(xobjects_text):
        head, stream = stream_of(num)
        if not re.search(rb"/Subtype\s*/Image", head):
            continue
        count += 1
        width = int(re.search(rb"/Width\s+(\d+)", head).group(1))
        height = int(re.search(rb"/Height\s+(\d+)", head).group(1))
        name = out / f"page_{page:03d}_{count}"
        if b"/DCTDecode" in head:
            name.with_suffix(".jpg").write_bytes(stream)
            kind = "jpg"
        elif b"/FlateDecode" in head:
            channels = 1 if b"/DeviceGray" in head else 3
            name.with_suffix(".png").write_bytes(png(width, height, channels, zlib.decompress(stream)))
            kind = "png"
        else:
            kind = "unsupported filter: " + re.search(rb"/Filter\s*([^\n\r>]+)", head).group(1).decode("latin-1")
        print(f"page {page}: image {count} {width}x{height} {kind} ({len(stream)} bytes)")
    if count == 0:
        print(f"page {page}: no image XObject found")
