"""W31 (Luke, 30 Nov: "make sure nothing has invisible areas from any direction"): a ray scan of glTF models for spots the game draws
as see-through. For each file: the visible meshes (no `-colonly` / `-convcolonly` colliders, no `__far` silhouettes when a near
mesh exists) in world space in one BVH; bundles of parallel rays from N directions on a Fibonacci sphere (the lower cap left out:
a ray from the horizon up: nobody looks up at a model's underside from below its ground; rays that start or land under the ground,
z = 0 for a model that straddles it, are dropped), each bundle a grid over the model's silhouette at `--step` metres
(capped). A ray whose FIRST hit is a face seen from behind is a hole: through it you see whatever is behind the model. Every part is
taken as single-sided (the game draws the models with its own kit materials, which cull back faces whatever the glTF says), except
parts named as cards (flame, glass, leaf, grass, fern, reed, water, glow, halo, card, foliage), which the game draws two-sided. Reported per file and mesh: holes (rays), the faces
they hit, the share of rays, and the worst faces' centres.

  tools/blender/run_guarded.sh blender -b --factory-startup -P tools/blender/hole_scan.py -- OUT.jsonl a.glb b.glb ...
     [--dirs 160] [--step 0.25] [--max-grid 36]
A face counts once however many rays hit it; `faces` is what a fix has to touch. Rays that hit nothing are not counted.
"""
import bpy
import bmesh
import json
import math
import sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
opts = {}
files = []
out_path = argv[0]
i = 1
while i < len(argv):
    if argv[i].startswith("--"):
        opts[argv[i][2:]] = argv[i + 1]
        i += 2
    else:
        files.append(argv[i])
        i += 1
NDIR = int(opts.get("dirs", 160))
STEP = float(opts.get("step", 0.25))
MAXG = int(opts.get("max-grid", 36))


def fib_dirs(n, zmin=0.0):
    out = []
    k = 0
    m = int(n / ((1.0 - zmin) / 2.0)) + 1
    for i in range(m):
        z = 1.0 - 2.0 * (i + 0.5) / m
        if z < zmin:
            continue
        r = math.sqrt(max(0.0, 1.0 - z * z))
        a = math.pi * (3.0 - math.sqrt(5.0)) * i
        out.append(Vector((math.cos(a) * r, math.sin(a) * r, z)))
        k += 1
    return out


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


CARDS = ("flame", "glass", "leaf", "leaves", "grass", "fern", "reed", "water", "glow", "halo", "card", "foliage", "petal", "web")


def is_card(name):
    n = name.lower()
    return any(c in n for c in CARDS)


def is_collider(name):
    n = name.lower()
    return "colonly" in n or n.endswith("-col") or "_col." in n


def scan(path):
    reset()
    bpy.ops.import_scene.gltf(filepath=path, merge_vertices=True)
    dg = bpy.context.evaluated_depsgraph_get()
    objs = [o for o in bpy.context.scene.objects if o.type == 'MESH' and not is_collider(o.name)]
    near = [o for o in objs if "__far" not in o.name]
    if near:
        objs = near
    verts, polys, owner, single, normals = [], [], [], [], []
    for o in objs:
        me = o.evaluated_get(dg).to_mesh()
        mw = o.matrix_world
        base = len(verts)
        verts.extend(mw @ v.co for v in me.vertices)
        nm = mw.to_3x3().inverted_safe().transposed()
        for p in me.polygons:
            if p.area < 1e-12:
                continue
            mat = o.material_slots[p.material_index].material if p.material_index < len(o.material_slots) else None
            polys.append([base + vi for vi in p.vertices])
            owner.append(o.name)
            single.append(not is_card(o.name) and not (mat is not None and is_card(mat.name)))
            normals.append((nm @ p.normal).normalized())
        o.evaluated_get(dg).to_mesh_clear()
    if not polys:
        return {"file": path, "meshes": {}, "rays": 0}
    bvh = BVHTree.FromPolygons(verts, polys, all_triangles=False)
    lo = Vector((min(v.x for v in verts), min(v.y for v in verts), min(v.z for v in verts)))
    hi = Vector((max(v.x for v in verts), max(v.y for v in verts), max(v.z for v in verts)))
    c = (lo + hi) * 0.5
    rad = (hi - lo).length * 0.5 + 0.05
    # the ground: z = 0 where the model straddles it (origin at the feet, the project's convention; what is below is buried), else
    # its foot. A ray that starts under the ground would look up into a base nobody sees (open bottoms, buried plinths).
    ground = 0.0 if lo.z < -0.01 < 0.01 < hi.z else lo.z
    rays = 0
    holes = {}
    for d in fib_dirs(NDIR):
        ray = -d
        u = d.orthogonal().normalized()
        w = d.cross(u).normalized()
        g = max(4, min(MAXG, int(math.ceil(2.0 * rad / STEP))))
        s = 2.0 * rad / g
        for a in range(g):
            for b in range(g):
                o = c + d * (rad + 1.0) + u * (-rad + (a + 0.5) * s) + w * (-rad + (b + 0.5) * s)
                if o.z < ground + 0.02:
                    continue
                hit = bvh.ray_cast(o, ray, 4.0 * rad + 2.0)
                if hit[0] is None or hit[0].z < ground + 0.01:
                    continue
                rays += 1
                fi = hit[2]
                if normals[fi].dot(ray) > 0.02 and single[fi]:
                    holes.setdefault(fi, 0)
                    holes[fi] += 1
    meshes = {}
    for fi, n in holes.items():
        m = meshes.setdefault(owner[fi], {"rays": 0, "faces": 0, "worst": []})
        m["rays"] += n
        m["faces"] += 1
        m["worst"].append((n, fi))
    for nm, m in meshes.items():
        m["worst"].sort(reverse=True)
        m["worst"] = [[n, [round(x, 2) for x in (sum((verts[vi] for vi in polys[fi]), Vector()) / len(polys[fi]))]] for n, fi in m["worst"][:6]]
        m["share"] = round(m["rays"] / max(rays, 1), 5)
    return {"file": path, "rays": rays, "meshes": meshes, "size": [round(x, 2) for x in (hi - lo)]}


_failed = 0
with open(out_path, "a") as fh:
    for f in files:
        try:
            r = scan(f)
        except Exception as ex:  # one bad file does not stop the scan
            r = {"file": f, "error": str(ex)}
            _failed += 1
        fh.write(json.dumps(r) + "\n")
        fh.flush()
        bad = sum(m["rays"] for m in r.get("meshes", {}).values())
        print("HOLE_SCAN %s rays %s holes %d" % (f, r.get("rays"), bad))
if _failed:
    sys.exit(1)                  # (a caller sees the failure, not a clean exit)
