"""The Bulwark (core/enemy/bulwark.gd): a big, ash-grey husk-brute buried in plate behind a battered door-shield. A great
helm with an eye slit and a crest of spikes, a cuirass whose belly is lames, pauldrons (plate rides the body's weights), vambraces, greaves and knee
cops; a torn tabard and a leather belt; an iron-bound cudgel in the right fist. The door-shield (planks, iron bands and
rivets, a forged boss and spike, a grip bar in the left fist) is strapped to the outside of the left forearm, its own
mesh on a Prop_shield bone under LeftLowerArm, exported as the node
Kin_shield_hand_l, which bulwark.gd finds, takes blows on, and breaks off. Ember eyes in the slit."""
import math

import aaa_wretch_live as W

PREFIX = "BW"
MACRO = {"gender": 1.0, "age": 0.6, "muscle": 0.95, "weight": 0.8, "height": 0.62, "proportions": 0.55}
GROUND = True
TARGETS = {k: v * 0.6 for k, v in W.TARGETS.items() if k.startswith(("cheek", "eyes", "head", "mouth", "nose", "forehead"))}
TARGETS.update({"torso/measure-shoulder-dist-incr": 1.0, "torso/torso-scale-horiz-incr": 0.6, "torso/torso-vshape-incr": 0.5,
                "neck/measure-neck-circ-incr": 1.0, "stomach/stomach-pregnant-incr": 0.4, "torso/torso-scale-depth-incr": 0.5,
                "chin/chin-width-incr": 0.8, "head/head-scale-horiz-incr": 0.2})
for _s in ("l", "r"):
    TARGETS.update({f"hands/{_s}-hand-scale-incr": 0.9, f"arms/{_s}-upperarm-muscle-incr": 0.7, f"arms/{_s}-lowerarm-muscle-incr": 0.7,
                    f"legs/{_s}-upperleg-muscle-incr": 0.6, f"arms/{_s}-upperarm-shoulder-muscle-incr": 0.8})
STARVE = 0.15
SKIN = 1.3
SKIN_TONE = ((0.065, 0.065, 0.072), (0.18, 0.175, 0.18))
extra = None
GLOW = (1.0, 0.45, 0.12)
BODY_TEX = 2048
GEAR_TEX = 2048
IRON = ((0.05, 0.05, 0.055), (0.24, 0.23, 0.22))
TABARD = ((0.06, 0.035, 0.03), (0.22, 0.12, 0.08))
TREWS = ((0.035, 0.032, 0.03), (0.13, 0.115, 0.1))
MATERIALS = {"Belt": "leather", "Claws": "claw"}
RATIOS = {"Body": 0.24, "Trews": 0.4, "Boots": 0.35, "Helm": 0.28, "Armour": 0.5, "Rims": 0.28, "Tabard": 0.5, "Belt": 0.5, "Cudgel": 0.6, "Shield": 1.0,
          "Eyes": 0.45}
NODE_NAMES = {"Shield": "Kin_shield_hand_l"}
AO_SAMPLES = 12               # its gear bake is the longest of the five (a shorter one survives a busy machine)
# the review turntable stands it in its guard (the soldier clips' idle, the left fist closed on the shield's grip): at rest
# (the A-pose, palms down) the shield lies along the top of the forearm, as a strapped shield does with the arm out
REVIEW_POSE = {"action": "soldier_idle", "curl": {"Left": 1.1, "Right": 0.9}}


