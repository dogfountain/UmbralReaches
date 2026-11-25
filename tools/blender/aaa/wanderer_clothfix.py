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
    for name in ("G_Coat", "G_Mantle", "G_Hood"):
        uv2(bpy.data.objects[name])
    print("WA clothfix done")
