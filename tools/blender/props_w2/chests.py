"""THE CHESTS (wave 2): the tiered set the valley's loot chests (core/world/realm/loot_chest.gd) and the charm pickups
(core/life/progression/charm_chest.gd) draw, one glb, art/models/props_w2/chests.glb, two nodes a tier:
  Wood<Body|Lid>       a burner's box: oak planks with gaps and worn edges, corner battens, rope handles, a wooden latch
  Iron<Body|Lid>       iron-bound: a barrel lid, banded straps with studs, corner caps, a lock plate with a hasp, ring handles
  Reliquary<Body|Lid>  a stone ossuary chest: carved panels, bone inlay, a gabled lid with a skull boss and a guttered candle
  Charm<Body|Lid>      the charm's small casket: dark oak, brass straps and corners, a brass lock plate
Each lid's origin is its hinge (the back top edge): the game turns it about X to open it (closed 0, thrown back -1.95 rad).
Sizes are the game's (loot_chest.gd): wood 0.95 x 0.6, body 0.5, lid 0.16; iron 1.05 x 0.64, 0.56, 0.2; reliquary 1.2 x 0.7, 0.6,
0.24; charm 0.6 x 0.38, 0.26, 0.13. Built in the tiling sets with baked AO, then baked to a unique 1K atlas a tier (w2b_chest_<tier>:
albedo, normal, AO/roughness/metal). Frame: Blender, the front faces -Y (Godot +Z), the origin on the ground at the centre.

  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/chests.py -- --tier wood|iron|reliquary|charm  (one a process)
  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/chests.py -- --stage export [--review DIR]
"""
import bpy
import bmesh
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
import w2_lib as L

TIER = L.arg("--tier", "")
STAGE = L.arg("--stage", "tier")
REVIEW = L.arg("--review", "")
DIMS = {"wood": (0.95, 0.6, 0.5, 0.16), "iron": (1.05, 0.64, 0.56, 0.2), "reliquary": (1.2, 0.7, 0.6, 0.24), "charm": (0.6, 0.38, 0.26, 0.13)}
TIERS = ("wood", "iron", "reliquary", "charm")


def planks(P, key, x0, x1, y, z0, z1, n, axis="x", gap=0.006, depth=0.03, seed=0):
    """A face of n boards (horizontal), each a slightly uneven, bevelled board with a hairline gap."""
    h = (z1 - z0) / n
    for i in range(n):
        za = z0 + i * h + gap * 0.5
        zb = z0 + (i + 1) * h - gap * 0.5
        jitter = 0.003 * math.sin(i * 7.1 + seed)
        if axis == "x":
            L.box(P, key, ((x0 + x1) * 0.5, y + jitter, (za + zb) * 0.5), (x1 - x0, depth, zb - za), bevel=0.004)
        else:
            L.box(P, key, (y + jitter, (x0 + x1) * 0.5, (za + zb) * 0.5), (depth, x1 - x0, zb - za), bevel=0.004)


def box_body(P, wood, w, d, h, n_pl, inset=0.0):
    """The carcass: four planked faces, a floor, a darker inside, the rim."""
    t = 0.03
    planks(P, wood, -w / 2, w / 2, -d / 2 + t / 2, 0.02, h, n_pl, "x", seed=1)
    planks(P, wood, -w / 2, w / 2, d / 2 - t / 2, 0.02, h, n_pl, "x", seed=2)
    planks(P, wood, -d / 2 + t, d / 2 - t, -w / 2 + t / 2, 0.02, h, n_pl, "y", seed=3)
    planks(P, wood, -d / 2 + t, d / 2 - t, w / 2 - t / 2, 0.02, h, n_pl, "y", seed=4)
    L.box(P, wood, (0, 0, 0.035), (w - 2 * t, d - 2 * t, 0.03))
    L.box(P, "w2s_timber", (0, 0, 0.07), (w - 2 * t - 0.01, d - 2 * t - 0.01, 0.01))      # the hollow's floor, deep in shadow


