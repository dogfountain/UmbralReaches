"""The Hollow One's forms (tools/blender/shade_aaa.py builds the stages with these): its rig, the long arms with
four-jointed fingers, the cracked bone mask and its jaw, the crown of fused bone and blackened iron, the cold eyes,
the hood and its tail, the halo's shards. Every part is built twice from one construction: a LOW game mesh with clean
loops where it bends (weights assigned at build time) and a HIGH copy (subdivided, then carved by the `carve_*`
functions: tendons, knuckles, bone grain, cracks, engraving) that the bakes read.

Blender axes: metres, +Z up, the creature faces -Y, the ground (where its hem's smoke ends) at z 0; its core, the
Shade node's origin in game, is at z CORE (Shade.HOVER above the wanderer's feet).
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

CORE = 3.4
SEED = 7

# ------------------------------------------------------------------------------------------------------------ joints


def _n(*v):
    return Vector(v).normalized()


def joints():
    """Bone (head, tail) in Blender axes. A hunched torso leaning into the chase, the head thrust forward, arms hanging
    long and slightly forward, palms toward the body, four fingers of four joints and a three-jointed thumb + claw."""
    J = {}
    J["Root"] = (Vector((0, 0, 0)), Vector((0, 0.4, 0)))
    J["Hips"] = (Vector((0, 0.06, 3.55)), Vector((0, 0.03, 3.95)))
    J["Spine"] = (Vector((0, 0.03, 3.95)), Vector((0, -0.04, 4.32)))
    J["Chest"] = (Vector((0, -0.04, 4.32)), Vector((0, -0.15, 4.64)))
    J["UpperChest"] = (Vector((0, -0.15, 4.64)), Vector((0, -0.28, 4.9)))
    J["Neck"] = (Vector((0, -0.28, 4.9)), Vector((0, -0.45, 5.12)))
    J["Head"] = (Vector((0, -0.45, 5.12)), Vector((0, -0.55, 5.66)))
    J["Jaw"] = (Vector((0, -0.52, 5.16)), Vector((0, -0.86, 4.92)))
    for s, x in (("Left", 1.0), ("Right", -1.0)):
        J[s + "Eye"] = (Vector((x * 0.127, -0.82, 5.31)), Vector((x * 0.127, -0.88, 5.31)))
        sh = Vector((x * 0.62, -0.2, 4.76))
        J[s + "Shoulder"] = (Vector((x * 0.1, -0.24, 4.84)), sh)
        d1 = _n(x * 0.42, -0.2, -0.88)
        el = sh + d1 * 1.08
        d2 = _n(x * 0.2, -0.38, -0.9)
        wr = el + d2 * 1.0
        d3 = _n(x * 0.12, -0.3, -0.95)
        kn = wr + d3 * 0.27
        J[s + "UpperArm"] = (sh, el)
        J[s + "LowerArm"] = (el, wr)
        J[s + "Hand"] = (wr, kn)
        palm_n = _n(-x, 0.1, 0.0)                     # the palm faces the body
        across = d3.cross(palm_n).normalized()        # from the index (front) to the little finger (back)
        if across.y < 0:
            across = -across
        # four fingers, index (front) to little (back); four joints each, the last a claw-bone (Tip)
        lens = {"Index": (0.22, 0.18, 0.15, 0.12), "Middle": (0.25, 0.2, 0.16, 0.13),
                "Ring": (0.23, 0.185, 0.15, 0.12), "Little": (0.18, 0.15, 0.12, 0.1)}
        for i, f in enumerate(("Index", "Middle", "Ring", "Little")):
            k = i - 1.5
            base = kn + across * (k * 0.068) - d3 * (0.012 * abs(k) ** 1.5)
            fd = (d3 + across * (k * 0.11)).normalized()
            pt = base
            for seg, ln in zip(("Proximal", "Intermediate", "Distal", "Tip"), lens[f]):
                # a slight curl toward the palm per joint, so each bone's bend is defined at rest
                fd = (fd + palm_n * 0.1).normalized()
                nx = pt + fd * ln
                J[s + f + seg] = (pt.copy(), nx)
                pt = nx
        tb = wr + d3 * 0.06 - across * 0.07 + palm_n * 0.04
        td = (d3 * 0.8 - across * 0.45 + palm_n * 0.35).normalized()
        pt = tb
        for seg, ln in zip(("ThumbMetacarpal", "ThumbProximal", "ThumbDistal", "ThumbTip"), (0.13, 0.14, 0.12, 0.09)):
            nx = pt + td * ln
            J[s + seg] = (pt.copy(), nx)
            pt = nx
            td = (td + palm_n * 0.12 + across * 0.1).normalized()
    return J


FINGERS = ("Index", "Middle", "Ring", "Little")


def finger_bones(s, f):
    if f == "Thumb":
        return [s + "Thumb" + k for k in ("Metacarpal", "Proximal", "Distal", "Tip")]
    return [s + f + k for k in ("Proximal", "Intermediate", "Distal", "Tip")]


def palm_normal(J, s):
    x = 1.0 if s == "Left" else -1.0
    return _n(-x, 0.1, 0.0)

# ------------------------------------------------------------------------------------------------------------- meshes


def mk(name, verts, faces, uvs=None, smooth=True, coll=None):
    """An object from verts/faces; uvs (optional) is a per-face list of per-corner (u, v)."""
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    if uvs is not None:
        uv = me.uv_layers.new(name="UVMap")
        k = 0
        for fi, poly in enumerate(me.polygons):
            for ci, li in enumerate(poly.loop_indices):
                uv.data[li].uv = uvs[fi][ci]
            k += 1
    me.validate()
    o = bpy.data.objects.new(name, me)
    (coll or bpy.context.scene.collection).objects.link(o)
    for p in me.polygons:
        p.use_smooth = smooth
    return o


def _perp(t, hint):
    n = hint - t * hint.dot(t)
    if n.length < 1e-5:
        n = t.orthogonal()
    return n.normalized()


def tube(path, radii, sides, up_hint=None, cap0=True, cap1=True, tip1=None, twist=0.0):
    """Rings along `path` (Vectors). radii: per ring float or (rx, ry); rx along the ring's N axis (from up_hint, or
    parallel transport), ry along B. tip1: a point closing the end in a cone instead of a flat cap.
    Returns (verts, faces, uvs, meta) where meta per vertex is (ring t 0..1 by arc length, angle, ring index)."""
    n = len(path)
    T = []
    for i in range(n):
        a = path[max(i - 1, 0)]
        b = path[min(i + 1, n - 1)]
        T.append((b - a).normalized())
    N = []
    prev = None
    for i in range(n):
        if up_hint is not None:
            hv = up_hint(i) if callable(up_hint) else up_hint
            nn = _perp(T[i], hv)
        elif prev is None:
            nn = T[i].orthogonal().normalized()
        else:
            nn = _perp(T[i], prev)
        N.append(nn)
        prev = nn
    arc = [0.0]
    for i in range(1, n):
        arc.append(arc[-1] + (path[i] - path[i - 1]).length)
    L = max(arc[-1], 1e-6)
    verts, meta = [], []
    for i in range(n):
        r = radii[i]
        rx, ry = (r, r) if not isinstance(r, (tuple, list)) else r
        B = T[i].cross(N[i]).normalized()
        for k in range(sides):
            a = 2 * math.pi * k / sides + twist * arc[i] / L
            verts.append(path[i] + N[i] * (math.cos(a) * rx) + B * (math.sin(a) * ry))
            meta.append((arc[i] / L, a, i))
    faces, uvs = [], []
    for i in range(n - 1):
        for k in range(sides):
            k1 = (k + 1) % sides
            faces.append((i * sides + k, i * sides + k1, (i + 1) * sides + k1, (i + 1) * sides + k))
            u0, u1 = k / sides, (k + 1) / sides
            v0, v1 = arc[i] / L, arc[i + 1] / L
            uvs.append(((u0, v0), (u1, v0), (u1, v1), (u0, v1)))
    if cap0:
        c = len(verts)
        verts.append(path[0] - T[0] * 0.25 * (radii[0] if not isinstance(radii[0], (tuple, list)) else radii[0][0]))
        meta.append((0.0, 0.0, -1))
        for k in range(sides):
            k1 = (k + 1) % sides
            faces.append((k1, k, c))
            uvs.append(((0.5 + 0.5 * math.cos(2 * math.pi * (k + 1) / sides), 0.5 + 0.5 * math.sin(2 * math.pi * (k + 1) / sides)),
                        (0.5 + 0.5 * math.cos(2 * math.pi * k / sides), 0.5 + 0.5 * math.sin(2 * math.pi * k / sides)), (0.5, 0.5)))
    if cap1:
        c = len(verts)
        last = (n - 1) * sides
        r1 = radii[-1] if not isinstance(radii[-1], (tuple, list)) else radii[-1][0]
        verts.append(tip1 if tip1 is not None else path[-1] + T[-1] * 0.25 * r1)
        meta.append((1.0, 0.0, n))
        for k in range(sides):
            k1 = (k + 1) % sides
            faces.append((last + k, last + k1, c))
            uvs.append(((k / sides, 0.97), ((k + 1) / sides, 0.97), ((k + 0.5) / sides, 1.0)))
    return verts, faces, uvs, meta


def merge(parts):
    """[(verts, faces, uvs, extra)] -> one (verts, faces, uvs, [part index per vertex], extras concatenated)."""
    V, F, U, P, X = [], [], [], [], []
    for pi, (v, f, u, x) in enumerate(parts):
        o = len(V)
        V += v
        F += [tuple(i + o for i in ff) for ff in f]
        U += u
        P += [pi] * len(v)
        X += x
    return V, F, U, P, X


def smooth_path(pts, n):
    """A Catmull-Rom resample of control points into n points."""
    P = [Vector(p) for p in pts]
    out = []
    segs = len(P) - 1
    for i in range(n):
        t = i / (n - 1) * segs
        k = min(int(t), segs - 1)
        u = t - k
        p0 = P[max(k - 1, 0)]
        p1, p2 = P[k], P[k + 1]
        p3 = P[min(k + 2, segs)]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u))
    return out


def high_from(low, name, levels=3, coll=None):
    """A subdivided copy of `low` (weights and modifiers dropped), the base the carve passes displace."""
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    h = low.copy()
    h.data = low.data.copy()
    h.name = h.data.name = name
    (coll or bpy.context.scene.collection).objects.link(h)
    h.vertex_groups.clear()
    for m in list(h.modifiers):
        h.modifiers.remove(m)
    h.parent = None
    h.matrix_world = low.matrix_world.copy()
    if levels > 0:
        sub = h.modifiers.new("sub", "SUBSURF")
        sub.levels = sub.render_levels = levels
        sub.uv_smooth = "PRESERVE_BOUNDARIES"
        apply_mod(h, sub)
    return h


def apply_mod(o, mod):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def co_nrm(o):
    me = o.data
    n = len(me.vertices)
    P = np.empty(n * 3)
    me.vertices.foreach_get("co", P)
    N = np.empty(n * 3)
    me.vertices.foreach_get("normal", N)
    return P.reshape(-1, 3), N.reshape(-1, 3)


def displace(o, D, N=None, vec=None):
    P, N0 = co_nrm(o)
    if vec is not None:
        P = P + vec
    else:
        P = P + (N if N is not None else N0) * D[:, None]
    o.data.vertices.foreach_set("co", P.ravel())
    o.data.update()


def set_color(o, name, C):
    """Per-vertex float colour attribute (n, 3|4) on the mesh (read by the bake materials)."""
    me = o.data
    a = me.color_attributes.get(name) or me.color_attributes.new(name=name, type="FLOAT_COLOR", domain="POINT")
    C = np.asarray(C, np.float32)
    if C.shape[1] == 3:
        C = np.concatenate([C, np.ones((len(C), 1), np.float32)], axis=1)
    a.data.foreach_set("color", C.ravel())


def nz(P, scale, seed=0.0, octaves=1):
    """mathutils noise over an (n, 3) array (vectorised by a Python loop: fine for <= 300k points)."""
    out = np.empty(len(P))
    off = Vector((seed * 13.1, seed * 7.7, seed * 3.3))
    for i, p in enumerate(P):
        v = Vector(p) * scale + off
        out[i] = noise.fractal(v, 0.5, 2.0, octaves) if octaves > 1 else noise.noise(v)
    return out


def seg_dist(P, a, b):
    """Distance of each point to segment a-b and the parameter t (0..1) along it."""
    a = np.asarray(a)
    b = np.asarray(b)
    ab = b - a
    L2 = max(float(ab @ ab), 1e-12)
    t = np.clip((P - a) @ ab / L2, 0.0, 1.0)
    q = a + t[:, None] * ab
    return np.linalg.norm(P - q, axis=1), t


def polyline_dist(P, pts):
    d = np.full(len(P), 1e9)
    for i in range(len(pts) - 1):
        di, _ = seg_dist(P, pts[i], pts[i + 1])
        d = np.minimum(d, di)
    return d


def groups(o, weights):
    """weights: dict bone -> np.array per vertex (normalised here)."""
    names = list(weights)
    W = np.stack([weights[k] for k in names], axis=1)
    W = np.clip(W, 0.0, None)
    s = W.sum(axis=1, keepdims=True)
    s[s < 1e-8] = 1.0
    W = W / s
    o.vertex_groups.clear()
    for j, nm in enumerate(names):
        g = o.vertex_groups.new(name=nm)
        col = W[:, j]
        for v in np.nonzero(col > 0.004)[0]:
            g.add([int(v)], float(col[v]), "REPLACE")


def F_s(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)

# --------------------------------------------------------------------------------------------------------------- arms


def _chain_weights(P, chain, J, blend=0.07, start=None):
    """Weights along a chain of bones: each point to the bone whose segment it projects on, blended over `blend`
    metres either side of each joint. `start` (bone, metres): blend into a parent bone over the chain's first metres."""
    nb = len(chain)
    best = np.full(len(P), 1e9)
    idx = np.zeros(len(P), int)
    tt = np.zeros(len(P))
    for j, b in enumerate(chain):
        d, t = seg_dist(P, J[b][0], J[b][1])
        better = d < best
        best = np.where(better, d, best)
        idx = np.where(better, j, idx)
        tt = np.where(better, t, tt)
    W = {b: np.zeros(len(P)) for b in chain}
    if start:
        W[start[0]] = np.zeros(len(P))
    for j, b in enumerate(chain):
        L = (J[b][1] - J[b][0]).length
        sel = idx == j
        s = tt * L                                  # metres from this bone's head
        w_self = np.ones(len(P))
        # blend to the previous bone near the head, to the next near the tail
        if j > 0:
            k = smoothstep(-blend, blend, s)
            w_prev = 1 - k
            W[chain[j - 1]] += np.where(sel, w_prev * 0.5, 0.0)
            w_self = w_self - w_prev * 0.5
        elif start:
            k = smoothstep(0.0, start[1], s)
            W[start[0]] += np.where(sel, 1 - k, 0.0)
            w_self = w_self - (1 - k)
        if j < nb - 1:
            k = smoothstep(L - blend, L + blend, s)
            W[chain[j + 1]] += np.where(sel, k * 0.5, 0.0)
            w_self = w_self - k * 0.5
        W[b] += np.where(sel, w_self, 0.0)
    return W


