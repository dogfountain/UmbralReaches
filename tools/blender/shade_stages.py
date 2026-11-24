"""Stages after `forms` for tools/blender/shade_aaa.py (cloth, game, bakes, anim, export, review)."""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise

import shade_aaa as A
import shade_forms as F

# ------------------------------------------------------------------------------------------------------------- cloth


def _proxy():
    """The body the cloth drapes on (never rendered, never exported): torso along the spine, shoulders, the upper arms,
    and a ghost bell under the robe (its body is smoke: the bell holds the robe's flare)."""
    c = A.coll("SH_Proxy")
    c.hide_render = True
    J = F.joints()
    parts = []
    sp = [Vector((0, 0.08, 3.3)), J["Hips"][1], J["Spine"][1], J["Chest"][1], J["UpperChest"][1] + Vector((0, 0, -0.05)), J["Neck"][1]]
    parts.append(F.tube(F.smooth_path(sp, 12), [(0.36, 0.3), (0.38, 0.31), (0.41, 0.33), (0.47, 0.35), (0.54, 0.37), (0.6, 0.38),
                                                 (0.62, 0.38), (0.6, 0.37), (0.5, 0.34), (0.38, 0.3), (0.26, 0.24), (0.2, 0.2)], 16,
                        up_hint=Vector((1, 0, 0))))
    for s in ("Left", "Right"):
        a, b = J[s + "UpperArm"]
        parts.append(F.tube(F.smooth_path([J[s + "Shoulder"][0], a, a.lerp(b, 0.5), b], 8), [0.14, 0.17, 0.17, 0.15, 0.14, 0.13, 0.12, 0.12], 10))
    bell = [Vector((0, 0.05, 3.6)), Vector((0, 0.08, 3.0)), Vector((0, 0.12, 2.2)), Vector((0, 0.16, 1.5))]
    parts.append(F.tube(F.smooth_path(bell, 10), [(0.4 + 0.65 * t ** 0.9, 0.34 + 0.55 * t ** 0.9) for t in np.linspace(0, 1, 10)], 20,
                        up_hint=Vector((1, 0, 0))))
    V, Fc, U, P, X = F.merge([(v, f, u, []) for v, f, u, m in parts])
    o = F.mk("PX_Body", V, Fc, U, coll=c)
    o.hide_render = True
    m = o.modifiers.new("collide", "COLLISION")
    o.collision.thickness_outer = 0.02
    o.collision.cloth_friction = 6
    return o


def _garment(name, rings, segs, theta0, theta1, closed, pleats=0, pleat_amp=0.0, seed=0.0):
    """A cloth sheet around the body: rings[i] = (z, rx, ry, cy) from the pinned top to the hem (each ring may give a
    per-angle hem z by a callable z(theta)). theta 0 = front (-Y), positive toward the left (+x).
    Vertex attributes: gt (0 top .. 1 hem), ga (the angle 0..1 over the sheet)."""
    nr = len(rings)
    ns = segs if closed else segs + 1
    verts, faces, uvs, gt, ga = [], [], [], [], []
    for i, (z, rx, ry, cy) in enumerate(rings):
        t = i / (nr - 1)
        th0 = theta0(t) if callable(theta0) else theta0
        th1 = theta1(t) if callable(theta1) else theta1
        for k in range(ns):
            u = k / segs
            th = th0 + (th1 - th0) * u
            zz = z(th) if callable(z) else z
            pl = 1.0 + pleat_amp * t * math.sin(pleats * th + 0.7 * noise.noise(Vector((th, t * 3, seed))))
            verts.append(Vector((math.sin(th) * rx * pl, cy - math.cos(th) * ry * pl, zz)))
            gt.append(t)
            ga.append(u)
    for i in range(nr - 1):
        for k in range(segs):
            k1 = (k + 1) % ns
            faces.append((i * ns + k, i * ns + k1, (i + 1) * ns + k1, (i + 1) * ns + k))
            uvs.append(((k / segs, 1 - i / (nr - 1)), ((k + 1) / segs, 1 - i / (nr - 1)), ((k + 1) / segs, 1 - (i + 1) / (nr - 1)),
                        (k / segs, 1 - (i + 1) / (nr - 1))))
    o = F.mk(name, verts, faces, uvs, smooth=True, coll=A.coll("SH_Low"))
    me = o.data
    for nm, arr in (("gt", gt), ("ga", ga)):
        at = me.attributes.new(nm, "FLOAT", "POINT")
        at.data.foreach_set("value", np.array(arr, np.float32))
    pin = o.vertex_groups.new(name="pin")
    pin.add([i for i, t in enumerate(gt) if t < 1.5 / (nr - 1)], 1.0, "REPLACE")
    return o


