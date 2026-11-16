"""Placement of the Central HUB art on the real plaza (Make Your Enemy!). Pure Python, no Blender.

Used by compose_hub.py (Blender reference scene) and emitted as the Lua table pasted into
tools/InstallHubArt.lua, so both always describe the same arrangement.

Coordinates: Roblox studs relative to the plaza centre (Workspace: (0, 80), from tools/BuildMapBlockout.lua).
`x` is Roblox X, `z` is Roblox Z (north = -Z). `face` is the direction the front of the asset points to, in
degrees, Blender convention (0 = east/+X, 90 = north/-Z), counter-clockwise seen from above.
`scale` is uniform; `sx` optionally stretches the asset along its own X (lintels over wider paths).

Run directly to print the Lua table:  python hub_layout.py
"""
import math

PLAZA_CENTRE = (0.0, 80.0)
PLAZA_RADIUS = 60.0
PILLAR_RING = 16.0
PILLAR_TOP = 11.0
EMBLEM_MOUNT = (0.0, -0.55, 7.3)  # in pillar space: x right, y front (-), z up
BALUSTRADE_RADIUS = 57.0
SEGMENT_LENGTH = 6.0
GATEWAY_RADIUS = 52.0
LANTERN_RING = 27.0

# Pillar ring: element by angle (Blender degrees). The six arches sit between them, so the north and south
# axes (Boss Gate path, Collection path) pass under an arch, never through a pillar.
PILLARS = [("Light", 0), ("Wind", 60), ("Water", 120), ("Darkness", 180), ("Earth", 240), ("Fire", 300)]

# Exits = paths of the blockout: direction from the plaza centre to the sector (tools/BuildMapBlockout.lua).
# width = opening in the balustrade; pillar_scale/spacing = gateway size; lintel_sx stretches the 16-stud lintel.
EXITS = [
    {"name": "BossGate", "target": (0, -260), "spacing": 20.0, "pillar_scale": 1.0, "lintel_sx": 1.3, "opening": 22.0, "main": True},
    {"name": "Collection", "target": (0, 283), "spacing": 14.0, "pillar_scale": 0.85, "lintel_sx": 1.0, "opening": 14.0},
    {"name": "Contracts", "target": (275, 105), "spacing": 14.0, "pillar_scale": 0.85, "lintel_sx": 1.0, "opening": 14.0},
    {"name": "Ruins", "target": (-250, 40), "spacing": 14.0, "pillar_scale": 0.85, "lintel_sx": 1.0, "opening": 14.0},
    {"name": "Training", "target": (-210, 213), "spacing": 14.0, "pillar_scale": 0.85, "lintel_sx": 1.0, "opening": 14.0},
    {"name": "Dock", "target": (187, 213), "spacing": 14.0, "pillar_scale": 0.85, "lintel_sx": 1.0, "opening": 14.0},
    {"name": "Expansion", "target": (205, -10), "spacing": 14.0, "pillar_scale": 0.85, "lintel_sx": 1.0, "opening": 14.0},
]


def angle_of(target):
    """Blender angle (degrees) of the direction from the plaza centre to a Roblox (x, z) point."""
    dx, dz = target[0] - PLAZA_CENTRE[0], target[1] - PLAZA_CENTRE[1]
    return math.degrees(math.atan2(-dz, dx)) % 360.0


def polar(radius, deg):
    """Roblox (x, z) offset from the plaza centre at a Blender angle."""
    a = math.radians(deg)
    return radius * math.cos(a), -radius * math.sin(a)


def angle_gap(a, b):
    d = abs((a - b + 180.0) % 360.0 - 180.0)
    return d


def item(asset, x, z, face, scale=1.0, sx=1.0, y=0.0, group="", tag=None):
    data = {"asset": asset, "x": round(x, 3), "y": round(y, 3), "z": round(z, 3), "face": round(face % 360.0, 3),
            "scale": scale, "sx": sx, "group": group}
    if tag:
        data["tag"] = tag
    return data


