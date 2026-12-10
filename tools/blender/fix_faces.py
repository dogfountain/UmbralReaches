"""Mend face defects in place, nothing else touched: the two check_models.py counts and (1 Dec) closed pieces built inside out (30 Nov, docs/model_check_2026-11-30.md):
zero-area faces (dissolved) and flipped faces (a face wound against its neighbours: each connected piece is made consistent, and
keeps the winding most of its area already had, so a piece is never turned inside out). Geometry is exported by Blender to a
scratch GLB and spliced into the original (glb_splice.py, as reduce_glb.py does): nodes, materials, extras, empties stay.

  tools/blender/run_guarded.sh blender -b -P tools/blender/fix_faces.py -- [--outside] [--strays] [--twins] art/models/props/lamp_niche.glb ...
"""
import bpy
import bmesh
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_splice  # noqa: E402
from reduce_lib import _islands, _inside_out, _corner_data, _restore_normals, counts, mend  # noqa: E402  (the mend lives with the export hook: it runs there too)

SCRATCH = os.environ.get("TMPDIR", "/tmp")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for blk in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for x in list(blk):
            blk.remove(x)


def _dirs14():
    from mathutils import Vector
    d = [Vector(v) for v in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))]
    return d + [Vector((x, y, z)).normalized() for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]


