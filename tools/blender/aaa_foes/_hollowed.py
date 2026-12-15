"""What the hollowed share (the Wretch, the Gaunt, the Pilgrim; not a kind: no SPEC): a starved trunk and linen bindings
painted in the body's own space for tools/blender/aaa_foe.py's skin(c) hook, the monk's robe taken apart into its parts
and its picture averaged down (fit), and the skin a cloth covers whole taken out from under it (gear)."""
import numpy as np


def starve(c, k=1.0):
    """The cage showing through: ribs that fall away from the breastbone and climb to the spine, the costal arch with
    the belly sunk under it, the breastbone's groove, collarbones with the hollows over them, the shoulder blades'
    edges and the knobs of the spine. k: how deep (1 = the Wretch)."""
    p, P, smooth, fbm = c["p"], c["P"], c["smooth"], c["fbm"]
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    ax = np.abs(x)
    pel, neck, sx = P["pelvis"].z, P["neck_01"].z, abs(P["upperarm_l"].x)
    H = neck - pel
    k = min(k, 1.6)
    zn, zx, zm = pel + 0.86 * H, pel + 0.52 * H, pel + 0.33 * H       # the throat's notch, the breastbone's end, the lowest rib
    trunk = smooth(sx - 0.012, sx - 0.04, ax) * (z > pel) * (z < neck + 0.03)
    cy = float(np.median(y[(ax < sx - 0.04) & (z > zm) & (z < zn)]))
    a = np.arctan2(ax, -(y - cy))                                     # round the trunk: 0 the front, pi the spine
    front, back = smooth(1.75, 1.35, a), smooth(1.75, 2.15, a)
    sp = (zn - zx) / 6.2
    low = np.clip((zn - z) / (zn - zm), 0.0, 1.0)                     # the lower the rib, the further it falls to the flank
    fall = -(0.04 + 0.13 * low) * H * smooth(0.0, 1.15, a) + 0.2 * H * smooth(1.15, np.pi, a)
    arch = zx - (zx - zm) * smooth(0.0, 1.25, a) ** 0.8
    r = 0.5 + 0.5 * np.cos((z + 0.006 * (fbm(p, 11.0, 41.0) - 0.5) - fall - zx) / sp * 2.0 * np.pi)
    cage = trunk * smooth(0.0, 0.012, z - arch) * (1.0 - 0.65 * smooth(zx + 0.25 * (zn - zx), zn, z)) * smooth(zn + 0.01, zn - 0.03, z)
    cage *= 1.0 - front * 0.85 * smooth(0.04, 0.014, ax)              # the breastbone is a plate
    cage *= 1.0 - back * smooth(0.055, 0.025, ax)                     # the spine's own furrow
    cage *= 1.0 - 0.85 * back * smooth(zx - 0.01, zx + 0.05, z) * smooth(0.035, 0.07, ax)     # the blades lie over the upper ribs
    cage *= (1.0 - 0.4 * back) * (0.7 + 0.6 * fbm(p, 8.0, 43.0)) * k
    gap = cage * smooth(0.55, 0.1, r)
    c["height"] += 0.55 * cage * (r ** 1.3 - 0.5)
    c["col"] *= (1.0 - (0.26 * gap - 0.07 * cage * smooth(0.6, 1.0, r)) / max(k, 1.0) ** 0.7)[:, None]     # (deeper is the normal's work)
    c["ao"] *= 1.0 - 0.3 * gap
    # the belly sunk under the arch, its rim standing
    d = arch - z
    under = trunk * front * smooth(pel + 0.02, pel + 0.12, z) * (d > 0.0) * k
    lip = trunk * front * np.exp(-((d + 0.004) / 0.009) ** 2) * smooth(0.02, 0.06, ax) * k
    shade = under * np.exp(-(d / 0.05) ** 2) * (0.35 + 0.65 * smooth(0.0, 0.06, ax))
    c["col"] *= (1.0 - 0.42 * shade + 0.08 * lip)[:, None]
    c["height"] += 0.4 * lip - 0.55 * under * np.exp(-(d / 0.08) ** 2)
    c["ao"] *= 1.0 - 0.4 * shade
    # the breastbone's groove and the pit at its end
    st = trunk * front * np.exp(-(x / 0.007) ** 2) * smooth(zx - 0.01, zx + 0.02, z) * smooth(zn, zn - 0.03, z)
    st = np.maximum(st, 0.4 * trunk * front * np.exp(-(x * x + (z - zx + 0.008) ** 2) / 0.008 ** 2))
    c["col"] *= (1.0 - 0.3 * st * min(k, 1.3))[:, None]
    c["height"] -= 0.35 * st
    # the collarbones, the hollows over and under them
    zc0, x1 = P["clavicle_l"].z + 0.012, sx - 0.015
    t = np.clip((ax - 0.02) / (x1 - 0.02), 0.0, 1.0)
    dz = z - (zc0 + 0.03 * t - 0.012 * np.sin(t * np.pi))
    on = smooth(cy + 0.03, cy - 0.01, y) * (ax > 0.012) * (ax < x1 + 0.02) * min(k, 1.4)
    bone = on * np.exp(-(dz / 0.009) ** 2)
    pit = on * (np.exp(-((dz - 0.026) / 0.015) ** 2) * smooth(0.03, 0.07, ax) + 0.6 * np.exp(-((dz + 0.022) / 0.012) ** 2))
    c["height"] += 0.6 * bone - 0.35 * pit
    c["col"] *= (1.0 + 0.14 * bone - 0.38 * pit)[:, None]
    c["ao"] *= 1.0 - 0.35 * pit
    # the spine: a knob to each vertebra in its furrow
    knob = trunk * back * np.exp(-(x / 0.011) ** 2) * smooth(pel + 0.03, pel + 0.08, z) * (0.5 + 0.5 * np.cos(z / 0.031 * 2.0 * np.pi)) ** 2
    furrow = trunk * back * np.exp(-((ax - 0.024) / 0.011) ** 2) * smooth(pel + 0.03, pel + 0.08, z)
    c["height"] += (0.42 * knob - 0.18 * furrow) * min(k, 1.4)
    c["col"] *= (1.0 + (0.1 * knob - 0.15 * furrow) * min(k, 1.4))[:, None]
    # the shoulder blades: the inner edge up from its lower corner, the hollow beside it
    q0, e = np.array((0.09, zx + 0.03)), np.array((-0.025, zn - 0.05 - zx - 0.03))
    s = np.clip(((ax - q0[0]) * e[0] + (z - q0[1]) * e[1]) / float(e @ e), 0.0, 1.0)
    dd = np.hypot(ax - q0[0] - s * e[0], z - q0[1] - s * e[1])
    inner = ax < q0[0] + s * e[0]
    edge = trunk * back * np.exp(-(dd / 0.017) ** 2) * min(k, 1.4)
    dark = trunk * back * np.exp(-((dd - 0.028) / 0.016) ** 2) * inner * min(k, 1.4)
    c["height"] += 0.35 * edge - 0.2 * dark
    c["col"] *= (1.0 + 0.07 * edge - 0.2 * dark)[:, None]


