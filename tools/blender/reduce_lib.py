"""Triangle reduction for the game's GLBs (Luke, 25 Nov: every model 10x fewer triangles, no visible cost).

One place, three entry points:

  reduce_mesh_data(obj, target, planar=False)  one mesh: planar dissolve (hard surface), collapse decimate to `target`
                                               triangles, then the ORIGINAL face-corner normals projected back onto the
                                               reduced mesh (this is the normal bake: the shading of the high mesh rides
                                               the low one in the vertex normals; textured meshes keep their normal map).
  reduce_scene(...)                            every mesh in the open scene, sharing mesh data between users.
  install_export_hook(factor, ...)             wraps bpy.ops.export_scene.gltf so a build script's own export reduces the
                                               selected meshes first (set UMBRAL_REDUCE=10 in the environment; see
                                               tools/blender/run.sh). A re-export from the original sources therefore keeps
                                               the reduction without editing the ~40 export functions.

Rules (umbral-donts still wins): vertex weights, UV seams (collapse treats UV borders as boundary), vertex colours and
materials ride through the decimate; meshes with shape keys are left alone (a Decimate cannot be applied to them).
`baseline` (tools/blender/reduce_baseline.json) records every mesh's triangle count before its first reduction, so a second
run over an already reduced GLB changes nothing: the target is always baseline / factor.
"""
import json
import math
import os

import bmesh
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
LOOP_MAPPING = "POLYINTERP_LNORPROJ"      # how the original normals are projected onto the reduced mesh
BASELINE_PATH = os.path.join(HERE, "reduce_baseline.json")


def tri_count(me):
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def load_baseline():
    try:
        with open(BASELINE_PATH) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_baseline(b):
    with open(BASELINE_PATH, "w") as f:
        json.dump(b, f, indent=0, sort_keys=True)


COLLISION_WORDS = ("hull", "_col", "col_", "-col", "collision", "ucx", "convcol", "colonly", "shape")


def is_collision(name):
    n = name.lower()
    return any(w in n for w in COLLISION_WORDS)


