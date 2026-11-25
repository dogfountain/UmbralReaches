"""The Risen Pilgrim (core/enemy/pilgrim.gd): a pilgrim who died on the road and got up out of its grave. Old, bowed,
less starved than a Wretch (the road fed it once); one long habit from the chest to the ankles, closed all round, gathered
at the waist by a rope girdle, wide sleeves torn at the cuff; a cloth hood (simulated, pinned at the neck) falling into a
cowl over the shoulders; linen-bound wrists; a knotted staff in the right fist (its own bone, Prop_staff: pilgrim.gd keeps
it upright and closes the fist round it); a stub of candle lit at its breast; candle-gold eyes."""
import math

import aaa_wretch_live as W

PREFIX = "PI"
MACRO = {"gender": 0.7, "age": 0.95, "muscle": 0.25, "weight": 0.2, "height": 0.5, "proportions": 0.4}
GROUND = True
TARGETS = {k: v * 0.7 for k, v in W.TARGETS.items()}
TARGETS.update({"nose/nose-hump-incr": 0.8, "nose/nose-point-down": 0.7, "head/head-age-incr": 1.0,
                "eyes/l-eye-push1-in": 0.9, "eyes/r-eye-push1-in": 0.9, "neck/neck-trans-forward": 0.8})
STARVE = 0.65
SKIN = 1.1
SKIN_TONE = ((0.075, 0.07, 0.07), (0.2, 0.185, 0.17))
extra = None
GLOW = (1.0, 0.72, 0.32)
BODY_TEX = 2048
GEAR_TEX = 2048
AO_SAMPLES = 12
CLOTH = ((0.07, 0.06, 0.05), (0.24, 0.21, 0.17))
HABIT = ((0.075, 0.065, 0.055), (0.25, 0.22, 0.18))
LINEN = ((0.1, 0.09, 0.075), (0.26, 0.235, 0.2))
MATERIALS = {"Belt": "rope", "Claws": "claw", "Staff": "wood"}
RATIOS = {"Body": 0.34, "Hood": 0.5, "Robe": 0.55, "Sleeves": 0.45, "Belt": 0.16, "Wraps": 0.35, "Staff": 0.5,
          "Candle": 0.8, "Claws": 0.5, "Eyes": 0.45}


def _grip(K, P):
    """Where the right fist closes: the palm's centre, a little to the palm side (palms face down at rest)."""
    from mathutils import Vector
    J = K.joints_v(P)
    return (J["r-hand"] + J["r-finger-3-1"]) / 2 + Vector((0, 0, -0.022))


