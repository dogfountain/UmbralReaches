"""The Ossuant (core/enemy/ossuant.gd): the Ossuary's dead, a dried husk wearing its own bones as armour. Skin gone to
dust-brown leather over the skeleton, the face drawn back to a skull (sockets, the nose cavity, lips gone from the
teeth); a cage of ribs standing off the chest round a breastbone bar, scapula pauldrons, bone bars on the forearms and
shins, hip wings, a crest of bone spikes along the skull, a skull trophy on the left shoulder; long bone claws, sinew
bindings, a rag at the hips. Gold eyes (its glow, glow_col (2.2, 1.8, 1.2)). At 0 HP it falls to a heap and knits."""
import math

import numpy as np

import aaa_wretch_live as W

PREFIX = "OS"
MACRO = {"gender": 0.85, "age": 0.95, "muscle": 0.2, "weight": 0.0, "height": 0.55, "proportions": 0.3}
GROUND = True
TARGETS = dict(W.TARGETS)
TARGETS.update({"nose/nose-volume-decr": 1.0, "nose/nose-scale-depth-decr": 1.0, "mouth/mouth-upperlip-volume-decr": 1.0,
                "mouth/mouth-lowerlip-volume-decr": 1.0, "cheek/l-cheek-volume-decr": 1.0, "cheek/r-cheek-volume-decr": 1.0,
                "eyes/l-eye-push1-in": 1.0, "eyes/r-eye-push1-in": 1.0, "chin/chin-jaw-drop-incr": 0.8,
                "head/head-fat-decr": 1.0, "torso/torso-vshape-incr": 0.3})
STARVE = 1.8
SKIN = 1.35
SKIN_TONE = ((0.06, 0.05, 0.04), (0.2, 0.17, 0.135))
GLOW = (1.0, 0.8, 0.45)
BODY_TEX = 2048
GEAR_TEX = 2048
BONE = ((0.30, 0.27, 0.21), (0.66, 0.6, 0.49))
IVORY = ((0.24, 0.205, 0.15), (0.5, 0.44, 0.34))      # aged bone, not chalk, under the moon
RAG = ((0.07, 0.06, 0.05), (0.22, 0.19, 0.15))
MATERIALS = {"Claws": "ivory", "Sinew": "leather"}
RATIOS = {"Body": 0.36, "Ribs": 0.55, "Plates": 1.0, "Skull": 0.2, "Crest": 0.6, "Rag": 0.45, "Sinew": 0.3,
          "Claws": 0.55, "Eyes": 0.45}


def extra(P, N, J):
    """The face drawn back to the skull: deep sockets, the nose cavity, the cheeks fallen under the cheekbones, the
    teeth bared; the spine's processes standing out of the back; cracks in the dried skin."""
    x, y, z = P.T
    D = np.zeros(len(P))
    from aaa import live_kit as K
    V = K.skull_disp(P, J, 0.8)
    back = y > J["spine-2"][1] + 0.01
    for i in range(18):
        zz = J["neck"][2] - 0.01 - i * 0.033
        if zz < J["pelvis"][2]:
            break
        D += 0.005 * back * np.exp(-(np.linalg.norm((P - np.array([0.0, J["spine-2"][1] + 0.1, zz])) * np.array([1.6, 0.4, 1.0]), axis=1) / 0.012) ** 2)
    from mathutils import noise, Vector
    cr = np.array([noise.ridged_multi_fractal(Vector(p) * 14.0, 1.0, 2.0, 3, 0.0, 2.0) for p in P[::1]])
    D -= 0.0006 * np.clip(cr - 0.9, 0, 1)
    return D, V


