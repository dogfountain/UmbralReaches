"""The Cinder Caster: a bell-founder's hollowed from the Founder's Pits, heavy and soot-black, its throat swollen with
slag. A smith, not a spitter with a tint: a burnt leather apron (a bib on the chest, a skirt simulated to the knees)
with straps over the shoulders, scorched leather guards on the forearms, the shoulders and upper back crusted in cooled
slag cracked through with ember (an emission bake), smoked goggles pushed up on the brow, an iron cradle round the throat
that holds spitter.gd's swelling sac (Prop_sac; cinder_caster.gd tints it orange), and a long iron ladle of molten slag in
the right fist, its bowl near the ground.
Built by tools/blender/aaa_char.py with the kit (tools/blender/aaa/live_kit.py)."""
import math

import bpy
import numpy as np
from mathutils import Vector

import robed as R

PREFIX = "CC"
MACRO = {"gender": 1.0, "age": 0.55, "muscle": 0.72, "weight": 0.62, "height": 0.62, "proportions": 0.4}
TARGETS = {
    "neck/measure-neck-circ-incr": 0.8, "neck/neck-trans-forward": 0.5, "neck/measure-neck-height-decr": 0.5,
    "head/head-age-incr": 0.6, "head/head-fat-decr": 0.4, "chin/chin-width-incr": 0.6, "chin/chin-prominent-incr": 0.5,
    "nose/nose-scale-horiz-incr": 0.4, "nose/nose-hump-incr": 0.6, "nose/nose-flaring-incr": 0.6,
    "mouth/mouth-angles-down": 0.6, "mouth/mouth-scale-horiz-incr": 0.3, "eyebrows/eyebrows-trans-forward": 0.8,
    "forehead/forehead-nubian-incr": 0.5, "torso/torso-scale-horiz-incr": 0.3, "torso/torso-muscle-dorsi-incr": 0.6,
    "torso/torso-vshape-incr": 0.4, "stomach/stomach-pregnant-incr": 0.25, "arms/measure-lowerarm-length-incr": 0.2,
}
for _s in ("l", "r"):
    TARGETS.update({f"arms/{_s}-lowerarm-muscle-incr": 0.8, f"arms/{_s}-upperarm-muscle-incr": 0.5,
                    f"hands/{_s}-hand-scale-incr": 0.6, f"hands/{_s}-hand-fingers-diameter-incr": 0.6,
                    f"eyes/{_s}-eye-bag-incr": 0.6, f"eyes/{_s}-eye-scale-decr": 0.3,
                    f"cheek/{_s}-cheek-bones-incr": 0.5, f"ears/{_s}-ear-scale-decr": 0.3})
STARVE = 0.18
SKIN = 1.35
SKIN_TONE = ((0.03, 0.026, 0.024), (0.14, 0.11, 0.095))
GLOW = (1.0, 0.4, 0.1)
EMBER = (1.0, 0.36, 0.06)
BODY_TEX = 2048
GEAR_TEX = 2048
GEAR_EMIT = True
GLOW_PARTS = {"Molten": ((1.0, 0.3, 0.04), 1.2)}
LEATHER = ("leather", ((0.05, 0.03, 0.02), (0.17, 0.1, 0.06)))
MATERIALS = {"Breeches": ("robe", ((0.07, 0.055, 0.04), (0.13, 0.1, 0.075))), "Ties": LEATHER, "Apron": LEATHER, "Bib": LEATHER, "Straps": LEATHER, "Guards": ("leather", ((0.04, 0.025, 0.018), (0.13, 0.08, 0.05))),
             "Slag": "slag", "Goggles": "iron", "Cradle": "iron", "Ladle": "iron", "Claws": "claw"}
# photoscanned detail over the previews (scan_mats.py): part -> (ambientCG set, tiles per metre, bump[, colour mix])
SCAN = {"High": ("Leather008", 12.0, 0.4, 0.3), "Apron": ("Leather030", 4.0, 0.8), "Bib": ("Leather030", 4.0, 0.8),
        "Straps": ("Leather037", 6.0, 0.6), "Guards": ("Leather037", 5.0, 0.7), "Ties": ("Leather037", 6.0, 0.5),
        "Breeches": ("Fabric019", 5.0, 0.7), "Goggles": ("Metal041A", 8.0, 0.5), "Cradle": ("Metal055A", 5.0, 0.6),
        "Ladle": ("Metal064", 6.0, 0.6)}