def _sim(o, frames=90, mass=0.5, tension=15.0, bending=1.5, air=1.5, self_col=False, collide=True):
    scn = bpy.context.scene
    cl = o.modifiers.new("cloth", "CLOTH")
    s = cl.settings
    s.quality = 8
    s.mass = mass
    s.tension_stiffness = tension
    s.compression_stiffness = tension
    s.shear_stiffness = tension * 0.5
    s.bending_stiffness = bending
    s.air_damping = air
    s.vertex_group_mass = "pin"
    cl.collision_settings.use_collision = collide
    cl.collision_settings.distance_min = 0.012
    cl.collision_settings.use_self_collision = self_col
    cl.collision_settings.self_distance_min = 0.008
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = frames
    for f in range(1, frames + 1):
        scn.frame_set(f)
    F.apply_mod(o, cl)
    scn.frame_set(1)
    o.vertex_groups.clear()


def _attr(o, nm):
    a = o.data.attributes[nm]
    v = np.empty(len(a.data), np.float32)
    a.data.foreach_get("value", v)
    return v


def _tear(o, tails=0, tail_from=0.65, hem=0.94, holes=0.0, seed=0.0, edge_tails=False):
    """Tear the sheet: a ragged hem (noise), cuts between hanging tails over the bottom, moth holes."""
    gt = _attr(o, "gt")
    ga = _attr(o, "ga")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    kill = []
    for f in bm.faces:
        t = sum(gt[v.index] for v in f.verts) / len(f.verts)
        a = sum(ga[v.index] for v in f.verts) / len(f.verts)
        n1 = noise.noise(Vector((a * 23.0, t * 4.0, seed)))
        n2 = noise.noise(Vector((a * 61.0, t * 9.0, seed + 3.3)))
        if t > hem + 0.05 * n1 + 0.03 * n2:
            kill.append(f)
            continue
        if tails:
            ph = (a * tails + 0.18 * n1) % 1.0
            cut = tail_from + 0.12 * n2 + 0.08 * math.sin(a * 37.0 + seed)
            if t > cut and (ph < 0.11 + 0.05 * (t - cut) / (1 - cut + 1e-3)):
                kill.append(f)
                continue
        if holes > 0 and 0.25 < t < hem - 0.08 and noise.noise(Vector((a * 30.0, t * 12.0, seed + 7.7))) > 0.7 - 0.08 * holes:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def _ribbon(name, top, length, width, sway, seed):
    """A hanging prayer strip: a flat ribbon falling from `top`, slightly twisted and swayed."""
    n = 14
    pts = [top + Vector((sway[0] * (t ** 1.6), sway[1] * (t ** 1.6) + 0.05 * t, -length * t)) for t in np.linspace(0, 1, n)]
    verts, faces, uvs, gt = [], [], [], []
    for i, p in enumerate(pts):
        t = i / (n - 1)
        tw = 0.6 * math.sin(t * 3.0 + seed)
        side = Vector((math.cos(tw), math.sin(tw) * 0.4, 0)).normalized()
        w = width * (1 - 0.25 * t)
        verts += [p - side * w * 0.5, p + side * w * 0.5]
        gt += [t, t]
    for i in range(n - 1):
        a = i * 2
        faces.append((a, a + 1, a + 3, a + 2))
        uvs.append(((0, 1 - i / (n - 1)), (1, 1 - i / (n - 1)), (1, 1 - (i + 1) / (n - 1)), (0, 1 - (i + 1) / (n - 1))))
    o = F.mk(name, verts, faces, uvs, coll=A.coll("SH_Low"))
    at = o.data.attributes.new("gt", "FLOAT", "POINT")
    at.data.foreach_set("value", np.array(gt, np.float32))
    at = o.data.attributes.new("ga", "FLOAT", "POINT")
    at.data.foreach_set("value", np.array([0.0, 1.0] * (len(gt) // 2), np.float32))      # across the strip (its script)
    return o, pts


MANTLE_TOP = 4.98


def _mantle_hem(th):
    """Mantle hem height by angle: the front edges short, the back trailing nearly to the ground."""
    a = abs(math.atan2(math.sin(th), math.cos(th)))
    return 1.6 - 1.15 * (a / math.pi) ** 1.2


def build_cloth():
    J = F.joints()
    _proxy()
    hood = bpy.data.objects["SH_Hood"]
    hc = hood.modifiers.new("collide", "COLLISION")
    hood.collision.thickness_outer = 0.02
    # the robe: from under the chest to the hem, pleated, flared over the ghost bell
    zs = np.linspace(4.5, 1.05, 46)
    rings = []
    for z in zs:
        t = (4.5 - z) / 3.45
        r = 0.47 + 0.95 * t ** 1.1
        rings.append((float(z), r, r * 0.86, 0.02 + 0.16 * t))
    robe = _garment("SH_Robe", rings, 84, -math.pi, math.pi, True, pleats=16, pleat_amp=0.06, seed=1.0)
    _sim(robe, frames=70, mass=0.45, tension=14, bending=1.2)
    _tear(robe, tails=0, hem=1.2, holes=0.0, seed=2.0)
    rc = robe.modifiers.new("collide", "COLLISION")
    robe.collision.thickness_outer = 0.015
    # the mantle: a great cloak over the shoulders, swept back from them so the arms hang free in front of it; it
    # hangs to tails behind. The sheet runs from the left front edge round the back to the right front edge.
    rings = []
    for t in np.linspace(0.0, 1.0, 50):
        r = 0.55 + 0.7 * min(t / 0.14, 1.0) ** 0.7 + 0.5 * max(t - 0.14, 0.0)
        zf = (lambda tt: (lambda th: MANTLE_TOP + (_mantle_hem(th) - MANTLE_TOP) * tt))(float(t))
        rings.append((zf, r, r * 0.9, -0.12 + 0.24 * t))
    th0 = lambda t: 0.42 + 0.95 * F.F_s(0.04, 0.4, t)  # noqa: E731
    mantle = _garment("SH_Mantle", rings, 84, th0, lambda t: 2 * math.pi - th0(t), False, pleats=11, pleat_amp=0.05, seed=4.0)
    _sim(mantle, frames=90, mass=0.6, tension=16, bending=2.2, air=1.2)
    _tear(mantle, tails=0, hem=1.2, holes=0.0, seed=5.0)
    mc = mantle.modifiers.new("collide", "COLLISION")
    mantle.collision.thickness_outer = 0.015
    # the stole: a short ceremonial capelet over the shoulders (hides where the arms come out), scalloped and torn
    rings = []
    for t in np.linspace(0, 1, 18):
        r = 0.5 + 0.72 * min(t / 0.3, 1.0) ** 0.6 + 0.1 * max(t - 0.3, 0)
        rings.append((5.06 - 0.86 * t, r, r * 0.92, -0.16 + 0.1 * t))
    stole = _garment("SH_Stole", rings, 72, 0.16, 2 * math.pi - 0.16, False, pleats=8, pleat_amp=0.04, seed=6.0)
    _sim(stole, frames=70, mass=0.35, tension=14, bending=1.6, air=1.5)
    _tear(stole, tails=0, hem=1.2, holes=0.0, seed=7.0)
    for o in (robe, mantle, hood):
        for m in list(o.modifiers):
            if m.type == "COLLISION":
                o.modifiers.remove(m)
    # prayer strips from the stole's front edge
    strips = []
    for i, (th, L) in enumerate(((0.32, 1.7), (0.55, 1.3), (0.85, 1.55), (-0.3, 1.45), (-0.6, 1.8), (-0.9, 1.2))):
        top = Vector((math.sin(th) * 1.0, -0.12 - math.cos(th) * 0.92, 4.3))
        o, pts = _ribbon("SH_Strip_%d" % i, top, L, 0.1, (0.05 * math.sin(i * 2.1), 0.04), float(i))
        strips.append((o, pts))
    return robe, mantle, stole, strips


# ---------------------------------------------------------------------------------------------------- chains, weights


def _surface_line(o, th, ts):
    """Points on cloth object `o` along the meridian at angle th (0 front) at hem parameters ts (from gt)."""
    P, _ = F.co_nrm(o)
    gt = _attr(o, "gt")
    ang = np.arctan2(P[:, 0], -(P[:, 1] - 0.05))
    out = []
    for t in ts:
        d = np.abs(np.angle(np.exp(1j * (ang - th)))) * 3.0 + np.abs(gt - t) * 4.0
        idx = np.argsort(d)[:6]
        p = P[idx].mean(axis=0)
        # pull the bone just inside the cloth
        c = np.array((0.0, 0.05, p[2]))
        r = p - c
        r[2] = 0
        nr = np.linalg.norm(r)
        p = p - (r / max(nr, 1e-6)) * 0.05
        out.append(Vector(p))
    return out


def add_chains(arm, robe, mantle, strips, lpath):
    """Cloth_<family>_<k>_<seg> bones (core/anim/cloth_springs.gd simulates them): the mantle (10 chains of 4), the
    robe (6 of 3), the hood tail (1 of 4), the prayer strips (one of 2 each)."""
    chains = {}
    mth = [x for x in (1.45, 1.8, 2.15, 2.5, 2.85, -2.85, -2.5, -2.15, -1.8, -1.45)]
    chains["mantle"] = [(_surface_line(mantle, th, [0.2, 0.42, 0.62, 0.8, 0.97]), "Chest") for th in mth]
    rth = [math.pi * x for x in (0.0, 0.33, 0.66, 1.0, -0.66, -0.33)]
    chains["shroud"] = [(_surface_line(robe, th, [0.18, 0.45, 0.7, 0.92]), "Hips") for th in rth]
    lp = [lpath[i] for i in (4, 10, 16, 22, 29)]
    chains["liripipe"] = [(lp, "Head")]
    chains["strip"] = [([pts[2], pts[7], pts[13]], "UpperChest") for o, pts in strips]
    bpy.context.view_layer.objects.active = arm
    for x in bpy.context.selected_objects:
        x.select_set(False)
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for b in [b for b in eb if b.name.startswith("Cloth_")]:
        eb.remove(b)
    names = {}
    for fam, lst in chains.items():
        names[fam] = []
        for k, (pts, parent) in enumerate(lst):
            row = []
            prev = eb[parent]
            for j in range(len(pts) - 1):
                b = eb.new("Cloth_%s_%d_%d" % (fam, k, j))
                b.head, b.tail = pts[j], pts[j + 1]
                b.parent = prev
                b.use_connect = j > 0
                b.align_roll(Vector((0, -1, 0)))
                prev = b
                row.append(b.name)
            names[fam].append(row)
    bpy.ops.object.mode_set(mode="OBJECT")
    return chains, names


def _bone_seg(arm, nm):
    b = arm.data.bones[nm]
    return np.array(b.head_local), np.array(b.tail_local)


def cloth_weights(o, arm, rows, top_bones, top_until, ang_of=None):
    """Weights for a cloth sheet: above `top_until` (gt) the torso bones (top_bones: [(bone, weight fn of P)]); below, a
    blend across the two chains nearest in angle and along each chain's segments by height; smooth in between."""
    P, _ = F.co_nrm(o)
    gt = _attr(o, "gt")
    n = len(P)
    W = {}
    # chain angles and per-chain segment weights
    ang = np.arctan2(P[:, 0], -(P[:, 1] - 0.05)) if ang_of is None else ang_of(P)
    cang = []
    for row in rows:
        h, t = _bone_seg(arm, row[0])
        cang.append(math.atan2(h[0], -(h[1] - 0.05)))
    cang = np.array(cang)
    # angular weights: inverse-distance over the two nearest chains
    dA = np.abs(np.angle(np.exp(1j * (ang[:, None] - cang[None, :]))))
    order = np.argsort(dA, axis=1)
    w_ang = np.zeros((n, len(rows)))
    i0, i1 = order[:, 0], order[:, 1]
    d0 = dA[np.arange(n), i0]
    d1 = dA[np.arange(n), i1]
    k = d0 / np.maximum(d0 + d1, 1e-6)
    w_ang[np.arange(n), i0] = 1 - k
    w_ang[np.arange(n), i1] += k
    # along the chain: project the height onto its segments
    below = F.smoothstep(top_until - 0.06, top_until + 0.06, gt)
    for ci, row in enumerate(rows):
        segs = [_bone_seg(arm, nm) for nm in row]
        zs = [s[0][2] for s in segs] + [segs[-1][1][2]]
        for j, nm in enumerate(row):
            za, zb = zs[j], zs[j + 1]
            # a tent over the segment's middle so the weight slides from one segment to the next
            mid = (za + zb) / 2
            half = max(abs(za - zb), 0.05)
            wseg = np.clip(1 - np.abs(P[:, 2] - mid) / half, 0, 1)
            if j == 0:
                wseg = np.where(P[:, 2] > mid, 1.0, wseg)
            if j == len(row) - 1:
                wseg = np.where(P[:, 2] < mid, 1.0, wseg)
            W[nm] = W.get(nm, np.zeros(n)) + wseg * w_ang[:, ci] * below
    # normalise the chain part to `below`
    tot = sum(W.values())
    for nm in W:
        W[nm] = W[nm] / np.maximum(tot, 1e-6) * below
    for bone, fn in top_bones:
        W[bone] = W.get(bone, np.zeros(n)) + fn(P) * (1 - below)
    F.groups(o, W)


def _torso_split(P):
    """Over the shoulders the cloth rides the shoulders a little; the rest rides the upper chest."""
    ax = np.abs(P[:, 0])
    return F.smoothstep(0.35, 0.8, ax) * F.smoothstep(4.3, 4.8, P[:, 2]) * 0.45


def stage_cloth(o):
    bpy.ops.wm.open_mainfile(filepath=A.BLEND)
    for nm in list(bpy.data.objects.keys()):
        if nm.startswith(("SH_Robe", "SH_Mantle", "SH_Stole", "SH_Strip", "PX_", "HI_Robe", "HI_Mantle", "HI_Stole", "HI_Strip")):
            bpy.data.objects.remove(bpy.data.objects[nm], do_unlink=True)
    arm = bpy.data.objects["UmbralHumanoid"]
    robe, mantle, stole, strips = build_cloth()
    # the hood's tail lies along the draped mantle's back, a hand's breadth off it
    back = _surface_line(mantle, math.pi, [0.04, 0.16, 0.3, 0.46, 0.62])
    back = [p + Vector((0.0, 0.14 + 0.04 * i, 0.0)) for i, p in enumerate(back)]
    top = F.hood_pt(0.7, 0.0)
    lp, lpath = F.liripipe_low(A.coll("SH_Low"), [top + Vector((0, -0.08, -0.05)), F.hood_pt(0.92, 0.0) + Vector((0, 0.06, 0))] + back)
    chains, names = add_chains(arm, robe, mantle, strips, lpath)
    sh = lambda P: F.smoothstep(0.35, 0.8, np.abs(P[:, 0])) * 0.4  # noqa: E731
    cloth_weights(mantle, arm, names["mantle"], [("UpperChest", lambda P: 1 - _torso_split(P) - 0.0),
                                                 ("LeftShoulder", lambda P: _torso_split(P) * (P[:, 0] > 0)),
                                                 ("RightShoulder", lambda P: _torso_split(P) * (P[:, 0] <= 0))], 0.16)
    cloth_weights(robe, arm, names["shroud"], [("Chest", lambda P: F.smoothstep(4.0, 4.4, P[:, 2])),
                                              ("Spine", lambda P: 1 - F.smoothstep(4.0, 4.4, P[:, 2]))], 0.12)
    # the stole rides the chest and shoulders (no chains of its own: it is short and stiff with embroidery)
    P, _ = F.co_nrm(stole)
    ts = _torso_split(P) * 1.6
    F.groups(stole, {"UpperChest": 1 - ts, "LeftShoulder": ts * (P[:, 0] > 0), "RightShoulder": ts * (P[:, 0] <= 0)})
    # strips and the hood's tail: along their own chains
    for (so, pts), row in zip(strips, names["strip"]):
        Ps, _ = F.co_nrm(so)
        segs = [_bone_seg(arm, nm) for nm in row]
        W = {"UpperChest": np.zeros(len(Ps))}
        top = segs[0][0][2]
        W["UpperChest"] = F.smoothstep(top - 0.12, top + 0.02, Ps[:, 2])
        rest = 1 - W["UpperChest"]
        z0, z1 = segs[0][1][2], segs[1][1][2]
        k = F.smoothstep(z0 + 0.15, z0 - 0.15, Ps[:, 2])
        W[row[0]] = rest * (1 - k)
        W[row[1]] = rest * k
        F.groups(so, W)
    Pl, _ = F.co_nrm(lp)
    rowl = names["liripipe"][0]
    W = {"Head": np.zeros(len(Pl))}
    segs = [_bone_seg(arm, nm) for nm in rowl]
    best = np.full(len(Pl), 1e9)
    idx = np.zeros(len(Pl), int)
    for j, (h, t) in enumerate(segs):
        d, _t = F.seg_dist(Pl, h, t)
        idx = np.where(d < best, j, idx)
        best = np.minimum(d, best)
    for j, nm in enumerate(rowl):
        W[nm] = (idx == j).astype(float)
    hz = segs[0][0][2]
    head = F.smoothstep(hz - 0.1, hz + 0.1, Pl[:, 2])
    for nm in rowl:
        W[nm] *= 1 - head
    W["Head"] = head
    # soften the steps along the tail by averaging over neighbours (a few passes on the mesh graph)
    F.groups(lp, W)
    _smooth_weights(lp, 4)
    for ob in (mantle, robe, stole, lp) + tuple(s for s, _ in strips):
        A.bind(ob, arm)
    for ob in (mantle, robe):
        _smooth_weights(ob, 2)
    # the highs
    hi = A.coll("SH_High")
    for ob, lv, fold in ((robe, 1, 1.0), (mantle, 1, 1.2), (stole, 2, 0.6), (lp, 2, 0.8)) + tuple((s, 2, 0.4) for s, _ in strips):
        h = F.high_from(ob, "HI_" + ob.name[3:], lv, hi)
        F.carve_cloth(h, float(sum(map(ord, ob.name)) % 97), 1.0, fold)
    A.preview_materials()
    bpy.ops.wm.save_as_mainfile(filepath=A.BLEND)
    print("SHADE cloth verts: robe %d mantle %d stole %d" % (len(robe.data.vertices), len(mantle.data.vertices), len(stole.data.vertices)))


def _smooth_weights(o, passes):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.5, repeat=passes)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")