def _ribs(K, P, J):
    """The cage worn outside: seven pairs of ribs as real bones (flattened round bars, set half into the dried flesh,
    each falling away to the side like a rib), the breastbone bar they meet, and the pelvis's iliac crests."""
    import math
    from mathutils import Vector
    paths = []
    top = J["spine-1"].z + 0.01
    for i in range(7):
        z0 = top - 0.036 * i
        reach = 1.45 - 0.05 * i
        for s in (1, -1):
            pts, rr = [], []
            for k in range(15):
                a = 0.13 + (reach - 0.13) * k / 14
                z = z0 - 0.08 * (a / 1.45) ** 1.4 - 0.01 * i * (a / 1.45)
                pts.append(K.trunk_profile(P, z)(s * a, 0.002))
                rr.append(0.0075 * (1.0 - 0.25 * k / 14) + 0.002 * (k == 0))
            paths.append((pts, rr, 0.4))
    fz = [top + 0.03 - 0.19 * k / 9 for k in range(10)]
    paths.append(([K.trunk_profile(P, z)(0.0, 0.003) for z in fz], [0.013] * 10, 0.55))      # the breastbone
    pel = J["pelvis"].z
    for s in (1, -1):                                                                     # the iliac crests
        pts = []
        for k in range(12):
            a = 0.55 + 1.6 * k / 11
            z = pel + 0.06 + 0.035 * math.sin(math.pi * k / 11)
            pts.append(K.trunk_profile(P, z)(s * a, 0.001))
        paths.append((pts, [0.011] * 12, 0.5))
    o = K.tube(P + "_Ribs", paths, segs=10)
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    return o


def _limb_bones(K, P, J):
    """The bones of the limbs worn outside them: radius and ulna on each forearm (knobbed at the wrist and elbow), the
    tibia's crest down each shin, a kneecap on each knee, a shoulder blade over each shoulder."""
    import bmesh
    import bpy
    import numpy as np
    from mathutils import Vector
    Pb = K._body_np(P)
    paths = []
    for sd, s in (("l", 1), ("r", -1)):
        el, ha, kn, an = (J[sd + "-" + n] for n in ("elbow", "hand", "knee", "ankle"))
        d = (ha - el).normalized()
        side = d.cross(Vector((0, 0, 1))).normalized()
        up = side.cross(d).normalized()
        for off in (up, (up * 0.3 - Vector((0, 1, 0))).normalized()):
            pts, rr = [], []
            for k in range(9):
                t = 0.04 + 0.92 * k / 8
                r = K._limb_r(Pb, el, ha, t)
                pts.append(el + (ha - el) * t + off * (r + 0.002))
                rr.append(0.0105 + 0.006 * (math.exp(-((t - 0.04) / 0.08) ** 2) + math.exp(-((t - 0.96) / 0.08) ** 2)))
            paths.append((pts, rr, 0.2))
        pts, rr = [], []
        for k in range(10):
            t = 0.04 + 0.92 * k / 9
            c = kn + (an - kn) * t
            ys = Pb[(np.abs(Pb[:, 2] - c.z) < 0.01) & (np.abs(Pb[:, 0] - c.x) < 0.06)][:, 1]
            y = float(ys.min()) if len(ys) else c.y - 0.05
            pts.append(Vector((c.x, y + 0.004, c.z)))
            rr.append(0.014 + 0.008 * math.exp(-((t - 0.04) / 0.1) ** 2) + 0.006 * math.exp(-((t - 0.96) / 0.08) ** 2))
        paths.append((pts, rr, 0.45))
    o = K.tube(P + "_LimbBones", paths, segs=10)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for sd in ("l", "r"):                                   # kneecaps
        kn = J[sd + "-knee"]
        ys = Pb[(np.abs(Pb[:, 2] - kn.z) < 0.012) & (np.abs(Pb[:, 0] - kn.x) < 0.05)][:, 1]
        c = Vector((kn.x, (float(ys.min()) if len(ys) else kn.y - 0.06) + 0.006, kn.z + 0.005))
        m = bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.0)
        for v in m["verts"]:
            v.co = c + Vector((v.co.x * 0.026, v.co.y * 0.012, v.co.z * 0.032))
    bm.to_mesh(o.data)
    bm.free()
    parts = [o]
    for sd, s in (("l", 1), ("r", -1)):                     # shoulder blades over the shoulders
        sh = J[sd + "-shoulder"]
        pl = K.hard_plate(P + "_Sc" + sd, P, sh + Vector((s * 0.01, 0.01, 0.05)), 0.095, offset=0.014, thickness=0.01,
                          bevel=0.004, falloff=2.2, smooth=12)
        K.relax_edges(pl.name, passes=14, factor=0.6)
        parts.append(pl)
    o = K.join(P + "_Plates", parts)
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    return o


