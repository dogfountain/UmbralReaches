"""The Husk (core/enemy/husk.gd): a heavy hollowed labourer, a gravedigger's corpse that got up. Broad, thick-necked,
a vast gut split and stitched shut that leaks ember light along the seam, heavy labourer's hands; grey flesh gone
loose over the muscle; burial linen wound round its chest, a torn sackcloth kilt and rope girdle, linen on the
forearms and shins, a gravedigger's spade strapped across its back, an ember-knot wound between the shoulder blades
(husk.gd's weak point: chest socket + (0, .04, .16)), ember eyes."""
import numpy as np

import aaa_wretch_live as W

PREFIX = "HU"
MACRO = {"gender": 1.0, "age": 0.7, "muscle": 0.6, "weight": 0.95, "height": 0.42, "proportions": 0.3}
GROUND = True
TARGETS = {k: v * 0.75 for k, v in W.TARGETS.items() if not k.startswith(("stomach", "torso", "arms", "legs"))
           and "fat" not in k and "muscle" not in k}
TARGETS.update({
    "stomach/stomach-pregnant-incr": 1.0, "stomach/stomach-navel-down": 0.6, "torso/measure-waist-circ-incr": 1.0,
    "torso/torso-scale-depth-incr": 0.6, "torso/measure-bust-circ-incr": 0.5, "hip/hip-scale-horiz-incr": 0.4,
    "neck/neck-double-incr": 0.6, "torso/measure-shoulder-dist-incr": 0.6, "neck/measure-neck-circ-incr": 0.6,
    "neck/neck-trans-forward": 0.6, "torso/torso-scale-horiz-incr": 0.35, "torso/torso-muscle-dorsi-incr": 0.6,
    "torso/torso-vshape-decr": 0.4, "head/head-scale-horiz-incr": 0.2, "chin/chin-width-incr": 0.6,
    "chin/chin-jaw-drop-incr": 0.6, "mouth/mouth-angles-down": 1.0, "nose/nose-flaring-incr": 0.5,
    "nose/nose-compression-compress": 0.6, "eyebrows/eyebrows-trans-down": 0.8, "head/head-fat-decr": 0.4,
})
for _s in ("l", "r"):
    TARGETS.update({f"hands/{_s}-hand-scale-incr": 0.8, f"hands/{_s}-hand-fingers-diameter-incr": 0.8,
                    f"arms/{_s}-lowerarm-muscle-incr": 0.6, f"arms/{_s}-upperarm-shoulder-muscle-incr": 0.5,
                    f"arms/{_s}-upperarm-fat-incr": 0.6, f"legs/{_s}-upperleg-fat-incr": 0.6, f"legs/{_s}-lowerleg-fat-incr": 0.4,
                    f"cheek/{_s}-cheek-volume-decr": 0.6, f"eyes/{_s}-eye-bag-incr": 1.0, f"eyes/{_s}-eye-push1-in": 0.7})
STARVE = 0.5
SKIN = 1.35
SKIN_TONE = ((0.07, 0.072, 0.08), (0.19, 0.18, 0.175))
GLOW = (1.0, 0.42, 0.1)
BODY_TEX = 2048
GEAR_TEX = 2048
LINEN = ((0.08, 0.072, 0.06), (0.22, 0.2, 0.165))
SKIN_KIND = "wet_skin"
KILT = ((0.06, 0.05, 0.04), (0.2, 0.17, 0.13))
MATERIALS = {"Belt": "rope", "Claws": "claw", "Spade": "wood", "Strap": "leather"}
GEAR_CAGE = 0.008
GEAR_RAY = 0.06               # the mantle's folds: a decimated fold sits further from its high than plate does
RATIOS = {"Body": 0.4, "Hood": 0.65, "Linen": 0.4, "Kilt": 0.5, "Belt": 0.16, "Wraps": 0.3, "Spade": 0.7, "Strap": 0.5,
          "Claws": 0.5, "Eyes": 0.5}


def _seam(J):
    """The gut's seam: sternum to below the navel, a little crooked (points along it, body space)."""
    top = np.array([0.0, 0.0, J["spine-2"][2] + 0.05])
    bot = np.array([0.0, 0.0, J["pelvis"][2] + 0.03])
    return [top + (bot - top) * t + np.array([0.018 * np.sin(t * 5.0), 0.0, 0.0]) for t in np.linspace(0, 1, 40)]


