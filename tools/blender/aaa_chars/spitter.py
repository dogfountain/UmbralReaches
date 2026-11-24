"""The Spitter: a bloated acid-fisher of the hollowed. A heavy, soft body gone grey-green (a bile belly, a jowled throat,
a wide flat toad's head with a wide mouth and small wide-set eyes), warts across the back and shoulders and a bank of
teal glands between the shoulder blades; a ragged loincloth, a leather X-harness and belt hung with phials of glowing
bile, wraps on the forearms and shins, and an iron cradle round the throat with prongs that hold the sac
(spitter.gd hangs its swelling sac on the "chest" socket at the Prop_sac bone: the projectile leaves from it).
Built by tools/blender/aaa_char.py with the kit (tools/blender/aaa/live_kit.py)."""
import math

import bpy
import numpy as np
from mathutils import Vector, noise

PREFIX = "SP"
MACRO = {"gender": 0.7, "age": 0.62, "muscle": 0.25, "weight": 0.9, "height": 0.42, "proportions": 0.2}
TARGETS = {
    "stomach/stomach-pregnant-incr": 0.65, "neck/neck-double-incr": 1.0, "neck/measure-neck-circ-incr": 0.7,
    "neck/neck-trans-forward": 0.6, "neck/measure-neck-height-decr": 0.8, "head/head-scale-horiz-incr": 0.55, "head/head-scale-vert-decr": 0.35,
    "head/head-fat-incr": 0.4, "head/head-age-incr": 0.6, "mouth/mouth-scale-horiz-incr": 1.0,
    "mouth/mouth-lowerlip-volume-incr": 0.5, "mouth/mouth-angles-down": 0.9, "mouth/mouth-trans-forward": 0.4,
    "chin/chin-height-decr": 0.6, "chin/chin-prominent-decr": 0.7, "chin/chin-width-incr": 0.6,
    "nose/nose-scale-vert-decr": 0.7, "nose/nose-volume-decr": 0.4, "nose/nose-flaring-incr": 0.8,
    "nose/nose-trans-backward": 0.5, "forehead/forehead-scale-vert-decr": 0.7, "forehead/forehead-trans-backward": 0.6,
    "eyebrows/eyebrows-trans-forward": 0.6, "torso/torso-scale-depth-incr": 0.3, "torso/torso-muscle-pectoral-decr": 0.6,
    "torso/torso-vshape-decr": 0.6, "arms/measure-lowerarm-length-incr": 0.35, "legs/lowerlegs-height-decr": 0.35,
    "hip/hip-scale-horiz-incr": 0.3,
}
for _s in ("l", "r"):
    TARGETS.update({
        f"eyes/{_s}-eye-scale-decr": 0.45, f"eyes/{_s}-eye-trans-out": 0.7, f"eyes/{_s}-eye-bag-incr": 0.8,
        f"eyes/{_s}-eye-height2-decr": 0.4, f"ears/{_s}-ear-scale-decr": 0.7, f"ears/{_s}-ear-flap-decr": 0.6,
        f"cheek/{_s}-cheek-volume-incr": 0.5, f"cheek/{_s}-cheek-trans-down": 0.6,
        f"hands/{_s}-hand-fingers-length-incr": 0.6, f"hands/{_s}-hand-scale-incr": 0.3,
        f"arms/{_s}-upperarm-muscle-decr": 0.5, f"arms/{_s}-lowerarm-muscle-decr": 0.4,
        f"legs/{_s}-upperleg-muscle-decr": 0.4,
    })
STARVE = 0.22
SKIN = 1.3
SKIN_TONE = ((0.055, 0.068, 0.048), (0.2, 0.23, 0.155))
GLOW = (0.7, 1.0, 0.35)
TEAL = (0.3, 1.0, 0.72)
BODY_TEX = 2048
GEAR_TEX = 1024
GLOW_PARTS = {"Glands": ((0.16, 0.75, 0.5), 1.3), "Bile": ((0.2, 0.85, 0.6), 1.5)}
SKIN_KIND = "skin_wet"
MATERIALS = {"Loin": ("robe", ((0.1, 0.09, 0.06), (0.18, 0.16, 0.11))), "Harness": "leather", "Wraps": ("robe", ((0.22, 0.2, 0.15), (0.34, 0.31, 0.24))),
             "Cradle": "iron", "Claws": "claw", "Phials": "iron"}
