"""The Quiller (core/enemy/quiller.gd): one of the Ossuary dead that throws its own ribs: an ash-dark husk starved to the
bone, a skull's face with cold blue sockets. Its build is its old recipe's (aaa_chars/quiller.py); a burial shroud's cowl
and torn yoke, a ragged loincloth, and from its old model the bone pauldron and the bracer on the left arm, the quiver of
ribs on its strap, the wraps, and the drawn rib in the right fist (Prop_hand_r). Its skin is drawn to the bone: the
skull's sockets, nose and teeth on its face, the ribs and the arch under them, the spine's knobs, knees and shins.
quiller.gd finds its skull (the weak point) between the LeftEye and RightEye bones: gear() sets them."""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "aaa_chars"))   # (the old recipe imports its neighbour, robed)
from aaa_foes import _robed as R  # noqa: E402

SHROUD = (0.3, 0.28, 0.24)
BONE = np.array((0.5, 0.46, 0.38), np.float32)
LUM = np.array((0.2126, 0.7152, 0.0722), np.float32)
MOUTH = 0.045        # the lips' line over the chin's underside, metres (R.face)
SPEC = {
    "skin": "old_asian_male", "flesh": (0.2, 0.185, 0.175), "bruise": (0.11, 0.1, 0.12), "glow": (0.6, 0.8, 1.0), "eyes": 0.35,
    "body": 0.36, "claws": 0.03, "props": ("G_Pauldron", "G_Bracer", "G_Quiver", "G_Quills", "G_Strap", "G_Rib", "G_Wraps"),
    "prop_ref": "Hips", "clear": ("G_Loin",), "hood": (0.5, 0.7),
    "pieces": [("Hood", "donitz_monk_robe_hood", 0.3, SHROUD, "head", None),
               ("Mantle", "donitz_monk_robe", 0.32, SHROUD, "", ("spine_03", 0.1)),
               ("Loin", "toigo_long_full_skirt", 0.45, (0.27, 0.25, 0.21), "skirt hide", ("calf_l", 0.22))],
}


def _seg(q, a, b):
    """Each point's distance to a segment, and how far along it (0..1)."""
    a, b = np.array(a, np.float32), np.array(b, np.float32)
    ab = b - a
    t = np.clip(((q - a) @ ab) / (ab @ ab), 0.0, 1.0)
    return np.linalg.norm(q - (a + t[:, None] * ab), axis=1), t