def extra(P, N, J):
    """The stitched gut (a pinched seam, the stitches across it, the flesh puckered round), a second scar round the
    side, and the ember-knot's crater between the shoulder blades."""
    x, y, z = P.T
    D = np.zeros(len(P))
    front = y < J["spine-2"][1] - 0.02
    S = _seam(J)
    for i, c in enumerate(S):
        dx = x - c[0]
        dz = z - c[2]
        near = np.exp(-(dz / 0.012) ** 2) * front
        D += (-0.004 * np.exp(-(dx / 0.004) ** 2) + 0.0022 * np.exp(-((np.abs(dx) - 0.009) / 0.005) ** 2)) * near
        if i % 2 == 0:   # a stitch across the seam
            D += 0.0016 * np.exp(-(dx / 0.014) ** 8) * np.exp(-(dz / 0.0028) ** 2) * front
    for t in np.linspace(0, 1, 30):     # an old cut round the left flank
        c = np.array([0.06 + 0.12 * t, J["spine-3"][1] - 0.08 + 0.12 * t, J["spine-3"][2] + 0.04 - 0.08 * t])
        D -= 0.0018 * np.exp(-(np.linalg.norm(P - c, axis=1) / 0.006) ** 2)
    # the labourer's weight gone slack: the gut's overhang crease, rolls at the flanks, the chest sagging over its crease,
    # folds at the nape and under the jaw
    pel, sp2, sp1 = J["pelvis"][2], J["spine-2"][2], J["spine-1"][2]
    ax = np.abs(x)
    under = pel + 0.07 - 0.25 * ax ** 2
    D -= 0.006 * np.exp(-((z - under) / 0.008) ** 2) * front * (ax < 0.17)
    D += 0.003 * np.exp(-((z - under - 0.018) / 0.012) ** 2) * front * (ax < 0.17)
    for zz in (sp2 - 0.02, sp2 - 0.08):
        D -= 0.0035 * np.exp(-((z - zz) / 0.007) ** 2) * np.exp(-((ax - 0.15) / 0.04) ** 2)
    pz = sp1 - 0.1 - 0.4 * (ax - 0.08) ** 2
    D -= 0.004 * np.exp(-((z - pz) / 0.007) ** 2) * front * (ax > 0.03) * (ax < 0.16)
    for zz in (J["neck"][2] - 0.01, J["neck"][2] + 0.02):
        D -= 0.0025 * np.exp(-((z - zz) / 0.005) ** 2) * (y > J["neck"][1] + 0.02) * (ax < 0.07)
    D -= 0.002 * np.exp(-((z - (J["jaw"][2] - 0.02)) / 0.005) ** 2) * (y < J["neck"][1] - 0.03) * (ax < 0.06)
    # old scars, a few stitched; the veins standing on the forearms; calluses on palms and knuckles
    rng = np.random.default_rng(11)
    for _ in range(7):
        c0 = np.array([rng.uniform(-0.15, 0.15), 0.0, rng.uniform(pel + 0.1, sp1)])
        dv = rng.normal(size=3)
        dv[1] = 0.0
        dv /= np.linalg.norm(dv)
        for t in np.linspace(-1, 1, 14):
            c = c0 + dv * t * rng.uniform(0.04, 0.08)
            dd = np.hypot(x - c[0], z - c[2])
            D -= 0.0016 * np.exp(-(dd / 0.004) ** 2) * (np.sign(y - J["spine-2"][1]) == np.sign(c0[0] + 1e-3))
    for sd in ("l", "r"):
        el, ha = J[sd + "-elbow"], J[sd + "-hand"]
        dl = ha - el
        Ln = np.linalg.norm(dl)
        tt = np.clip(((P - el) @ dl) / Ln ** 2, 0, 1)
        rel = P - (el + tt[:, None] * dl)
        rr = np.linalg.norm(rel, axis=1)
        ang = np.arctan2(rel[:, 2], rel[:, 0] * (1 if sd == "l" else -1))
        vein = np.exp(-((np.sin(ang * 3.0 + tt * 4.0) - 0.85) / 0.06) ** 2) * (rr < 0.07) * (tt > 0.1) * (tt < 0.95)
        D += 0.0009 * vein
        for f in range(2, 6):
            for seg in (1, 2):
                key = "%s-finger-%d-%d" % (sd, f, seg)
                if key in J:
                    D += 0.0012 * np.exp(-(np.linalg.norm(P - J[key], axis=1) / 0.007) ** 2)
    k = np.array([0.0, J["spine-1"][1] + 0.12, J["spine-1"][2] + 0.04])
    dk = np.linalg.norm((P - k) * np.array([1.0, 0.6, 1.0]), axis=1)
    back = y > J["spine-1"][1]
    D += (-0.014 * np.exp(-(dk / 0.04) ** 2) + 0.005 * np.exp(-((dk - 0.05) / 0.014) ** 2)) * back
    return D