# photoscanned detail over the previews (scan_mats.py): part -> (ambientCG set, tiles per metre, bump[, colour mix])
SCAN = {"High": ("Leather008", 14.0, 0.35, 0.3), "Loin": ("Fabric083", 6.0, 0.7), "Harness": ("Leather037", 6.0, 0.6),
        "Wraps": ("Fabric030", 9.0, 0.5), "Cradle": ("Metal055A", 5.0, 0.6), "Phials": ("Metal041A", 8.0, 0.5)}
RATIOS = {"Body": 0.42, "Loin": 0.14, "Harness": 1.0, "Wraps": 0.35, "Cradle": 1.0, "Phials": 1.0, "Claws": 0.5,
          "Eyes": 0.45, "Glands": 0.3, "Bile": 0.6}


def K_smooth(a, b, x):
    u = np.clip((x - a) / (b - a), 0, 1)
    return u * u * (3 - 2 * u)


def shape(P, N, J):
    """The toad: the skull flattened above the eyes, the jaw and jowls widened, a dewlap under the chin."""
    D = np.zeros_like(P)
    ez = J["l-eye"][2]
    hd = np.linalg.norm(P - (J["head"] + np.array([0, 0.0, 0.08])), axis=1) < 0.16
    k = K_smooth(ez - 0.1, ez + 0.02, P[:, 2]) * (1 - K_smooth(ez + 0.02, J["head-2"][2], P[:, 2])) * hd
    D[:, 0] += 0.16 * P[:, 0] * k                                    # a broad head, widest across the cheeks
    jaw = np.exp(-((P[:, 2] - (ez - 0.065)) / 0.04) ** 2) * hd * (P[:, 1] < J["head"][1] + 0.02)
    D[:, 0] += 0.22 * P[:, 0] * jaw
    nk = J["neck"]
    front = P[:, 1] < nk[1] - 0.02
    # the throat pouch: a swollen gular sac from under the chin down the throat, the anatomy that feeds the spat sac
    dl = np.exp(-((P[:, 0] / 0.085) ** 2 + ((P[:, 2] - (nk[2] - 0.02)) / 0.07) ** 2)) * front
    D += N * (0.055 * dl)[:, None]
    D[:, 2] -= 0.02 * dl                                             # heavy: it sags
    # sagging wet folds: the belly hangs over a deep crease, the chest sags in a fold over the ribs, rolls on the
    # lower back and the nape (each a crease with the skin bulging over it)
    def roll(zc, w, depth, bulge, mask):
        D[:] += N * ((-depth * np.exp(-((P[:, 2] - zc) / w) ** 2) + bulge * np.exp(-((P[:, 2] - zc - 1.6 * w) / (1.6 * w)) ** 2)) * mask)[:, None]
    pel, sp2, sp1 = J["pelvis"][2], J["spine-2"][2], J["spine-1"][2]
    fr = (P[:, 1] < J["spine-2"][1]) * (np.abs(P[:, 0]) < 0.2)
    bk = (P[:, 1] > J["spine-2"][1]) * (np.abs(P[:, 0]) < 0.2)
    sag = np.cos(np.clip(P[:, 0] / 0.2, -1, 1) * 1.2)
    roll(pel + 0.06 - 0.02 * (1 - sag), 0.012, 0.014, 0.012, fr)                # the belly's overhang
    roll(sp1 - 0.07 - 0.015 * (1 - sag), 0.009, 0.008, 0.007, fr * (np.abs(P[:, 0]) > 0.03))   # under the sagging chest
    roll(pel + 0.11, 0.01, 0.008, 0.008, bk)                                    # lower-back rolls
    roll(pel + 0.19, 0.009, 0.006, 0.006, bk)
    nb = (P[:, 1] > nk[1]) * (np.abs(P[:, 0]) < 0.09)
    roll(nk[2] - 0.035, 0.007, 0.007, 0.006, nb)                                # the nape's fat rolls
    roll(nk[2] + 0.005, 0.006, 0.005, 0.004, nb)
    # the gland bank swells the back where the glands sit
    for x, z, r in _gland_spots(J):
        g = np.exp(-(((P[:, 0] - x) / (r * 1.8)) ** 2 + ((P[:, 2] - z) / (r * 2.0)) ** 2)) * (P[:, 1] > J["spine-1"][1] - 0.02)
        D += N * (0.6 * r * g)[:, None]
    return D


