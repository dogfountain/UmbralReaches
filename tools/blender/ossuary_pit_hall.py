"""THE PIT HALL's shell (the Crypt: world/areas/ossuary/oss_hall.gd _walls and _vault), modelled instead of kit boxes: the 24-sided rotunda's
wall in coursed dressed masonry (big courses, chamfered and slightly warped blocks, recessed mortar, reveals dressed) with the raid door's
lintel, the three chapel arches, the stair's slit, the niche rows over the galleries, the blind lancets with their skull shelves, the cornice
and the wall shafts; and the vault: 24 ribs of dressed blocks from the cornice to the oculus ring, dark webs between them, the iron corona.

  tools/blender/run.sh ossuary_pit_hall.py -- [--preview DIR]

  art/models/ossuary_pit_hall.glb   PitHall__hewn (the dressed stone), PitHallCore__stone (the mortared core), PitHall__daub (the dark webs, niche
                                    and lancet backs), PitHall__iron (the corona's wheel and chains)
Frame: the hall's centre C at the floor (local 75, -32, -80), Blender (x, y, z) = (east, -south, up). The openings, the walls' lines and every
height are the code's; the kit keeps the colliders (walls, arch panels, niche backs), the skull and candle dressing, the galleries, the floors,
the chapels and the door way, its visual off for the wall and the vault only.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Vector, Matrix
import polish_lib as PL
import masonry_lib as ML
import r37_west as W

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""

SIDES, WALL_R, WALL_T = 24, 36.0, 0.5
FLOOR_Y, WALL_TOP, VAULT_TOP, OCULUS_R = -32.0, -15.0, -8.6, 5.1
H = WALL_TOP - FLOOR_Y                       # 17
TIER_B_H = -27.6 - FLOOR_Y                   # 4.4
CHAPEL_W, CHAPELS = 6.5, [45.0, 315.0, 225.0]
TOP_Y, FLIGHTS = 4.2, 8
RISE = (TOP_Y - FLOOR_Y) / FLIGHTS
SX1, SHAFT_T, DOOR_Z, GLIMPSE_Z = 35.8, 0.6, -84.0, -95.4
C = Vector((75.0, -32.0, -80.0))
RND = random.Random(34011)
MAS = ML.Mason(34011)
P = PL.CP()


def B(v):
    return Vector((v.x, -v.z, v.y))


def deg_pt(deg, r, y=0.0):
    a = math.radians(deg)
    return Vector((math.cos(a) * r, y, math.sin(a) * r))


def door_ang():
    return math.degrees(math.atan2(DOOR_Z - C.z, SX1 + SHAFT_T - C.x)) % 360.0


def col_hewn(co):
    t = W.tone_for("stone", co + Vector((0, 0, 30)), Vector((0, 0, 0.3)), True)       # (no damp foot: it is the crypt's own air)
    v = 0.88 + 0.16 * (W.fbm(co * 0.9 + Vector((3, 1, 2)), 2) - 0.5)
    return (min(t[0] * v, 1.0), min(t[1] * v, 1.0), min(t[2] * v, 1.0), 1.0)


def col_dark(co):
    return (0.1, 0.095, 0.09, 1.0)


def col_web(co):
    v = 0.2 + 0.08 * W.fbm(co * 0.4, 2)
    return (v * 0.96, v * 0.92, v * 0.86, 1.0)


def col_iron(co):
    return (0.42, 0.4, 0.38, 1.0)


COL = {"hewn": col_hewn, "daub": col_dark, "web": col_web, "iron": col_iron}


def obox(key, c, ex, ey, ez, size, bevel=0.0):
    """A box centred at c (hall frame: x east, y up, z south) with local axes ex, ey, ez (orthonormal), size along each."""
    bm = P.of("daub" if key == "web" else key)
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    cx, cy, cz = B(ex), B(ez), B(ey)
    rot = Matrix(((cx.x, cy.x, cz.x), (cx.y, cy.y, cz.y), (cx.z, cy.z, cz.z))).to_4x4()
    M = Matrix.Translation(B(c)) @ rot @ Matrix.Diagonal((size[0], size[2], size[1], 1.0))
    before = set(bm.verts)
    r = bmesh.ops.create_cube(bm, size=1.0, matrix=M)
    w = min(bevel, min(size) * 0.3)
    if w > 0.004:
        bmesh.ops.bevel(bm, geom=list({e for v in r["verts"] for e in v.link_edges}), offset=w, segments=1, affect='EDGES')
    mine = set(bm.verts) - before
    bm.normal_update()
    f = COL[key]
    for v in mine:
        v[lay] = f(v.co)


UP = Vector((0, 1, 0))


def pointed(u, v, cu, w, sill, spring, k):
    """Inside the kit's pointed arch (oss_kit.arch_curve): opening w wide, from `sill`, springing at `spring`, radius k*w."""
    du = abs(u - cu)
    if du > w * 0.5 or v < sill:
        return False
    if v <= spring:
        return True
    r = k * w
    cx = -w * 0.5 + k * w
    return (v - spring) <= math.sqrt(max(r * r - (du + cx) ** 2, 0.0))


