"""The Cinder Caster (core/enemy/cinder_caster.gd): a bell-founder's hollowed from the Founder's Pits, heavy and
soot-black. Its build is its old recipe's (aaa_chars/cinder_caster.py); the shoulders and upper back crusted in cooled
slag cracked through with ember (painted on the skin, lit), a burnt leather kilt over torn breeches, and from its old
model the apron's bib and straps, the forearm guards, the smoked goggles on the brow, the iron cradle round the throat
(spitter.gd's sac hangs on Prop_sac) and the ladle of molten slag in the right fist (on Prop_hand_r)."""
import os
import sys

import bpy
import numpy as np

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "aaa_chars"))      # (the old recipe imports robed)
from aaa_foes import _carried as K  # noqa: E402

LEATHER = (0.17, 0.11, 0.075)
SPEC = {
    "skin": "middleage_caucasian_male", "flesh": (0.115, 0.1, 0.095), "bruise": (0.17, 0.07, 0.045), "glow": (1.0, 0.38, 0.08),
    "body": 0.42, "claws": 0.02, "prop_ref": "Hips", "clear": ("G_Apron",), "under": ("G_Breeches",),
    "props": ("G_Bib", "G_Straps", "G_Guards", "G_Goggles", "G_Cradle", "G_Ladle", "G_Molten"),
    "pieces": [("Breeches", "toigo_wool_pants", 0.4, (0.13, 0.105, 0.08), "hide", ("calf_l", -0.1)),
               ("Apron", "toigo_long_full_skirt", 0.6, LEATHER, "skirt", ("calf_l", 0.02))],
}


def skin(c):
    """The slag: a crust over the shoulders, the nape and the upper back, broken into plates; ember in the cracks between
    them. Burnt patches up the forearms."""
    p, P, smooth, fbm = c["p"], c["P"], c["smooth"], c["fbm"]
    sz = P["upperarm_l"].z
    cap = np.maximum(np.exp(-(np.linalg.norm(p - np.array(P["upperarm_l"]), axis=1) / 0.12) ** 2),
                     np.exp(-(np.linalg.norm(p - np.array(P["upperarm_r"]), axis=1) / 0.12) ** 2))
    back = smooth(P["spine_03"].y - 0.01, P["spine_03"].y + 0.05, p[:, 1]) * smooth(sz - 0.3, sz - 0.14, p[:, 2])
    m = np.maximum(cap, back) * smooth(P["head"].z + 0.03, P["head"].z - 0.03, p[:, 2])
    crust = smooth(0.42, 0.58, m + 0.45 * (fbm(p, 14.0, 3.0) - 0.5))
    cell = np.abs(fbm(p, 22.0, 11.0, 3) - 0.5)
    crack = (1.0 - smooth(0.0, 0.035, cell)) * crust
    plate = crust * (1.0 - crack)
    rock = np.array((0.045, 0.04, 0.038), np.float32) * (0.6 + 0.8 * fbm(p, 60.0, 5.0))[:, None]
    c["col"][:] = c["col"] * (1.0 - crust[:, None]) + rock * crust[:, None]
    c["col"] += np.array((0.5, 0.11, 0.01), np.float32) * (crack * 0.6)[:, None]
    c["height"] += 0.9 * plate * (0.7 + 0.6 * fbm(p, 40.0, 8.0)) - 0.3 * crack
    c["rough"][:] = c["rough"] * (1.0 - crust) + 0.88 * crust
    c["ao"] *= 1.0 - 0.45 * crack
    c["glow"] += crack * (0.35 + 0.65 * smooth(0.3, 0.7, fbm(p, 5.0, 17.0)))
    # the throat swollen with slag: its heat shows in the veins under the jaw
    nz = P["neck_01"].z
    throat = smooth(P["neck_01"].y - 0.01, P["neck_01"].y - 0.05, p[:, 1]) * smooth(nz - 0.05, nz, p[:, 2]) * smooth(nz + 0.05, nz + 0.02, p[:, 2])
    hot = (1.0 - smooth(0.0, 0.03, np.abs(fbm(p, 26.0, 41.0, 3) - 0.5))) * throat
    c["col"] += np.array((0.45, 0.1, 0.01), np.float32) * (hot * 0.5)[:, None]
    c["glow"] += 0.7 * hot
    burn = np.zeros(len(p), np.float32)                       # the forearms cooked at the pour
    for s in "lr":
        a, b = np.array(P["lowerarm_" + s]), np.array(P["hand_" + s])
        tt = ((p - a) @ (b - a)) / ((b - a) @ (b - a))
        t = np.clip(tt, 0.0, 1.0)
        # (the forearm only, fading out before the wrist: the cut was a ball round the wrist joint, a flat salmon patch
        # across the back of the hand that read in the engine as dark facets, 10 Dec)
        near = smooth(0.09, 0.07, np.linalg.norm(p - (a + t[:, None] * (b - a)), axis=1)) * (1.0 - smooth(0.7, 0.92, tt))
        burn = np.maximum(burn, near * smooth(0.5, 0.66, fbm(p, 16.0, 23.0)))
    char = (0.6 + 0.8 * fbm(p, 70.0, 29.0))[:, None]                # (blistered and crazed, not flat)
    c["col"][:] = c["col"] * (1.0 - 0.55 * burn[:, None]) + np.array((0.19, 0.06, 0.04), np.float32) * char * (0.55 * burn)[:, None]
    c["height"] += burn * (0.5 * fbm(p, 60.0, 31.0) - 0.25) - 0.12 * burn
    c["rough"] += 0.2 * (1.0 - crust) - 0.12 * burn                  # soot is matt; a burn is only a little slick