def _gland_spots(J):
    """(x, z, size) of the glands between the shoulder blades and down the back (shape() swells the skin under them)."""
    rng = np.random.default_rng(5)
    out = []
    for k in range(11):
        x = -0.12 + 0.024 * k + rng.uniform(-0.01, 0.01)
        z = J["spine-1"][2] + 0.04 * math.sin(k * 1.7) - (0.09 if k % 3 == 2 else 0.0)
        out.append((x, z, 0.017 + 0.009 * rng.random()))
    return out


def extra(P, N, J):
    """Warts across the back, shoulders and scalp; creases on the jowled throat."""
    rng = np.random.default_rng(31)
    D = np.zeros(len(P))
    z0 = J["spine-2"][2]
    back = P[:, 1] > J["spine-1"][1] - 0.02
    for _ in range(170):
        c = np.array([rng.uniform(-0.22, 0.22), 0.0, rng.uniform(z0 - 0.15, J["head-2"][2])])
        r = rng.uniform(0.005, 0.014)
        d = np.linalg.norm((P - c)[:, [0, 2]], axis=1)
        D += 0.6 * r * np.exp(-(d / r) ** 2) * back * (np.abs(P[:, 0]) < 0.24)
    for _ in range(40):
        c = J["head"] + np.array([rng.uniform(-0.07, 0.07), rng.uniform(0.0, 0.08), rng.uniform(0.03, 0.15)])
        r = rng.uniform(0.003, 0.007)
        D += 0.5 * r * np.exp(-(np.linalg.norm(P - c, axis=1) / r) ** 2)
    nk = J["neck"]
    jowl = np.exp(-((P[:, 2] - (nk[2] - 0.01)) / 0.06) ** 2) * (P[:, 1] < nk[1]) * (np.abs(P[:, 0]) < 0.1)
    D += -0.0016 * np.maximum(np.sin(P[:, 2] * 150.0 + 0.4 * np.sin(P[:, 0] * 60)), 0) * jowl
    # stretch marks over the bloated belly and flanks
    belly = (P[:, 1] < J["spine-4"][1] + 0.02) * np.exp(-((P[:, 2] - J["spine-4"][2]) / 0.11) ** 2)
    D += -0.0007 * np.maximum(np.sin(P[:, 2] * 420.0 + np.sin(P[:, 0] * 20.0) * 3.0), 0) ** 4 * belly
    # old scars: long grooves with raised, puckered edges (a gaff's rake across the chest, a burn on the left arm)
    for a, b in ((J["l-clavicle"] + np.array([0.02, -0.1, -0.06]), J["spine-4"] + np.array([-0.1, -0.14, 0.02])),
                 (J["r-shoulder"] + np.array([0.0, -0.05, -0.08]), J["spine-2"] + np.array([0.04, -0.16, 0.0])),
                 (J["l-elbow"] + np.array([0.01, 0.0, 0.03]), J["l-hand"] + np.array([-0.005, 0.0, 0.04]))):
        ab = b - a
        t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
        d = np.linalg.norm(P - (a + t[:, None] * ab), axis=1)
        D += -0.0035 * np.exp(-(d / 0.004) ** 2) + 0.002 * np.exp(-((d - 0.007) / 0.0035) ** 2)
    # veins standing in the arms and the throat
    from mathutils import noise as nz
    sel = np.nonzero((np.abs(P[:, 0]) > 0.2) | ((np.abs(P[:, 2] - nk[2]) < 0.08) & (P[:, 1] < nk[1])))[0]
    for i in sel:
        thr = 0.06 if P[i, 1] < nk[1] and abs(P[i, 2] - nk[2]) < 0.08 else 0.04      # the pouch is veined thickest
        v = abs(nz.noise((P[i] * 30.0).tolist()))
        if v < thr:
            D[i] += 0.0016 * (1 - v / thr)
    # the skin's sag: deep creases where the body folds (wrinkles round the throat pouch and under the arms)
    for sd in ("l", "r"):
        ax = J[sd + "-shoulder"]
        d = np.linalg.norm(P - (ax + np.array([0.0, 0.0, -0.08])), axis=1)
        D += -0.0012 * np.maximum(np.sin(P[:, 2] * 220.0), 0) * np.exp(-(d / 0.06) ** 2)
    return D