def _scene_bvh(vis):
    """(BVH of every face of the visible meshes in world space, (object name, polygon) per face, a ray's start distance)."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    verts, polys, own = [], [], []
    for o in vis:
        mw = o.matrix_world
        base = len(verts)
        verts += [mw @ v.co for v in o.data.vertices]
        for p in o.data.polygons:
            polys.append([base + i for i in p.vertices])
            own.append((o.name, p.index))
    if not polys:
        return None, own, 0.0
    lo = Vector([min(v[k] for v in verts) for k in range(3)])
    hi = Vector([max(v[k] for v in verts) for k in range(3)])
    return BVHTree.FromPolygons(verts, polys), own, (hi - lo).length + 1.0


def _fkeys(me):
    """One key per polygon: its corners' positions to 0.1 mm, sorted (the mend welds and re-orders, so faces are matched by place)."""
    import numpy as np
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = [tuple(c) for c in np.round(co.reshape(-1, 3), 4).tolist()]
    lv = np.empty(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", lv)
    ls = np.empty(len(me.polygons), dtype=np.int64)
    me.polygons.foreach_get("loop_start", ls)
    lt = np.diff(np.append(ls, len(lv)))             # (polygons' loops run in order)
    lv = lv.tolist()
    return [tuple(sorted(co[i] for i in lv[s:s + n])) for s, n in zip(ls.tolist(), lt.tolist())]


def snapshot(me):
    """{face key: normal} before the mend."""
    return {k: p.normal.copy() for k, p in zip(_fkeys(me), me.polygons)}


def keep_visible(objs, olds):
    """The re-winding turns a minority patch to match the rest of its piece; where the rest is hidden stone (the overlapping blobs
    of a sculpt, rift_rocks) it turned faces the audit's directions saw from the front (Shore2: back hits 1.8 -> 9.7 %). A turned
    patch that the 14 directions now see mostly from behind is turned back. Returns the object names changed."""
    vis = [o for o in objs if "colonly" not in o.name.lower()]
    todo = []
    for o in vis:
        old = olds.get(o.name)
        if old:
            me = o.data
            flip = [p.index for k, p in zip(_fkeys(me), me.polygons) if k in old and p.normal.dot(old[k]) < 0.0]
            if flip:
                todo.append((o, set(flip)))
    if not todo:
        return []
    bvh, own, rad = _scene_bvh(vis)
    changed = []
    for o, flip in todo:
        me = o.data
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        bm.normal_update()
        nm = o.matrix_world.to_3x3().inverted_safe().transposed()
        back_to_old, seen = [], set()
        for i0 in flip:                       # each connected patch of turned faces is judged on its own
            if i0 in seen:
                continue
            patch, stack = [], [i0]
            seen.add(i0)
            while stack:
                f = bm.faces[stack.pop()]
                patch.append(f)
                for e in f.edges:
                    for g in e.link_faces:
                        if g.index in flip and g.index not in seen:
                            seen.add(g.index)
                            stack.append(g.index)
            front = back = 0.0
            for f in sorted(patch, key=lambda f: -f.calc_area())[:80]:
                c = o.matrix_world @ f.calc_center_median()
                n = (nm @ f.normal).normalized()
                for d in _dirs14():
                    hit = bvh.ray_cast(c + d * rad, -d, 2.0 * rad)
                    if hit[0] is None or own[hit[2]] != (o.name, f.index):
                        continue
                    if n.dot(d) > 0.02:
                        front += f.calc_area()
                    elif n.dot(d) < -0.02:
                        back += f.calc_area()
            if back > front:
                back_to_old += patch
        if back_to_old:
            held = _corner_data(me)
            bmesh.ops.reverse_faces(bm, faces=back_to_old)
            bm.to_mesh(me)
            me.update()
            _restore_normals(me, held)
            changed.append(o.name)
            print("KEEPVIS %s: %d turned faces put back (seen from the front before)" % (o.name, len(back_to_old)))
        bm.free()
    return changed


def outside(objs):
    """--outside (1 Dec, the model audit): an OPEN piece (a mound, a band, a sheet) that the 14 audit directions see mostly from
    behind is turned to face them: the cut and some builds left such pieces wound inward. Rays come from outside the model, so a
    room's inner shell, seen only from inside, gets no votes and is never touched. Returns the object names changed."""
    vis = [o for o in objs if not o.name.lower().endswith("colonly") and "colonly" not in o.name.lower()]
    bvh, own, rad = _scene_bvh(vis)
    if bvh is None:
        return []
    changed = []
    for o in vis:
        me = o.data
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        nm = o.matrix_world.to_3x3().inverted_safe().transposed()
        flip = []
        welded = bm.copy()
        bmesh.ops.remove_doubles(welded, verts=welded.verts[:], dist=1e-5)
        welded.faces.ensure_lookup_table()
        for isl in _islands(welded):
            if all(len(e.link_faces) == 2 for f in isl for e in f.edges):
                continue
            sample = sorted(isl, key=lambda f: -f.calc_area())[:60]
            front = back = 0.0
            for f in sample:
                c = o.matrix_world @ f.calc_center_median()
                n = (nm @ f.normal).normalized()
                for d in _dirs14():
                    hit = bvh.ray_cast(c + d * rad, -d, 2.0 * rad)
                    if hit[0] is None or own[hit[2]] != (o.name, f.index):
                        continue
                    if n.dot(d) > 0.02:
                        front += f.calc_area()
                    elif n.dot(d) < -0.02:
                        back += f.calc_area()
            if back > 2.0 * front and back > 0.0:
                flip += [f.index for f in isl]
        welded.free()
        if len(bm.faces) < 20000:
            # then single faces wound against their piece (a niche's recess, a tablet's back): seen from two or more of the
            # directions and only ever from behind
            done = set(flip)
            for f in bm.faces:
                if f.index in done or f.calc_area() < 1e-8:
                    continue
                c = o.matrix_world @ f.calc_center_median()
                n = (nm @ f.normal).normalized()
                fr = bk = 0
                for d in _dirs14():
                    hit = bvh.ray_cast(c + d * rad, -d, 2.0 * rad)
                    if hit[0] is None or own[hit[2]] != (o.name, f.index):
                        continue
                    fr += n.dot(d) > 0.02
                    bk += n.dot(d) < -0.02
                if bk >= 2 and fr == 0:
                    flip.append(f.index)
        if flip:
            held = _corner_data(me)
            bmesh.ops.reverse_faces(bm, faces=[bm.faces[i] for i in flip])
            bm.to_mesh(me)
            me.update()
            _restore_normals(me, held)
            changed.append(o.name)
            print("OUTSIDE %s: %d faces turned to face out" % (o.name, len(flip)))
        bm.free()
    return changed


def strays(objs, max_tris=2, gap=0.02):
    """--strays (1 Dec, the model audit's FLOATING): delete each island of <= max_tris triangles with no other geometry of the file
    within `gap` (a sliver left loose by a cut or a weld: never a part someone placed). Returns the names changed."""
    from mathutils.bvhtree import BVHTree
    from mathutils import Vector
    changed = []
    trees = {}
    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.transform(o.matrix_world)
        trees[o.name] = BVHTree.FromBMesh(bm)
        bm.free()
    for o in objs:
        if "colonly" in o.name:
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        isl_all = _islands(bm)
        dead = []
        for isl in isl_all:
            if sum(len(f.verts) - 2 for f in isl) > max_tris:
                continue
            own = set(isl)
            near = False
            for f in isl:
                for v in f.verts:
                    p = o.matrix_world @ v.co
                    for n, t in trees.items():
                        hit = t.find_nearest(p, gap)
                        if hit[0] is None:
                            continue
                        if n != o.name:
                            near = True
                            break
                        # the same object: near only if a face within the gap is not one of this island's own
                        bm.faces.ensure_lookup_table()
                        q = t.find_nearest_range(p, gap)
                        if any(bm.faces[i] not in own for _, _, i, _ in q if i < len(bm.faces)):
                            near = True
                            break
                    if near:
                        break
                if near:
                    break
            if not near:
                dead += isl
        if dead:
            bm.faces.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=list(set(dead)), context='FACES')
            bm.to_mesh(o.data)
            changed.append(o.name)
            print("STRAYS %s: %d faces removed" % (o.name, len(set(dead))))
        bm.free()
    return changed