def _molten(o):
    """The ladle's slag, a flat lit disc on the old model: a cooling skin broken into rafts over the melt."""
    me = o.data
    co = np.array([v.co for v in me.vertices], np.float32)
    q = (co - co.mean(0)) @ np.linalg.svd(co - co.mean(0), full_matrices=False)[2][:2].T      # the disc's own plane
    q = q / np.abs(q).max() * 0.48 + 0.5
    uv = me.uv_layers.active or me.uv_layers.new()
    for lp in me.loops:
        uv.data[lp.index].uv = q[lp.vertex_index]
    n = 256
    g = (np.indices((n, n)).transpose(1, 2, 0)[..., ::-1] + 0.5) / n
    p3 = np.dstack([g, np.zeros((n, n))]).reshape(-1, 3).astype(np.float32)
    raft = (K.B.smooth(0.5, 0.58, K.B.fbm(p3, 5.0, 2.0)) * K.B.smooth(0.0, 0.02, np.abs(K.B.fbm(p3, 9.0, 6.0, 3) - 0.5))).reshape(n, n)
    hot = (1.0 - raft) * (1.0 - 0.45 * K.B.smooth(0.4, 1.0, np.linalg.norm(g - 0.5, axis=2) * 2.0))
    alb = np.array((0.05, 0.045, 0.04), np.float32) * raft[..., None] + np.array((0.5, 0.12, 0.02), np.float32) * (1.0 - raft)[..., None]
    orm = np.dstack([np.ones((n, n)), 0.35 + 0.5 * raft, np.zeros((n, n))]).astype(np.float32)
    emit = np.array((1.0, 0.34, 0.05), np.float32) * hot[..., None] + np.array((0.25, 0.3, 0.2), np.float32) * (hot ** 4)[..., None]
    K.B.material(o, "Molten", bpy.app.tempdir, alb, K.B.normal(K.B.blur(raft), 4.0), orm, emit, False, True)


def _seat_ladle(ladle, molten):
    """The ladle's butt cap stood 5 mm off the handle's end and its bowl 12 mm off the other (a cap floated over the handle
    in the close-up): both come to the handle, 4 and 8 mm over it."""
    bits = sorted(K.parts(ladle), key=lambda p: sum(ladle.data.vertices[i].co.y for i in p) / len(p))
    if len(bits) != 3:
        print("CINDER ladle: %d parts, not a cap, a handle and a bowl: not seated" % len(bits))
        return
    ys = [(min(ladle.data.vertices[i].co.y for i in p), max(ladle.data.vertices[i].co.y for i in p)) for p in bits]
    cap, bowl = bits[0], bits[-1]
    for part, dy in ((cap, ys[1][0] - ys[0][1] + 0.004), (bowl, ys[1][1] - ys[2][0] - 0.008)):
        for i in part:
            ladle.data.vertices[i].co.y += dy
        if part is bowl:
            for v in molten.data.vertices:
                v.co.y += dy
    print("CINDER ladle: %d parts, cap moved %.3f, bowl moved %.3f" % (len(bits), ys[1][0] - ys[0][1] + 0.004, ys[1][1] - ys[2][0] - 0.008))


def _lum(o):
    node = K.albedo(o)
    w, h = node.image.size
    hit = K.B.posmap(o, w)[1]
    a = np.empty(w * h * 4, np.float32)
    node.image.pixels.foreach_get(a)
    return float((a.reshape(h, w, 4)[hit][:, :3] @ K.B.LUM).mean())


