"""PROVISIONAL TEST ASSETS for the VFX Lab impostor probe - NOT ART.

Draws numbered placeholder sheets in the flight layouts of the Fireball V2 publish
set (assets/Fireball/v2/publish/manifest.json, iteration C2), so the impostor runtime
(src/client/Vfx/Impostor.luau) can be checked in Studio with the same layout as the
real sheets:

  out/PROBE_flight_atlas5_128.png      one 8x8 atlas of 128 px cells; 5 rows
                                       (0, 45, 90, 135, 180) x 12 loop drawings, packed
                                       (as FireballV2FlightAtlas5)
  out/PROBE_flight_a<angle>_256.png    one 4x4 sheet of 256 px cells per view angle
                                       (0, 15, 32, 45, 55, 90, 135, 165, 180): cells 0-2
                                       launch ("L"), cells 3-14 the loop ("F"), cell 15
                                       empty (as FireballV2FlightA<angle>)

Every cell shows: its row angle ("A45"), its drawing ("F07" / "L1"), a colour per
row, a "trail" pointing UP (the impostor turns the cell so up = projected trail),
a dot that turns 30 degrees per drawing (shows the animation and when the drawing
changes), a cross on the anchor (the cell centre, as in the manifest) and
the cell border (a wrong ImageRectOffset shows at once). The word PROBE is in
every cell. Only the Python standard library is used.

Usage: python -I -X utf8 tools/vfxlab/impostor_probe/make_probe_sheets.py
"""
import colorsys
import math
import os
import struct
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
SHEET = 1024
ANCHOR = (0.5, 0.5)  # manifest C2: the flight sheets turn around the cell centre

FONT = {  # 5x7 glyphs, rows top to bottom
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
}


class Canvas:
    def __init__(self, size):
        self.size = size
        self.data = bytearray(size * size * 4)

    def put(self, x, y, color):
        if 0 <= x < self.size and 0 <= y < self.size:
            i = (y * self.size + x) * 4
            self.data[i:i + 4] = bytes(color)

    def rect(self, x0, y0, x1, y1, color):
        for y in range(max(0, int(y0)), min(self.size, int(y1))):
            row = (y * self.size) * 4
            for x in range(max(0, int(x0)), min(self.size, int(x1))):
                i = row + x * 4
                self.data[i:i + 4] = bytes(color)

    def disc(self, cx, cy, r, color):
        for y in range(int(cy - r), int(cy + r) + 1):
            for x in range(int(cx - r), int(cx + r) + 1):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    self.put(x, y, color)

    def text(self, x, y, string, scale, color):
        for glyph in string:
            rows = FONT[glyph]
            for gy, line in enumerate(rows):
                for gx, bit in enumerate(line):
                    if bit == "1":
                        self.rect(x + gx * scale, y + gy * scale, x + (gx + 1) * scale, y + (gy + 1) * scale, color)
            x += 6 * scale

    def save(self, path):
        raw = bytearray()
        stride = self.size * 4
        for y in range(self.size):
            raw.append(0)
            raw += self.data[y * stride:(y + 1) * stride]

        def chunk(kind, payload):
            body = kind + payload
            return struct.pack(">I", len(payload)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

        header = struct.pack(">IIBBBBB", self.size, self.size, 8, 6, 0, 0, 0)
        with open(path, "wb") as handle:
            handle.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))


def row_color(row, rows):
    r, g, b = colorsys.hsv_to_rgb(row / rows, 0.75, 1.0)
    return (int(r * 255), int(g * 255), int(b * 255), 255)


def draw_cell(canvas, ox, oy, cell, angle, label, spin, color):
    white = (255, 255, 255, 255)
    ink = (20, 20, 20, 255)
    plate = (255, 255, 255, 215)
    grey = (150, 150, 150, 200)
    border = max(1, cell // 128)
    canvas.rect(ox, oy, ox + cell, oy + border, grey)
    canvas.rect(ox, oy + cell - border, ox + cell, oy + cell, grey)
    canvas.rect(ox, oy, ox + border, oy + cell, grey)
    canvas.rect(ox + cell - border, oy, ox + cell, oy + cell, grey)
    ax, ay = ox + ANCHOR[0] * cell, oy + ANCHOR[1] * cell
    # trail: tapered band going UP from the anchor
    top = oy + cell * 0.08
    light = tuple(min(255, c + 80) for c in color[:3]) + (230,)
    for y in range(int(top), int(ay)):
        t = (ay - y) / (ay - top)
        half = cell * (0.11 * (1 - t) + 0.02 * t)
        canvas.rect(ax - half, y, ax + half, y + 1, light)
    canvas.disc(ax, ay, cell * 0.15, color)
    # dot turning 30 degrees per drawing
    theta = math.radians(spin * 30)
    dx, dy = ax + math.sin(theta) * cell * 0.24, ay - math.cos(theta) * cell * 0.24
    canvas.disc(dx, dy, cell * 0.05, white)
    canvas.disc(dx, dy, cell * 0.035, ink)
    # anchor cross
    arm, thick = cell * 0.06, max(1, cell // 128)
    canvas.rect(ax - arm, ay - thick, ax + arm, ay + thick, white)
    canvas.rect(ax - thick, ay - arm, ax + thick, ay + arm, white)
    scale = max(2, cell // 64)
    def labelled(x, y, string, size):
        canvas.rect(x - size, y - size, x + 6 * size * len(string), y + 8 * size, plate)
        canvas.text(x, y, string, size, ink)

    labelled(ox + 3 * border + scale, oy + 3 * border + scale, "A" + str(angle), scale)
    labelled(ox + 3 * border + scale, oy + cell - 3 * border - 8 * scale, label, scale)
    small = max(1, scale // 2)
    labelled(ox + cell - 3 * border - 30 * small, oy + cell - 3 * border - 8 * small, "PROBE", small)


def five():
    angles = [0, 45, 90, 135, 180]
    cell, columns = 128, 8
    canvas = Canvas(SHEET)
    for row, angle in enumerate(angles):
        for frame in range(12):
            index = row * 12 + frame
            ox, oy = (index % columns) * cell, (index // columns) * cell
            draw_cell(canvas, ox, oy, cell, angle, "F%02d" % frame, frame, row_color(row, len(angles)))
    canvas.save(os.path.join(OUT, "PROBE_flight_atlas5_128.png"))


def per_angle():
    angles = [0, 15, 32, 45, 55, 90, 135, 165, 180]
    cell, columns = 256, 4
    for row, angle in enumerate(angles):
        canvas = Canvas(SHEET)
        for index in range(15):
            ox, oy = (index % columns) * cell, (index // columns) * cell
            label = ("L%d" % index) if index < 3 else ("F%02d" % (index - 3))
            spin = index - 3 if index >= 3 else index
            draw_cell(canvas, ox, oy, cell, angle, label, spin, row_color(row, len(angles)))
        canvas.save(os.path.join(OUT, "PROBE_flight_a%d_256.png" % angle))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    five()
    per_angle()
    print("written to", OUT)
