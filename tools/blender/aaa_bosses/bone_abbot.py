"""The Bone Abbot (Abbot Osric of the Ossuary), AAA (25 Nov). Same man, same fight, built properly:

A tall, starved old priest gone to bone, hunched under a deep garnet cope whose gilt orphrey is frayed and ash-dark at
the hem, a hood drawn over a skull-thin face with two embers sunk in its sockets, and on the hood the Abbot's Crown: a
gold circlet set with bone tines, the two at the back swept up like horns. On his shoulders a yoke of iron sconces
where nine candles burn down, their wax run over the cope. His ash-black wool tunic is torn open at the breast over the
ribs, which are broken outward round a gold reliquary that burns where his heart was. Bell sleeves, skeletal claws; in
his right hand a crozier of stacked vertebrae with a spiral crook and an iron lantern swinging from it; a rope belt with
a rosary and five notched tally bones (he never stops counting).

Palette (docs/world_aaa/basis.md, the Barrows and the Ossuary: bone-white, candle gold, grave blue; vibrant dark): garnet
cope, gilt, ivory bone, ash-plum wool, iron, ember and candle gold. Body units: 1.95 m to the crown (the old model's).

The SHIPPED face is not built by this file alone: its patch, seam, plug and glow stages live in abbot_face/ (README.md there: the
order and the md5 of the glb they produced, 10 Dec). skull() below is the new skull they cut the patch from.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

PREFIX = "AB"
GLB = "vb_bone_abbot.glb"
HEIGHT = 1.78                    # the body's crown; the hood and the crown's tines reach 1.95
HEAD_Z = 1.64                    # review close-ups aim here
MACRO = {"gender": 1.0, "age": 1.0, "muscle": 0.15, "weight": 0.0, "height": 1.0, "proportions": 0.35}
TARGETS = {
    "cheek/l-cheek-volume-decr": 1.0, "cheek/r-cheek-volume-decr": 1.0, "cheek/l-cheek-bones-incr": 1.0,
    "cheek/r-cheek-bones-incr": 1.0, "cheek/l-cheek-inner-decr": 1.0, "cheek/r-cheek-inner-decr": 1.0,
    "head/head-fat-decr": 1.0, "head/head-age-incr": 1.0, "eyes/l-eye-push1-in": 1.0, "eyes/r-eye-push1-in": 1.0,
    "chin/chin-bones-incr": 0.8, "chin/chin-prominent-incr": 0.6, "mouth/mouth-lowerlip-volume-decr": 1.0,
    "mouth/mouth-upperlip-volume-decr": 1.0, "forehead/forehead-temple-decr": 1.0, "nose/nose-hump-incr": 0.6,
    "neck/measure-neck-circ-decr": 1.0, "stomach/stomach-pregnant-decr": 1.0, "torso/torso-muscle-pectoral-decr": 1.0,
    "torso/measure-waist-circ-decr": 0.8, "arms/measure-lowerarm-length-incr": 0.7, "arms/measure-upperarm-length-incr": 0.4,
}
for _s in ("l", "r"):
    TARGETS.update({f"arms/{_s}-upperarm-fat-decr": 1.0, f"arms/{_s}-lowerarm-fat-decr": 1.0,
                    f"arms/{_s}-upperarm-muscle-decr": 0.8, f"hands/{_s}-hand-fingers-length-incr": 1.0,
                    f"hands/{_s}-hand-fingers-diameter-decr": 1.0, f"hands/{_s}-hand-scale-incr": 0.6,
                    f"legs/{_s}-upperleg-fat-decr": 1.0, f"legs/{_s}-lowerleg-fat-decr": 1.0})
STARVE = 1.25
SKIN = 1.1

CLOTH = ["Tunic", "Robe", "SleeveL", "SleeveR", "Cope", "Hood", "Belt"]
HARD = ["Crown", "Candles", "Flames", "Ribs", "Reliquary", "Glow", "Claws", "Eyes", "Teeth", "Crozier", "Lantern", "Rosary",
        "Tallies"]
LEG_COVERS = ("Tunic", "Robe", "Cope")        # the game body's legs under these go at export (aaa_boss.cull_legs)
RATIOS = {"Body": 1.0, "Tunic": 0.35, "Robe": 1.0, "SleeveL": 1.0, "SleeveR": 1.0, "Cope": 1.0, "Hood": 1.0, "Belt": 0.25,
          "Crown": 0.22, "Candles": 0.4, "Flames": 1.0, "Ribs": 0.35, "Reliquary": 0.3, "Glow": 1.0, "Claws": 0.5, "Eyes": 0.6,
          "Teeth": 0.5, "Crozier": 0.14, "Lantern": 0.3, "Rosary": 0.3, "Tallies": 0.3}
THICK = {"Tunic": 0.005, "Robe": 0.006, "SleeveL": 0.005, "SleeveR": 0.005, "Cope": 0.007, "Hood": 0.006}
ATLAS = {"body": (["Body"], 2048), "gear": ([p for p in RATIOS if p != "Body"], 4096)}
SOURCE = {"Body": "AB_High"}
BAKE = {"body": {"cage": 0.012, "ray": 0.04}, "gear": {"cage": 0.008, "ray": 0.035}}
TIPS = (("Prop_crozier", (0.0, 1.05, 0.0)),)
MEASURE = {"reliquary": ("AB_Reliquary", "UpperChest")}

# --------------------------------------------------------------------------------------------------- materials
def mats(B):
    M = {}
    M["skin"] = B.src_mat("AB_skin", (0.09, 0.075, 0.06), (0.36, 0.31, 0.24), nscale=7, rough=(0.5, 0.78), cc0="Travertine009",
                          cc0_scale=7, cc0_detail=0.45, bump=0.25, grime=(0.035, 0.22), wear=(0.72, 0.66, 0.52), wear_amt=0.35,
                          fine=0.3, sss=0.03, emit=((1.0, 0.36, 0.07), SOCKET_GLOW), emit_mask=("attr", "socket"))
    M["wool"] = B.src_mat("AB_wool", (0.030, 0.022, 0.028), (0.105, 0.078, 0.080), nscale=5, rough=(0.78, 0.96), cc0="Fabric085",
                          cc0_scale=7, cc0_detail=0.75, bump=0.7, grime=(0.06, 0.32), hem=(0.35, (0.06, 0.05, 0.04)), fine=0.15)
    M["cope"] = B.src_mat("AB_cope", (0.11, 0.010, 0.020), (0.36, 0.035, 0.055), nscale=4, rough=(0.6, 0.86), cc0="Fabric031",
                          cc0_scale=5, cc0_detail=0.6, bump=0.55, grime=(0.06, 0.3), hem=(0.32, (0.075, 0.045, 0.04)),
                          band=((0.62, 0.42, 0.13), 0.85, 0.36, 40.0), fine=0.15)
    M["rope"] = B.src_mat("AB_rope", (0.20, 0.14, 0.07), (0.45, 0.34, 0.18), nscale=40, rough=(0.8, 0.95), cc0="Rope001", cc0_scale=12, cc0_detail=0.6, bump=0.7, grime=(0.02, 0.4))
    M["bone"] = B.src_mat("AB_bone", (0.30, 0.25, 0.17), (0.70, 0.62, 0.46), nscale=9, rough=(0.42, 0.74), cc0="Travertine009",
                          cc0_scale=9, cc0_detail=0.55, bump=0.4, wear=(0.86, 0.8, 0.66), grime=(0.025, 0.28), streak=0.25, fine=0.3)
    M["gold"] = B.src_mat("AB_gold", (0.32, 0.20, 0.05), (0.78, 0.56, 0.20), nscale=12, rough=(0.22, 0.5), metal=1.0,
                          cc0="Metal048B", cc0_scale=6, cc0_detail=0.35, bump=0.3, wear=(1.0, 0.84, 0.5), grime=(0.02, 0.25))
    M["iron"] = B.src_mat("AB_iron", (0.045, 0.040, 0.040), (0.20, 0.165, 0.14), nscale=14, rough=(0.45, 0.82), metal=0.9,
                          cc0="Metal055A", cc0_scale=6, cc0_detail=0.6, bump=0.5, wear=(0.5, 0.47, 0.44), grime=(0.02, 0.3))
    M["wax"] = B.src_mat("AB_wax", (0.52, 0.44, 0.30), (0.86, 0.79, 0.60), nscale=10, rough=(0.3, 0.55), cc0="Plaster007",
                         cc0_scale=10, cc0_detail=0.2, bump=0.15, grime=(0.02, 0.6), sss=0.2, emit=((0.9, 0.45, 0.12), 0.55),
                         emit_mask=("attr", "glow"), fine=0.1)
    M["glow"] = B.src_mat("AB_glow", (0.6, 0.3, 0.08), (0.9, 0.6, 0.2), nscale=6, rough=(0.2, 0.3), grime=None,
                          emit=((1.0, 0.62, 0.22), 1.0), fine=0.0)
    M["ember"] = B.src_mat("AB_ember", (0.3, 0.06, 0.01), (0.6, 0.15, 0.03), nscale=6, rough=(0.3, 0.4), grime=None,
                           emit=((1.0, 0.36, 0.07), 1.0), fine=0.0)
    return M


# ------------------------------------------------------------------------------------------------------- the body
def skull(P, N, J):
    """The face gone to skull: two separate orbits sunk with a raised bridge between, cheeks hollow under a sharp zygomatic arch, the nose
    fallen into its cavity, the lips thinned back to the teeth, the temples sunk, the brow ridge standing. (10 Dec, S2-19: the orbits and
    nose were sunk 3.4-5 cm in 1.6-1.8 cm gaussians, a slope past 1 against the game body's 5 mm vertices: the surface folded over itself
    into goggle rings with a black band across the brow and no cheek or nose surface. Then 2.8 cm in 2.4/4.2 cm gaussians left one
    28 mm trench across both eyes and the bridge, walled to a hard step where the head mask cut at 16 cm: goggles again. Now each orbit is
    1.4 + 0.5 cm in 1.9/3.2 cm gaussians (slope under 0.7, a bridge 1 cm higher between), the mask a taper; the rest of the dark is the baked
    occlusion and the embers' light.)"""
    from aaa import boss_lib as B
    D = np.zeros(len(P))
    eye_l, eye_r = J["l-eye"], J["r-eye"]
    ez = 0.5 * (eye_l[2] + eye_r[2])
    ey = 0.5 * (eye_l[1] + eye_r[1])
    r = np.linalg.norm(P - (J["head"] + J["head-2"]) * 0.5, axis=1)
    head = B.sm(0.17, 0.135, r)
    front = B.sm(0.02, -0.04, P[:, 1] - ey)
    for e, s in ((eye_l, 1), (eye_r, -1)):
        d = np.linalg.norm((P - e) * np.array([1.0, 0.8, 1.15]), axis=1)
        D += -0.014 * B.g(d, 0.019) - 0.005 * B.g(d, 0.032)
        D += 0.0035 * B.g(P[:, 2] - (ez + 0.024), 0.007) * B.g(P[:, 0] - s * 0.032, 0.03) * front           # brow ridge
        D += -0.008 * B.g(np.linalg.norm(P - (e + np.array([s * 0.014, -0.004, -0.048])), axis=1), 0.026)     # cheek hollow
        da, _ = B.seg(P, e + np.array([s * 0.03, 0.0, -0.022]), e + np.array([s * 0.068, 0.05, -0.02]))
        D += 0.004 * B.g(da, 0.006)                                                                            # zygomatic arch
        D += -0.004 * B.g(np.linalg.norm(P - (e + np.array([s * 0.035, 0.03, 0.03])), axis=1), 0.026)      # temple
    nose_xz = np.linalg.norm((P[:, [0, 2]] - np.array([0.0, ez - 0.042])) * np.array([1.3, 0.9]), axis=1)
    D += -0.014 * B.g(nose_xz, 0.017) * (P[:, 1] < ey - 0.012)
    mouth = J["mouth"]
    D += -0.008 * B.g(np.linalg.norm((P - mouth) * np.array([0.6, 1.0, 1.4]), axis=1), 0.026) * front
    return D * head


SOCKET_GLOW = 0.15   # the embers' light on their sockets' walls (emission, the skin's ember colour times this at the most). 10 Dec: 0.25 read as two lit lamps in the FACE shot at fight distance; the shipped body emit texture is the 0.25 bake with its emission squared (out = in * in / max * 0.9, only the cores stay lit) until a rebake with this value replaces it


def sockets(ctx, hi):
    """The orbits are sunk 5 cm (skull) round an ember 1.7 cm across: no lamp of the night reaches their walls, and they drew
    black right across the eyes whatever the bake's occlusion, the albedo, the normal map, SSAO, the shadows or the cowl
    were (9 Dec, an A/B of each in zz/boss_aaa_shots: none lifted them). The embers light them: an
    attribute "socket" (1 at the ember, falling off over 1.7 cm now the orbits are 2-3 cm deep, the orbit only: 3 cm and 0.4 lit the whole brow and nose, 9 Dec) the skin's emission reads."""
    J = {k: np.array(v[:]) for k, v in _J(ctx).items()}
    co = np.array([v.co[:] for v in hi.data.vertices])
    glow = np.zeros(len(co))
    for e in (J["l-eye"], J["r-eye"]):
        glow = np.maximum(glow, ctx.B.g(np.linalg.norm((co - e) * np.array([1.0, 0.8, 1.15]), axis=1), 0.017))
    glow *= np.linalg.norm(co - (J["head"] + J["head-2"]) * 0.5, axis=1) < 0.16
    ctx.B.attr(hi, "socket", glow)
    print("AAA_BOSS sockets: %d vertices lit (over 0.1)" % int((glow > 0.1).sum()))


def stage_high(ctx):
    """The high body again (the skull's displacement retuned) without touching the garments draped on the low body."""
    B, K, P = ctx.B, ctx.K, ctx.P
    hi = K.high(P, STARVE, SKIN, skull)
    sockets(ctx, hi)
    B.wear_mat(hi, mats(B)["skin"])


def build_body(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    B.body(P, MACRO, TARGETS, HEIGHT)
    hi = K.high(P, STARVE, SKIN, skull)
    sockets(ctx, hi)
    M = mats(B)
    B.wear_mat(hi, M["skin"])
    B.wear_mat(bpy.data.objects[P + "_Body"], M["skin"])
    bpy.data.objects[P + "_Body"].hide_render = True


def _J(ctx):
    return ctx.K.joints_v(ctx.P)


def _region(o, keep):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def _copy_body(ctx, name):
    src = bpy.data.objects[ctx.P + "_Body"]
    o = src.copy()
    o.data = src.data.copy()
    o.name = o.data.name = name
    bpy.context.scene.collection.objects.link(o)
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    o.vertex_groups.clear()
    o.data.materials.clear()
    if o.data.uv_layers:
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
    return o


# ------------------------------------------------------------------------------------------------------- cloth
def stage_cloth_a(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = _J(ctx)
    body = bpy.data.objects[P + "_Body"]
    pel_z, neck_z = J["pelvis"].z, J["neck"].z
    clav_z = J["l-clavicle"].z
    # --- the tunic: the body's own surface from the hips to the neck and down the arms to the elbows, lifted off it,
    # torn open over the breast (an oval with a ragged edge) where the ribs and the reliquary show
    tun = _copy_body(ctx, P + "_Tunic")
    xiph = Vector((0.0, 0.0, clav_z - 0.2))
    el_l, el_r = J["l-elbow"], J["r-elbow"]

    def keep_tunic(c):
        if c.z < pel_z - 0.16 or c.z > neck_z + 0.015:
            return False
        if abs(c.x) > 0.16 and c.z < clav_z - 0.05:
            # an arm: keep the upper arm to just past the elbow
            sh = J["l-shoulder"] if c.x > 0 else J["r-shoulder"]
            el = el_l if c.x > 0 else el_r
            d = (el - sh)
            t = (c - sh).dot(d) / d.length_squared
            if t > 1.08:
                return False
        if c.y < -0.02 and c.z > clav_z - 0.36 and c.z < clav_z - 0.02:
            # the breast torn open: an oval round the sternum, frayed
            q = Vector((c.x / 0.085, 0, (c.z - (clav_z - 0.17)) / 0.15))
            r = q.length + 0.18 * noise.noise(Vector((c.x * 40, c.z * 40, 3.3)))
            if r < 1.0:
                return False
        return True
    _region(tun, keep_tunic)
    B.displace(tun, lambda Pp, Nn: 0.012 + 0.004 * np.array([noise.noise(Vector(p) * 18.0) for p in Pp]))
    B.subdivide(tun, 1)
    B.folds(tun, 0.004, 14.0, axis=(0, 0, 1), seed=1.0)
    B.thicken(tun, 0.004, 1)
    B.wear_mat(tun, M["wool"])
    # --- the robe: a flared wool skirt from the hips to the floor, draped on the body alone, torn at the hem
    hw, hd, cy = K._waist(P, pel_z + 0.03)
    body["col_thick"] = 0.008
    robe = B.skirt(P + "_Robe", pel_z + 0.04, 0.012, hw * 1.12 + 0.015, hd * 1.12 + 0.015, cy, flare=0.24, segs=80, rings=40,
                   frames=110, colliders=[body])
    B.tear(robe, hem_axis=(0, 0, 1), depth=0.07, tatter=0.35, holes=0.4, seed=1.7, keep_top=0.3)
    B.folds(robe, 0.006, 10.0, axis=(0, 0, 1), seed=2.0)
    B.thicken(robe, 0.005, 2)
    B.wear_mat(robe, M["wool"])


def stage_cloth_b(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = _J(ctx)
    body = bpy.data.objects[P + "_Body"]
    robe = bpy.data.objects[P + "_Robe"]
    pel_z, neck_z = J["pelvis"].z, J["neck"].z
    body["col_thick"] = 0.008
    # --- bell sleeves: from the elbow, flaring past the wrist; pinned round the forearm, they hang and fold
    for side, sd in (("L", "l"), ("R", "r")):
        el, wr = J[sd + "-elbow"], J[sd + "-hand"]
        a = el.copy()
        d = (wr - a).normalized()
        ln = (wr - a).length + 0.1
        side_v = d.cross(Vector((0, 0, 1))).normalized()
        up_v = side_v.cross(d).normalized()
        bm = bmesh.new()
        rings, segs = 22, 36
        R = []
        for i in range(rings):
            t = i / (rings - 1)
            r = 0.068 + 0.12 * t ** 1.5
            ctr = a + d * (ln * t)
            R.append([bm.verts.new(ctr + (side_v * math.cos(2 * math.pi * k / segs) + up_v * math.sin(2 * math.pi * k / segs)) * r)
                      for k in range(segs)])
        for i in range(rings - 1):
            for k in range(segs):
                bm.faces.new((R[i][k], R[i][(k + 1) % segs], R[i + 1][(k + 1) % segs], R[i + 1][k]))
        sl = B.obj(P + "_Sleeve" + side, bm, smooth=False)
        B.drape(sl, range(segs * 2), frames=70, mass=0.3, tension=10, bending=0.15, air=3.0, quality=10, colliders=[body])
        B.tear(sl, hem_axis=tuple(-d), depth=0.05, tatter=0.3, holes=0.3, seed=3.0 if side == "L" else 5.0, keep_top=0.1)
        B.thicken(sl, 0.004, 2)
        B.wear_mat(sl, M["wool"])
    # --- the cope: a half-circle of garnet wool over the shoulders, open in front, draped to the calves, gilt-edged; draped
    # on the body with its arms let down (the pose he fights in), inflated by the tunic's thickness, and over the robe
    posed = B.posed_collider(P, P + "_Posed", drop=30.0, inflate=0.012)
    posed["col_thick"] = 0.006
    robe["col_thick"] = 0.005
    neck = J["neck"]
    yc = neck.y + 0.01
    C = Vector((0.0, yc, neck_z + 0.03))
    bm = bmesh.new()
    nr, na = 34, 96
    r0, R1 = 0.12, 1.22
    a0, a1 = math.radians(-122), math.radians(122)
    G = []
    for i in range(nr):
        t = i / (nr - 1)
        r = r0 + (R1 - r0) * t
        row = []
        for k in range(na):
            u = k / (na - 1)
            a = a0 + (a1 - a0) * u                      # 0 = the back (+Y)
            p = C + Vector((math.sin(a) * r, math.cos(a) * r * 0.86, -(r - r0) * 0.3))
            row.append(bm.verts.new(p))
        G.append(row)
    for i in range(nr - 1):
        for k in range(na - 1):
            bm.faces.new((G[i][k], G[i][k + 1], G[i + 1][k + 1], G[i + 1][k]))
    cope = B.obj(P + "_Cope", bm, smooth=False)
    B.drape(cope, range(na * 3), frames=150, mass=0.35, tension=40, bending=0.35, self_col=True, air=2.5, quality=12,
            colliders=[posed, robe])
    B.tear(cope, hem_axis=(0, 0, 1), depth=0.05, tatter=0.32, holes=0.1, seed=7.0, keep_top=0.25)
    B.folds(cope, 0.005, 8.0, axis=(0, 0, 1), seed=4.0)
    B.attr(cope, "band", B.boundary_band(cope, 0.085) ** 0.6)
    B.thicken(cope, 0.006, 2)
    B.wear_mat(cope, M["cope"])
    bpy.data.objects.remove(posed, do_unlink=True)


def stage_hood(ctx):
    """The hood: drawn deep over the skull, its peak a soft fold drooping back (not a point), a short cape (mozzetta)
    that settles over the cope's shoulders; started as a collar standing out above the cope (it begins inside nothing)."""
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = _J(ctx)
    pel_z = J["pelvis"].z
    body = bpy.data.objects[P + "_Body"]
    robe = bpy.data.objects[P + "_Robe"]
    cope = bpy.data.objects[P + "_Cope"]
    old = bpy.data.objects.get(P + "_Hood")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    posed = B.posed_collider(P, P + "_Posed", drop=30.0, inflate=0.012)
    posed["col_thick"] = 0.006
    cope_col = B.sim_copy(cope, P + "_CopeCol", 0.008)
    hood = B.hood(P, P + "_Hood", [posed, cope_col], opening=58.0, peak=(0.0, 0.1, 0.0), brim=0.03, collar=0.9)
    B.tear(hood, hem_axis=(0, 0, 1), depth=0.035, tatter=0.4, holes=0.0, seed=9.0, keep_top=0.4)
    B.attr(hood, "band", B.boundary_band(hood, 0.045) ** 0.8)
    B.thicken(hood, 0.006, 2)
    B.wear_mat(hood, M["cope"])
    for o in (posed, cope_col):
        bpy.data.objects.remove(o, do_unlink=True)
    # --- the rope belt over the robe's top
    belt = K.rope_belt(P + "_Belt", P, pel_z + 0.03, strands=3, thick=0.0075, twist=16)
    bc = Vector((0, sum(v.co.y for v in belt.data.vertices) / len(belt.data.vertices), 0))
    for v in belt.data.vertices:
        off = Vector((v.co.x, v.co.y - bc.y, 0))
        v.co += off.normalized() * 0.03
    B.wear_mat(belt, M["rope"])
    old = bpy.data.objects.get(P + "_Belt")
    for o in (body, robe):
        B.uncollide(o)


# ------------------------------------------------------------------------------------------------------ hard parts
def _vertebra(bm, base, up, fwd, h, r, k=1.0):
    """One vertebra standing on `base` along `up`: the centrum with flared rims, a spinous process to the back, two
    transverse processes, built as swept tubes (subdivided and chipped later)."""
    side = up.cross(fwd).normalized()
    pts = [base + up * (h * t) for t in (0.0, 0.12, 0.5, 0.88, 1.0)]
    B = __import__("aaa.boss_lib", fromlist=["tube"])
    B.tube(bm, pts, [r * 0.9, r * 1.12, r * 0.86, r * 1.12, r * 0.9], segs=12)
    mid = base + up * (h * 0.5)
    back = -fwd
    B.tube(bm, [mid + back * r * 0.7, mid + back * r * 1.8 - up * h * 0.25, mid + back * r * 2.7 - up * h * 0.55],
           [r * 0.42 * k, r * 0.3 * k, r * 0.08], segs=6)
    for s in (1, -1):
        B.tube(bm, [mid + side * s * r * 0.7, mid + side * s * r * 1.7 + up * h * 0.05, mid + side * s * r * 2.3 - back * r * 0.2],
               [r * 0.32 * k, r * 0.22 * k, r * 0.07], segs=6)


def stage_hard(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = _J(ctx)
    neck_z = J["neck"].z
    clav_z = J["l-clavicle"].z
    # --- the Abbot's Crown: a gilt circlet round the hood's brow set with bone tines, the two at the back swept up
    hood = bpy.data.objects[P + "_Hood"]
    hc = (J["head"] + J["head-2"]) * 0.5
    Hv = B.verts(hood)
    ring_z = hc.z + 0.045
    bm = bmesh.new()
    pts, rad = [], []
    for k in range(73):
        a = 2 * math.pi * k / 72
        dirv = Vector((math.sin(a), math.cos(a), 0))
        sel = Hv[(np.abs(Hv[:, 2] - (ring_z + 0.02 * math.cos(a))) < 0.02)]
        if len(sel):
            proj = sel[:, :2] - np.array([hc.x, hc.y])
            dots = proj @ np.array([dirv.x, dirv.y])
            rr = float(dots.max()) + 0.01
        else:
            rr = 0.17
        pts.append(Vector((hc.x, hc.y, ring_z + 0.02 * math.cos(a))) + dirv * rr)
    B.tube(bm, pts[:-1] + [pts[0]], [0.011] * 73, segs=8, cap=False, prof=lambda k, n: 1.0 + 0.6 * (k in (0, 1, n - 1)))
    crown_ring = B.obj(P + "_CrownGold", bm)
    tines = bmesh.new()
    for k in range(13):
        a = 2 * math.pi * (k / 13.0)
        base = pts[int(k / 13.0 * 72)]
        out = (base - Vector((hc.x, hc.y, base.z))).normalized()
        back = math.cos(a)                              # 1 at the back
        ln = 0.07 + 0.06 * abs(math.sin(a * 3.0)) + (0.2 * max(back, 0) ** 6)
        bend = Vector((0, 0.5, 0.15)) * max(back, 0) ** 4
        tip = base + (out * 0.35 + Vector((0, 0, 1.0)) + bend).normalized() * ln
        mid = base.lerp(tip, 0.5) + out * 0.015 + Vector((0, 0.03, 0)) * max(back, 0) ** 4
        r0 = 0.009 + 0.008 * max(back, 0) ** 6
        n = 9
        path = [base - out * 0.006]
        for i in range(1, n):
            t = i / (n - 1)
            path.append((1 - t) ** 2 * base + 2 * (1 - t) * t * mid + t * t * tip)
        rr = [r0 * (1 - 0.9 * (i / (n - 1)) ** 1.3) * (1 + 0.12 * math.sin(i * 2.3)) for i in range(n)]
        B.tube(tines, path, rr, segs=8)
    tob = B.obj(P + "_CrownBone", tines)
    B.subdivide(tob, 1)
    B.chip(tob, 0.0015, 60.0, seed=1.0)
    B.subdivide(crown_ring, 1)
    B.chip(crown_ring, 0.0008, 80.0, seed=2.0)
    B.wear_mat(tob, M["bone"])
    B.wear_mat(crown_ring, M["gold"])
    crown = B.join([tob, crown_ring], P + "_Crown")
    crown["mats"] = 2
    # --- the candle yoke: nine candles on iron sconces round the shoulders and the upper back, standing on the cope
    cope = bpy.data.objects[P + "_Cope"]
    deps = bpy.context.evaluated_depsgraph_get()
    from mathutils.bvhtree import BVHTree
    cb = bmesh.new()
    for src in (cope, hood):          # the candles stand on whichever is on top: the hood's shoulder cape or the cope
        ev = src.evaluated_get(deps).to_mesh()
        cb.from_mesh(ev)
        src.evaluated_get(deps).to_mesh_clear()
    tree = BVHTree.FromBMesh(cb)
    cb.free()
    cand, sconce, flames = bmesh.new(), bmesh.new(), bmesh.new()
    glow_top = []
    rng = np.random.default_rng(11)
    spots = [(-95, 0.21), (-70, 0.2), (-42, 0.2), (-14, 0.19), (14, 0.19), (42, 0.2), (70, 0.2), (95, 0.21), (0, 0.27)]
    yc = J["neck"].y
    for i, (deg, rr) in enumerate(spots):
        a = math.radians(deg)
        q = Vector((math.sin(a) * rr, yc + math.cos(a) * rr * 0.9, neck_z + 0.5))
        hit, nrm, _, _ = tree.ray_cast(q, Vector((0, 0, -1)), 1.0)
        if hit is None:
            continue
        base = hit + Vector((0, 0, 0.004))
        h = 0.07 + 0.15 * rng.random()
        r = 0.016 + 0.008 * rng.random()
        # the sconce: a flared iron cup with a drip tray, on a short spike into the yoke
        B.tube(sconce, [base - Vector((0, 0, 0.012)), base, base + Vector((0, 0, 0.004)), base + Vector((0, 0, 0.018))],
               [r * 0.5, r * 1.9, r * 1.9, r * 1.25], segs=14)
        cb0 = base + Vector((0, 0, 0.016))
        n = 10
        ring = []
        for j in range(n + 1):
            t = j / n
            z = h * t
            ring.append(cb0 + Vector((0, 0, z)))
        rad = [r * (1.0 + 0.04 * math.sin(j * 1.7 + i)) for j in range(n + 1)]
        rad[-1] = r * 0.82
        rings = B.tube(cand, ring, rad, segs=16)
        # the melted top: a crater, its lip uneven
        topc = cb0 + Vector((0, 0, h))
        # drips down the side: little runs of wax
        for dr in range(5 + int(rng.random() * 4)):
            ang = rng.random() * 2 * math.pi
            ln = 0.02 + rng.random() * h * 0.7
            dv = Vector((math.cos(ang), math.sin(ang), 0))
            path = [topc + dv * r * 0.95 - Vector((0, 0, 0.002 + 0.03 * t * t)) - Vector((0, 0, ln * t)) for t in (0, 0.35, 0.7, 1.0)]
            B.tube(cand, path, [0.0045, 0.0042, 0.0038, 0.0048], segs=6)
        # wax pooled on the tray
        B.tube(cand, [base + Vector((0, 0, 0.012)), base + Vector((0, 0, 0.017))], [r * 1.75, r * 1.5], segs=16)
        # the wick and the flame
        B.tube(cand, [topc - Vector((0, 0, 0.004)), topc + Vector((0, 0, 0.012))], [0.0012, 0.001], segs=5)
        fl = [topc + Vector((0, 0, 0.012 + 0.04 * t)) for t in (0, 0.15, 0.4, 0.7, 1.0)]
        B.tube(flames, fl, [0.002, 0.0075, 0.008, 0.0055, 0.0005], segs=10)
        glow_top.append(topc)
    co = B.obj(P + "_Candles0", cand)
    B.subdivide(co, 1)
    P_ = B.verts(co)
    gt = np.array([list(p) for p in glow_top]) if glow_top else np.zeros((1, 3))
    dmin = np.min(np.linalg.norm(P_[:, None, :] - gt[None, :, :], axis=2), axis=1)
    B.attr(co, "glow", np.clip(1.0 - dmin / 0.05, 0.0, 1.0) ** 2)
    B.wear_mat(co, M["wax"])
    so = B.obj(P + "_Sconces", sconce)
    B.subdivide(so, 1)
    B.chip(so, 0.0008, 90.0, seed=3.0)
    B.wear_mat(so, M["iron"])
    candles = B.join([co, so], P + "_Candles")
    fo = B.obj(P + "_Flames", flames)
    B.wear_mat(fo, M["glow"])
    # --- the torn breast: ribs broken outward round the opening, and the reliquary burning in it
    body = bpy.data.objects[P + "_Body"]
    bv = B.verts(body)
    zc = clav_z - 0.17
    front_y = float(bv[(np.abs(bv[:, 0]) < 0.02) & (np.abs(bv[:, 2] - zc) < 0.03)][:, 1].min())
    ribs = bmesh.new()
    for j, dz in enumerate((0.07, 0.025, -0.02, -0.065)):
        for s in (1, -1):
            z = zc + dz
            st = Vector((s * (0.06 + 0.01 * abs(dz) * 8), front_y + 0.02, z))
            ctrl = st + Vector((s * 0.03, -0.055, 0.01))
            tip = st + Vector((s * (0.02 + 0.01 * j), -0.1 - 0.02 * (j % 2), 0.02 + 0.01 * j))
            n = 8
            path = [(1 - t) ** 2 * st + 2 * (1 - t) * t * ctrl + t * t * tip for t in [i / (n - 1) for i in range(n)]]
            B.tube(ribs, path, [0.0085 * (1 - 0.45 * i / (n - 1)) for i in range(n)], segs=8,
                   prof=lambda k, nn: 1.0 + 0.35 * math.cos(2 * math.pi * k / nn) ** 2)
    rob = B.obj(P + "_Ribs", ribs)
    B.subdivide(rob, 1)
    B.chip(rob, 0.0012, 70.0, seed=4.0)
    B.wear_mat(rob, M["bone"])
    # the reliquary: a gilt casket with a pointed roof and a cross, pierced with arched windows of burning glass
    rc = Vector((0.0, front_y - 0.005, zc + 0.005))
    rb = bmesh.new()
    w, d, h = 0.05, 0.036, 0.062
    bmesh.ops.create_cube(rb, size=1.0)
    for v in rb.verts:
        v.co = Vector((v.co.x * w, v.co.y * d, v.co.z * h)) + rc
    roof = bmesh.new()
    rv = [roof.verts.new(rc + Vector((x * w * 0.56, y * d * 0.56, h * 0.5))) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    ap = roof.verts.new(rc + Vector((0, 0, h * 0.5 + 0.035)))
    for i in range(4):
        roof.faces.new((rv[i], rv[(i + 1) % 4], ap))
    roof.faces.new(list(reversed(rv)))
    ro = B.obj(P + "_RelRoof", roof, smooth=False)
    cr = bmesh.new()
    for a, b_ in ((Vector((0, 0, 0)), Vector((0, 0, 0.03))), (Vector((-0.009, 0, 0.019)), Vector((0.009, 0, 0.019)))):
        B.tube(cr, [rc + Vector((0, 0, h * 0.5 + 0.033)) + a, rc + Vector((0, 0, h * 0.5 + 0.033)) + b_], [0.0028, 0.0028], segs=6)
    cro = B.obj(P + "_RelCross", cr)
    rbo = B.obj(P + "_RelBox", rb, smooth=False)
    for oo in (rbo, ro):
        bv_ = oo.modifiers.new("bv", "BEVEL")
        bv_.width = 0.003
        bv_.segments = 2
        K._apply_mod(oo, bv_)
    rel = B.join([rbo, ro, cro], P + "_Reliquary")
    B.subdivide(rel, 1, simple=True)
    B.chip(rel, 0.0006, 120.0, seed=5.0)
    B.wear_mat(rel, M["gold"])
    # the windows: arched panes of burning glass on the four faces, a coal inside
    gl = bmesh.new()
    for face, (nx, ny) in enumerate(((0, -1), (0, 1), (1, 0), (-1, 0))):
        nv_ = Vector((nx, ny, 0))
        tv = Vector((-ny, nx, 0))
        cen = rc + nv_ * ((d if ny else w) * 0.5 + 0.0015) + Vector((0, 0, -0.004))
        half = (w if ny else d) * 0.3
        prof = []
        for k in range(13):
            t = k / 12
            ang = math.pi * t
            prof.append(cen + tv * (-half * math.cos(ang)) + Vector((0, 0, 0.018 + 0.012 * math.sin(ang))))
        base = [cen + tv * half - Vector((0, 0, 0.022)), cen - tv * half - Vector((0, 0, 0.022))]
        vs = [gl.verts.new(p) for p in [base[1]] + prof + [base[0]]]
        gl.faces.new(vs)
    gobj = B.obj(P + "_Glow0", gl, smooth=False)
    sgl = gobj.modifiers.new("so", "SOLIDIFY")          # panes with a little depth (a bare ngon baked to nothing)
    sgl.thickness = 0.004
    K._apply_mod(gobj, sgl)
    # --- claws, eyes and teeth
    K.claws(P, length=0.055, curl=0.02)
    B.wear_mat(bpy.data.objects[P + "_Claws"], M["bone"])
    K.eyes(P, radius=0.0085, sink=0.009)
    B.wear_mat(bpy.data.objects[P + "_Eyes"], M["ember"])
    tb = bmesh.new()
    mouth = J["mouth"]
    for row, dz, nm in ((0, 0.005, "u"), (1, -0.006, "l")):
        for k in range(10):
            a = math.radians(-60 + 120 * k / 9)
            ctr = Vector((math.sin(a) * 0.025, mouth.y + 0.019 - math.cos(a) * 0.025, mouth.z + dz))
            ht = 0.0085 * (1.15 if 3 <= k <= 6 else 1.0)
            B.tube(tb, [ctr + Vector((0, 0, -ht * 0.5 if row == 0 else ht * 0.5)), ctr + Vector((0, 0, ht * 0.5 if row == 0 else -ht * 0.5))],
                   [0.0033, 0.0022], segs=6)
    to = B.obj(P + "_Teeth", tb)
    B.wear_mat(to, M["bone"])
    # --- the crozier (held-pose coordinates: built standing in his right hand as the idle holds it; rig_extras moves it
    # under the hand's rest). A shaft of 24 vertebrae on an iron ferrule, a spiral crook of smaller ones, a lantern.
    cz = bmesh.new()
    up = Vector((0, 0, 1))
    fwd = Vector((0, -1, 0))
    z = 0.06
    for i in range(24):
        r = 0.022 - 0.004 * (i / 23)
        hh = 0.064 - 0.01 * (i / 23)
        _vertebra(cz, Vector((0, 0, z)), up, fwd, hh * 0.86, r, 1.0)
        z += hh
    top = Vector((0, 0, z))
    # the crook: a spiral curling forward and down, ridged like a spine
    n = 60
    path, radii = [], []
    r0 = 0.17
    for i in range(n):
        t = i / (n - 1)
        th = 1.65 * math.pi * t
        rr = r0 * (1 - 0.42 * t)
        p = top + Vector((0, -r0, 0)) + Vector((0, math.cos(th) * rr, math.sin(th) * rr))
        path.append(p)
        radii.append((0.019 - 0.009 * t) * (1.0 + 0.16 * max(0.0, math.sin(th * 9.0)) ** 3))
    path[0] = top + Vector((0, 0, -0.01))
    B.tube(cz, path, radii, segs=12)
    hang = path[int(n * 0.62)] + Vector((0, 0, -0.012))
    # the ferrule
    B.tube(cz, [Vector((0, 0, 0.0)), Vector((0, 0, 0.03)), Vector((0, 0, 0.07))], [0.004, 0.017, 0.02], segs=12)
    czo = B.obj(P + "_Crozier", cz)
    B.subdivide(czo, 1)
    B.chip(czo, 0.0012, 55.0, seed=6.0)
    B.wear_mat(czo, M["bone"])
    czo["hang"] = list(hang)
    czo["top"] = list(top)
    # the lantern hangs 0.14 below the crook on a chain: iron cage, glass panes, a flame
    lt = bmesh.new()
    lc = hang - Vector((0, 0, 0.14))
    s_ = 0.045
    for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        B.tube(lt, [lc + Vector((x * s_, y * s_, -0.11)), lc + Vector((x * s_, y * s_, 0.0))], [0.0045, 0.0045], segs=6)
    B.tube(lt, [lc + Vector((0, 0, -0.118)), lc + Vector((0, 0, -0.108))], [s_ * 1.5, s_ * 1.5], segs=4)
    B.tube(lt, [lc + Vector((0, 0, -0.004)), lc + Vector((0, 0, 0.006)), lc + Vector((0, 0, 0.04))], [s_ * 1.6, s_ * 1.45, 0.006], segs=4)
    B.tube(lt, [lc + Vector((0, 0, 0.04)), lc + Vector((0, 0, 0.056))], [0.012, 0.012], segs=10)
    for k in range(7):          # the chain: links alternating plane
        zc_ = 0.06 + k * 0.012
        B.tube(lt, [lc + Vector((0, 0, zc_)), lc + Vector((0, 0, zc_ + 0.012))], [0.0035, 0.0035], segs=6)
    lto = B.obj(P + "_Lantern", lt)
    for m_ in list(lto.modifiers):
        lto.modifiers.remove(m_)
    B.subdivide(lto, 1, simple=True)
    B.chip(lto, 0.0008, 90.0, seed=7.0)
    B.wear_mat(lto, M["iron"])
    lg = bmesh.new()
    bmesh.ops.create_cube(lg, size=1.0)
    for v in lg.verts:
        v.co = Vector((v.co.x * s_ * 1.85, v.co.y * s_ * 1.85, v.co.z * 0.1)) + lc + Vector((0, 0, -0.055))
    B.tube(lg, [lc + Vector((0, 0, -0.085)), lc + Vector((0, 0, -0.07)), lc + Vector((0, 0, -0.045)), lc + Vector((0, 0, -0.03))],
           [0.004, 0.012, 0.01, 0.001], segs=8)
    lgo = B.obj(P + "_LanternGlow", lg)
    lgo["held"] = 1
    czo["held"] = 1
    lto["held"] = 1
    # --- the rosary (a loop of bone beads from the belt's left side) and five tally bones on cords at the right
    bt = bpy.data.objects[P + "_Belt"]
    bvv = B.verts(bt)
    zb = float(bvv[:, 2].mean())
    ros = bmesh.new()
    left = bvv[bvv[:, 0] > 0.0]
    a_pt = Vector(left[np.argmin(left[:, 1] + 0.3 * np.abs(left[:, 0] - 0.12))])
    b_pt = Vector(left[np.argmax(left[:, 0])])
    nb = 26
    for k in range(nb):
        t = k / (nb - 1)
        p = a_pt.lerp(b_pt, t) - Vector((0, 0, 0.36 * math.sin(math.pi * t)))
        p += Vector((0.012, -0.012, 0)) * math.sin(math.pi * t)
        rr = 0.0085 if k % 6 else 0.012
        bead = bmesh.ops.create_uvsphere(ros, u_segments=10, v_segments=7, radius=rr)
        bmesh.ops.translate(ros, verts=bead["verts"], vec=p)
    low = a_pt.lerp(b_pt, 0.5) - Vector((0, 0, 0.36)) + Vector((0.012, -0.012, 0))
    B.tube(ros, [low, low - Vector((0, 0, 0.05))], [0.002, 0.002], segs=5)
    sk = bmesh.ops.create_uvsphere(ros, u_segments=12, v_segments=9, radius=0.016)
    bmesh.ops.translate(ros, verts=sk["verts"], vec=low - Vector((0, 0, 0.065)))
    rso = B.obj(P + "_Rosary", ros)
    B.chip(rso, 0.001, 90.0, seed=8.0)
    B.wear_mat(rso, M["bone"])
    rso["anchors"] = [list(a_pt), list(b_pt), list(low)]
    tal = bmesh.new()
    right = bvv[bvv[:, 0] < -0.05]
    hp = Vector(right[np.argmin(right[:, 0])])
    for k in range(5):
        o_ = hp + Vector((0.01 * k - 0.02, -0.02 + 0.012 * k, 0))
        ln = 0.06 + 0.03 * (k % 3)
        top_ = o_ - Vector((0, 0, ln))
        B.tube(tal, [o_, top_], [0.0016, 0.0016], segs=4)
        pts = [top_ - Vector((0, 0, 0.11 * t)) for t in np.linspace(0, 1, 12)]
        rr = [0.0075 * (0.82 if (j % 2 and 2 < j < 10) else 1.0) for j in range(12)]
        B.tube(tal, pts, rr, segs=8)
    tao = B.obj(P + "_Tallies", tal)
    B.chip(tao, 0.0008, 80.0, seed=9.0)
    B.wear_mat(tao, M["bone"])
    tao["anchor"] = list(hp)
    # the glowing parts in one: the reliquary's panes, the lantern's glass and flame (the candle flames are their own)
    glow = B.join([gobj, lgo], P + "_Glow")
    B.wear_mat(glow, M["glow"])
    # every hard part's high: a render subdivision for the bake
    for nm in ("Crown", "Candles", "Ribs", "Reliquary", "Crozier", "Lantern", "Rosary", "Tallies", "Claws", "Teeth"):
        o = bpy.data.objects[P + "_" + nm]
        for p_ in o.data.polygons:
            p_.use_smooth = True


# --------------------------------------------------------------------------------------------------------- the rig
def base_pose(L):
    P = L.pose
    return P(hips=(0, 0.02, -0.05), Hips=(6, 0, 0), Spine=(9, 0, 0), Chest=(11, 0, 0), UpperChest=(7, 0, 0), Neck=(12, 0, 0),
             Head=(-21, 0, 0), LeftShoulder=(4, -3, 0), RightShoulder=(4, -3, 0),
             RightUpperArm=(24, -34, 0), RightLowerArm=(64, 0, -8), RightHand=(-6, 0, 0), handR=0.92,
             LeftUpperArm=(18, -28, 0), LeftLowerArm=(80, 0, 12), LeftHand=(16, 0, 0), handL=0.45,
             footL=(0.03, 0.05, 0, 0), footR=(0.02, -0.06, 0, 0))


def rig_extras(ctx):
    B, BA, L, P = ctx.B, ctx.BA, ctx.L, ctx.P
    arm = bpy.data.objects["UmbralHumanoid"]
    rig = L.Rig(arm)
    base = base_pose(L)
    mats_ = BA.pose_mats(rig, base)
    hand = mats_["RightHand"]
    # the grip: the staff runs through the palm's centre, upright, a touch forward
    h0 = hand.translation
    hy = (hand.to_3x3() @ Vector((0, 1, 0))).normalized()
    grip = h0 + hy * 0.05
    cz = bpy.data.objects[P + "_Crozier"]
    # held coordinates: the crozier was built at the origin standing up; stand it in the hand at its grip height
    grip_h = 0.98
    tilt = Matrix.Rotation(math.radians(-6), 4, "X")
    place = Matrix.Translation(grip) @ tilt @ Matrix.Translation(Vector((0, 0, -grip_h)))
    Mh = BA.held(rig, base, "RightHand") @ place
    for nm in ("Crozier", "Lantern", "Glow"):
        o = bpy.data.objects[P + "_" + nm]
        if nm == "Glow":
            continue
        B.transform(o, Mh)
    # the lantern's glass is in the Glow part with the reliquary's: move only its own vertices (those near the lantern)
    glow = bpy.data.objects[P + "_Glow"]
    hang0 = Vector(cz["hang"])
    # the lantern's glass and flame move with it, whole pieces (the reliquary's panes stay)
    bm = bmesh.new()
    bm.from_mesh(glow.data)
    bm.verts.ensure_lookup_table()
    seen = set()
    for v0 in bm.verts:
        if v0.index in seen:
            continue
        isl, stack = [], [v0]
        seen.add(v0.index)
        while stack:
            x = stack.pop()
            isl.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    stack.append(y)
        c = sum((x.co for x in isl), Vector()) / len(isl)
        if (c - (hang0 - Vector((0, 0, 0.2)))).length < 0.3:
            for x in isl:
                x.co = Mh @ x.co
    bm.to_mesh(glow.data)
    bm.free()
    glow.data.update()
    hang = Mh @ hang0
    staff_dir = (Mh.to_3x3() @ Vector((0, 0, 1))).normalized()
    grip_rest = Mh @ Vector((0, 0, grip_h))
    bones = [("Prop_crozier", "RightHand", grip_rest, grip_rest + staff_dir * 0.3)]
    low = Mh @ (hang0 - Vector((0, 0, 0.14)))
    bones += [("Cloth_lantern_0", "Prop_crozier", hang, hang.lerp(low, 0.5)),
              ("Cloth_lantern_1", "Cloth_lantern_0", hang.lerp(low, 0.5), low)]
    J = ctx.K.joints_v(P)
    pel = J["pelvis"]
    # the cope: seven chains down the back and sides, two down the open fronts
    cope = bpy.data.objects[P + "_Cope"]
    cv = B.verts(cope)
    neck = J["neck"]
    chains = []
    for k, deg in enumerate((-115, -80, -45, -15, 15, 45, 80, 115)):
        a = math.radians(deg)
        dirv = np.array([math.sin(a), math.cos(a) * 0.86, 0.0])
        rr = cv[:, :2] - np.array([0.0, neck.y])
        d2 = np.abs(rr @ np.array([dirv[1], -dirv[0]]))            # off the line
        along = rr @ dirv[:2]
        sel = cv[(d2 < 0.05) & (along > 0)]
        if len(sel) < 4:
            continue
        topp = sel[np.argmax(sel[:, 2] - 0.0 * along[(d2 < 0.05) & (along > 0)])]
        botp = sel[np.argmin(sel[:, 2])]
        t0 = Vector(topp) + Vector((0, 0, -0.06))
        t1 = Vector(botp) + Vector((0, 0, 0.02))
        bones += B.chain("cloak_%d" % k, "UpperChest", t0, t1, 4)
        chains.append(["Cloth_cloak_%d_%d" % (k, i) for i in range(4)])
    ctx_ch = {"cope": chains}
    # the robe: eight chains round the skirt from the belt to the hem
    robe = bpy.data.objects[P + "_Robe"]
    rv = B.verts(robe)
    rch = []
    for k in range(8):
        a = 2 * math.pi * k / 8
        dirv = np.array([math.sin(a), -math.cos(a)])
        ang = np.arctan2(rv[:, 0], -(rv[:, 1] - pel.y))
        sel = rv[np.abs(((ang - a + math.pi) % (2 * math.pi)) - math.pi) < 0.2]
        topp = sel[np.argmax(sel[:, 2])]
        botp = sel[np.argmin(sel[:, 2])]
        t0 = Vector(topp) + Vector((0, 0, -0.18))
        t1 = Vector(botp) + Vector((0, 0, 0.03))
        bones += B.chain("robe_%d" % k, "Hips", t0, t1, 3)
        rch.append(["Cloth_robe_%d_%d" % (k, i) for i in range(3)])
    ctx_ch["robe"] = rch
    # the sleeves: four chains each from the forearm down the bell
    for side, sd, low_b in (("L", "l", "LeftLowerArm"), ("R", "r", "RightLowerArm")):
        sl = bpy.data.objects[P + "_Sleeve" + side]
        sv = B.verts(sl)
        el, wr = J[sd + "-elbow"], J[sd + "-hand"]
        axis = (wr - el).normalized()
        sch = []
        side_v = axis.cross(Vector((0, 0, 1))).normalized()
        up_v = side_v.cross(axis).normalized()
        for k in range(4):
            a = 2 * math.pi * k / 4 + math.pi * 0.25
            dv = side_v * math.cos(a) + up_v * math.sin(a)
            rel = sv - np.array(el)
            along = rel @ np.array(axis)
            radial = rel - np.outer(along, np.array(axis))
            sel = sv[(radial @ np.array(dv)) > 0.6 * np.linalg.norm(radial, axis=1)]
            if len(sel) < 4:
                continue
            al = (sel - np.array(el)) @ np.array(axis)
            t0 = Vector(sel[np.argmin(al)])
            t1 = Vector(sel[np.argmax(al)])
            nm = "sleeve%s_%d" % (side, k)
            bones += B.chain(nm, low_b, t0, t1, 3)
            sch.append(["Cloth_%s_%d" % (nm, i) for i in range(3)])
        ctx_ch["sleeve" + side] = sch
    # the rosary: two chains from its anchors to the loop's bottom; the tallies one
    ros = bpy.data.objects[P + "_Rosary"]
    a_pt, b_pt, low_r = [Vector(x) for x in ros["anchors"]]
    bones += B.chain("belt_0", "Hips", a_pt, low_r + Vector((0, 0, 0.03)), 3)
    bones += B.chain("belt_1", "Hips", b_pt, low_r + Vector((0, 0, 0.03)), 3)
    tal = bpy.data.objects[P + "_Tallies"]
    hp = Vector(tal["anchor"])
    bones += B.chain("belt_2", "Hips", hp, hp - Vector((0, 0, 0.18)), 2)
    B.add_bones(bones)
    bpy.data.scenes[0]["aaa_chains"] = __import__("json").dumps(ctx_ch)


def bind(ctx):
    import json
    B, K, P = ctx.B, ctx.K, ctx.P
    body = bpy.data.objects[P + "_Body"]
    ch = json.loads(bpy.data.scenes[0]["aaa_chains"])
    arm = bpy.data.objects["UmbralHumanoid"]
    J = K.joints_v(P)
    # the tunic and the belt follow the body
    for nm in ("Tunic", "Belt"):
        B.transfer(bpy.data.objects[P + "_" + nm], body)
    # the robe: the body's weights at the belt, the chains below
    robe = bpy.data.objects[P + "_Robe"]
    B.transfer(robe, body)
    w_body = B.weights_of(robe)
    B.weight_chains(robe, ch["robe"], "Hips", root_band=0.2)
    rv = B.verts(robe)
    ztop = rv[:, 2].max()
    f = B.sm(ztop - 0.16, ztop - 0.04, rv[:, 2])                # 1 at the belt: the body's weights; the chains below
    B.mix_weights(robe, w_body, f)
    # the cope: the upper chest and shoulders near the neck, the chains below
    cope = bpy.data.objects[P + "_Cope"]
    B.transfer(cope, body)
    w_body = B.weights_of(cope)
    B.weight_chains(cope, ch["cope"], "UpperChest", root_band=0.18)
    cv = B.verts(cope)
    dn = np.linalg.norm(cv - np.array(J["neck"]), axis=1)        # (3D: the cope hangs straight down behind the neck)
    B.mix_weights(cope, w_body, 1.0 - B.sm(0.17, 0.27, dn))
    B.remap_groups(cope, dict(B.ARMS_TO_SHOULDERS, **B.NECK_TO_CHEST))
    # the hood rides the head above the jaw, the upper chest below
    hood = bpy.data.objects[P + "_Hood"]
    B.transfer(hood, body)
    w_body = B.weights_of(hood)
    hv = B.verts(hood)
    head_w = B.sm(J["jaw"].z - 0.02, J["jaw"].z + 0.05, hv[:, 2])
    w_head = {"Head": np.ones(len(hv))}
    B.mix_weights(hood, w_head, head_w)
    B.remap_groups(hood, dict(B.ARMS_TO_SHOULDERS, **B.JAW_TO_HEAD))
    # sleeves: the forearm at the cuff, the chains down the bell
    for side, low_b in (("L", "LeftLowerArm"), ("R", "RightLowerArm")):
        sl = bpy.data.objects[P + "_Sleeve" + side]
        B.transfer(sl, body)
        w_body = B.weights_of(sl)
        B.weight_chains(sl, ch["sleeve" + side], low_b, root_band=0.08)
        sv = B.verts(sl)
        el = np.array(J[("l" if side == "L" else "r") + "-elbow"])
        dd = np.linalg.norm(sv - el, axis=1)
        B.mix_weights(sl, w_body, 1.0 - B.sm(0.08, 0.16, dd))
    # rigid parts
    B.rigid(bpy.data.objects[P + "_Crown"], "Head")
    B.rigid(bpy.data.objects[P + "_Teeth"], "Head")
    B.rigid(bpy.data.objects[P + "_Crozier"], "Prop_crozier")
    B.rigid(bpy.data.objects[P + "_Lantern"], "Cloth_lantern_1")
    B.rigid(bpy.data.objects[P + "_Ribs"], "UpperChest")
    B.rigid(bpy.data.objects[P + "_Reliquary"], "UpperChest")
    side = lambda p: "LeftShoulder" if p.x > 0.13 else ("RightShoulder" if p.x < -0.13 else "UpperChest")
    for nm in ("Candles", "Flames"):
        B.bind_islands(bpy.data.objects[P + "_" + nm], side)         # a candle (or a flame) whole on one bone
    glow = bpy.data.objects[P + "_Glow"]
    B.bind_islands(glow, lambda p: "Cloth_lantern_1" if (p - _lantern_c()).length < 0.3 else "UpperChest")
    B.rigid(bpy.data.objects[P + "_Eyes"], "Head")                  # (the profile's eye bones do not deform)
    claws = bpy.data.objects[P + "_Claws"]
    _per_vertex(claws, K.finger_tip_bone(P))
    ros = bpy.data.objects[P + "_Rosary"]
    B.weight_chains(ros, [ch_ for ch_ in (["Cloth_belt_0_%d" % i for i in range(3)], ["Cloth_belt_1_%d" % i for i in range(3)])],
                    "Hips", root_band=0.03)
    B.weight_chains(bpy.data.objects[P + "_Tallies"], [["Cloth_belt_2_0", "Cloth_belt_2_1"]], "Hips", root_band=0.02, k_near=1)
    for nm in ("Tunic", "Belt", "Robe", "Cope", "Hood", "SleeveL", "SleeveR"):
        B.smooth_weights(bpy.data.objects[P + "_" + nm])
    for nm in ("Rosary", "Tallies"):
        B.normalize_weights(bpy.data.objects[P + "_" + nm])


def _lantern_c():
    arm = bpy.data.objects["UmbralHumanoid"]
    b = arm.data.bones["Cloth_lantern_1"]
    return b.tail_local - Vector((0, 0, 0.05))


def _per_vertex(o, fn):
    arm = bpy.data.objects["UmbralHumanoid"]
    for m in list(o.modifiers):
        if m.type == "ARMATURE":
            o.modifiers.remove(m)
    o.vertex_groups.clear()
    for v in o.data.vertices:
        bn = fn(o.matrix_world @ v.co)
        gp = o.vertex_groups.get(bn) or o.vertex_groups.new(name=bn)
        gp.add([v.index], 1.0, "REPLACE")
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


def _by_side(B, o):
    _per_vertex(o, lambda p: "LeftShoulder" if p.x > 0.13 else ("RightShoulder" if p.x < -0.13 else "UpperChest"))


def post_game(ctx):
    B, P = ctx.B, ctx.P
    gb = bpy.data.objects["G_Body"]
    covers = [bpy.data.objects[P + "_" + n] for n in ("Tunic", "Robe", "SleeveL", "SleeveR", "Cope", "Hood")]
    J = ctx.K.joints_v(P)
    hands = [np.array(J["l-hand"]), np.array(J["r-hand"])]
    head = np.array((J["head"] + J["head-2"]) * 0.5)

    def keep(Pp):
        k = np.linalg.norm(Pp - head, axis=1) < 0.13
        for h in hands:
            k |= np.linalg.norm(Pp - h, axis=1) < 0.13
        return k
    B.cull_hidden(gb, covers, reach=0.08, keep=keep)


# --------------------------------------------------------------------------------------------------------- clips
def clips(ctx, rig):
    L, BA = ctx.L, ctx.BA
    P, add = L.pose, L.add
    b = base_pose(L)
    sc = L.scale

    def d(**kw):
        return add(b, P(**kw))
    lag = {"Head": 4.0, "Neck": 5.0, "LeftHand": 5.0, "RightHand": 6.0, "LeftLowerArm": 5.5}

    def breath_post(t, f):
        BA.breathe(t, f, rate=1.0 / 3.0, k=1.2)
    # idle: six seconds, two long breaths; the weight eases onto the staff side and back; his left hand counts (the
    # fingers tick down one by one), the head turns to survey his dead
    count = lambda k: P(handL=0.45 + 0.25 * k, LeftHand=(16 + 6 * k, 0, 0))
    idle = BA.Clip("idle", 6.0, [
        (0.0, b),
        (1.4, add(d(hips=(0.012, 0.02, -0.05), Hips=(6, 1.5, 0), Head=(-23, 0, 8)), count(1))),
        (2.2, add(d(Head=(-22, 0, 10)), count(0))),
        (3.0, add(d(hips=(-0.006, 0.02, -0.052), Hips=(6, -1, 0), Head=(-20, 0, -4)), count(1))),
        (4.4, add(d(hips=(-0.012, 0.02, -0.05), Hips=(6, -1.5, 0), Head=(-23, 0, -9)), count(0))),
        (5.2, add(d(Head=(-21, 0, -3)), count(1))),
    ], loop=True, post=breath_post, lag=lag, meta={"loop": True})
    # walk: a long slow hunched stride, the crozier carried (no arm swing on the right), the left hand swinging a little
    G = dict(T=1.5, L=1.2, duty=0.64, lift=0.075, drop=0.03, bounce=0.03, sway=0.028, roll=3.0, pt=6.0, ct=7.0, sw=10.0,
             ek=6.0, heel=12.0, toe=22.0, hold_Right=True)
    walk = BA.loco("walk", d(hips=(0, 0.04, -0.03), Spine=(12, 0, 0), Chest=(13, 0, 0)), G)
    # the tell (the shared windup): he rears, the crozier swung up overhead in both... in his right hand, the left flung
    # back for balance; then the strike brings it down like a hammer
    dip = d(hips=(0, 0.02, -0.08), Spine=(14, 0, 0), Chest=(15, 0, 0), RightUpperArm=(18, -30, 0), RightLowerArm=(50, 0, 0))
    coil = d(hips=(0, -0.06, -0.06), Hips=(-4, 0, 8), Spine=(-10, 0, 8), Chest=(-14, 0, 10), UpperChest=(-8, 0, 0),
             Neck=(-4, 0, 0), Head=(4, 0, -6), RightShoulder=(-6, 10, 0), RightUpperArm=(160, -12, 0), RightLowerArm=(30, 0, 0),
             RightHand=(-12, 0, 0), LeftUpperArm=(36, 30, 0), LeftLowerArm=(30, 0, 0), handL=0.8,
             footL=(0.03, 0.22, 0, 0), footR=(0.03, -0.2, 0, 0))
    over = add(coil, sc(add(coil, sc(b, -1.0)), 0.06))
    windup = BA.Clip("windup", 1.0, [(0.0, b), (0.22, dip), (0.78, over, "in"), (1.0, coil)], lag=lag, meta={"loop": False})

    def hold_post(t, f):
        ph = (t / 1.0) % 1.0
        f["RightUpperArm.p"] = f.get("RightUpperArm.p", 0.0) + 2.0 * math.sin(2 * math.pi * 2 * ph)
        f["Chest.p"] = f.get("Chest.p", 0.0) - 1.4 * math.sin(2 * math.pi * ph)
        f["Head.t"] = f.get("Head.t", 0.0) + 2.0 * math.sin(2 * math.pi * ph + 1.0)
        f["hips.u"] = f.get("hips.u", 0.0) + 0.006 * math.sin(2 * math.pi * 2 * ph)
    hold = BA.Clip("windup_hold", 1.0, [(0.0, coil)], loop=True, post=hold_post, meta={"loop": True})
    swing = add(coil, sc(add(d(Spine=(10, 0, 0), RightUpperArm=(120, -12, 0)), sc(coil, -1.0)), 0.3))
    smash = d(hips=(0, 0.12, -0.13), Hips=(8, 0, -4), Spine=(13, 0, -6), Chest=(11, 0, -6), UpperChest=(5, 0, 0), Neck=(2, 0, 0),
              Head=(-8, 0, 4), RightShoulder=(10, -6, 0), RightUpperArm=(70, -14, 0), RightLowerArm=(12, 0, 0),
              RightHand=(8, 0, 0), LeftUpperArm=(30, 26, 0), LeftLowerArm=(40, 0, 0), handL=0.6,
              footL=(0.03, 0.36, 0, 0), footR=(0.03, -0.22, 0, -14, 0, 0, 14))
    sink = add(smash, P(Spine=(4, 0, 0), Chest=(4, 0, 0), hips=(0, 0.02, -0.02), RightUpperArm=(-6, 0, 0)))
    rec = add(b, sc(add(sink, sc(b, -1.0)), 0.3))
    strike = BA.Clip("strike", 1.25, [(0.0, coil), (0.07, swing, "in"), (0.14, smash, "in"), (0.32, sink, "out"), (0.75, rec),
                                     (1.25, b)], lag={"Head": 8.0, "LeftHand": 8.0, "LeftLowerArm": 8.0},
                    meta={"loop": False, "contact": 0.14})
    reel = d(hips=(0.03, -0.1, -0.07), Hips=(-10, 4, 6), Spine=(-12, 6, 4), Chest=(-14, 8, 4), Head=(-30, 10, 10),
             RightUpperArm=(30, -10, 0), LeftUpperArm=(-10, 40, 0), LeftLowerArm=(30, 0, 0), handL=0.2,
             footL=(0.03, -0.1, 0.03, 0), footR=(0.02, -0.2, 0, 0))
    slump = d(hips=(0, 0.04, -0.2), Hips=(14, 0, 0), Spine=(16, 0, 0), Chest=(16, 0, 0), Head=(4, 0, 0), Neck=(10, 0, 0),
              RightUpperArm=(14, -30, 0), RightLowerArm=(40, 0, 0), LeftUpperArm=(10, 10, 0), LeftLowerArm=(40, 0, 0),
              footL=(0.04, 0.05, 0, 0), footR=(0.03, -0.12, 0, 0))
    stagger = BA.Clip("stagger", 1.8, [(0.0, b), (0.1, reel, "out"), (0.55, slump), (1.25, add(slump, P(Head=(6, 0, 8), Chest=(4, 0, 0)))),
                                      (1.8, b)], lag=lag, meta={"loop": False})
    inhale = d(hips=(0, -0.02, -0.04), Spine=(-4, 0, 0), Chest=(-8, 0, 0), UpperChest=(-8, 0, 0), Head=(-10, 0, 0))
    cry = d(hips=(0, 0.0, -0.05), Spine=(-8, 0, 0), Chest=(-16, 0, 0), UpperChest=(-10, 0, 0), Neck=(-14, 0, 0), Head=(-30, 0, 0),
            Jaw=(26, 0, 0), RightUpperArm=(60, -10, 0), RightLowerArm=(20, 0, 0), LeftUpperArm=(110, 30, 0), LeftLowerArm=(10, 0, 0),
            handL=0.1)

    def howl_post(t, f):
        if 0.6 < t < 1.5:
            k = BA.smooth01((t - 0.6) / 0.15) * (1.0 - BA.smooth01((t - 1.35) / 0.15))
            f["Jaw.p"] = f.get("Jaw.p", 0.0) + 5.0 * k * math.sin(2 * math.pi * 6.0 * t)     # (9 Hz on 30 fps read as a jitter)
            f["Head.t"] = f.get("Head.t", 0.0) + 2.5 * k * math.sin(2 * math.pi * 4.0 * t)
    howl = BA.Clip("howl", 2.0, [(0.0, b), (0.45, inhale), (0.65, cry), (1.45, add(cry, P(Head=(-4, 0, 0)))), (2.0, b)],
                  post=howl_post, lag=lag, meta={"loop": False})
    # death: the crozier goes first; he sinks to his knees, the count finished, and folds forward over them
    kneel = d(hips=(0, 0.1, -0.52), Hips=(30, 0, 0), Spine=(10, 0, 0), Chest=(10, 0, 0), Head=(10, 0, 0),
              RightUpperArm=(0, -20, 0), RightLowerArm=(20, 0, 0), handR=0.3, LeftUpperArm=(6, 0, 0), LeftLowerArm=(30, 0, 0),
              footL=(0.05, -0.18, 0.0, 70, 0, 0, -60), footR=(0.05, -0.24, 0.0, 70, 0, 0, -60))
    fold = add(kneel, P(hips=(0, 0.05, -0.08), Hips=(20, 0, 0), Spine=(20, 0, 0), Chest=(20, 0, 0), UpperChest=(10, 0, 0),
                        Neck=(10, 0, 0), Head=(14, 0, 6), RightUpperArm=(20, 0, 0), LeftUpperArm=(30, 0, 0)))
    death = BA.Clip("death", 2.6, [(0.0, b), (0.35, d(hips=(0, -0.04, -0.08), Chest=(-10, 0, 0), Head=(-34, 0, 0), handR=0.4)),
                                  (1.2, kneel, "in"), (2.0, fold), (2.6, add(fold, P(Head=(4, 0, 0))))],
                   lag=lag, meta={"loop": False})
    # --- his rites
    to_bell = d(hips=(0, -0.02, -0.03), Spine=(-4, 0, 0), Chest=(-10, 0, 0), Neck=(-8, 0, 0), Head=(-12, 0, 0),
                RightShoulder=(-4, 12, 0), RightUpperArm=(150, -14, 0), RightLowerArm=(26, 0, 0),
                LeftUpperArm=(50, 20, 0), LeftLowerArm=(50, 0, 0), handL=0.2)
    lift = d(RightUpperArm=(80, -20, 0), RightLowerArm=(40, 0, 0), Head=(-26, 0, 0), Chest=(-4, 0, 0), hips=(0, 0.0, -0.04))
    plant = d(hips=(0, 0.06, -0.12), Spine=(12, 0, 0), Chest=(10, 0, 0), Head=(-6, 0, 0), RightUpperArm=(30, -20, 0),
              RightLowerArm=(30, 0, 0), footR=(0.02, 0.1, 0, 0))

    def tremble(t, f):
        if 0.7 < t < 3.4:
            k = BA.smooth01((t - 0.7) / 0.3) * (1 - BA.smooth01((t - 3.1) / 0.3))
            f["RightUpperArm.p"] = f.get("RightUpperArm.p", 0.0) + 2.2 * k * math.sin(2 * math.pi * 5 * t)
            f["Chest.t"] = f.get("Chest.t", 0.0) + 1.2 * k * math.sin(2 * math.pi * 5 * t)
    toll = BA.Clip("toll", 4.8, [(0.0, b), (0.7, to_bell), (2.5, add(to_bell, P(Chest=(-3, 0, 0), Head=(-4, 0, 0)))), (3.3, lift),
                                (3.62, plant, "in"), (3.9, lift, "out"), (4.1, plant, "in"), (4.8, b)],
                  post=tremble, lag=lag, meta={"loop": False, "contact": [3.62, 4.1]})
    claw_up = d(Spine=(-4, 0, 0), Chest=(-12, 0, -8), Head=(-34, 0, 0), LeftShoulder=(-6, 14, 0), LeftUpperArm=(165, 10, 0),
                LeftLowerArm=(10, 0, 0), LeftHand=(-10, 0, 0), handL=0.1)
    bone_rain = BA.Clip("bone_rain", 2.0, [(0.0, b), (0.5, claw_up), (1.3, add(claw_up, P(Chest=(0, 0, 14), handL=0.6))),
                                          (2.0, b)], lag=lag, meta={"loop": False})
    raise2 = d(Spine=(-6, 0, 0), Chest=(-10, 0, 0), Head=(-20, 0, 0), RightUpperArm=(118, -16, 0), RightLowerArm=(30, 0, 0),
               LeftUpperArm=(120, 24, 0), LeftLowerArm=(30, 0, 0), handL=0.3)
    drive = d(hips=(0, 0.08, -0.26), Hips=(8, 0, 0), Spine=(14, 0, 0), Chest=(12, 0, 0), Head=(4, 0, 0), RightUpperArm=(36, -20, 0),
              RightLowerArm=(20, 0, 0), LeftUpperArm=(40, 10, 0), LeftLowerArm=(40, 0, 0), handL=0.8,
              footL=(0.05, 0.12, 0, 0), footR=(0.04, -0.12, 0, 0))
    grave = BA.Clip("grave_spikes", 2.0, [(0.0, b), (0.8, raise2), (1.08, drive, "in"), (1.5, add(drive, P(Spine=(4, 0, 0)))),
                                         (2.0, b)], lag=lag, meta={"loop": False, "contact": 1.08})
    wide_r = d(hips=(0, -0.02, -0.06), Hips=(0, 0, -18), Spine=(4, 0, -20), Chest=(4, 0, -22), Head=(-16, 0, 18),
               RightUpperArm=(80, 40, 0), RightLowerArm=(20, 0, 0), LeftUpperArm=(40, 10, 0), footR=(0.03, -0.14, 0, 0))
    wound = add(wide_r, P(Spine=(0, 0, -8), Chest=(0, 0, -8), RightUpperArm=(4, 8, 0)))
    wide_mid = d(hips=(0, 0.08, -0.12), Hips=(6, 0, 4), Spine=(10, 0, 6), Chest=(8, 0, 6), RightUpperArm=(82, -10, 0),
                 RightLowerArm=(10, 0, 0), footL=(0.03, 0.2, 0, 0))
    wide_l = d(hips=(0, 0.08, -0.12), Hips=(6, 0, 18), Spine=(10, 0, 22), Chest=(8, 0, 24), Head=(-18, 0, -14),
               RightUpperArm=(70, -50, 0), RightLowerArm=(14, 0, 0), LeftUpperArm=(20, 34, 0), footL=(0.03, 0.2, 0, 0))
    sweep = BA.Clip("sweep", 2.0, [(0.0, b), (0.5, wide_r), (0.92, wound), (1.05, wide_mid, "in"), (1.17, wide_l),
                                  (1.45, add(wide_l, P(Spine=(0, 0, 6), Chest=(0, 0, 6)))), (2.0, b)],
                  lag=lag, meta={"loop": False, "contact": 1.05})
    open_ = d(hips=(0, -0.02, 0.02), Spine=(-10, 0, 0), Chest=(-18, 0, 0), UpperChest=(-8, 0, 0), Neck=(-10, 0, 0), Head=(-26, 0, 0),
              RightUpperArm=(70, 46, 0), RightLowerArm=(20, 0, 0), LeftUpperArm=(70, 60, 0), LeftLowerArm=(10, 0, 0), handL=0.1)
    requiem = BA.Clip("requiem", 3.0, [(0.0, b), (0.8, open_), (2.2, add(open_, P(hips=(0, 0, 0.03), Head=(-12, 0, 0),
                                                                                         Chest=(-6, 0, 0)))), (3.0, b)],
                     post=breath_post, lag=lag, meta={"loop": False})
    beckon = d(Chest=(4, 0, 0), Head=(-16, 0, 0), LeftUpperArm=(70, -8, 0), LeftLowerArm=(70, 0, 0), LeftHand=(-10, 0, 0), handL=0.75)
    beck2 = add(beckon, P(handL=-0.3, LeftHand=(20, 0, 0)))
    tithe = BA.Clip("tithe", 1.6, [(0.0, b), (0.4, beckon), (0.7, beck2), (1.0, beckon), (1.3, beck2), (1.6, b)], lag=lag,
                   meta={"loop": False})
    return [idle, walk, windup, hold, strike, stagger, howl, death, toll, bone_rain, grave, sweep, requiem, tithe]


# ------------------------------------------------------------------------------------------------------- review
def stage_review(ctx):
    review(ctx, ctx.spec)


def review(ctx, spec, clips_at=(("idle", 0.0), ("windup", 1.0), ("strike", 0.14), ("sweep", 1.05), ("requiem", 1.8),
                                  ("toll", 1.4))):
    """Night turntable (the idle pose), close-ups, and key frames of the clips, CPU Cycles <= 1280 px."""
    import os
    B, K, L = ctx.B, ctx.K, ctx.L
    for o in bpy.data.objects:
        if o.type == "MESH" and not o.name.startswith("G_"):
            o.hide_render = True
    parts = [o for o in bpy.data.objects if o.name.startswith("G_")]
    for name, (pl, _) in spec.ATLAS.items():
        m = B.game_material("RV_" + name, ctx.tex, "%s_%s" % (ctx.boss, name), double=False)
        bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Emission Strength"].default_value = 6.0
        for p in list(pl) + [name.capitalize()]:
            gobj = bpy.data.objects.get("G_" + p)
            if gobj:
                gobj.data.materials.clear()
                gobj.data.materials.append(m)
    B.night_rig()
    arm = bpy.data.objects["UmbralHumanoid"]
    rig = spec.make_rig(ctx, arm) if hasattr(spec, "make_rig") else L.Rig(arm)
    cl = {c.name: c for c in spec.clips(ctx, rig)}

    def strike_pose(nm, t):
        c = cl[nm]
        c.bake(rig)
        ctx.BA.apply_frame(rig, c, min(int(round(t * L.FPS)), c.nframes))
    if arm.animation_data:
        arm.animation_data.use_nla = False
        arm.animation_data.action = None
    strike_pose("idle", 0.0)
    B.render_views(parts, os.path.join(ctx.shots, "turntable.png"),
                   [(0.3, -1, 0.12), (1, -0.15, 0.08), (0.4, 1, 0.15), (-1, -0.3, 0.1)], res=(560, 840), samples=48)
    H = getattr(spec, "HEAD_Z", 1.6)
    B.render_views(parts, os.path.join(ctx.shots, "closeup.png"),
                   [((0.25, -1, 0.1), Vector((0, -0.05, H)), 1.0), ((0.2, -1, -0.15), Vector((0, -0.08, H - 0.4)), 0.9),
                    ((1, -0.6, 0.3), Vector((0.1, 0, H - 0.1)), 1.0)], res=(640, 640), samples=64)
    for nm, t in clips_at:
        if nm in cl:
            strike_pose(nm, t)
            B.render_views(parts, os.path.join(ctx.shots, "pose_%s_%.2f.png" % (nm, t)), [(0.6, -1, 0.15)], res=(480, 720),
                           samples=32, size=1.2)