def _bvh(objs):
    from mathutils.bvhtree import BVHTree
    vs, ps = [], []
    for u in objs:
        n = len(vs)
        vs += [v.co.copy() for v in u.data.vertices]
        ps += [[n + i for i in q.vertices] for q in u.data.polygons]
    return BVHTree.FromPolygons(vs, ps)


def _top(apron):
    """The apron's top edge: its vertices, and a tree of them to ask how near a place is to it."""
    import bmesh
    from mathutils.kdtree import KDTree
    bm = bmesh.new()
    bm.from_mesh(apron.data)
    high = max(v.co.z for v in bm.verts)
    top = [(v.index, v.co.copy()) for v in bm.verts if v.is_boundary and v.co.z > high - 0.15]
    bm.free()
    kd = KDTree(len(top))
    for i, (_k, co) in enumerate(top):
        kd.insert(co, i)
    kd.balance()
    return [k for k, _co in top], kd


def _lip(apron, idx, bvh, inside=0.005, drop=0.004):
    """The apron's waist closed: the fitted skirt's top stood 1-2 cm off the flanks and the back, and the eye went down
    behind it (a dark notch at the waist where the belt ends, 14 Dec). A strip from its top edge level in to `inside`
    under what it is worn over (the body and the breeches: under the bib's hem, not up to it; level, not to the nearest
    of the belly over it, which turned the strip up and showed its underside). Last, after the belt and the apron are
    stood off the breeches: K.over would push it out."""
    import bmesh
    from mathutils import Vector
    bm = bmesh.new()
    bm.from_mesh(apron.data)
    bm.verts.ensure_lookup_table()
    top = {bm.verts[i] for i in idx}
    mid = sum((v.co for v in top), Vector()) / len(top)
    edges = [e for e in bm.edges if e.is_boundary and e.verts[0] in top and e.verts[1] in top]
    uv, src = bm.loops.layers.uv.active, {}
    for e in edges:                                        # the picture at each top edge: at its ends, the way into the cloth, how much of it to a metre
        at = {l.vert: l[uv].uv.copy() for l in e.link_faces[0].loops}
        a, b = e.verts
        along, c = at[b] - at[a], at[next(v for v in e.link_faces[0].verts if v not in (a, b))] - at[a]
        inn = c - along * (c.dot(along) / max(along.length_squared, 1e-12))
        src[frozenset((a, b))] = (at, inn.normalized(), along.length / max((b.co - a.co).length, 1e-9))
    new = bmesh.ops.extrude_edge_only(bm, edges=edges)["geom"]
    for v in (g for g in new if isinstance(g, bmesh.types.BMVert)):
        at = v.co - Vector((0.0, 0.0, drop))
        way = Vector((mid.x - at.x, mid.y - at.y, 0.0)).normalized()
        hit = bvh.ray_cast(at, way, 0.3)[0]
        v.co = hit + way * inside if hit is not None else at + way * 0.02
    # the strip's picture: the cloth just under the edge, turned over it (the extrusion left every strip face the edge's
    # own line of the picture, drawn out across it: stripes on the lip, 15 Dec); never past the edge, where the picture is clear
    put = {}
    for f in (g for g in new if isinstance(g, bmesh.types.BMFace)):
        at, inn, scale = src[frozenset(v for v in f.verts if v in top)]
        for l in f.loops:
            if l.vert in top:
                l[uv].uv = at[l.vert]
            else:
                old = l.link_loop_next.vert if l.link_loop_next.vert in top else l.link_loop_prev.vert
                put.setdefault(l.vert, []).append((l, at[old] + inn * scale * (l.vert.co - old.co).length))
    for v, ls in put.items():                              # (one place for a strip vertex where its two faces agree: no seam along the lip)
        mean = sum((q for _l, q in ls), Vector((0.0, 0.0))) / len(ls)
        for l, q in ls:
            l[uv].uv = mean if (q - mean).length < 0.02 else q
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(apron.data)
    bm.free()