# Meshes the reduction never touches, by file (the key reduce_glb.py uses, relative to art/models) and object name; a name also
# keeps its _LOD1/_LOD2 twins, whose budget is their build's own. The export hook (run.sh, key "") keeps them in every file.
# G_Coat (Luke, 26 Nov): the wanderer's robe is simulated cloth; reduced 4.5x its skirt's triangles ran 12-19 cm (up to 63) and
# the cloth drew faceted. Its levels come from tools/blender/wanderer_aaa.py stage_lods (LOD_RATIOS_PART).
KEEP = {"aaa/wanderer.glb": ("G_Coat",
                            # (2 Dec) his gloves: cut 4.5x they were mittens whose fingers barely read (666 triangles); rebuilt
                            # as jointed pieces at their own budget, ~1,800 (tools/blender/aaa/wanderer_gloves.py). And his staff,
                            # hard surface (the 1 Dec rule: never collapse-cut): its bound grip, cords and iron bands are pieces
                            # of their own that the cut pinched
                            "G_GloveL", "G_GloveR", "G_Staff", "G_Gear",       # (and the belt gear: its strap and clasp set right there)
                            # (2 Dec) the bell sleeves: built ring by ring with their own levels (wanderer_sleeves.py); cut, their
                            # straight ends and bands went back to a sawtooth
                            "G_BellL", "G_BellR", "G_SleeveL", "G_SleeveR",
                            # (2 Dec) his legs under the robe: trousers and spiral wraps (wanderer_legs.py); cut 4.5x they were
                            # 133-triangle tubes
                            "G_ThighL", "G_ThighR", "G_ShinL", "G_ShinR"),
        # the hero rock silhouettes (30 Nov, the assets audit ART-1/ART-4: the 10x cut left the Moonbridge's arch 1,599 triangles and
        # the Falling Mountain's cliff 2,948 while two buildings kept 100k): authored at their own hero budget, 15-25k, with a baked
        # atlas (tools/blender/hero_rock_lib.py), never cut again
        "landmarks/moonbridge.glb": ("Arch__rock",),
        "landmarks/falling_mountain.glb": ("Cliff__rock",),
        # the pen animals (30 Nov, W17): built by tools/blender/yard_animals.py at their game budget (240-380 triangles)
        # the Kindled Keg (1 Dec, W47: the cut pinched every bevelled stone and quoin into a tilted slab, collapsed the roof's slates into
        # big facets and thinned the upper storey's frame): the first building the wanderer sees, whole, 26,664 triangles
        "tavern_shell.glb": ("TavernMasonry__hewn", "Tavern__hewn", "Tavern__timber", "Tavern__slate", "Tavern__daub", "Tavern__iron",
                             "TavernMasonryCore__stone"),
        # Hearthward's five cottages (1 Dec, W47 again: the cut that wrecked the tavern's stone did the same to the cottages round the
        # spawn, ~5k triangles each as authored; their own _far models carry them at distance)
        "cottages": ('WindowGlow', 'cobb__daub', 'cobb__stone', 'cobb__timber', 'harrow__daub', 'harrow__iron', 'harrow__slate', 'harrow__stone', 'harrow__timber', 'maud__daub', 'maud__iron', 'maud__stone', 'maud__thatch', 'maud__timber', 'reed__daub', 'reed__iron', 'reed__slate', 'reed__stone', 'reed__timber', 'south__daub', 'south__iron', 'south__stone', 'south__thatch', 'south__timber'),
        # the Wardens' keeps (1 Dec, W50/W61: even the 3x cut left the coursed stone pinched into diagonal wedges close to; whole, as built
        # by wonder_towers.py; their WardensFar__far silhouettes carry them past 150 m) and their door stair's step (wardens_stone.py:
        # cut to 80 triangles its cheeks and skirt turned inside out, the steps' sides drew hollow)
        "wonder_wardens_tower": ("Wardens__hewn", "WardensCore__stone", "Wardens__timber", "Wardens__iron", "Wardens__stone"),
        "wardens_stone.glb": ("Step__hewn",),
        # the Ossuary's skulls and femurs (1 Dec, W63: cut 576 -> 58 the near skull was a crumpled shell, worst at the wayside
        # bones' 3.2x skulls; whole, as sculpted by ossuary_bones.py, their Mid/Far LODs carry the crypt's thousands; the rib remodelled)
        "ossuary_bones.glb": ("Skull0__bone", "Skull0Mid__bone", "Skull1__bone", "Skull1Mid__bone", "Femur__bone", "Rib__bone"),
        # the checkpoint brazier (30 Nov, W32): tools/blender/brazier_hero.py's hero build at its own budget (~3.6k triangles)
        "brazier.glb": ("Plinth", "Bowl", "IronRim", "EmberCoals", "IronLeg0", "IronLeg1", "IronLeg2", "IronLeg3"),
        "props/yard_animals": tuple("%s__%s" % (n, st) for n in ("SheepA", "SheepB", "PigA", "PigB", "GooseA", "GooseB")
                                    for st in ("cloth", "daub")),
        # the horses' tails (2 Dec): hair cards cut by a mask (tools/blender/horse_tail.py); a collapse would tear the cards
        **{"horse_%s.glb" % b: ("horse_tail",) for b in ("palfrey", "garron", "fenpony", "draught")}}

# Models drawn with a WORLD-TRIPLANAR material (OssKit's stone): the projected normals of a fine relief (a frieze, mouldings, treads)
# leaned up to 90 degrees off the reduced faces, and the triplanar blend follows the vertex normal, so the stone smeared in long
# streaks down those faces (29 Nov, the Sky Chain's frieze and stair: 21 % of the ashlar's corners more than 60 degrees off their
# face). These keep the reduced mesh's own normals, sharp past NORMALS_ANGLE (the texture's normal map carries the detail instead).
NORMALS_BY_ANGLE = ("wonders/sky_chain_anchor.glb", "landmarks/moonbridge.glb", "landmarks/moonbridge_far.glb",
                    "landmarks/falling_mountain.glb", "landmarks/falling_mountain_far.glb")
NORMALS_ANGLE = 40.0


def is_far(name):
    """A far silhouette (`<part>__far`, `<Name>Far__far`): authored at its own budget (a few hundred triangles), never cut again."""
    return name.endswith("__far") or "__far." in name


def kept(key, name):
    if is_far(name):
        return True
    for f, names in KEEP.items():
        if key in ("", f):
            for n in names:
                if name == n or name.startswith(n + "_LOD"):
                    return True
    return False