def barrel_lid(P, key, w, d, rise, flat=False, n=8):
    """A lid in the hinge frame (origin at the back top edge, the lid reaching to -Y): a half-barrel (or a flat slab of boards)."""
    if flat:
        planks_n = 4
        for i in range(planks_n):
            y0 = -d * i / planks_n - 0.004
            y1 = -d * (i + 1) / planks_n + 0.004
            L.box(P, key, (0, (y0 + y1) * 0.5, rise * 0.5), (w + 0.02, abs(y1 - y0), rise * 0.6), bevel=0.005)
        return
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        p0 = Vector((0, -d / 2 - math.cos(a0) * d / 2, math.sin(a0) * rise))
        p1 = Vector((0, -d / 2 - math.cos(a1) * d / 2, math.sin(a1) * rise))
        mid = (p0 + p1) * 0.5
        dirv = (p1 - p0)
        L.beam(P, key, mid - Vector((w / 2 + 0.01, 0, 0)), mid + Vector((w / 2 + 0.01, 0, 0)), 0.03, dirv.length + 0.003, up=Vector((0, -dirv.z, dirv.y)).normalized() if dirv.length > 0 else Vector((0, 0, 1)), bevel=0.004)
    # the end boards
    for sx in (-1, 1):
        ring = [Vector((sx * (w / 2 + 0.005), -d / 2 - math.cos(math.pi * k / n) * d / 2, math.sin(math.pi * k / n) * rise)) for k in range(n + 1)]
        bm = P.of(key)
        vs = [bm.verts.new(v) for v in ring]
        c = bm.verts.new(Vector((sx * (w / 2 + 0.005), -d / 2, 0.0)))
        for k in range(n):
            f = (c, vs[k], vs[k + 1]) if sx > 0 else (c, vs[k + 1], vs[k])
            bm.faces.new(f)
    L.box(P, key, (0, -d / 2, 0.006), (w, d - 0.01, 0.012))


def strap_arch(P, key, x, d, rise, width=0.05, n=10, lift=0.008, studs=True):
    pts = [Vector((x, -d / 2 - math.cos(math.pi * k / n) * (d / 2 + lift), math.sin(math.pi * k / n) * (rise + lift))) for k in range(n + 1)]
    for k in range(n):
        dv = pts[k + 1] - pts[k]
        L.beam(P, key, pts[k], pts[k + 1], width, 0.008, up=Vector((0, -dv.z, dv.y)).normalized())
        if studs and k % 2 == 1:
            nrm = Vector((0, -dv.z, dv.y)).normalized()
            if nrm.z < 0:
                nrm = -nrm
            c = (pts[k] + pts[k + 1]) * 0.5 + nrm * 0.006
            L.cyl(P, key, c, c + nrm * 0.008, 0.011, 0.007, seg=6)


def strap_body(P, key, x, w, d, h, width=0.05, studs=True):
    """An iron band down the front, under, up the back at x."""
    o = 0.006
    L.box(P, key, (x, -d / 2 - o, h / 2 + 0.01), (width, 0.008, h - 0.02))
    L.box(P, key, (x, d / 2 + o, h / 2 + 0.01), (width, 0.008, h - 0.02))
    if studs:
        for z in (0.08, h * 0.5, h - 0.06):
            for sy in (-1, 1):
                c = Vector((x, sy * (d / 2 + o + 0.004), z))
                L.cyl(P, key, c, c + Vector((0, sy * 0.008, 0)), 0.011, 0.007, seg=6)


def corners(P, key, w, d, h, size=0.07):
    for sx in (-1, 1):
        for sy in (-1, 1):
            for z in (0.0 + size / 2, h - size / 2):
                c = Vector((sx * (w / 2 + 0.004), sy * (d / 2 + 0.004), z))
                L.box(P, key, c, (size, size, size), bevel=0.006)


def lock(P, key, w, d, h, brass=False):
    L.box(P, key, (0, -d / 2 - 0.012, h - 0.09), (0.12, 0.012, 0.13), bevel=0.004)
    L.box(P, "w2s_timber", (0, -d / 2 - 0.02, h - 0.1), (0.014, 0.004, 0.035))                 # the keyhole: a dark slot
    L.cyl(P, key, (0, -d / 2 - 0.02, h - 0.07), (0, -d / 2 - 0.026, h - 0.07), 0.016, 0.014, seg=8)