def skin(c):
    p, P, smooth, noise3 = c["p"], c["P"], c["smooth"], c["noise3"]
    col, hh, ao, glow = c["col"], c["height"], c["ao"], c["glow"]
    c["rough"] += 0.14                                       # dried out, not wet
    x, y, z = p[:, 0], p[:, 1], p[:, 2]

    # the skull's face: bone through the skin, the sockets black and lit cold, the nose a hole, the teeth bare
    el, er = np.array(P["lid_l"], np.float32), np.array(P["lid_r"], np.float32)
    mid = (el + er) * 0.5
    i = np.nonzero((z > P["neck_01"].z + 0.02) & (y < mid[1] + 0.05))[0]
    q = p[i]
    qx, qz = q[:, 0], q[:, 2]
    k = 0.55 * (1.0 - smooth(0.065, 0.105, np.linalg.norm(q - (mid + np.array((0.0, 0.02, -0.045), np.float32)), axis=1)))
    lum = col[i] @ LUM
    ref = float(np.percentile(lum[k > 0.3], 70))
    cl = col[i] * (1.0 - k[:, None]) + BONE * (np.clip(lum / ref, 0.25, 1.5) * k)[:, None]
    h = hh[i]
    de = np.minimum(np.linalg.norm(q - el, axis=1), np.linalg.norm(q - er, axis=1))
    s = 1.0 - smooth(0.019, 0.031, de)
    cl *= (1.0 - 0.93 * s)[:, None]
    h -= 0.5 * s
    ao[i] *= 1.0 - 0.6 * s
    glow[i] += 0.3 * np.exp(-(de / 0.017) ** 2)
    f = R.face(c)
    tip = f["tip"]
    up = (qz - (tip[2] - 0.012)) / 0.036                     # 0 at the nose's base, 1 where the bone's hole closes
    w = 0.0135 * (1.0 - np.clip(up, 0.0, 1.0) ** 1.5)
    s = (1.0 - smooth(0.75, 1.0, np.abs(qx) / np.maximum(w, 1e-4))) * (up > 0.0) * (up < 1.0) * (q[:, 1] < tip[1] + 0.03)
    s *= 1.0 - (np.abs(qx) < 0.0016) * (up < 0.22)           # the septum's stub
    cl *= (1.0 - 0.93 * s)[:, None]
    h -= 0.45 * s
    dz = qz - (f["chin"] + MOUTH)
    half = 0.0125 * np.sqrt(np.clip(1.0 - (qx / 0.034) ** 2, 0.0, 1.0))
    gap = np.abs((qx / 0.0072 + 0.5) % 1.0 - 0.5)            # 0 between two teeth
    tooth = (np.abs(dz) < half * (0.72 + 0.28 * smooth(0.0, 0.3, gap))) & (gap > 0.09) & (np.abs(dz) > 0.0011)
    gum = (np.abs(dz) < half * 1.3 + 0.002) & (np.abs(qx) < 0.037) & ~tooth
    cl = cl * (1.0 - 0.8 * gum[:, None])
    cl = np.where(tooth[:, None], np.array((0.6, 0.56, 0.45), np.float32) * (0.72 + 0.28 * noise3(q, 300.0, 2.0))[:, None], cl)
    h += 0.25 * tooth - 0.25 * gum
    d2 = np.hypot(np.abs(qx) - 0.045, dz - 0.02)             # the cheeks fallen in
    s = (1.0 - smooth(0.008, 0.03, d2)) * (q[:, 1] < mid[1] + 0.03)
    cl *= (1.0 - 0.5 * s)[:, None]
    h -= 0.2 * s
    col[i], hh[i] = cl, h

    # the ribs: each wraps the trunk, higher at the back, down to the arch under the breastbone; the belly hollow under it
    pel, s2, s3 = P["pelvis"].z, P["spine_02"].z, P["spine_03"].z
    arm = np.minimum(_seg(p, P["upperarm_l"], P["lowerarm_l"])[0], _seg(p, P["upperarm_r"], P["lowerarm_r"])[0])
    i = np.nonzero((z > pel) & (z < s3 + 0.22) & (np.abs(x) < 0.22) & (arm > 0.065))[0]
    q = p[i]
    qx, qz = q[:, 0], q[:, 2]
    yc = float(np.median(q[:, 1]))
    psi = np.arctan2(np.abs(qx), -(q[:, 1] - yc))            # 0 at the breastbone, pi at the spine
    line = 0.06 * (1.0 - smooth(0.0, 1.0, psi)) + 0.1 * smooth(1.0, np.pi, psi)   # a rib's run: down from the breastbone to the flank, up to the spine
    k = (qz - line + 0.012 * (c["fbm"](q, 6.0, 71.0, 2) - 0.5)) / 0.033
    ridge = np.clip(0.25 + np.cos(2.0 * np.pi * k), 0.0, 1.0)                      # the ribs, the flesh sunk flat between
    each = 0.62 + 0.38 * (np.sin(np.floor(k + 0.5) * 12.9898) * 43758.5453 % 1.0)  # no two stand out alike
    zx, zf, zt = s3 + 0.06, s3 - 0.03, s3 + 0.2
    zm = zx - (zx - zf) * smooth(0.0, 1.1, psi)              # the arch: the lowest rib's line
    on = smooth(zm - 0.002, zm + 0.015, qz) * (1.0 - smooth(zt - 0.03, zt, qz)) * each
    on *= (0.45 + 0.55 * smooth(0.2, 0.9, psi)) * (1.0 - 0.7 * smooth(2.6, 3.0, psi))
    on *= 1.0 - (psi < 0.8) * (1.0 - smooth(0.012, 0.03, np.abs(qx)))             # the breastbone bare of them
    front = 1.0 - smooth(1.0, 1.4, psi)
    edge = np.exp(-((qz - zm) / 0.007) ** 2) * front
    hollow = smooth(zm - 0.13, zm - 0.01, qz) * (qz < zm) * front
    bone = np.exp(-(qx / 0.012) ** 2) * smooth(zx, zx + 0.02, qz) * (1.0 - smooth(zt - 0.03, zt, qz)) * (psi < 0.5)
    hh[i] += 0.5 * on * (ridge - 0.3) + 0.3 * edge + 0.12 * bone
    col[i] *= ((1.0 + on * (0.75 * ridge - 0.28)) * (1.0 + 0.35 * edge + 0.15 * bone) * (1.0 - 0.42 * hollow))[:, None]
    ao[i] *= (1.0 - 0.35 * on * (1.0 - ridge)) * (1.0 - 0.3 * hollow)
    # the spine's knobs up the back
    i = np.nonzero((np.abs(x) < 0.03) & (y > yc) & (z > pel + 0.04) & (z < P["neck_01"].z - 0.03))[0]
    knob = np.exp(-(p[i][:, 0] / 0.009) ** 2) * (0.5 + 0.5 * np.cos(2.0 * np.pi * p[i][:, 2] / 0.034)) ** 3
    hh[i] += 0.3 * knob
    col[i] *= (1.0 + 0.25 * knob)[:, None]
    # the knees' caps and the shins' edges
    for sd in "lr":
        knee, foot = np.array(P["calf_" + sd], np.float32), np.array(P["foot_" + sd], np.float32)
        d, t = _seg(p, knee, foot)
        i = np.nonzero(d < 0.09)[0]
        q, d, t = p[i], d[i], t[i]
        line = knee + t[:, None] * (foot - knee)
        shin = np.exp(-((q[:, 0] - line[:, 0]) / 0.006) ** 2) * (q[:, 1] < line[:, 1] - 0.015) * smooth(0.06, 0.14, t) * (1.0 - smooth(0.8, 0.95, t))
        cap = (1.0 - smooth(0.02, 0.038, np.linalg.norm(q - (knee + np.array((0.0, -0.05, 0.005), np.float32)), axis=1)))
        hh[i] += 0.16 * shin + 0.2 * cap
        col[i] *= (1.0 + 0.3 * shin + 0.3 * cap)[:, None]