def target_for(base, factor, floor):
    """Triangles a mesh that began at `base` should end with: untouched under 2 x floor (a prop of a few dozen triangles
    saves nothing and loses its shape), otherwise base / factor but never under `floor`."""
    if base < 2 * floor:
        return base
    return max(floor, int(math.ceil(base / factor)))


def _apply_stack(src_obj, mods):
    """Evaluate `mods` (list of (type, props)) on a temp object sharing src_obj's mesh; return the new Mesh."""
    tmp = bpy.data.objects.new("_reduce_tmp", src_obj.data)
    bpy.context.scene.collection.objects.link(tmp)
    for typ, props in mods:
        m = tmp.modifiers.new(typ, typ)
        for k, v in props.items():
            setattr(m, k, v)
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    ev = tmp.evaluated_get(dg)
    new = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    bpy.data.objects.remove(tmp)
    return new


def _island_weights(me, target):
    """Vertex weights 1.0 for every vertex of a small loose part, so the collapse spends the budget on the big shells and
    the bars, planks, rings and bolts keep their shape (an island of a few dozen triangles is already minimal). The
    threshold is the largest of 300 / 120 / 60 / 24 triangles whose protected total stays under 60% of the target."""
    import numpy as np
    nv = len(me.vertices)
    ne = len(me.edges)
    ev = np.empty(ne * 2, dtype=np.int32)
    me.edges.foreach_get("vertices", ev)
    parent = list(range(nv))

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    for a, b in zip(ev[0::2].tolist(), ev[1::2].tolist()):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb
    npoly = len(me.polygons)
    lt = np.empty(npoly, dtype=np.int32)
    ls = np.empty(npoly, dtype=np.int32)
    me.polygons.foreach_get("loop_total", lt)
    me.polygons.foreach_get("loop_start", ls)
    lv = np.empty(len(me.loops), dtype=np.int32)
    me.loops.foreach_get("vertex_index", lv)
    first = lv[ls].tolist()
    tris = (lt - 2).tolist()
    size = {}
    for v0, t in zip(first, tris):
        r = find(v0)
        size[r] = size.get(r, 0) + t
    roots = [find(v) for v in range(nv)]
    for thr in (300, 120, 60, 24):
        prot = sum(t for t in size.values() if t <= thr)
        if prot <= 0.6 * target:
            break
    else:
        return None
    if prot == 0:
        return None
    return [1.0 if size.get(r, 0) <= thr else 0.0 for r in roots]


def _shape(me):
    """(box lo, box hi, surface area, {material index: area}) of the vertices and faces actually in use."""
    import numpy as np
    nl = len(me.loops)
    lv = np.empty(nl, dtype=np.int32)
    me.loops.foreach_get("vertex_index", lv)
    co = np.empty(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)[np.unique(lv)] if nl else co.reshape(-1, 3)
    ar = np.empty(len(me.polygons), dtype=np.float32)
    me.polygons.foreach_get("area", ar)
    mi = np.empty(len(me.polygons), dtype=np.int32)
    me.polygons.foreach_get("material_index", mi)
    per = {int(m): float(ar[mi == m].sum()) for m in np.unique(mi)}
    return co.min(axis=0), co.max(axis=0), float(ar.sum()), per


def _shape_ok(a, b, area_keep=0.7):
    """The reduced mesh must keep the original's extents (each box side within 5% of the size, at least 4 cm), its surface
    area (a thin post or plank island that collapses away takes its area with it) and every material that covered 2% or more
    of the surface (at least 45% of that material's area stays)."""
    lo0, hi0, ar0, m0 = a
    lo1, hi1, ar1, m1 = b
    size = max(float((hi0 - lo0).max()), 0.01)
    tol = max(0.04, 0.05 * size)
    if not (float(abs(lo0 - lo1).max()) <= tol and float(abs(hi0 - hi1).max()) <= tol and ar1 >= area_keep * ar0):
        return False
    for m, x in m0.items():
        if x >= 0.02 * ar0 and m1.get(m, 0.0) < 0.45 * x:
            return False
    return True