def handles(P, key, w, h, rope=False):
    for sx in (-1, 1):
        x = sx * (w / 2 + 0.03)
        if rope:
            pts = [Vector((x - sx * 0.025, -0.12, h * 0.65)), Vector((x + sx * 0.02, -0.09, h * 0.5)), Vector((x + sx * 0.03, 0.0, h * 0.45)),
                   Vector((x + sx * 0.02, 0.09, h * 0.5)), Vector((x - sx * 0.025, 0.12, h * 0.65))]
            L.tube(P, key, pts, [0.014] * 5, sides=6)
        else:
            L.box(P, "w2s_iron", (x - sx * 0.015, 0, h * 0.68), (0.012, 0.1, 0.06), bevel=0.003)
            ring = [Vector((x + sx * 0.012, math.cos(a) * 0.055, h * 0.62 - 0.03 + math.sin(a) * 0.05)) for a in [math.pi * k / 8 + math.pi for k in range(9)]]
            L.tube(P, "w2s_iron", ring, [0.009] * len(ring), sides=6, cap=False)


def skull(P, key, c, s=1.0):
    """A carved skull boss (a few blended forms: cranium, cheeks, jaw, sockets as dark insets)."""
    c = Vector(c)
    bm = P.of(key)
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.07 * s, matrix=Matrix.Translation(c + Vector((0, 0, 0.02 * s))) @ Matrix.Diagonal((1.0, 0.9, 0.95, 1.0)))
    L.box(P, key, c + Vector((0, -0.02 * s, -0.045 * s)), (0.08 * s, 0.07 * s, 0.045 * s), bevel=0.008 * s)
    for sx in (-1, 1):
        L.box(P, "w2s_timber", c + Vector((sx * 0.025 * s, -0.06 * s, 0.01 * s)), (0.026 * s, 0.01 * s, 0.022 * s), bevel=0.004 * s)
    L.box(P, "w2s_timber", c + Vector((0, -0.064 * s, -0.018 * s)), (0.012 * s, 0.008 * s, 0.016 * s))


def tier_wood(P, Q):
    w, d, h, lh = DIMS["wood"]
    box_body(P, "w2s_oak", w, d, h, 4)
    for sx in (-1, 1):
        for sy in (-1, 1):
            L.box(P, "w2s_oak", (sx * (w / 2 - 0.02), sy * (d / 2 - 0.02), h / 2), (0.06, 0.06, h + 0.01), bevel=0.008)
    for sx in (-1, 0, 1):
        L.box(P, "w2s_oak", (sx * w * 0.38, 0, 0.03), (0.07, d + 0.04, 0.06), bevel=0.008)
    handles(P, "w2s_cloth", w, h, rope=True)
    barrel_lid(Q, "w2s_oak", w + 0.02, d + 0.02, lh, flat=True)
    for sx in (-1, 1):
        L.box(Q, "w2s_oak", (sx * w * 0.32, -d / 2, lh * 0.86), (0.07, d, 0.03), bevel=0.006)
    L.box(Q, "w2s_oak", (0, -d - 0.025, lh * 0.2), (0.07, 0.03, 0.16), bevel=0.006)                 # the latch tongue
    L.cyl(Q, "w2s_iron", (0, -d - 0.045, lh * 0.15), (0, -d - 0.05, lh * 0.15), 0.012, 0.01, seg=6)


def tier_iron(P, Q, wood="w2s_oak", metal="w2s_iron", key="iron"):
    w, d, h, lh = DIMS[key]
    box_body(P, wood, w, d, h, 3 if key == "charm" else 4)
    for x in (-w * 0.3, w * 0.3):
        strap_body(P, metal, x, w, d, h, width=0.05 * (w / 1.05) + 0.01)
    L.box(P, metal, (0, 0, 0.02), (w + 0.03, d + 0.03, 0.04), bevel=0.004)
    L.box(P, metal, (0, -d / 2 - 0.004, h - 0.02), (w + 0.01, 0.008, 0.035))
    L.box(P, metal, (0, d / 2 + 0.004, h - 0.02), (w + 0.01, 0.008, 0.035))
    corners(P, metal, w, d, h, size=0.06 * (w / 1.05) + 0.02)
    lock(P, "w2s_brass" if key == "charm" else metal, w, d, h)
    if key != "charm":
        handles(P, metal, w, h)
    barrel_lid(Q, wood, w + 0.02, d + 0.02, lh)
    for x in (-w * 0.3, w * 0.3):
        strap_arch(Q, metal, x, d + 0.02, lh, width=0.05 * (w / 1.05) + 0.01)
    for sx in (-1, 1):
        strap_arch(Q, metal, sx * (w / 2 + 0.004), d + 0.02, lh, width=0.03, studs=False)
    L.box(Q, "w2s_brass" if key == "charm" else metal, (0, -d - 0.03, -0.02), (0.05, 0.014, 0.11), bevel=0.004)     # the hasp