def fit(name, o, P):
    """The loincloth is a full skirt cut short: drawn in under the hips to hang as a wrap, never inside the thighs."""
    if name == "Mantle":
        R.one_sleeve(o)
    if name != "Loin":
        return
    hip, knee = P["thigh_l"], P["calf_l"]
    for v in o.data.vertices:
        t = min(1.0, max(0.0, (hip.z - v.co.z) / 0.3))
        dx, dy = v.co.x, v.co.y - hip.y
        r = math.hypot(dx, dy)
        if t <= 0.0 or r < 1e-5:
            continue
        s = min(1.0, (hip.z - v.co.z) / (hip.z - knee.z))
        a, b = hip.x + (knee.x - hip.x) * s + 0.1, 0.13       # both thighs and two fingers of air
        need = 1.0 / math.sqrt((dx / r / a) ** 2 + (dy / r / b) ** 2)
        rn = max(min(r, need), r * (1.0 - 0.4 * t * t * (3.0 - 2.0 * t)))
        v.co.x, v.co.y = dx * rn / r, hip.y + dy * rn / r


def cut(h, P):
    R.behind(h, P["lid_l"].y + 0.055, P["neck_01"].z - 0.02)


def sparse(h):
    R.thin(h, [(R.FACE, 0.5), (R.HANDS, 0.3), (R.FEET, 0.22), (None, 0.36)])


def _lace(o, gap=0.0012, keep=0.0):
    """The bracer's lace (a zigzag ribbon: faces 2 mm across, 1-2 cm long) stood 5-14 mm off the bracer as the old model was
    built, and under the forearm it drew as a thin dark zigzag in the air (D2, 9 Dec: shots/d2/quiller/bracer_zigzag_open.png).
    The ribbon stands on edge (a fence up to 1.8 cm tall: lifting it by its lowest vertex left the zigzag in the air), so each
    loose part holding such a face is pressed down onto the rest of the bracer: every vertex `gap` over it plus `keep` of
    its height, a low laced ridge on the leather."""
    from mathutils.bvhtree import BVHTree
    me = o.data

    def thin(p):
        vs = [me.vertices[i].co for i in p.vertices]
        e = max((vs[i] - vs[i - 1]).length for i in range(len(vs)))
        return e > 0.01 and 2.0 * p.area / e < 0.0026
    at = {tuple(round(c, 4) for c in me.vertices[i].co) for p in me.polygons if thin(p) for i in p.vertices}
    lace = sorted({i for part in R.islands(o) if any(tuple(round(c, 4) for c in me.vertices[j].co) in at for j in part)
                   for i in part})          # (the glb split the ribbon at its seams: its end caps hold no thin face)
    mine = set(lace)
    bvh = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices[:] for p in me.polygons if not mine & set(p.vertices)])
    hit = {i: bvh.find_nearest(me.vertices[i].co) for i in lace}
    h = {i: (me.vertices[i].co - hit[i][0]).dot(hit[i][1]) for i in lace}
    for i in lace:
        me.vertices[i].co = hit[i][0] + hit[i][1] * (gap + keep * max(h[i], 0.0))
    print("QUILLER lace: %d vertices, stood %.1f..%.1f mm off the bracer, pressed onto it" % (len(lace), 1e3 * min(h.values()), 1e3 * max(h.values())))