def _collapse(holder, cur, target, prot):
    ratio = min(1.0, target / max(1, tri_count(cur)))
    out = None
    for _ in range(3):
        mods = [("DECIMATE", dict(decimate_type='COLLAPSE', ratio=ratio, use_collapse_triangulate=True))]
        if prot is not None:
            wo = bpy.data.objects.new("_reduce_w", bpy.data.meshes.new_from_object(holder, preserve_all_data_layers=True))
            bpy.context.scene.collection.objects.link(wo)
            vg = wo.vertex_groups.new(name="_prot")
            for vi, w in enumerate(prot):
                if w > 0:
                    vg.add([vi], 1.0, 'REPLACE')
            mods[0][1].update(vertex_group="_prot", invert_vertex_group=True, vertex_group_factor=1.0)
            cand = _apply_stack(wo, mods)
            wm = wo.data
            bpy.data.objects.remove(wo)
            bpy.data.meshes.remove(wm)
        else:
            cand = _apply_stack(holder, mods)
        nc = tri_count(cand)
        if out is not None:
            bpy.data.meshes.remove(out)
        out = cand
        if nc <= target * 1.25 or ratio < 0.003:
            break
        ratio *= max(0.3, target / nc)
    return out


def reduce_mesh(obj, target, planar=False, normals=True, planar_angle=1.5):
    """Replace obj.data by a reduced copy; returns (before, after) triangles, or None when nothing was done. When the
    result loses the original's extents the budget is raised (x2, x3.5, x6) until the box holds, so a pile or a plank is
    never traded for the 10x; the report then shows the true figure."""
    me = obj.data
    n0 = tri_count(me)
    if n0 <= target * 1.1 or me.shape_keys:
        return None
    src = bpy.data.objects.new("_reduce_src", me)       # the original, kept for the normal projection
    bpy.context.scene.collection.objects.link(src)
    shape0 = _shape(me)
    cur = me
    holder = obj
    if planar:
        new = _apply_stack(holder, [("DECIMATE", dict(decimate_type='DISSOLVE', angle_limit=math.radians(planar_angle),
                                                      delimit={'MATERIAL', 'SEAM', 'SHARP'}, use_dissolve_boundaries=False))])
        if tri_count(new) < n0:
            cur = new
        else:
            bpy.data.meshes.remove(new)
    if cur is not me:
        holder = bpy.data.objects.new("_reduce_mid", cur)
        bpy.context.scene.collection.objects.link(holder)
    n1 = tri_count(cur)
    out = None
    ok = False
    for mult in (1.0, 2.0, 3.5, 6.0):
        t = int(target * mult)
        if t >= n1:
            break
        prot = _island_weights(cur, t) if n1 > 200 else None
        cand = _collapse(holder, cur, t, prot)
        if out is not None:
            bpy.data.meshes.remove(out)
        out = cand
        if _shape_ok(shape0, _shape(out)):
            ok = True
            break
        ok = False
    if out is None or not ok:
        if out is not None and out is not cur:
            bpy.data.meshes.remove(out)
        out = None
    if out is None:
        out = cur
        if out is me:
            bpy.data.objects.remove(src)
            return None
    if not normals:
        for p in out.polygons:
            p.use_smooth = True
        out.set_sharp_from_angle(angle=math.radians(NORMALS_ANGLE))
    if normals:
        mods = [("DATA_TRANSFER", dict(object=src, use_loop_data=True, data_types_loops={'CUSTOM_NORMAL'},
                                       loop_mapping=LOOP_MAPPING, use_object_transform=False))]
        tmp_o = bpy.data.objects.new("_reduce_out", out)
        bpy.context.scene.collection.objects.link(tmp_o)
        fin = _apply_stack(tmp_o, mods)
        bpy.data.objects.remove(tmp_o)
        if out is not cur:
            bpy.data.meshes.remove(out)
        out = fin
    if holder is not obj:
        bpy.data.objects.remove(holder)
    bpy.data.objects.remove(src)
    if cur is not me and cur is not out:
        bpy.data.meshes.remove(cur)
    name = me.name
    obj.data = out
    for o in bpy.data.objects:
        if o is not obj and o.type == 'MESH' and o.data is me:
            o.data = out
    out.name = name + "_r"
    if me.users == 0:
        bpy.data.meshes.remove(me)
    out.name = name
    return n0, tri_count(out)