def bind(c, a, b, t0, t1, colour, seed=0.0, reach=0.075, pitch=0.022):
    """Linen wound round a limb from t0 to t1 of the way between two joints: each turn laps the last (a step in the
    height, a shadow under its edge), a second strip crosses it, the ends follow the winding, worn through in places."""
    p, P, smooth, fbm, noise3 = c["p"], c["P"], c["smooth"], c["fbm"], c["noise3"]
    A, B = np.array(P[a], np.float32), np.array(P[b], np.float32)
    d = B - A
    L = float(np.linalg.norm(d))
    d /= L
    q = p - A
    s = q @ d
    rad = q - s[:, None] * d
    near = np.nonzero((np.linalg.norm(rad, axis=1) < reach) & (s > (t0 - 0.15) * L) & (s < (t1 + 0.15) * L))[0]
    if not len(near):
        return
    q, s, rad = p[near], s[near], rad[near]
    e1 = np.cross(d, (0.0, 1.0, 0.0))
    e1 /= np.linalg.norm(e1)
    th = np.arctan2(rad @ np.cross(d, e1), rad @ e1) / (2.0 * np.pi)
    wob = 0.22 * (fbm(q, 14.0, seed) - 0.5) + 0.1 * (noise3(q, 160.0, seed + 1.0) - 0.5)
    h = s / pitch + th + wob                                           # the winding: one turn to a pitch
    v = h - np.floor(h)
    m = smooth(t0 * L / pitch, t0 * L / pitch + 0.06, h) * smooth(t1 * L / pitch, t1 * L / pitch - 0.06, h)
    m *= 1.0 - smooth(0.7, 0.74, fbm(q, 11.0, seed + 3.0))             # worn through
    h2 = s / (pitch * 1.9) - th + 0.3 + wob                            # the strip that crosses it
    v2 = h2 - np.floor(h2)
    over = (v2 < 0.42) * smooth(t0 + 0.04, t0 + 0.07, s / L) * smooth(t1 - 0.04, t1 - 0.07, s / L) * (fbm(q, 6.0, seed + 6.0) > 0.4)
    m = np.maximum(m, over)
    edge = np.where(over > 0.0, np.minimum(v2, 0.42 - v2) / 0.42, np.minimum(v, 1.0 - v) * 1.0)
    lap = np.where(over > 0.0, 0.85 + 0.15 * v2 / 0.42, 0.35 + 0.4 * v)
    grain = noise3(q, 650.0, seed + 2.0)
    lin = np.array(colour, np.float32) * (0.62 + 0.6 * fbm(q, 16.0, seed + 5.0))[:, None] * (0.82 + 0.36 * grain)[:, None]
    old = smooth(0.56, 0.7, fbm(q, 9.0, seed + 8.0))[:, None] * 0.7    # old blood, gone brown
    lin = lin * (1.0 - old) + np.array((0.17, 0.09, 0.07), np.float32) * old
    lin *= (0.78 + 0.34 * np.where(over > 0.0, v2 / 0.42, v))[:, None]   # each turn lit to its upper edge
    lin *= (1.0 - 0.7 * np.exp(-(edge / 0.13) ** 2))[:, None]           # each edge's shadow and grime
    lin *= (0.72 + 0.28 * smooth(0.0, 0.3, q[:, 2]))[:, None]           # the road's dirt on what is low
    mm = m[:, None]
    c["col"][near] = c["col"][near] * (1.0 - mm) + lin * mm
    c["height"][near] = c["height"][near] * (1.0 - 0.7 * m) + m * (lap + 0.12 * (grain - 0.5))
    c["rough"][near] = c["rough"][near] * (1.0 - m) + 0.92 * m
    c["ao"][near] *= 1.0 - 0.35 * m * np.exp(-(edge / 0.09) ** 2)
    c["glow"][near] *= 1.0 - m