def gear(K, P):
    import math
    import bpy
    from mathutils import Vector, Matrix
    import aaa_mats as M
    J = K.joints_v(P)
    K.eyes(P, radius=0.009, sink=0.016)
    K.claws(P, length=0.075, curl=0.024)
    _ribs(K, P, J)
    _limb_bones(K, P, J)
    # a skull trophy on the left shoulder, staring forward over the pauldron
    # a skull trophy sat down on the left shoulder blade, a bone spike driven through its crown into the shoulder and
    # two sinew straps round its jaw to the shoulder bone
    sh = J["l-shoulder"]
    seat = sh + Vector((0.005, 0.03, 0.085))
    K.skull(P + "_Skull", P, seat, scale=0.55, M=Matrix.Rotation(0.25, 3, "Y") @ Matrix.Rotation(-0.15, 3, "X"))
    pin = K.spikes(P + "_Pin", [(seat + Vector((0.0, 0.0, 0.09)), Vector((0.05, 0.0, -1.0)))], length=0.17, r=0.008)
    straps = []
    for x in (-1, 1):                         # from each cheek of the skull down onto the shoulder
        a = seat + Vector((0.04 * x, -0.015, -0.025))
        b = sh + Vector((0.05 * x + 0.01, 0.02, 0.02))
        pts = [a.lerp(b, k / 8) + Vector((0.012 * x * math.sin(math.pi * k / 8), 0.0, 0.0)) for k in range(9)]
        straps.append((pts, [0.0055] * 9, 0.6))
    st = K.tube(P + "_Straps", straps, segs=6)
    st.data.materials.append(M.make("leather"))
    pin.data.materials.append(M.make("ivory", IVORY))
    K.join(P + "_Skull", [bpy.data.objects[P + "_Skull"], pin, st])
    # a crest of bone spikes along the skull, back-swept; spurs on the knees and elbows
    # a fused bone crest: a low, irregular keel grown out of the skull along its sagittal line, forehead to crown, and two
    # shorter plates beside it; spurs at the knees and elbows
    top = (J["head"] + J["head-2"]) / 2
    rng = [0.007, 0.012, 0.017, 0.013, 0.019, 0.015, 0.011, 0.016, 0.012, 0.008]
    keel, side_l, side_r = [], [], []
    for i, rr in enumerate(rng):
        a = -0.15 + 1.7 * i / (len(rng) - 1)
        keel.append(top + Vector((0.002 * math.sin(i * 1.7), 0.098 * math.sin(a) - 0.008, 0.098 * math.cos(a) - 0.012)))
    for i in range(5):
        a = 0.35 + 0.8 * i / 4
        for s_, lst in ((1, side_l), (-1, side_r)):
            lst.append(top + Vector((s_ * 0.034, 0.09 * math.sin(a) - 0.006, 0.09 * math.cos(a) - 0.02)))
    lat = [(1, 0, 0)] * 10
    crest = K.tube(P + "_Keel", [(keel, rng, 0.72, lat), (side_l, [0.005, 0.009, 0.011, 0.008, 0.005], 0.7, lat[:5]),
                                  (side_r, [0.004, 0.008, 0.01, 0.009, 0.005], 0.7, lat[:5])], segs=8)
    pts = []
    for sd, s in (("l", 1), ("r", -1)):
        pts.append((J[sd + "-knee"] + Vector((0, -0.06, 0.0)), Vector((s * 0.2, -1, 0.5))))
        pts.append((J[sd + "-elbow"] + Vector((0, 0.03, 0.0)), Vector((s * 0.3, 1, -0.2))))
    K.spikes(P + "_Crest", pts, length=0.085, r=0.011, curl=-0.015)
    K.join(P + "_Crest", [bpy.data.objects[P + "_Crest"], crest])
    # its spine worn outside: a vertebra and its spinous process down the back, neck to sacrum
    b = bpy.data.objects[P + "_Body"]
    vb = []
    z = J["neck"].z - 0.01
    while z > J["pelvis"].z + 0.02:
        ys = [v.co.y for v in b.data.vertices if abs(v.co.x) < 0.02 and abs(v.co.z - z) < 0.012]
        if ys:
            vb.append((Vector((0.0, max(ys) - 0.006, z)), Vector((0, 1.0, -0.45))))
        z -= 0.04
    K.spikes(P + "_Spine", vb, length=0.05, r=0.016, segs=6, curl=-0.006)
    K.join(P + "_Crest", [bpy.data.objects[P + "_Crest"], bpy.data.objects[P + "_Spine"]])
    K.garment_tube(P + "_Rag", P, J["pelvis"].z + 0.06, J["pelvis"].z - 0.24, flare=0.08, tear=1.8, holes=1.5, seed=9.0, cinch=0.99)
    K.relax_edges(P + "_Rag")
    M.assign(bpy.data.objects[P + "_Rag"], "worn_cloth", RAG)
    K.bandages(P + "_Sinew", P, (("elbow", "hand", 0.8, 0.97), ("knee", "ankle", 0.84, 0.97)), width=0.016, overlap=0.2, tails=1, seed=6.0)
    for nm in ("Ribs", "Plates", "Crest"):
        M.assign(bpy.data.objects[P + "_" + nm], "ivory", IVORY)
    sk = bpy.data.objects[P + "_Skull"]
    sk.data.materials[0] = M.make("ivory", IVORY)        # the skull's own slot (the pin and straps keep theirs)
    return [P + "_Rag", P + "_Sinew"], {}


