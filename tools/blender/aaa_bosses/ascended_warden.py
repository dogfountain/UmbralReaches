"""The Ascended Warden (the summit, the final boss), AAA (25 Nov). Same guardian, same fight:

A towering hollowed priest that floats, nothing stepping under the bell of its robe but the light of the door it holds
open, pouring from the hem. Ivory and gold: an ivory bell robe banded in chased gold with a hem of small gold bells; a
stiff gold collar rising behind the head like a fan; an ivory hood over a smooth gold mask, light in its eye slits; long
hanging sleeves; long gilded hands, open; the great key of the door on a chain at its hip. Behind it the halo of blades:
a gold mandorla, an almond of long blades raying out, the longest swept from the shoulders like wings, turning slowly,
a sun-disc at its heart (the weak point).

Palette (the summit's pale deck at night; vibrant dark): warm ivory, chased gold, sapphire-slate in the folds and the
sleeves' lining, the door's light white-gold. Body units: 0.18 m off the ground at the hem, 2.54 m to the halo's top.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

PREFIX = "AW"
GLB = "vb_ascended_warden.glb"
HEIGHT = 1.9
LIFT = 0.2                       # it floats: the whole body sits this high at rest
HEAD_Z = 2.0
MACRO = {"gender": 0.6, "age": 0.5, "muscle": 0.3, "weight": 0.0, "height": 1.0, "proportions": 0.85}
TARGETS = {"neck/measure-neck-circ-decr": 0.4}
for _s in ("l", "r"):
    TARGETS.update({f"hands/{_s}-hand-fingers-length-incr": 1.0, f"hands/{_s}-hand-scale-incr": 0.5,
                    f"arms/{_s}-upperarm-fat-decr": 0.8, f"arms/{_s}-lowerarm-fat-decr": 0.8})
STARVE = 0.15
SKIN = 0.5

LEG_COVERS = ("Tunic", "Robe")        # the game body's legs under these go at export (aaa_boss.cull_legs)
RATIOS = {"Body": 1.0, "Tunic": 0.5, "Robe": 1.0, "SleeveL": 1.0, "SleeveR": 1.0, "Hood": 1.0, "Mask": 0.05, "Collar": 0.3,
          "Halo": 0.25, "Disc": 0.6, "Bells": 0.3, "Key": 0.25, "Light": 1.0}
THICK = {"Robe": 0.006, "SleeveL": 0.005, "SleeveR": 0.005, "Hood": 0.006}    # (the fitted tunic: its edges are under the robe and hood, one shell is enough: 10k triangles)
ATLAS = {"body": (["Body"], 2048), "gear": ([p for p in RATIOS if p != "Body"], 4096)}
SOURCE = {"Body": "AW_High"}
BAKE = {"body": {"cage": 0.012, "ray": 0.04}, "gear": {"cage": 0.01, "ray": 0.04}}
SOFTEN = {"gear": (3, 0.1)}      # the robe's weave in the gear normal: finer than 7 x 7 texels keeps 10% (it sparkled under TAA)
KEYED = ("Prop_halo",)
TIPS = (("Prop_halo", (0.0, 0.3, 0.0)),)
MEASURE = {"halo": ("AW_Disc", "Prop_halo")}


def mats(B):
    M = {}
    M["skin"] = B.src_mat("AW_gild", (0.30, 0.20, 0.07), (0.78, 0.6, 0.26), nscale=8, rough=(0.25, 0.45), metal=1.0, cc0="Metal048B",
                          cc0_scale=8, cc0_detail=0.3, bump=0.2, grime=(0.03, 0.35), wear=(0.95, 0.85, 0.6))
    M["ivory"] = B.src_mat("AW_ivory", (0.36, 0.32, 0.26), (0.78, 0.72, 0.6), nscale=4, rough=(0.65, 0.88), cc0="Fabric032",
                           cc0_scale=7, cc0_detail=0.45, bump=0.5, grime=(0.07, 0.25), band=((0.7, 0.5, 0.16), 0.9, 0.32, 30.0),
                           fine=0.12)
    M["gold"] = B.src_mat("AW_gold", (0.32, 0.2, 0.05), (0.85, 0.62, 0.22), nscale=12, rough=(0.18, 0.42), metal=1.0, cc0="Metal048B",
                          cc0_scale=6, cc0_detail=0.35, bump=0.3, wear=(1.0, 0.88, 0.55), grime=(0.02, 0.28))
    M["mask"] = B.src_mat("AW_mask", (0.4, 0.26, 0.07), (0.9, 0.68, 0.26), nscale=6, rough=(0.12, 0.3), metal=1.0, cc0="Metal048B",
                          cc0_scale=10, cc0_detail=0.2, bump=0.15, wear=(1.0, 0.9, 0.6), grime=(0.015, 0.3),
                          emit=((1.0, 0.92, 0.7), 1.0), emit_mask=("attr", "glow"))
    M["light"] = B.src_mat("AW_light", (0.8, 0.7, 0.5), (1.0, 0.92, 0.75), nscale=4, rough=(0.3, 0.4), grime=None,
                           emit=((1.0, 0.9, 0.68), 1.0), fine=0.0)
    return M


def build_body(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    import json
    h = B.body(P, MACRO, TARGETS, HEIGHT)
    v = B.verts(h)
    v[:, 2] += LIFT
    B.set_verts(h, v)
    J = json.loads(h["joints"])
    h["joints"] = json.dumps({n: [c[0], c[1], c[2] + LIFT] for n, c in J.items()})
    hi = K.high(P, STARVE, SKIN, None)
    M = mats(B)
    B.wear_mat(hi, M["skin"])
    B.wear_mat(h, M["skin"])
    h.hide_render = True


def stage_cloth_a(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    body = bpy.data.objects[P + "_Body"]
    pel_z, neck_z = J["pelvis"].z, J["neck"].z

    def keep(c):
        if c.z < pel_z - 0.1 or c.z > neck_z + 0.025:
            return False
        for sd in ("l", "r"):
            h, el = J[sd + "-hand"], J[sd + "-elbow"]
            d = h - el
            if (c - el).dot(d) / d.length_squared > 0.2 and (c.x * (1 if sd == "l" else -1)) > 0.1:
                return False
        return True
    tun = B.body_region(P, P + "_Tunic", keep)
    B.displace(tun, lambda Pp, Nn: 0.01 + 0.003 * np.array([noise.noise(Vector(p) * 14.0) for p in Pp]))
    B.subdivide(tun, 1)
    B.folds(tun, 0.004, 12.0, axis=(0, 0, 1), seed=1.0)
    tv = B.verts(tun)
    B.attr(tun, "band", ((np.abs(tv[:, 0]) < 0.035) & (tv[:, 1] < 0)).astype(float) * 1.0)
    B.thicken(tun, 0.004, 1)
    B.wear_mat(tun, M["ivory"])
    # the bell robe: from the waist, wide, to below the feet (it floats: the hem hangs just off the ground)
    hw, hd, cy = K._waist(P, pel_z + 0.08)
    body["col_thick"] = 0.008
    robe = B.skirt(P + "_Robe", pel_z + 0.09, 0.0, hw * 1.15 + 0.02, hd * 1.15 + 0.02, cy, flare=0.42, segs=96, rings=44,
                   frames=100, colliders=[body], bending=0.6, mass=0.5)
    B.folds(robe, 0.008, 9.0, axis=(0, 0, 1), seed=2.0)
    rv = B.verts(robe)
    B.attr(robe, "band", ((rv[:, 2] < rv[:, 2].min() + 0.12) | (np.abs(rv[:, 2] - (rv[:, 2].min() + 0.2)) < 0.012)).astype(float))
    B.thicken(robe, 0.006, 2)
    B.wear_mat(robe, M["ivory"])


def stage_cloth_b(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    body = bpy.data.objects[P + "_Body"]
    body["col_thick"] = 0.008
    for side in ("L", "R"):
        sl = B.bell_sleeve(P, P + "_Sleeve" + side, side, [body], r0=0.06, flare=0.16, extra=0.28, seed=4.0 if side == "L" else 6.0)
        sv = B.verts(sl)
        B.attr(sl, "band", B.boundary_band(sl, 0.04) ** 1.2)
        B.thicken(sl, 0.005, 2)
        B.wear_mat(sl, M["ivory"])
    posed = B.posed_collider(P, P + "_Posed", drop=30.0, inflate=0.012)
    posed["col_thick"] = 0.006
    hd = B.hood(P, P + "_Hood", [posed], opening=56.0, peak=(0.0, 0.03, 0.08), brim=0.025, size=1.04, collar=0.7)
    B.attr(hd, "band", B.boundary_band(hd, 0.04) ** 0.8)
    B.thicken(hd, 0.006, 2)
    B.wear_mat(hd, M["ivory"])
    bpy.data.objects.remove(posed, do_unlink=True)
    B.uncollide(body)


def stage_hard(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    rng = np.random.default_rng(53)
    neck = J["neck"]
    hc = (J["head"] + J["head-2"]) * 0.5
    # --- the mask: the face's own surface lifted and smoothed to a calm gold plate, eye slits burning
    el, er = J["l-eye"], J["r-eye"]
    ez = (el.z + er.z) * 0.5
    def keep(c):
        return c.y < hc.y - 0.02 and abs(c.x) < 0.075 and J["jaw"].z - 0.03 < c.z < ez + 0.06
    mask = B.body_region(P, P + "_Mask", keep)
    B.subdivide(mask, 2)
    sm = mask.modifiers.new("sm", "SMOOTH")
    sm.factor = 1.0
    sm.iterations = 25
    K._apply_mod(mask, sm)
    B.displace(mask, lambda Pp, Nn: np.full(len(Pp), 0.008))
    mv = B.verts(mask)
    slit = np.zeros(len(mv))
    for e in (el, er):
        d = np.abs(mv[:, 2] - e.z) / 0.004 + np.abs(mv[:, 0] - e.x) / 0.022
        slit = np.maximum(slit, np.clip(1.6 - d, 0, 1))
    B.attr(mask, "glow", slit)
    so = mask.modifiers.new("so", "SOLIDIFY")
    so.thickness = 0.005
    K._apply_mod(mask, so)
    B.wear_mat(mask, M["mask"])
    # --- the collar: a stiff gold fan rising behind the head
    cb = bmesh.new()
    for k in range(15):
        a = math.radians(-80 + 160 * k / 14)
        base = Vector((0, neck.y + 0.06, neck.z - 0.02)) + Vector((math.sin(a) * 0.15, math.cos(a) * 0.06, 0))
        tip = base + Vector((math.sin(a) * 0.18, 0.08 + 0.04 * math.cos(a), 0.34 * math.cos(a) ** 0.6))
        B.tube(cb, [base, base.lerp(tip, 0.6), tip], [0.024, 0.02, 0.004], segs=6, prof=lambda kk, n: 0.35 if kk % 3 else 1.0)
    collar = B.obj(P + "_Collar", cb)
    B.chip(collar, 0.0008, 70.0, seed=1.0)
    B.wear_mat(collar, M["gold"])
    # --- the halo of blades: an almond ring, long blades raying from it (the longest swept out like wings), a sun-disc
    hcen = Vector((0, neck.y + 0.24, hc.z - 0.05))
    hb = bmesh.new()
    pts = []
    for k in range(65):
        a = 2 * math.pi * k / 64
        pts.append(hcen + Vector((math.sin(a) * 0.36, 0, math.cos(a) * 0.5)))
    B.tube(hb, pts, [0.018] * 65, segs=8, cap=False)
    pts2 = [hcen + Vector((math.sin(a) * 0.3, 0.01, math.cos(a) * 0.43)) for a in np.linspace(0, 2 * math.pi, 65)]
    B.tube(hb, pts2, [0.008] * 65, segs=6, cap=False)

    def blade(root_, dirv, ln, w):
        side = dirv.cross(Vector((0, 1, 0))).normalized()
        rows = 10
        G = []
        for i in range(rows):
            t = i / (rows - 1)
            ww = w * (1 - t ** 1.6) + 0.002
            c = root_ + dirv * ln * t
            G.append([hb.verts.new(c - side * ww), hb.verts.new(c + Vector((0, -0.012 * (1 - t), 0))), hb.verts.new(c + side * ww),
                      hb.verts.new(c + Vector((0, 0.012 * (1 - t), 0)))])
        for i in range(rows - 1):
            for j in range(4):
                hb.faces.new((G[i][j], G[i][(j + 1) % 4], G[i + 1][(j + 1) % 4], G[i + 1][j]))
        tipv = hb.verts.new(root_ + dirv * ln * 1.04)
        for j in range(4):
            hb.faces.new((G[-1][j], G[-1][(j + 1) % 4], tipv))
    for k in range(22):
        a = 2 * math.pi * k / 22
        dv = Vector((math.sin(a), 0, math.cos(a)))
        r0 = hcen + Vector((math.sin(a) * 0.36, 0, math.cos(a) * 0.5))
        wing = math.exp(-((abs(math.sin(a)) - 0.92) / 0.12) ** 2) * (math.cos(a) > -0.2)
        ln = 0.14 + 0.08 * (k % 2) + 0.45 * wing
        sweep = Vector((math.copysign(0.5, math.sin(a)) * wing, 0.1, 0.3 * wing))
        blade(r0, (dv + sweep).normalized(), ln, 0.02 + 0.008 * wing)
    halo = B.obj(P + "_Halo", hb)
    B.chip(halo, 0.0006, 90.0, seed=2.0)
    B.wear_mat(halo, M["gold"])
    db = bmesh.new()
    m = bmesh.ops.create_circle(db, cap_ends=True, segments=48, radius=0.15)
    for v in m["verts"]:
        v.co = hcen + Vector((v.co.x, 0.0, v.co.y))
    disc = B.obj(P + "_Disc", db)
    B.wear_mat(disc, M["light"])
    halo["centre"] = list(hcen)
    # --- the hem of bells
    robe = bpy.data.objects[P + "_Robe"]
    rv = B.verts(robe)
    zmin = rv[:, 2].min()
    hem = rv[rv[:, 2] < zmin + 0.015]
    be = bmesh.new()
    for k in range(0, len(hem), max(1, len(hem) // 28)):
        p = Vector(hem[k]) - Vector((0, 0, 0.018))
        B.tube(be, [p + Vector((0, 0, 0.02)), p + Vector((0, 0, 0.012)), p, p - Vector((0, 0, 0.012))], [0.003, 0.01, 0.015, 0.016], segs=10)
    bells = B.obj(P + "_Bells", be)
    B.wear_mat(bells, M["gold"])
    # --- the light of the door under the hem: a glowing cone inside the bell
    lb = bmesh.new()
    B.tube(lb, [Vector((0, rv[:, 1].mean(), zmin + 0.02)), Vector((0, rv[:, 1].mean(), zmin + 0.5))],
           [float(np.median(np.linalg.norm(hem[:, :2] - hem[:, :2].mean(0), axis=1))) * 0.92, 0.12], segs=32)
    light = B.obj(P + "_Light", lb)
    B.wear_mat(light, M["light"])
    # --- the key of the door on a chain at its left hip
    kb = bmesh.new()
    hip = Vector((0.2, J["pelvis"].y - 0.05, J["pelvis"].z - 0.05))
    top = hip - Vector((0, 0, 0.18))
    B.tube(kb, [top, top - Vector((0, 0, 0.32))], [0.012, 0.012], segs=10)
    B.tube(kb, [top + Vector((0.055 * math.cos(a), 0, 0.055 * math.sin(a) + 0.055)) for a in np.linspace(0, 2 * math.pi, 25)],
           [0.009] * 25, segs=8, cap=False)
    for k, z in enumerate((0.24, 0.28, 0.31)):
        B.tube(kb, [top - Vector((0, 0, z)), top - Vector((-0.05 - 0.01 * k, 0, z))], [0.009, 0.008], segs=6)
    for k in range(9):
        z = 0.02 * k
        B.tube(kb, [hip - Vector((0, 0, z)), hip - Vector((0, 0, z + 0.02))], [0.003, 0.003], segs=5)
    key = B.obj(P + "_Key", kb)
    B.subdivide(key, 1)
    B.chip(key, 0.0008, 80.0, seed=3.0)
    B.wear_mat(key, M["gold"])
    key["hang"] = list(hip)
    for nm in ("Collar", "Halo", "Bells", "Key", "Mask"):
        for poly in bpy.data.objects[P + "_" + nm].data.polygons:
            poly.use_smooth = True


def base_pose(L):
    P = L.pose
    # floating: the legs hang (their ankles are not on the ground: the targets follow the body's lift), the arms open
    return P(hips=(0, 0, 0.0), Hips=(-2, 0, 0), Spine=(-2, 0, 0), Chest=(-2, 0, 0), Head=(4, 0, 0),
             LeftShoulder=(0, 2, 0), RightShoulder=(0, 2, 0),
             RightUpperArm=(14, -14, 0), RightLowerArm=(30, 0, 0), RightHand=(-6, 0, 0), handR=0.25,
             LeftUpperArm=(14, -14, 0), LeftLowerArm=(30, 0, 0), LeftHand=(-6, 0, 0), handL=0.25,
             footL=(0.0, 0.02, 0.02, -30), footR=(0.0, -0.02, 0.03, -34))


def make_rig(ctx, arm):
    return ctx.BA.XRig(arm, KEYED, local=KEYED)


def rig_extras(ctx):
    import json
    B, P = ctx.B, ctx.P
    halo = bpy.data.objects[P + "_Halo"]
    hcen = Vector(halo["centre"])
    key = bpy.data.objects[P + "_Key"]
    hip = Vector(key["hang"])
    J = ctx.K.joints_v(P)
    bones = [("Prop_halo", "UpperChest", hcen, hcen + Vector((0, 0.3, 0))),
             ("Cloth_lantern_0", "Hips", hip, hip - Vector((0, 0, 0.2))), ("Cloth_lantern_1", "Cloth_lantern_0", hip - Vector((0, 0, 0.2)),
                                                                          hip - Vector((0, 0, 0.5)))]
    robe = bpy.data.objects[P + "_Robe"]
    rv = B.verts(robe)
    pel = J["pelvis"]
    ch = {"robe": [], "slL": [], "slR": []}
    for k in range(10):
        a = 2 * math.pi * k / 10
        ang = np.arctan2(rv[:, 0], -(rv[:, 1] - pel.y))
        sel = rv[np.abs(((ang - a + math.pi) % (2 * math.pi)) - math.pi) < 0.18]
        t0 = Vector(sel[np.argmax(sel[:, 2])]) + Vector((0, 0, -0.2))
        t1 = Vector(sel[np.argmin(sel[:, 2])]) + Vector((0, 0, 0.03))
        bones += B.chain("robe_%d" % k, "Hips", t0, t1, 3)
        ch["robe"].append(["Cloth_robe_%d_%d" % (k, i) for i in range(3)])
    for side, sd, low_b in (("L", "l", "LeftLowerArm"), ("R", "r", "RightLowerArm")):
        sl = bpy.data.objects[P + "_Sleeve" + side]
        sv = B.verts(sl)
        el = np.array(J[sd + "-elbow"])
        axis = np.array((J[sd + "-hand"] - J[sd + "-elbow"]).normalized())
        for k in range(3):
            al = (sv - el) @ axis
            q = np.quantile(al, [0.0, 1.0])
            ang = np.arctan2((sv - el)[:, 1], (sv - el)[:, 0])
            sel = sv[np.abs(((ang - (2 * math.pi * k / 3) + math.pi) % (2 * math.pi)) - math.pi) < 0.5]
            if len(sel) < 4:
                continue
            a2 = (sel - el) @ axis
            nm = "sleeve%s_%d" % (side, k)
            bones += B.chain(nm, low_b, Vector(sel[np.argmin(a2)]), Vector(sel[np.argmax(a2)]), 3)
            ch["sl" + side].append(["Cloth_%s_%d" % (nm, i) for i in range(3)])
    B.add_bones(bones)
    bpy.data.scenes[0]["aaa_chains"] = json.dumps(ch)


def bind(ctx):
    import json
    B, K, P = ctx.B, ctx.K, ctx.P
    body = bpy.data.objects[P + "_Body"]
    ch = json.loads(bpy.data.scenes[0]["aaa_chains"])
    J = K.joints_v(P)
    B.transfer(bpy.data.objects[P + "_Tunic"], body)
    robe = bpy.data.objects[P + "_Robe"]
    B.transfer(robe, body)
    wb = B.weights_of(robe)
    B.weight_chains(robe, ch["robe"], "Hips", root_band=0.25)
    rv = B.verts(robe)
    ztop = rv[:, 2].max()
    B.mix_weights(robe, wb, B.sm(ztop - 0.2, ztop - 0.05, rv[:, 2]))
    for side, low_b in (("L", "LeftLowerArm"), ("R", "RightLowerArm")):
        sl = bpy.data.objects[P + "_Sleeve" + side]
        B.transfer(sl, body)
        wb = B.weights_of(sl)
        B.weight_chains(sl, ch["sl" + side], low_b, root_band=0.08)
        sv = B.verts(sl)
        el = np.array(J[("l" if side == "L" else "r") + "-elbow"])
        B.mix_weights(sl, wb, 1.0 - B.sm(0.08, 0.16, np.linalg.norm(sv - el, axis=1)))
    hd = bpy.data.objects[P + "_Hood"]
    B.transfer(hd, body)
    hv = B.verts(hd)
    B.mix_weights(hd, {"Head": np.ones(len(hv))}, B.sm(J["jaw"].z - 0.02, J["jaw"].z + 0.05, hv[:, 2]))
    B.remap_groups(hd, dict(B.ARMS_TO_SHOULDERS, **B.JAW_TO_HEAD))
    for nm, bn in (("Mask", "Head"), ("Collar", "UpperChest"), ("Halo", "Prop_halo"), ("Disc", "Prop_halo"), ("Key", "Cloth_lantern_1"),
                   ("Light", "Hips")):
        B.rigid(bpy.data.objects[P + "_" + nm], bn)
    bells = bpy.data.objects[P + "_Bells"]
    B.transfer(bells, robe)
    for nm in ("Robe", "SleeveL", "SleeveR", "Hood", "Tunic", "Bells"):
        B.smooth_weights(bpy.data.objects[P + "_" + nm])


def post_game(ctx):
    B, P = ctx.B, ctx.P
    gb = bpy.data.objects["G_Body"]
    covers = [bpy.data.objects[P + "_" + n] for n in ("Tunic", "Robe", "SleeveL", "SleeveR", "Hood", "Mask")]
    J = ctx.K.joints_v(P)
    hands = [np.array(J["l-hand"]), np.array(J["r-hand"])]

    def keep(Pp):
        k = np.zeros(len(Pp), bool)
        for h in hands:
            k |= np.linalg.norm(Pp - h, axis=1) < 0.13
        return k
    B.cull_hidden(gb, covers, reach=0.09, keep=keep)


def clips(ctx, rig):
    L, BA = ctx.L, ctx.BA
    P, add, sc = L.pose, L.add, L.scale
    b = base_pose(L)

    def d(**kw):
        return add(b, P(**kw))
    lag = {"Head": 3.0, "Neck": 3.5, "LeftHand": 4.0, "RightHand": 4.0, "LeftLowerArm": 4.0, "RightLowerArm": 4.0}

    def float_(t, f, rate=1.0 / 3.0, k=1.0):
        w = 2 * math.pi * rate * t
        f["hips.u"] = f.get("hips.u", 0.0) + 0.03 * k * math.sin(w)
        f["footL.u"] = f.get("footL.u", 0.0) + 0.03 * k * math.sin(w - 0.5)
        f["footR.u"] = f.get("footR.u", 0.0) + 0.03 * k * math.sin(w - 0.7)
        f["Prop_halo.t"] = f.get("Prop_halo.t", 0.0)
        f["Prop_halo.l"] = f.get("Prop_halo.l", 0.0) + 360.0 * (t / 24.0)        # the halo turns, a turn in 24 s
        BA.breathe(t, f, rate=rate, k=0.8)

    def mk(name, length, keys, loop=False, contact=None, rate=1.0 / 3.0):
        meta = {"loop": loop}
        if contact is not None:
            meta["contact"] = contact
        return BA.Clip(name, length, keys, loop=loop, post=lambda t, f: float_(t, f, rate), lag=lag, meta=meta)
    a1 = d(Head=(2, 0, 8), RightUpperArm=(20, -8, 0), LeftLowerArm=(36, 0, 0))
    a2 = d(Head=(6, 0, -8), LeftUpperArm=(20, -8, 0), RightLowerArm=(36, 0, 0))
    idle = mk("idle", 6.0, [(0.0, b), (1.5, a1), (3.0, b), (4.5, a2)], loop=True)
    idle.post = lambda t, f: float_(t, f, 1.0 / 3.0)
    # the glide: no steps, the body leaning into its way, the robe trailing (springs), the legs hanging
    glide = d(Hips=(6, 0, 0), Spine=(4, 0, 0), RightUpperArm=(4, 0, 0), LeftUpperArm=(4, 0, 0), footL=(0.0, -0.06, 0.04, -40),
              footR=(0.0, -0.1, 0.05, -44))
    glide2 = add(glide, P(Hips=(0, 2, 0), Chest=(0, -2, 0)))
    walk = mk("walk", 1.6, [(0.0, glide), (0.8, glide2)], loop=True, rate=1.0 / 1.6)
    walk.meta.update({"stride": 2.0, "cycle": 1.6, "speed": 0.0})
    draw = d(Spine=(8, 0, 0), Chest=(6, 0, 0), RightUpperArm=(30, -10, 0), RightLowerArm=(60, 0, 0))
    raise_ = d(hips=(0, -0.02, 0.05), Spine=(-8, 0, -10), Chest=(-10, 0, -8), Head=(-10, 0, 0), RightShoulder=(-4, 12, 0),
               RightUpperArm=(150, 10, 0), RightLowerArm=(20, 0, 0), RightHand=(-20, 0, 0), handR=0.0, LeftUpperArm=(40, 20, 0))
    windup = mk("windup", 0.85, [(0.0, b), (0.3, draw), (0.85, raise_, "in")])
    hold = mk("windup_hold", 1.0, [(0.0, raise_), (0.5, add(raise_, P(Chest=(-2, 0, -2), RightUpperArm=(3, 0, 0)))), (1.0, raise_)], loop=True,
              rate=1.0)
    thrust = d(hips=(0, 0.1, -0.02), Spine=(14, 0, 8), Chest=(12, 0, 10), Head=(4, 0, -6), RightUpperArm=(80, -6, 0), RightLowerArm=(4, 0, 0),
               RightHand=(-50, 0, 0), handR=0.0, LeftUpperArm=(10, 30, 0))
    strike = mk("strike", 1.23, [(0.0, raise_), (0.1, thrust, "in"), (0.45, add(thrust, P(Spine=(4, 0, 0)))), (1.23, b)], contact=0.1)
    reel = d(hips=(0, -0.1, 0.02), Spine=(-14, 6, 6), Chest=(-14, 8, 6), Head=(-20, 10, 10), RightUpperArm=(-10, 30, 0), LeftUpperArm=(-10, 30, 0))
    slump = d(hips=(0, 0.04, -0.1), Spine=(18, 0, 0), Chest=(14, 0, 0), Head=(18, 0, 0))
    stagger = mk("stagger", 1.8, [(0.0, b), (0.12, reel, "out"), (0.6, slump), (1.3, add(slump, P(Head=(6, 0, 12)))), (1.8, b)])
    cry = d(Spine=(-10, 0, 0), Chest=(-16, 0, 0), Head=(-30, 0, 0), RightUpperArm=(80, 50, 0), LeftUpperArm=(80, 50, 0), handR=0.0, handL=0.0)
    howl = mk("howl", 2.0, [(0.0, b), (0.4, d(Spine=(10, 0, 0), Chest=(12, 0, 0))), (0.9, cry, "in"), (1.6, add(cry, P(Head=(-6, 0, 0)))), (2.0, b)])
    fall = d(hips=(0, 0.1, -0.24), Hips=(30, 0, 0), Spine=(20, 0, 0), Chest=(14, 0, 0), Head=(26, 0, 0), RightUpperArm=(10, 20, 0),
             LeftUpperArm=(10, 20, 0))
    death = mk("death", 3.0, [(0.0, b), (0.4, reel), (1.2, slump), (2.2, fall, "in"), (3.0, fall)])
    fold = d(Spine=(18, 0, 0), Chest=(18, 0, 0), Head=(24, 0, 0), RightUpperArm=(50, -30, 0), RightLowerArm=(100, 0, 0), LeftUpperArm=(50, -30, 0),
             LeftLowerArm=(100, 0, 0), handR=0.8, handL=0.8)
    wide = d(hips=(0, 0, 0.06), Spine=(-12, 0, 0), Chest=(-16, 0, 0), Head=(-20, 0, 0), RightUpperArm=(40, 80, 0), LeftUpperArm=(40, 80, 0),
             handR=0.0, handL=0.0)
    flare = mk("flare", 3.0, [(0.0, b), (0.6, fold), (1.6, add(fold, P(Chest=(6, 0, 0), Head=(6, 0, 0)))), (1.85, wide, "in"),
                              (2.4, add(wide, P(Head=(-8, 0, 0)))), (3.0, b)], contact=1.85)
    half = d(Spine=(-4, 0, 0), Head=(-10, 0, 0), RightUpperArm=(90, 30, 0), LeftUpperArm=(90, 30, 0))
    cup = d(Spine=(-8, 0, 0), Chest=(-10, 0, 0), Head=(-20, 0, 0), RightUpperArm=(170, 4, 0), RightLowerArm=(40, 0, 0), LeftUpperArm=(170, 4, 0),
            LeftLowerArm=(40, 0, 0), handR=0.3, handL=0.3)
    eclipse = mk("eclipse", 3.5, [(0.0, b), (1.0, half), (2.4, cup), (2.8, add(cup, P(Head=(-8, 0, 0)))), (3.5, b)])
    back = d(hips=(0, -0.08, 0.02), Spine=(-8, 0, 0), Chest=(-10, 0, 0), RightUpperArm=(60, 10, 0), RightLowerArm=(100, 0, 0),
             LeftUpperArm=(60, 10, 0), LeftLowerArm=(100, 0, 0), handR=0.0, handL=0.0)

    def push(k):
        return d(hips=(0, 0.08, 0.0), Spine=(10, 0, 8 * k), Chest=(8, 0, 8 * k), RightUpperArm=(85, -4, 0), RightLowerArm=(6, 0, 0),
                 RightHand=(-60, 0, 0), LeftUpperArm=(85, -4, 0), LeftLowerArm=(6, 0, 0), LeftHand=(-60, 0, 0), handR=0.0, handL=0.0)
    gale = mk("gale", 7.33, [(0.0, b), (1.2, back), (1.6, push(0), "in"), (2.6, push(1)), (3.6, push(-1)), (4.6, push(1)), (5.6, push(-1)),
                             (6.6, push(0)), (7.33, b)])
    callp = d(Spine=(-6, 0, 0), Chest=(-10, 0, 0), Head=(-16, 0, 0), RightUpperArm=(60, 50, 0), LeftUpperArm=(60, 50, 0), handR=0.0, handL=0.0)
    call = mk("call", 2.6, [(0.0, b), (0.7, callp), (1.5, add(callp, P(RightUpperArm=(20, 24, 0), LeftUpperArm=(20, 24, 0)))), (2.0, callp), (2.6, b)])
    high = d(Spine=(-6, 0, -6), Chest=(-8, 0, -8), Head=(-14, 0, 0), RightUpperArm=(165, 8, 0), RightLowerArm=(10, 0, 0), handR=0.0)
    cross = d(hips=(0, 0.06, -0.04), Spine=(14, 0, 14), Chest=(12, 0, 16), Head=(6, 0, -8), RightUpperArm=(60, -40, 0), RightLowerArm=(10, 0, 0),
              handR=0.0)
    judgement = mk("judgement", 2.23, [(0.0, b), (0.7, high), (1.05, add(high, P(RightUpperArm=(10, 0, 0)))), (1.2, cross, "in"),
                                       (1.6, add(cross, P(Spine=(4, 0, 6)))), (2.23, b)], contact=1.2)
    rise = d(hips=(0, 0, 0.16), Spine=(-10, 0, 0), Chest=(-14, 0, 0), Head=(-20, 0, 0), RightUpperArm=(110, 40, 0), LeftUpperArm=(110, 40, 0),
             footL=(0, 0.0, 0.18, -40), footR=(0, -0.02, 0.19, -44), handR=0.0, handL=0.0)
    ascend = mk("ascend", 2.6, [(0.0, b), (0.5, fold), (1.4, rise, "in"), (2.0, add(rise, P(Head=(-10, 0, 0)))), (2.6, b)])
    return [idle, walk, windup, hold, strike, stagger, howl, death, flare, eclipse, gale, call, judgement, ascend]


def stage_review(ctx):
    import bone_abbot
    bone_abbot.review(ctx, ctx.spec, clips_at=(("idle", 0.0), ("windup", 0.85), ("strike", 0.1), ("flare", 1.85), ("eclipse", 2.4),
                                                ("judgement", 1.2)))