def flight_y(i):
    return TOP_Y - RISE * i


def openings():
    return [(door_ang(), 3.4)] + [(c, CHAPEL_W) for c in CHAPELS]


def ang_diff(a, b):
    d = (a - b + 180.0) % 360.0 - 180.0
    return abs(d)


# ------------------------------------------------------------------------------------------ the wall

def wall_side(i):
    half = 180.0 / SIDES
    rc = WALL_R + WALL_T * 0.5
    rv = rc / math.cos(math.radians(half))
    a0 = 360.0 / SIDES * i - half
    a = deg_pt(a0, rv)
    b = deg_pt(a0 + 2 * half, rv)
    along = (b - a).normalized()
    length = (b - a).length
    mid = (a + b) * 0.5
    inward = Vector((-mid.x, 0.0, -mid.z)).normalized()
    ops = []
    clip0, clip1 = 0.0, length
    for (ang, w) in openings():
        oc = deg_pt(ang, rc)
        t = (oc - a).dot(along)
        hw = w * 0.5
        if abs((oc - a).dot(inward)) > 1.0 or t < -hw or t > length + hw:
            continue
        if t - hw > 0.4 and t + hw < length - 0.4:
            ops.append({"at": t, "w": w, "spring": 4.4 if w > 4.0 else 3.0, "k": 0.8})
        elif t < length * 0.5:
            clip0 = max(clip0, t + hw)
        else:
            clip1 = min(clip1, t - hw)
    lintel = []
    a2, len2 = a, length
    if clip0 > 0.0 or clip1 < length:
        for (e0, e1) in ((0.0, clip0), (clip1, length)):
            if e1 - e0 >= 0.05:
                lintel.append((e0, e1))
        for o in ops:
            o["at"] -= clip0
        a2 = a + along * clip0
        len2 = clip1 - clip0
    gl = Vector((SX1 + SHAFT_T + 0.6 - C.x, 0.0, GLIMPSE_Z - C.z))
    tg = (gl - a2).dot(along)
    mid2 = a2 + along * (len2 * 0.5)
    ga = math.degrees(math.atan2(gl.z, gl.x))
    ma = math.degrees(math.atan2(mid2.z, mid2.x))
    if ang_diff(ga, ma) < 11.25 and 0.5 < tg < len2 - 0.5:
        ops.append({"at": tg, "w": 1.3, "spring": flight_y(5) + 1.95 - FLOOR_Y, "sill": flight_y(5) + 0.85 - FLOOR_Y, "k": 0.75})
    if not ops or (len(ops) == 1 and ops[0]["w"] < 2.0):
        for j in range(3):
            nt = len2 * (j + 1.0) / 4.0
            if len(ops) == 1 and abs(nt - ops[0]["at"]) < 1.6:
                continue
            ops.append({"at": nt, "w": 1.2, "spring": TIER_B_H + 1.2, "sill": TIER_B_H + 0.25, "niche": True, "k": 0.7})
    return a, along, length, inward, a2, len2, ops, lintel


