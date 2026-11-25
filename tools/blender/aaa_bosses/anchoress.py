"""The Anchoress (the East Marches, r37), AAA (25 Nov). Same woman, same fight:

A hermit who had herself walled into the cliff to pray the sky still and would not come out when the wall was opened, so
she brought the wall with her. Tall and bowed, she wears her cell as a cage: the back wall of mortared stones strapped to
her with iron, the squint window in it barred, a candle burning behind the bars; from the wall two ribs of stones on iron
straps arch forward over her shoulders, so she walks inside what is left of her cell. Grey wool to the floor; a darker
shawl; a deep hood over a pale, starved face, a linen band bound over her shut eyes. The chain she bound herself with is
wound round her from the breast to the knees, padlocks and faded prayer ribbons hung from it. In her right fist the chain
of her anchor (a cairn of three stones bound in iron), in her left a caged lantern at her hip (the Toll of the Cell).

Palette (the East Marches at night, vibrant dark): ash-grey and dusk-blue wool, a garnet-violet shawl, cold slate and
moss-green stone with pale salt mortar, black iron, candle gold, ribbons in faded crimson, saffron and teal. Body units:
1.81 m to the hood's crown (the old model's).
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

PREFIX = "AN"
GLB = "vb_anchoress.glb"
HEIGHT = 1.70
HEAD_Z = 1.58
MACRO = {"gender": 0.0, "age": 0.75, "muscle": 0.25, "weight": 0.0, "height": 1.0, "proportions": 0.45}
TARGETS = {
    "cheek/l-cheek-volume-decr": 0.8, "cheek/r-cheek-volume-decr": 0.8, "cheek/l-cheek-bones-incr": 0.6,
    "cheek/r-cheek-bones-incr": 0.6, "head/head-fat-decr": 0.8, "eyes/l-eye-bag-incr": 0.6, "eyes/r-eye-bag-incr": 0.6,
    "mouth/mouth-angles-down": 0.6, "neck/measure-neck-circ-decr": 0.6, "stomach/stomach-pregnant-decr": 1.0,
    "torso/measure-waist-circ-decr": 0.5, "nose/nose-hump-incr": 0.3, "forehead/forehead-temple-decr": 0.6,
}
for _s in ("l", "r"):
    TARGETS.update({f"arms/{_s}-upperarm-fat-decr": 1.0, f"arms/{_s}-lowerarm-fat-decr": 1.0,
                    f"hands/{_s}-hand-fingers-length-incr": 0.6, f"hands/{_s}-hand-fingers-diameter-decr": 0.5,
                    f"legs/{_s}-upperleg-fat-decr": 0.8, f"legs/{_s}-lowerleg-fat-decr": 0.8})
STARVE = 0.55
SKIN = 0.9

LEG_COVERS = ("Tunic", "Robe")        # the game body's legs under these go at export (aaa_boss.cull_legs)
RATIOS = {"Body": 1.0, "Tunic": 0.5, "Robe": 1.0, "Shawl": 1.0, "Hood": 1.0, "Band": 1.0, "Cell": 0.16, "Mortar": 0.3,
          "Straps": 0.35, "Chain": 0.22, "Locks": 0.4, "Ribbons": 1.0, "Anchor": 0.2, "AnchorChain": 0.3, "Lantern": 0.35,
          "Glow": 1.0, "Eyes": 0.6}
THICK = {"Robe": 0.005, "Shawl": 0.006, "Hood": 0.006, "Band": 0.003, "Ribbons": 0.002}    # (the fitted tunic one shell: 12k triangles)
ATLAS = {"body": (["Body"], 2048), "gear": ([p for p in RATIOS if p != "Body"], 4096)}
SOURCE = {"Body": "AN_High"}
BAKE = {"body": {"cage": 0.012, "ray": 0.04}, "gear": {"cage": 0.008, "ray": 0.035}}
KEYED = ("Prop_chain_0", "Prop_chain_1", "Prop_anchor")
TIPS = (("Prop_anchor", (0.0, 0.2, 0.0)),)
MEASURE = {"lantern": ("AN_Lantern", "Cloth_lantern_0")}


def mats(B):
    M = {}
    M["skin"] = B.src_mat("AN_skin", (0.2, 0.16, 0.15), (0.46, 0.4, 0.38), nscale=6, rough=(0.45, 0.7), grime=(0.03, 0.35), cc0="Leather008", cc0_scale=14, cc0_detail=0.25, bump=0.25,
                          fine=0.3, sss=0.12)
    M["wool"] = B.src_mat("AN_wool", (0.03, 0.036, 0.055), (0.11, 0.125, 0.165), nscale=5, rough=(0.8, 0.96), cc0="Fabric085",
                          cc0_scale=7, cc0_detail=0.75, bump=0.7, grime=(0.06, 0.32), hem=(0.3, (0.065, 0.06, 0.055)), fine=0.15)
    M["shawl"] = B.src_mat("AN_shawl", (0.06, 0.018, 0.05), (0.2, 0.06, 0.16), nscale=4, rough=(0.75, 0.92), cc0="Fabric031",
                           cc0_scale=5, cc0_detail=0.6, bump=0.6, grime=(0.06, 0.3), band=((0.22, 0.2, 0.17), 0.0, 0.9, 22.0))
    M["linen"] = B.src_mat("AN_linen", (0.2, 0.17, 0.13), (0.45, 0.4, 0.31), nscale=8, rough=(0.8, 0.95), cc0="Fabric032",
                           cc0_scale=9, cc0_detail=0.5, bump=0.4, grime=(0.02, 0.5), streak=0.3)
    M["stone"] = B.src_mat("AN_stone", (0.05, 0.06, 0.065), (0.24, 0.25, 0.24), nscale=3, rough=(0.65, 0.92), cc0="Rock030",
                           cc0_scale=3, cc0_detail=0.85, bump=1.0, bump_dist=0.006, grime=(0.04, 0.25), wear=(0.4, 0.42, 0.4),
                           wear_amt=0.6, streak=0.35)
    M["moss"] = B.src_mat("AN_moss", (0.01, 0.04, 0.02), (0.06, 0.16, 0.06), nscale=10, rough=(0.85, 1.0), cc0="Moss002",
                          cc0_scale=5, cc0_detail=0.6, bump=0.6)
    M["mortar"] = B.src_mat("AN_mortar", (0.32, 0.31, 0.28), (0.62, 0.6, 0.55), nscale=12, rough=(0.85, 1.0), cc0="Plaster007",
                            cc0_scale=8, cc0_detail=0.6, bump=0.6, grime=(0.03, 0.3))
    M["iron"] = B.src_mat("AN_iron", (0.035, 0.032, 0.034), (0.17, 0.15, 0.14), nscale=14, rough=(0.45, 0.8), metal=0.9,
                          cc0="Metal055A", cc0_scale=6, cc0_detail=0.6, bump=0.5, wear=(0.5, 0.48, 0.46), grime=(0.02, 0.3))
    M["ribbon"] = B.src_mat("AN_ribbon", (0.18, 0.04, 0.05), (0.55, 0.32, 0.12), nscale=2.5, rough=(0.7, 0.9), cc0="Fabric032",
                            cc0_scale=12, cc0_detail=0.4, bump=0.3, grime=(0.02, 0.5), streak=0.4)
    M["glow"] = B.src_mat("AN_glow", (0.6, 0.35, 0.1), (0.9, 0.62, 0.25), nscale=6, rough=(0.2, 0.3), grime=None,
                          emit=((1.0, 0.66, 0.28), 1.0), fine=0.0)
    M["eye"] = B.src_mat("AN_eye", (0.02, 0.02, 0.02), (0.05, 0.05, 0.05), nscale=6, rough=(0.1, 0.2), grime=None, fine=0.0)
    return M


def build_body(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    B.body(P, MACRO, TARGETS, HEIGHT)
    hi = K.high(P, STARVE, SKIN, None)
    M = mats(B)
    B.wear_mat(hi, M["skin"])
    B.wear_mat(bpy.data.objects[P + "_Body"], M["skin"])
    bpy.data.objects[P + "_Body"].hide_render = True


def stage_cloth_a(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    body = bpy.data.objects[P + "_Body"]
    pel_z, neck_z = J["pelvis"].z, J["neck"].z

    def keep(c):
        if c.z < pel_z - 0.2 or c.z > neck_z + 0.02:
            return False
        for sd in ("l", "r"):
            h = J[sd + "-hand"]
            el = J[sd + "-elbow"]
            d = h - el
            if (c - el).dot(d) / d.length_squared > 1.0 and (c.x * (1 if sd == "l" else -1)) > 0.1:
                return False
        return True
    tun = B.body_region(P, P + "_Tunic", keep)
    B.displace(tun, lambda Pp, Nn: 0.01 + 0.003 * np.array([noise.noise(Vector(p) * 16.0) for p in Pp]))
    B.subdivide(tun, 1)
    B.folds(tun, 0.004, 13.0, axis=(0, 0, 1), seed=1.0)
    B.thicken(tun, 0.004, 1)
    B.wear_mat(tun, M["wool"])
    hw, hd, cy = K._waist(P, pel_z + 0.03)
    body["col_thick"] = 0.008
    robe = B.skirt(P + "_Robe", pel_z + 0.05, 0.01, hw * 1.12 + 0.02, hd * 1.12 + 0.02, cy, flare=0.2, segs=80, rings=40,
                   frames=110, colliders=[body])
    B.tear(robe, hem_axis=(0, 0, 1), depth=0.06, tatter=0.3, holes=0.25, seed=2.3, keep_top=0.3)
    B.folds(robe, 0.006, 10.0, axis=(0, 0, 1), seed=2.0)
    B.thicken(robe, 0.005, 2)
    B.wear_mat(robe, M["wool"])


def stage_cloth_b(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    body = bpy.data.objects[P + "_Body"]
    robe = bpy.data.objects[P + "_Robe"]
    posed = B.posed_collider(P, P + "_Posed", drop=36.0, inflate=0.016)
    posed["col_thick"] = 0.006
    robe["col_thick"] = 0.005
    shawl = B.mantle(P, P + "_Shawl", [posed, robe], R1=0.62, a_deg=128, drop=0.25, frames=120)
    B.tear(shawl, hem_axis=(0, 0, 1), depth=0.045, tatter=0.25, holes=0.25, seed=5.0, keep_top=0.15)
    B.folds(shawl, 0.004, 9.0, axis=(0, 0, 1), seed=3.0)
    B.attr(shawl, "band", B.boundary_band(shawl, 0.035) ** 1.5)
    B.thicken(shawl, 0.006, 2)
    B.wear_mat(shawl, M["shawl"])
    sc = B.sim_copy(shawl, P + "_ShawlCol")
    hd = B.hood(P, P + "_Hood", [posed, sc], opening=50.0, peak=(0.0, 0.05, 0.05), brim=0.02, size=1.0)
    B.tear(hd, hem_axis=(0, 0, 1), depth=0.03, tatter=0.35, holes=0.0, seed=8.0, keep_top=0.4)
    B.thicken(hd, 0.006, 2)
    B.wear_mat(hd, M["shawl"])
    for o in (posed, sc):
        bpy.data.objects.remove(o, do_unlink=True)
    stage_band(ctx)
    B.uncollide(body)
    B.uncollide(robe)


def stage_band(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    body = bpy.data.objects[P + "_Body"]
    old = bpy.data.objects.get(P + "_Band")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    # the linen band over her eyes: a strip wound round the head at the brow, its tails hanging behind
    hc = (J["head"] + J["head-2"]) * 0.5
    bm = bmesh.new()
    body_v = B.verts(body)
    ez = (J["l-eye"].z + J["r-eye"].z) * 0.5
    sel = body_v[np.abs(body_v[:, 2] - ez) < 0.006]
    R = []
    n = 64
    # the strip lies ON the face: each point cast in onto the skin, then smoothed round the ring so it bridges the sockets
    # and the nose like pulled cloth instead of standing off it like a visor
    from mathutils.bvhtree import BVHTree
    tb = bmesh.new()
    tb.from_mesh(body.data)
    tree = BVHTree.FromBMesh(tb)
    tb.free()
    ring = []
    for k in range(n):
        a = 2 * math.pi * k / n
        z = ez + 0.012 * math.cos(a) + 0.002 * math.sin(a * 5)
        dv = Vector((math.sin(a), -math.cos(a), 0.0))
        hit = tree.ray_cast(Vector((hc.x, hc.y, z)) + dv * 0.3, -dv, 0.4)
        ring.append((hit[0] if hit[0] is not None else Vector((hc.x, hc.y, z)) + dv * 0.09) + dv * 0.004)
    orig = list(ring)
    for _ in range(6):            # smoothed, but never sunk below the skin it was cast onto
        ring = [ring[k] * 0.5 + (ring[k - 1] + ring[(k + 1) % n]) * 0.25 for k in range(n)]
        ring = [max(r, o, key=lambda q: (q - Vector((hc.x, hc.y, q.z))).length) for r, o in zip(ring, orig)]
    for k in range(n + 1):
        a = 2 * math.pi * k / n
        c = ring[k % n]
        hw_ = 0.011 + 0.003 * math.sin(a * 2 + 1)                    # a wound strip, tilted down behind, uneven
        R.append([bm.verts.new(c + Vector((0, 0, -hw_))), bm.verts.new(c + Vector((0, 0, hw_)))])
    for k in range(n):
        bm.faces.new((R[k][0], R[k + 1][0], R[k + 1][1], R[k][1]))
    back = Vector((hc.x, hc.y + 0.1, ez))
    for s in (-1, 1):
        prev = None
        for i in range(10):
            t = i / 9
            c = back + Vector((s * 0.02 + s * 0.02 * t, 0.02 * t, -0.25 * t))
            pair = [bm.verts.new(c + Vector((-0.014, 0, 0))), bm.verts.new(c + Vector((0.014, 0, 0)))]
            if prev:
                bm.faces.new((prev[0], prev[1], pair[1], pair[0]))
            prev = pair
    band = B.obj(P + "_Band", bm)
    B.thicken(band, 0.003, 1)
    B.wear_mat(band, M["linen"])


def _stone(bm, ctr, size, rot, rng):
    """A dressed stone: a box with its faces bulged a little and its edges rounded later (bevel + subdivision)."""
    m = bmesh.ops.create_cube(bm, size=1.0)
    for v in m["verts"]:
        q = Vector((v.co.x * size.x, v.co.y * size.y, v.co.z * size.z))
        q += Vector((rng.random() - 0.5, rng.random() - 0.5, rng.random() - 0.5)) * min(size) * 0.3     # rough-hewn, no two alike
        v.co = ctr + rot @ Matrix.Rotation((rng.random() - 0.5) * 0.12, 3, "Y") @ q


def stage_hard(ctx):
    B, K, P = ctx.B, ctx.K, ctx.P
    M = mats(B)
    J = K.joints_v(P)
    rng = np.random.default_rng(31)
    neck = J["neck"]
    back_y = float(B.verts(bpy.data.objects[P + "_Shawl"])[:, 1].max())
    # --- the cell: the back wall (a slab of coursed stones) and two ribs of stones on iron straps arching forward
    st = bmesh.new()
    wall_c = Vector((0.0, back_y + 0.1, neck.z - 0.18))
    W, H = 0.3, 0.42
    rows = 6
    win = (0.0, 0.18)            # the squint window: x, z offset from the wall's centre
    for r in range(rows):
        z = -H + (2 * H) * (r + 0.5) / rows
        off = 0.5 if r % 2 else 0.0
        cols = 4
        for c in range(cols + 1):
            x = -W + (2 * W) * (c + off) / cols
            if abs(x) > W + 0.01:
                continue
            if abs(x - win[0]) < 0.1 and abs(z - win[1]) < 0.09:
                continue
            w = (2 * W) / cols * 0.9 * (0.9 + 0.12 * rng.random())          # full sizes: a joint of mortar between
            h = (2 * H) / rows * 0.88
            _stone(st, wall_c + Vector((x, 0.0, z)), Vector((w, 0.15 + 0.03 * rng.random(), h)), Matrix.Identity(3), rng)
    ribs = []
    for s in (1, -1):
        for k in range(7):
            t = k / 6
            a = math.radians(-10 + 125 * t)
            ctr = Vector((s * (0.27 + 0.03 * math.sin(math.pi * t)), neck.y + 0.06 + 0.18 * math.cos(a), neck.z - 0.06 + 0.2 * math.sin(a)))
            rot = Matrix.Rotation(-a * s * 0.2, 3, "Y") @ Matrix.Rotation(a, 3, "X")
            _stone(st, ctr, Vector((0.11, 0.1 + 0.02 * rng.random(), 0.085)), rot, rng)
            ribs.append(ctr)
    cell = B.obj(P + "_Cell", st, smooth=False)
    bv = cell.modifiers.new("bv", "BEVEL")
    bv.width = 0.008
    bv.segments = 3
    K._apply_mod(cell, bv)
    B.subdivide(cell, 2)
    B.chip(cell, 0.006, 18.0, seed=2.0)
    B.chip(cell, 0.002, 70.0, seed=3.0)
    cell.data.materials.clear()
    cell.data.materials.append(M["stone"])
    cell.data.materials.append(M["moss"])
    for poly in cell.data.polygons:
        poly.material_index = 1 if (poly.normal.z > 0.6 and noise.noise(poly.center * 9.0) > 0.1) else 0
        poly.use_smooth = True
    # mortar behind the stones (a slab the stones sit proud of) with the squint window cut through it
    mo = bmesh.new()
    mc = bmesh.ops.create_cube(mo, size=1.0)
    for v in mc["verts"]:
        v.co = wall_c + Vector((v.co.x * (W * 2 - 0.02), v.co.y * 0.1, v.co.z * (H * 2 - 0.02)))      # set back in the joints
    mortar = B.obj(P + "_Mortar", mo, smooth=False)
    B.subdivide(mortar, 3, simple=True)
    B.chip(mortar, 0.004, 25.0, seed=4.0)
    B.wear_mat(mortar, M["mortar"])
    # --- iron: straps over her shoulders and round her to hold the wall, the window's bars, the ribs' strap
    ir = bmesh.new()
    for s in (1, -1):
        pts = [wall_c + Vector((s * 0.18, -0.07, 0.4)), Vector((s * 0.14, neck.y - 0.01, neck.z + 0.04)),
               Vector((s * 0.15, neck.y - 0.17, neck.z - 0.12)), Vector((s * 0.12, neck.y - 0.2, neck.z - 0.34)),
               Vector((s * 0.02, neck.y - 0.2, neck.z - 0.42))]
        B.tube(ir, pts, [0.012] * 5, segs=6, prof=lambda k, n: 0.45 if k % 3 == 0 else 1.0)
        rp = [r for r in ribs if r.x * s > 0]
        B.tube(ir, [r + Vector((s * 0.06, 0, 0)) for r in rp], [0.01] * len(rp), segs=6)
    for i in range(5):
        x = win[0] - 0.06 + 0.03 * i
        B.tube(ir, [wall_c + Vector((x, -0.13, win[1] - 0.085)), wall_c + Vector((x, -0.13, win[1] + 0.085))], [0.006, 0.006], segs=6)
    straps = B.obj(P + "_Straps", ir)
    B.subdivide(straps, 1)
    B.chip(straps, 0.0008, 80.0, seed=5.0)
    B.wear_mat(straps, M["iron"])
    # --- the chain wound round her: oval links in a helix from the breast to the knees, alternating planes
    body = bpy.data.objects[P + "_Body"]
    rv = B.verts(bpy.data.objects[P + "_Robe"])
    tv = B.verts(bpy.data.objects[P + "_Tunic"])
    allv = np.vstack([rv, tv])
    allv = allv[np.abs(allv[:, 0]) < 0.26]          # the trunk only: the A-pose arms are not wound
    ch = bmesh.new()
    z0, z1 = neck.z - 0.3, J["l-knee"].z + 0.05
    turns = 4.2
    nlink = 150
    prev = None
    for i in range(nlink):
        t = i / (nlink - 1)
        z = z0 + (z1 - z0) * t
        a = 2 * math.pi * turns * t
        dv = np.array([math.sin(a), -math.cos(a)])
        sel = allv[np.abs(allv[:, 2] - z) < 0.02]
        cyy = float(sel[:, 1].mean()) if len(sel) else 0.0
        rr = float(((sel[:, :2] - np.array([0.0, cyy])) @ dv).max()) + 0.012 if len(sel) else 0.2
        c = Vector((dv[0] * rr, cyy + dv[1] * rr, z))
        if prev is not None:
            d = (c - prev)
            if d.length < 0.026:
                continue
            mid = (c + prev) * 0.5
            ax = d.normalized()
            outv = Vector((dv[0], dv[1], 0)).normalized()
            nrm = outv if i % 2 else ax.cross(outv).normalized()
            side = ax.cross(nrm).normalized()
            pts = [mid + ax * 0.016 * math.cos(2 * math.pi * k / 12) + side * 0.009 * math.sin(2 * math.pi * k / 12) for k in range(13)]
            B.tube(ch, pts, [0.0032] * 13, segs=6, cap=False)
        prev = c
    chain = B.obj(P + "_Chain", ch)
    B.chip(chain, 0.0006, 120.0, seed=6.0)
    B.wear_mat(chain, M["iron"])
    # padlocks and prayer ribbons hung from it
    lk = bmesh.new()
    rb = bmesh.new()
    cv = B.verts(chain)
    for k in range(9):
        p = Vector(cv[int(rng.integers(0, len(cv)))])
        if k < 3:
            m = bmesh.ops.create_cube(lk, size=1.0)
            for v in m["verts"]:
                v.co = p + Vector((v.co.x * 0.028, v.co.y * 0.012, v.co.z * 0.034 - 0.045))
            B.tube(lk, [p + Vector((-0.012, 0, -0.03)), p + Vector((-0.012, 0, -0.008)), p + Vector((0, 0, 0.002)),
                        p + Vector((0.012, 0, -0.008)), p + Vector((0.012, 0, -0.03))], [0.003] * 5, segs=6)
        else:
            ln = 0.12 + 0.18 * rng.random()
            prev = None
            sway = rng.random() * 2 - 1
            for i in range(8):
                t = i / 7
                c = p + Vector((0.02 * sway * t, 0.015 * t, -ln * t))
                pair = [rb.verts.new(c + Vector((-0.012, 0, 0))), rb.verts.new(c + Vector((0.012, 0, 0)))]
                if prev:
                    rb.faces.new((prev[0], prev[1], pair[1], pair[0]))
                prev = pair
    locks = B.obj(P + "_Locks", lk, smooth=False)
    bv = locks.modifiers.new("bv", "BEVEL")
    bv.width = 0.003
    bv.segments = 2
    K._apply_mod(locks, bv)
    B.wear_mat(locks, M["iron"])
    ribbons = B.obj(P + "_Ribbons", rb)
    # (no tear: a ribbon is too small to fray by faces; its ends are cut ragged by its shape)
    B.thicken(ribbons, 0.002, 1)
    B.wear_mat(ribbons, M["ribbon"])
    # --- the anchor: built hanging plumb from her right fist in the idle pose (rig_extras moves it under the hand's rest):
    # a short chain, then a cairn of three stones bound in iron bands
    an = bmesh.new()
    ac = bmesh.new()
    L_chain = 0.42
    for i in range(16):
        z = -0.02 - i * (L_chain / 16)
        ax = Vector((0, 0, -1))
        nrm = Vector((1, 0, 0)) if i % 2 else Vector((0, 1, 0))
        side = ax.cross(nrm)
        pts = [Vector((0, 0, z - L_chain / 32)) + ax * 0.0 + side * 0.009 * math.sin(2 * math.pi * k / 12)
               + Vector((0, 0, 1)) * 0.017 * math.cos(2 * math.pi * k / 12) for k in range(13)]
        B.tube(ac, pts, [0.0035] * 13, segs=6, cap=False)
    base = Vector((0, 0, -L_chain - 0.03))
    # (25 Nov: _stone's size is the full edge, not the half: the stones were 10 cm pebbles inside bands 27 cm across, and
    # the anchor read as a coiled spring) three stones the bands bite into, each wider than its band
    stones = ((Vector((0, 0, -0.1)), Vector((0.3, 0.26, 0.16))), (Vector((0.02, 0.01, -0.22)), Vector((0.34, 0.29, 0.15))),
              (Vector((-0.01, -0.01, -0.33)), Vector((0.28, 0.24, 0.12))))
    for k, (o, sz) in enumerate(stones):
        _stone(an, base + o, sz, Matrix.Rotation(0.3 * k, 3, "Z"), rng)
    anc = B.obj(P + "_Anchor0", an, smooth=False)
    bv = anc.modifiers.new("bv", "BEVEL")
    bv.width = 0.012
    bv.segments = 3
    K._apply_mod(anc, bv)
    B.subdivide(anc, 2)
    B.chip(anc, 0.008, 14.0, seed=7.0)
    B.wear_mat(anc, M["stone"])
    ab = bmesh.new()
    for k, (o, sz) in enumerate(stones):       # a band round each stone's girth, squared to its faces (a superellipse)
        R = Matrix.Rotation(0.3 * k, 3, "Z")
        hx, hy = sz.x * 0.5 + 0.02, sz.y * 0.5 + 0.02         # clear of the rough-hewn faces (their corners jitter 2 cm)
        pts = []
        for a in np.linspace(0, 2 * math.pi, 33):
            c, s_ = math.cos(a), math.sin(a)
            pts.append(base + o + R @ Vector((hx * math.copysign(abs(c) ** (2 / 6), c), hy * math.copysign(abs(s_) ** (2 / 6), s_), 0.0)))
        B.tube(ab, pts, [0.011] * 33, segs=6, prof=lambda k, n: 0.5 if k % 3 == 0 else 1.0)
    B.tube(ab, [base + Vector((0, 0, 0.0)), base + Vector((0, 0, -0.07))], [0.012, 0.012], segs=8)
    bands = B.obj(P + "_AnchorIron", ab)
    B.wear_mat(bands, M["iron"])
    anchor = B.join([anc, bands], P + "_Anchor")
    achain = B.obj(P + "_AnchorChain", ac)
    B.wear_mat(achain, M["iron"])
    anchor["held"] = 1
    achain["held"] = 1
    # --- the caged lantern in her left hand (held coordinates likewise): iron cage, a candle in glass
    lt = bmesh.new()
    lg = bmesh.new()
    lc = Vector((0, 0, -0.16))
    s_ = 0.05
    for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        B.tube(lt, [lc + Vector((x * s_, y * s_, -0.07)), lc + Vector((x * s_, y * s_, 0.07))], [0.004, 0.004], segs=6)
    for z in (-0.07, 0.07):
        B.tube(lt, [lc + Vector((s_ * 1.1 * math.cos(a), s_ * 1.1 * math.sin(a), z)) for a in np.linspace(0, 2 * math.pi, 9)],
               [0.004] * 9, segs=6)
    B.tube(lt, [lc + Vector((0, 0, 0.07)), lc + Vector((0, 0, 0.1)), lc + Vector((0, 0, 0.16))], [s_ * 0.7, 0.01, 0.004], segs=8)
    B.tube(lt, [Vector((0, 0, 0.0)), lc + Vector((0, 0, 0.16))], [0.003, 0.003], segs=5)
    m = bmesh.ops.create_cube(lg, size=1.0)
    for v in m["verts"]:
        v.co = lc + Vector((v.co.x * s_ * 1.8, v.co.y * s_ * 1.8, v.co.z * 0.13))
    lant = B.obj(P + "_Lantern", lt)
    B.wear_mat(lant, M["iron"])
    lglow = B.obj(P + "_LanternGlow", lg, smooth=False)
    lant["held"] = 1
    lglow["held"] = 1
    # the squint window's candle (behind the bars, in the wall)
    wg = bmesh.new()
    m = bmesh.ops.create_cube(wg, size=1.0)
    for v in m["verts"]:
        v.co = wall_c + Vector((win[0] + v.co.x * 0.09, -0.02 + v.co.y * 0.05, win[1] + v.co.z * 0.08))
    wgo = B.obj(P + "_WinGlow", wg, smooth=False)
    # eyes (under the band; dark) for the cinematic's close shot when the band shifts
    K.eyes(P, radius=0.0115, sink=0.002)
    B.wear_mat(bpy.data.objects[P + "_Eyes"], M["eye"])
    ctx_glow = [lglow, wgo]
    for o in ctx_glow:
        B.wear_mat(o, M["glow"])
    for nm in ("Chain", "Locks", "Straps", "AnchorChain", "Lantern"):
        for poly in bpy.data.objects[P + "_" + nm].data.polygons:
            poly.use_smooth = True


def base_pose(L):
    P = L.pose
    return P(hips=(0, 0.01, -0.03), Hips=(4, 0, 0), Spine=(8, 0, 0), Chest=(10, 0, 0), UpperChest=(6, 0, 0), Neck=(10, 0, 0),
             Head=(-8, 0, 0), LeftShoulder=(3, -2, 0), RightShoulder=(3, -2, 0),
             RightUpperArm=(4, -36, 0), RightLowerArm=(14, 0, 0), RightHand=(0, 0, 0), handR=0.95,
             LeftUpperArm=(6, -34, 0), LeftLowerArm=(40, 0, 6), LeftHand=(0, 0, 0), handL=0.9,
             footL=(0.02, 0.03, 0, 0), footR=(0.02, -0.03, 0, 0))


def make_rig(ctx, arm):
    return ctx.BA.XRig(arm, KEYED)


def rig_extras(ctx):
    B, BA, L, P = ctx.B, ctx.BA, ctx.L, ctx.P
    arm = bpy.data.objects["UmbralHumanoid"]
    rig = L.Rig(arm)
    base = base_pose(L)
    mats_ = BA.pose_mats(rig, base)
    bones = []
    for side, hb, parts in (("R", "RightHand", ("Anchor", "AnchorChain")), ("L", "LeftHand", ("Lantern", "LanternGlow"))):
        hand = mats_[hb]
        hy = (hand.to_3x3() @ Vector((0, 1, 0))).normalized()
        grip = hand.translation + hy * 0.06
        place = Matrix.Translation(grip)
        Mh = BA.held(rig, base, hb) @ place
        if side == "R":
            # the anchor's chain is world-steered (BA.XRig): it rests plumb from the grip and hangs plumb in any pose
            Mh = Matrix.Translation(Mh @ Vector((0, 0, 0)))
        for nm in parts:
            B.transform(bpy.data.objects[P + "_" + nm], Mh)
        down = (Mh.to_3x3() @ Vector((0, 0, -1))).normalized()
        g0 = Mh @ Vector((0, 0, 0))
        if side == "R":
            bones += [("Prop_chain_0", hb, g0, g0 + down * 0.21), ("Prop_chain_1", "Prop_chain_0", g0 + down * 0.21, g0 + down * 0.42),
                      ("Prop_anchor", "Prop_chain_1", g0 + down * 0.42, g0 + down * 0.8)]
        else:
            bones += [("Prop_lantern", hb, g0, g0 + down * 0.05), ("Cloth_lantern_0", "Prop_lantern", g0 + down * 0.05, g0 + down * 0.16)]
    J = ctx.K.joints_v(P)
    # cloth chains: robe and shawl
    robe = bpy.data.objects[P + "_Robe"]
    rv = B.verts(robe)
    pel = J["pelvis"]
    ch = {"robe": [], "shawl": []}
    for k in range(8):
        a = 2 * math.pi * k / 8
        ang = np.arctan2(rv[:, 0], -(rv[:, 1] - pel.y))
        sel = rv[np.abs(((ang - a + math.pi) % (2 * math.pi)) - math.pi) < 0.2]
        t0 = Vector(sel[np.argmax(sel[:, 2])]) + Vector((0, 0, -0.18))
        t1 = Vector(sel[np.argmin(sel[:, 2])]) + Vector((0, 0, 0.03))
        bones += B.chain("robe_%d" % k, "Hips", t0, t1, 3)
        ch["robe"].append(["Cloth_robe_%d_%d" % (k, i) for i in range(3)])
    sh = bpy.data.objects[P + "_Shawl"]
    sv = B.verts(sh)
    neck = J["neck"]
    for k, deg in enumerate((-100, -50, 0, 50, 100)):
        a = math.radians(deg)
        dirv = np.array([math.sin(a), math.cos(a) * 0.86])
        rr = sv[:, :2] - np.array([0.0, neck.y])
        d2 = np.abs(rr @ np.array([dirv[1], -dirv[0]]))
        sel = sv[(d2 < 0.05) & ((rr @ dirv) > 0)]
        if len(sel) < 4:
            continue
        t0 = Vector(sel[np.argmax(sel[:, 2])]) + Vector((0, 0, -0.06))
        t1 = Vector(sel[np.argmin(sel[:, 2])]) + Vector((0, 0, 0.02))
        bones += B.chain("cloak_%d" % k, "UpperChest", t0, t1, 3)
        ch["shawl"].append(["Cloth_cloak_%d_%d" % (k, i) for i in range(3)])
    B.add_bones(bones)
    bpy.data.scenes[0]["aaa_chains"] = __import__("json").dumps(ch)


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
    B.weight_chains(robe, ch["robe"], "Hips", root_band=0.2)
    rv = B.verts(robe)
    ztop = rv[:, 2].max()
    B.mix_weights(robe, wb, B.sm(ztop - 0.16, ztop - 0.04, rv[:, 2]))
    sh = bpy.data.objects[P + "_Shawl"]
    B.transfer(sh, body)
    wb = B.weights_of(sh)
    B.weight_chains(sh, ch["shawl"], "UpperChest", root_band=0.15)
    sv = B.verts(sh)
    dn = np.linalg.norm(sv - np.array(J["neck"]), axis=1)
    B.mix_weights(sh, wb, 1.0 - B.sm(0.16, 0.26, dn))
    B.remap_groups(sh, dict(B.ARMS_TO_SHOULDERS, **B.NECK_TO_CHEST))
    # the chain, its locks and ribbons: the body's weights over the trunk, the robe's (its springs) round the legs
    pel_z = J["pelvis"].z
    B.bind_islands(bpy.data.objects[P + "_Locks"], lambda c: "Hips")           # a padlock is one piece
    for nm in ("Chain", "Ribbons"):
        o = bpy.data.objects[P + "_" + nm]
        B.transfer(o, robe)
        w_robe = B.weights_of(o)
        B.transfer(o, body)
        ov = B.verts(o)
        B.mix_weights(o, w_robe, B.sm(pel_z - 0.02, pel_z - 0.12, ov[:, 2]))
    hd = bpy.data.objects[P + "_Hood"]
    B.transfer(hd, body)
    hv = B.verts(hd)
    B.mix_weights(hd, {"Head": np.ones(len(hv))}, B.sm(J["jaw"].z - 0.02, J["jaw"].z + 0.05, hv[:, 2]))
    B.remap_groups(hd, dict(B.ARMS_TO_SHOULDERS, **B.JAW_TO_HEAD))
    for nm, bn in (("Band", "Head"), ("Cell", "UpperChest"), ("Mortar", "UpperChest"), ("Straps", "UpperChest"),
                   ("Anchor", "Prop_anchor"), ("Lantern", "Cloth_lantern_0"), ("LanternGlow", "Cloth_lantern_0"),
                   ("WinGlow", "UpperChest")):
        B.rigid(bpy.data.objects[P + "_" + nm], bn)
    ac = bpy.data.objects[P + "_AnchorChain"]
    _per_vertex(ac, lambda p: "Prop_chain_0" if (p - _bone_head("Prop_chain_1")).dot(_bone_dir("Prop_chain_0")) < 0 else "Prop_chain_1")
    B.rigid(bpy.data.objects[P + "_Eyes"], "Head")               # (the profile's eye bones do not deform)
    glow = B.join([bpy.data.objects[P + "_LanternGlow"], bpy.data.objects[P + "_WinGlow"]], P + "_Glow")
    for nm in ("Robe", "Shawl", "Hood", "Tunic", "Chain", "Ribbons"):
        B.smooth_weights(bpy.data.objects[P + "_" + nm])


def _bone_head(n):
    return bpy.data.objects["UmbralHumanoid"].data.bones[n].head_local


def _bone_dir(n):
    b = bpy.data.objects["UmbralHumanoid"].data.bones[n]
    return (b.tail_local - b.head_local).normalized()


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
    covers = [bpy.data.objects[P + "_" + n] for n in ("Tunic", "Robe", "Shawl", "Hood")]
    J = ctx.K.joints_v(P)
    keepc = [np.array(J["l-hand"]), np.array(J["r-hand"]), np.array((J["head"] + J["head-2"]) * 0.5)]

    def keep(Pp):
        k = np.zeros(len(Pp), bool)
        for h in keepc:
            k |= np.linalg.norm(Pp - h, axis=1) < 0.12
        return k
    B.cull_hidden(gb, covers, reach=0.08, keep=keep)


def clips(ctx, rig):
    L, BA = ctx.L, ctx.BA
    P, add, sc = L.pose, L.add, L.scale
    b = base_pose(L)

    def d(**kw):
        return add(b, P(**kw))
    lag = {"Head": 4.0, "Neck": 5.0, "LeftHand": 5.0, "RightHand": 5.0, "LeftLowerArm": 5.5}

    def breath(t, f):
        BA.breathe(t, f, rate=1.0 / 2.7, k=1.0)
    pray_a = d(Head=(-2, 0, 6), Neck=(14, 0, 0), handL=1.0, LeftLowerArm=(46, 0, 6))
    pray_b = d(Head=(-12, 0, -8), Chest=(6, 0, 0), hips=(0.008, 0.01, -0.03))
    pray_c = d(Head=(-4, 4, 4), Neck=(16, 0, 0), hips=(-0.008, 0.01, -0.03))
    idle = BA.Clip("idle", 5.4, [(0.0, b), (0.9, pray_a), (1.8, b), (2.7, pray_b), (3.6, pray_a), (4.5, pray_c)],
                  loop=True, post=breath, lag=lag, meta={"loop": True})
    G = dict(T=1.7, L=1.2, duty=0.65, lift=0.08, drop=0.03, bounce=0.025, sway=0.03, roll=3.0, pt=5.0, ct=6.0, sw=0.0, ek=0.0,
             heel=10.0, toe=18.0, hold_Right=True, hold_Left=True)

    def drag(t, ph, f):                 # the anchor drags behind her right foot
        f["Prop_chain_0.p"] = f.get("Prop_chain_0.p", 0.0) - 16 - 4 * math.sin(2 * math.pi * ph)
        f["Prop_chain_1.p"] = f.get("Prop_chain_1.p", 0.0) - 24 - 5 * math.sin(2 * math.pi * ph + 0.6)
        f["Prop_anchor.p"] = f.get("Prop_anchor.p", 0.0) - 30
    walk = BA.loco("walk", d(Spine=(10, 0, 0), Chest=(12, 0, 0)), G, extra=drag)
    # the tell: she heaves the anchor up off the ground and swings it back over her right shoulder
    heave = d(hips=(0, -0.02, -0.08), Spine=(16, 0, -10), Chest=(10, 0, -14), RightUpperArm=(30, -10, 0), RightLowerArm=(40, 0, 0),
              **{"Prop_chain_0": (30, 0, 0), "Prop_chain_1": (40, 0, 0), "Prop_anchor": (40, 0, 0)})
    coil = d(hips=(0, -0.05, -0.06), Spine=(-6, 0, -24), Chest=(-8, 0, -20), Head=(4, 0, 16), RightShoulder=(-6, 12, 0),
             RightUpperArm=(150, 10, 0), RightLowerArm=(40, 0, 0), LeftUpperArm=(40, 20, 0),
             footL=(0.02, 0.18, 0, 0), footR=(0.03, -0.2, 0, 0),
             **{"Prop_chain_0": (-150, 0, 0), "Prop_chain_1": (-160, 0, 0), "Prop_anchor": (-165, 0, 0)})
    windup = BA.Clip("windup", 1.0, [(0.0, b), (0.3, heave), (0.75, add(coil, P(RightUpperArm=(-20, 0, 0)))), (1.0, coil)],
                    lag=lag, meta={"loop": False})

    def hold_post(t, f):
        w = 2 * math.pi * t
        f["Prop_chain_1.p"] = f.get("Prop_chain_1.p", 0.0) + 5 * math.sin(w)
        f["Prop_anchor.p"] = f.get("Prop_anchor.p", 0.0) + 8 * math.sin(w - 0.6)
        f["Chest.t"] = f.get("Chest.t", 0.0) + 1.5 * math.sin(w)
    hold = BA.Clip("windup_hold", 1.0, [(0.0, coil)], loop=True, post=hold_post, meta={"loop": True})
    slam = d(hips=(0, 0.14, -0.2), Spine=(28, 0, 8), Chest=(22, 0, 10), Head=(10, 0, -6), RightUpperArm=(60, -10, 0),
             RightLowerArm=(10, 0, 0), footL=(0.02, 0.32, 0, 0), footR=(0.03, -0.22, 0, -12, 0, 0, 12),
             **{"Prop_chain_0": (60, 0, 0), "Prop_chain_1": (80, 0, 0), "Prop_anchor": (85, 0, 0)})
    # one accelerating arc from the coil to the ground (25 Nov: an "over" key at 0.08 s then two eased-in keys each restarted
    # the swing from rest, a jerk of 26 600 m/s³ at the anchor 0.1 s in)
    strike = BA.Clip("strike", 1.25, [(0.0, coil), (0.26, slam, "in"), (0.7, add(slam, P(Spine=(4, 0, 0), Prop_anchor=(-10, 0, 0)))),
                                     (1.25, b)],
                    lag=lag, meta={"loop": False, "contact": 0.26})
    reel = d(hips=(0.03, -0.1, -0.06), Spine=(-12, 6, 6), Chest=(-12, 8, 6), Head=(-24, 10, 10), LeftUpperArm=(-10, 30, 0))
    slump = d(hips=(0, 0.04, -0.18), Spine=(18, 0, 0), Chest=(16, 0, 0), Head=(12, 0, 0))
    stagger = BA.Clip("stagger", 1.8, [(0.0, b), (0.12, reel, "out"), (0.6, slump), (1.3, add(slump, P(Head=(6, 0, 10)))), (1.8, b)],
                     lag=lag, meta={"loop": False})
    cry = d(Spine=(-8, 0, 0), Chest=(-16, 0, 0), Neck=(-14, 0, 0), Head=(-32, 0, 0), Jaw=(20, 0, 0), LeftUpperArm=(60, 30, 0),
            LeftLowerArm=(30, 0, 0))
    howl = BA.Clip("howl", 2.0, [(0.0, b), (0.4, d(Spine=(14, 0, 0), Chest=(14, 0, 0))), (0.9, cry, "in"), (1.6, add(cry, P(Head=(-4, 0, 0)))),
                                (2.0, b)], lag=lag, meta={"loop": False})
    kneel = d(hips=(0, 0.08, -0.5), Hips=(24, 0, 0), Spine=(14, 0, 0), Chest=(14, 0, 0), Head=(16, 0, 0),
              footL=(0.05, -0.18, 0.0, 70, 0, 0, -60), footR=(0.05, -0.24, 0.0, 70, 0, 0, -60), handR=0.4, handL=0.4)
    down = add(kneel, P(hips=(0.06, 0.1, -0.12), Hips=(30, 10, 0), Spine=(20, 6, 0), Chest=(14, 0, 0), Head=(10, 10, 20)))
    death = BA.Clip("death", 2.8, [(0.0, b), (0.5, slump), (1.3, kneel, "in"), (2.1, down), (2.8, down)], lag=lag, meta={"loop": False})
    # --- her rites
    out_r = d(Spine=(6, 0, -18), Chest=(0, 0, -12), RightShoulder=(0, 14, 0), RightUpperArm=(20, 70, 0), RightLowerArm=(10, 0, 0),
              **{"Prop_chain_0": (0, 0, 0), "Prop_chain_1": (-30, 0, 0)})

    def whirl(a, lean):
        r = math.radians(a)
        return d(Spine=(-4, 0, a * 0.25), Chest=(0, -lean, a * 0.15), Head=(0, 0, -a * 0.1), RightShoulder=(0, 16, 0),
                 RightUpperArm=(10, 80, 0), RightLowerArm=(6, 0, 0), LeftUpperArm=(20, 30, 0),
                 **{"Prop_chain_0": (-85, 0, -90 + a), "Prop_chain_1": (-86, 0, -92 + a), "Prop_anchor": (-86, 0, -95 + a)})
    chain_ring = BA.Clip("chain_ring", 2.6, [(0.0, b), (0.6, out_r), (0.95, whirl(0, 6)), (1.15, whirl(90, 8)), (1.3, whirl(180, 10)),
                                            (1.45, whirl(270, 10)), (1.55, whirl(360, 8)), (1.75, whirl(450, 6)),
                                            (2.1, d(Spine=(14, 0, 0), **{"Prop_chain_0": (-20, 0, 380), "Prop_chain_1": (-10, 0, 375),
                                                                          "Prop_anchor": (-5, 0, 370)})),
                                            (2.6, add(b, P(**{q: (0, 0, 360) for q in KEYED})))],
                        lag=lag, meta={"loop": False, "contact": 1.55})
    lift_l = d(Spine=(-6, 0, 0), Chest=(-12, 0, 0), Neck=(-10, 0, 0), Head=(-24, 0, 0), LeftShoulder=(-4, 14, 0),
               LeftUpperArm=(160, 10, 0), LeftLowerArm=(10, 0, 0), RightUpperArm=(40, -10, 0), RightLowerArm=(100, 0, 0))
    shake = add(lift_l, P(Chest=(-2, 0, 2), Head=(-4, 0, -4), LeftUpperArm=(4, 4, 0)))
    toll = BA.Clip("toll", 3.1, [(0.0, b), (0.6, lift_l), (1.2, shake), (1.7, lift_l), (2.2, shake), (2.4, lift_l), (3.1, b)],
                  lag=lag, meta={"loop": False})
    raise_f = d(Spine=(-4, 0, 0), Chest=(-6, 0, 0), Head=(-10, 0, 0), footR=(0.03, 0.12, 0.22, 10), LeftLowerArm=(50, 0, 0))
    stamp = d(hips=(0, 0.04, -0.12), Spine=(22, 0, 0), Chest=(18, 0, 0), Head=(14, 0, 0), footR=(0.03, 0.1, 0.0, 0))
    rockfall = BA.Clip("rockfall", 1.9, [(0.0, b), (0.7, raise_f), (1.0, add(raise_f, P(footR=(0, 0.02, 0.04, 0)))), (1.1, stamp, "in"),
                                        (1.3, add(stamp, P(Spine=(6, 0, 0)))), (1.9, b)], lag=lag, meta={"loop": False, "contact": 1.1})

    def haul(k, deep):
        return d(hips=(0, -0.06, -0.06), Hips=(-6, 0, 0), Spine=(-14 - deep, 0, 6 * k), Chest=(-6 - deep * 0.5, 0, 6 * k), Head=(14, 0, 0),
                 RightUpperArm=(30 - 8 * k, -10, 0), RightLowerArm=(30, 0, 0), LeftUpperArm=(36 + 8 * k, -10, 0), LeftLowerArm=(40, 0, 0),
                 handL=1.0, footR=(0.02, 0.18, 0, 0), footL=(0.02, -0.12, 0, 0),
                 **{"Prop_chain_0": (-60 + 5 * k, 0, 0), "Prop_chain_1": (-62, 0, 0), "Prop_anchor": (-64, 0, 0)})
    undertow = BA.Clip("undertow", 4.1, [(0.0, b), (0.5, haul(1, 0)), (1.0, haul(-1, 8)), (1.5, haul(1, 4)), (2.0, haul(-1, 12)),
                                        (2.5, haul(1, 8)), (3.0, haul(-1, 18)), (3.4, haul(1, 24)), (4.1, b)], lag=lag,
                      meta={"loop": False})
    return [idle, walk, windup, hold, strike, stagger, howl, death, chain_ring, toll, rockfall, undertow]


def stage_review(ctx):
    import bone_abbot
    bone_abbot.review(ctx, ctx.spec, clips_at=(("idle", 0.0), ("windup", 1.0), ("strike", 0.26), ("chain_ring", 1.3), ("toll", 1.2),
                                                ("undertow", 3.0)))