def reduce_scene(factor=10.0, floor=40, planar=False, normals=True, baseline=None, key="", objs=None, log=print, overrides=None):
    """Reduce every mesh object in the scene (or `objs`). `baseline` maps "key/objname" -> original triangles."""
    done = {}
    changed = []
    before = after = 0
    objs = list(objs) if objs is not None else [o for o in bpy.context.scene.objects]
    for o in objs:
        if o.type != 'MESH' or o.name.startswith("_reduce") or is_collision(o.name):
            continue
        me = o.data
        mname = me.name
        if mname in done:
            continue
        if kept(key, o.name):
            log("  %s kept at full detail (reduce_lib.KEEP)" % o.name)
            continue
        k = key + "/" + o.name
        now = tri_count(me)
        base = now
        if baseline is not None:
            base = baseline.setdefault(k, now)
            base = max(base, now)
        f = factor
        for sub, ff in (overrides or {}).items():
            if sub in o.name:
                f = ff
        tgt = target_for(base, f, floor)
        r = reduce_mesh(o, tgt, planar=planar, normals=normals)
        done[mname] = True
        before += base
        after += (r[1] if r else now)
        if r:
            changed.append(o.name)
            log("  %s %d -> %d (target %d)" % (o.name, base, r[1], tgt))
    return before, after, changed


LOD_RATIO = 0.5          # a rebuilt LODn keeps this share of LOD(n-1)'s triangles


def _lod_key(name):
    """(base, level) of a mesh object named `<base>_LOD<n>` (level 0 for `<base>_LOD0` or a plain name with LOD twins)."""
    import re
    m = re.match(r"(.*)_LOD(\d)$", name)
    return (m.group(1), int(m.group(2))) if m else (name, 0)


def lod_chains(objs, log=print):
    """Every LOD chain among `objs` grows no larger with distance: an LODn with as many triangles as LOD(n-1) or more is
    rebuilt as a collapse of LOD(n-1) to LOD_RATIO of it (its normals projected, as reduce_mesh does), or, when the gates refuse
    that, a copy of LOD(n-1). (30 Nov, the assets audit: the 10x pass cut LOD0 and left authored LODs as they were, so 11 files
    drew more triangles at their far LOD than near, and the silhouette changed at the switch.) Returns the names rebuilt."""
    by = {}
    for o in objs:
        if o.type != 'MESH' or is_collision(o.name):
            continue
        b, lv = _lod_key(o.name)
        by.setdefault(b, {})[lv] = o
    fixed = []
    for b, levels in by.items():
        if len(levels) < 2:
            continue
        prev = levels.get(0)
        for lv in sorted(k for k in levels if k > 0):
            cur = levels[lv]
            if prev is None:
                prev = cur
                continue
            tp, tc = tri_count(prev.data), tri_count(cur.data)
            if tc < tp:
                prev = cur
                continue
            # LOD(n-1)'s mesh in LODn's local frame (the two nodes usually share one transform)
            me = prev.data.copy()
            rel = cur.matrix_world.inverted() @ prev.matrix_world
            if any(abs(rel[i][j] - (1.0 if i == j else 0.0)) > 1e-5 for i in range(4) for j in range(4)):
                me.transform(rel)
            tmp = bpy.data.objects.new("_lod_tmp", me)
            bpy.context.scene.collection.objects.link(tmp)
            r = reduce_mesh(tmp, max(4, int(tp * LOD_RATIO)))
            new = tmp.data
            bpy.data.objects.remove(tmp)
            old = cur.data
            new.name = old.name + "_chain"
            # the materials ride with the copy; the LODn node keeps its own slots' order where they match
            cur.data = new
            if old.users == 0:
                bpy.data.meshes.remove(old)
            log("  LOD chain %s: %d >= %d -> %d" % (cur.name, tc, tp, tri_count(cur.data)) + ("" if r else " (a copy: the gates kept it whole)"))
            fixed.append(cur.name)
            prev = cur
    return fixed


def fix_colour_slots(objs):
    """The glTF export writes the ACTIVE colour attribute as COLOR_0, the one the game reads (W53: a white default layer was
    active and the built tone went out as COLOR_1). A mesh whose active layer is a flat colour while another layer varies gets
    the varying one made active and render colour."""
    import numpy as np
    for o in objs:
        ca = o.data.color_attributes
        if not len(ca):
            continue

        def flat(c):
            v = np.empty(len(c.data) * 4, dtype=np.float32)
            c.data.foreach_get("color", v)
            return v.size == 0 or float(v.std()) < 1e-3
        act = ca.active_color
        pick = act if act is not None and not flat(act) else next((c for c in ca if not flat(c)), None)
        if pick is None:
            continue
        ri = ca.find(pick.name)
        if act is not None and act.name == pick.name and ca.render_color_index == ri:
            continue
        ca.active_color = pick                  # both: the exporter's 'ACTIVE' reads one, its attribute order the other
        ca.render_color_index = ri
        print("  colour slot: %s -> %s" % (o.name, pick.name))