def lay_wall(a, along, length, inward, a2, len2, ops, lintel):
    def plan(p):
        return (p.x, -p.z)
    # the clipped ends above the raid door's lintel
    for (e0, e1) in lintel:
        pa, pb = a + along * e0, a + along * e1
        F = ML.Flat(plan(pa + Vector((0, 0, 0))), plan(pb), 0.0)
        side = 1 if Vector((F.N.x, 0, -F.N.y)).dot(inward) > 0 else -1
        MAS.wall(F, WALL_T * 0.5, H, lambda u, v: v >= 3.6, RND, ch=0.9, blk=(1.7, 3.2), skip_below=4.3, faces=(side,))
    F = ML.Flat(plan(a2), plan(a2 + along * len2), 0.0)
    side = 1 if Vector((F.N.x, 0, -F.N.y)).dot(inward) > 0 else -1

    def solid(u, v):
        for o in ops:
            if pointed(u, v, o["at"], o["w"], o.get("sill", 0.0), o["spring"], o["k"]):
                return False
        return True
    MAS.wall(F, WALL_T * 0.5, H, solid, RND, ch=0.9, blk=(1.7, 3.2), skip_below=4.3, faces=(side,), dress_ends=False)
    # niche backs: a dark plate just outside the wall
    for o in ops:
        if o.get("niche"):
            base = a2 + along * o["at"]
            top = o["spring"] + o["w"] * 1.3
            obox("daub", base - inward * (WALL_T * 0.5 + 0.2) + UP * (top * 0.5), along, UP, inward, (o["w"] + 0.2, top, 0.15))
            sill = o["sill"]
            obox("hewn", base + inward * 0.25 + UP * (sill - 0.04), along, UP, inward, (o["w"] + 0.1, 0.1, 0.5), 0.02)       # the niche's sill shelf
    # the cornice where the vault springs, and the plinth
    mid = a2 + along * (len2 * 0.5)
    obox("hewn", mid + UP * (H - 0.2) + inward * 0.15, along, UP, inward, (len2 + 0.4, 0.4, WALL_T + 0.3), 0.05)
    obox("hewn", mid + UP * (H - 0.5) + inward * 0.05, along, UP, inward, (len2 + 0.2, 0.18, WALL_T + 0.1), 0.03)
    # the blind lancets: a dressed frame, a dark back, three skull shelves (the kit sets the skulls on them)
    for j in range(2):
        lt = len2 * (0.3 + 0.4 * j)
        if any((not o.get("niche")) and abs(o["at"] - lt) < o["w"] * 0.5 + 1.2 for o in ops):
            continue
        base = a2 + along * lt + inward * (WALL_T * 0.5 + 0.12) + UP * (H * 0.52)
        lancet(base, along, inward)


def lancet(base, along, inward):
    nrm = inward
    w, spring, top, thick, jamb, k = 1.5, 3.4, 5.0, 0.24, 0.3, 0.85
    for s in (-1.0, 1.0):
        obox("hewn", base + along * (s * (w * 0.5 + jamb * 0.5)) + UP * (spring * 0.5), along, UP, nrm, (jamb, spring, thick), 0.0)
    r = k * w
    cx = -w * 0.5 + k * w
    # voussoirs: sample the left half and mirror
    left = []
    for q in range(0, 7):
        ang = math.pi + (math.acos(max(-1.0, min(1.0, -cx / r))) - math.pi) * q / 6.0
        left.append((cx + math.cos(ang) * r, math.sin(ang) * r))
    arch = left + [(-x, y) for (x, y) in left[-2::-1]]
    for q in range(len(arch) - 1):
        (x0, y0), (x1, y1) = arch[q], arch[q + 1]
        dx, dy = x1 - x0, y1 - y0
        ln = math.hypot(dx, dy)
        tx, ty = dx / ln, dy / ln
        ex = along * tx + UP * ty
        ey = along * (-ty) + UP * tx
        mid = base + along * ((x0 + x1) * 0.5) + UP * (spring + (y0 + y1) * 0.5)
        # radially outward from the arch's centre
        out = (ey * -1.0 if ey.y < 0 else ey)
        obox("hewn", mid + out * 0.15, ex, out, nrm, (ln * 1.02, 0.34, thick), 0.0)
    obox("daub", base - nrm * 0.0 + UP * (top * 0.5 - 0.1), along, UP, nrm, (w, top - 0.5, 0.04))
    for sh in range(3):
        sy = 0.6 + 1.3 * sh
        obox("hewn", base + nrm * 0.12 + UP * sy, along, UP, nrm, (1.5, 0.08, 0.3), 0.0)