def arm_parts(J, s):
    """(low parts) for one arm: [(name, verts, faces, uvs, weights fn)]. The arm from the shoulder to the wrist, the
    palm, four fingers and the thumb, each a tube with loops at every joint."""
    x = 1.0 if s == "Left" else -1.0
    out = []
    sh, el = J[s + "UpperArm"]
    wr = J[s + "LowerArm"][1]
    kn = J[s + "Hand"][1]
    pn = palm_normal(J, s)
    # arm: shoulder (inside the mantle) -> elbow knob -> thin forearm -> wrist
    ctrl = [sh - (el - sh).normalized() * 0.12, sh, sh.lerp(el, 0.5), el, el.lerp(wr, 0.5), wr, wr + (kn - wr) * 0.25]
    path = smooth_path(ctrl, 34)
    radii = []
    arc = [0.0]
    for i in range(1, len(path)):
        arc.append(arc[-1] + (path[i] - path[i - 1]).length)
    L1 = (sh - ctrl[0]).length
    Lel = L1 + (el - sh).length
    Lwr = Lel + (wr - el).length
    for a in arc:
        if a < L1:
            r = 0.115
        elif a < Lel:
            u = (a - L1) / (Lel - L1)
            r = 0.108 - 0.036 * u + 0.016 * math.exp(-((u - 0.12) / 0.1) ** 2) + 0.012 * math.exp(-((u - 0.97) / 0.06) ** 2)      # wasted: the deltoid gone, a bone in skin
        else:
            u = min((a - Lel) / (Lwr - Lel), 1.3)
            r = 0.074 - 0.024 * u + 0.02 * math.exp(-(u / 0.07) ** 2) + 0.012 * math.exp(-((u - 0.25) / 0.2) ** 2) + 0.01 * math.exp(-((u - 1.0) / 0.06) ** 2)
        radii.append((r * 1.12, r * 0.9))
    v, f, u, m = tube(path, radii, 12, up_hint=Vector((0, 0, 1)) if False else pn, cap0=True, cap1=True)
    out.append(("arm", v, f, u, lambda P: _chain_weights(P, [s + "UpperArm", s + "LowerArm", s + "Hand"], J, 0.09,
                                                              start=(s + "Shoulder", 0.16))))
    # palm: a flattened tube wrist -> knuckles, wide across, thin through, the heel and the thumb's pad full
    d3 = (kn - wr).normalized()
    across = d3.cross(pn).normalized()
    if across.y < 0:
        across = -across
    pp = smooth_path([wr - d3 * 0.05, wr + d3 * 0.08, kn - d3 * 0.03, kn + d3 * 0.03], 16)
    pr = []
    for i in range(16):
        t = i / 15
        w = 0.07 + 0.075 * F_s(0.0, 0.6, t)
        th = 0.05 - 0.012 * t + 0.01 * math.exp(-((t - 0.3) / 0.2) ** 2)
        pr.append((th, w))
    v, f, u, m = tube(pp, pr, 18, up_hint=pn, cap0=True, cap1=True)
    # a bony hand, not a slab: the metacarpals ridge the back toward each knuckle, the knuckles stand up as knobs, the palm
    # is cupped between the heel and the finger pads
    Lp = (kn - wr).length
    ctr = wr + d3 * (Lp * 0.5)
    for i, q in enumerate(v):
        rel = q - ctr
        along = (q - wr).dot(d3)
        acr = rel.dot(across)
        bk = rel.dot(-pn)
        if bk > 0:
            ridge = sum(math.exp(-((acr - k * 0.068) / 0.016) ** 2) for k in (-1.5, -0.5, 0.5, 1.5))
            lift = 0.011 * ridge * F_s(0.04, 0.16, along) + 0.022 * ridge * math.exp(-((along - Lp) / 0.035) ** 2)
            v[i] = q - pn * lift
        else:
            cup = math.exp(-((along - Lp * 0.5) / (Lp * 0.3)) ** 2) * math.exp(-(acr / 0.07) ** 2)
            v[i] = q - pn * (0.012 * cup)
    out.append(("palm", v, f, u, lambda P: _chain_weights(P, [s + "Hand"], J, 0.05, start=(s + "LowerArm", 0.06))))
    # fingers: long, knobbed at each of four joints, a black claw grown out of the last
    for fname in FINGERS + ("Thumb",):
        bones = finger_bones(s, fname)
        pts = [J[bones[0]][0] - (J[bones[0]][1] - J[bones[0]][0]).normalized() * 0.04] + [J[b][0] for b in bones] + [J[bones[-1]][1]]
        path = smooth_path(pts, 4 * 6 + 3)
        arc = [0.0]
        for i in range(1, len(path)):
            arc.append(arc[-1] + (path[i] - path[i - 1]).length)
        joints_at = [0.04]
        acc = 0.04
        for b in bones:
            acc += (J[b][1] - J[b][0]).length
            joints_at.append(acc)
        base_r = 0.033 if fname != "Little" else 0.028
        if fname == "Thumb":
            base_r = 0.036
        rr = []
        for a in arc:
            t = a / arc[-1]
            r = base_r * (1.0 - 0.5 * t)
            for jj, ja in enumerate(joints_at[:-1]):
                r += base_r * 0.45 * math.exp(-((a - ja) / 0.02) ** 2) * (1.0 - 0.15 * jj)      # knuckles stand out
            if a > joints_at[-2]:                       # the claw: tapers to a point
                k = min(max((a - joints_at[-2]) / (joints_at[-1] - joints_at[-2]), 0.0), 1.0)
                r = base_r * 0.5 * (1 - k) ** 1.1 + 0.0015
            rr.append((r, r * 0.8))
        tip = path[-1] + (path[-1] - path[-2]).normalized() * 0.02
        v, f, u, m = tube(path, rr, 10, up_hint=pn, cap0=True, cap1=True, tip1=tip)
        out.append((fname, v, f, u, (lambda bb: (lambda P: _chain_weights(P, bb, J, 0.02, start=(s + "Hand", 0.03))))(bones)))
    return out


