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
import bmesh
import bpy
import numpy as np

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
    for name in ("G_Coat", "G_Mantle", "G_Hood"):
        uv2(bpy.data.objects[name])
    print("WA clothfix done")
