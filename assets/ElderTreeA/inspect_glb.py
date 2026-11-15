"""Re-import a GLB into an empty scene and report what is really inside it.

Run:  blender --background --factory-startup --python inspect_glb.py -- <file.glb>
"""
import bpy, bmesh, json, os, sys
from mathutils import Vector

path = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)

report = {"file": os.path.basename(path), "bytes": os.path.getsize(path), "meshes": [],
          "images": [img.name for img in bpy.data.images],
          "other_objects": [o.name for o in bpy.data.objects if o.type != 'MESH']}
lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
for obj in bpy.data.objects:
    if obj.type != 'MESH':
        continue
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)   # glTF splits verts per corner
    seen, islands = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, count = [v], 0
        seen.add(v)
        while stack:
            cur = stack.pop()
            count += 1
            for e in cur.link_edges:
                o = e.other_vert(cur)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        islands.append(count)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
    open_edges = sum(1 for e in bm.edges if e.is_boundary)
    bm.free()
    zs = []
    for v in mesh.vertices:
        w = obj.matrix_world @ v.co
        zs.append(w.z)
        for a in range(3):
            lo[a] = min(lo[a], w[a])
            hi[a] = max(hi[a], w[a])
    report["meshes"].append({
        "name": obj.name,
        "triangles": sum(len(p.vertices) - 2 for p in mesh.polygons),
        "materials": [m.name for m in mesh.materials if m],
        "color_attributes": [c.name for c in mesh.color_attributes],
        "uv_layers": len(mesh.uv_layers),
        "connected_pieces": len(islands),
        "smallest_piece_verts": min(islands),
        "degenerate_faces": degenerate,
        "open_edges": open_edges,
        "z_range": [round(min(zs), 3), round(max(zs), 3)],
    })
report["total_triangles"] = sum(m["triangles"] for m in report["meshes"])
report["bbox_min_blender_zup"] = [round(x, 3) for x in lo]
report["bbox_max_blender_zup"] = [round(x, 3) for x in hi]
report["size_xyz"] = [round(hi[a] - lo[a], 3) for a in range(3)]
print("INSPECT", json.dumps(report, indent=1))
