"""The wanderer's bell sleeves rebuilt from the elbow down (Luke, 2 Dec: "also just the robe around the arms"; the critique's 7: the
cuffs' rims were a low-poly sawtooth of 5-8 cm notches with teal lining slivers along them, the trim a stretched strip above it).

What a bell was: an outer cloth and a lining, each cut 4.5x, ending in dagged teeth; the lining's edge stood out past the cloth's.

What this makes of G_BellL / G_BellR (and their two levels, the same rings thinned, never decimated): one sheet from just above the
elbow to a STRAIGHT end across the forearm, on the old bell's own shape (rays from outside onto the old cloth, so it hangs as it
hung), its last 6 cm a gold band whose edge is the sleeve's end, on the skirt's new texels (the two rows of runes, a whole
number of them round the end; the wool's patch in two mirrored gores); skin weights from the old cloth where each vertex lies;
no lining: the inside is the sheet's back, drawn dark (wanderer_cloth.gdshader `inside_dark`, set by WandererLook for the bells).
The old meshes are read for the build and then removed from the blend; a second run finds the sleeves built and leaves them.
The upper sleeves (G_SleeveL / R: shoulder to elbow, the seam under the mantle) are made new too (build_upper), and the bells'
weights set round the arm (reweight_bell): see those.

    tools/blender/run_guarded.sh blender -b --python tools/blender/wanderer_aaa.py -- --stage sleeves
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Quaternion, Vector
from mathutils.bvhtree import BVHTree

from aaa import wanderer_skirt as SKT

VERSION = 1
S0 = -0.10                  # the bell's top along the forearm (elbow 0 .. wrist 1): just above the elbow, under the upper sleeve
TILES = 6                   # band tiles (four runes each) round the end
SEG = {"": 6, "_LOD1": 3, "_LOD2": 2}          # columns a tile
ROWS = {"": 11, "_LOD1": 6, "_LOD2": 4}        # rings of cloth above the band
CLOTH_X0 = 96               # texels into the wool's patch (along the cloth) where the sleeve's top lies


def _old(ob):
    """the bell as it was (kept at the first run): world vertices, its outward faces' tree, its weights by group name"""
    name = ob.name.split("_LOD")[0] + "_old"
    me = bpy.data.meshes.get(name)
    if me is None:
        me = bpy.data.objects[ob.name.split("_LOD")[0]].data.copy()
        me.name = name
        me.use_fake_user = True
    return me