def build_arm(J, s, coll):
    parts = arm_parts(J, s)
    V, F, U, W = [], [], [], []
    for name, v, f, u, wf in parts:
        o = len(V)
        V += v
        F += [tuple(i + o for i in ff) for ff in f]
        U += u
        W.append((o, len(v), wf))
    ob = mk("SH_Arm" + s[0], V, F, U, coll=coll)
    P = np.array([tuple(p) for p in V])
    allw = {}
    for o, n, wf in W:
        w = wf(P[o:o + n])
        for k, arr in w.items():
            allw.setdefault(k, np.zeros(len(P)))[o:o + n] += arr
    groups(ob, allw)
    return ob


def carve_arm(hi, J, s):
    """Skin over bone: tendons down the forearm and the back of the hand, knuckles, joint creases, a desiccated skin
    (wrinkle bands across the joints, pores, flakes), the ulna's ridge, nails/claws sharpened."""
    P, N = co_nrm(hi)
    D = np.zeros(len(P))
    sh, el = J[s + "UpperArm"]
    wr = J[s + "LowerArm"][1]
    kn = J[s + "Hand"][1]
    pn = np.array(palm_normal(J, s))
    # forearm tendons: four lines on the back (away from the palm) of the forearm
    fa = np.array(wr - el)
    Lf = np.linalg.norm(fa)
    fd = fa / Lf
    back = -pn - fd * (fd @ -pn)
    back /= np.linalg.norm(back)
    side = np.cross(fd, back)
    for k in range(4):
        off = (k - 1.5) * 0.017
        a = np.array(el) + back * 0.03 + side * off + fd * 0.25
        b = np.array(wr) + back * 0.018 + side * off * 0.7
        d, t = seg_dist(P, a, b)
        D += 0.0075 * np.exp(-(d / 0.0075) ** 2) * smoothstep(0.0, 0.25, t) * (1 - smoothstep(0.85, 1.0, t))
    # ulna ridge, elbow knob
    d, t = seg_dist(P, np.array(el) + back * 0.02, np.array(wr) + back * 0.01)
    D += 0.003 * np.exp(-(d / 0.012) ** 2)
    d = np.linalg.norm(P - np.array(el + (el - sh).normalized() * 0.015), axis=1)
    D += 0.012 * np.exp(-(d / 0.035) ** 2)
    # back-of-hand tendons to the knuckles; knuckle bones
    for fname in FINGERS:
        b0 = finger_bones(s, fname)[0]
        k0 = np.array(J[b0][0])
        d, t = seg_dist(P, np.array(wr) - pn * 0.02, k0 - pn * 0.018)
        D += 0.0065 * np.exp(-(d / 0.0065) ** 2) * smoothstep(0.1, 0.4, t)
        for bn in finger_bones(s, fname)[1:]:
            jp = np.array(J[bn][0])
            d = np.linalg.norm(P - jp, axis=1)
            D += 0.0075 * np.exp(-(d / 0.017) ** 2)
            # creases across each joint (on the back and the palm side)
            ax = np.array((J[bn][1] - J[bn][0]).normalized())
            along = (P - jp) @ ax
            band = np.exp(-(along / 0.02) ** 2) * np.exp(-(d / 0.04) ** 2)
            D -= 0.003 * band * (0.5 + 0.5 * np.cos(along * 2 * math.pi / 0.0065))
        d = np.linalg.norm(P - k0, axis=1)
        D += 0.011 * np.exp(-(d / 0.022) ** 2)
    # wrinkle bands at the elbow and wrist; skin pores and flakes everywhere
    for jp, ax, w in ((el, fd, 0.06), (wr, np.array((kn - wr).normalized()), 0.04)):
        along = (P - np.array(jp)) @ ax
        dd = np.linalg.norm(P - np.array(jp), axis=1)
        D -= 0.0016 * np.exp(-(along / w) ** 2) * np.exp(-(dd / 0.12) ** 2) * (0.5 + 0.5 * np.sin(along * 2 * math.pi / 0.008 + nz(P, 30, 3) * 2))
    # veins: a few meandering cords over the back of the forearm and the hand
    rng = np.random.default_rng(SEED + (1 if s == "Left" else 2))
    for k in range(4):
        q = np.array(el) + back * 0.035 + side * (rng.random() - 0.5) * 0.05 + fd * (0.2 + 0.2 * rng.random())
        pts = [q.copy()]
        for _ in range(9):
            q = q + fd * (Lf * 0.09) + side * rng.normal(0, 0.012)
            pts.append(q.copy())
        pts.append(np.array(kn) - pn * 0.025 + side * (rng.random() - 0.5) * 0.06)
        d = polyline_dist(P, pts)
        D += 0.0032 * np.exp(-(d / 0.0045) ** 2)
    # nails: a horn plate on the back of each claw bone, raised, its edge grooved (also the `crack` mask: R = nail)
    nail = np.zeros(len(P))
    for fname in FINGERS + ("Thumb",):
        tb = finger_bones(s, fname)[-1]
        a, b = np.array(J[tb][0]), np.array(J[tb][1])
        d, t = seg_dist(P, a, b)
        top = np.clip((N @ -pn - 0.15) / 0.5, 0, 1)
        plate = top * smoothstep(-0.05, 0.12, t) * (d < 0.045)
        nail = np.maximum(nail, plate)
    D += 0.0025 * smoothstep(0.2, 0.6, nail) - 0.0015 * np.exp(-((nail - 0.25) / 0.08) ** 2)
    D += 0.0016 * nz(P, 90, 1.0) + 0.0009 * nz(P, 260, 2.0)
    D -= 0.0014 * np.clip(nz(P, 22, 4.0) - 0.35, 0, None) * 3
    displace(hi, D, N)
    set_color(hi, "crack", np.stack([nail, np.zeros(len(P)), np.zeros(len(P))], axis=1))
    return hi

