"""Registry of the library's assets. A style module (styles/<style>.py) declares each asset:

    @asset("fire_comet", style="Fire", grid=4, mode="Loop", fps=12, kind="baked",
           purpose="body of a flying fireball", status="demo")
    def fire_comet():
        return [frame0, frame1, ...]        # float RGBA frames from mye_draw, in play order

  grid     frames per side of the sheet: 1 (single image), 2, 4 or 8 (Roblox flipbook layouts)
  mode     how the game plays it: "Loop", "OneShot" (whole sheet once in the particle's life), "Single"
  fps      Loop: drawings per second it was designed for (= FlipbookFramerate)
  seconds  OneShot: how long the whole sheet should take (= the particle's Lifetime)
  kind     "baked": colors are in the file, tint white in the game
           "mask" : white on transparent, the effect tints it (pass `tint` for the preview)
  status   every asset registered so far is a generation 1 experiment whose art direction the owner
           did NOT approve (docs/art-production/GENERATION_2.md). Do not use them as a model
  size     pixels per side of the whole sheet (default 1024, the Roblox maximum for a flipbook)
"""
ASSETS = {}


def asset(name, **meta):
    def register(build):
        meta.setdefault("size", 1024)
        meta.setdefault("status", "generation 1 experiment: art direction NOT approved")
        ASSETS[name] = dict(meta, name=name, build=build)
        return build
    return register


def frame_size(meta):
    return meta["size"] // meta["grid"]
