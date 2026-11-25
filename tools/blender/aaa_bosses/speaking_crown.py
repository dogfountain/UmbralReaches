"""The Speaking Crown (the fallen Hierarch's cantor, the West Marches, r37), AAA (25 Nov). Same voice, same fight:

The colossus's head was hollow so one voice could be heard across the Marches, and the boy who spoke the edicts through it
was never let out. Now the crown and the horn speak on their own. A heavy, broad husk in a robe of deep indigo wool,
over it a cope of carved grey-violet stone: a yoke over the chest and back, great domed pauldrons, and a bell of stone
plates hung on bronze rings from the girdle to the shins, which swing and knock as it walks; cracks in the stone glow
with embers. Thick arms in stone bracers, huge fists bound in bronze, stone greaves. Where a head should be a bronze
speaking-horn rises from the shoulders, tipped forward, its mouth six bronze petals that close to a bud at rest and
flower open when it speaks (the tell; the throat burning within is the weak point); round the horn's root a crown of
stone tines; prayer flags knotted about the collar; a girdle of small bronze bells.

Palette (the Moor and the Crowns: grey-violet stone, ochre, wind-bent gorse gold; vibrant dark): grey-violet stone, deep
indigo wool, bronze with teal verdigris in the hollows, ember-orange cracks and throat, flags in crimson, saffron, teal.
Body units: 2.25 m to the horn's rim (the old model's).
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

PREFIX = "SC"
GLB = "vb_speaking_crown.glb"
HEIGHT = 1.78
HEAD_Z = 1.9
MACRO = {"gender": 1.0, "age": 0.6, "muscle": 0.85, "weight": 0.75, "height": 0.9, "proportions": 0.25}
TARGETS = {}
for _s in ("l", "r"):
    TARGETS.update({f"hands/{_s}-hand-scale-incr": 1.0, f"arms/{_s}-lowerarm-muscle-incr": 0.6})
STARVE = 0.0
SKIN = 0.6

LEG_COVERS = ("Robe", "Plates")        # the game body's legs under these go at export (aaa_boss.cull_legs)
RATIOS = {"Body": 1.0, "Robe": 1.0, "Sleeves": 0.5, "Yoke": 0.18, "Pauldrons": 0.2, "Plates": 0.2, "Rings": 0.35, "Bracers": 0.22,
          "Greaves": 0.25, "Horn": 0.22, "Petals": 0.3, "Tines": 0.3, "Flags": 1.0, "Bells": 0.35, "Throat": 1.0}
THICK = {"Robe": 0.005, "Sleeves": 0.004, "Flags": 0.002}
ATLAS = {"body": (["Body"], 2048), "gear": ([p for p in RATIOS if p != "Body"], 4096)}
SOURCE = {"Body": "SC_High"}
BAKE = {"body": {"cage": 0.012, "ray": 0.04}, "gear": {"cage": 0.01, "ray": 0.04}}
PETALS = ["Prop_petal_%d" % i for i in range(6)]
TIPS = (("Head", (0.0, 0.4, 0.0)),)
MEASURE = {"throat": ("SC_Throat", "Head")}


def mats(B):
    M = {}
    M["skin"] = B.src_mat("SC_skin", (0.12, 0.1, 0.1), (0.3, 0.26, 0.24), nscale=6, rough=(0.6, 0.85), grime=(0.03, 0.3))
    M["wool"] = B.src_mat("SC_wool", (0.012, 0.016, 0.055), (0.05, 0.06, 0.2), nscale=5, rough=(0.78, 0.95), cc0="Fabric085",
                          cc0_scale=7, cc0_detail=0.7, bump=0.7, grime=(0.06, 0.3), hem=(0.3, (0.06, 0.05, 0.04)), fine=0.15)
    M["stone"] = B.src_mat("SC_stone", (0.07, 0.06, 0.08), (0.30, 0.27, 0.32), nscale=3, rough=(0.62, 0.92), cc0="Rock030",
                           cc0_scale=3.5, cc0_detail=0.85, bump=1.0, bump_dist=0.006, grime=(0.05, 0.25), wear=(0.46, 0.43, 0.47),
                           wear_amt=0.6, emit=((1.0, 0.34, 0.06), 1.0), emit_mask=("crack", 3.5, 0.02), streak=0.3,
                           band=((0.42, 0.36, 0.3), 0.0, 0.7, 14.0))
    M["bronze"] = B.src_mat("SC_bronze", (0.06, 0.09, 0.075), (0.42, 0.28, 0.12), nscale=7, rough=(0.3, 0.65), metal=0.95,
                            cc0="Metal013", cc0_scale=5, cc0_detail=0.6, bump=0.5, wear=(0.75, 0.52, 0.25), wear_amt=0.8,
                            grime=(0.03, 0.2))
    M["flag"] = B.src_mat("SC_flag", (0.22, 0.03, 0.04), (0.6, 0.42, 0.1), nscale=2.2, rough=(0.7, 0.9), cc0="Fabric032",
                          cc0_scale=12, cc0_detail=0.4, bump=0.3, grime=(0.02, 0.5), streak=0.4)
    M["throat"] = B.src_mat("SC_throat", (0.4, 0.1, 0.02), (0.8, 0.3, 0.05), nscale=8, rough=(0.3, 0.5), grime=None,
                            emit=((1.0, 0.45, 0.08), 1.0), fine=0.0)
    return M


def build_body(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    B.body(P, MACRO, TARGETS, HEIGHT)
    hi = K.high(P, STARVE, SKIN, None)
    M = mats(B)
    B.wear_mat(hi, M["skin"])
    B.wear_mat(bpy.data.objects[P + "_Body"], M["skin"])
    bpy.data.objects[P + "_Body"].hide_render = True


def stage_cloth(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    body = bpy.data.objects[P + "_Body"]
    pel_z, neck_z = J["pelvis"].z, J["neck"].z

    def keep(c):
        if c.z < pel_z - 0.1 or c.z > neck_z + 0.02:
            return False
        for sd in ("l", "r"):
            h, el = J[sd + "-hand"], J[sd + "-elbow"]
            d = h - el
            if (c - el).dot(d) / d.length_squared > 0.92 and (c.x * (1 if sd == "l" else -1)) > 0.1:
                return False
        return True
    sl = B.body_region(P, P + "_Sleeves", keep)
    B.displace(sl, lambda Pp, Nn: 0.012 + 0.004 * np.array([noise.noise(Vector(p) * 14.0) for p in Pp]))
    B.subdivide(sl, 1)
    B.folds(sl, 0.005, 12.0, axis=(0, 0, 1), seed=1.0)
    B.thicken(sl, 0.004, 1)
    B.wear_mat(sl, M["wool"])
    hw, hd, cy = K._waist(P, pel_z + 0.03)
    body["col_thick"] = 0.008
    robe = B.skirt(P + "_Robe", pel_z + 0.05, 0.02, hw * 1.12 + 0.02, hd * 1.12 + 0.02, cy, flare=0.16, segs=80, rings=40,
                   frames=110, colliders=[body])
    B.tear(robe, hem_axis=(0, 0, 1), depth=0.05, tatter=0.25, holes=0.15, seed=4.0, keep_top=0.3)
    B.folds(robe, 0.006, 10.0, axis=(0, 0, 1), seed=2.0)
    B.thicken(robe, 0.005, 2)
    B.wear_mat(robe, M["wool"])
    B.uncollide(body)


def _shell(B, P, name, keep, lift, thick):
    """A hard shell over a region of the body: the surface lifted `lift`, given `thick`ness, bevelled (stone, bronze)."""
    o = B.body_region(P, name, keep)
    B.subdivide(o, 1)
    sm = o.modifiers.new("smooth", "SMOOTH")
    sm.factor = 1.0
    sm.iterations = 6
    __import__("aaa.live_kit", fromlist=["x"])._apply_mod(o, sm)
    B.displace(o, lambda Pp, Nn: np.full(len(Pp), lift))
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = thick
    so.offset = 1.0
    so.use_even_offset = False
    __import__("aaa.live_kit", fromlist=["x"])._apply_mod(o, so)
    bv = o.modifiers.new("bv", "BEVEL")
    bv.width = min(thick * 0.3, 0.008)
    bv.segments = 2
    bv.limit_method = "ANGLE"
    __import__("aaa.live_kit", fromlist=["x"])._apply_mod(o, bv)
    return o


def stage_hard(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    rng = np.random.default_rng(41)
    neck_z, pel_z = J["neck"].z, J["pelvis"].z
    clav_z = J["l-clavicle"].z
    # --- the stone yoke over the chest and back, carved in bands, cracked
    yoke = _shell(B, P, P + "_Yoke", lambda c: (clav_z - 0.24 < c.z < neck_z + 0.03) and abs(c.x) < 0.18, 0.03, 0.045)
    B.subdivide(yoke, 1)
    B.displace(yoke, lambda Pp, Nn: -0.006 * (np.sin(Pp[:, 2] * 70.0) > 0.85) + 0.003 * np.array([noise.noise(Vector(p) * 30.0) for p in Pp]))
    B.chip(yoke, 0.005, 16.0, seed=1.0)
    yv = B.verts(yoke)
    B.attr(yoke, "band", (np.abs(np.sin(yv[:, 2] * 35.0)) > 0.92).astype(float))
    B.wear_mat(yoke, M["stone"])
    # --- great domed pauldrons
    pb = bmesh.new()
    for sd, sx in (("l", 1), ("r", -1)):
        sh = J[sd + "-shoulder"]
        for k in range(3):
            c = sh + Vector((sx * (0.03 + 0.04 * k), 0.0, 0.06 - 0.055 * k))
            m = bmesh.ops.create_uvsphere(pb, u_segments=28, v_segments=16, radius=0.17 - 0.025 * k)
            for v in m["verts"]:
                q = v.co.copy()
                if q.z < -0.02:
                    q.z = -0.02 + (q.z + 0.02) * 0.15           # a shallow dome, its rim lipped
                v.co = c + Vector((q.x * 1.0, q.y * 0.95, q.z * 0.7))
    pau = B.obj(P + "_Pauldrons", pb)
    B.chip(pau, 0.008, 12.0, seed=2.0)
    B.chip(pau, 0.002, 60.0, seed=3.0)
    B.wear_mat(pau, M["stone"])
    # --- the stone bell: two tiers of plates hung on bronze rings from the girdle to the shins
    rob = bpy.data.objects[P + "_Robe"]
    rv = B.verts(rob)
    pl = bmesh.new()
    rings_ = bmesh.new()
    tiers = [(pel_z + 0.02, pel_z - 0.42, 14, 0.035), (pel_z - 0.36, 0.3, 14, 0.06)]
    plates_meta = []
    for ti, (ztop, zbot, n, out) in enumerate(tiers):
        for k in range(n):
            a = 2 * math.pi * (k + 0.5 * ti) / n
            dv = Vector((math.sin(a), -math.cos(a), 0))
            sel = rv[np.abs(rv[:, 2] - ztop) < 0.03]
            rr = float(((sel[:, :2]) @ np.array([dv.x, dv.y])).max()) + out if len(sel) else 0.25
            w = 2 * math.pi * rr / n * 0.62
            m = bmesh.ops.create_cube(pl, size=1.0)
            for v in m["verts"]:
                lz = (v.co.z + 0.5)            # 0 bottom .. 1 top
                flare = (1 - lz) * (0.06 + 0.04 * ti)
                q = dv * (rr + flare + v.co.y * 0.03) + Vector((-dv.y, dv.x, 0)) * v.co.x * w * (1 + 0.15 * (1 - lz))
                v.co = Vector((q.x, q.y, zbot + (ztop - zbot) * lz))
            top = dv * rr + Vector((0, 0, ztop))
            B.tube(rings_, [top + Vector((-dv.y, dv.x, 0)) * 0.025 * math.cos(t) + Vector((0, 0, 0.025 * math.sin(t))) - dv * 0.0
                            for t in np.linspace(0, 2 * math.pi, 10)], [0.0045] * 10, segs=6, cap=False)
            plates_meta.append((ti, k, list(top)))
    plates = B.obj(P + "_Plates", pl, smooth=False)
    bv = plates.modifiers.new("bv", "BEVEL")
    bv.width = 0.008
    bv.segments = 2
    K._apply_mod(plates, bv)
    B.subdivide(plates, 2)
    B.chip(plates, 0.006, 15.0, seed=4.0)
    pv = B.verts(plates)
    B.attr(plates, "band", (np.abs(np.sin(pv[:, 2] * 22.0)) > 0.94).astype(float))
    B.wear_mat(plates, M["stone"])
    plates["meta"] = __import__("json").dumps(plates_meta)
    # the girdle of bronze: a thick ring with the plate rings hung from it, small bells between
    gb = bmesh.new()
    zg = pel_z + 0.035
    sel = rv[np.abs(rv[:, 2] - zg) < 0.03]
    pts = []
    for k in range(49):
        a = 2 * math.pi * k / 48
        dv = np.array([math.sin(a), -math.cos(a)])
        rr = float((sel[:, :2] @ dv).max()) + 0.03
        pts.append(Vector((dv[0] * rr, dv[1] * rr, zg)))
    B.tube(rings_, pts, [0.016] * 49, segs=8, cap=False)
    for k in range(10):
        p = pts[k * 4 + 2] - Vector((0, 0, 0.03))
        B.tube(gb, [p + Vector((0, 0, 0.015)), p, p - Vector((0, 0, 0.025)), p - Vector((0, 0, 0.04))], [0.004, 0.014, 0.022, 0.024],
               segs=12)
    rings = B.obj(P + "_Rings", rings_)
    B.wear_mat(rings, M["bronze"])
    bells = B.obj(P + "_Bells", gb)
    B.wear_mat(bells, M["bronze"])
    # --- stone bracers on the forearms, bronze bands round the fists; stone greaves on the shins
    def limb_shell(name, segs_):
        bm = bmesh.new()
        for a, b, r0, r1 in segs_:
            n = 8
            pts = [a.lerp(b, t) for t in np.linspace(0, 1, n)]
            B.tube(bm, pts, list(np.linspace(r0, r1, n)), segs=16, prof=lambda k, nn: 1.0 + 0.08 * math.cos(4 * math.pi * k / nn))
        o = B.obj(name, bm)
        return o
    br = limb_shell(P + "_Bracers", [(J[s + "-elbow"].lerp(J[s + "-hand"], 0.15), J[s + "-hand"].lerp(J[s + "-elbow"], 0.12), 0.07, 0.065)
                                     for s in ("l", "r")])
    B.chip(br, 0.005, 18.0, seed=5.0)
    B.wear_mat(br, M["stone"])
    gr = limb_shell(P + "_Greaves", [(J[s + "-knee"].lerp(J[s + "-ankle"], 0.1), J[s + "-ankle"].lerp(J[s + "-knee"], 0.05), 0.085, 0.07)
                                     for s in ("l", "r")])
    B.chip(gr, 0.005, 18.0, seed=6.0)
    B.wear_mat(gr, M["stone"])
    # bronze bands round the fists (joined into the bracers' bronze in the rings part)
    fb = bmesh.new()
    for s in ("l", "r"):
        h, f3 = J[s + "-hand"], J[s + "-finger-3-1"]
        for t in (0.15, 0.55):
            c = h.lerp(f3, t)
            d = (f3 - h).normalized()
            side = d.cross(Vector((0, 0, 1))).normalized()
            up = side.cross(d).normalized()
            B.tube(fb, [c + (side * math.cos(a) * 0.058 + up * math.sin(a) * 0.04) for a in np.linspace(0, 2 * math.pi, 17)],
                   [0.008] * 17, segs=6, cap=False)
    fbo = B.obj(P + "_FistBands", fb)
    B.wear_mat(fbo, M["bronze"])
    # --- the speaking-horn: rising from between the shoulders, tipped forward, a bronze trumpet; petals at its mouth
    neck = J["neck"]
    root = Vector((0.0, neck.y + 0.01, neck_z - 0.02))
    ax0 = Vector((0, 0, 1))
    ax1 = Vector((0, -math.sin(math.radians(48)), math.cos(math.radians(48))))
    n = 26
    pts, rad = [], []
    L_ = 0.52
    for i in range(n):
        t = i / (n - 1)
        ax = ax0.lerp(ax1, t ** 0.8).normalized()
        p = root + (ax0 * 0.12 * t + ax * L_ * t)
        pts.append(p)
        rad.append(0.085 + 0.02 * t + 0.2 * t ** 3.2)
    hb = bmesh.new()
    rings_h = B.tube(hb, pts, rad, segs=36, cap=False)
    # the bell's lip rolled outward
    mouth_c, mouth_r = pts[-1], rad[-1]
    mdir = (pts[-1] - pts[-2]).normalized()
    horn = B.obj(P + "_Horn", hb)
    so = horn.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.012
    so.offset = -1.0
    K._apply_mod(horn, so)
    B.subdivide(horn, 1)
    # raised bronze bands and a chased pattern round the horn
    B.displace(horn, lambda Pp, Nn: 0.004 * (np.sin(np.linalg.norm(Pp - np.array(root), axis=1) * 60.0) > 0.9))
    B.chip(horn, 0.0012, 60.0, seed=7.0)
    B.wear_mat(horn, M["bronze"])
    # six petals hinged on the rim (their rest: continuing the bell's flare; the clips close them to a bud and open them)
    pe = bmesh.new()
    side0 = mdir.cross(Vector((1, 0, 0))).normalized()
    side1 = mdir.cross(side0).normalized()
    hinges = []
    for k in range(6):
        a = 2 * math.pi * k / 6
        rv_ = side0 * math.cos(a) + side1 * math.sin(a)
        hinge = mouth_c + rv_ * mouth_r
        out = (mdir * 0.75 + rv_ * 0.66).normalized()
        tan = mdir.cross(rv_).normalized()
        rows = 9
        G = []
        for i in range(rows):
            t = i / (rows - 1)
            w = 0.12 * math.sin(math.pi * min(t * 0.92 + 0.08, 1.0)) ** 0.8
            c = hinge + out * (0.24 * t) + rv_ * (0.03 * t * t)
            G.append([pe.verts.new(c + tan * w * (j / 4 - 1) - rv_ * 0.012 * (1 - abs(j / 4 - 1)) ** 2) for j in range(9)])
        for i in range(rows - 1):
            for j in range(8):
                pe.faces.new((G[i][j], G[i][j + 1], G[i + 1][j + 1], G[i + 1][j]))
        hinges.append((list(hinge), list(hinge + out * 0.24)))
    petals = B.obj(P + "_Petals", pe)
    so = petals.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.008
    K._apply_mod(petals, so)
    B.subdivide(petals, 1)
    B.chip(petals, 0.001, 70.0, seed=8.0)
    B.wear_mat(petals, M["bronze"])
    petals["hinges"] = __import__("json").dumps(hinges)
    # the throat: an ember glowing deep in the horn
    th = bmesh.new()
    m = bmesh.ops.create_uvsphere(th, u_segments=20, v_segments=12, radius=rad[n // 2] * 0.8)
    bmesh.ops.translate(th, verts=m["verts"], vec=pts[n // 2])
    throat = B.obj(P + "_Throat", th)
    B.wear_mat(throat, M["throat"])
    # the crown of stone tines round the horn's root
    tb = bmesh.new()
    for k in range(11):
        a = 2 * math.pi * k / 11
        dv = Vector((math.sin(a), -math.cos(a) * 0.9, 0))
        base = root + Vector((0, 0, 0.1)) + dv * 0.14
        ln = 0.12 + 0.07 * (1 + math.cos(a)) * 0.5 + 0.03 * rng.random()
        tip = base + (dv * 0.35 + Vector((0, 0, 1))).normalized() * ln
        B.tube(tb, [base, base.lerp(tip, 0.55) + dv * 0.01, tip], [0.022, 0.014, 0.002], segs=7)
    tines = B.obj(P + "_Tines", tb)
    B.subdivide(tines, 1)
    B.chip(tines, 0.003, 30.0, seed=9.0)
    B.wear_mat(tines, M["stone"])
    # prayer flags knotted about the collar, hanging
    fl = bmesh.new()
    for k in range(9):
        a = math.radians(-120 + 240 * k / 8)
        dv = Vector((math.sin(a), math.cos(a) * 0.9, 0))
        c0 = root + Vector((0, 0, -0.02)) + dv * 0.2
        ln = 0.16 + 0.12 * rng.random()
        prev = None
        for i in range(7):
            t = i / 6
            c = c0 + dv * 0.04 * t - Vector((0, 0, ln * t))
            tv = Vector((-dv.y, dv.x, 0))
            pair = [fl.verts.new(c - tv * 0.03), fl.verts.new(c + tv * 0.03)]
            if prev:
                fl.faces.new((prev[0], prev[1], pair[1], pair[0]))
            prev = pair
    flags = B.obj(P + "_Flags", fl)
    # (no tear: tear drops islands under 12 faces, and a flag is one)
    B.thicken(flags, 0.002, 1)
    B.wear_mat(flags, M["flag"])
    # the fists' bronze joins the rings' part (one bronze-ring piece)
    rings2 = B.join([bpy.data.objects[P + "_Rings"], fbo], P + "_Rings")
    for nm in ("Yoke", "Pauldrons", "Plates", "Rings", "Bracers", "Greaves", "Horn", "Petals", "Tines", "Bells", "Throat"):
        for poly in bpy.data.objects[P + "_" + nm].data.polygons:
            poly.use_smooth = True


def base_pose(L):
    P = L.pose
    return P(hips=(0, 0.0, -0.04), Hips=(2, 0, 0), Spine=(4, 0, 0), Chest=(4, 0, 0), UpperChest=(2, 0, 0),
             LeftShoulder=(2, -2, 0), RightShoulder=(2, -2, 0),
             RightUpperArm=(8, -24, 0), RightLowerArm=(22, 0, 0), handR=0.85, LeftUpperArm=(8, -24, 0), LeftLowerArm=(22, 0, 0), handL=0.85,
             footL=(0.05, 0.02, 0, 0), footR=(0.05, -0.02, 0, 0), **{p: (40, 0, 0) for p in PETALS})


def make_rig(ctx, arm):
    return ctx.BA.XRig(arm, PETALS, local=PETALS)


def rig_extras(ctx):
    import json
    B, P = ctx.B, ctx.P
    J = ctx.K.joints_v(P)
    bones = []
    for k, (h, t) in enumerate(json.loads(bpy.data.objects[P + "_Petals"]["hinges"])):
        bones.append(("Prop_petal_%d" % k, "Head", Vector(h), Vector(t)))
    # the plates' chains: one per column of plates, from the girdle down (a plate hangs on the chain's segment)
    ch = []
    meta = json.loads(bpy.data.objects[P + "_Plates"]["meta"])
    cols = {}
    for ti, k, top in meta:
        cols.setdefault(k, []).append((ti, Vector(top)))
    for k, items in sorted(cols.items()):
        items.sort()
        t0 = items[0][1]
        t1 = t0 + Vector((0, 0, -0.5))
        t2 = (items[1][1] if len(items) > 1 else t1) + Vector((0, 0, -0.5))
        bones += [("Cloth_robe_%d_0" % k, "Hips", t0, t1), ("Cloth_robe_%d_1" % k, "Cloth_robe_%d_0" % k, t1, t2)]
        ch.append(["Cloth_robe_%d_0" % k, "Cloth_robe_%d_1" % k])
    B.add_bones(bones)
    bpy.data.scenes[0]["aaa_chains"] = json.dumps({"plates": ch})


def bind(ctx):
    import json
    B, K, P = ctx.B, ctx.K, ctx.P
    body = bpy.data.objects[P + "_Body"]
    J = K.joints_v(P)
    ch = json.loads(bpy.data.scenes[0]["aaa_chains"])
    for nm in ("Sleeves", "Bracers", "Greaves", "Rings", "Bells", "Flags"):
        B.transfer(bpy.data.objects[P + "_" + nm], body)
    robe = bpy.data.objects[P + "_Robe"]
    B.transfer(robe, body)
    wb = B.weights_of(robe)
    B.weight_chains(robe, ch["plates"], "Hips", root_band=0.25)
    rv = B.verts(robe)
    ztop = rv[:, 2].max()
    B.mix_weights(robe, wb, B.sm(ztop - 0.25, ztop - 0.05, rv[:, 2]))
    # each plate whole on its chain's segment
    plates = bpy.data.objects[P + "_Plates"]
    arm = bpy.data.objects["UmbralHumanoid"]
    heads = [(arm.data.bones[n].head_local, n) for c in ch["plates"] for n in c]
    bm = bmesh.new()
    bm.from_mesh(plates.data)
    bm.verts.ensure_lookup_table()
    assign = {}
    seen = set()
    for v in bm.verts:
        if v.index in seen:
            continue
        isl, stack = [], [v]
        seen.add(v.index)
        while stack:
            x = stack.pop()
            isl.append(x.index)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    stack.append(y)
        top = max((bm.verts[i].co for i in isl), key=lambda c: c.z)
        bn = min(heads, key=lambda h: (h[0] - top).length)[1]
        for i in isl:
            assign[i] = bn
    bm.free()
    plates.vertex_groups.clear()
    for i, bn in assign.items():
        gp = plates.vertex_groups.get(bn) or plates.vertex_groups.new(name=bn)
        gp.add([i], 1.0, "REPLACE")
    am = plates.modifiers.new("rig", "ARMATURE")
    am.object = arm
    plates.parent = arm
    for nm, bn in (("Yoke", "UpperChest"), ("Horn", "Head"), ("Tines", "Head"), ("Throat", "Head")):
        B.rigid(bpy.data.objects[P + "_" + nm], bn)
    pau = bpy.data.objects[P + "_Pauldrons"]
    _per_vertex(pau, lambda p: "LeftShoulder" if p.x > 0 else "RightShoulder")
    pet = bpy.data.objects[P + "_Petals"]
    hinges = [(Vector(h), "Prop_petal_%d" % k) for k, (h, t) in enumerate(json.loads(pet["hinges"]))]
    _per_vertex(pet, lambda p: min(hinges, key=lambda h: (h[0] - p).length)[1])
    for nm in ("Robe", "Sleeves", "Bracers", "Greaves", "Rings", "Bells", "Flags"):
        B.smooth_weights(bpy.data.objects[P + "_" + nm])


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


def post_game(ctx):
    B, P = ctx.B, ctx.P
    gb = bpy.data.objects["G_Body"]
    covers = [bpy.data.objects[P + "_" + n] for n in ("Sleeves", "Robe", "Yoke", "Pauldrons", "Plates", "Horn", "Bracers", "Greaves")]
    J = ctx.K.joints_v(P)
    hands = [np.array(J["l-hand"]), np.array(J["r-hand"])]

    def keep(Pp):
        k = np.zeros(len(Pp), bool)
        for h in hands:
            k |= np.linalg.norm(Pp - h, axis=1) < 0.12
        return k
    B.cull_hidden(gb, covers, reach=0.12, keep=keep)
    # the head is inside the horn's root: never seen
    hv = B.verts(gb)
    bm = bmesh.new()
    bm.from_mesh(gb.data)
    kill = [f for f in bm.faces if f.calc_center_median().z > J["neck"].z + 0.02]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(gb.data)
    bm.free()


def clips(ctx, rig):
    L, BA = ctx.L, ctx.BA
    P, add, sc = L.pose, L.add, L.scale
    b = base_pose(L)

    def d(**kw):
        return add(b, P(**kw))

    def petals(deg):                       # 0 = rest (the bell's flare), + closes toward a bud, - flares wide
        return {p + ".p": deg - 40.0 for p in PETALS}
    lag = {"Head": 3.5, "Neck": 4.5, "LeftHand": 5.0, "RightHand": 5.0}

    def breath(t, f):
        BA.breathe(t, f, rate=1.0 / 3.2, k=1.3)
        for i, p in enumerate(PETALS):
            f[p + ".p"] = f.get(p + ".p", 0.0) + 2.0 * math.sin(2 * math.pi * t / 3.2 + i)
    idle = BA.Clip("idle", 6.4, [(0.0, b), (1.6, d(Chest=(-3, 0, 0), Head=(-4, 0, 6))), (3.2, b), (4.8, d(Head=(2, 0, -10), Chest=(0, 0, -4)))],
                  loop=True, post=breath, lag=lag, meta={"loop": True})
    G = dict(T=1.8, L=1.4, duty=0.66, lift=0.07, drop=0.04, bounce=0.04, sway=0.05, roll=4.0, pt=5.0, ct=5.0, sw=12.0, ek=6.0,
             heel=10.0, toe=18.0)
    walk = BA.loco("walk", d(Spine=(4, 0, 0)), G)
    lift = d(hips=(0, -0.02, -0.06), Spine=(-6, 0, 0), Chest=(-8, 0, 0), Head=(-14, 0, 0), RightShoulder=(-6, 14, 0), LeftShoulder=(-6, 14, 0),
             RightUpperArm=(160, -6, 0), RightLowerArm=(30, 0, 0), LeftUpperArm=(160, -6, 0), LeftLowerArm=(30, 0, 0), handR=1.0, handL=1.0)
    windup = BA.Clip("windup", 1.0, [(0.0, b), (0.35, d(Spine=(10, 0, 0), Chest=(8, 0, 0), RightUpperArm=(30, -20, 0),
                                                         LeftUpperArm=(30, -20, 0))), (1.0, lift, "in")], lag=lag, meta={"loop": False})

    def hold_post(t, f):
        f["Chest.p"] = f.get("Chest.p", 0.0) - 1.5 * math.sin(2 * math.pi * t)
        f["RightUpperArm.p"] = f.get("RightUpperArm.p", 0.0) + 2 * math.sin(2 * math.pi * 2 * t)
        f["LeftUpperArm.p"] = f.get("LeftUpperArm.p", 0.0) + 2 * math.sin(2 * math.pi * 2 * t + 1)
    hold = BA.Clip("windup_hold", 1.0, [(0.0, lift)], loop=True, post=hold_post, meta={"loop": True})
    slam = d(hips=(0, 0.12, -0.24), Hips=(10, 0, 0), Spine=(26, 0, 0), Chest=(22, 0, 0), Head=(10, 0, 0), RightUpperArm=(70, -10, 0),
             RightLowerArm=(10, 0, 0), LeftUpperArm=(70, -10, 0), LeftLowerArm=(10, 0, 0), footL=(0.05, 0.2, 0, 0), footR=(0.05, -0.1, 0, 0))
    strike = BA.Clip("strike", 1.33, [(0.0, lift), (0.1, add(lift, sc(add(slam, sc(lift, -1)), 0.5)), "in"), (0.18, slam, "in"),
                                     (0.5, add(slam, P(Spine=(4, 0, 0)))), (1.33, b)], lag=lag, meta={"loop": False, "contact": 0.18})
    reel = d(hips=(0, -0.08, -0.06), Spine=(-12, 6, 6), Chest=(-12, 8, 6), Head=(-20, 10, 10), **{p: (60, 0, 0) for p in PETALS})
    slump = d(hips=(0, 0.04, -0.18), Spine=(18, 0, 0), Chest=(14, 0, 0), Head=(16, 0, 0))
    stagger = BA.Clip("stagger", 1.8, [(0.0, b), (0.12, reel, "out"), (0.6, slump), (1.3, add(slump, P(Head=(6, 0, 12)))), (1.8, b)],
                     lag=lag, meta={"loop": False})
    cry = add(d(Spine=(-6, 0, 0), Chest=(-12, 0, 0), Head=(-30, 0, 0), RightUpperArm=(40, 30, 0), LeftUpperArm=(40, 30, 0)), petals(-35))
    howl = BA.Clip("howl", 2.0, [(0.0, b), (0.4, d(Spine=(10, 0, 0), Chest=(10, 0, 0))), (0.9, cry, "in"), (1.6, add(cry, P(Head=(-8, 0, 0)))),
                                (2.0, b)], lag=lag, meta={"loop": False})
    kneel = d(hips=(0, 0.08, -0.5), Hips=(24, 0, 0), Spine=(10, 0, 0), Head=(20, 0, 0),
              footL=(0.05, -0.18, 0.0, 70, 0, 0, -60), footR=(0.05, -0.24, 0.0, 70, 0, 0, -60))
    down = add(kneel, P(hips=(0, 0.2, -0.16), Hips=(40, 0, 0), Spine=(20, 0, 0), Head=(30, 0, 0), RightUpperArm=(40, 10, 0),
                        LeftUpperArm=(40, 10, 0), **{p: (80, 0, 0) for p in PETALS}))
    death = BA.Clip("death", 3.0, [(0.0, b), (0.5, slump), (1.3, kneel, "in"), (2.2, down, "in"), (3.0, down)], lag=lag, meta={"loop": False})
    # --- edicts
    brace = add(d(hips=(0, 0, -0.1), Spine=(6, 0, 0), footL=(0.08, 0.12, 0, 0), footR=(0.08, -0.12, 0, 0)), petals(30))
    wide = add(d(hips=(0, 0, -0.1), Spine=(-4, 0, 0), Chest=(-8, 0, 0), Head=(-10, 0, 0), RightUpperArm=(30, 40, 0), LeftUpperArm=(30, 40, 0),
                 footL=(0.08, 0.12, 0, 0), footR=(0.08, -0.12, 0, 0)), petals(-10))
    blast = add(d(hips=(0, -0.04, -0.1), Spine=(10, 0, 0), Chest=(8, 0, 0), Head=(18, 0, 0), RightUpperArm=(30, 40, 0), LeftUpperArm=(30, 40, 0),
                  footL=(0.08, 0.12, 0, 0), footR=(0.08, -0.12, 0, 0)), petals(-45))
    edict = BA.Clip("edict", 3.23, [(0.0, b), (0.6, brace), (1.6, wide), (2.1, add(wide, P(Head=(14, 0, 0), **{p: (-30, 0, 0) for p in PETALS}))),
                                   (2.25, blast, "in"), (2.6, add(blast, P(**{p: (8, 0, 0) for p in PETALS}))), (3.23, b)],
                   lag=lag, meta={"loop": False, "contact": 2.25})

    def shiver(k):
        return add(d(Chest=(0, 4 * k, 0), Head=(0, 6 * k, 4 * k)), petals(20 - 10 * k))
    echo = BA.Clip("echo", 1.63, [(0.0, b), (0.3, shiver(1)), (0.45, shiver(-1)), (0.6, shiver(1)), (0.75, shiver(-1)), (0.9, shiver(1)),
                                 (1.0, add(d(Chest=(-8, 0, 0), Head=(-14, 0, 0)), petals(-20))), (1.63, b)], lag=lag, meta={"loop": False})
    hunch = add(d(hips=(0, 0.02, -0.1), Spine=(16, 0, 0), Chest=(14, 0, 0), Head=(20, 0, 0)), petals(10))
    falling = BA.Clip("falling_crown", 2.13, [(0.0, b), (0.8, hunch), (1.05, add(hunch, P(Head=(10, 0, 18)))), (1.2, add(hunch, P(Head=(24, 0, -22)))),
                                             (1.4, add(hunch, P(Head=(14, 0, 14)))), (2.13, b)], lag=lag, meta={"loop": False})

    def turn(a):
        return add(d(Hips=(0, 0, a * 0.3), Spine=(10, 0, a * 0.25), Chest=(8, 0, a * 0.3), Head=(16, 0, a * 0.2)), petals(-5))
    toll = BA.Clip("toll", 5.0, [(0.0, b), (0.8, turn(0)), (1.6, turn(-50)), (2.4, turn(-25)), (3.0, turn(10)), (3.6, turn(40)), (4.2, turn(55)),
                                (5.0, b)], lag=lag, meta={"loop": False})

    def open_(i):
        return add(d(hips=(0, 0, -0.08), Spine=(-4, 0, (i - 1) * 14), Chest=(-6, 0, (i - 1) * 10), Head=(-6, 0, (i - 1) * 8)), petals(-30))

    def jolt(i):
        return add(d(hips=(0, -0.05, -0.1), Spine=(10, 0, (i - 1) * 14), Chest=(10, 0, (i - 1) * 10), Head=(16, 0, (i - 1) * 8)), petals(-48))
    verdict = BA.Clip("verdict", 3.9, [(0.0, b), (1.0, open_(0)), (1.4, jolt(0), "in"), (1.9, open_(1)), (2.3, jolt(1), "in"), (2.8, open_(2)),
                                      (3.2, jolt(2), "in"), (3.9, b)], lag=lag, meta={"loop": False, "contact": [1.4, 2.3, 3.2]})
    call = add(d(Spine=(-6, 0, 0), Chest=(-10, 0, 0), Head=(-26, 0, 0), RightUpperArm=(70, 40, 0), LeftUpperArm=(70, 40, 0)), petals(-25))
    choir = BA.Clip("choir", 2.3, [(0.0, b), (0.7, call), (1.6, add(call, P(Head=(-12, 0, 0), **{p: (-15, 0, 0) for p in PETALS}))), (2.3, b)],
                   lag=lag, meta={"loop": False})
    return [idle, walk, windup, hold, strike, stagger, howl, death, edict, echo, falling, toll, verdict, choir]


def stage_review(ctx):
    import bone_abbot
    bone_abbot.review(ctx, ctx.spec, clips_at=(("idle", 0.0), ("windup", 1.0), ("strike", 0.18), ("edict", 2.25), ("verdict", 2.3),
                                                ("falling_crown", 1.2)))