def twins(objs, thick=0.006, max_area=2.0):
    """--twins (1 Dec): a 'two-sided' sheet (a pennant, a ribbon) built as faces plus coincident reversed copies z-fights in the game
    (both drawn, cull off) and the audit sees half its rays hit a back face; the merged import has already dropped the copies, so each
    small OPEN island (under max_area m^2) is given a body instead: solidified `thick`, both its sides front faces. Closed pieces
    and big open shells are left alone. Returns the names changed."""
    changed = []
    for o in objs:
        if "colonly" in o.name:
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        done = 0
        for isl in _islands(bm):
            if all(len(e.link_faces) == 2 for f in isl for e in f.edges):
                continue
            if sum(f.calc_area() for f in isl) > max_area:
                continue
            bmesh.ops.solidify(bm, geom=list(isl), thickness=thick)
            done += len(isl)
        if done:
            bm.to_mesh(o.data)
            changed.append(o.name)
            print("TWINS %s: %d faces given a body" % (o.name, done))
        bm.free()
    return changed


def do_file(path, outside_pass=False):
    # what needs mending is judged on the file's own triangles (an unmerged import, as check_models.py reads it): the merged
    # import below already drops faces that collapse, so judged there a file with zero-area faces looked clean
    reset()
    bpy.ops.import_scene.gltf(filepath=path, import_shading='NORMALS', merge_vertices=False)
    need = set()
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            bm = bmesh.new()
            bm.from_mesh(o.data)
            if counts(bm) != (0, 0, 0):
                need.add(o.name)
            bm.free()
    sa = [a for a in sys.argv if a.startswith("--strays")]
    strays_pass = bool(sa)
    strays_max = int(sa[0].split("=")[1]) if sa and "=" in sa[0] else 2
    twins_pass = "--twins" in sys.argv
    if not need and not outside_pass and not strays_pass and not twins_pass:
        print("CLEAN", path)
        return
    reset()
    bpy.ops.import_scene.gltf(filepath=path, import_shading='NORMALS', import_scene_extras=True, merge_vertices=True)
    changed, olds = [], {}
    for o in bpy.context.scene.objects:
        if o.type != 'MESH':
            continue
        if "colonly" not in o.name.lower():
            olds[o.name] = snapshot(o.data)
        b, a = mend(o.data)
        if b != a or o.name in need:
            changed.append(o.name)
            print("MEND %s %s flipped %d -> %d, zero-area %d -> %d, inside out %d -> %d" % (os.path.basename(path), o.name, b[0], a[0],
                                                                                          b[1], a[1], b[2], a[2]))
    changed += [n for n in keep_visible([o for o in bpy.context.scene.objects if o.type == 'MESH'], olds) if n not in changed]
    olds.clear()
    if outside_pass:
        changed += [n for n in outside([o for o in bpy.context.scene.objects if o.type == 'MESH']) if n not in changed]
    if strays_pass:
        changed += [n for n in strays([o for o in bpy.context.scene.objects if o.type == 'MESH'], strays_max) if n not in changed]
    if twins_pass:
        changed += [n for n in twins([o for o in bpy.context.scene.objects if o.type == 'MESH']) if n not in changed]
    if not changed:
        print("CLEAN", path)
        return
    tmp = os.path.join(SCRATCH, "fix_faces_tmp_%d.glb" % os.getpid())     # (two runs at once must not splice each other's export)
    kw = dict(filepath=tmp, export_format='GLB', export_apply=True, export_yup=True, export_materials='EXPORT',
              export_normals=True, export_texcoords=True, export_tangents=True, export_cameras=False, export_lights=False,
              export_extras=True, export_animations=False, export_vertex_color='ACTIVE')
    bpy.ops.export_scene.gltf(**kw)
    out, report = glb_splice.splice(open(path, "rb").read(), open(tmp, "rb").read(), only=set(changed))
    glb_splice.write_safe(path, out)
    for r in report:
        print("  SPLICE", os.path.basename(path), r)


_args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
_failed = 0
for p in [a for a in _args if a not in ("--outside", "--twins") and not a.startswith("--strays")]:
    try:
        do_file(os.path.abspath(p), "--outside" in _args)
    except Exception as ex:  # one bad file does not stop the rest
        import traceback
        traceback.print_exc()
        print("FAILED", p, ex)
        _failed += 1
if _failed:
    sys.exit(1)                        # (a caller sees the failure, not a clean exit)
