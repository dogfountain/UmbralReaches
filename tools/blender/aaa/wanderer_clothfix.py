"""The wanderer's robe made to hold up in motion (Luke, 25 Nov: "the back leg comes out of the robe", "the robe must not
unnaturally stretch", the front split shows the whole leg, the hood and the mantle read as two hoods). Run as a stage of
tools/blender/wanderer_aaa.py (`--stage clothfix,export`), on the game meshes, after `game` and before `export` (which
rebuilds the LODs from them). Idempotent: each mesh carries the version it was fixed to, and a second run skips it.

  * the back of the coat fuller below the waist (the hem out behind by BACK_FLARE): a trailing leg stays inside its volume
    through a push-off instead of the panel having to swing out over it (a swung panel stretched the skin between chains);
  * the front split closed over the thighs (the two edges brought to meet, the left a little over the right) and left to open
    below the knee: a striding knee and shin may show, the thigh not;
  * the legs' share of every coat vertex given to the robe chain that vertex follows most (or the hips): a vertex pulled toward
    a leg while its panel hangs from a chain was the main source of stretch;
  * the weights of the coat, mantle, hood and tail smoothed over the mesh (several passes, then at most four bones a vertex,
    normalised): no edge is shared by two vertices bound to bones far apart (the armpits, the hood's collar seam);
  * the mantle's collar drawn in under the hood's rim, and the rim let down over it: one hood over a shoulder cape;
  * UV2 (the weave's metric box projection) rebuilt where the shape moved.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector

VERSION = 1
BACK_FLARE = 0.13          # m the coat's back hem goes out (Blender: +Y is behind him)
FRONT_OVERLAP = 0.012      # m the left front edge passes the right one
FRONT_CLOSE_TOP = 1.0      # z (m) where the split starts to be closed...
FRONT_CLOSE_KNEE = 0.55    # ...closed fully down to here, then let open again toward the hem
SMOOTH = {"G_Coat": (0.5, 6), "G_Mantle": (0.5, 5), "G_Hood": (0.5, 5), "G_Tail": (0.5, 3)}
WEAVE_TILE = 0.30
BACK_FLARE2 = 0.05         # m more fullness at the back (second pass)
SMOOTH2 = {"G_Coat": (0.5, 8), "G_Mantle": (0.5, 6), "G_Hood": (0.5, 5)}


def _done(ob, key):
    return int(ob.get("clothfix_" + key, 0)) >= VERSION


def _mark(ob, key):
    ob["clothfix_" + key] = VERSION


def _smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _co(ob):
    """the vertices in world space (the probes and the numbers here are the scene's: +Y behind him, Z up)"""
    n = len(ob.data.vertices)
    a = np.empty(n * 3, np.float64)
    ob.data.vertices.foreach_get("co", a)
    m = np.array(ob.matrix_world)
    return (m @ np.c_[a.reshape(n, 3), np.ones(n)].T).T[:, :3]


def _set_co(ob, w):
    m = np.linalg.inv(np.array(ob.matrix_world))
    a = (m @ np.c_[w, np.ones(len(w))].T).T[:, :3]
    ob.data.vertices.foreach_set("co", a.ravel())
    ob.data.update()


def _boundary_front_edges(ob):
    """the coat's front split: per height, the boundary vertex nearest the centre on each side (x > 0 left, x < 0 right)"""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    mw = ob.matrix_world
    pts = []
    for e in bm.edges:
        if len(e.link_faces) == 1:
            for v in e.verts:
                w = mw @ v.co
                if w.y < -0.05 and abs(w.x) < 0.25:
                    pts.append((w.x, w.z))
    bm.free()
    zs = np.arange(0.1, 1.12, 0.05)
    left = np.full(len(zs), np.nan)
    right = np.full(len(zs), np.nan)
    for x, z in pts:
        i = int(round((z - 0.1) / 0.05))
        if 0 <= i < len(zs):
            if x > 0:
                left[i] = x if np.isnan(left[i]) else min(left[i], x)
            else:
                right[i] = x if np.isnan(right[i]) else max(right[i], x)
    for arr in (left, right):                                  # fill the gaps by the neighbours
        ok = ~np.isnan(arr)
        arr[~ok] = np.interp(zs[~ok], zs[ok], arr[ok]) if ok.any() else 0.0
    return zs, left, right


def back_and_front(ob):
    if _done(ob, "shape"):
        print("WA clothfix: %s shape already done" % ob.name)
        return
    co = _co(ob)
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    # the back fuller below the waist: out behind by up to BACK_FLARE at the hem, the sides following a little
    back = _smoothstep(-0.02, 0.18, y)
    low = _smoothstep(0.95, 0.15, z)
    co[:, 1] += BACK_FLARE * back * low * low
    side = _smoothstep(0.12, 0.35, np.abs(x)) * low * (1.0 - _smoothstep(0.0, 0.25, -y))
    co[:, 0] += np.sign(x) * 0.03 * side * low
    # the front split closed over the thighs: each edge brought past the centre, the band behind it following
    zs, left, right = _boundary_front_edges(ob)
    eL = np.interp(z, zs, left)
    eR = np.interp(z, zs, right)
    close = _smoothstep(FRONT_CLOSE_TOP + 0.02, FRONT_CLOSE_TOP - 0.12, z)
    below = _smoothstep(FRONT_CLOSE_KNEE, FRONT_CLOSE_KNEE - 0.3, z)          # below the knee the split opens again
    shiftL = (eL + FRONT_OVERLAP * 0.5) * close * (1.0 - 0.75 * below)
    shiftR = (-eR + FRONT_OVERLAP * 0.5) * close * (1.0 - 0.75 * below)
    front = _smoothstep(-0.02, -0.1, y)
    dL = np.clip(x - eL, 0.0, None)
    dR = np.clip(eR - x, 0.0, None)
    wL = (x > 0) * front * (1.0 - _smoothstep(0.0, 0.3, dL))
    wR = (x <= 0) * front * (1.0 - _smoothstep(0.0, 0.3, dR))
    co[:, 0] += -shiftL * wL + shiftR * wR
    co[:, 1] += -0.012 * wL * close + 0.006 * wR * close                   # the left edge over the right
    _set_co(ob, co)
    _mark(ob, "shape")
    print("WA clothfix: %s back flared, front split closed (edges at z 0.6: %.3f / %.3f)" % (ob.name, np.interp(0.6, zs, left), np.interp(0.6, zs, right)))


def hood_over_mantle(hood, mantle):
    """the mantle's collar drawn in and down under the hood's rim; the rim let down a little over it"""
    if _done(mantle, "collar"):
        print("WA clothfix: collar already done")
        return
    hc = _co(hood)
    rim = hc[:, 2].min()
    neck = np.array([0.0, hc[:, 1].mean()])
    mc = _co(mantle)
    top = _smoothstep(rim - 0.06, rim + 0.08, mc[:, 2])                       # the collar: what rises past the hood's rim
    r = mc[:, [0, 1]] - neck
    mc[:, 0] -= r[:, 0] * 0.22 * top
    mc[:, 1] -= r[:, 1] * 0.22 * top
    mc[:, 2] -= 0.05 * top
    _set_co(mantle, mc)
    low = _smoothstep(rim + 0.1, rim, hc[:, 2])                               # the hood's lowest band: down and out a little
    rr = hc[:, [0, 1]] - neck
    hc[:, 0] += rr[:, 0] * 0.08 * low
    hc[:, 1] += rr[:, 1] * 0.08 * low
    hc[:, 2] -= 0.03 * low
    _set_co(hood, hc)
    _mark(mantle, "collar")
    print("WA clothfix: mantle collar under the hood rim (rim z %.3f)" % rim)


def unweight_legs(ob):
    if _done(ob, "legs"):
        return
    gi = {g.index: g.name for g in ob.vertex_groups}
    leg = {i for i, n in gi.items() if n.endswith(("UpperLeg", "LowerLeg", "Foot", "Toes"))}
    hips = ob.vertex_groups.get("Hips")
    moved = 0
    for v in ob.data.vertices:
        lw = sum(g.weight for g in v.groups if g.group in leg)
        if lw <= 0.0:
            continue
        robe = [(g.group, g.weight) for g in v.groups if gi[g.group].startswith("Cloth_robe") and g.weight > 0.0]
        other = [(g.group, g.weight) for g in v.groups if g.group not in leg and g.weight > 0.0]
        to = max(robe, key=lambda g: g[1]) if robe else (max(other, key=lambda g: g[1]) if other else None)
        legs_here = [g.group for g in v.groups if g.group in leg]
        for gidx in legs_here:
            ob.vertex_groups[gidx].remove([v.index])
        if to is not None:
            ob.vertex_groups[to[0]].add([v.index], to[1] + lw, "REPLACE")
        elif hips is not None:
            hips.add([v.index], lw, "ADD")
        moved += 1
    _mark(ob, "legs")
    print("WA clothfix: %s legs' weight moved off %d vertices" % (ob.name, moved))


def smooth_weights(ob, factor, repeat):
    """each vertex's weights drawn `factor` toward its neighbours' mean, `repeat` times (over the mesh's edges), then the four
    largest kept and normalised: a weight changes over several vertices, never between two (the operator's poll refuses a
    background session, so it is done here)"""
    if _done(ob, "smooth"):
        return
    me = ob.data
    nv, ng = len(me.vertices), len(ob.vertex_groups)
    W = np.zeros((nv, ng), np.float64)
    for v in me.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    ev = np.empty(len(me.edges) * 2, np.int32)
    me.edges.foreach_get("vertices", ev)
    ev = ev.reshape(-1, 2)
    deg = np.bincount(ev.ravel(), minlength=nv).astype(np.float64)
    deg[deg == 0] = 1.0
    for _ in range(repeat):
        acc = np.zeros_like(W)
        np.add.at(acc, ev[:, 0], W[ev[:, 1]])
        np.add.at(acc, ev[:, 1], W[ev[:, 0]])
        W = (1.0 - factor) * W + factor * acc / deg[:, None]
    keep = np.argsort(-W, axis=1)[:, :4]
    out = np.zeros_like(W)
    rows = np.arange(nv)[:, None]
    out[rows, keep] = W[rows, keep]
    out[out < 0.01] = 0.0
    tot = out.sum(axis=1, keepdims=True)
    tot[tot == 0] = 1.0
    out /= tot
    for gi in range(ng):
        vg = ob.vertex_groups[gi]
        vg.remove(list(range(nv)))
        idx = np.nonzero(out[:, gi])[0]
        for i in idx:
            vg.add([int(i)], float(out[i, gi]), "REPLACE")
    _mark(ob, "smooth")
    print("WA clothfix: %s weights smoothed (x%d)" % (ob.name, repeat))


def uv2(ob):
    me = ob.data
    if "UV2" not in me.uv_layers:
        return
    lv = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", lv)
    V = _co(ob)[lv]
    u = np.stack([(V[:, 0] + 0.6 * V[:, 1]) / WEAVE_TILE, V[:, 2] / WEAVE_TILE], axis=1)
    me.uv_layers["UV2"].data.foreach_set("uv", u.ravel())


def second_pass(coat, hood, mantle):
    """the review of the first pass (25 Nov): the trailing boot still showed behind the hem at push-off (more fullness at the
    back), the mantle's back still rose like a second hood under the hood (the hood's back let down over it), and the
    weights wanted more smoothing (the knees and hem still stretched)"""
    if not _done(coat, "flare2"):
        co = _co(coat)
        y, z = co[:, 1], co[:, 2]
        low = _smoothstep(0.95, 0.15, z)
        co[:, 1] += BACK_FLARE2 * _smoothstep(-0.02, 0.18, y) * low * low
        _set_co(coat, co)
        _mark(coat, "flare2")
    if not _done(mantle, "collar2"):
        hc = _co(hood)
        rim = hc[:, 2].min()
        neck = np.array([0.0, hc[:, 1].mean()])
        # (drawing the mantle's back in further opened a gap at the neck under the hood: only the hood comes down over it)
        hb = _smoothstep(-0.02, 0.12, hc[:, 1]) * _smoothstep(rim + 0.14, rim, hc[:, 2])   # the hood's back skirt, longer
        rr = hc[:, [0, 1]] - neck
        hc[:, 0] += rr[:, 0] * 0.06 * hb
        hc[:, 1] += rr[:, 1] * 0.1 * hb
        hc[:, 2] -= 0.05 * hb
        _set_co(hood, hc)
        _mark(mantle, "collar2")
        print("WA clothfix: second pass, the hood's back let down over the mantle")
    for name, (f, r) in SMOOTH2.items():
        ob = bpy.data.objects.get(name)
        if ob is not None and not _done(ob, "smooth2"):
            ob["clothfix_smooth"] = 0                                         # (smooth_weights marks "smooth"; run it again)
            smooth_weights(ob, f, r)
            _mark(ob, "smooth2")


# --- round 7 (26 Nov): ease and more chains (lead: "the coat balloons into a wide bell ... the body moves the robe like heavy
# wool, not by inflating it"). The coat had no ease: a stride could only be covered by turning whole panels out, and the skirt
# stretched round its hem. Now it is cut like a long travelling coat: fuller below the waist with soft gathered folds, the
# front split open again from mid-thigh, and sixteen shorter chains of four segments round the skirt (eight of three before),
# each hanging ON the cloth, so a panel folds and swings locally over a knee instead of the skirt flaring.
EASE = 0.075               # m out at the knee and below (front and sides; the back already hangs out 18 cm)
EASE_TOP = 0.93            # z where the ease starts, and where it is full
EASE_FULL = 0.5
FOLDS = 14                 # gathered folds round the skirt, their depth (m)
FOLD_AMP = 0.011
SPLIT_FROM = 0.80          # z: the front split opens again from here down (it was closed down to the knee)
SPLIT_GAP = 0.035          # m each edge steps back from the centre at the hem
N_CHAINS = 16
CHAIN_DROPS = [0.02, 0.22, 0.42, 0.62]     # m below the hip joint for the chain joints (the hem the last tail)
CHAIN_SIGMA = 0.24         # rad: how far round a chain's share of the cloth reaches


def _hips_xy_z():
    arm = bpy.data.objects["UmbralHumanoid"]
    h = arm.matrix_world @ arm.data.bones["Hips"].head_local
    return h.x, h.y, h.z


def ease_and_folds(ob):
    if _done(ob, "ease"):
        print("WA clothfix: %s ease already done" % ob.name)
        return
    cx, cy, _hz = _hips_xy_z()
    co = _co(ob)
    dx, dy, z = co[:, 0] - cx, co[:, 1] - cy, co[:, 2]
    r = np.maximum(np.hypot(dx, dy), 1e-4)
    th = np.arctan2(dx, -dy)                                          # 0 in front (-Y), + toward +X
    s = _smoothstep(EASE_TOP, EASE_FULL, z)
    behind = _smoothstep(0.3, 0.9, dy / r)                            # (+Y is behind him)
    dr = EASE * s * (1.0 - 0.6 * behind) + FOLD_AMP * s * np.cos(FOLDS * th)
    co[:, 0] += dx / r * dr
    co[:, 1] += dy / r * dr
    # the front split open again below mid-thigh: each edge's band steps back to its own side
    front = _smoothstep(-0.25, -0.6, dy / r)             # the front third
    near = 1.0 - _smoothstep(0.05, 0.35, np.abs(th))                  # within ~20 degrees of the split
    open_ = _smoothstep(SPLIT_FROM, SPLIT_FROM - 0.3, z)
    co[:, 0] += np.sign(dx) * SPLIT_GAP * open_ * near * front
    _set_co(ob, co)
    _mark(ob, "ease")
    print("WA clothfix: %s eased (%.3f m at the knee), %d folds, the split open from z %.2f" % (ob.name, EASE, FOLDS, SPLIT_FROM))


def _chain_points(co, cx, cy, th, zs):
    """points ON the cloth (the mean of the shell's two faces) at angle th round the hips' axis and heights zs; the last at the
    hem (the cloth's lowest at that angle)"""
    dx, dy = co[:, 0] - cx, co[:, 1] - cy
    ang = np.arctan2(dx, -dy)
    d = np.abs((ang - th + math.pi) % (2 * math.pi) - math.pi)
    sel = co[d < 0.16]
    if len(sel) < 10:
        sel = co[np.argsort(d)[:60]]
    pts = []
    for i, zq in enumerate(zs):
        if i == len(zs) - 1:
            zq = sel[:, 2].min() + 0.03
        band = sel[np.abs(sel[:, 2] - zq) < 0.04]
        if len(band) == 0:
            band = sel[np.argsort(np.abs(sel[:, 2] - zq))[:8]]
        rr = np.hypot(band[:, 0] - cx, band[:, 1] - cy).mean()
        pts.append(Vector((cx + math.sin(th) * rr, cy - math.cos(th) * rr, zq)))
    return pts


def rechain(coat):
    """the robe's chains rebuilt: N_CHAINS round the skirt, four segments each, on the cloth; the coat's robe weight (whatever
    share of each vertex the old chains carried) given to the new ones by angle (never across the front split) and height"""
    if _done(coat, "chains16"):
        print("WA clothfix: chains already rebuilt")
        return
    arm = bpy.data.objects["UmbralHumanoid"]
    cx, cy, hz = _hips_xy_z()
    co = _co(coat)
    ths = [((k + 0.5) / N_CHAINS) * 2 * math.pi for k in range(N_CHAINS)]
    ths = [t if t <= math.pi else t - 2 * math.pi for t in ths]
    zs = [hz - d for d in CHAIN_DROPS] + [0.0]
    chains = [_chain_points(co, cx, cy, th, zs) for th in ths]
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for b in [b for b in eb if b.name.startswith("Cloth_robe_")]:
        eb.remove(b)
    names = []
    inv = arm.matrix_world.inverted()
    for k, pts in enumerate(chains):
        prev = eb["Hips"]
        row = []
        for i in range(len(pts) - 1):
            b = eb.new("Cloth_robe_%d_%d" % (k, i))
            b.head, b.tail = inv @ pts[i], inv @ pts[i + 1]
            b.parent = prev
            b.use_connect = i > 0
            b.use_deform = True
            prev = b
            row.append(b.name)
        names.append(row)
    bpy.ops.object.mode_set(mode="OBJECT")
    # weights: each vertex's old robe share, by angle (Gaussian, the split's sides kept apart) and by height (hat functions)
    mids = [(zs[i] + zs[i + 1]) * 0.5 for i in range(len(zs) - 1)]
    mids[-1] = min(mids[-1], zs[-2] - 0.12)
    for ob in [o for o in bpy.data.objects if o.type == "MESH" and "_LOD" not in o.name and any(g.name.startswith("Cloth_robe_") for g in o.vertex_groups)]:
        old = [g for g in ob.vertex_groups if g.name.startswith("Cloth_robe_")]
        oi = {g.index for g in old}
        share = np.zeros(len(ob.data.vertices))
        for v in ob.data.vertices:
            share[v.index] = sum(g.weight for g in v.groups if g.group in oi)
        for g in old:
            ob.vertex_groups.remove(g)
        groups = [[ob.vertex_groups.new(name=n) for n in row] for row in names]
        oc = _co(ob)
        dx, dy, z = oc[:, 0] - cx, oc[:, 1] - cy, oc[:, 2]
        ang = np.arctan2(dx, -dy)
        for vi in np.nonzero(share > 1e-4)[0]:
            a = ang[vi]
            gw = np.array([math.exp(-(((a - t + math.pi) % (2 * math.pi) - math.pi) / CHAIN_SIGMA) ** 2) for t in ths])
            if abs(a) < 0.5:                                          # by the front split: its own side's chains only
                side = np.array([1.0 if (t > 0) == (a > 0) else 0.0 for t in ths])
                gw = gw * side
            gw /= max(gw.sum(), 1e-6)
            zz = z[vi]
            hw = np.zeros(len(mids))
            if zz >= mids[0]:
                hw[0] = 1.0
            elif zz <= mids[-1]:
                hw[-1] = 1.0
            else:
                for i in range(len(mids) - 1):
                    if mids[i] >= zz >= mids[i + 1]:
                        u = (mids[i] - zz) / (mids[i] - mids[i + 1])
                        hw[i], hw[i + 1] = 1 - u, u
            for k in range(N_CHAINS):
                if gw[k] < 0.02:
                    continue
                for i in range(len(mids)):
                    w = share[vi] * gw[k] * hw[i]
                    if w > 0.004:
                        groups[k][i].add([int(vi)], float(w), "ADD")
        print("WA clothfix: %s re-skinned to %d chains (%d vertices carried by the robe)" % (ob.name, N_CHAINS, int((share > 1e-4).sum())))
    _mark(coat, "chains16")


def third_pass(coat):
    ease_and_folds(coat)
    rechain(coat)
    if not _done(coat, "smooth3"):
        coat["clothfix_smooth"] = 0
        smooth_weights(coat, 0.5, 6)
        _mark(coat, "smooth3")


# --- round 10 (lead: "fix the garment, not just the solver"): the cloth simulation (core/anim/robe_sim.gd) could only stretch the
# skirt, bare the leg or let it in where a stride asked for more cloth than the cut had. The coat is cut for it now:
#   * the front split truly open below the belt: the faces rounds 6 and 8 left stretched across it (and the one-face strip where
#     the two fronts were joined) cut out of the mesh; each front found by a race over the mesh from its own flank;
#   * the fronts wrap over each other, the left (+X) outside the right: each front's edge carried past the centre so they overlap
#     by OVERLAP_TOP under the belt growing to OVERLAP_HEM at the hem (a stride opens the overlap, not the leg); the left front a
#     little out, the right a little in, so the outer lies over the inner;
#   * the skirt narrower from the hips down and less flared toward the hem (EASE4, BACK4: Luke, the staff's carry must clear it),
#     the back a little longer (BACK_DROP): the legs are covered by the overlap and the cloth moving with them.
OPEN_Z = 0.88              # z under which the fronts are separate cloth
OVERLAP_TOP = 0.04         # m the fronts overlap just under the belt...
OVERLAP_HEM = 0.12         # ...and at the hem
WRAP_OUT = 0.035           # m the outer (left) front stands out over the inner at its edge (the inner goes in by a third of it)
WRAP_MAX = 0.45            # rad: the most a front's edge is carried round (the rounded hem corners are left rounder)
EASE4 = -0.035             # m the skirt taken IN from the hips down, more toward the hem (Luke: "make the robe circumference
                           # smaller so it doesn't interfere much": the staff's carry clears it; the legs are covered by the
                           # wrapped fronts and the cloth moving with them, not by width)
EASE4_TOP = 0.92
EASE4_FULL = 0.72
FOLD4 = 0.0                # m deeper folds (none: the narrower skirt keeps round 7's)
BACK4 = -0.07              # m less flare behind at the hem (the back's own length is kept)
BACK_DROP = 0.025          # m longer at the back (never under BACK_FLOOR)
BACK_FLOOR = 0.025


def _front_labels(bm, mw, top):
    """1 the left front (+X), 2 the right, 0 elsewhere: a breadth-first race from both flanks (0.3-0.7 rad round from the front
    centre) over the mesh below `top` and within 0.7 rad of the front; faces stretched across the split (an edge over three times
    the median there) join nothing"""
    co = {v: mw @ v.co for v in bm.verts}
    ang = {v: math.atan2(co[v].x, -co[v].y) for v in bm.verts}
    near = lambda v: co[v].z < top and abs(ang[v]) < 0.7
    ls = sorted(e.calc_length() for e in bm.edges if near(e.verts[0]) and near(e.verts[1]))
    lim = max(0.035, 3.0 * ls[len(ls) // 2]) if ls else 0.035
    long_face = set()
    for f in bm.faces:
        vs = f.verts
        if all(near(v) for v in vs) and min(ang[v] for v in vs) < 0.0 < max(ang[v] for v in vs):
            if max(e.calc_length() for e in f.edges) > lim:
                long_face.add(f)
    lab = {}
    q = []
    for v in bm.verts:
        if near(v) and 0.3 < abs(ang[v]):
            lab[v] = 1 if ang[v] > 0 else 2
            q.append(v)
    qi = 0
    while qi < len(q):
        v = q[qi]
        qi += 1
        for e in v.link_edges:
            if all(f in long_face for f in e.link_faces):
                continue
            w = e.other_vert(v)
            if w not in lab and near(w):
                lab[w] = lab[v]
                q.append(w)
    return lab, long_face, co, ang


def cut_front(ob):
    if _done(ob, "cut4"):
        print("WA clothfix: %s front already cut" % ob.name)
        return
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    lab, long_face, co, ang = _front_labels(bm, ob.matrix_world, OPEN_Z)
    dead = set(long_face)
    for f in bm.faces:
        ls = {lab.get(v, 0) for v in f.verts}
        if 1 in ls and 2 in ls:
            dead.add(f)                                     # (the strip where the two fronts were one cloth)
    bmesh.ops.delete(bm, geom=list(dead), context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    _mark(ob, "cut4")
    print("WA clothfix: %s front cut open under z %.2f: %d faces removed (%d stretched across the split)" % (ob.name, OPEN_Z, len(dead), len(long_face)))


def wrap_fronts(ob):
    if _done(ob, "wrap4"):
        print("WA clothfix: %s fronts already wrapped" % ob.name)
        return
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    mw = ob.matrix_world
    lab, _lf, co, ang = _front_labels(bm, mw, OPEN_Z)
    cx, cy, _hz = _hips_xy_z()
    # each front's edge per 2 cm of height (the left's least angle, the right's most), smoothed
    zs = np.arange(0.0, OPEN_Z + 0.02, 0.02)
    el = np.full(len(zs), np.nan)
    er = np.full(len(zs), np.nan)
    for v, l in lab.items():
        i = int(co[v].z / 0.02)
        if not 0 <= i < len(zs):
            continue
        a = math.atan2(co[v].x - cx, -(co[v].y - cy))
        if l == 1:
            el[i] = a if np.isnan(el[i]) else min(el[i], a)
        else:
            er[i] = a if np.isnan(er[i]) else max(er[i], a)
    for arr in (el, er):
        ok = ~np.isnan(arr)
        arr[~ok] = np.interp(zs[~ok], zs[ok], arr[ok]) if ok.any() else 0.0
        arr[:] = np.convolve(np.pad(arr, 2, mode="edge"), np.ones(5) / 5.0, mode="valid")
    inv = mw.inverted()
    moved = 0
    for v in bm.verts:
        p = co[v]
        if p.z >= OPEN_Z:
            continue
        l = lab.get(v, 1 if ang[v] > 0 else 2)                 # (round the sides by its side: the wrap fades out there)
        dx, dy = p.x - cx, p.y - cy
        r = max(math.hypot(dx, dy), 1e-4)
        a = math.atan2(dx, -dy)
        i = min(max(int(p.z / 0.02), 0), len(zs) - 1)
        f = float(_smoothstep(OPEN_Z, 0.15, np.array([p.z]))[0])                 # 0 at the belt .. 1 toward the hem
        ov = OVERLAP_TOP + (OVERLAP_HEM - OVERLAP_TOP) * f
        edge = el[i] if l == 1 else er[i]
        goal = (-1.0 if l == 1 else 1.0) * (ov * 0.5) / r               # the edge carried past the centre by half the overlap
        d = max(min(goal - edge, WRAP_MAX), -WRAP_MAX) * float(_smoothstep(OPEN_Z, OPEN_Z - 0.08, np.array([p.z]))[0])
        w = float(_smoothstep(1.5, 0.0, np.array([abs(a)]))[0])          # all of it at the front, none at the sides
        na = a + d * w
        nr = r + (WRAP_OUT if l == 1 else -WRAP_OUT * 0.35) * w * w
        v.co = inv @ Vector((cx + math.sin(na) * nr, cy - math.cos(na) * nr, p.z))
        moved += 1
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    _mark(ob, "wrap4")
    print("WA clothfix: %s fronts wrapped (%d vertices; overlap %.2f under the belt to %.2f at the hem)" % (ob.name, moved, OVERLAP_TOP, OVERLAP_HEM))


def fullness4(ob):
    if _done(ob, "full4"):
        print("WA clothfix: %s fullness already done" % ob.name)
        return
    cx, cy, _hz = _hips_xy_z()
    co = _co(ob)
    dx, dy, z = co[:, 0] - cx, co[:, 1] - cy, co[:, 2]
    r = np.maximum(np.hypot(dx, dy), 1e-4)
    th = np.arctan2(dx, -dy)
    s = _smoothstep(EASE4_TOP, EASE4_FULL, z)
    behind = _smoothstep(0.2, 0.9, dy / r)
    low = _smoothstep(0.9, 0.1, z)
    hemw = _smoothstep(0.75, 0.1, z)
    dr = EASE4 * s * (0.4 + 0.6 * hemw) + FOLD4 * s * np.cos(FOLDS * th) + BACK4 * behind * low * low
    co[:, 0] += dx / r * dr
    co[:, 1] += dy / r * dr
    hem = _smoothstep(0.35, 0.05, z) * behind
    co[:, 2] = np.where(hem > 0.0, np.maximum(z - BACK_DROP * hem, np.minimum(z, BACK_FLOOR)), z)
    _set_co(ob, co)
    _mark(ob, "full4")
    print("WA clothfix: %s fuller (%.2f m more ease, %.3f deeper folds, %.2f more behind, %.3f longer)" % (ob.name, EASE4, FOLD4, BACK4, BACK_DROP))


def fourth_pass(coat):
    cut_front(coat)
    wrap_fronts(coat)
    fullness4(coat)


# fifth pass (round 11, Luke: "Why is it going through the body? Chest."): the tunic sat outside the coat at the chest, the waist
# and the sides (its quilt and ragged hem drawn over the coat's own closed front). The layers are body < tunic < coat < mantle:
# wherever the coat is, the tunic is under it and never seen, so those faces go; what is left fills the coat's own gaps (the
# collar under the mantle, the top of the front's opening).
TRIM_ZB = 0.02             # m: the coat's cover binned by height...
TRIM_AB = math.radians(6)  # ...and round him (a tunic face counts as covered when the coat has a vertex in its bin or a neighbour)


def trim_tunic(tunic, coat):
    if _done(tunic, "trim5"):
        print("WA clothfix: %s already trimmed" % tunic.name)
        return
    cx, cy, _hz = _hips_xy_z()
    key = lambda p: (int(p.z / TRIM_ZB), int((math.atan2(p.x - cx, -(p.y - cy)) + math.pi) / TRIM_AB))
    cov = set()
    mw = coat.matrix_world
    for v in coat.data.vertices:
        cov.add(key(mw @ v.co))
    bm = bmesh.new()
    bm.from_mesh(tunic.data)
    mt = tunic.matrix_world
    dead = []
    for f in bm.faces:
        k = key(mt @ f.calc_center_median())
        if any((k[0] + dz, k[1] + da) in cov for dz in (-1, 0, 1) for da in (-1, 0, 1)):
            dead.append(f)
    n0 = len(bm.faces)
    bmesh.ops.delete(bm, geom=dead, context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(tunic.data)
    bm.free()
    tunic.data.update()
    _mark(tunic, "trim5")
    print("WA clothfix: %s trimmed under the coat: %d of %d faces removed" % (tunic.name, len(dead), n0))


# and the coat's own under-layer at the front (round 11): where the fronts wrap over each other the inner front lies 4-5 cm under
# the outer one, and its edge and facing came through it wherever the two layers bent differently (the green strip down the front).
# The front is sewn closed in the simulation (core/anim/robe_grid.gd SEWN), so the inner front's overlapped strip is never seen: a
# face goes only where the outer cloth covers every corner of it (its angle's bin and the bins above and below have cloth UNDER_GAP
# further out; the first try took the deepest of any neighbouring bin and cut holes beside the front trims).
UNDER_ANG = 0.7            # rad round from the front centre where under-layer faces are looked for
UNDER_AB = math.radians(3)
UNDER_GAP = 0.012          # m: covered when the outermost cloth of its bin and the bins above and below is this much further out


def trim_under(coat):
    if _done(coat, "under5"):
        print("WA clothfix: %s under-layer already trimmed" % coat.name)
        return
    cx, cy, _hz = _hips_xy_z()
    mw = coat.matrix_world
    bm = bmesh.new()
    bm.from_mesh(coat.data)
    polar = lambda p: (math.atan2(p.x - cx, -(p.y - cy)), math.hypot(p.x - cx, p.y - cy))
    key = lambda p, a: (int(p.z / TRIM_ZB), int((a + math.pi) / UNDER_AB))
    outer = {}
    for v in bm.verts:
        p = mw @ v.co
        a, r = polar(p)
        if p.z < OPEN_Z + 0.04 and abs(a) < UNDER_ANG + 0.1:
            k = key(p, a)
            outer[k] = max(outer.get(k, 0.0), r)
    dead = []
    for f in bm.faces:
        vs = [mw @ v.co for v in f.verts]
        ok = True
        for p in vs:
            a, r = polar(p)
            if p.z >= OPEN_Z or abs(a) >= UNDER_ANG:
                ok = False
                break
            k = key(p, a)
            if min(outer.get((k[0] + dz, k[1]), 0.0) for dz in (-1, 0, 1)) < r + UNDER_GAP:
                ok = False
                break
        if ok:
            dead.append(f)
    n0 = len(bm.faces)
    bmesh.ops.delete(bm, geom=dead, context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(coat.data)
    bm.free()
    coat.data.update()
    _mark(coat, "under5")
    print("WA clothfix: %s under-layer at the front trimmed: %d of %d faces" % (coat.name, len(dead), n0))


# sixth pass (round 13, Luke: the dark specks and the green bits beside the front trims). Measured on the coat at rest (every face
# ray-cast from 576 lenses round him): the coat is several layers, and three of them came through the outer cloth:
#   * the coat's own tunic panel (the old coat's quilted front under its opening; 4,221 faces, teal in the atlas), an under-skirt
#     2.8 cm under the outer cloth from the hem trim to the belt, front and sides: 530 of its faces were seen as teal shards beside
#     the trims (the green bits) and 376 from behind (drawn darkened as the inside: the dark specks). The fronts are wrapped and
#     sewn closed (round 10-11): faces lying over the cloth go, and so do those under the cloth at the sides (never seen); under
#     the fronts (UNDER_ANG round the centre) the covered panel stays as a modesty layer (a stride that parts the fronts shows it,
#     not the legs: taken out, the review's front peek rose 1.21% -> 1.58%), pushed PANEL_GAP under the lining; what no cloth
#     covers fills the gaps between the fronts' trims. All of it takes the lining's colour (2,784 removed, 1,143 + 296 kept);
#   * the coat's lining (2,642 faces facing in, 1 cm under the outer cloth): where the two layers' facets cross (the decimation
#     to the game budget, the wrap and fold passes moved them by different amounts) the lining's back showed through (red faces
#     seen from behind): each lining vertex is put LINING_GAP under the cloth over it;
#   * loose two-triangle pieces down the front centre below the belt (left by the round-10 cut and the round-11 trim) and the
#     reversed twins of the placket's fill quads above it (a front face and a back face on the same corners): gone.
# (The black triangles beside the placket at the chest were the tunic's leftovers lying over the coat: tunic_over_coat.)
LINING_GAP = 0.015         # m: the lining under the cloth over it (6 mm still came through in a sprint: the shader carries each
                           # layer at its depth in the bent cloth's frame, and a tight bend closes the gap)
LINING_MAX = 0.035         # m: the most a lining vertex is moved in all
LINING_POKE = 0.010        # m: a lining vertex with outer cloth this close INWARD of it is through the cloth (or on it)
PANEL_GAP = 0.012          # m: the modesty panel under the cloth and lining over it
PANEL_POKE = 0.04          # m: a panel corner with cloth facing out this close inward of it lies over the cloth
COVER = 0.08               # m: how far out the cloth over an under-layer is looked for
ORPHAN = 4                 # faces: a piece this small is a leftover, not a garment part


def _albedo_classes(bm, mw):
    """per face: 'teal' (the tunic fabric), 'black' (near-black texels: the trims' ground, the hem's turned lining) or 'cloth', from the
    baked cloth atlas"""
    import os
    root = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
    img = bpy.data.images.load(os.path.join(root, "art", "blender", "textures", "aaa_wanderer", "cloth_albedo.png"), check_existing=True)
    w, h = img.size
    px = np.array(img.pixels[:], np.float32).reshape(h, w, 4)
    uvl = bm.loops.layers.uv[0]
    out = []
    for f in bm.faces:
        uvs = [l[uvl].uv for l in f.loops]
        cu = (sum(u.x for u in uvs) / len(uvs), sum(u.y for u in uvs) / len(uvs))
        cs = [px[min(max(int(v * h), 0), h - 1), min(max(int(u * w), 0), w - 1), :3] for u, v in [(u.x, u.y) for u in uvs] + [cu, cu]]
        r, g, b = np.mean(cs, 0)
        out.append("teal" if g > r * 1.05 and g > 0.02 else ("black" if max(r, g, b) < 0.03 else "cloth"))
    return out


def _components(bm):
    comp = [-1] * len(bm.faces)
    n = 0
    for f in bm.faces:
        if comp[f.index] >= 0:
            continue
        st = [f]
        comp[f.index] = n
        while st:
            g = st.pop()
            for e in g.edges:
                for k in e.link_faces:
                    if comp[k.index] < 0:
                        comp[k.index] = n
                        st.append(k)
        n += 1
    return comp, n


def clean_layers(ob, force=False):
    """force: run again on a copy that carries the mark (a level of detail decimated from the cleaned coat: its facets moved)"""
    from mathutils.bvhtree import BVHTree
    if _done(ob, "layers6") and not force:
        print("WA clothfix: %s layers already cleaned" % ob.name)
        return
    cx, cy, _hz = _hips_xy_z()
    mw = ob.matrix_world
    inv = mw.inverted()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bm.verts.ensure_lookup_table()
    W = [mw @ v.co for v in bm.verts]
    radial = lambda p: Vector((math.sin(math.atan2(p.x - cx, -(p.y - cy))), -math.cos(math.atan2(p.x - cx, -(p.y - cy))), 0.0))
    fcls = _albedo_classes(bm, mw)
    comp, nc = _components(bm)
    size = [0] * nc
    teal = [0] * nc
    inward = [0] * nc
    for f in bm.faces:
        c = comp[f.index]
        size[c] += 1
        teal[c] += fcls[f.index] == "teal"
        p = mw @ f.calc_center_median()
        inward[c] += (mw.to_3x3() @ f.normal).dot(radial(p)) < 0.0
    zc = [0.0] * nc
    for f in bm.faces:
        zc[comp[f.index]] += (mw @ f.calc_center_median()).z / size[comp[f.index]]
    # a small piece is a leftover below the belt; above it the placket's fill is quads of its own (kept), less their reversed twins
    kind = ["orphan" if size[c] <= ORPHAN and (zc[c] < OPEN_Z or inward[c] * 2 > size[c]) else ("panel" if teal[c] > 0.5 * size[c] else ("lining" if inward[c] > 0.8 * size[c] else "cloth"))
            for c in range(nc)]
    fk = [kind[comp[f.index]] for f in bm.faces]
    print("WA clothfix: %s pieces: %s" % (ob.name, {k: (sum(1 for c in range(nc) if kind[c] == k), sum(size[c] for c in range(nc) if kind[c] == k))
                                                    for k in ("cloth", "lining", "panel", "orphan")}))

    def tree(kinds):
        polys = [[v.index for v in f.verts] for f in bm.faces if fk[f.index] in kinds]
        return BVHTree.FromPolygons(W, polys) if polys else None

    # the panel: a face lying over the cloth (a corner with cloth facing out just inward of it) goes; one with cloth (or lining) over
    # every corner goes at the sides and stays under the fronts (the modesty layer, pushed under below); the rest fills the gaps
    # between the fronts' trims. What stays takes the lining's colour (a UV inside the nearest lining face), not the tunic's teal
    over = tree(("cloth", "lining"))
    cloth = tree(("cloth",))
    dead = [f for f in bm.faces if fk[f.index] == "orphan"]
    n_orph = len(dead)
    n_panel = 0
    keep = []
    modest = []
    for f in bm.faces:
        if fk[f.index] != "panel":
            continue
        if any(_outward_hit(cloth.ray_cast(W[v.index], -radial(W[v.index]), PANEL_POKE), radial(W[v.index]))[0] is not None for v in f.verts):
            dead.append(f)
            n_panel += 1
        elif all(over.ray_cast(W[v.index], radial(W[v.index]), COVER)[0] is not None for v in f.verts):
            c = mw @ f.calc_center_median()
            if abs(math.atan2(c.x - cx, -(c.y - cy))) < UNDER_ANG:
                modest.append(f)
            else:
                dead.append(f)
                n_panel += 1
        else:
            keep.append(f)
    lin = [f for f in bm.faces if fk[f.index] == "lining"]
    if lin and (keep or modest):
        from mathutils.kdtree import KDTree
        kd = KDTree(len(lin))
        for i, f in enumerate(lin):
            kd.insert(mw @ f.calc_center_median(), i)
        kd.balance()
        uvl = bm.loops.layers.uv[0]
        for f in keep + modest:
            src = lin[kd.find(mw @ f.calc_center_median())[1]]
            us = [l[uvl].uv for l in src.loops]
            cu = Vector((sum(u.x for u in us) / len(us), sum(u.y for u in us) / len(us)))
            for l in f.loops:
                l[uvl].uv = cu
    # the lining past the cloth's edges (the front opening's edges, below the hem): a lining face no cloth lies over (its middle and
    # two of its corners) is seen from outside as the coat's back: it goes
    n_lin = 0
    for f in bm.faces:
        if fk[f.index] != "lining":
            continue
        c = sum((W[v.index] for v in f.verts), Vector()) / len(f.verts)
        if cloth.ray_cast(c, radial(c), COVER)[0] is None and \
                sum(cloth.ray_cast(W[v.index], radial(W[v.index]), COVER)[0] is None for v in f.verts) >= 2:
            dead.append(f)
            n_lin += 1
    print("WA clothfix: %s tunic panel: %d faces under the cloth at the sides or through it removed, %d kept under the fronts (a modesty "
          "layer), %d in the fronts' gaps (both in the lining's colour); %d lining faces past the cloth's edges removed" % (
              ob.name, n_panel, len(modest), len(keep), n_lin))
    # the lining under the cloth: each vertex LINING_GAP under the outer cloth over it (or pushed back in where it is through it);
    # the modesty panel the same under the cloth and the lining
    moved, worst = _push_under(ob, bm, W, inv, radial, [f for f in bm.faces if fk[f.index] == "lining"], tree(("cloth",)), LINING_GAP, LINING_POKE, "lining")
    if modest:
        m2, w2 = _push_under(ob, bm, W, inv, radial, modest, tree(("cloth", "lining")), PANEL_GAP, LINING_POKE, "modesty panel")
        moved += m2
        worst = max(worst, w2)
    n0 = len(bm.faces)
    bmesh.ops.delete(bm, geom=dead, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    _mark(ob, "layers6")
    print("WA clothfix: %s layers cleaned: %d of %d faces removed (%d covered tunic panel, %d loose pieces), %d lining vertex moves "
          "(most %.1f mm); %d faces left" % (ob.name, len(dead), n0, n_panel, n_orph, moved, worst * 1000, len(ob.data.polygons)))


TUNIC_OUT = 0.06           # m: a tunic face with coat this close INWARD of a corner lies over the coat


def tunic_over_coat(tunic, coat):
    """round 13: what trim_tunic left of the tunic (97 faces) was meant to fill the coat's gaps, but 2 cm-wide pieces of it lay OUTSIDE
    the coat at the chest beside the placket (the quilted teal diamonds over the trims; drawn black in an unlit render): a tunic
    face with any coat cloth within TUNIC_OUT inward of a corner goes"""
    from mathutils.bvhtree import BVHTree
    if _done(tunic, "out6"):
        print("WA clothfix: %s already off the coat's outside" % tunic.name)
        return
    cx, cy, _hz = _hips_xy_z()
    radial = lambda p: Vector((math.sin(math.atan2(p.x - cx, -(p.y - cy))), -math.cos(math.atan2(p.x - cx, -(p.y - cy))), 0.0))
    cw = [coat.matrix_world @ v.co for v in coat.data.vertices]
    tree = BVHTree.FromPolygons(cw, [list(p.vertices) for p in coat.data.polygons])
    bm = bmesh.new()
    bm.from_mesh(tunic.data)
    mt = tunic.matrix_world
    dead = []
    for f in bm.faces:
        for v in f.verts:
            p = mt @ v.co
            if tree.ray_cast(p, -radial(p), TUNIC_OUT)[0] is not None:
                dead.append(f)
                break
    n0 = len(bm.faces)
    bmesh.ops.delete(bm, geom=dead, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(tunic.data)
    bm.free()
    tunic.data.update()
    _mark(tunic, "out6")
    print("WA clothfix: %s faces over the coat removed: %d of %d" % (tunic.name, len(dead), n0))


def _outward_hit(hit, r):
    """a cloth face found inward of a lining point counts only when it faces out (the point is outside it); the hem's turned edge
    faces in"""
    return hit if hit[0] is not None and hit[1].dot(r) > 0.3 else (None, None, None, None)


def _push_under(ob, bm, W, inv, radial, faces, tree, gap, poke, what):
    """the vertices of `faces` moved in along the radial until `tree`'s cloth over them is `gap` further out (or pushed back in where
    they are through it), at most LINING_MAX in all; each push spread to its neighbours in the set (a face between a pushed and an
    unpushed vertex must not cross the cloth either), twice over; three rounds"""
    vs = sorted({v.index for f in faces for v in f.verts})
    inset = set(vs)
    moved = 0
    worst = 0.0
    pushed = {}
    for it in range(3):
        need = {}
        for i in vs:
            p = W[i]
            r = radial(p)
            t_out = tree.ray_cast(p, r, COVER)
            t_in = _outward_hit(tree.ray_cast(p, -r, poke), r)
            d = 0.0
            if t_out[0] is not None and t_out[3] < gap:
                d = gap - t_out[3]
            if t_in[0] is not None:
                d = max(d, t_in[3] + gap)
            if d > 0.0:
                need[i] = d
        for f in faces:                                          # the faces' middles too
            p = sum((W[v.index] for v in f.verts), Vector()) / len(f.verts)
            r = radial(p)
            t_in = _outward_hit(tree.ray_cast(p, -r, poke), r)
            t_out = tree.ray_cast(p, r, COVER)
            d = t_in[3] + gap if t_in[0] is not None else (gap - t_out[3] if t_out[0] is not None and t_out[3] < gap else 0.0)
            for v in f.verts:
                if d > need.get(v.index, 0.0):
                    need[v.index] = d
        if not need:
            break
        for k in range(2):
            grow = {}
            for i, d in need.items():
                for e in bm.verts[i].link_edges:
                    j = e.other_vert(bm.verts[i]).index
                    if j in inset and 0.6 * d > max(need.get(j, 0.0), grow.get(j, 0.0)):
                        grow[j] = 0.6 * d
            for j, d in grow.items():
                need[j] = max(need.get(j, 0.0), d)
        for i in list(need):
            d = min(need[i], LINING_MAX - pushed.get(i, 0.0))
            if d <= 1e-5:
                del need[i]
                continue
            pushed[i] = pushed.get(i, 0.0) + d
            W[i] = W[i] - radial(W[i]) * d
            bm.verts[i].co = inv @ W[i]
            worst = max(worst, d)
        if not need:
            break
        moved += len(need)
        print("WA clothfix: %s %s pass %d: %d vertices pushed under the cloth (most %.1f mm)" % (ob.name, what, it + 1, len(need), max(need.values()) * 1000))
    return moved, worst


def run():
    coat = bpy.data.objects["G_Coat"]
    unweight_legs(coat)
    back_and_front(coat)
    hood_over_mantle(bpy.data.objects["G_Hood"], bpy.data.objects["G_Mantle"])
    for name, (f, r) in SMOOTH.items():
        ob = bpy.data.objects.get(name)
        if ob is not None:
            smooth_weights(ob, f, r)
    second_pass(coat, bpy.data.objects["G_Hood"], bpy.data.objects["G_Mantle"])
    third_pass(coat)
    fourth_pass(coat)
    trim_tunic(bpy.data.objects["G_Tunic"], coat)
    trim_under(coat)
    clean_layers(coat)
    tunic_over_coat(bpy.data.objects["G_Tunic"], coat)
    for name in ("G_Coat", "G_Mantle", "G_Hood"):
        uv2(bpy.data.objects[name])
    print("WA clothfix done")