def tier_reliquary(P, Q):
    w, d, h, lh = DIMS["reliquary"]
    st = "w2s_hewn"
    L.box(P, st, (0, 0, h / 2), (w, d, h), bevel=0.02)
    L.box(P, st, (0, 0, 0.04), (w + 0.08, d + 0.08, 0.08), bevel=0.015)
    L.box(P, st, (0, 0, h - 0.03), (w + 0.04, d + 0.04, 0.06), bevel=0.012)
    # carved panels: sunk frames on the front and back, bone inlay rosettes in them
    for sy in (-1, 1):
        for x in (-w * 0.26, w * 0.26):
            for (a, b) in (((x - 0.2, sy * (d / 2 + 0.006), 0.15), (x + 0.2, sy * (d / 2 + 0.006), 0.15)),
                           ((x - 0.2, sy * (d / 2 + 0.006), 0.48), (x + 0.2, sy * (d / 2 + 0.006), 0.48)),
                           ((x - 0.2, sy * (d / 2 + 0.006), 0.15), (x - 0.2, sy * (d / 2 + 0.006), 0.48)),
                           ((x + 0.2, sy * (d / 2 + 0.006), 0.15), (x + 0.2, sy * (d / 2 + 0.006), 0.48))):
                L.beam(P, st, a, b, 0.035, 0.02)
            c = Vector((x, sy * (d / 2 + 0.01), 0.315))
            for k in range(6):
                ang = math.tau * k / 6
                L.box(P, "w2s_bone", c + Vector((math.cos(ang) * 0.06, 0, math.sin(ang) * 0.06)), (0.05, 0.016, 0.022),
                      L.rot(0, 0, -ang), bevel=0.006)
            L.cyl(P, "w2s_bone", c, c + Vector((0, sy * 0.014, 0)), 0.03, 0.026, seg=10)
    # the gabled lid with a skull boss on its front slope and a guttered candle on the ridge
    for s in (-1, 1):
        L.box(Q, st, (0, -d / 2 - 0.02 + s * d * 0.25, lh * 0.5), (w + 0.06, d * 0.56, 0.08), L.rot(0, -s * 0.45, 0), bevel=0.012)
    L.box(Q, st, (0, -d / 2 - 0.02, 0.03), (w + 0.08, d + 0.08, 0.06), bevel=0.01)
    L.box(Q, st, (0, -d / 2 - 0.02, lh + 0.02), (w + 0.04, 0.06, 0.05), bevel=0.01)
    for sx in (-1, 1):
        L.box(Q, st, (sx * (w / 2 + 0.01), -d / 2 - 0.02, lh * 0.22), (0.05, d + 0.04, lh * 0.44), bevel=0.01)       # the end boards under the gable
    skull(Q, "w2s_bone", (0, -d * 0.86, lh * 0.55), 1.1)
    L.cyl(Q, "w2s_wax", (0.32, -d / 2, lh + 0.04), (0.32, -d / 2, lh + 0.1), 0.025, 0.022, seg=8)
    L.cyl(Q, "w2s_wax", (0.32, -d / 2, lh + 0.04), (0.32, -d / 2, lh + 0.05), 0.045, 0.04, seg=9)


