"""A long cloth that stays clear of the legs under it in every pose the game plays. Not a kind: a robe or apron is weighted
to hang between the thighs (aaa_folk.skirt_weights), so at a stride, a crouch or a lie the calves swing out of its back and
sides (the 10 Dec critique: both shins drawn over the robe's back in idle). The game's own skinning matrices at twelve
moments (poses/<kind>.json: written by tools/foe_posedump.gd from each foe's own rig and clips, posture layers on) pose the
cloth and the legs; wherever a leg's skin has no cloth over it, or less than `margin`, the cloth is first made to follow the
calf more (its weights: the long cloth hung from the thighs, so a crouch swung the calves out of its back; it never needs
more than the calf's own motion, and no shape is moved), then, where that is not enough (between two legs that swing apart),
flared at rest in front and behind by a few smooth steps in height (never a vertex at a time: that tore it to shards), and
the whole thing measured again after every round."""
import json
import os

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "poses")
C = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], np.float64)          # Blender (x, y, z) -> glTF (x, z, -y)
LEG = ("LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg")


def load(kind):
    """(bone names, {moment: (B (n, 3, 3), T (n, 3))}): each bone's skinning matrix at that moment, in Blender's axes."""
    d = json.load(open(os.path.join(DIR, kind + ".json")))
    out = {}
    for s, rows in d["s"].items():
        m = np.array(rows, np.float64)
        B = np.stack([m[:, 0:3], m[:, 3:6], m[:, 6:9]], 1)
        out[s] = (C.T @ B @ C, (C.T @ m[:, 9:12].T).T)
    return d["bones"], out