def gear(K, P):
    import bmesh
    import bpy
    import numpy as np
    from mathutils import Vector
    import aaa_mats as M
    J = K.joints_v(P)
    neck, pel = J["neck"], J["pelvis"]
    top = J["spine-2"].z + 0.06
    waist = pel.z + 0.17
    eyes = K.eyes(P)
    K.claws(P, length=0.02, curl=0.006)
    # the habit: one robe from the chest to the ankles, closed, then gathered at the waist under the girdle
    K.garment_tube(P + "_Robe", P, top, 0.05, flare=0.22, tear=0.4, holes=0.3, seed=3.0, cinch=1.0, frames=160)
    robe = bpy.data.objects[P + "_Robe"]
    prof = K.trunk_profile(P, waist)
    cy = (prof(0.0).y + prof(math.pi).y) / 2
    for v in robe.data.vertices:
        k = math.exp(-((v.co.z - waist) / 0.05) ** 2)
        if k > 0.02:
            tgt = prof(math.atan2(v.co.x, -(v.co.y - cy)), 0.012)
            tgt.z = v.co.z
            v.co = v.co.lerp(tgt, 0.85 * k)
    # a slit up the front from the hem to above the knee: two panels, each carried by its own leg (after_bind)
    import bmesh
    kz = J["l-knee"].z + 0.08
    bm = bmesh.new()
    bm.from_mesh(robe.data)
    cut = [f for f in bm.faces if (lambda c: c.z < kz - 0.02 * (1.0 - abs(math.atan2(c.x, -(c.y - cy))) / 0.08) and
                                   abs(math.atan2(c.x, -(c.y - cy))) < 0.075 + 0.02 * max(0.0, (kz - c.z) / kz))(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(robe.data)
    bm.free()
    robe["front_cy"] = cy
    K.relax_edges(P + "_Robe")
    M.assign(robe, "worn_cloth", HABIT)
    K.rope_belt(P + "_Belt", P, waist, strands=3, thick=0.0055, slack=0.012)
    # the hood: cloth, pinned at the neck, fallen onto the skull and shoulders, its cowl over the habit's top
    K.hood(P + "_Hood", P, drop=neck.z - top + 0.12, back=0.06, offset=0.012, puff=0.03, flare=0.12, point=0.05,
           folds=0.006, nfold=11, tear=0.45, holes=0.25, seed=7.0, thickness=0.005, sim=90, loose=1.0, cowl=(1.28, 1.22, 1.25),
           pin_band=(-0.04, 0.035), bending=0.4, pin_face=True)
    K.relax_edges(P + "_Hood")
    M.assign(bpy.data.objects[P + "_Hood"], "worn_cloth", CLOTH)
    # wide sleeves of thin cloth: simulated, pinned at the shoulder, the cuff fallen and hanging under the forearm
    sl = [K.sleeve(P + "_Sl" + s, P, s, reach=0.72, slack=0.016, flare=0.05, sag=0.0, seed=i * 3.0, sim=70, pin=0.3,
                   thickness=0.003) for i, s in enumerate(("l", "r"))]
    for o in sl:
        K.relax_edges(o.name)
    K.join(P + "_Sleeves", sl)
    M.assign(bpy.data.objects[P + "_Sleeves"], "worn_cloth", HABIT)
    K.bandages(P + "_Wraps", P, (("elbow", "hand", 0.66, 0.97),), width=0.046, seed=2.0)
    M.assign(bpy.data.objects[P + "_Wraps"], "worn_cloth", LINEN)
    # the staff, upright through the right fist, a crook at its head
    g = _grip(K, P)
    K.staff(P + "_Staff", g + Vector((0, 0, -0.74)), g + Vector((0, 0, 0.86)), r=0.017, knots=6, crook=0.09, seed=1.0)
    # the candle stub at its breast, on the hood's cowl
    h = bpy.data.objects[P + "_Hood"]
    zc = J["spine-1"].z - 0.04
    ys = [v.co.y for v in h.data.vertices if abs(v.co.x) < 0.03 and abs(v.co.z - zc) < 0.02]
    if not ys:
        ys = [v.co.y for v in robe.data.vertices if abs(v.co.x) < 0.03 and abs(v.co.z - zc) < 0.03] or [J["spine-1"].y - 0.16]
    at = Vector((0.0, min(ys) - 0.02, zc))
    bm = bmesh.new()
    K._cyl(bm, at + Vector((0, 0, -0.035)), at + Vector((0, 0, 0.035)), 0.02, 0.018, 10)
    K._cyl(bm, at + Vector((0, 0.012, -0.05)), at + Vector((0, 0.012, -0.03)), 0.03, 0.03, 10)    # its iron cup
    K._obj(P + "_Candle", bm)
    M.assign(bpy.data.objects[P + "_Candle"], "bone", ((0.45, 0.4, 0.3), (0.78, 0.72, 0.58)))
    bm = bmesh.new()                       # the flame joins the eyes (one glow material): a drop of light over the wick
    bm.from_mesh(eyes.data)
    fl = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=8, radius=0.009)
    for v in fl["verts"]:
        v.co = at + Vector((v.co.x, v.co.y, 0.05 + v.co.z * 2.2 + (0.006 if v.co.z > 0 else 0.0)))
    bm.to_mesh(eyes.data)
    bm.free()
    return [P + "_Hood", P + "_Robe", P + "_Belt", P + "_Sleeves", P + "_Wraps"], {}


def gear_binders(K, P):
    from mathutils import Vector
    from aaa import skeleton
    import bpy
    J = K.joints_v(P)
    g = _grip(K, P)
    skeleton.add_extra(bpy.data.objects["UmbralHumanoid"], "Prop_staff", "RightHand", g, g + Vector((0, 0, 0.25)))
    ez = J["l-eye"].z
    return None, {P + "_Eyes": lambda p: "UpperChest" if p.z < ez - 0.15 else K.eye_bone(p),
                  P + "_Claws": K.finger_tip_bone(P), P + "_Staff": lambda p: "Prop_staff",
                  P + "_Candle": lambda p: "UpperChest"}


def after_bind(K, P):
    K.smooth_weights(P + "_Robe", 0.5, 8)
    _skirt_to_hips(K, P)
    K.smooth_weights(P + "_Hood", 0.5, 3)
    K.smooth_weights(P + "_Sleeves", 0.5, 3)


def _skirt_to_hips(K, P):
    """Below the girdle the habit hangs from the hips (the legs only push it: no trouser legs in a stride); above it, it
    stays on the chest's own weights."""
    import bpy
    J = K.joints_v(P)
    waist = J["pelvis"].z + 0.17
    o = bpy.data.objects[P + "_Robe"]
    g = o.vertex_groups.get("Hips") or o.vertex_groups.new(name="Hips")
    cy = float(o.get("front_cy", J["pelvis"].y))
    kz = J["l-knee"].z + 0.08
    for v in o.data.vertices:
        if v.co.z >= waist:
            continue
        t = min(1.0, (waist - v.co.z) / 0.12)
        k = t * (0.7 - 0.3 * (1.0 - v.co.z / waist))
        ws = {o.vertex_groups[e.group].name: e.weight for e in v.groups}
        front = max(0.0, min(1.0, (cy - v.co.y) / 0.08))          # the front panels: carried by the leg on their side
        if front > 0.0:
            k *= 1.0 - 0.75 * front * min(1.0, max(0.0, (waist - 0.1 - v.co.z) / 0.25))
            other = "Right" if v.co.x > 0 else "Left"
            if v.co.z < kz + 0.15:
                for nm in list(ws):
                    if nm.startswith(other):
                        ws[nm] *= 1.0 - front
                        o.vertex_groups[nm].add([v.index], ws[nm], "REPLACE")
        tot = sum(ws.values()) or 1.0
        for nm, w in ws.items():
            o.vertex_groups[nm].add([v.index], w / tot * (1.0 - k), "REPLACE")
        g.add([v.index], ws.get("Hips", 0.0) / tot * (1.0 - k) + k, "REPLACE")