# ---- static meshes: mend before export (fix_faces.py's code, here so every rebuilt model comes out clean) ----
def _islands(bm):
    seen, out = set(), []
    for f0 in bm.faces:
        if f0 in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        stack.append(g)
        out.append(isl)
    return out


def _inside_out(isl):
    """A closed, consistently wound piece whose faces point into its own volume (negative signed volume): 1 Dec, the model
    audit found whole lathed pots, crocks and cupboard boxes built inside out (props_rooms.py)."""
    if any(len(e.link_faces) != 2 or not e.is_contiguous for f in isl for e in f.edges):
        return False
    c = isl[0].verts[0].co
    vol = 0.0
    for f in isl:
        vs = [v.co - c for v in f.verts]
        for k in range(1, len(vs) - 1):
            vol += vs[0].dot(vs[k].cross(vs[k + 1]))
    return vol < 0.0


def counts(bm):
    tri = bm.copy()                           # zero-area as the audit and the exporter see it: per triangle (a quad with a flat corner has one)
    bmesh.ops.triangulate(tri, faces=[f for f in tri.faces if len(f.verts) > 3])
    zero = sum(1 for f in tri.faces if f.calc_area() < 1e-8)
    tri.free()
    welded = bm.copy()                        # glTF splits vertices at hard edges: weld a copy to see seams and closed pieces
    bmesh.ops.remove_doubles(welded, verts=welded.verts[:], dist=1e-5)
    flipped = sum(1 for e in welded.edges if len(e.link_faces) == 2 and not e.is_contiguous)
    inside = sum(len(i) for i in _islands(welded) if _inside_out(i))
    welded.free()
    return flipped, zero, inside


def _corner_data(me):
    """(position, corner normal, owning face's normal) per face corner, as arrays."""
    import numpy as np
    n = len(me.loops)
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    lv = np.empty(n, dtype=np.int64)
    me.loops.foreach_get("vertex_index", lv)
    cn = np.empty(n * 3)
    me.corner_normals.foreach_get("vector", cn)
    pn = np.empty(len(me.polygons) * 3)
    me.polygons.foreach_get("normal", pn)
    ls = np.empty(len(me.polygons), dtype=np.int64)
    me.polygons.foreach_get("loop_start", ls)
    owner = np.repeat(np.arange(len(me.polygons)), np.diff(np.append(ls, n)))
    return co.reshape(-1, 3)[lv], cn.reshape(-1, 3), pn.reshape(-1, 3)[owner]


def _restore_normals(me, old):
    """A mend welds and re-winds, and a weld drops the file's split normals (a faceted rock came out smooth, 2 Dec). Each corner of
    the mended mesh takes the normal of the old corner at the same point on a face of the same plane, turned round where the mend
    reversed its face; a corner with no match keeps its face's normal."""
    import numpy as np
    from mathutils import Vector
    from mathutils.kdtree import KDTree
    if not me.loops:
        return
    opos, ocn, ofn = old
    npos, _ncn, nfn = _corner_data(me)
    kd = KDTree(len(opos))
    for i, p in enumerate(opos):
        kd.insert(Vector(p), i)
    kd.balance()
    out = nfn.copy()
    for i in range(len(npos)):
        best, bd = -1, 0.9
        for _co, j, _d in kd.find_range(Vector(npos[i]), 2e-4):
            d = abs(float(ofn[j] @ nfn[i]))
            if d > bd:
                best, bd = j, d
        if best >= 0:
            out[i] = ocn[best] if float(ofn[best] @ nfn[i]) > 0.0 else -ocn[best]
    me.normals_split_custom_set([tuple(v) for v in out])