def shafts():
    """Wall shafts at the polygon's corners from the galleries up to the springing (kit solids stay)."""
    half = 180.0 / SIDES
    rv = (WALL_R + 0.1) / math.cos(math.radians(half))
    for i in range(SIDES):
        ad = 360.0 / SIDES * i - half
        if any(ang_diff(ad, o[0]) < math.degrees((o[1] * 0.5 + 0.6) / WALL_R) for o in openings()):
            continue
        p = deg_pt(ad, rv)
        a = math.radians(ad)
        ex, ez = Vector((-math.sin(a), 0, math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
        n = 6
        h0 = TIER_B_H
        hh = (H - h0) / n
        for q in range(n):
            obox("hewn", p + UP * (h0 + hh * (q + 0.5)) - ez * 0.04, ex, UP, ez, (0.6, hh * 0.97, 0.6), 0.04)
        obox("hewn", p + UP * (H - 0.1), ex, UP, ez, (0.78, 0.2, 0.78), 0.04)             # the capital


# ------------------------------------------------------------------------------------------ the vault

def vault():
    steps = 9
    rise = VAULT_TOP - WALL_TOP
    span = WALL_R - OCULUS_R

    def prof(t):
        return (OCULUS_R + span * math.cos(t * math.pi * 0.5), H + rise * math.sin(t * math.pi * 0.5))
    half = 180.0 / SIDES
    bm = P.of("daub")
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    for i in range(SIDES):
        ad = 360.0 / SIDES * i - half
        d1 = deg_pt(ad, 1.0)
        d2 = deg_pt(ad + 2 * half, 1.0)
        for s in range(steps):
            p0, p1 = prof(s / steps), prof((s + 1) / steps)
            wa, wb = d1 * p0[0] + UP * p0[1], d1 * p1[0] + UP * p1[1]
            seg = wb - wa
            f = seg.normalized()
            side = Vector((-d1.z, 0, d1.x))
            up = f.cross(side).normalized()
            if up.y < 0:
                up = -up
            obox("hewn", (wa + wb) * 0.5 - up * 0.2, side, up, f, (0.45, 0.5, seg.length + 0.1), 0.04)
            na, nb = d2 * p0[0] + UP * p0[1], d2 * p1[0] + UP * p1[1]
            # the web: a thin shell between this rib and the next, its face to the hall
            vs = [bm.verts.new(B(q)) for q in (wa, na, nb, wb)]
            for v in vs:
                v[lay] = col_web(v.co)
            n = (vs[1].co - vs[0].co).cross(vs[3].co - vs[0].co)
            if n.dot(Vector((0, 0, -12.0)) - vs[0].co) < 0:
                vs = vs[::-1]
            try:
                bm.faces.new(vs)
            except ValueError:
                pass
    for i in range(24):                                                         # the oculus ring
        a = math.tau * i / 24.0
        ex, ez = Vector((-math.sin(a), 0, math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
        obox("hewn", ez * OCULUS_R + UP * (VAULT_TOP - FLOOR_Y + 0.1), ex, UP, ez, (OCULUS_R * math.tau / 24 + 0.1, 0.6, 0.5), 0.05)
    obox("daub", UP * (VAULT_TOP - FLOOR_Y + 1.6), Vector((1, 0, 0)), UP, Vector((0, 0, 1)), (OCULUS_R * 2.0, 0.3, OCULUS_R * 2.0))
    # the corona: an iron wheel, four chains and spokes
    cy, cr = -19.6 - FLOOR_Y, 4.6
    for i in range(32):
        a = math.tau * i / 32.0
        ex, ez = Vector((-math.sin(a), 0, math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
        obox("iron", ez * cr + UP * cy, ex, UP, ez, (cr * math.tau / 32 + 0.04, 0.12, 0.16))
    for i in range(4):
        a = math.tau * i / 4.0 + 0.4
        lo = Vector((math.cos(a) * cr, cy, math.sin(a) * cr))
        hi = Vector((math.cos(a) * OCULUS_R, VAULT_TOP - FLOOR_Y, math.sin(a) * OCULUS_R))
        d = hi - lo
        ey = d.normalized()
        ex = ey.cross(Vector((0, 0, 1))).normalized() if abs(ey.z) < 0.99 else Vector((1, 0, 0))
        ez = ex.cross(ey).normalized()
        obox("iron", (lo + hi) * 0.5, ex, ey, ez, (0.06, d.length, 0.06))
        sp = Vector((math.cos(a), 0, math.sin(a)))
        obox("iron", sp * (cr * 0.5) + UP * cy, Vector((-math.sin(a), 0, math.cos(a))), UP, sp, (0.08, 0.08, cr))


# ------------------------------------------------------------------------------------------ the tiers (oss_hall.gd _tiers)

TIER_A = (29.6, 32.8, -30.4)      # inner r, outer r, top y (local)
TIER_B = (32.8, 36.0, -27.6)
RAIL_H = 1.1


def open_at(deg, r, pad):
    return any(ang_diff(deg, o[0]) < math.degrees((o[1] * 0.5 + pad) / r) for o in openings())


def tiers():
    """The two bone galleries' faces and treads as dressed courses (the kit's solids stay; the skull and femur rows are the kit's dressing)."""
    segs = 64
    step = 360.0 / segs
    for i in range(segs):
        am = step * (i + 0.5)
        a = math.radians(am)
        ex, ez = Vector((-math.sin(a), 0, math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
        for tier in (TIER_A, TIER_B):
            if open_at(am, tier[0], 0.2):
                continue
            top = tier[2] - FLOOR_Y
            r_out = tier[1] / math.cos(math.radians(step * 0.5))
            chord = 2.0 * tier[0] * math.tan(math.radians(step * 0.5))
            n = 2 if tier is TIER_A else 3
            ch = top / n
            for c in range(n):                                              # the riser: a course of dressed blocks a segment long (courses alternate their bond by a quarter)
                sh = 0.125 * chord
                obox("hewn", ez * (tier[0] + 0.28) + ex * (sh - 0.125 * chord) + UP * (ch * (c + 0.5)), ex, UP, ez, (chord * 1.03, ch * 0.98, 0.56), 0.0)
            # the tread: slabs over the riser's top
            rm = (tier[0] + r_out) * 0.5
            obox("hewn", ez * rm + UP * (top - 0.09), ex, UP, ez, (2.0 * r_out * math.tan(math.radians(step * 0.5)) + 0.04, 0.18, r_out - tier[0]), 0.0)
            # the coping on the lip
            obox("hewn", ez * (tier[0] + 0.2) + UP * (top + 0.08), ex, UP, ez, (chord + 0.02, 0.16, 0.5), 0.0)
        # tier A's balustrade (the bone rail's stone) and its posts
        if not open_at(am, TIER_A[0], 0.2):
            bc = ez * (TIER_A[0] + 0.25) + UP * (TIER_A[2] - FLOOR_Y + RAIL_H * 0.5)
            chord = 2.0 * TIER_A[0] * math.tan(math.radians(step * 0.5)) + 0.05
            obox("hewn", bc, ex, UP, ez, (chord, RAIL_H, 0.3), 0.0)
            if i % 2 == 0:
                obox("hewn", bc + UP * 0.15, ex, UP, ez, (0.45, RAIL_H + 0.3, 0.45), 0.02)


# ------------------------------------------------------------------------------------------ the mound (oss_hall.gd _mound)

def mound():
    """The great ossuary mound's four stepped drums as dressed courses with flat tops (the skull faces, femur courses and candles are the kit's)."""
    tiers = [(3.6, 0.0, 2.6), (2.6, 2.6, 3.9), (1.7, 3.9, 4.9), (0.9, 4.9, -26.4 - FLOOR_Y)]
    n = 24
    bm = P.of("hewn")
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    for (r, y0, y1) in tiers:
        courses = 2 if (y1 - y0) > 2.0 else 1
        chord = 2.0 * (r - 0.15) * math.tan(math.pi / n)
        for i in range(n):
            a = math.tau * (i + 0.5) / n
            ex, ez = Vector((-math.sin(a), 0, math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
            for c in range(courses):
                ch = (y1 - y0) / courses
                obox("hewn", ez * (r - 0.3) + UP * (y0 + ch * (c + 0.5)), ex, UP, ez, (chord * 1.04, ch * 0.98, 0.6))
        vs = [bm.verts.new(B(Vector((math.cos(math.tau * i / n) * r, y1 + 0.02, math.sin(math.tau * i / n) * r)))) for i in range(n)]
        for v in vs:
            v[lay] = col_hewn(v.co)
        try:
            bm.faces.new(vs[::-1])
        except ValueError:
            pass
    obox("iron", UP * (-26.4 - FLOOR_Y + 0.1), Vector((1, 0, 0)), UP, Vector((0, 0, 1)), (0.9, 0.2, 0.9))


# ------------------------------------------------------------------------------------------ build

def build():
    W.reset()
    for i in range(SIDES):
        lay_wall(*wall_side(i))
    shafts()
    tiers()
    mound()
    vault()
    objs = PL.finish(P, "PitHall", uv_tile={"hewn": 1.9, "daub": 2.0, "iron": 2.0}, keep_normals=("daub",))   # the webs face the hall
    objs += MAS.objects("PitHallMasonry")
    # the masonry's objects are named PitHallMasonry__hewn / PitHallMasonryCore__stone: one name for the game's loader
    for o in objs:
        if o.name.startswith("PitHallMasonryCore"):
            o.name = "PitHallCore__stone"
        elif o.name.startswith("PitHallMasonry"):
            o.name = "PitHallStones__hewn"
    for o in objs:
        if o.name.startswith("PitHall__daub"):
            pass
    counts = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs}
    print("PITHALL", counts, "total", sum(counts.values()))
    W.export(objs, os.path.join(W.MODELS, "ossuary_pit_hall.glb"), "ossuary_pit_hall")
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        textured_preview(objs)


def textured_preview(objs):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 24
    sc.cycles.use_denoising = True
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.01, 0.01, 0.015, 1)
    tex = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "textures")
    mats = {}
    for o in objs:
        setn = o.name.split("__")[-1]
        if setn not in mats:
            m = bpy.data.materials.new("pv_" + setn)
            m.use_nodes = True
            nt = m.node_tree
            bsdf = nt.nodes["Principled BSDF"]
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            alb = os.path.join(tex, "r37_%s_albedo.png" % setn)
            if os.path.exists(alb):
                img = nt.nodes.new("ShaderNodeTexImage")
                img.image = bpy.data.images.load(alb)
                mul = nt.nodes.new("ShaderNodeMixRGB")
                mul.blend_type = 'MULTIPLY'
                mul.inputs[0].default_value = 1.0
                nt.links.new(img.outputs[0], mul.inputs[1])
                nt.links.new(vc.outputs[0], mul.inputs[2])
                nt.links.new(mul.outputs[0], bsdf.inputs["Base Color"])
                nrm = os.path.join(tex, "r37_%s_normal.png" % setn)
                if os.path.exists(nrm):
                    ni = nt.nodes.new("ShaderNodeTexImage")
                    ni.image = bpy.data.images.load(nrm)
                    ni.image.colorspace_settings.name = 'Non-Color'
                    nm = nt.nodes.new("ShaderNodeNormalMap")
                    nm.inputs[0].default_value = 0.45 if setn == "hewn" else 1.0
                    nt.links.new(ni.outputs[0], nm.inputs[1])
                    nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
            else:
                nt.links.new(vc.outputs[0], bsdf.inputs["Base Color"])
            bsdf.inputs["Roughness"].default_value = 0.85
            mats[setn] = m
        o.data.materials.clear()
        o.data.materials.append(mats[setn])
    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=36.2, fill_type='NGON', location=(0, 0, 0))
    fl = bpy.context.active_object
    fm = bpy.data.materials.new("floor")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.08, 0.07, 0.06, 1)
    fl.data.materials.append(fm)
    for lp, en, col in (((0, 0, 14.0), 60000, (1.0, 0.7, 0.45)), ((24, -10, 5.0), 9000, (1.0, 0.65, 0.4)), ((-20, 15, 6.0), 9000, (1.0, 0.65, 0.4))):
        pl = bpy.data.lights.new("p", 'POINT')
        pl.energy = en
        pl.color = col
        pl.shadow_soft_size = 0.5
        po = bpy.data.objects.new("p", pl)
        po.location = Vector(lp)
        sc.collection.objects.link(po)
    cd = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cd.clip_end = 300
    for name, loc, tgt, lens in (("wall_3m", (-28.5, 6.0, 5.2), (-35.8, 8.0, 7.5), 28), ("arch_3m", (24.0, 28.0, 3.0), (31.5, 20.0, 3.4), 26),
                                 ("hall_wide", (30.0, -14.0, 1.8), (-8.0, 6.0, 12.0), 22), ("vault_up", (0.0, 0.0, 2.0), (3.0, 4.0, 22.0), 22),
                                 ("far_30m", (-30.0, -4.0, 2.0), (30.0, 6.0, 9.0), 24), ("tier_3m", (22.0, -6.0, 3.0), (30.0, -2.0, 1.6), 28)):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cd.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = 1100, 700
        sc.render.filepath = os.path.join(PREVIEW, name + ".png")
        bpy.ops.render.render(write_still=True)


build()
