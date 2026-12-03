"""wanderer_belt.py: the belt's band (2 Dec, late; from the close stills in the saddle: "torn, ragged top/bottom edges and kinks
where it meets the robe"; in Blender at rest the band is straight). Traced in the blend:
  * the band's top and bottom rims (288 of its 720 faces) lay on stray texels of the gear atlas: white and lilac slivers along
    both edges from above and below. Each rim takes the texels of the band's own outer face at its edge (leather);
  * the band's weights had the thighs in them, up to 0.35 at the hips' sides (the coat under it has none at that height): a
    raised thigh (the saddle, a sprint) dragged the lower edge out of line. The thighs are taken out of the band and of what
    sits on it at its own height (the buckle, its keepers), the rest kept in proportion.
Second pass (2 Dec, late; VERSION 2, the three left over):
  * the band's inside wall: it was its outer face and two rims, open inside (from under it at the hips' sides you looked into
    it). The rims' inner edges (one boundary loop: the top's inner edge, the band's end, the bottom's, the other end) are bridged
    by a wall facing him, zipped along each edge by its own length, on the rims' own texels and weights;
  * the shoulder strap's end: it came down over the band and hung 1.1 cm under it, crumpled (its last 7 cm a zigzag). Its
    vertices from 1.16 m down are smoothed along the strap, laid 2.5 mm outside the band's face, and end 6 mm over the band's
    lower edge; across the band they take the band's own weights (strap and band move as one);
  * the pouches, charms and the strap's ring at his left hip: the thighs out of their weights (into the Hips): hung on the thighs
    they swung off the belt when a knee came up (the saddle, a sprint). The ring is hung against the band under the strap's end
    (it stood 2 cm off his side, floating).
Idempotent (clothfix_belt on G_Gear). Run by wanderer_aaa.py --stage belt, which makes the gear's levels again and splices it."""
import bmesh
import bpy

VERSION = 3
LEGS = ("LeftUpperLeg", "RightUpperLeg")
NEAR = 0.012                # m: a piece within this of the band's own height sits on it (the buckle, its keepers)


def run():
    ob = bpy.data.objects["G_Gear"]
    if int(ob.get("clothfix_belt", 0)) >= VERSION:
        print("WA belt: the band already seen to")
        return {}
    if int(ob.get("clothfix_belt", 0)) >= 2:
        return third()
    if int(ob.get("clothfix_belt", 0)) >= 1:
        out = second()
        out.update(third())
        return out
    mw = ob.matrix_world
    r3 = mw.to_3x3()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    dl = bm.verts.layers.deform.verify()
    uvl = bm.loops.layers.uv.active
    names = [g.name for g in ob.vertex_groups]
    legs = {i for i, n in enumerate(names) if n in LEGS}
    seen, isl = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        st, vs = [v], []
        seen.add(v)
        while st:
            a = st.pop()
            vs.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    st.append(b)
        isl.append(vs)
    W = {v: mw @ v.co for v in bm.verts}

    def ext(vs, i):
        return max(W[v][i] for v in vs) - min(W[v][i] for v in vs)
    belt = max((vs for vs in isl if max(W[v].z for v in vs) < 1.2), key=lambda vs: ext(vs, 0) * ext(vs, 1))
    zb = min(W[v].z for v in belt)
    zt = max(W[v].z for v in belt)
    if not (0.02 < zt - zb < 0.08 and ext(belt, 0) > 0.3):
        raise SystemExit("WA belt: the band was not found (%d vertices, %.3f..%.3f)" % (len(belt), zb, zt))
    # the thighs out of the band's weights and of what sits on it
    freed = 0
    for vs in isl:
        if vs is not belt and not (min(W[v].z for v in vs) > zb - NEAR and max(W[v].z for v in vs) < zt + NEAR):
            continue
        for v in vs:
            d = v[dl]
            all_w = dict(d.items())
            lw = sum(w for g, w in all_w.items() if g in legs)
            rest = {g: w for g, w in all_w.items() if g not in legs}
            tot = sum(rest.values())
            if lw <= 0.0 or tot < 1e-4:
                continue
            d.clear()
            for g, w in rest.items():
                d[g] = w * (tot + lw) / tot
            freed += 1
    # the rims on the outer face's own texels
    faces = {f for v in belt for f in v.link_faces}
    rims = [f for f in faces if abs((r3 @ f.normal).normalized().z) > 0.7]
    outer = [f for f in faces if abs((r3 @ f.normal).normalized().z) <= 0.7]
    ouv = {}
    for f in outer:
        for l in f.loops:
            ouv.setdefault(l.vert, l[uvl].uv.copy())
    keys = list(ouv.keys())
    laid = 0
    for f in rims:
        for l in f.loops:
            src = l.vert if l.vert in ouv else min(keys, key=lambda q: (q.co - l.vert.co).length_squared)
            l[uvl].uv = ouv[src]
        laid += 1
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    ob["clothfix_belt"] = 1
    out = {"band_vertices": len(belt), "height_m": round(zt - zb, 3), "weights_freed": freed, "rim_faces": laid, "outer_faces": len(outer)}
    print("WA belt:", out)
    out.update(second())
    out.update(third())
    return out