def _wrist_wraps(arm, wraps, bracer, body, small=30, reach=0.015):
    """The left forearm's wraps: a pale tube beside the leather cuff. The tube ended a finger short of the cuff (the forearm
    showed black between them, worst in a pose that turns the wrist) and gave out in loose flat bits (a triangular tab stood off
    its wrist end, the 10 Dec critique): the bits are gone, the tube's cuff end drawn out `reach` under the cuff and its wrist end cut square at the joint, and both it and the cuff take the skin's own weights under them, so they turn with the forearm and cannot part."""
    import bmesh
    from aaa_foes import _carried as K
    for o in (wraps, bracer):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        gone = {i for part in K.parts(o) if len(part) < small for i in part}     # (parts: vertices at one place are one; the blend's islands are in scraps)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index in gone], context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
    b = arm.data.bones["LeftLowerArm"]
    a, w = b.head_local, b.tail_local
    ax = (w - a).normalized()
    for part in K.parts(wraps):
        vs = [wraps.data.vertices[i] for i in part]
        mid = sum((v.co for v in vs), Vector()) / len(vs)
        t = (mid - a).dot(ax)
        if not 0.0 < t < (w - a).length or (mid - a - ax * t).length > 0.08:
            continue                                          # (a leg's wrap, or the right arm's)
        ts = [(v.co - a).dot(ax) for v in vs]
        lo = min(ts)
        end = (w - a).length - 0.004                          # (the wrist end stops square at the joint: drawn out over the hand's back its slanted cut stood off as a flat tab)
        for v, tv in zip(vs, ts):
            v.co += ax * (-reach * max(0.0, 1.0 - (tv - lo) / reach))
            v.co += ax * min(0.0, end - (v.co - a).dot(ax))
    K.on_skin(wraps, body)
    K.on_skin(bracer, body)


def gear(arm, objs):
    # the eye bones quiller.gd looks up (the old rig's names), at the eyeballs' centres
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for s in ("Left", "Right"):
        b = eb.new(s + "Eye")
        b.head = eb["Lid" + s].head
        b.tail = b.head + Vector((0.0, -0.02, 0.0))
        b.parent = eb["Head"]
    bpy.ops.object.mode_set(mode="OBJECT")
    # what hugged the old, thinner body stands clear of this one and its shroud
    body, mantle = R.named(objs, "G_Body"), R.named(objs, "G_Mantle")
    skin_ = R.tree([body])
    wraps, bracer = R.named(objs, "G_Wraps"), R.named(objs, "G_Bracer")
    R.lift(wraps, skin_, 0.0025)
    R.lift(bracer, skin_, 0.004)
    _lace(bracer)
    _wrist_wraps(arm, wraps, bracer, body)
    over = R.tree([body, mantle], {"G_Mantle": arm.data.bones["UpperChest"].head_local.z + 0.16})
    R.lift(R.named(objs, "G_Strap"), over, 0.004, reach=0.01, hug=True)
    R.repaint(R.named(objs, "G_Strap"), "Strap", (0.115, 0.075, 0.048))
    R.lift(R.named(objs, "G_Pauldron"), over, 0.006, reach=0.3)           # (the whole plate by its deepest corner)
    R.repaint(R.named(objs, "G_Pauldron"), "Pauldron", (0.5, 0.46, 0.37), 0.3, -0.45, 0.5, 11.0)