RATIOS = {"Body": 0.35, "Apron": 0.14, "Breeches": 0.3, "Ties": 1.0, "Bib": 0.3, "Straps": 1.0, "Guards": 0.3, "Slag": 0.3, "Goggles": 1.0, "Cradle": 1.0,
          "Ladle": 1.0, "Molten": 1.0, "Claws": 0.5, "Eyes": 0.45}
LADLE_AXIS = Vector((0.0, 1.0, 0.0))                   # the shaft runs back from the fist at rest (down when the arm rises)


def extra(P, N, J):
    """Burn scars: shallow puckered pits over the forearms, chest and face."""
    rng = np.random.default_rng(17)
    D = np.zeros(len(P))
    for _ in range(60):
        c = P[rng.integers(len(P))]
        r = rng.uniform(0.006, 0.02)
        d = np.linalg.norm(P - c, axis=1)
        D += -0.0012 * np.exp(-(d / r) ** 2) + 0.0006 * np.exp(-((d - r) / (r * 0.4)) ** 2)
    return D


def _sac_at(P):
    j = R.J(P)
    Q, _ = _body(P)
    z = j["neck"][2] - 0.075
    band = Q[(np.abs(Q[:, 2] - z) < 0.012) & (np.abs(Q[:, 0]) < 0.03)]
    return Vector((0.0, float(band[:, 1].min()) - 0.045, z))


def _body(P):
    b = bpy.data.objects[P + "_Body"]
    a = np.empty(len(b.data.vertices) * 3)
    b.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3), None