STRAP_FROM = 1.16           # m: the strap's vertices from here down are its end (smoothed, laid on the band)
STRAP_OUT = 0.0025          # m: the strap's end outside the band's face
STRAP_UP = 0.006            # m: the strap's end over the band's lower edge


def _islands(bm):
    seen, isl = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        st, vs = [v], []
        seen.add(v)
        while st:
            a = st.pop()
            vs.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    st.append(b)
        isl.append(vs)
    return isl


def second():
    """the inside wall, the strap's end, the thighs out of the hanging gear (VERSION 2)"""
    import math
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    ob = bpy.data.objects["G_Gear"]
    mw = ob.matrix_world
    inv = mw.inverted()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    dl = bm.verts.layers.deform.verify()
    uvl = bm.loops.layers.uv.active
    names = [g.name for g in ob.vertex_groups]
    gi = {n: i for i, n in enumerate(names)}
    legs = {gi[n] for n in LEGS if n in gi}
    hips = gi["Hips"]
    isl = _islands(bm)
    W = {v: mw @ v.co for v in bm.verts}

    def ext(vs, i):
        return max(W[v][i] for v in vs) - min(W[v][i] for v in vs)
    belt = max((vs for vs in isl if max(W[v].z for v in vs) < 1.2), key=lambda vs: ext(vs, 0) * ext(vs, 1))
    zb = min(W[v].z for v in belt)
    zt = max(W[v].z for v in belt)
    cx = sum(W[v].x for v in belt) / len(belt)
    cy = sum(W[v].y for v in belt) / len(belt)
    bset = set(belt)
    # --- the inside wall: the boundary loop split at its two ends into the top edge and the bottom edge, zipped
    adj = {}
    for v in belt:
        for e in v.link_edges:
            if e.is_boundary:
                b = e.other_vert(v)
                adj.setdefault(v, []).append(b)
    start = next(iter(adj))
    ring = [start]
    prev = None
    while True:
        nx = [b for b in adj[ring[-1]] if b is not prev]
        if not nx or nx[0] is start:
            break
        prev = ring[-1]
        ring.append(nx[0])
    zm = 0.5 * (zb + zt)
    top = [W[v].z > zm for v in ring]
    n = len(ring)
    # rotate the ring so it begins where it goes from bottom to top: then it is [top run][bottom run] (the ends' short edges between)
    k0 = next(i for i in range(n) if top[i] and not top[i - 1])
    ring = ring[k0:] + ring[:k0]
    top = top[k0:] + top[:k0]
    nt = top.index(False)
    T = ring[:nt]
    B = list(reversed(ring[nt:]))           # (walked the same way round as the top)
    if any(top[nt:]) or len(T) < 20 or len(B) < 20:
        raise SystemExit("WA belt: the band's inner edge is not a top and a bottom run (%d / %d)" % (len(T), len(B)))

    def params(ch):
        d = [0.0]
        for a, b in zip(ch, ch[1:]):
            d.append(d[-1] + (W[a] - W[b]).length)
        return [x / d[-1] for x in d]
    pt, pb = params(T), params(B)
    uv_of = {}
    for v in T + B:
        for l in v.link_loops:
            uv_of[v] = l[uvl].uv.copy()
            break
    new = []
    i = j = 0
    while i < len(T) - 1 or j < len(B) - 1:
        if j >= len(B) - 1 or (i < len(T) - 1 and pt[i + 1] <= pb[j + 1]):
            tri = (T[i], T[i + 1], B[j])
            i += 1
        else:
            tri = (T[i], B[j + 1], B[j])
            j += 1
        try:
            f = bm.faces.new(tri)
        except ValueError:
            continue
        c = sum((W[v] for v in tri), Vector()) / 3.0
        inward = Vector((cx - c.x, cy - c.y, 0.0))
        f.normal_update()
        if (mw.to_3x3() @ f.normal).dot(inward) < 0.0:
            f.normal_flip()
        for l in f.loops:
            l[uvl].uv = uv_of[l.vert]
        f.smooth = True
        new.append(f)
    # --- the strap's end
    strap = max((vs for vs in isl if max(W[v].z for v in vs) > 1.45 and ext(vs, 2) > 0.3), key=len)
    sset = set(strap)
    end = [v for v in strap if W[v].z < STRAP_FROM]
    out_faces = [f for f in {f for v in belt for f in v.link_faces} if abs((mw.to_3x3() @ f.normal).normalized().z) <= 0.7 and f not in new]
    btree = BVHTree.FromPolygons([W[v] for v in belt], [[belt.index(v) for v in f.verts] for f in out_faces]) if out_faces else None
    bidx = {v: i for i, v in enumerate(belt)}
    for _it in range(6):                    # smoothed along the strap (its zigzag), its own neighbours only
        P = {}
        for v in end:
            nb = [e.other_vert(v) for e in v.link_edges if e.other_vert(v) in sset]
            if nb:
                P[v] = W[v] * 0.5 + sum((W[b] for b in nb), Vector()) * (0.5 / len(nb))
        W.update(P)
    zlo = min(W[v].z for v in end)
    for v in end:
        p = W[v]
        if p.z < zt + 0.01:                 # across the band: from the band's lower edge + STRAP_UP up, squeezed into it
            t = (p.z - zlo) / max(zt + 0.01 - zlo, 1e-6)
            p.z = zb + STRAP_UP + t * (zt + 0.01 - zb - STRAP_UP)
        if btree is not None:
            loc, nrm, fi, d = btree.find_nearest(p)
            if loc is not None and p.z < zt + 0.004:
                rad = Vector((loc.x - cx, loc.y - cy, 0.0)).normalized()
                along = (p - loc).dot(rad)
                if along < STRAP_OUT:
                    p += rad * (STRAP_OUT - along)
        W[v] = p
        v.co = inv @ p
    # across the band the band's weights (nearest band vertex), blended to the strap's own above it
    kd_pts = [(W[v], v) for v in belt]
    nw = 0
    for v in end:
        t = 1.0 - min(max((W[v].z - zt) / 0.05, 0.0), 1.0)
        if t <= 0.0:
            continue
        src = min(kd_pts, key=lambda q: (q[0] - W[v]).length_squared)[1]
        own = dict(v[dl].items())
        bw = dict(src[dl].items())
        mix = {g: (1.0 - t) * own.get(g, 0.0) + t * bw.get(g, 0.0) for g in set(own) | set(bw)}
        v[dl].clear()
        tot = sum(mix.values()) or 1.0
        for g, w in mix.items():
            if w / tot > 0.004:
                v[dl][g] = w / tot
        nw += 1
    # --- the hanging gear: the thighs out of its weights (into the Hips); the strap's ring against the band
    freed = 0
    ring_moved = 0
    for vs in isl:
        if vs is belt or vs is strap or min(W[v].z for v in vs) > 1.2:
            continue
        for v in vs:
            d = v[dl]
            lw = sum(w for g, w in d.items() if g in legs)
            if lw <= 0.0:
                continue
            rest = {g: w for g, w in d.items() if g not in legs}
            rest[hips] = rest.get(hips, 0.0) + lw
            d.clear()
            for g, w in rest.items():
                d[g] = w
            freed += 1
        xs = [W[v].x for v in vs]
        if min(xs) > 0.215 and ext(vs, 0) < 0.02:   # the ring at his left hip (x 0.223..0.230), hung on the band under the strap's end
            dx = (max(W[v].x for v in belt) + 0.002) - min(xs)
            dz = (zb + STRAP_UP) - max(W[v].z for v in vs)
            for v in vs:
                W[v] = W[v] + Vector((dx, 0.0, dz))
                v.co = inv @ W[v]
            ring_moved = len(vs)
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    ob["clothfix_belt"] = 2
    out = {"inside_wall_faces": len(new), "edge_top": len(T), "edge_bottom": len(B), "strap_end_vertices": len(end),
           "strap_on_band_weights": nw, "thigh_weights_freed": freed, "ring_vertices": ring_moved}
    print("WA belt (second):", out)
    return out