def gear(K, P):
    import bmesh
    import bpy
    from mathutils import Vector
    import aaa_mats as M
    J = K.joints_v(P)
    neck, pel = J["neck"], J["pelvis"]
    sh = abs(J["l-shoulder"].x)
    ez = J["l-eye"].z
    K.eyes(P, radius=0.011, sink=0.0)
    # the great helm: a closed shell over the head flaring to a bevor at the neck, a slit at the eyes, a crest
    K.hood(P + "_Helm", P, drop=0.05, back=0.03, offset=0.014, puff=0.012, flare=0.6, face=(1e-4, 1e-4), point=0.0,
           folds=0.0, tear=0.0, holes=0.0, smooth=30, thickness=0.009, loose=1.0, cowl=(1.12, 1.1, 1.12))
    h = bpy.data.objects[P + "_Helm"]
    h.modifiers["solid"].offset = -1.0
    bm = bmesh.new()
    bm.from_mesh(h.data)
    hy = J["head"].y
    kill = [f for f in bm.faces if (lambda c: c.y < hy - 0.03 and abs(c.z - (ez + 0.002)) < 0.0085 and abs(c.x) < 0.068 and abs(c.x) > 0.006)(f.calc_center_median())]
    kill += [f for f in bm.faces if (lambda c: c.y < hy - 0.05 and abs(c.x) < 0.035 and -0.075 < c.z - ez < -0.03 and
                                    (int((c.z - ez) * 140) % 2 == 0) and abs(c.x) > 0.008)(f.calc_center_median())]   # breaths
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(h.data)
    bm.free()
    K.relax_edges(P + "_Helm", passes=4, factor=0.5)
    top = (J["head"] + J["head-2"]) / 2
    pts = []
    for i in range(9):
        a = -0.45 + 2.0 * i / 8
        pts.append((top + Vector((0, 0.115 * math.sin(a) - 0.005, 0.115 * math.cos(a) - 0.01)), Vector((0, math.sin(a) + 0.5, math.cos(a) + 0.4))))
    comb = []
    for i in range(12):
        a = -0.55 + 2.0 * i / 11
        comb.append(top + Vector((0, 0.128 * math.sin(a) - 0.005, 0.128 * math.cos(a) - 0.01)))
    lat = [(1, 0, 0)] * 12
    rr = [0.008 + 0.012 * math.sin(math.pi * i / 11) for i in range(12)]
    cm = K.tube(P + "_Crest", [(comb, rr, 0.75, lat)], segs=8)        # a low comb: a forged ridge down the crown
    bmc = bmesh.new()
    bmc.from_mesh(cm.data)
    for i in range(1, 11, 2):                                       # rivets along its foot
        for sx in (-1, 1):
            m = bmesh.ops.create_uvsphere(bmc, u_segments=6, v_segments=4, radius=0.006)
            for v in m["verts"]:
                v.co = comb[i] + Vector((sx * 0.016, 0, 0)) + v.co * Vector((0.6, 1.0, 1.0))
    bmc.to_mesh(cm.data)
    bmc.free()
    # plate: the cuirass (its belly in lames), pauldrons, vambraces, greaves, knee cops
    cz = J["spine-2"].z
    cu = K.hard_plate(P + "_Cuirass", P, Vector((0, J["spine-2"].y, cz + 0.02)), 0.42, offset=0.03, thickness=0.012, bevel=0.003,
                      keep=lambda c: abs(c.x) < sh * 0.93 and pel.z + 0.06 < c.z < neck.z - 0.03, smooth=30)
    bm = bmesh.new()
    bm.from_mesh(cu.data)
    fy = J["spine-2"].y
    for v in bm.verts:                       # a forged breastplate: the medial ridge down the front, the chest domed
        if v.co.y < fy:
            v.co.y -= 0.011 * math.exp(-(v.co.x / 0.028) ** 2) * min(1.0, max(0.0, (v.co.z - (cz - 0.05)) / 0.1))
            v.co.y -= 0.012 * math.exp(-((v.co.z - (cz + 0.12)) / 0.12) ** 2) * math.exp(-(v.co.x / 0.16) ** 2)
    kill = [f for f in bm.faces if (lambda c: c.z < cz - 0.02 and ((cz - 0.02 - c.z) / 0.055) % 1.0 > 0.86)(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(cu.data)
    bm.free()
    parts = [cu]
    for sd, s in (("l", 1), ("r", -1)):
        sj, el, ha, kn, an = (J[sd + "-" + n] for n in ("shoulder", "elbow", "hand", "knee", "ankle"))
        # pauldrons domed (lifted most at their crown), a lame under each
        parts.append(K.hard_plate(P + "_Pa%s1" % sd, P, sj + Vector((s * 0.035, 0.0, 0.05)), 0.15, offset=0.05, thickness=0.012, smooth=14,
                                  falloff=2.6, keep=lambda c, z0=sj.z: c.z > z0 - 0.12))
        parts.append(K.hard_plate(P + "_Pa%s2" % sd, P, sj + Vector((s * 0.07, 0.0, -0.03)), 0.12, offset=0.03, thickness=0.01, smooth=12,
                                  falloff=2.0, keep=lambda c, x0=sh: abs(c.x) > x0 * 0.95))
        parts.append(K.hard_plate(P + "_Va%s" % sd, P, el + (ha - el) * 0.55, 0.11, offset=0.016, thickness=0.009, smooth=10))
        parts.append(K.hard_plate(P + "_Gr%s" % sd, P, kn + (an - kn) * 0.45 + Vector((0, -0.04, 0)), 0.16, offset=0.016, thickness=0.01, smooth=10,
                                  keep=lambda c, k=kn: c.y < k.y + 0.01 and c.z < k.z - 0.03))
        parts.append(K.hard_plate(P + "_Kn%s" % sd, P, kn + Vector((0, -0.05, 0.01)), 0.075, offset=0.022, thickness=0.01, smooth=10,
                                  falloff=2.5, keep=lambda c, k=kn: c.y < k.y - 0.01))
    rims = []
    for o in parts:
        K.relax_edges(o.name, passes=14, factor=0.6)
        # every plate and lame reads as forged plate: a rolled rim along its edges and rivets set in from it
        rims.append(K.rolled_edge(o.name + "_Rim", o, r=0.0035, rivet_every=0.05 if "Cuirass" in o.name else 0.04))
    arm_o = K.join(P + "_Armour", parts + [bpy.data.objects[P + "_Crest"]])
    rim_o = K.join(P + "_Rims", rims)            # its own part: no subdivision on rims and rivets (the bake's memory)
    rim_o.data.materials.clear()
    rim_o.data.materials.append(M.make("forged", IRON))
    for m in list(arm_o.modifiers):
        arm_o.modifiers.remove(m)
    so = arm_o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.011
    so.offset = -1.0          # inward: the game shell is the plate's face (outward, the bake's rays met the inside first)
    bv = arm_o.modifiers.new("bevel", "BEVEL")         # rolled, rounded edges, not cut card
    bv.width = 0.004
    bv.segments = 3
    bv.limit_method = "ANGLE"
    sb = arm_o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    for nm in ("Helm", "Armour"):
        M.assign(bpy.data.objects[P + "_" + nm], "forged", IRON)
    waist = pel.z + 0.1
    K.garment_tube(P + "_Tabard", P, waist, J["l-knee"].z - 0.04, flare=0.17, tear=1.0, holes=0.6, seed=12.0, cinch=1.03, frames=140)
    K.relax_edges(P + "_Tabard")
    M.assign(bpy.data.objects[P + "_Tabard"], "worn_cloth", TABARD)
    K.torso_band(P + "_Belt", P, waist - 0.005, waist + 0.005, turns=1.05, width=0.06, slack=0.03, sag=0.0, seed=2.0)
    # under the plate: quilted trousers (chausses) down to the boots, and boots of hard leather with sabatons over them
    tr = [K.sleeve(P + "_Tr" + s, P, s, reach=0.92, slack=0.012, flare=0.012, sag=0.0, tear=0.0, chain=("upper-leg", "knee", "ankle"),
                   thickness=0.004) for s in ("l", "r")]
    K.join(P + "_Trews", tr)
    M.assign(bpy.data.objects[P + "_Trews"], "worn_cloth", TREWS)
    boots = [_boot(K, P, sd) for sd in ("l", "r")]
    # the foot inside each boot drawn in toward its own centre line (a smoothed boot sits back from toe tips the body
    # would push through; nothing of the foot shows)
    body = bpy.data.objects[P + "_Body"]
    for sd in ("l", "r"):
        an, f2 = J[sd + "-ankle"], J[sd + "-foot-2"]
        a0, a1 = Vector((an.x, an.y, 0.04)), Vector((f2.x, f2.y, 0.035))
        ax = a1 - a0
        for v in body.data.vertices:
            c = v.co
            if c.z > an.z + 0.06 or abs(c.x - an.x) > 0.12 or c.y > an.y + 0.1:
                continue
            t = max(0.0, min(1.0, (c - a0).dot(ax) / ax.length_squared))
            q = a0 + ax * (t * 0.92)
            v.co = c.lerp(q, 0.45)
    body.data.update()
    bo = K.join(P + "_Boots", boots)
    bo.data.materials.clear()
    bo.data.materials.append(M.make("leather", ((0.04, 0.03, 0.022), (0.16, 0.11, 0.075))))
    bo.data.materials.append(M.make("forged", IRON))        # slot 1: the toe caps (_boot marks their faces)
    # a flanged mace in the right fist, along the thumb's way: a wooden haft, a leather grip wound round it, an iron
    # pommel, and a forged head of seven flanges round a core, a short spike on top
    from mathutils import Matrix
    palm = (J["r-hand"] + J["r-finger-3-1"]) / 2
    hd = (J["r-finger-3-1"] - J["r-hand"]).normalized()
    th = J["r-finger-1-4"] - palm
    th = (th - hd * th.dot(hd)).normalized()
    a, b = palm - th * 0.16, palm + th * 0.7
    K.staff(P + "_Haft", a, b, r=0.017, knots=0, seed=3.0)
    haft = bpy.data.objects[P + "_Haft"]
    haft.data.materials.append(M.make("wood", ((0.07, 0.045, 0.03), (0.22, 0.15, 0.09))))
    side = th.cross(hd).normalized()
    up2 = th.cross(side).normalized()
    bm = bmesh.new()
    head_c = b - th * 0.08
    K._cyl(bm, head_c - th * 0.11, head_c + th * 0.1, 0.035, 0.03, 12)
    for k in range(7):
        ang = 2 * math.pi * k / 7
        rad = side * math.cos(ang) + up2 * math.sin(ang)
        R = Matrix((rad, rad.cross(th).normalized(), th)).transposed()
        K._box(bm, head_c + rad * 0.075, (0.095, 0.012, 0.2), R, taper=0.45)     # flanges to ~25 cm across
    K._cyl(bm, head_c + th * 0.1, head_c + th * 0.16, 0.018, 0.001, 8)
    K._cyl(bm, a - th * 0.005, a - th * 0.035, 0.024, 0.016, 10)          # the pommel
    hm = K._obj(P + "_MaceHead", bm, smooth=False)
    bv = hm.modifiers.new("bevel", "BEVEL")
    bv.width = 0.002
    bv.segments = 2
    bv.limit_method = "ANGLE"
    hm.data.materials.append(M.make("forged", IRON))
    gpts = []
    for k in range(60):                                                  # the grip wrap, a leather spiral
        t = k / 59
        ang = 2 * math.pi * 7 * t
        gpts.append(a + th * (0.03 + 0.24 * t) + (side * math.cos(ang) + up2 * math.sin(ang)) * 0.0205)
    gw = K.tube(P + "_Grip", [(gpts, [0.0045] * 60, 0.5)], segs=6)
    gw.data.materials.append(M.make("leather", ((0.05, 0.035, 0.025), (0.17, 0.12, 0.08))))
    K.join(P + "_Cudgel", [haft, hm, gw])
    return [P + "_Tabard", P + "_Belt", P + "_Armour", P + "_Rims", P + "_Trews", P + "_Boots"], {}


def _boot(K, P, sd):
    """A hard leather boot round one foot, modelled, not shelled: slices from behind the heel to past the toe tip, each
    an arch over the foot's own width and height there (a flat sole under it), rounding to a closed toe cap; a shaft up
    the shin to under the trousers. Nothing of the foot shows."""
    import math
    import bmesh
    import numpy as np
    from mathutils import Vector
    J = K.joints_v(P)
    Pb = K._body_np(P)
    an, f2, kn = J[sd + "-ankle"], J[sd + "-foot-2"], J[sd + "-knee"]
    d = Vector((f2.x - an.x, f2.y - an.y, 0.0)).normalized()
    lat = Vector((-d.y, d.x, 0.0))
    heel = Vector((an.x, an.y, 0.0)) - d * 0.075
    toe = Vector((f2.x, f2.y, 0.0)) + d * 0.045
    L = (toe - heel).length
    bm = bmesh.new()
    segs, n = 18, 18
    rings = []
    foot = Pb[(Pb[:, 2] < an.z + 0.06)]
    rel = foot[:, :2] - np.array([heel.x, heel.y])
    along = rel @ np.array([d.x, d.y])
    side = rel @ np.array([lat.x, lat.y])
    for i in range(n):
        t = i / (n - 1)
        s0 = L * t
        sel = (np.abs(along - s0) < 0.015) & (np.abs(side) < 0.09)
        w = float(np.abs(side[sel]).max()) if sel.any() else 0.04
        h = float(foot[sel][:, 2].max()) if sel.any() else 0.05
        w = max(w, 0.035) + 0.014
        h = max(h, 0.04) + 0.014
        cap = 1.0 if t < 0.88 else math.sqrt(max(0.0, 1.0 - ((t - 0.88) / 0.12) ** 2))
        heelr = 1.0 if t > 0.08 else math.sqrt(max(0.0, 1.0 - ((0.08 - t) / 0.08) ** 2))
        k = max(min(cap, heelr), 0.15)
        c = heel + d * s0
        ring = []
        for j in range(segs):
            th = 2 * math.pi * j / segs
            z = max(0.0, h * (0.5 + 0.5 * math.sin(th)) * (0.55 + 0.45 * k)) + 0.002
            ring.append(bm.verts.new(c + lat * (w * k * math.cos(th)) + Vector((0, 0, z))))
        rings.append(ring)
    for i in range(n - 1):
        for j in range(segs):
            f = bm.faces.new((rings[i][j], rings[i][(j + 1) % segs], rings[i + 1][(j + 1) % segs], rings[i + 1][j]))
            if i >= int(n * 0.7) and 0 < j < segs // 2:              # the upper toe: a forged cap
                f.material_index = 1
    for ring, rev in ((rings[0], True), (rings[-1], False)):
        ctr = bm.verts.new(sum((v.co for v in ring), Vector()) / segs)
        for j in range(segs):
            f = (ring[j], ring[(j + 1) % segs], ctr)
            fc_ = bm.faces.new(tuple(reversed(f)) if rev else f)
            if not rev and j < segs // 2:
                fc_.material_index = 1
    sh = []                                   # the shaft, up the shin into the trousers
    for i in range(6):
        t = 0.02 + 0.26 * i / 5
        c = an + (kn - an) * t
        r = K._limb_r(Pb, an, kn, max(t, 0.05)) + 0.014
        sh.append([bm.verts.new(c + Vector((math.cos(2 * math.pi * j / segs), math.sin(2 * math.pi * j / segs), 0.0)) * r) for j in range(segs)])
    for i in range(5):
        for j in range(segs):
            bm.faces.new((sh[i][j], sh[i][(j + 1) % segs], sh[i + 1][(j + 1) % segs], sh[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = K._obj(P + "_Bo" + sd, bm)
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    return o


def _shield(K, P):
    """The door-shield strapped to the OUTER (dorsal) side of the left forearm, built in the rest pose in the forearm's own
    frame: its face parallel to the forearm, the forearm across its short axis (the long axis runs the thumb's way, so the
    guard holds it upright), its centre toward the elbow, standing off the forearm by the forearm's radius + the boards'
    thickness + a clearance; on its back a grip bar through the palm on two iron posts and a strap round the forearm.
    Skinned whole to the bone Prop_shield (head at the shield's centre) under LeftLowerArm: it follows the forearm rigidly."""
    import bmesh
    import bpy
    import numpy as np
    from mathutils import Vector, Matrix
    import aaa_mats as M
    from aaa import skeleton
    arm = bpy.data.objects["UmbralHumanoid"]
    J = K.joints_v(P)
    el, ha = J["l-elbow"], J["l-hand"]
    L = (ha - el).length
    d = (ha - el).normalized()
    up = Vector((0, 0, 1))
    n = (up - d * up.dot(d)).normalized()                     # the forearm's back (palms down at rest)
    u = n.cross(d)
    if u.y > 0:                                                # the thumb's way (forward, -Y, at rest)
        u = -u
    R = Matrix((d, -n, u)).transposed()                       # planks' local x across, -y its face, z its long axis
    Pb = np.empty(len(bpy.data.objects[P + "_Body"].data.vertices) * 3)
    bpy.data.objects[P + "_Body"].data.vertices.foreach_get("co", Pb)
    r = max(K._limb_r(Pb.reshape(-1, 3), el, ha, t) for t in (0.2, 0.4, 0.6, 0.8))
    w, ht, th = 0.55, 0.95, 0.036
    c = el + d * (L * 0.42) + n * (r + th / 2 + 0.03)
    print("AAA_BULWARK forearm r %.3f, shield centre %s" % (r, tuple(round(x, 3) for x in c)))
    o = K.planks(P + "_Shield", w, ht, t=th, boards=5, gap=0.007, bands=(0.14, 0.5, 0.86), curve=0.02, seed=5.0, M=R, at=c)
    o.data.materials.append(M.make("wood", ((0.08, 0.055, 0.035), (0.26, 0.18, 0.11))))
    o.data.materials.append(M.make("forged", ((0.05, 0.05, 0.055), (0.24, 0.23, 0.22))))
    # a forged iron boss at its heart, a spike through it
    bm = bmesh.new()
    m = bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=10, radius=1.0)
    bmesh.ops.delete(bm, geom=[v for v in m["verts"] if v.co.z < -0.05], context="VERTS")
    boss_at = c + n * (th / 2 + 0.002) + u * 0.04
    Rb = Matrix((d, u, n)).transposed()
    for v in bm.verts:
        v.co = boss_at + Rb @ Vector((v.co.x * 0.085, v.co.y * 0.085, max(v.co.z, 0.0) * 0.045))
    boss = K._obj(P + "_ShieldBoss", bm)
    boss.data.materials.append(M.make("forged", ((0.05, 0.05, 0.055), (0.24, 0.23, 0.22))))
    sp = K.spikes(P + "_ShieldNail", [(boss_at + n * 0.04, n)], length=0.1, r=0.014)
    sp.data.materials.append(M.make("forged", ((0.05, 0.05, 0.055), (0.24, 0.23, 0.22))))
    # the grip: a bar across the palm (along the long axis) on two posts from the boards' back; a strap at the forearm
    palm = (J["l-hand"] + J["l-finger-3-1"]) / 2
    bm = bmesh.new()
    back = (c - palm).dot(n) - th / 2
    for k in (-1, 1):
        K._cyl(bm, palm + u * (0.065 * k) - n * 0.004, palm + u * (0.065 * k) + n * back, 0.008, 0.008, 6)
    K._cyl(bm, palm - u * 0.075 - n * 0.004, palm + u * 0.075 - n * 0.004, 0.011, 0.011, 8)
    sc = el + d * (L * 0.3)
    ring = 16
    for i in range(ring):
        a0, a1 = 2 * math.pi * i / ring, 2 * math.pi * (i + 1) / ring
        p0 = sc + (n * math.cos(a0) + u * math.sin(a0)) * (r + 0.008)
        p1 = sc + (n * math.cos(a1) + u * math.sin(a1)) * (r + 0.008)
        K._box(bm, (p0 + p1) / 2, ((p1 - p0).length + 0.004, 0.006, 0.03), Matrix((p1 - p0, (p0 + p1) / 2 - sc, d)).transposed().normalized())
    K._cyl(bm, sc + n * (r + 0.008), sc + n * ((c - sc).dot(n) - th / 2), 0.014, 0.014, 6)
    g = K._obj(P + "_ShieldGrip", bm)
    g.data.materials.append(M.make("leather"))
    K.join(P + "_Shield", [o, boss, sp, g])
    skeleton.add_extra(arm, "Prop_shield", "LeftLowerArm", c, c + u * 0.25)
    return o


def gear_binders(K, P):
    _shield(K, P)

    return None, {P + "_Eyes": K.eye_bone, P + "_Helm": lambda p: "Head",
                  P + "_Cudgel": lambda p: "RightHand", P + "_Shield": lambda p: "Prop_shield"}


def after_bind(K, P):
    K.smooth_weights(P + "_Tabard", 0.5, 4)