def build(side, tag=""):
    arm = bpy.data.objects["UmbralHumanoid"]
    ob = bpy.data.objects["G_Bell%s%s" % (side[0], tag)]
    base = bpy.data.objects["G_Bell" + side[0]]
    old = _old(ob)
    mw = base.matrix_world
    B = arm.data.bones
    E = arm.matrix_world @ B[side + "LowerArm"].head_local
    Wr = arm.matrix_world @ B[side + "Hand"].head_local
    fore = Wr - E
    L = fore.length
    a = fore / L
    u = (Vector((0, 0, 1)) - a * a.z).normalized()         # the sleeve's top side
    v = a.cross(u)
    W = [mw @ x.co for x in old.vertices]
    names = [g.name for g in base.vertex_groups]
    polys = []
    for p in old.polygons:
        c = mw @ p.center
        rad = (c - E) - a * (c - E).dot(a)
        if rad.length > 1e-5 and (mw.to_3x3() @ p.normal).dot(rad.normalized()) > 0.1:
            polys.append(list(p.vertices))
    tree = BVHTree.FromPolygons(W, polys)
    # where the old cloth ended: the teeth's roots (the low third of its reach round the arm)
    reach = {}
    for p in polys:
        for i in p:
            d = W[i] - E
            s = d.dot(a) / L
            k = int((math.atan2(d.dot(v), d.dot(u)) + math.pi) / (2 * math.pi) * 24) % 24
            reach[k] = max(reach.get(k, -1.0), s)
    s_end = float(np.percentile(list(reach.values()), 30))
    n = TILES * SEG[tag]
    rows = ROWS[tag]
    phi = [2.0 * math.pi * k / n for k in range(n)]
    dirs = [u * math.cos(f) + v * math.sin(f) for f in phi]

    def radius(s, d):
        o = E + a * (s * L)
        hit = tree.ray_cast(o + d * 0.6, -d, 0.6)
        return 0.6 - hit[3] if hit[0] is not None else float("nan")
    # the end ring first: its way round gives the band its width (a whole number of tiles, the runes unstretched)
    ss_fine = np.linspace(S0, s_end, 24)
    Rf = np.array([[radius(s, d) for d in dirs] for s in ss_fine])
    for k in range(n):                                    # a ray through a tooth's notch: the cloth above it carried down
        col = Rf[:, k]
        ok = ~np.isnan(col)
        col[~ok] = np.interp(np.flatnonzero(~ok), np.flatnonzero(ok), col[ok]) if ok.any() else 0.1
    Rf = SKT._blur(Rf, 1.0 * n / 36.0)
    Rf[1:-1] = 0.25 * Rf[:-2] + 0.5 * Rf[1:-1] + 0.25 * Rf[2:]
    ring = lambda s: [E + a * (s * L) + dirs[k] * float(np.interp(s, ss_fine, Rf[:, k])) for k in range(n)]
    end = ring(s_end)
    circ = sum((end[k] - end[(k + 1) % n]).length for k in range(n))
    band = circ / (2.0 * TILES)                           # m: the band's width (a tile is twice it long)
    s_band = s_end - band / L
    ss = [S0 + (s_band - S0) * j / rows for j in range(rows + 1)] + ([s_band + (s_end - s_band) * 0.5] if tag == "" else []) + [s_end]
    P = [ring(s) for s in ss]
    nb = len(ss) - (rows + 1)                             # rings of the band under its top
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    uvl = bm.loops.layers.uv.new("UVMap")
    uv2 = bm.loops.layers.uv.new("UV2")
    inv = ob.matrix_world.inverted()
    gi = {g.name: g.index for g in ob.vertex_groups}
    otree = BVHTree.FromPolygons(W, [list(p.vertices) for p in old.polygons])
    opoly = old.polygons
    V = []
    for j in range(len(ss)):
        row = []
        for k in range(n):
            x = bm.verts.new(inv @ P[j][k])
            loc, _n, fi, _d = otree.find_nearest(P[j][k])
            acc = {}
            vs = opoly[fi].vertices
            ws = [1.0 / max((W[i] - loc).length, 1e-5) for i in vs]
            for i, wk in zip(vs, ws):
                for g in old.vertices[i].groups:
                    acc[names[g.group]] = acc.get(names[g.group], 0.0) + g.weight * wk
            top = sorted(acc.items(), key=lambda t: -t[1])[:4]
            tot = sum(w for _g, w in top) or 1.0
            for g, w in top:
                if g in gi:
                    x[dl][gi[g]] = w / tot
            row.append(x)
        V.append(row)
    x0, y0, tw, th = SKT.TILE_CLOTH
    arc = [[0.0] for _ in ss]
    for j in range(len(ss)):
        for k in range(n):
            arc[j].append(arc[j][-1] + (P[j][k] - P[j][(k + 1) % n]).length)

    def cloth_uv(j, kk, second):
        g = 0 if kk <= n // 2 and not second else 1       # two gores, the second mirrored: no seam where they meet
        half = arc[j][n // 2]
        lat = (arc[j][kk] - half * 0.5) if g == 0 else (half * 1.5 - arc[j][kk])
        return ((x0 + CLOTH_X0 + (ss[j] - S0) * L * SKT.CLOTH_PXM) / SKT.ATLAS, (y0 + th * 0.5 + lat * SKT.CLOTH_PXM) / SKT.ATLAS)

    def band_uv(j, kk, t):
        return SKT._trim_uv(t % 2, (kk - t * SEG[tag]) / SEG[tag], (s_end - ss[j]) * L / band)
    mwo = ob.matrix_world
    for j in range(len(ss) - 1):
        for k in range(n):
            cs = ((j, k), (j, k + 1), (j + 1, k + 1), (j + 1, k))
            f = bm.faces.new([V[c[0]][c[1] % n] for c in cs])
            f.smooth = True
            t = k // SEG[tag]
            for l, c in zip(f.loops, cs):
                l[uvl].uv = band_uv(c[0], c[1], t) if j >= rows else cloth_uv(c[0], c[1], k >= n // 2)
                w = mwo @ l.vert.co
                l[uv2].uv = ((w.x + 0.6 * w.y) / SKT.WEAVE_TILE, w.z / SKT.WEAVE_TILE)
    bm.normal_update()
    c0 = next(iter(bm.faces))
    cc = mwo @ c0.calc_center_median()
    radial = (cc - E) - a * (cc - E).dot(a)
    if (mwo.to_3x3() @ c0.normal).dot(radial) < 0.0:      # the sheet's face is its outside
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    ob["clothfix_sleeve"] = VERSION
    return {"tris": sum(len(p.vertices) - 2 for p in ob.data.polygons), "end": round(s_end, 3), "band_m": round(band, 4), "round_m": round(circ, 3)}


UPPER_END = 0.06            # the upper sleeve ends here along the forearm (elbow 0 .. wrist 1): a straight cut just under the elbow


def trim_upper(side, tag=""):
    """the upper sleeve's lower end: it ran on down the forearm inside the bell as a narrow ragged funnel (round an arm that was
    not there; the glove's forearm now stood through it) and showed over the bell's top as an uneven edge with slivers. Cut straight
    across the forearm at UPPER_END: a clean edge over the bell's top, nothing inside the bell but the arm."""
    ob = bpy.data.objects.get("G_Sleeve%s%s" % (side[0], tag))
    if ob is None or int(ob.get("clothfix_sleeve_end", 0)) >= VERSION:
        return 0
    arm = bpy.data.objects["UmbralHumanoid"]
    E = arm.matrix_world @ arm.data.bones[side + "LowerArm"].head_local
    Wr = arm.matrix_world @ arm.data.bones[side + "Hand"].head_local
    a = (Wr - E).normalized()
    inv = ob.matrix_world.inverted()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n0 = len(bm.faces)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=inv @ (E + (Wr - E) * UPPER_END),
                           plane_no=inv.to_3x3() @ a, clear_outer=True)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    n1 = len(bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    ob["clothfix_sleeve_end"] = VERSION
    return n0 - n1


# ------------------------------------------------------------------------------------------------ the upper sleeves (W98)

UP_VERSION = 2
UP_COLS = {"": 20, "_LOD1": 12, "_LOD2": 8}             # columns round the arm
UP_T = {"": (-0.38, -0.33, -0.27, -0.19, -0.10, 0.0, 0.12, 0.26, 0.40, 0.54, 0.68, 0.80),      # rings along the upper arm
        "_LOD1": (-0.38, -0.30, -0.19, -0.06, 0.12, 0.33, 0.56, 0.80),                           # (shoulder joint 0 .. elbow 1)
        "_LOD2": (-0.38, -0.24, -0.06, 0.22, 0.54, 0.80)}
UP_BEND = {"": 4, "_LOD1": 3, "_LOD2": 2}               # rings round the elbow's bend
UP_R = 0.084                # m: the sleeve's radius round the arm
UP_ELBOW = 0.09             # m: the radius the sleeve's middle line turns the elbow on (not under the sleeve's own: no ring crosses another)
UP_PAST = 0.012             # m: the sleeve's end past the bend, on the forearm (over the bell's top)
UP_BLEND = 0.06             # m either side of the elbow: the upper arm's weight hands to the forearm's (the bell's top rings the same)
UP_SHOULDER = (-0.30, 0.42)  # along the upper arm: the coat's own weights there (its shoulder) hand to the upper arm's
UP_X0 = 20                  # texels into the wool's patch where the sleeve's cap lies


def _cap(t):
    """the sleeve's cap: closed inside the shoulder, full by the joint (a set-in sleeve's head)"""
    x = min(max((t + 0.40) / 0.40, 0.0), 1.0)
    return math.sin(x * math.pi * 0.5) ** 0.75


def _elbow_w(e):
    """the forearm's share of a vertex `e` m past the elbow along the arm (- above it)"""
    x = min(max((e + UP_BLEND) / (2.0 * UP_BLEND), 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def build_upper(side, tag=""):
    """G_Sleeve<side><tag> made new from the shoulder (Luke, 2 Dec: the upper sleeves were the old cloth cut 4.5x: a lumpy puff with
    the mantle's shade baked on it, a ragged cap standing through the coat's shoulder in slits, its end cut across the forearm).
    One tube round the arm's own line: a closed cap inside the coat's shoulder (the seam is where the tube leaves the coat: one
    clean line under the mantle), down the upper arm, round the elbow on a turn its own radius wide (no ring crosses another when
    the elbow bends), ending just past the bend over the bell's top; a few soft folds along it, on the wool's patch (no baked
    shade); weights: the coat's own at the shoulder, handing to the upper arm, handing to the forearm across the elbow by the
    same rule as the bell's top (the two move as one cloth). Its levels are the same tube with fewer rings."""
    arm = bpy.data.objects["UmbralHumanoid"]
    ob = bpy.data.objects["G_Sleeve%s%s" % (side[0], tag)]
    coat = bpy.data.objects["G_Coat"]
    B = arm.data.bones
    aw = arm.matrix_world
    S = aw @ B[side + "UpperArm"].head_local
    E = aw @ B[side + "LowerArm"].head_local
    Wr = aw @ B[side + "Hand"].head_local
    a = (E - S).normalized()
    f = (Wr - E).normalized()
    Lu = (E - S).length
    up = Vector((0, 0, 1))
    front = Vector((0, -1, 0))
    # the middle line: the upper arm's, the elbow's turn (an arc tangent to both bones), a little of the forearm's
    ang = a.angle(f)
    tan = UP_ELBOW * math.tan(ang * 0.5)                  # the turn starts and ends this far from the elbow
    axis = a.cross(f).normalized()
    centre = E - a * tan + axis.cross(a) * UP_ELBOW       # the turn's centre (on the inside of the bend)
    rings = []                                            # (centre, normal, metres past the elbow along the line, 0..1 along the upper arm)
    for t in UP_T[tag]:
        rings.append((S + a * (t * Lu), a, t * Lu - Lu, t))
    nb = UP_BEND[tag]
    for i in range(nb + 1):
        w = i / nb
        q = Quaternion(axis, ang * w)
        nrm = q @ a
        c = centre + q @ (E - a * tan - centre)
        rings.append((c, nrm, UP_ELBOW * ang * (w - 0.5), 1.0))
    rings.append((E + f * (tan + UP_PAST), f, UP_ELBOW * ang * 0.5 + UP_PAST, 1.0))
    n = UP_COLS[tag]
    u0 = (up - a * a.z).normalized()
    # the coat as it is: its shoulder's weights for the cap
    cw = coat.matrix_world
    CW = [cw @ x.co for x in coat.data.vertices]
    ctree = BVHTree.FromPolygons(CW, [list(p.vertices) for p in coat.data.polygons])
    cnames = [g.name for g in coat.vertex_groups]
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    uvl = bm.loops.layers.uv.new("UVMap")
    uv2 = bm.loops.layers.uv.new("UV2")
    inv = ob.matrix_world.inverted()
    gi = {g.name: g.index for g in ob.vertex_groups}

    def group(name):
        if name not in gi:
            gi[name] = ob.vertex_groups.new(name=name).index
        return gi[name]
    V = []
    P = []
    for (c, nrm, e, t) in rings:
        q = a.rotation_difference(nrm)                    # the ring's frame carried round the bend (no twist)
        u = q @ u0
        v = nrm.cross(u)
        row = []
        prow = []
        cap = _cap(t) if t < 0.0 else 1.0
        for k in range(n):
            ph = 2.0 * math.pi * k / n
            d = u * math.cos(ph) + v * math.sin(ph)
            # round the arm, a little fuller front and back than above and below; under the mantle's hem a finger slimmer on top;
            # three soft folds along it that fade toward the cap
            r = UP_R * (1.0 + 0.045 * (d.dot(front) ** 2 - d.dot(up) ** 2))
            r -= 0.006 * max(d.dot(up), 0.0) * max(min((t - 0.35) / 0.25, 1.0), 0.0)
            r += 0.0035 * math.sin(3.0 * ph + 1.3 + 2.2 * max(t, 0.0)) * max(min((t + 0.1) / 0.5, 1.0), 0.0)
            p = c + d * (r * cap)
            x = bm.verts.new(inv @ p)
            wl = _elbow_w(e)
            ws = 1.0 - min(max((t - UP_SHOULDER[0]) / (UP_SHOULDER[1] - UP_SHOULDER[0]), 0.0), 1.0)
            ws = ws * ws * (3.0 - 2.0 * ws) if t < 1.0 else 0.0
            acc = {side + "LowerArm": wl, side + "UpperArm": (1.0 - wl) * (1.0 - ws)}
            if ws > 0.0:                                  # the coat's own weights where the cap lies in its shoulder
                loc, _n, fi, _d = ctree.find_nearest(p)
                vs = coat.data.polygons[fi].vertices
                wk = [1.0 / max((CW[i] - loc).length, 1e-5) for i in vs]
                sub = {}
                for i, kq in zip(vs, wk):
                    for g in coat.data.vertices[i].groups:
                        nm = cnames[g.group]
                        if not nm.startswith("Cloth_"):
                            sub[nm] = sub.get(nm, 0.0) + g.weight * kq
                top = sorted(sub.items(), key=lambda it: -it[1])[:2]
                tot = sum(w for _g, w in top) or 1.0
                for g, w in top:
                    acc[g] = acc.get(g, 0.0) + (1.0 - wl) * ws * w / tot
            tot = sum(acc.values())
            for g, w in acc.items():
                if w / tot > 0.004:
                    x[dl][group(g)] = w / tot
            row.append(x)
            prow.append(p)
        V.append(row)
        P.append(prow)
    x0, y0, _tw, th = SKT.TILE_CLOTH
    along = [0.0]
    for j in range(1, len(rings)):
        along.append(along[-1] + max((P[j][k] - P[j - 1][k]).length for k in range(n)))
    arc = []
    for j in range(len(rings)):
        row = [0.0]
        for k in range(n):
            row.append(row[-1] + (P[j][k] - P[j][(k + 1) % n]).length)
        arc.append(row)
    full = max(r[-1] for r in arc)                        # the widest ring's way round: every ring's texels spread from the middle

    def uv(j, kk, second):
        half = arc[j][n // 2]
        lat = (arc[j][kk] - half * 0.5) if kk <= n // 2 and not second else (half * 1.5 - arc[j][kk])
        return ((x0 + UP_X0 + along[j] * SKT.CLOTH_PXM) / SKT.ATLAS, (y0 + th * 0.5 + lat * SKT.CLOTH_PXM) / SKT.ATLAS)
    mwo = ob.matrix_world
    for j in range(len(rings) - 1):
        for k in range(n):
            cs = ((j, k), (j, k + 1), (j + 1, k + 1), (j + 1, k))
            fc = bm.faces.new([V[c[0]][c[1] % n] for c in cs])
            fc.smooth = True
            for l, c in zip(fc.loops, cs):
                l[uvl].uv = uv(c[0], c[1], k >= n // 2)   # two gores, the second mirrored: no seam where they meet
                w = mwo @ l.vert.co
                l[uv2].uv = ((w.x + 0.6 * w.y) / SKT.WEAVE_TILE, w.z / SKT.WEAVE_TILE)
    cap = bm.faces.new(V[0])                              # (the cap's top, inside the shoulder: closed)
    cap.smooth = True
    for l in cap.loops:
        l[uvl].uv = uv(0, 0, False)
        w = mwo @ l.vert.co
        l[uv2].uv = ((w.x + 0.6 * w.y) / SKT.WEAVE_TILE, w.z / SKT.WEAVE_TILE)
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    probe = bm.faces[n * 6 % len(bm.faces)]
    pc = mwo @ probe.calc_center_median()
    jr = min(range(len(rings)), key=lambda j: (rings[j][0] - pc).length)
    if (mwo.to_3x3() @ probe.normal).dot(pc - rings[jr][0]) < 0.0:      # the tube's face is its outside
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    ob["clothfix_sleeve_up"] = UP_VERSION
    ob["clothfix_sleeve_end"] = VERSION                   # (stage_lods leaves the levels to this)
    return {"tris": sum(len(p.vertices) - 2 for p in ob.data.polygons), "rings": len(rings), "round_m": round(full, 3), "length_m": round(along[-1], 3)}


def reweight_bell(side, tag=""):
    """the bell's weights set round the arm (they were the old cloth's, by length alone: the whole end ring swung on the sleeve's
    chain, so its top lifted off the forearm and dug into the glove): across the elbow the same rule as the upper sleeve's end
    (the two move as one); along the forearm the cloth that lies ON the arm stays the forearm's, the cloth that hangs under it
    goes to the chain's two bones, more toward the end."""
    ob = bpy.data.objects.get("G_Bell%s%s" % (side[0], tag))
    if ob is None or int(ob.get("clothfix_bell_w", 0)) >= UP_VERSION:
        return 0
    arm = bpy.data.objects["UmbralHumanoid"]
    B = arm.data.bones
    aw = arm.matrix_world
    E = aw @ B[side + "LowerArm"].head_local
    Wr = aw @ B[side + "Hand"].head_local
    f = (Wr - E).normalized()
    L = (Wr - E).length
    c0 = aw @ B["Cloth_sleeve%s_0_0" % side[0]].head_local
    c1 = aw @ B["Cloth_sleeve%s_0_1" % side[0]].head_local
    s0 = (c0 - E).dot(f) / L
    s1 = (c1 - E).dot(f) / L
    mw = ob.matrix_world
    names = {g.index: g.name for g in ob.vertex_groups}
    gi = {g.name: g.index for g in ob.vertex_groups}
    for nm in (side + "UpperArm", side + "LowerArm", "Cloth_sleeve%s_0_0" % side[0], "Cloth_sleeve%s_0_1" % side[0]):
        if nm not in gi:
            gi[nm] = ob.vertex_groups.new(name=nm).index
    n = 0
    for vtx in ob.data.vertices:
        p = mw @ vtx.co
        d = p - E
        s = d.dot(f) / L
        rad = d - f * d.dot(f)
        under = 0.5 - 0.5 * (rad.normalized().z if rad.length > 1e-5 else 0.0)        # 0 the cloth on top of the arm .. 1 under it
        wl = _elbow_w(s * L)
        hang = max(min((s - 0.30) / 0.60, 1.0), 0.0)
        hang = hang * hang * (3.0 - 2.0 * hang) * (0.30 + 0.70 * under)             # the chain's share
        tip = max(min((s - s0) / max(s1 - s0, 1e-4), 1.0), 0.0)                    # which of its two bones
        acc = {side + "UpperArm": 1.0 - wl, side + "LowerArm": wl * (1.0 - hang),
               "Cloth_sleeve%s_0_0" % side[0]: wl * hang * (1.0 - tip), "Cloth_sleeve%s_0_1" % side[0]: wl * hang * tip}
        for g in list(vtx.groups):
            ob.vertex_groups[g.group].remove([vtx.index])
        for g, w in acc.items():
            if w > 0.004:
                ob.vertex_groups[gi[g]].add([vtx.index], w, "REPLACE")
        n += 1
    ob["clothfix_bell_w"] = UP_VERSION
    return n


def built(part):
    """G_<part> and its levels all carry the rebuilt sleeve (stage_lods then leaves its levels alone)"""
    obs = [bpy.data.objects.get("G_%s%s" % (part, t)) for t in ("", "_LOD1", "_LOD2")]
    return all(o is not None and int(o.get("clothfix_sleeve", 0)) >= VERSION for o in obs)


def run():
    out = {}
    for side in ("Left", "Right"):
        if built("Bell" + side[0]):
            print("WA sleeves: G_Bell%s already rebuilt" % side[0])
            continue
        for tag in ("", "_LOD1", "_LOD2"):
            if bpy.data.objects.get("G_Bell%s%s" % (side[0], tag)) is not None:
                out["G_Bell%s%s" % (side[0], tag)] = build(side, tag)
    up = {}
    for side in ("Left", "Right"):
        for tag in ("", "_LOD1", "_LOD2"):
            o = bpy.data.objects.get("G_Sleeve%s%s" % (side[0], tag))
            if o is not None and int(o.get("clothfix_sleeve_up", 0)) < UP_VERSION:
                up[o.name] = build_upper(side, tag)
    print("WA sleeves: the upper sleeves made new from the shoulder:", up or "already built")
    rw = {"G_Bell%s%s" % (side[0], tag): reweight_bell(side, tag) for side in ("Left", "Right") for tag in ("", "_LOD1", "_LOD2")}
    print("WA sleeves: the bells' weights set round the arm (vertices):", rw)
    for me in [m for m in bpy.data.meshes if m.name.startswith("G_Bell") and m.name.endswith("_old")]:
        bpy.data.meshes.remove(me)                        # (the old bells: read for the build, then gone from the blend)
    print("WA sleeves:", out)
    return out