def coat_lining():
    """the coat's lining left under the belt (a strip of 708 faces facing in, 1.09-1.14 m, from the skirt's rebuild): it is all the
    lining the coat has left, the band covers it outside and the band's new inside wall inside, and where the coat gathers under
    the band its facets came through the cloth as small dark slivers (critique 12, PROBLEMS W96/W98). Removed from G_Coat and its
    levels (each: the piece whose faces face in, between 1.0 and 1.2 m). Idempotent (clothfix_belt_lining)."""
    import sys
    from aaa import wanderer_clothfix as CF
    out = {}
    for nm in ("G_Coat", "G_Coat_LOD1", "G_Coat_LOD2"):
        ob = bpy.data.objects.get(nm)
        if ob is None or int(ob.get("clothfix_belt_lining", 0)) >= 1:
            continue
        mw = ob.matrix_world
        r3 = mw.to_3x3()
        cx, cy, _hz = CF._hips_xy_z()
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.faces.ensure_lookup_table()
        comp, nc = CF._components(bm)
        size = [0] * nc
        inw = [0] * nc
        zlo = [9.0] * nc
        zhi = [-9.0] * nc
        for f in bm.faces:
            c = comp[f.index]
            p = mw @ f.calc_center_median()
            rad = (p.x - cx, p.y - cy)
            size[c] += 1
            n = r3 @ f.normal
            inw[c] += n.x * rad[0] + n.y * rad[1] < 0.0
            zlo[c] = min(zlo[c], p.z)
            zhi[c] = max(zhi[c], p.z)
        dead_c = {c for c in range(nc) if inw[c] > 0.8 * size[c] and zlo[c] > 1.0 and zhi[c] < 1.2}
        dead = [f for f in bm.faces if comp[f.index] in dead_c]
        verts = {v for f in dead for v in f.verts}
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        loose = [v for v in verts if v.is_valid and not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.update()
        ob["clothfix_belt_lining"] = 1
        out[nm] = len(dead)
    print("WA belt: the coat's lining under the band removed (faces):", out)
    return out


def third():
    """the strap's end on the band evened (VERSION 3): laid on the band it still carried the zigzag's facets as a rumpled patch
    with a highlight on each. Each of its vertices across the band is set at its own height on the band's face, STRAP_OUT out
    plus the strap's own thickness for its outer face, and the band-height part smoothed along the strap (the two faces kept)"""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    ob = bpy.data.objects["G_Gear"]
    mw = ob.matrix_world
    inv = mw.inverted()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    isl = _islands(bm)
    W = {v: mw @ v.co for v in bm.verts}

    def ext(vs, i):
        return max(W[v][i] for v in vs) - min(W[v][i] for v in vs)
    belt = max((vs for vs in isl if max(W[v].z for v in vs) < 1.2), key=lambda vs: ext(vs, 0) * ext(vs, 1))
    zb = min(W[v].z for v in belt)
    zt = max(W[v].z for v in belt)
    cx = sum(W[v].x for v in belt) / len(belt)
    cy = sum(W[v].y for v in belt) / len(belt)
    strap = max((vs for vs in isl if max(W[v].z for v in vs) > 1.45 and ext(vs, 2) > 0.3), key=len)
    sset = set(strap)
    end = [v for v in strap if W[v].z < zt + 0.03]
    faces = [f for f in {f for v in belt for f in v.link_faces} if abs((mw.to_3x3() @ f.normal).normalized().z) <= 0.7]
    bidx = {v: i for i, v in enumerate(belt)}
    btree = BVHTree.FromPolygons([W[v] for v in belt], [[bidx[v] for v in f.verts] for f in faces])
    # each vertex's depth in the strap (its outer face or its inner), kept: its offset off the band before
    off = {}
    for v in end:
        loc, _n, _fi, _d = btree.find_nearest(W[v])
        rad = Vector((loc.x - cx, loc.y - cy, 0.0)).normalized()
        off[v] = (W[v] - loc).dot(rad)
    lo = sorted(off.values())
    mid = lo[len(lo) // 2] if lo else 0.0
    for _it in range(4):                    # smoothed along the strap (heights and places), its own neighbours only
        P = {}
        for v in end:
            nb = [e.other_vert(v) for e in v.link_edges if e.other_vert(v) in sset]
            if nb:
                P[v] = W[v] * 0.6 + sum((W[b] for b in nb), Vector()) * (0.4 / len(nb))
        W.update(P)
    for v in end:
        loc, _n, _fi, _d = btree.find_nearest(W[v])
        rad = Vector((loc.x - cx, loc.y - cy, 0.0)).normalized()
        k = 1.0 - min(max((W[v].z - zt) / 0.03, 0.0), 1.0)     # (above the band eased back to the strap's own line)
        depth = STRAP_OUT + (0.003 if off[v] > mid else 0.0)     # (its two faces 3 mm apart)
        on = loc + rad * depth
        p = W[v].lerp(Vector((on.x, on.y, W[v].z)), k)
        p.z = max(p.z, zb + STRAP_UP)
        W[v] = p
        v.co = inv @ p
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    ob["clothfix_belt"] = VERSION
    print("WA belt (third): the strap's end on the band evened, %d vertices" % len(end))
    return {"strap_even": len(end)}