def _linen(K, P, J):
    """Burial linen wound over the ribcage: four overlapping bands, each a diagonal loop that follows the trunk's own
    outline at its height (so it curves with the ribs), laid one over the last, its edges frayed (the width wanders
    fast), the last one's end hanging loose as a tail. Thin cloth, rounded by a subdivision the bake carries."""
    import math
    import bmesh
    from mathutils import Vector, noise
    bm = bmesh.new()
    z0, z1 = J["spine-2"].z + 0.01, J["spine-1"].z - 0.03
    bands = ((0.0, 0.05, z0 + 0.0, 0.085), (1.9, 0.07, z0 + 0.04, 0.08), (3.6, 0.06, z0 + 0.075, 0.08), (5.1, 0.045, z1, 0.075))
    prof = {}

    def pt(z, a, sl):
        key = round(z / 0.006)
        if key not in prof:
            prof[key] = K.trunk_profile(P, key * 0.006)
        return prof[key](a, sl)
    end = None
    for bi, (ph, tilt, zc, w) in enumerate(bands):
        steps = 110
        prev = None
        for i in range(steps + 1):
            a = -0.3 + (2 * math.pi + 0.6) * i / steps
            z = zc + tilt * math.sin(a + ph)
            ww = w * (0.8 + 0.18 * noise.noise(Vector((a * 2.0, bi * 3.3, 0.5))) + 0.1 * noise.noise(Vector((a * 19.0, bi, 2.0))))
            sl = 0.005 + 0.0028 * bi + 0.0015 * max(0.0, (a - 2 * math.pi + 0.3)) * 4
            sl += 0.003 * max(0.0, math.sin(a * 13.0 + bi * 1.7)) ** 3      # the cloth gathered in small folds
            lo, hi = pt(z - ww / 2, a, sl), pt(z + ww / 2, a, sl)
            o = Vector((math.sin(a), -math.cos(a), 0))
            ring = [bm.verts.new(lo), bm.verts.new(hi), bm.verts.new(hi + o * 0.0015), bm.verts.new(lo + o * 0.0015)]
            if prev:
                for k in range(4):
                    bm.faces.new((prev[k], prev[(k + 1) % 4], ring[(k + 1) % 4], ring[k]))
            prev = ring
            if bi == len(bands) - 1 and i == steps:
                end = ((lo + hi) / 2, (hi - lo).length, o)
    c, ww, o = end                                    # the loose tail, hanging from the last band's end
    pr = None
    for j in range(9):
        f = j / 8
        pc = c + Vector((0, 0, -0.16 * f)) + o * (0.006 + 0.012 * f)
        side = Vector((-o.y, o.x, 0)).normalized() * (ww * 0.5 * (1.0 - 0.6 * f))
        rg = [bm.verts.new(pc - side), bm.verts.new(pc + side)]
        if pr:
            bm.faces.new((pr[0], pr[1], rg[1], rg[0]))
        pr = rg
    ob = K._obj(P + "_Linen", bm)
    sb = ob.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    return ob


