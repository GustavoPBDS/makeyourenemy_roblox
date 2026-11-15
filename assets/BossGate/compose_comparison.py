"""Side-by-side of the design reference, the front render and the colour reference.

Run:  blender --background --factory-startup --python compose_comparison.py
Writes BossGate_comparison.png next to this file.
"""
import os

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
HEIGHT, GAP = 1000, 24
PANELS = [os.path.join(HERE, "reference", "reference_design.webp"), os.path.join(HERE, "BossGate_front.png"),
          os.path.join(HERE, "reference", "reference_color.png")]


def load(path):
    image = bpy.data.images.load(path)
    width = max(int(round(image.size[0] * HEIGHT / image.size[1])), 1)
    image.scale(width, HEIGHT)
    data = np.empty(width * HEIGHT * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    return data.reshape(HEIGHT, width, 4)


panels = [load(p) for p in PANELS]
width = sum(p.shape[1] for p in panels) + GAP * (len(panels) + 1)
canvas = np.ones((HEIGHT + 2 * GAP, width, 4), dtype=np.float32)
x = GAP
for panel in panels:
    canvas[GAP:GAP + HEIGHT, x:x + panel.shape[1], :3] = panel[:, :, :3]
    x += panel.shape[1] + GAP
out = bpy.data.images.new("Comparison", width, HEIGHT + 2 * GAP, alpha=False)
out.pixels.foreach_set(canvas.ravel())
out.filepath_raw = os.path.join(HERE, "BossGate_comparison.png")
out.file_format = 'PNG'
out.save()
print("COMPARISON DONE")