# --------------------------------------------------------------------------------------------------------------- mask


MASK_C = Vector((0.0, -0.68, 5.33))     # the mask's centre (nose bridge), on the Head bone
MASK_W = 0.31                           # half width
MASK_T = 0.4                            # top above the centre
MASK_B = 0.36                           # bottom (maxilla edge) below the centre
MASK_D = 0.27                           # how far the centre stands proud of the mask's edge


def _mask_outline(phi):
    """Distance from the centre to the mask's edge at angle phi (0 = +x, pi/2 = up), in (u, v) units of (W, T|B):
    a tall widow's peak, square temples, angled cheek corners, a narrow chin-plate where the teeth hang."""
    c, s = math.cos(phi), math.sin(phi)
    if s >= 0:
        return 1.0 + 0.2 * math.exp(-((phi - math.pi / 2) / 0.16) ** 2) - 0.05 * abs(c) ** 6 + 0.05 * abs(math.sin(2 * phi)) ** 4
    r = 1.0 - 0.2 * abs(s) ** 1.5
    for k in (-0.4, math.pi + 0.4):
        d = math.atan2(math.sin(phi - k), math.cos(phi - k))
        r += 0.09 * math.exp(-(d / 0.16) ** 2)
    return r


def _mask_uv_to_xyz(u, v):
    """(u, v) in -1..1 -> a point on the mask's base surface: a keel down the middle, planes falling back to the
    temples and cheeks (a ceremonial bone mask, not a round face)."""
    x = u * MASK_W
    z = v * (MASK_T if v > 0 else MASK_B)
    au = abs(u)
    y = -MASK_D * (1.0 - 0.58 * au ** 1.3 - 0.2 * v * v - 0.1 * au * abs(v))
    y += 0.06 * max(-v, 0.0) ** 2          # the maxilla tucks back
    y += 0.05 * max(v - 0.5, 0.0) ** 2     # the brow leans back into the crown
    return MASK_C + Vector((x, y, z))