def build():
    items = []
    exits = [dict(e, angle=angle_of(e["target"])) for e in EXITS]

    # 1. Seal and the sanctuary ring
    items.append(item("HubSeal", 0.0, 0.0, 90.0, group="Sanctuary"))
    for element, deg in PILLARS:
        x, z = polar(PILLAR_RING, deg)
        items.append(item("HubPillar", x, z, deg, group="Sanctuary", tag=element))
        items.append(item("HubEmblem_" + element, x, z, deg, group="Sanctuary", tag="EmblemMount"))
        items.append(item("HubBrazier", x, z, deg, y=PILLAR_TOP, group="Sanctuary"))
    for i in range(6):
        deg = PILLARS[i][1] + 30.0
        x, z = polar(PILLAR_RING * math.cos(math.radians(30.0)), deg)
        # the arch spans along the chord: its front points outward (radially), its X runs along the chord
        items.append(item("HubArch", x, z, deg, group="Sanctuary"))
    for element, deg in PILLARS:
        x, z = polar(LANTERN_RING, deg)
        items.append(item("HubLantern", x, z, deg, group="Lanterns"))

    # 2. Gateways on every exit
    for e in exits:
        deg = e["angle"]
        gx, gz = polar(GATEWAY_RADIUS, deg)
        tx, tz = polar(1.0, deg + 90.0)  # unit tangent (to the left when facing out)
        half = e["spacing"] / 2
        for s in (-1, 1):
            items.append(item("HubPillar", gx + tx * half * s, gz + tz * half * s, deg + 180.0, e["pillar_scale"],
                              group="Gateway_" + e["name"]))
        items.append(item("HubLintel", gx, gz, deg, e["pillar_scale"], e["lintel_sx"], y=PILLAR_TOP * e["pillar_scale"],
                          group="Gateway_" + e["name"]))
        for s in (-1, 1):
            lx, lz = polar(GATEWAY_RADIUS - 7.0, deg)
            items.append(item("HubLantern", lx + tx * (half + 3.0) * s, lz + tz * (half + 3.0) * s, deg,
                              group="Lanterns"))

    # 3. Balustrade ring with openings at the exits
    step = math.degrees(SEGMENT_LENGTH / BALUSTRADE_RADIUS)
    count = int(round(360.0 / step))
    step = 360.0 / count
    previous_open = None
    for i in range(count):
        deg = i * step + step / 2
        blocked = any(angle_gap(deg, e["angle"]) < math.degrees((e["opening"] / 2) / BALUSTRADE_RADIUS) + step / 2 for e in exits)
        if not blocked:
            x, z = polar(BALUSTRADE_RADIUS, deg)
            items.append(item("HubBalustrade", x, z, deg, group="Balustrade"))
        edge = previous_open is not None and previous_open != blocked
        if edge or (not blocked and i % 5 == 0):
            px, pz = polar(BALUSTRADE_RADIUS, deg - step / 2)
            items.append(item("HubBalusterPost", px, pz, deg - step / 2, group="Balustrade"))
        previous_open = blocked

    # 4. Planters with shrubs and benches along the inner side of the balustrade, away from the exits
    furniture = []
    for k in range(30):
        deg = k * 12.0 + 6.0
        if all(angle_gap(deg, e["angle"]) >= 15.0 for e in exits):
            furniture.append(deg)
    for n, deg in enumerate(furniture):
        if n % 2 == 0:
            x, z = polar(50.5, deg)
            items.append(item("HubPlanter", x, z, deg, group="Greenery"))
            items.append(item("HubShrubB" if n % 4 == 0 else "HubShrubA", x, z, deg + 40.0, 1.15, y=0.95, group="Greenery"))
        else:
            x, z = polar(51.0, deg)
            items.append(item("HubBench", x, z, deg + 180.0, group="Furniture"))
    # loose shrubs by the sanctuary lanterns
    for element, deg in PILLARS:
        for s, d in ((-1, 2.6), (1, 2.2)):
            x, z = polar(LANTERN_RING + 1.5, deg + s * 5.5)
            items.append(item("HubShrubA" if s < 0 else "HubShrubB", x, z, deg * 3.0, 0.75 + 0.1 * s, group="Greenery"))
    return items, exits


def lua_block(items):
    """LAYOUT and ASSET_INFO tables for tools/InstallHubArt.lua (sizes from HubAssets_stats.json)."""
    import json
    import os
    stats_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "HubAssets_stats.json")
    stats = json.load(open(stats_path, encoding="utf-8")) if os.path.exists(stats_path) else {"assets": {}}
    lines = ["-- BEGIN GENERATED (assets/Hub/hub_layout.py --write-lua; do not edit by hand)",
             "-- Positions in studs relative to the plaza centre; face = direction of the front, degrees, 0 = +X, 90 = -Z.",
             "local LAYOUT = {"]
    for it in items:
        extra = ', tag = "%s"' % it["tag"] if "tag" in it else ""
        lines.append('\t{ asset = "%s", x = %.3f, y = %.3f, z = %.3f, face = %.3f, scale = %.3f, sx = %.3f, group = "%s"%s },'
                     % (it["asset"], it["x"], it["y"], it["z"], it["face"], it["scale"], it["sx"], it["group"], extra))
    lines.append("}")
    lines.append("-- Source bounds in Blender axes (x right, y depth with the front at -y, z up), studs, origin on the ground.")
    lines.append("local ASSET_INFO = {")
    for name in sorted(stats["assets"]):
        a = stats["assets"][name]
        mn, mx = a["bbox_min"], a["bbox_max"]
        lines.append('\t%s = { triangles = %d, meshes = %d, min = Vector3.new(%.3f, %.3f, %.3f), max = Vector3.new(%.3f, %.3f, %.3f) },'
                     % (name, a["triangles"], len(a["meshes"]), mn[0], mn[1], mn[2], mx[0], mx[1], mx[2]))
    lines.append("}")
    lines.append("-- END GENERATED")
    return "\n".join(lines)


def write_lua(path, block):
    """Replaces the block between the BEGIN/END GENERATED markers of the installer."""
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    start, end = text.index("-- BEGIN GENERATED"), text.index("-- END GENERATED") + len("-- END GENERATED")
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text[:start] + block + text[end:])


if __name__ == "__main__":
    import collections
    import sys
    items, exits = build()
    block = lua_block(items)
    if "--write-lua" in sys.argv:
        target = sys.argv[sys.argv.index("--write-lua") + 1]
        write_lua(target, block)
        print("written", target)
    else:
        print(block)
    counts = collections.Counter(i["asset"] for i in items)
    print("-- items:", len(items), dict(counts))
    for e in exits:
        print("-- exit %-10s angle %.1f" % (e["name"], e["angle"]))
