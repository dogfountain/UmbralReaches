# Headless Blender: import each .glb given after "--" and report geometry/material problems as JSON lines.
#   Blender -b --factory-startup -P check_models.py -- out.jsonl a.glb b.glb ...
import bpy, bmesh, sys, json, math
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
out_path, files = argv[0], argv[1:]


def mesh_stats(obj):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.edges.ensure_lookup_table()
    boundary = sum(1 for e in bm.edges if e.is_boundary)
    nonmanifold = sum(1 for e in bm.edges if not e.is_manifold and not e.is_boundary and not e.is_wire)
    flipped = sum(1 for e in bm.edges if len(e.link_faces) == 2 and not e.is_contiguous)
    wire = sum(1 for e in bm.edges if e.is_wire)
    loose_v = sum(1 for v in bm.verts if not v.link_edges)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-10)
    seen, dup = set(), 0
    for f in bm.faces:
        k = tuple(sorted(v.index for v in f.verts))
        if k in seen:
            dup += 1
        seen.add(k)
    # signed volume of closed meshes: negative = inside out
    vol = None
    if boundary == 0 and nonmanifold == 0 and len(bm.faces) > 3:
        try:
            vol = bm.calc_volume(signed=True)
        except Exception:
            vol = None
    nf = len(bm.faces)
    bm.free()
    mats = []
    for slot in obj.material_slots:
        m = slot.material
        if m is None:
            continue
        mats.append({
            "name": m.name,
            "blend": getattr(m, "blend_method", "?"),
            "surface_render": getattr(m, "surface_render_method", "?"),
            "backface_culling": bool(getattr(m, "use_backface_culling", False)),
            "alpha_threshold": round(float(getattr(m, "alpha_threshold", 0.0)), 3),
        })
    det = obj.matrix_world.to_3x3().determinant()
    return {
        "obj": obj.name, "faces": nf, "boundary_edges": boundary, "nonmanifold_edges": nonmanifold,
        "flipped_edges": flipped, "wire_edges": wire, "loose_verts": loose_v, "degenerate_faces": degenerate,
        "dup_faces": dup, "signed_volume": vol, "mirrored": det < 0, "mats": mats,
    }


with open(out_path, "w") as out:
    for path in files:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        rec = {"file": path}
        try:
            bpy.ops.import_scene.gltf(filepath=path, loglevel=50)
            rec["meshes"] = [mesh_stats(o) for o in bpy.context.scene.objects if o.type == "MESH"]
        except Exception as e:
            rec["error"] = str(e)[:300]
        out.write(json.dumps(rec) + "\n")
        out.flush()