def mask_low(coll):
    """A disc-parametrised shell: rings from the centre out to the outline, so the edge is a clean loop. Back face and
    thickness come from a solidify; the eye sockets and the nasal pit are carved (deep, not cut)."""
    R, S = 22, 48
    verts, uvp = [], []
    verts.append(_mask_uv_to_xyz(0, 0))
    uvp.append((0.0, 0.0))
    for i in range(1, R + 1):
        rr = (i / R) ** 0.9
        for k in range(S):
            phi = 2 * math.pi * k / S
            e = _mask_outline(phi) * rr
            u, v = math.cos(phi) * e, math.sin(phi) * e
            verts.append(_mask_uv_to_xyz(u, v))
            uvp.append((u, v))
    faces, uvs = [], []
    for k in range(S):
        k1 = (k + 1) % S
        faces.append((0, 1 + k1, 1 + k))
    for i in range(1, R):
        for k in range(S):
            k1 = (k + 1) % S
            a = 1 + (i - 1) * S
            b = 1 + i * S
            faces.append((a + k, a + k1, b + k1, b + k))
    for f in faces:
        uvs.append([(0.5 + 0.5 * uvp[i][0], 0.5 + 0.5 * uvp[i][1]) for i in f])
    o = mk("SH_Mask", verts, faces, uvs, coll=coll)
    o["uv_param"] = True
    # the carve on the low too (coarse), so the game mesh carries the sockets' depth and the brow
    P = np.array([tuple(p) for p in verts])
    UVp = np.array(uvp)
    D = mask_relief(P, UVp, fine=False)
    P[:, 1] += D                    # positive relief is pressed back (+Y): the sockets and the nasal pit sink, the brow stands out
    o.data.vertices.foreach_set("co", P.ravel())
    o.data.update()
    sol = o.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.03
    sol.offset = 1.0
    sol.use_rim = True
    apply_mod(o, sol)
    return o


CRACKS = None


def _cracks():
    """Polyline cracks across the mask in (u, v): the great crack from the brow through the left socket to the cheek,
    and branches. Seeded, so the low, the high and the emission bake agree."""
    global CRACKS
    if CRACKS is not None:
        return CRACKS
    rng = np.random.default_rng(SEED)
    cr = []

    def walk(p, d, n, step, wob):
        pts = [np.array(p, float)]
        ang = math.atan2(d[1], d[0])
        for _ in range(n):
            ang += rng.normal(0, wob)
            pts.append(pts[-1] + step * np.array((math.cos(ang), math.sin(ang))))
        return pts
    main = walk((0.18, 1.02), (0.25, -1.0), 22, 0.075, 0.35)
    cr.append((main, 1.0))
    for k in (5, 9, 15):
        p = main[k]
        cr.append((walk(p, (1.0 if k % 2 else -1.0, -0.6), 7, 0.05, 0.5), 0.6))
    cr.append((walk((-0.55, 0.92), (0.3, -1.0), 9, 0.06, 0.45), 0.7))
    cr.append((walk((-0.95, -0.15), (1.0, -0.25), 7, 0.055, 0.5), 0.5))
    cr.append((walk((0.05, -1.0), (0.15, 1.0), 6, 0.05, 0.4), 0.55))
    CRACKS = cr
    return cr


def _uvdist(UV, pts):
    d = np.full(len(UV), 1e9)
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ab = b - a
        t = np.clip(((UV - a) @ ab) / max(ab @ ab, 1e-12), 0, 1)
        q = a + t[:, None] * ab
        d = np.minimum(d, np.linalg.norm(UV - q, axis=1))
    return d


def mask_relief(P, UV, fine=True):
    """Depth (metres, positive = pressed back, +Y) at mask points given their (u, v). The bone forms first (brow,
    sockets, cheekbones, the nasal pit, temples), then (fine) the ritual engraving, the cracks and the bone grain."""
    u, v = UV[:, 0], UV[:, 1]
    D = np.zeros(len(P))
    au = np.abs(u)
    # a heavy brow shelf overhanging the sockets, angled down to the centre (a frown); the glabella notch
    vb = 0.2 + 0.14 * au
    D -= 0.055 * np.exp(-((v - vb) / 0.1) ** 2) * np.exp(-((au - 0.42) / 0.4) ** 2)
    D += 0.012 * np.exp(-((v - vb + 0.02) / 0.05) ** 2) * np.exp(-(u / 0.06) ** 2)
    # eye sockets: big slanted almonds, deep pits under the shelf, a thin raised rim below
    for sx in (-1, 1):
        cu, cv = sx * 0.41, -0.02
        a = 0.5 * sx
        du, dv = u - cu, v - cv
        ru = du * math.cos(a) + dv * math.sin(a)
        rv = -du * math.sin(a) + dv * math.cos(a)
        e = np.sqrt((ru / 0.27) ** 2 + (rv / 0.15) ** 2)
        D += 0.2 * (1 - smoothstep(0.3, 1.05, e)) ** 1.5
        D -= 0.012 * np.exp(-((e - 1.1) / 0.08) ** 2) * (dv < 0)
    # cheekbones: sharp ridges from the sockets' outer corners down to the jaw corners; hollow cheeks inside them
    for sx in (-1, 1):
        d = _uvdist(UV, [np.array((sx * 0.72, -0.1)), np.array((sx * 0.7, -0.4)), np.array((sx * 0.52, -0.82))])
        D -= 0.03 * np.exp(-(d / 0.07) ** 2)
        D += 0.05 * np.exp(-(((u - sx * 0.42) / 0.17) ** 2 + ((v + 0.58) / 0.18) ** 2))
        D += 0.02 * np.exp(-(((u - sx * 0.88) / 0.12) ** 2 + ((v - 0.3) / 0.3) ** 2))
    # the nasal pit: a narrow inverted heart, deep; the keel stands up above it
    nv = v + 0.38
    w = 0.12 * np.clip(1.0 - (nv + 0.14) / 0.36, 0, 1) ** 0.7
    inside = np.clip(1.0 - np.abs(u) / np.maximum(w, 1e-3), 0, 1) * smoothstep(-0.16, -0.08, nv) * (1 - smoothstep(0.16, 0.22, nv))
    D += 0.12 * inside ** 0.6
    D -= 0.02 * np.exp(-((u / 0.05) ** 2 + ((v + 0.1) / 0.14) ** 2))
    # the midline crest on the brow up into the peak
    D -= 0.02 * np.exp(-(u / 0.045) ** 2) * smoothstep(0.35, 0.8, v)
    # the maxilla: the teeth's root line, a lip of bone
    D -= 0.022 * np.exp(-((v + 0.9) / 0.05) ** 2) * (1 - au ** 2)
    if not fine:
        return D
    # ritual engraving: tear-lines from each socket down the cheek, three arcs on the brow, dots round the sockets
    eng = np.zeros(len(P))
    for sx in (-1, 1):
        for k, off in enumerate((-0.05, 0.03)):
            pts = [np.array((sx * (0.36 + off), -0.2)), np.array((sx * (0.38 + off * 1.3), -0.45)),
                   np.array((sx * (0.33 + off * 1.6), -0.7)), np.array((sx * (0.3 + off * 2), -0.9))]
            d = _uvdist(UV, pts)
            eng = np.maximum(eng, np.exp(-(d / 0.012) ** 2))
        for k in range(7):
            a = math.pi * (0.15 + 0.7 * k / 6)
            c = np.array((sx * 0.39 - math.cos(a) * 0.33 * sx, -0.04 + math.sin(a) * 0.25))
            d = np.linalg.norm(UV - c, axis=1)
            eng = np.maximum(eng, np.exp(-(d / 0.016) ** 2))
    for r in (0.5, 0.62, 0.74):
        d = np.abs(np.sqrt(u ** 2 + ((v - 0.15) * 1.3) ** 2) - r)
        eng = np.maximum(eng, np.exp(-(d / 0.01) ** 2) * smoothstep(0.42, 0.55, v) * (1 - smoothstep(0.75, 0.95, au)))
    D += 0.0045 * eng
    # cracks: narrow V grooves; chipped edges along them
    crk = np.zeros(len(P))
    for pts, s in _cracks():
        d = _uvdist(UV, pts)
        crk = np.maximum(crk, s * np.exp(-(d / (0.008 * s + 0.003)) ** 2))
    D += 0.012 * crk
    # bone: fine grain, pits, worn edges
    D += 0.0015 * nz(P, 40, 5.0) + 0.0008 * nz(P * np.array((1, 1, 4)), 140, 6.0)
    D += 0.0012 * np.clip(nz(P, 120, 7.0) - 0.55, 0, None) * 8
    return D