def keep(o, want, top=None):
    """Only the loose parts `want(lo, hi)` picks stay (lo, hi: a part's corners; MakeHuman's robe is a body, a cape, two
    sleeves and a rope, each a part of its own), and of those nothing above `top`."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    left, gone = set(bm.verts), []
    while left:
        part, stack = set(), [left.pop()]
        while stack:
            v = stack.pop()
            part.add(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w in left:
                    left.discard(w)
                    stack.append(w)
        co = np.array([v.co[:] for v in part])
        if not want(co.min(0), co.max(0)):
            gone += part
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    if top is not None:                                               # a level cut (whole faces taken left a stair of them)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0.0, 0.0, top), plane_no=(0.0, 0.0, 1.0),
                               clear_outer=True)
    bm.to_mesh(o.data)
    bm.free()


def _round(yc):
    """Round the trunk's upright axis through y = yc: (the angle of a place from straight ahead, the unit way out at an angle)."""
    import math
    from mathutils import Vector
    return (lambda c: math.atan2(c.x, -(c.y - yc))), (lambda t: Vector((math.sin(t), -math.cos(t), 0.0)))


def _out(bvh, way, yc, z, xmax=0.25):
    """How far from the axis the outermost surface of `bvh` stands, a way out at a height (an arm, further than xmax to
    the side, is looked through); None where nothing is."""
    from mathutils import Vector
    axis = Vector((0.0, yc, z))
    at = axis + way * 0.7
    for _ in range(8):
        hit = bvh.ray_cast(at, -way, 0.75)[0]
        if hit is None:
            return None
        if abs(hit.x) <= xmax:
            return (hit - axis).length
        at = hit - way * 0.002
    return None