def gear_binders(K, P):
    """Bone pieces ride one bone each (rigid like bone): the ribs the upper chest, plates their limb, the trophy the
    left shoulder, crest spikes the head, spurs their joint."""
    J = K.joints_v(P)
    limb = K.nearest_bone(["UpperChest", "Hips", "LeftShoulder", "RightShoulder", "LeftLowerArm", "RightLowerArm",
                           "LeftLowerLeg", "RightLowerLeg", "LeftUpperLeg", "RightUpperLeg"])

    def plate(p):
        for sd, side in (("l", "Left"), ("r", "Right")):
            kn, an, el, ha = J[sd + "-knee"], J[sd + "-ankle"], J[sd + "-elbow"], J[sd + "-hand"]
            if (p - (kn + (an - kn) * 0.45)).length < 0.16 and p.z < kn.z + 0.02:
                return side + "LowerLeg"
            if (p - kn).length < 0.09:
                return side + "LowerLeg"
            if (p - (el + (ha - el) * 0.5)).length < 0.15:
                return side + "LowerArm"
            if (p - J[sd + "-shoulder"]).length < 0.16 and p.z > J["spine-1"].z - 0.05:
                return side + "UpperArm"
        return "Hips" if p.z < J["pelvis"].z + 0.2 else limb(p)

    def crest(p):
        if p.z > J["neck"].z + 0.05:
            return "Head"
        if abs(p.x) < 0.05 and p.y > J["spine-2"].y and p.z > J["pelvis"].z - 0.02:      # the vertebrae
            for z, bn in ((J["neck"].z - 0.03, "Neck"), (J["spine-1"].z, "UpperChest"), (J["spine-2"].z, "Chest"), (J["spine-4"].z, "Spine")):
                if p.z > z:
                    return bn
            return "Hips"
        for sd, side in (("l", "Left"), ("r", "Right")):
            if (p - J[sd + "-knee"]).length < 0.15:
                return side + "LowerLeg"
            if (p - J[sd + "-elbow"]).length < 0.15:
                return side + "LowerArm"
        return limb(p)
    return None, {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P), P + "_Ribs": lambda p: ("UpperChest" if p.z > J["spine-1"].z - 0.06 else "Chest" if p.z > J["spine-2"].z - 0.02
                                         else "Spine" if p.z > J["pelvis"].z + 0.16 else "Hips"),
                  P + "_Plates": plate, P + "_Skull": lambda p: "LeftShoulder", P + "_Crest": crest}