def build(tier):
    P, Q = L.Parts(), L.Parts()
    if tier == "wood":
        tier_wood(P, Q)
    elif tier == "iron":
        tier_iron(P, Q)
    elif tier == "reliquary":
        tier_reliquary(P, Q)
    else:
        tier_iron(P, Q, wood="w2s_oak", metal="w2s_brass", key="charm")
    w, d, h, lh = DIMS[tier]
    body = L.finish(P, tier + "Body")
    lid = L.finish(Q, tier + "Lid")
    for o in lid:
        o.location = (0, d / 2 + (0.02 if tier != "reliquary" else 0.0), h)
    return body, lid


def stage_tier():
    """Build a tier in the tiling sets, AO, then bake both parts onto one 1K atlas (w2b_chest_<tier>)."""
    L.reset()
    body, lid = build(TIER)
    L.vertex_ao(body + lid, samples=32, dist=0.25)
    L.preview_materials()
    # the game mesh: body and lid joined into one copy for one UV atlas, split again after the bake
    copies = []
    for o in body + lid:
        c = o.copy()
        c.data = o.data.copy()
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
    nb = sum(len(o.data.polygons) for o in body)
    bpy.ops.object.select_all(action='DESELECT')
    for c in copies:
        c.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.join()
    low = bpy.context.view_layer.objects.active
    low.name = "chest_low"
    low.location = (0, 0, 0)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # the body's faces come first in the join (the active object was a body part)
    while low.data.color_attributes:
        low.data.color_attributes.remove(low.data.color_attributes[0])
    for uv in list(low.data.uv_layers):
        low.data.uv_layers.remove(uv)
    low.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.006)
    bpy.ops.object.mode_set(mode='OBJECT')
    name = "chest_" + TIER
    L.bake_set(low, body + lid, name, size=1024, samples=24, cage=0.012)
    # split body / lid
    w, d, h, lh = DIMS[TIER]
    lo = low.copy()
    lo.data = low.data.copy()
    bpy.context.scene.collection.objects.link(lo)
    for obj, keep_body in ((low, True), (lo, False)):
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.faces.ensure_lookup_table()
        kill = [f for f in bm.faces if (f.index >= nb) == keep_body]
        bmesh.ops.delete(bm, geom=kill, context='FACES')
        bm.to_mesh(obj.data)
        bm.free()
    cap = TIER.capitalize()
    low.name = cap + "Body"
    lo.name = cap + "Lid"
    hinge = Vector((0, d / 2 + (0.02 if TIER != "reliquary" else 0.0), h))
    lo.data.transform(Matrix.Translation(-hinge))
    lo.location = hinge
    for o in body + lid:
        bpy.data.objects.remove(o)
    L.save_blend("chest_" + TIER)


def stage_export():
    L.reset()
    objs = []
    for i, t in enumerate(TIERS):
        path = os.path.join(L.BLEND, "chest_%s.blend" % t)
        with bpy.data.libraries.load(path) as (src, dst):
            dst.objects = [n for n in src.objects if n.endswith("Body") or n.endswith("Lid")]
        for o in dst.objects:
            bpy.context.scene.collection.objects.link(o)
            objs.append(o)
    L.export(objs, os.path.join(L.MODELS, "chests.glb"), "chests", fix=False)
    for o in objs:
        print("PART", o.name, L.tris(o), "tris")
    if REVIEW:
        # a row, the iron chest open, under a warm light and the moon
        xs = {"Wood": -2.4, "Iron": -0.8, "Reliquary": 0.9, "Charm": 2.4}
        for o in objs:
            for k, x in xs.items():
                if o.name.startswith(k):
                    o.location.x += x
                    if o.name == "IronLid" or o.name == "CharmLid":
                        o.rotation_euler.x = -1.95 if o.name == "IronLid" else -1.83
        L.review("chests", REVIEW, [((0.0, -5.6, 1.9), (0, 0, 0.35), 30), ((-0.5, -1.7, 1.2), (-0.8, 0, 0.35), 40),
                                   ((1.3, -1.6, 1.1), (0.9, 0, 0.4), 40), ((-2.1, -1.4, 0.9), (-2.4, 0, 0.3), 40)],
                 size=(1280, 720), samples=64, warm=[((-0.4, -1.4, 1.4), 40.0), ((1.8, -1.2, 1.2), 25.0)], moon=1.0, ground=0.0)


if __name__ == "__main__":
    stage_export() if STAGE == "export" else stage_tier()