def gear(K, P):
    import bmesh
    j = R.Jv(P)
    jn = R.J(P)
    K.eyes(P, radius=0.0105)
    K.claws(P, length=0.016, curl=0.006)
    pel, kn, clav = j["pelvis"].z, j["l-knee"].z, j["l-clavicle"].z
    waist = pel + 0.08
    # the apron: a skirt simulated to the knees, front half kept; a bib fitted on the chest; straps over the shoulders
    K.drape(P + "_Apron", P, waist, kn - 0.06, margin=0.018, include_arms=False, flare=0.05, tear=0.35, holes=0.25,
            seed=3.0, front=0.035, rings=30, bending=0.5, mass=0.5)
    K.detail(bpy.data.objects[P + "_Apron"], "leather", 0.002)
    Q, _ = _body(P)
    cy = float((Q[(np.abs(Q[:, 2] - (clav - 0.12)) < 0.02) & (np.abs(Q[:, 0]) < 0.15)][:, 1].max()
                + Q[(np.abs(Q[:, 2] - (clav - 0.12)) < 0.02) & (np.abs(Q[:, 0]) < 0.15)][:, 1].min()) / 2)

    def keep_bib(C, CN, Jd):
        return (C[:, 1] < cy - 0.02) & (C[:, 2] > waist - 0.02) & (C[:, 2] < clav - 0.04) & (np.abs(C[:, 0]) < 0.12 + 0.03 * (clav - C[:, 2]))
    K.shell(P + "_Bib", P, keep_bib, lambda Pv, N, Jd: K.along(N, 0.01), thickness=0.005, smooth=2, cuts=1)
    K.detail(bpy.data.objects[P + "_Bib"], "leather", 0.0015)
    sb = bmesh.new()
    for sx in (1, -1):
        a = Vector((sx * 0.1, cy - 0.15, clav - 0.06))
        K.strap(None, P, [a, Vector((sx * 0.12, cy - 0.05, clav + 0.07)), Vector((sx * 0.12, cy + 0.08, clav + 0.04)),
                          Vector((-sx * 0.05, cy + 0.25, (clav + waist) / 2)), Vector((-sx * 0.15, cy + 0.2, waist + 0.01))],
                width=0.035, off=0.004, thick=0.005, steps=50, bm=sb)
    K.strap(None, P, K.body_ring(P, waist + 0.005, 0.0, 0.3), width=0.045, off=0.006, thick=0.007, steps=64, closed=True, bm=sb)
    K.mesh_obj(P + "_Straps", sb, smooth=False)
    K.detail(bpy.data.objects[P + "_Straps"], "leather")

    # forearm guards
    def keep_g(C, CN, Jd):
        dl, tl = K.seg_dist(C, Jd["l-elbow"], Jd["l-hand"])
        dr, tr = K.seg_dist(C, Jd["r-elbow"], Jd["r-hand"])
        return ((dl < 0.07) & (tl > 0.3) & (tl < 0.88)) | ((dr < 0.07) & (tr > 0.3) & (tr < 0.88))
    K.shell(P + "_Guards", P, keep_g, lambda Pv, N, Jd: K.along(N, 0.008), thickness=0.006, smooth=2)
    K.detail(bpy.data.objects[P + "_Guards"], "leather", 0.002)

    # the slag crust over the shoulders and the upper back, lumpy, cracked through with ember
    def keep_s(C, CN, Jd):
        back = C[:, 1] > Jd["spine-1"][1] - 0.03
        caps = (np.linalg.norm(C - Jd["l-shoulder"], axis=1) < 0.09) | (np.linalg.norm(C - Jd["r-shoulder"], axis=1) < 0.09)
        band = (C[:, 2] > Jd["spine-1"][2] - 0.08) & (C[:, 2] < Jd["neck"][2] - 0.03) & (np.abs(C[:, 0]) < 0.24)
        return (back & band) | (caps & (C[:, 2] > Jd["l-shoulder"][2] - 0.04))

    def disp_s(Pv, N, Jd):
        from mathutils import noise
        lump = np.array([noise.noise(Vector(p) * 18.0) for p in Pv])
        return K.along(N, 0.016 + 0.008 * lump)
    K.shell(P + "_Slag", P, keep_s, disp_s, thickness=0.01, smooth=2, cuts=1,
            kill=lambda c, Jd: __import__("mathutils").noise.noise(Vector(c) * 9.0) > 0.42)
    K.detail(bpy.data.objects[P + "_Slag"], "slag")
    # smoked goggles pushed up on the brow, on a strap round the head
    eye = (j["l-eye"] + j["r-eye"]) / 2
    gm = bmesh.new()
    zb = eye.z + 0.05
    K.strap(None, P, K.body_ring(P, zb, 0.0, 0.12), width=0.022, off=0.003, thick=0.004, steps=48, closed=True, bm=gm)
    Qh = Q[(np.abs(Q[:, 2] - zb) < 0.01) & (np.abs(Q[:, 0]) < 0.05)]
    fy = float(Qh[:, 1].min()) if len(Qh) else eye.y
    for sx in (1, -1):
        c = Vector((sx * 0.032, fy - 0.004, zb + 0.003))
        K.lathe_bm(gm, [(0.0, -0.002), (0.019, 0.0), (0.021, 0.012), (0.017, 0.018), (0.0, 0.016)], c, (0, -1, 0.35), segs=14)
    K.tube_bm(gm, [Vector((0.013, fy - 0.01, zb + 0.004)), Vector((0, fy - 0.014, zb + 0.006)), Vector((-0.013, fy - 0.01, zb + 0.004))], 0.003, sides=5)
    K.mesh_obj(P + "_Goggles", gm)
    # the throat cradle for the sac
    sac = _sac_at(P)
    nz = jn["neck"][2] - 0.04
    cm = bmesh.new()
    ring = K.body_ring(P, nz, 0.012, 0.11)
    K.tube_bm(cm, ring, 0.01, sides=6, closed=True)
    arc = [sac + Vector((0.095 * math.sin(a), 0.03 * (1 - math.cos(a)), -0.07 + 0.03 * (1 - math.cos(a)))) for a in np.linspace(-1.5, 1.5, 15)]
    K.tube_bm(cm, arc, 0.009, sides=6)
    for a in (-1.5, 1.5):
        p = arc[0] if a < 0 else arc[-1]
        q = Vector((math.copysign(max(abs(r.x) for r in ring) * 0.8, a), sum(r.y for r in ring) / len(ring) - 0.05, nz))
        K.tube_bm(cm, [p, p.lerp(q, 0.5) + Vector((0, 0, 0.01)), q], 0.008, sides=6)
    K.mesh_obj(P + "_Cradle", cm)
    K.detail(bpy.data.objects[P + "_Cradle"], "iron")
    # the ladle: an iron shaft back from the fist, bent at its end into a deep bowl of molten slag
    g, a = R.grip(P), LADLE_AXIS
    lm = bmesh.new()
    end = g + a * 0.4
    K.tube_bm(lm, [g - a * 0.08, g, g + a * 0.4, end, end + a * 0.05 + Vector((0, 0, -0.02))], [0.013, 0.012, 0.011, 0.01, 0.01], sides=8)
    K.lathe_bm(lm, [(0.016, -0.12), (0.019, -0.1), (0.016, -0.085)], g, a, segs=10, cap=False)
    bowl_c = end + a * 0.08 + Vector((0, 0, -0.04))
    bax = Vector((0, -1, 0))                    # the bowl opens forward at rest (up when the shaft hangs)
    K.lathe_bm(lm, [(0.0, -0.05), (0.04, -0.045), (0.062, -0.025), (0.07, 0.0), (0.072, 0.012), (0.066, 0.014),
                    (0.06, 0.0), (0.05, -0.02), (0.0, -0.035)], bowl_c, bax, segs=20)
    K.mesh_obj(P + "_Ladle", lm)
    K.detail(bpy.data.objects[P + "_Ladle"], "iron")
    mm = bmesh.new()
    K.blob_bm(mm, bowl_c + bax * 0.004, (0.058, 0.012, 0.058), segs=16, rings=6, lumpy=0.15, seed=2.0)
    K.mesh_obj(P + "_Molten", mm)
    # breeches of heavy canvas from the waist to below the knee (the apron covers only the front), torn at the hem
    def keep_br(C, CN, Jd):
        return (C[:, 2] > kn - 0.09) & (C[:, 2] < waist + 0.01) & (np.abs(C[:, 0]) < 0.26)
    br = K.shell(P + "_Breeches", P, keep_br, lambda Pv, N, Jd: K.along(N, 0.007), thickness=0, smooth=2, sub=0, cuts=1)
    from mathutils import noise as nz
    K.tear_field(br, lambda p: (p.z - (kn - 0.07 + 0.025 * nz.noise(Vector((p.x * 25, p.y * 25, 3.0))))) * 8.0, seed=5.0)
    so = br.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.004
    so.offset = 1.0
    sb2 = br.modifiers.new("sub", "SUBSURF")
    sb2.levels = 1
    sb2.render_levels = 2
    K.detail(br, "cloth", 0.003, seed=6)
    # the apron's ties knotted at the small of the back, their ends hanging
    ring = K.body_ring(P, waist + 0.005, 0.012, 0.3)
    knot = max(ring, key=lambda q: q.y)
    tm = bmesh.new()
    K.blob_bm(tm, knot, (0.022, 0.014, 0.016), segs=10, rings=6, lumpy=0.2, seed=1.0)
    for sx in (1, -1):
        K.tube_bm(tm, [knot + Vector((sx * 0.01, 0.004, -0.008)), knot + Vector((sx * 0.025, 0.012, -0.07)),
                       knot + Vector((sx * 0.03, 0.016, -0.15))], [0.006, 0.005, 0.004], sides=5)
        K.tube_bm(tm, [knot + Vector((sx * 0.012, 0.0, 0.0)), knot + Vector((sx * 0.06, -0.004, 0.004))], 0.005, sides=5)
    K.mesh_obj(P + "_Ties", tm)
    K.detail(bpy.data.objects[P + "_Ties"], "leather")
    return ([P + "_Breeches", P + "_Apron", P + "_Bib", P + "_Straps", P + "_Guards", P + "_Slag"],
            {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P)})


def gear_binders(K, P):
    return None, {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P), P + "_Goggles": K.nearest_bone(["Head"]), P + "_Ties": K.nearest_bone(["Hips"]),
                  P + "_Cradle": K.nearest_bone(["UpperChest"])}


def rig_extra(K, P):
    """Prop_sac (spitter.gd's sac) on the chest; Prop_hand_r at the fist, the ladle and its slag on it."""
    K.skirt_weights(P + "_Apron", P)                  # moves as one cloth with the hips and both legs
    s = _sac_at(P)
    K.add_prop_bone("Prop_sac", "UpperChest", s, s + Vector((0, 0, 0.06)))
    g = R.grip(P)
    K.fist(P, g)
    K.add_prop_bone("Prop_hand_r", "RightHand", g, g + LADLE_AXIS * 0.08)
    K.bind_rigid({P + "_Ladle": lambda p: "Prop_hand_r", P + "_Molten": lambda p: "Prop_hand_r"})