def mask_maps(UV):
    """(cracks, engraving) 0..1 per point, for the emission and the albedo."""
    crk = np.zeros(len(UV))
    for pts, s in _cracks():
        d = _uvdist(UV, pts)
        crk = np.maximum(crk, s * np.exp(-(d / (0.006 * s + 0.002)) ** 2))
    return crk


def carve_mask(hi):
    """The high: the subdivided low's front shell re-carved at full detail (the UVs carry (u, v) from mask_low)."""
    me = hi.data
    n = len(me.vertices)
    uvl = me.uv_layers["UVMap"].data
    UV = np.zeros((n, 2))
    cnt = np.zeros(n)
    for poly in me.polygons:
        for li, vi in zip(poly.loop_indices, poly.vertices):
            UV[vi] += uvl[li].uv
            cnt[vi] += 1
    UV = UV / np.maximum(cnt, 1)[:, None] * 2 - 1
    P, N = co_nrm(hi)
    fine = mask_relief(P, UV, True) - mask_relief(P, UV, False)
    # only the front shell takes the fine carve (the back of the shell faces +Y)
    front = (N[:, 1] < 0.1).astype(float)
    P[:, 1] += fine * front
    me.vertices.foreach_set("co", P.ravel())
    me.update()
    set_color(hi, "crack", np.stack([mask_maps(UV) * front] * 3, axis=1))
    return hi


def teeth(coll, jaw=False):
    """A row of long uneven teeth: hanging from the maxilla (jaw False) or rising from the jaw; fangs at the corners,
    a few missing, each one leaning its own way."""
    parts = []
    rng = np.random.default_rng(SEED + (5 if jaw else 3))
    n = 9
    for i in range(n):
        k = (i - (n - 1) / 2) / ((n - 1) / 2)
        u = k * 0.52
        if i in ((2, 6) if jaw else (5,)):
            continue                     # gaps where teeth are gone
        fang = abs(abs(k) - 0.75) < 0.13
        if jaw:
            base = Vector((u * MASK_W * 0.92, MASK_C.y - MASK_D * (1 - 0.7 * u * u) * 0.62 + 0.06, 5.33 - MASK_B - 0.12))
            d = Vector((rng.normal(0, 0.12), -0.05, 1)).normalized()
        else:
            base = _mask_uv_to_xyz(u, -0.86) + Vector((0, 0.035, 0))
            d = Vector((rng.normal(0, 0.12), 0.04, -1)).normalized()
        L = (0.08 + 0.05 * rng.random()) * (1 - 0.3 * abs(k)) * (1.7 if fang else 1.0)
        r = (0.012 + 0.004 * rng.random()) * (1.35 if fang else 1.0)
        path = [base + d * (L * t) + Vector((0, -0.01 * t * t, 0)) for t in np.linspace(0, 1, 6)]
        rr = [r * (1 - 0.85 * t ** 1.2) + 0.001 for t in np.linspace(0, 1, 6)]
        parts.append(tube(path, rr, 6, cap0=True, cap1=True, tip1=path[-1] + d * 0.008))
    V, F_, U, P, X = merge([(v, f, u, []) for v, f, u, m in parts])
    return mk("SH_Teeth" + ("Low" if jaw else "Up"), V, F_, U, coll=coll)


def jaw_low(coll):
    """The mandible: a U of bone under the mask, rami rising behind its edges; rides the Jaw bone."""
    zc = 5.33 - MASK_B - 0.1
    ctrl = [Vector((0.25, -0.5, zc + 0.24)), Vector((0.24, -0.56, zc + 0.03)), Vector((0.17, -0.74, zc - 0.03)),
            Vector((0.0, -0.83, zc - 0.06)), Vector((-0.17, -0.74, zc - 0.03)), Vector((-0.24, -0.56, zc + 0.03)),
            Vector((-0.25, -0.5, zc + 0.24))]
    path = smooth_path(ctrl, 30)
    rr = []
    for i in range(30):
        t = i / 29
        h = 0.05 + 0.025 * math.exp(-((t - 0.5) / 0.12) ** 2)          # the chin deeper
        rr.append((h, 0.022))
    v, f, u, m = tube(path, rr, 10, up_hint=Vector((0, 0, 1)), cap0=True, cap1=True)
    return mk("SH_Jaw", v, f, u, coll=coll)


def carve_bone(hi, seed=1.0, grain=1.0):
    P, N = co_nrm(hi)
    D = 0.0016 * nz(P, 45, seed) * grain + 0.0007 * nz(P * np.array((1, 1, 5)), 120, seed + 1)
    D -= 0.0025 * np.clip(nz(P, 60, seed + 2) - 0.4, 0, None) * 5
    displace(hi, D, N)

# -------------------------------------------------------------------------------------------------------------- hood


HOOD_C = Vector((0.0, -0.34, 5.38))


def hood_pt(s, a):
    """A point of the cowl: s from the rolled rim (-0.14) through the opening (0) back over the skull to its closed back
    (1); a around the opening (0 = up, +x at pi/2). The opening is a pointed (gothic) arch framing the mask; a peak
    ridge rises over the crown and sweeps back; under the chin the cowl falls open to the shoulders."""
    ca, sa = math.cos(a), math.sin(a)
    if s < 0:
        q = -s / 0.14
        ex, ez = 0.4 + 0.06 * q, 0.46 + 0.06 * q
        y = -0.88 + 0.08 * q * q
        close = 0.0
    else:
        grow = math.sin(min(s / 0.45, 1.0) * math.pi * 0.5)
        ex = 0.4 + 0.08 * grow
        ez = 0.46 + 0.1 * grow
        close = max(0.0, (s - 0.5) / 0.5)
        shrink = math.cos(close * math.pi * 0.5)
        ex *= shrink
        ez *= shrink
        y = -0.88 + 0.72 * math.sin(min(s, 1.0) * math.pi * 0.5) + 0.08 * close
    sc = min(max(s, 0.0), 1.0)
    arch = 0.14 * max(ca, 0.0) ** 10
    peak = 0.44 * math.sin(math.pi * min(sc * 1.2, 1.0)) ** 0.8 * max(ca, 0.0) ** 5 * (1 - close)
    y += 0.75 * peak
    lo = max(-ca, 0.0)
    zoff = -0.26 * lo ** 2 * min(sc / 0.3, 1.0)
    wid = 1.0 + 0.3 * lo * min(sc / 0.4, 1.0)
    return HOOD_C + Vector((sa * ex * wid, y, ca * ez + arch + peak + zoff))