def arrays(o, bones):
    """(rest positions in the world, bone index (n, 4), weight (n, 4), triangles) of a skinned mesh, over `bones` only."""
    me = o.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    mw = np.array(o.matrix_world)
    co = co.reshape(-1, 3).astype(np.float64) @ mw[:3, :3].T + mw[:3, 3]
    idx = {b: k for k, b in enumerate(bones)}
    names = {g.index: g.name for g in o.vertex_groups}
    jb, jw = np.zeros((n, 4), np.int32), np.zeros((n, 4), np.float64)
    for v in me.vertices:
        gs = sorted(((idx[names[g.group]], g.weight) for g in v.groups if names[g.group] in idx), key=lambda t: -t[1])[:4]
        for k, (b, w) in enumerate(gs):
            jb[v.index, k], jw[v.index, k] = b, w
    me.calc_loop_triangles()
    t = np.empty(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", t)
    return co, jb, jw, t.reshape(-1, 3)


def pose(co, jb, jw, mats):
    B, T = mats
    out = np.zeros_like(co)
    for k in range(4):
        out += jw[:, k:k + 1] * (np.einsum("vij,vj->vi", B[jb[:, k]], co) + T[jb[:, k]])
    return out


def blend(jb, jw, mats):
    """Each vertex's own 3 x 3 (its bones' matrices blended by its weights)."""
    B = mats[0]
    return sum(jw[:, k, None, None] * B[jb[:, k]] for k in range(4))


def shortfall(body, cloth, heads, tails, mats, margin, sel, reach=0.12):
    """For each leg vertex of `body` in `sel`: how far the cloth must move out (m, 0 when it is clear and covered), where on
    the cloth (a posed point), the direction out from the leg's axis, and whether any cloth is over it. At one moment."""
    bco, bjb, bjw, _bt = body
    cco, cjb, cjw, ctri = cloth
    B, T = mats
    pc = pose(cco, cjb, cjw, mats)
    tree = BVHTree.FromPolygons([Vector(x) for x in pc], [tuple(int(i) for i in t) for t in ctri])
    pb = pose(bco, bjb, bjw, mats)
    top = bjb[np.arange(len(bco)), np.argmax(bjw, 1)]
    ph = np.einsum("bij,bj->bi", B, heads) + T
    pt = np.einsum("bij,bj->bi", B, tails) + T
    need, at, way = np.zeros(len(bco)), np.zeros((len(bco), 3)), np.zeros((len(bco), 3))
    over = np.zeros(len(bco), bool)
    dd = np.zeros((len(bco), 3))                                 # the way out from the axis, for every vertex asked about
    for i in np.nonzero(sel)[0]:
        a, b = ph[top[i]], pt[top[i]]
        ab = b - a
        t = np.clip(np.dot(pb[i] - a, ab) / max(np.dot(ab, ab), 1e-9), 0.0, 1.0)
        d = pb[i] - (a + ab * t)
        n = np.linalg.norm(d)
        if n < 1e-4:
            continue
        d /= n
        dd[i] = d
        p = Vector(pb[i])
        dv = Vector(d)
        hit = tree.ray_cast(p + dv * 0.002, dv, 1.0)
        if hit[0] is not None:                                   # cloth over it: has it room?
            over[i] = True
            lack = margin - (hit[0] - p).length
            loc = hit[0]
        else:                                                    # none over it: the cloth's nearest part is behind it
            near = tree.find_nearest(p, reach)
            if near[0] is None:
                continue
            loc = near[0]
            lack = float(np.dot(pb[i] - np.array(loc), d)) + margin
        if lack > 0.0:
            need[i], at[i], way[i] = lack, np.array(loc), d
    return need, at, way, pc, over, dd


def through(body, cloth, over, heads, tails, mats, sel):
    """How far each vertex of `body` in `sel` stands out of the cloth at one moment (m; 0: it does not): no cloth beyond it
    on the way out from its leg's axis (`over`: the cloth's triangles that carry any), and cloth under it on the way in
    (`cloth`: its triangles to look for there), by the depth of the nearest. A leg that has stepped out under a hem has
    none under it, and a robe's lining inside a thigh that its outside covers is nothing the eye sees."""
    bco, bjb, bjw, _bt = body
    cco, cjb, cjw, ctri = cloth
    B, T = mats
    pc = [Vector(x) for x in pose(cco, cjb, cjw, mats)]
    tree = BVHTree.FromPolygons(pc, [tuple(int(i) for i in t) for t in ctri])
    roof = BVHTree.FromPolygons(pc, [tuple(int(i) for i in t) for t in over[3]])
    pb = pose(bco, bjb, bjw, mats)
    top = bjb[np.arange(len(bco)), np.argmax(bjw, 1)]
    ph = np.einsum("bij,bj->bi", B, heads) + T
    pt = np.einsum("bij,bj->bi", B, tails) + T
    out = np.zeros(len(bco))
    for i in np.nonzero(sel)[0]:
        a, b = ph[top[i]], pt[top[i]]
        ab = b - a
        d = a + ab * np.clip(np.dot(pb[i] - a, ab) / max(np.dot(ab, ab), 1e-9), 0.0, 1.0) - pb[i]
        n = np.linalg.norm(d)
        if n > 1e-4:
            p, d = Vector(pb[i]), Vector(d / n)
            hit = tree.ray_cast(p, d, n)
            if hit[0] is not None and roof.ray_cast(p - d * 0.002, -d, 1.0)[0] is None:
                out[i] = hit[3]
    return out


def draw_in(kind, arm, body, cloth, z0, z1, drawn, full, margin=0.004, rounds=4, most=0.045, deaths=False, say=print):
    """The legs themselves, where they still stand through `cloth` at one of the game's moments. relieve() fits the cloth to
    a thinned copy of the body (a few dozen leg vertices, the shape it was tuned on: a shin of three sides, 2 cm inside
    MakeHuman's); the body that is drawn keeps every vertex of the skin that is seen and the two rings next to it, so its
    shins stood up to 33 mm through the Pilgrim's habit above its hem at a stride, a pale wedge in the dark cloth (14 Dec).
    Only skin with cloth over it at rest moves (`drawn`: which of the cloth's triangles carry any, aaa_foe.solid(part=True);
    nothing the eye sees standing changes), and only for cloth that hides it (`full`: the triangles that are cloth all
    over; through a hem's tatters a shin is seen anyway): where that cloth lies between a vertex and its leg's axis at one
    of the standing moments, the vertex goes in toward the axis by that depth and `margin`, at the worst of them (never
    over `most` or 0.95 of its own distance from the axis); the covered skin next to it follows by half, twice over (a
    slope, not a pit). The deaths pull only when asked (`deaths`: a habit or breeches, closed all round; an apron covers
    a thigh from the front alone, and a leg drawn in for the moment it lies out of one would be seen thin from the side
    at every step). The depth is the deeper of two readings of the leg's axis (the bone's own, and joint to joint).
    `rounds` times, measured again. Returns the deepest left at a moment that pulls (m)."""
    bones, poses = load(kind)
    idx = {b: k for k, b in enumerate(bones)}
    heads, tails = np.zeros((len(bones), 3)), np.zeros((len(bones), 3))
    mwa = np.array(arm.matrix_world)
    for b in arm.data.bones:
        if b.name in idx:
            heads[idx[b.name]] = mwa[:3, :3] @ np.array(b.head_local) + mwa[:3, 3]
            tails[idx[b.name]] = mwa[:3, :3] @ np.array(b.tail_local) + mwa[:3, 3]
    joint = tails.copy()
    for s in ("Left", "Right"):
        joint[idx[s + "UpperLeg"]], joint[idx[s + "LowerLeg"]] = heads[idx[s + "LowerLeg"]], heads[idx[s + "Foot"]]
    cl = arrays(cloth, bones)
    part, full = cl[:3] + (cl[3][drawn],), cl[:3] + (cl[3][full],)
    me = body.data
    nv = len(me.vertices)
    ea, eb = (np.array([e.vertices[k] for e in me.edges], np.int64) for k in (0, 1))
    mwi = np.linalg.inv(np.array(body.matrix_world))[:3, :3]
    bd = arrays(body, bones)
    top = bd[1][np.arange(nv), np.argmax(bd[2], 1)]
    a, ab = heads[top], tails[top] - heads[top]
    way = bd[0] - (a + ab * np.clip(((bd[0] - a) * ab).sum(1) / np.maximum((ab * ab).sum(1), 1e-9), 0.0, 1.0)[:, None])
    rad = np.linalg.norm(way, axis=1)
    way /= np.maximum(rad, 1e-9)[:, None]
    sel = np.isin(top, [idx[n] for n in LEG]) & (bd[0][:, 2] > z0) & (bd[0][:, 2] < z1) & (way[:, 0] * np.where(heads[top][:, 0] > 0.0, 1.0, -1.0) > -0.3)
    sel &= shortfall(bd, part, heads, tails, (np.tile(np.eye(3), (len(bones), 1, 1)), np.zeros((len(bones), 3))), 0.0, sel)[4]
    room = np.minimum(most, 0.95 * rad)
    moved, live = np.zeros(nv), 0.0
    for r in range(rounds + 1):
        need, said, live = np.zeros(nv), [], 0.0
        for s, mats in poses.items():
            n = np.maximum(through(bd, full, part, heads, tails, mats, sel), through(bd, full, part, heads, joint, mats, sel))
            if n.max() > 0.002:
                said.append("%s %d/%.0f" % (s, (n > 0.002).sum(), n.max() * 1000.0))
            if deaths or not s.startswith("death"):
                live = max(live, float(n.max()))
                need = np.maximum(need, np.minimum(np.where(n > 0.0, n + margin, 0.0), room - moved))
        say("FOE drawn legs %s under %s, round %d: %d vertices with cloth over them; through it (vertices over 2 mm/deepest mm) %s; drawn in so far: %d, at most %.0f mm"
            % (kind, cloth.name, r, sel.sum(), " ".join(said) or "none", (moved > 0.0005).sum(), moved.max() * 1000.0))
        if r == rounds or need.max() <= 0.0:
            break
        step = need
        for _ in range(2):
            near = np.zeros(nv)
            np.maximum.at(near, ea, step[eb])
            np.maximum.at(near, eb, step[ea])
            step = np.where(sel, np.maximum(step, np.minimum(0.5 * near, room - moved)), step)
        for i in np.nonzero(step > 0.0)[0]:
            me.vertices[i].co -= Vector(mwi @ (way[i] * step[i]))
        me.update()
        moved += step
        bd = (bd[0] - way * step[:, None],) + bd[1:]
    return live


PAIRS = (("LeftUpperLeg", "LeftLowerLeg"), ("RightUpperLeg", "RightLowerLeg"))


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def relieve(kind, arm, body, cloth, z0, z1, margin=0.014, rounds=6, reach=0.09, tol=0.004, say=print, flare=True, debug=False, unders=()):
    """Make `cloth` (a skinned mesh, the robe) clear `body`'s legs, `arm` their rig, in every moment of poses/<kind>.json: `z0`..`z1`
    the rest heights of the skin that must stay covered (above the cloth's torn hem, under the hips). Returns the worst shortfall left (m)."""
    bones, poses = load(kind)
    idx = {b: k for k, b in enumerate(bones)}
    heads = np.zeros((len(bones), 3))
    tails = np.zeros((len(bones), 3))
    mwa = np.array(arm.matrix_world)
    for b in arm.data.bones:
        if b.name in idx:
            heads[idx[b.name]] = mwa[:3, :3] @ np.array(b.head_local) + mwa[:3, 3]
            tails[idx[b.name]] = mwa[:3, :3] @ np.array(b.tail_local) + mwa[:3, 3]
    bd, cl = arrays(body, bones), arrays(cloth, bones)
    for u in unders:                                                   # (a garment under the cloth is kept clear of like the skin)
        ua = arrays(u, bones)
        bd = (np.concatenate([bd[0], ua[0]]), np.concatenate([bd[1], ua[1]]), np.concatenate([bd[2], ua[2]]), bd[3])
    top = bd[1][np.arange(len(bd[0])), np.argmax(bd[2], 1)]
    sel = np.isin(top, [idx[n] for n in LEG]) & (bd[0][:, 2] > z0) & (bd[0][:, 2] < z1)
    rest = (np.tile(np.eye(3), (len(bones), 1, 1)), np.zeros((len(bones), 3)))
    cover = shortfall(bd, cl, heads, tails, rest, margin, sel)
    sel &= cover[4]                                                    # (only the skin the cloth covers at rest: under its hem it is bare)
    side = np.where(heads[top][:, 0] > 0.0, 1.0, -1.0)                 # (the left leg is +x)
    sel &= cover[5][:, 0] * side > -0.3                                # and not its inner side: no cloth hangs between the legs
    me = cloth.data
    nv = len(me.vertices)
    ea = np.array([e.vertices[0] for e in me.edges], np.int64)
    eb = np.array([e.vertices[1] for e in me.edges], np.int64)
    cnt = np.maximum(np.bincount(ea, minlength=nv) + np.bincount(eb, minlength=nv), 1)

    def mean_nb(x):
        t = np.zeros(nv)
        np.add.at(t, ea, x[eb])
        np.add.at(t, eb, x[ea])
        return t / cnt

    names = {g.index: g.name for g in cloth.vertex_groups}
    wt = np.zeros((2, 2, nv))                                   # [side][upper, lower][vertex]
    for v in me.vertices:
        for g in v.groups:
            for s, pair in enumerate(PAIRS):
                if names[g.group] in pair:
                    wt[s, pair.index(names[g.group]), v.index] = g.weight
    tot = wt.sum(1)                                              # per side
    allw = tot.sum(0)
    legw = allw > 1e-3
    c = np.where(legw, wt[:, 1].sum(0) / np.maximum(allw, 1e-9), 0.0)

    def reweigh():                                               # the calf's share is `c` of the leg weight each side already has
        gs = [[cloth.vertex_groups.get(n) or cloth.vertex_groups.new(name=n) for n in pair] for pair in PAIRS]
        for i in np.nonzero(legw)[0]:
            for s in (0, 1):
                t = tot[s, i]
                if t > 1e-5:
                    gs[s][0].add([int(i)], float(t * (1.0 - c[i])), "REPLACE")
                    gs[s][1].add([int(i)], float(t * c[i]), "REPLACE")
        return arrays(cloth, bones)

    def measure(cl):
        res, worst, said = {}, 0.0, {}
        for s, mats in poses.items():
            need, at, way, pc, _over, dd = shortfall(bd, cl, heads, tails, mats, margin, sel)
            res[s] = (need, at, pc)
            if debug and s == "idle_a":
                for i in np.argsort(-need)[:5]:
                    say("  worst %s: rest %s dir %s %.0f mm cloth at %s over=%s" % (bones[top[i]], np.round(bd[0][i], 3), np.round(dd[i], 2), need[i] * 1000.0, np.round(at[i], 3), _over[i]))
            worst = max(worst, float(need.max()))
            said[s] = round(float(need.max()) * 1000.0)
        return res, worst, said

    def report(tag, r, worst, said):
        say("FOE clear %s %s %d: worst shortfall %.1f mm (%s)" % (kind, tag, r, worst * 1000.0, " ".join("%s %d" % t for t in said.items() if t[1] > 0)))

    def near(pc, pts):
        kd = KDTree(len(pc))
        for i, q in enumerate(pc):
            kd.insert(q, i)
        kd.balance()
        return kd

    def score(res):                                               # (what a round must lower: every shortfall, squared, at every moment)
        return sum(float((n ** 2).sum()) for n, _a, _p in res.values())

    best = None
    for r in range(rounds + 1):                                   # 1: the calf's share
        res, worst, said = measure(cl)
        report("weights", r, worst, said)
        m = score(res)
        if best is None or m < best[0]:
            best = (m, c.copy())
        elif m > best[0]:                                         # worse than the one before: back to that
            c = best[1]
            cl = reweigh()
            res, worst, said = measure(cl)
            report("weights, back to the best", r, worst, said)
            break
        if worst <= tol or r == rounds:
            break
        boost = np.zeros(nv)
        for need, at, pc in res.values():
            hit = np.nonzero(need > tol * 0.5)[0]
            if len(hit):
                kd = near(pc, at)
                for i in hit:
                    for _c, j, _d in kd.find_range(Vector(at[i]), reach):
                        boost[j] = max(boost[j], need[i])
        c = np.where(legw, np.minimum(1.0, c + 0.5 * np.clip(boost / 0.05, 0.0, 1.0)), c)
        for _ in range(2):                                        # (a gradient, not a seam)
            c = np.where(legw, np.maximum(c, 0.5 * c + 0.5 * mean_nb(c)), c)
        cl = reweigh()
    if not flare or worst <= tol:
        return worst
    cz, cy = cl[0][:, 2], cl[0][:, 1]                             # 2: the shape, out front and behind, in steps in height
    y0 = float(np.median(bd[0][sel][:, 1]))
    zk = np.linspace(z0, z1, 8)
    amp = np.zeros((2, len(zk)))                                  # [behind, in front]
    on = smooth(0.0, 0.05, cy - y0), smooth(0.0, 0.05, y0 - cy)
    fade = smooth(z1 + 0.2, z1, cz)
    applied = np.zeros(nv)
    mwi = np.linalg.inv(np.array(cloth.matrix_world))
    best = (score(res), amp.copy())

    def shape(a):                                                 # (move the cloth to the flare `a`, measure it)
        nonlocal applied, cl
        d = (np.interp(cz, zk, a[0]) * on[0] - np.interp(cz, zk, a[1]) * on[1]) * fade
        for v, dy in zip(me.vertices, d - applied):
            if dy:
                v.co += Vector(mwi[:3, :3] @ np.array((0.0, dy, 0.0)))
        me.update()
        applied = d
        cl = arrays(cloth, bones)
        return measure(cl)
    for r in range(rounds):
        req = np.zeros_like(amp)
        for need, at, pc in res.values():
            hit = np.nonzero(need > tol * 0.5)[0]
            if len(hit):
                kd = near(pc, at)
                for i in hit:
                    j = kd.find(Vector(at[i]))[1]
                    s = 0 if cy[j] > y0 else 1
                    k = int(np.clip(np.searchsorted(zk, cz[j]), 1, len(zk) - 1))
                    req[s, k - 1] = max(req[s, k - 1], need[i])
                    req[s, k] = max(req[s, k], need[i])
        amp += req
        res, worst, said = shape(amp)
        report("flare", r, worst, said)
        m = score(res)
        if m < best[0]:
            best = (m, amp.copy())
        else:                                                     # no better: back to the best
            res, worst, said = shape(best[1])
            amp = best[1]
            report("flare, back to the best", r, worst, said)
            break
        if worst <= tol:
            break
    return worst