def mend(me, winding=True):
    """winding=False (the export hook): only zero-area faces and closed pieces built inside out; the per-piece re-winding is for
    fix_faces.py, which judges a file against its audit (touching solids read as seams there and must not be turned)."""
    bm = bmesh.new()
    bm.from_mesh(me)
    before = counts(bm)
    if before == (0, 0, 0) or (not winding and before[1:] == (0, 0)):
        bm.free()
        return before, before
    old = _corner_data(me)
    bmesh.ops.dissolve_degenerate(bm, dist=1.5e-4, edges=bm.edges[:])     # edges under 0.1 mm collapse (a lathe's pole fan, 0.1 mm wide)
    # slivers whose three corners lie on a line (edges far longer than dist) survive the dissolve; a triangle of no area covers
    # no pixels, so deleting it changes nothing drawn (lamp_niche kept 20 of 51, drowned_tower's collider 108). A quad or n-gon
    # with a flat corner triangulates to one (the exporter does the same cut), so those are cut first; the audit counts < 1e-8.
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_area() < 1e-8], context='FACES')
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)     # welded, so a piece's winding is judged across its hard edges
    bm.normal_update()
    keep = {f: f.normal.copy() for f in bm.faces}
    if winding:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    seen = set()
    for f0 in bm.faces if winding else ():    # each connected piece keeps the side most of it faced before
        if f0 in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        stack.append(g)
        s = sum(f.normal.dot(keep[f]) * f.calc_area() for f in isl if keep.get(f) is not None)
        if s < 0.0:
            bmesh.ops.reverse_faces(bm, faces=isl)
    for isl in _islands(bm):                  # then a closed piece still pointing inward is turned right side out
        if _inside_out(isl):
            bmesh.ops.reverse_faces(bm, faces=isl)
    after = counts(bm)
    if sum(after) > sum(before):              # a mend that makes it worse is not applied (reach_towns' LL_Stable: 3 seams -> 21)
        bm.free()
        return before, before
    bm.to_mesh(me)
    bm.free()
    me.update()
    _restore_normals(me, old)
    return before, after


def tidy_static(objs, log=print):
    """Before a static export (2 Dec, V2): zero-area faces dissolved and a closed piece built inside out turned right side out. A
    mesh that needs nothing is not touched; one with modifiers or shape keys is left alone (its base mesh is not what ships)."""
    for o in objs:
        if o.type != 'MESH' or o.modifiers or o.data.shape_keys:
            continue
        b, a = mend(o.data, winding=False)
        if b != a:
            log("  tidy: %s flipped %d -> %d, zero-area %d -> %d, inside out %d -> %d" % (o.name, b[0], a[0], b[1], a[1], b[2], a[2]))


def _selected_meshes():
    return [o for o in bpy.context.selected_objects if o.type == 'MESH']


def install_export_hook(factor, floor=40, planar=False):
    """Wrap bpy.ops.export_scene.gltf: reduce the selected meshes (non-destructively on a duplicate scene state is not
    possible in a build script, so it reduces in place: the build is over by then) before the real export runs."""
    real = bpy.ops.export_scene
    base_gltf = real.gltf

    class _Wrap:
        def __getattr__(self, n):
            return getattr(real, n)

        def gltf(self, *a, **kw):
            sel = kw.get("use_selection", False)
            objs = _selected_meshes() if sel else [o for o in bpy.context.scene.objects if o.type == 'MESH']
            skinned = any(o.find_armature() for o in objs)
            path = str(kw.get("filepath", "")).replace("\\", "/")
            by_angle = any(path.endswith(k) for k in NORMALS_BY_ANGLE)
            fix_colour_slots(objs)
            if not skinned:
                tidy_static(objs)
            if path.endswith("_far.glb"):                         # a far file is its own budget (landmark_*.py's <name>_far.glb)
                print("REDUCE export", kw.get("filepath"), "(a far silhouette: kept as authored)")
                return base_gltf(*a, **kw)
            if not skinned or factor <= 1.0:
                # hard surface and architecture are exported as authored (1 Dec, docs/model_audit_2026-12-01.md): the collapse
                # pinched every bevelled stone and plank into wedges and turned bands inside out (W47, W50, the Salt Ship); their
                # _LOD1/_LOD2 and __far meshes carry them at distance. Only skinned bodies (organic, gated per bone) are still cut.
                print("REDUCE export", kw.get("filepath"), "(static: kept as authored)" if factor > 1.0 else "")
                return base_gltf(*a, **kw)
            b, a2, _ch = reduce_scene(factor, floor, False, not by_angle, None, "", objs)
            print("REDUCE export", kw.get("filepath"), b, "->", a2)
            return base_gltf(*a, **kw)

    bpy.ops.export_scene = _Wrap()