def hood_frame(s, a, e=0.01):
    p = hood_pt(s, a)
    ts = (hood_pt(s + e, a) - hood_pt(s - e, a)).normalized()
    ta = (hood_pt(s, a + e) - hood_pt(s, a - e)).normalized()
    n = ta.cross(ts).normalized()
    axis = Vector((HOOD_C.x, p.y, HOOD_C.z + 0.1))
    if n.dot(p - axis) < 0:
        n = -n
    return p, n, ts, ta


def hood_low(coll):
    """The cowl from hood_pt: rings from the rolled rim back to the closed back. UV v = s. Big soft folds carved."""
    R, S = 28, 48
    verts, faces, uvs = [], [], []
    ss = list(np.linspace(-0.14, 1.0, R))
    for i, s_ in enumerate(ss):
        for k in range(S):
            verts.append(hood_pt(s_, 2 * math.pi * k / S))
    for i in range(R - 1):
        for k in range(S):
            k1 = (k + 1) % S
            faces.append((i * S + k, i * S + k1, (i + 1) * S + k1, (i + 1) * S + k))
            uvs.append(((k / S, ss[i]), ((k + 1) / S, ss[i]), ((k + 1) / S, ss[i + 1]), (k / S, ss[i + 1])))
    o = mk("SH_Hood", verts, faces, uvs, coll=coll)
    P, N = co_nrm(o)
    rel = P - np.array(HOOD_C)
    ang = np.arctan2(rel[:, 0], rel[:, 2])
    srel = np.clip((P[:, 1] + 0.88) / 1.0, 0, 1)
    D = 0.026 * np.sin(ang * 7 + 1.3 + 2.0 * nz(P, 2.0, 31.0)) * (0.35 + 0.65 * np.exp(-(srel / 0.35) ** 2))
    D *= 1 - np.exp(-(((P[:, 1] + 0.88) / 0.05) ** 2)) * 0.7
    displace(o, D, N)
    return o


def carve_cloth(hi, seed=1.0, scale=1.0, fold=1.0):
    """Small wrinkles, the weave's relief, wear: the cloth's normal-map detail."""
    P, N = co_nrm(hi)
    D = 0.006 * fold * nz(P * np.array((1.6, 1.6, 0.6)), 3.2 / scale, seed, octaves=3)
    D += 0.0016 * nz(P, 24 / scale, seed + 1)
    D += 0.0005 * np.sin(P[:, 2] * 2 * math.pi / 0.004) * np.sin((P[:, 0] + P[:, 1]) * 2 * math.pi / 0.004)
    displace(hi, D, N)


def liripipe_low(coll, ctrl=None):
    """The hood's long tail: from the cowl's back under the peak, down over the mantle; a flattened tube. `ctrl` (the
    cloth stage gives it, along the draped mantle's back) or a default line."""
    top = hood_pt(0.7, 0.0)
    ctrl = ctrl or [top + Vector((0, -0.08, -0.05)), top + Vector((0, 0.25, -0.2)), Vector((0.02, 0.62, 5.25)),
            Vector((0.05, 1.0, 4.55)), Vector((0.0, 1.28, 3.8)), Vector((-0.06, 1.42, 3.05)), Vector((-0.04, 1.52, 2.4))]
    path = smooth_path(ctrl, 30)
    rr = []
    for i in range(30):
        t = i / 29
        w = 0.17 * (1 - t) ** 0.6 + 0.045
        rr.append((w, w * 0.3))
    v, f, u, m = tube(path, rr, 10, up_hint=Vector((1, 0, 0)), cap0=False, cap1=False)
    return mk("SH_Liripipe", v, f, u, coll=coll), path


# -------------------------------------------------------------------------------------------------------------- crown

BAND_S = 0.07          # where on the cowl the crown's iron band sits (just behind the rolled rim)
BAND_A = 1.45          # it runs temple to temple over the top (a in -BAND_A..BAND_A)


def crown_band_low(coll):
    """A diadem of blackened iron round the cowl's opening, temple to temple: a flat strap with a raised spine,
    hugging the cloth just behind the rolled rim."""
    S = 48
    prof = [(-0.04, 0.0), (-0.042, 0.012), (-0.02, 0.02), (0.0, 0.03), (0.02, 0.02), (0.042, 0.012), (0.04, 0.0)]
    verts, faces, uvs = [], [], []
    for k in range(S):
        a = -BAND_A + 2 * BAND_A * k / (S - 1)
        p, n, ts, ta = hood_frame(BAND_S, a)
        for (w, h) in prof:
            verts.append(p + ts * w + n * (h + 0.012))
    m = len(prof)
    for k in range(S - 1):
        for j in range(m):
            j1 = (j + 1) % m
            faces.append((k * m + j, (k + 1) * m + j, (k + 1) * m + j1, k * m + j1))
            uvs.append(((k / S, j / m), ((k + 1) / S, j / m), ((k + 1) / S, (j + 1) / m), (k / S, (j + 1) / m)))
    for k, rng_ in ((0, range(m)), (S - 1, range(m))):
        faces.append(tuple(k * m + j for j in (rng_ if k == 0 else reversed(rng_))))
        uvs.append([(0.5, 0.5)] * m)
    return mk("SH_CrownIron", verts, faces, uvs, coll=coll)


TINES = [  # band angle, length, fork (0 none / where), broken
    (0.0, 0.92, 0.0, False), (0.3, 0.74, 0.5, False), (-0.3, 0.72, 0.0, True), (0.6, 0.62, 0.0, False),
    (-0.6, 0.64, 0.55, False), (0.9, 0.5, 0.0, True), (-0.9, 0.52, 0.0, False), (1.22, 0.36, 0.0, False),
    (-1.22, 0.34, 0.0, True),
]


def crown_tines_low(coll):
    """Bone tines rising from the band, fanned like a radiant crown and swept back over the cowl; a knuckled boss of
    bone fused over the iron at each root; some forked, some snapped."""
    parts = []
    for (a, L, fork, broken) in TINES:
        p, n, ts, ta = hood_frame(BAND_S, a)
        base = p + n * 0.03
        d0 = (n + Vector((0, 0, 0.25)) - ts * 0.2).normalized()
        back = Vector((0, 1.0, 0.45)).normalized()
        p1 = base + d0 * L * 0.32
        p2 = p1 + (d0 * 0.7 + back * 0.5).normalized() * L * 0.36
        p3 = p2 + (d0 * 0.35 + back).normalized() * L * 0.32
        ctrl = [base - d0 * 0.03, base, p1, p2, p3]
        if broken:
            ctrl = ctrl[:3] + [p1.lerp(p2, 0.6)]
        path = smooth_path(ctrl, 14)
        r0 = 0.03 + 0.03 * L
        rr = [r0 * (1 - 0.86 * t ** 0.85) + (0.01 if broken else 0.002) for t in np.linspace(0, 1, 14)]
        tip = None if broken else path[-1] + (path[-1] - path[-2]).normalized() * 0.035
        parts.append(tube(path, rr, 8, cap0=True, cap1=True, tip1=tip))
        if fork > 0:
            k = int(fork * 13)
            q = path[k]
            d = ((path[k + 1] - path[k]).normalized() + ta * (0.9 if a >= 0 else -0.9)).normalized()
            fp = smooth_path([q, q + d * 0.12 + n * 0.04, q + d * 0.24 + n * 0.12 + back * 0.05], 7)
            parts.append(tube(fp, [rr[k] * 0.7 * (1 - 0.85 * t) + 0.002 for t in np.linspace(0, 1, 7)], 6,
                              cap0=True, cap1=True, tip1=fp[-1] + d * 0.025))
        boss = [base - n * 0.03 - ts * 0.04, base + n * 0.0, base + n * 0.035 + ts * 0.02]
        parts.append(tube(smooth_path(boss, 5), [r0 * 1.1, r0 * 1.45, r0 * 1.4, r0 * 1.25, r0 * 0.95], 8, cap0=True, cap1=True))
    V, F_, U, P, X = merge([(v, f, u, []) for v, f, u, m in parts])
    return mk("SH_CrownBone", V, F_, U, coll=coll)