def _loose(bm):
    """A bmesh's loose parts as lists of its vertices, the largest last."""
    left, parts = set(bm.verts), []
    while left:
        part, stack = [], [left.pop()]
        while stack:
            v = stack.pop()
            part.append(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w in left:
                    left.discard(w)
                    stack.append(w)
        parts.append(part)
    return sorted(parts, key=len)


def waist(o, yc, ratio, floor, margin=0.004, fall=0.12, roll=0.009, press=0.0015, least=0.011, seed=0.0, n=96):
    """The top of a kilt cut from the monk's robe, tied with the robe's rope: drawn in to the waist and its hem rolled down
    behind itself onto the rope. Until 15 Dec the robe's body was cut level 4 cm over the rope and left as it hung on a
    fuller body: a level band of one sheet standing 1 to 4 cm off the starved waist, seen into from above.
    1. The cloth and the rope round it are drawn in until the cloth under the rope lies `margin` off the skin (never
       nearer to it anywhere), eased out to nothing `fall` under the rope: the rope ties the kilt to the body.
    2. The piece is cropped at `floor` and thinned to `ratio` of its triangles here, as the builder would (aaa_foe.crop,
       aaa_folk.decimate: its own are then asked for nothing, SPEC's ratio 1, so what is made in 3 keeps every triangle),
       but for the rope's turn round the waist, which is held whole: thinned, it went round in a dozen straight pieces.
    3. The cloth is cut level behind the rope's lowest turn (the cut's edges shorter than `least` merged and its long ones
       split: a column of the roll to each vertex) and a strip is built on the cut's rim: up the skin behind the rope, out over the rope's
       top and round over a roll about `roll` in radius, the hem turned in toward the body (the cloth's own face is what
       shows), pressed `press` into the skin and ended inside it, unseen. The roll rides the rope's top, which is not
       level, and it is gathered: thicker and thinner, higher and lower, no ruled line. The strip's picture is the robe's
       own, run on past the rim as its triangles had it there; its weights run from the cloth's own at the cut (on the
       rope) to the skin's under the roll (at the skin), so at a bend it leaves neither.
    Called from a kind's fit(): the body is MakeHuman's still (the mesh that has its "body" group). A kind's gear() takes
    the skin out under the new top with top()."""
    import math
    import sys
    import bmesh
    import bpy
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from mathutils.interpolate import poly_3d_calc
    import aaa_folk as F
    ang, way = _round(yc)
    body = max((x for x in bpy.data.objects if x.type == "MESH" and x is not o and "body" in x.vertex_groups), key=lambda x: len(x.data.vertices))
    me, bme = o.data, body.data
    skin = BVHTree.FromPolygons([v.co for v in bme.vertices], [p.vertices[:] for p in bme.polygons])
    bm = bmesh.new()
    bm.from_mesh(me)
    parts = _loose(bm)
    cloth = BVHTree.FromPolygons([v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in {f for v in parts[-1] for f in v.link_faces}])
    ring = max(parts[:-1], key=lambda part: max(v.co.x for v in part) - min(v.co.x for v in part))        # the rope's turn round the waist (its knot and ends are parts of their own)
    # the rope's top and middle by the angle round, and how far the cloth under it stands off the skin
    step = 2.0 * math.pi / n
    tops, mids = [None] * n, [None] * n
    for k in range(n):
        zs = [v.co.z for v in ring if abs((ang(v.co) - k * step + math.pi) % (2.0 * math.pi) - math.pi) < 1.5 * step]
        if zs:
            tops[k], mids[k] = max(zs), 0.5 * (max(zs) + min(zs))

    def table(a, rounds=2):
        known = [k for k in range(n) if a[k] is not None]
        for k in range(n):
            if a[k] is None:                                          # (no vertex of the rope that way: between its neighbours)
                lo, hi = max((j - n if j > k else j) for j in known), min((j + n if j < k else j) for j in known)
                a[k] = a[lo % n] + (a[hi % n] - a[lo % n]) * (k - lo) / (hi - lo)
        for _ in range(rounds):
            a = [(a[k - 1] + 2.0 * a[k] + a[(k + 1) % n]) * 0.25 for k in range(n)]
        return a

    def at(a, t):
        x = (t / step) % n
        k = int(x)
        return a[k] + (a[(k + 1) % n] - a[k]) * (x - k)
    tops, mids = table(tops), table(mids)
    gaps = table([max(0.0, (_out(cloth, way(k * step), yc, mids[k]) or 0.0) - (_out(skin, way(k * step), yc, mids[k]) or 1.0) - margin) for k in range(n)])
    own = set(parts[-1])
    moves = []
    for v in bm.verts:
        t = ang(v.co)
        w = min(1.0, max(0.0, (v.co.z - at(mids, t) + fall) / fall))
        if w <= 0.0:
            continue
        w = w * w * (3.0 - 2.0 * w) * at(gaps, t)
        rs = _out(skin, way(t), yc, v.co.z)
        r = (v.co - Vector((0.0, yc, v.co.z))).length if v in own else _out(cloth, way(t), yc, v.co.z)       # (the rope moves as the cloth under it does)
        if rs is not None and r is not None:
            moves.append((v, way(t) * -max(0.0, r - max(rs + margin, r - w))))
    for v, by in moves:
        v.co += by
    held = [v.index for v in ring]
    bm.to_mesh(me)
    bm.free()
    print("FOE waist %s: drawn in %.1f cm at most (%.1f at the middle of the back), %d vertices" % (
        o.name, 100.0 * max(gaps), 100.0 * at(gaps, math.pi), sum(1 for _v, by in moves if by.length > 1e-5)))
    o.vertex_groups.new(name="_rope").add(held, 1.0, "REPLACE")
    sys.modules["__main__"].crop(o, floor)                            # (aaa_foe.py runs as the script)
    tris = lambda ps: sum(len(p.vertices) - 2 for p in ps)
    rope = {v.index for v in o.data.vertices if any(g.group == o.vertex_groups["_rope"].index for g in v.groups)}
    total, free = tris(o.data.polygons), tris(p for p in o.data.polygons if p.vertices[0] not in rope)
    F.decimate(o, (total - free * (1.0 - ratio)) / total, ("_rope",))
    o.vertex_groups.remove(o.vertex_groups["_rope"])
    names = {g.index: g.name for g in body.vertex_groups if g.name in o.find_armature().data.bones}
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uvl = bm.loops.layers.uv.active
    part = _loose(bm)[-1]
    z0 = min(mids) - 0.002
    bmesh.ops.bisect_plane(bm, geom=part + list({e for v in part for e in v.link_edges}) + list({f for v in part for f in v.link_faces}),
                           plane_co=(0.0, 0.0, z0), plane_no=(0.0, 0.0, 1.0), clear_outer=True)
    seamed = lambda v: len({tuple(round(x, 5) for x in lp[uvl].uv) for lp in v.link_loops}) > 1        # (the picture parts at this vertex)
    while True:
        rim = [e for e in bm.edges if e.is_boundary and all(abs(v.co.z - z0) < 1e-4 for v in e.verts)]
        short = min((e for e in rim if not any(seamed(v) for v in e.verts)), key=lambda e: e.calc_length())
        if short.calc_length() >= least:
            break
        bmesh.ops.collapse(bm, edges=[short], uvs=True)
    off = lambda c: (c - Vector((0.0, yc, z0))).length - (_out(skin, way(ang(c)), yc, z0) or 0.0)       # (how far off the skin a place on the cut stands)
    for e in [e for e in rim if e.calc_length() > 1.7 * least]:       # (a long edge is a straight one: the roll on it cut through the waist's round)
        a, b = (v.co.copy() for v in e.verts)
        for v in [x for x in bmesh.ops.subdivide_edges(bm, edges=[e], cuts=int(e.calc_length() / (1.3 * least)))["geom_inner"] if isinstance(x, bmesh.types.BMVert)]:
            f = (v.co - a).length / (b - a).length
            v.co = Vector((0.0, yc, z0)) + way(ang(v.co)) * ((_out(skin, way(ang(v.co)), yc, z0) or 0.0) + off(a) + (off(b) - off(a)) * f)
    rim = [e for e in bm.edges if e.is_boundary and all(abs(v.co.z - z0) < 1e-4 for v in e.verts)]
    # each rim edge as its face runs it (a > b), with the picture's two ways there: along it, and up the cloth
    runs, ups = {}, []
    for e in rim:
        la = e.link_loops[0]
        lb = la.link_loop_next
        a, b, ua, ub = la.vert, lb.vert, la[uvl].uv.copy(), lb[uvl].uv.copy()
        e1 = (b.co - a.co).normalized()
        e2 = la.face.normal.cross(e1)                                 # in the face, across the edge
        far = max((lp for lp in la.face.loops if lp.vert not in (a, b)), key=lambda lp: abs((lp.vert.co - a.co).dot(e2)))
        d = far.vert.co - a.co
        along = (ub - ua) / max((b.co - a.co).length, 1e-9)
        up = (far[uvl].uv - ua - along * d.dot(e1)) / d.dot(e2) * (1.0 if e2.z > 0.0 else -1.0) if abs(d.dot(e2)) > 1e-6 else None
        runs[a] = (b, ua, ub, along, up)
        if up is not None and abs(e2.z) > 0.5:
            ups.append(up.length)
    assert len(runs) == len(rim) and all(b in runs for b, *_r in runs.values()), "the kilt's cut is not one closed rim"
    size = sorted(ups)[len(ups) // 2]                                 # the picture's span to a metre of cloth, up it (the middle one: a sliver's own is wild)
    wob = lambda t, k: (0.5 * math.sin(2.0 * t + 1.7 * seed + k) + 0.3 * math.sin(5.0 * t + 2.9 * seed + 2.0 * k)
                        + 0.25 * math.sin(9.0 * t + 4.1 * seed + 3.0 * k))      # (nothing finer: the roll's columns would draw it as a zigzag)
    cols, made = {}, []                                               # a rim vertex: (its column of new vertices, their lengths up the cloth)
    dl = bm.verts.layers.deform.verify()
    had = {g.index: g.name for g in o.vertex_groups if g.name in o.find_armature().data.bones}
    HOLD = (0.0, 0.0, 0.0, 0.1, 0.3, 0.5, 0.75, 0.9, 1.0, 1.0)        # a column's share of the skin's weights, row by row: on the rope it is
                                                                      # the cloth's (it stays on the rope at a bend), at the skin the skin's (no gap opens there)

    def column(v):
        if v not in cols:
            t = ang(v.co)
            w_, axis = way(t), Vector((0.0, yc, 0.0))
            rad = roll * (1.0 + 0.3 * wob(t, 0.0))
            rx, rz = 0.88 * rad, 1.15 * rad                           # (a roll of cloth sags against the body: taller than deep)
            top_ = at(tops, t)
            cz = top_ + 0.001 + rz + 0.002 * wob(t, 5.0)
            rs = lambda z: _out(skin, w_, yc, z) or (v.co - Vector((0.0, yc, z0))).length
            off = (v.co - Vector((0.0, yc, z0))).length - rs(z0)
            path = [(rs(z) + off + (margin - off) * f, z) for f in (0.5, 1.0) for z in (z0 + (top_ - 0.002 - z0) * f,)]      # up the skin, behind the rope
            cr = rs(cz) - press + rx
            for deg in (-55.0, -15.0, 25.0, 65.0, 105.0, 145.0, 180.0):                                       # out over the rope, over the top, in to the skin
                path.append((cr + rx * math.cos(math.radians(deg)), cz + rz * math.sin(math.radians(deg))))
            path.append((rs(cz - 0.35 * rz) - 0.008, cz - 0.35 * rz))                                         # and its end inside it (deep: a bent hip draws the skin off it)
            vs, ls, last = [], [], v.co.copy()
            for r, z in path:
                vs.append(bm.verts.new(axis + w_ * r + Vector((0.0, 0.0, z))))
                ls.append((ls[-1] if ls else 0.0) + (vs[-1].co - last).length)
                last = vs[-1].co.copy()
            loc, _n, i, _d = skin.find_nearest(axis + w_ * rs(cz) + Vector((0.0, 0.0, cz)))
            ws = {}
            for j, wj in zip(bme.polygons[i].vertices, poly_3d_calc([bme.vertices[j].co for j in bme.polygons[i].vertices], loc)):
                for g in bme.vertices[j].groups:
                    if g.group in names:
                        ws[names[g.group]] = ws.get(names[g.group], 0.0) + wj * g.weight
            wr = {had[g]: w for g, w in v[dl].items() if g in had}      # the cloth's own at the cut: the rope's too
            tr, ts = sum(wr.values()) or 1.0, sum(ws.values()) or 1.0
            for x, f in zip(vs, HOLD):
                made.append((x, {k: wr.get(k, 0.0) / tr * (1.0 - f) + ws.get(k, 0.0) / ts * f for k in set(wr) | set(ws)}))
            cols[v] = (vs, ls)
        return cols[v]
    # the way up the picture at each end of an edge: square to the edge's own way in it, the two edges' at a vertex they share evened
    turn = lambda u, up: Vector((-u.y, u.x)).normalized() * (1.0 if up is None or Vector((-u.y, u.x)).dot(up) >= 0.0 else -1.0)
    way_up = {a: turn(along, up) for a, (_b, _ua, _ub, along, up) in runs.items()}
    before = {r[0]: a for a, r in runs.items()}
    faces = 0
    for a, (b, ua, ub, _along, _up) in runs.items():
        ga = gb = way_up[a]
        if (runs[before[a]][2] - ua).length < 1e-5:                   # (no seam of the picture at a: the edge before's way counts)
            ga = (way_up[before[a]] + way_up[a]).normalized()
        if (runs[b][1] - ub).length < 1e-5:
            gb = (way_up[a] + way_up[b]).normalized()
        (va, la_), (vb, lb_) = column(a), column(b)
        ra, rb = [(a, 0.0)] + list(zip(va, la_)), [(b, 0.0)] + list(zip(vb, lb_))
        for k in range(len(va)):
            f = bm.faces.new((rb[k][0], ra[k][0], ra[k + 1][0], rb[k + 1][0]))
            f.smooth = True
            for lp, (base, g, (_v, s)) in zip(f.loops, ((ub, gb, rb[k]), (ua, ga, ra[k]), (ua, ga, ra[k + 1]), (ub, gb, rb[k + 1]))):
                lp[uvl].uv = base + g * (s * size)
            faces += 1
    bm.verts.index_update()
    weights = [(v.index, ws) for v, ws in made]
    bm.to_mesh(me)
    bm.free()
    for i, ws in weights:
        for name, w in ws.items():
            if w > 0.01:
                (o.vertex_groups.get(name) or o.vertex_groups.new(name=name)).add([i], w, "REPLACE")
    print("FOE waist %s: cut at %.3f m, %d columns on its rim, %d faces of rolled hem, the rope's top %.3f..%.3f m" % (
        o.name, z0, len(cols), faces, min(tops), max(tops)))


def top(o, yc, n=24):
    """The height of a piece's top by the angle round the trunk (a function of a place): unseen() takes the skin out under
    a kilt's rolled top, which is not level (waist)."""
    import math
    ang = _round(yc)[0]
    zs = [-1.0] * n
    for v in o.data.vertices:
        k = int((ang(v.co) % (2.0 * math.pi)) / (2.0 * math.pi) * n) % n
        zs[k] = max(zs[k], v.co.z)
    return lambda c: min(zs[(int((ang(c) % (2.0 * math.pi)) / (2.0 * math.pi) * n) + d) % n] for d in (-1, 0, 1))


def cover(o, body, yc, top, reach=0.045, off=0.0015, n=720, rounds=6):
    """The cloth round a kilt's tie moved out over skin that stands through it. waist() lays the cloth and its rolled hem
    off the skin as fit() finds it; the builder then thins the skin under the cloth (aaa_foe.thin), and the Gaunt's hip
    bone, thinned to a few triangles, stood 2 mm through the roll's flank: pale skin in the dark cloth, three places
    (15 Dec). Called from gear(), on the skin as it will be drawn: a ray in from outside at every half degree round and
    every millimetre up, from `reach` under the top (`top`: waist's top()) to over it; where the skin stands further out
    than the outermost cloth on the ray (by under 12 mm: over the roll the cloth met is the far side's), that face of the
    cloth is moved out past the skin by `off`, its corners straight out from the trunk, and it is all measured again."""
    import math
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    ang, way = _round(yc)
    me = o.data
    skin = BVHTree.FromPolygons([v.co for v in body.data.vertices], [p.vertices[:] for p in body.data.polygons])
    moved, most, left = set(), 0.0, 0
    for _ in range(rounds):
        cloth = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices[:] for p in me.polygons])
        need, left = {}, 0
        for k in range(n):
            w = way(2.0 * math.pi * k / n)
            z1 = top(Vector((0.0, yc, 0.0)) + w)
            for j in range(int((reach + 0.02) / 0.001)):
                z = z1 - reach + 0.001 * j
                axis = Vector((0.0, yc, z))
                hit, _n, face, far = cloth.ray_cast(axis + w * 0.7, -w, 0.7)
                rs = _out(skin, w, yc, z) if hit is not None else None
                if rs is None or not 0.0002 < rs - (0.7 - far) < 0.012:
                    continue
                left += 1
                for i in me.polygons[face].vertices:
                    need[i] = max(need.get(i, 0.0), rs - (0.7 - far) + off)
        if not need:
            break
        for i, d in need.items():
            me.vertices[i].co += way(ang(me.vertices[i].co)) * d
        moved |= set(need)
        most = max(most, max(need.values()))
    me.update()
    print("HOLLOWED cover %s: %d vertices moved out over the skin, %.1f mm at most; %d rays still meet skin first" % (o.name, len(moved), 1000.0 * most, left))