def _hoop(belt_of, idx, unders, gap=0.006, bins=48):
    """The belt stood off what it is worn over as a band: every vertex straight out from the body's axis, by what the
    most buried vertex at its bearing and its edge (upper, lower: the skirt widens under it) needs, evened round the
    body, its heights kept. (K.over moves each vertex along the cloth's own faces: the apron's folds went into the
    belt and left a waved band.)"""
    import math
    from mathutils import Vector
    bvh = _bvh(unders)
    me = belt_of.data
    mid = sum((me.vertices[i].co for i in idx), Vector()) / len(idx)

    def short(co):                                              # (bearing in bins, the way out, how far under `gap` off the outermost of them)
        way = Vector((co.x - mid.x, co.y - mid.y, 0.0))
        r = way.length
        way /= r
        axis = Vector((mid.x, mid.y, co.z))
        hit = bvh.ray_cast(axis + way, -way, 1.0)[0]             # (from a metre out)
        return (math.atan2(way.x, -way.y) / math.tau % 1.0) * bins, way, 0.0 if hit is None else (hit - axis).dot(way) + gap - r
    at = {i: short(me.vertices[i].co) for i in idx}
    zs = [[me.vertices[i].co.z for i in idx if int(at[i][0]) % bins == k] for k in range(bins)]
    lo, hi = np.array([min(z) for z in zs]), np.array([max(z) for z in zs])
    need = np.zeros((2, bins))                                   # [lower edge, upper edge]
    for i, (a, _way, n) in at.items():
        k = int(a) % bins
        e = int(me.vertices[i].co.z > 0.5 * (lo[k] + hi[k]))
        need[e, k] = max(need[e, k], n)
    even = need.copy()
    for _ in range(2):
        even = (np.roll(even, 1, axis=1) + 2.0 * even + np.roll(even, -1, axis=1)) / 4.0
    need = np.maximum(need, even)
    need = (np.roll(need, 1, axis=1) + 2.0 * need + np.roll(need, -1, axis=1)) / 4.0
    for i, (a, way, _n) in at.items():
        k, f = int(a - 0.5) % bins, (a - 0.5) % 1.0
        both = need[:, k] * (1.0 - f) + need[:, (k + 1) % bins] * f
        kk = int(a) % bins
        t = (me.vertices[i].co.z - lo[kk]) / max(hi[kk] - lo[kk], 1e-4)
        me.vertices[i].co += way * float(both[0] * (1.0 - t) + both[1] * t)
    left = 0.0
    for i in idx:                                                # (what the evening left under, by its own)
        _a, way, n = short(me.vertices[i].co)
        if n > 0.0:
            me.vertices[i].co += way * n
            left = max(left, n)
    me.update()
    print("CINDER belt: out by up to %.0f mm at its lower edge, %.0f mm at its upper, %.0f mm more by single vertices" % (need[0].max() * 1000.0, need[1].max() * 1000.0, left * 1000.0))


def gear(arm, objs):
    by = K.named(objs)
    for n in ("G_Bib", "G_Straps", "G_Guards"):
        K.on_skin(by[n], by["G_Body"])
    top, rim = _top(by["G_Apron"])
    # worn in this order, each stood off the one under it: breeches, bib, apron, belt. (The belt went over the apron
    # first and the apron over the breeches after it, which took the belt's lower half into the leather again: a
    # thumb's width of belt showed, and pieces of the rest came through wherever the apron's fit to the legs moved.)
    # The apron's turned rim stays as it is cut (pushed out with the cloth under it, two of its faces folded over).
    K.over(by["G_Apron"], [by["G_Breeches"]], 0.006, lambda co: co.z > 0.4 and rim.find(co)[2] > 0.025)    # (the breeches' folds came through the apron's, a dark chevron at the thigh)
    K.over(by["G_Apron"], [by["G_Bib"]], 0.004, lambda co: co.z > 1.1)                         # (the bib's hem goes down behind the apron's waist)
    belt = min(K.parts(by["G_Straps"]), key=lambda part: max(by["G_Straps"].data.vertices[i].co.z for i in part))
    was = {i: by["G_Straps"].data.vertices[i].co.copy() for i in belt}
    K.over(by["G_Straps"], [by["G_Apron"], by["G_Breeches"]], 0.006, lambda co: co.z < 1.25)    # (the belt lay under the apron and its buckle came through it)
    for i, co in was.items():                                                                  # (the straps' ends so; the belt whole, as a hoop)
        by["G_Straps"].data.vertices[i].co = co
    _hoop(by["G_Straps"], belt, [by["G_Apron"], by["G_Breeches"]])
    _lip(by["G_Apron"], top, _bvh([by["G_Breeches"], by["G_Body"]]))
    _molten(by["G_Molten"])
    _seat_ladle(by["G_Ladle"], by["G_Molten"])
    K.tint(by["G_Bib"], (0.5, 0.4, 0.36), 0.8, 0.6, 1.0)
    # the straps' old atlas is near black: leather brown, as dark as the bib's mail is light
    lum = _lum(by["G_Straps"])
    print("CINDER straps were %.3f" % lum)
    K.tint(by["G_Straps"], tuple(np.array((0.26, 0.17, 0.11), np.float32) / max(lum, 0.02)), 0.8, 0.35, 2.0)
    K.tint(by["G_Guards"], (0.55, 0.45, 0.4), 0.8, 0.5, 3.0)