def _sac_at(P):
    """The sac's centre: in front of the jowled throat, under the chin."""
    J = _J(P)
    Q = _body()
    z = J["neck"][2] - 0.08
    band = Q[(np.abs(Q[:, 2] - z) < 0.012) & (np.abs(Q[:, 0]) < 0.03)]
    return Vector((0.0, float(band[:, 1].min()) - 0.045, z))


def _J(P):
    import json
    return {k: np.array(v) for k, v in json.loads(bpy.data.objects[P + "_Body"]["joints"]).items()}


def _body():
    b = bpy.data.objects[PREFIX + "_Body"]
    a = np.empty(len(b.data.vertices) * 3)
    b.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def gear(K, P):
    import bmesh
    J = _J(P)
    K.eyes(P, radius=0.0105)
    K.claws(P, length=0.02, curl=0.008)
    pel, kn = J["pelvis"][2], J["l-knee"][2]
    # a ragged loincloth under the belly
    K.garment_tube(P + "_Loin", P, pel + 0.03, kn + 0.12, flare=0.1, cinch=1.0, seed=2.0, subdiv=1, holes=0.7)
    K.detail(bpy.data.objects[P + "_Loin"], "cloth", seed=2)
    kz = max(v.co.z for v in bpy.data.objects[P + "_Loin"].data.vertices)
    clav = J["l-clavicle"][2]

    # the X harness over chest and back, and the belt: straps laid on the skin
    hb = bmesh.new()
    sh = J["l-shoulder"]
    for sx in (1, -1):
        top = Vector((sx * (abs(sh[0]) - 0.07), J["l-clavicle"][1] + 0.01, clav + 0.035))
        K.strap(None, P, [top + Vector((0, -0.06, -0.04)), Vector((sx * 0.02, -0.3, (clav + kz) / 2)), Vector((-sx * 0.16, -0.3, kz + 0.02))],
                width=0.034, off=0.004, thick=0.005, steps=36, bm=hb)
        K.strap(None, P, [top + Vector((0, 0.06, -0.04)), Vector((sx * 0.02, 0.3, (clav + kz) / 2)), Vector((-sx * 0.16, 0.3, kz + 0.02))],
                width=0.034, off=0.004, thick=0.005, steps=36, bm=hb)
        K.strap(None, P, [top + Vector((0, -0.07, -0.05)), top + Vector((0, 0, 0.012)), top + Vector((0, 0.07, -0.05))],
                width=0.036, off=0.004, thick=0.005, steps=14, bm=hb)
    K.strap(None, P, K.body_ring(P, kz + 0.005, 0.0, 0.3), width=0.05, off=0.006, thick=0.007, steps=64, closed=True, bm=hb)
    K.mesh_obj(P + "_Harness", hb, smooth=False)
    K.detail(bpy.data.objects[P + "_Harness"], "leather")
    # glass phials of bile hung from the belt, and the bile inside them (lit)
    Q = _body()
    bm, bb = bmesh.new(), bmesh.new()
    for k in range(5):
        x = -0.15 + 0.075 * k
        band = Q[(np.abs(Q[:, 2] - (kz - 0.03)) < 0.015) & (np.abs(Q[:, 0] - x) < 0.02)]
        y = float(band[:, 1].min()) - 0.03 if len(band) else -0.2
        top = Vector((x, y, kz - 0.01))
        K.lathe_bm(bm, [(0.004, 0.0), (0.011, 0.003), (0.011, 0.013), (0.013, 0.016), (0.013, 0.021)], top, (0, 0, -1), segs=10)
        K.tube_bm(bm, [top + Vector((0, 0.03, 0.02)), top + Vector((0, 0.008, 0.004)), top], 0.0035, sides=5)
        K.lathe_bm(bb, [(0.008, 0.02), (0.016, 0.026), (0.018, 0.04), (0.017, 0.07), (0.012, 0.08), (0.001, 0.083)],
                   top, (0, 0, -1), segs=12)
    K.mesh_obj(P + "_Phials", bm)
    K.mesh_obj(P + "_Bile", bb)
    # the throat cradle: an iron collar round the neck's base and a crescent under the sac with prongs curling up round it
    sac = _sac_at(P)
    nz = J["neck"][2] - 0.02
    cm = bmesh.new()
    ring = K.body_ring(P, nz, 0.01, 0.1)
    K.tube_bm(cm, [p + Vector((0, 0, 0.004 * math.sin(3 * i * 2 * math.pi / len(ring)))) for i, p in enumerate(ring)], 0.009, sides=6, closed=True)
    ax = max(abs(p.x) for p in ring)
    cy = sum(p.y for p in ring) / len(ring)
    ay = (max(p.y for p in ring) - min(p.y for p in ring)) / 2
    arc = [sac + Vector((0.1 * math.sin(a), 0.035 * (1 - math.cos(a)), -0.075 + 0.03 * (1 - math.cos(a)))) for a in np.linspace(-1.5, 1.5, 15)]
    K.tube_bm(cm, arc, 0.008, sides=6)
    for a in (-1.5, 1.5):
        p = sac + Vector((0.1 * math.sin(a), 0.035 * (1 - math.cos(a)), -0.075 + 0.03 * (1 - math.cos(a))))
        q = Vector((ax * 0.8 * math.copysign(1, a), cy - ay * 0.6, nz))
        K.tube_bm(cm, [p, p.lerp(q, 0.5) + Vector((0, 0, 0.01)), q], 0.007, sides=6)
    for a in (-1.0, -0.35, 0.35, 1.0):
        p = sac + Vector((0.1 * math.sin(a), 0.035 * (1 - math.cos(a)), -0.075 + 0.03 * (1 - math.cos(a))))
        out = Vector((math.sin(a) * 0.4, -0.6, 1.0)).normalized()
        K.tube_bm(cm, [p, p + out * 0.04, p + out * 0.07 + Vector((0, 0.02, 0))], [0.006, 0.004, 0.0012], sides=5)
    K.mesh_obj(P + "_Cradle", cm)
    K.detail(bpy.data.objects[P + "_Cradle"], "iron")
    # a bank of glands between the shoulder blades and down the back (lit teal)
    gm = bmesh.new()
    for k, (x, z, s) in enumerate(_gland_spots(J)):
        band = Q[(np.abs(Q[:, 2] - z) < 0.015) & (np.abs(Q[:, 0] - x) < 0.015)]
        if not len(band):
            continue
        y = float(band[:, 1].max())
        K.blob_bm(gm, Vector((x, y - s * 0.35, z)), (s, s * 0.8, s * 1.1), segs=12, rings=8, lumpy=0.15, seed=k)
    K.mesh_obj(P + "_Glands", gm)
    K.bandages_fit(P + "_Wraps", P, (("elbow", "hand", 0.62, 0.97), ("knee", "ankle", 0.62, 0.96)), width=0.04, overlap=0.4,
               lift=0.0012, seed=3.0)
    K.detail(bpy.data.objects[P + "_Wraps"], "weave")
    return ([P + "_Loin", P + "_Harness", P + "_Wraps", P + "_Glands"],
            {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P)})


def gear_binders(K, P):
    return None, {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P),
                  P + "_Cradle": K.nearest_bone(["UpperChest"]), P + "_Phials": K.nearest_bone(["Hips"]),
                  P + "_Bile": K.nearest_bone(["Hips"])}


def rig_extra(K, P):
    """Prop_sac: where spitter.gd hangs the sac (on the chest socket); nothing is weighted to it."""
    K.skirt_weights(P + "_Loin", P)                  # moves as one cloth with the hips and both legs
    s = _sac_at(P)
    K.add_prop_bone("Prop_sac", "UpperChest", s, s + Vector((0, 0, 0.06)))