def soften(o, floor=-1.0, size=1024):
    """The asset's pictures averaged down to what the painter takes of them (aaa_foe.boxed takes texels as they stand: of
    a whole robe's 4096 picture one in four each way, and the weave it stepped over came out as moire blocks across the
    cloth). `floor`: the height the piece is cropped at afterwards (what is under it does not count)."""
    me = o.data
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    vi = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", vi)
    uv = uv.reshape(-1, 2)[np.array([v.co.z for v in me.vertices])[vi] > floor]
    span = float((uv.max(0) - uv.min(0)).max())
    mat = me.materials[0] = me.materials[0].copy()
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image and n.image.size[0] * span > size * 1.5:
            n.image = n.image.copy()
            n.image.scale(*[max(size, int(size / span))] * 2)


def fill_pinholes(o, most=40):
    """A cloth's tear (aaa_foe.paint_cloth: alpha) leaves specks of a few texels in the weave, pinholes through which a
    stride shows the far side or the sky: each transparent island of `most` texels or fewer, shut in by cloth, is cloth
    (the colour under a hole is the cloth's already: only its alpha was cut)."""
    img = next(n.image for n in o.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and "albedo" in n.image.name)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    hole = px[..., 3] < 0.5
    seen = np.zeros_like(hole)
    shut = 0
    for y, x in np.argwhere(hole):
        if seen[y, x]:
            continue
        seen[y, x] = True
        island, todo, edge = [], [(y, x)], False
        while todo:
            cy, cx = todo.pop()
            island.append((cy, cx))
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if not (0 <= ny < h and 0 <= nx < w):
                    edge = True
                elif hole[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    todo.append((ny, nx))
        if len(island) <= most and not edge:
            for iy, ix in island:
                px[iy, ix, 3] = 1.0
            shut += 1
    img.pixels.foreach_set(px.reshape(-1))
    img.pack()
    print("FOE pinholes shut in %s: %d" % (o.name, shut))


def unseen(body, names, under, whole=True):
    """The skin a whole cloth covers is not there to poke through it at a stride: the faces whose every vertex (any
    vertex, with `whole` off) hangs mostly on one of `names` (the rig's bones as the game names them) and stands where
    `under(co)` says the cloth is."""
    import bmesh
    ids = {body.vertex_groups[n].index for n in names if n in body.vertex_groups}
    top = {v.index: max(v.groups, key=lambda g: g.weight).group for v in body.data.vertices if v.groups}
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.delete(bm, context="FACES", geom=[f for f in bm.faces if (all if whole else any)(
        top.get(v.index) in ids and under(v.co) for v in f.verts)])
    bm.to_mesh(body.data)
    bm.free()