def gear(K, P):
    import math
    import bmesh
    import bpy
    from mathutils import Vector
    import aaa_mats as M
    J = K.joints_v(P)
    pel = J["pelvis"]
    eyes = K.eyes(P)
    K.claws(P, length=0.022, curl=0.008)
    waist = pel.z + 0.1
    _linen(K, P, J)
    M.assign(bpy.data.objects[P + "_Linen"], "worn_cloth", LINEN)
    # the burial hood it was laid out in, torn, fallen to the shoulders behind
    # the burial hood: cloth pinned at the neck, fallen onto the skull in folds, its peak drooping behind, the face
    # opening's edge held round the face
    # its mantle cut wide (flare) so the cloth sim has slack to fall over the shoulders in real folds; thick, torn
    # heavy cloth from the neck: short over the arms, long down the chest and back (vdrop: a curved hem, no slab), out
    # over the shoulder caps (arm_cut) so it falls round them; cut wide for slack, simulated into vertical folds
    K.hood(P + "_Hood", P, drop=0.13, back=0.16, offset=0.012, puff=0.03, flare=0.42, point=0.08, folds=0.02, nfold=9,
           tear=2.2, holes=0.0, seed=5.0, thickness=0.006, sim=160, loose=1.0, cowl=(1.3, 1.25, 1.3),
           pin_band=(-0.04, 0.03), bending=0.06, pin_face=True, vdrop=0.2, arm_cut=0.09)
    K.relax_edges(P + "_Hood")
    bpy.data.objects[P + "_Hood"].modifiers["solid"].offset = -1.0     # thick cloth grown inward: the bake meets its face
    M.assign(bpy.data.objects[P + "_Hood"], "worn_cloth", LINEN)
    K.garment_tube(P + "_Kilt", P, waist, pel.z - 0.4, flare=0.14, tear=1.2, holes=0.8, seed=6.0, cinch=0.99)
    K.relax_edges(P + "_Kilt")
    M.assign(bpy.data.objects[P + "_Kilt"], "worn_cloth", KILT)
    K.rope_belt(P + "_Belt", P, waist - 0.012, strands=2, thick=0.007)
    K.bandages(P + "_Wraps", P, (("elbow", "hand", 0.62, 0.98), ("knee", "ankle", 0.68, 0.96)), width=0.042, overlap=0.0, layer=0.0,
              lift=0.0012, seed=4.0)                     # edge to edge, one layer: flat strips, no stepped rolls
    M.assign(bpy.data.objects[P + "_Wraps"], "worn_cloth", LINEN)
    # the spade on its back: the blade up behind the left shoulder, the handle down to the small of the back, standing
    # off it (rigid on the upper chest: it never reaches the hips or the kilt when the spine bends)
    b = bpy.data.objects[P + "_Body"]

    def back_y(z, x):
        ys = [v.co.y for v in b.data.vertices if abs(v.co.x - x) < 0.04 and abs(v.co.z - z) < 0.02]
        return max(ys) if ys else J["spine-1"].y + 0.12
    za, zh = J["neck"].z + 0.02, J["spine-2"].z + 0.02
    a = Vector((0.17, back_y(J["spine-1"].z, 0.12) + 0.07, za))
    h = Vector((-0.08, back_y(zh, -0.05) + 0.06, zh))
    K.staff(P + "_Spade", a, h, r=0.018, knots=2, seed=4.0)
    bm = bmesh.new()
    bm.from_mesh(bpy.data.objects[P + "_Spade"].data)
    d = (a - h).normalized()
    from mathutils import Matrix
    R = Matrix((d.cross(Vector((0, 1, 0))).normalized(), Vector((0, 1, 0)), d)).transposed()
    K._box(bm, a - d * 0.03, (0.15, 0.01, 0.22), R, taper=-0.12)         # the blade, iron gone brown
    K._box(bm, h - d * 0.01, (0.12, 0.03, 0.03), R)                       # the T-grip
    bm.to_mesh(bpy.data.objects[P + "_Spade"].data)
    bm.free()
    # the strap across the chest that holds it: from over the right shoulder blade down round to the left hip
    bm = bmesh.new()
    prev = None
    for i in range(61):
        ang = 2 * math.pi * i / 60
        zc = J["spine-2"].z + 0.07 + 0.15 * math.sin(ang - 0.6)
        lo = K.trunk_profile(P, zc - 0.025)(ang, 0.012)
        hi = K.trunk_profile(P, zc + 0.025)(ang, 0.012)
        o = Vector((math.sin(ang), -math.cos(ang), 0))
        ring = [bm.verts.new(lo), bm.verts.new(hi), bm.verts.new(hi + o * 0.005), bm.verts.new(lo + o * 0.005)]
        if prev:
            for k in range(4):
                bm.faces.new((prev[k], prev[(k + 1) % 4], ring[(k + 1) % 4], ring[k]))
        prev = ring
    K._obj(P + "_Strap", bm)
    # ember light leaking along the gut's seam (joins the eyes' glow material)
    bm = bmesh.new()
    bm.from_mesh(eyes.data)
    bd = np.empty(len(b.data.vertices) * 3)
    b.data.vertices.foreach_get("co", bd)
    bd = bd.reshape(-1, 3)
    pts = []
    for c in _seam({k: np.array(v) for k, v in K.joints(P).items()}):
        sel = bd[(np.abs(bd[:, 0] - c[0]) < 0.012) & (np.abs(bd[:, 2] - c[2]) < 0.01) & (bd[:, 1] < 0)]
        if len(sel):
            pts.append(Vector((c[0], float(sel[:, 1].min()) + 0.001, c[2])))
    for i in range(0, len(pts) - 1, 2):
        K._cyl(bm, pts[i], pts[i + 1], 0.0022, 0.0022, 5)
    bm.to_mesh(eyes.data)
    bm.free()
    return [P + "_Hood", P + "_Linen", P + "_Kilt", P + "_Belt", P + "_Wraps", P + "_Strap"], {}


def gear_binders(K, P):
    J = K.joints_v(P)
    ez = J["l-eye"].z
    seam = K.nearest_bone(["Hips", "Spine", "Chest"])
    return None, {P + "_Eyes": lambda p: seam(p) if p.z < ez - 0.2 else K.eye_bone(p),
                  P + "_Claws": K.finger_tip_bone(P), P + "_Spade": lambda p: "UpperChest"}


def after_bind(K, P):
    K.smooth_weights(P + "_Kilt", 0.5, 4)