def crown_rivets(coll):
    bm = bmesh.new()
    for k in range(17):
        a = -BAND_A + 2 * BAND_A * (k + 0.5) / 17
        p, n, ts, ta = hood_frame(BAND_S, a)
        for w in (-0.028, 0.028):
            r = bmesh.ops.create_uvsphere(bm, u_segments=6, v_segments=4, radius=0.0085)
            bmesh.ops.translate(bm, verts=r["verts"], vec=p + ts * w + n * 0.03)
    o = bpy.data.objects.get("SH_CrownRivets")
    if o:
        bpy.data.objects.remove(o, do_unlink=True)
    me = bpy.data.meshes.new("SH_CrownRivets")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("SH_CrownRivets", me)
    coll.objects.link(o)
    for p in me.polygons:
        p.use_smooth = True
    return o


def carve_iron(hi):
    P, N = co_nrm(hi)
    D = 0.0012 * nz(P, 30, 11.0) - 0.0018 * np.clip(nz(P, 55, 12.0) - 0.3, 0, None) * 3     # hammered, pitted
    D += 0.0006 * nz(P, 160, 13.0)
    displace(hi, D, N)


def carve_tines(hi):
    """Bone: growth rings round each tine, a fluted twist, pits, a crack seam (emission) up some of them."""
    P, N = co_nrm(hi)
    D = np.zeros(len(P))
    z = P[:, 2]
    ang = np.arctan2(P[:, 0] - HOOD_C.x, -(P[:, 1] - HOOD_C.y))
    D += 0.0012 * np.sin(z * 2 * math.pi / 0.03 + nz(P, 14, 21.0) * 2.0)
    D += 0.001 * np.sin(ang * 70 + z * 30)
    D += 0.0015 * nz(P, 50, 22.0)
    D -= 0.0015 * np.clip(nz(P, 35, 23.0) - 0.5, 0, None) * 4
    crack = 0.6 * np.exp(-((nz(P * np.array((1, 1, 0.25)), 18, 24.0)) / 0.012) ** 2) * smoothstep(5.95, 6.1, z)
    D -= 0.004 * crack
    displace(hi, D, N)
    set_color(hi, "crack", np.stack([crack] * 3, axis=1))

# --------------------------------------------------------------------------------------------------------------- eyes


def eyes(J, coll):
    bm = bmesh.new()
    for s in ("Left", "Right"):
        c = J[s + "Eye"][0]
        r = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.04)
        bmesh.ops.scale(bm, vec=(1.4, 0.6, 0.75), verts=r["verts"])
        bmesh.ops.translate(bm, verts=r["verts"], vec=c)
    o = bpy.data.objects.get("SH_Eyes")
    if o:
        bpy.data.objects.remove(o, do_unlink=True)
    me = bpy.data.meshes.new("SH_Eyes")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("SH_Eyes", me)
    coll.objects.link(o)
    for p in me.polygons:
        p.use_smooth = True
    return o

# ------------------------------------------------------------------------------------------------------------- shards


HALO_C = Vector((0.0, 0.32, 5.45))
HALO_R = 1.28
HALO_N = 13


def shard_specs():
    rng = np.random.default_rng(SEED + 11)
    out = []
    for i in range(HALO_N):
        a = 2 * math.pi * i / HALO_N + rng.normal(0, 0.06)
        glass = i % 3 != 1
        L = (0.72 if glass else 0.55) * (0.75 + 0.5 * rng.random())
        r = HALO_R * (0.96 + 0.1 * rng.random())
        tilt = rng.normal(0, 0.25)
        out.append((a, glass, L, r, tilt, int(rng.integers(0, 1 << 30))))
    return out


def shard_mesh(glass, L, seed):
    """One shard in its own frame (+Z along it, centred): obsidian glass (a sharp hull of facets) or a bone splinter."""
    rng = np.random.default_rng(seed)
    bm = bmesh.new()
    pts = []
    if glass:
        for k in range(16):
            t = rng.random()
            z = (t - 0.35) * L
            w = 0.15 * L * (1 - abs(t - 0.35) / 0.65) ** 0.8 + 0.006
            a = rng.random() * 2 * math.pi
            pts.append(Vector((math.cos(a) * w, math.sin(a) * w * 0.55, z)))
        pts += [Vector((0, 0, 0.65 * L)), Vector((0.01, 0, -0.35 * L))]
    else:
        n = 9
        for i in range(n):
            t = i / (n - 1)
            z = (t - 0.45) * L
            w = 0.08 * L * (1.0 - 0.75 * t) + 0.006
            for k in range(6):
                a = 2 * math.pi * k / 6 + rng.normal(0, 0.2)
                ww = w * (0.75 + 0.5 * rng.random())
                pts.append(Vector((math.cos(a) * ww, math.sin(a) * ww * 0.8, z + rng.normal(0, 0.008))))
        pts.append(Vector((0.004, 0, 0.58 * L)))
    for p in pts:
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    return bm


def shards(coll):
    """Separate shard objects (SH_Shard_<i>) parented to the SH_Halo empty: the game turns and flings each one."""
    old = bpy.data.objects.get("SH_Halo")
    if old:
        for c in list(old.children):
            bpy.data.objects.remove(c, do_unlink=True)
        bpy.data.objects.remove(old, do_unlink=True)
    halo = bpy.data.objects.new("SH_Halo", None)
    coll.objects.link(halo)
    halo.location = HALO_C
    out = []
    for i, (a, glass, L, r, tilt, seed) in enumerate(shard_specs()):
        bm = shard_mesh(glass, L, seed)
        me = bpy.data.meshes.new("SH_Shard_%d" % i)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("SH_Shard_%d" % i, me)
        coll.objects.link(o)
        o.parent = halo
        # the ring stands in the xz plane (facing the front), each shard points out from the centre
        o.location = Vector((math.sin(a) * r, 0.0, math.cos(a) * r))
        o.rotation_mode = "XYZ"
        o.rotation_euler = (0.0, a, 0.0)
        o.rotation_euler.rotate(Matrix.Rotation(tilt, 3, Vector((math.sin(a), 0, math.cos(a)))))
        o["glass"] = glass
        for p in me.polygons:
            p.use_smooth = not glass
        out.append(o)
    return halo, out
