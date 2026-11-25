"""The Thornwarden (Thornwood, the Thorn Henge), AAA (25 Nov): the great stag-beast the Rooted asked to stand.

Built as a creature, not a blob: a deep-chested, tuck-waisted stag frame (lofted anatomical sections: the barrel of the
ribs, the withers, the haunch, a thick maned neck, a long skull) whose hide is BARK, plated and cracked over the muscle
masses (shoulder, triceps, haunch, hamstring), the legs wound in corded roots down to cloven hooves of black root-wood;
bramble hackles of thorns along the spine and over the shoulders, moss in the hollows; a crown of briar antlers,
branching, thorned and hung with red thorn-berries; a tail of braided roots; at its breast the heart-knot of woven roots
with an ember burning inside it (the weak point), and the same ember in its eyes and the cracks of its bark.

Palette (Thornwood: deep green-black, rust bracken, red thorn-berries, ember-red at the henge): bark umber-black with
rust in the cracks, moss emerald, thorns bone-grey to black, berries crimson, the ember red-orange. Body units: 2.75 m
nose to tail tip, 2.04 m to the antler tips (the old model's), facing -Y in Blender.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

PREFIX = "TW"
GLB = "vb_thornwarden.glb"
HEAD_Z = 1.5
PARTS = ["Body", "Antlers", "Thorns", "Roots", "Heart", "Hooves", "Eyes", "Tail", "Berries"]
RATIOS = {"Body": 0.32, "Antlers": 0.3, "Thorns": 0.4, "Roots": 0.3, "Heart": 0.35, "Hooves": 0.5, "Eyes": 1.0, "Tail": 0.35,
          "Berries": 0.5}
ATLAS = {"gear": (list(RATIOS.keys()), 4096)}
SOURCE = {}
BAKE = {"gear": {"cage": 0.012, "ray": 0.05}}
MEASURE = {"heart": ("TW_Heart", "Chest")}

# the skeleton (head, tail) in body units
X_F, X_H = 0.2, 0.19
J = {
    "Root": ((0, 0, 0), (0, 0.15, 0)),
    "Hips": ((0, 0.42, 1.12), (0, 0.08, 1.17)),
    "Spine": ((0, 0.08, 1.17), (0, -0.22, 1.2)),
    "Chest": ((0, -0.22, 1.2), (0, -0.5, 1.26)),
    "Neck0": ((0, -0.5, 1.26), (0, -0.66, 1.43)),
    "Neck1": ((0, -0.66, 1.43), (0, -0.8, 1.57)),
    "Head": ((0, -0.8, 1.57), (0, -1.15, 1.40)),
    "Jaw": ((0, -0.86, 1.47), (0, -1.12, 1.36)),
}
for s, x in (("L", 1), ("R", -1)):
    J[s + "Scapula"] = ((x * 0.13, -0.36, 1.24), (x * X_F, -0.52, 0.94))
    J[s + "FUpper"] = ((x * X_F, -0.52, 0.94), (x * X_F, -0.40, 0.66))
    J[s + "FLower"] = ((x * X_F, -0.40, 0.66), (x * X_F, -0.42, 0.37))
    J[s + "FCannon"] = ((x * X_F, -0.42, 0.37), (x * X_F, -0.43, 0.11))
    J[s + "FHoof"] = ((x * X_F, -0.43, 0.11), (x * X_F, -0.5, 0.0))
    J[s + "HThigh"] = ((x * X_H, 0.46, 1.02), (x * (X_H + 0.01), 0.30, 0.70))
    J[s + "HShin"] = ((x * (X_H + 0.01), 0.30, 0.70), (x * X_H, 0.56, 0.42))
    J[s + "HCannon"] = ((x * X_H, 0.56, 0.42), (x * X_H, 0.52, 0.11))
    J[s + "HHoof"] = ((x * X_H, 0.52, 0.11), (x * X_H, 0.45, 0.0))


def mats(B):
    M = {}
    M["bark"] = B.src_mat("TW_bark", (0.035, 0.026, 0.02), (0.15, 0.10, 0.065), nscale=5, rough=(0.7, 0.95), cc0="Bark012",
                          cc0_scale=4.0, cc0_detail=0.8, bump=1.0, bump_dist=0.006, grime=(0.05, 0.25),
                          wear=(0.30, 0.17, 0.08), wear_amt=0.5, emit=((1.0, 0.24, 0.04), 1.0), emit_mask=("crack", 6.0, 0.035),
                          fine=0.2)
    M["moss"] = B.src_mat("TW_moss", (0.012, 0.05, 0.02), (0.07, 0.2, 0.06), nscale=12, rough=(0.8, 1.0), cc0="Moss002",
                          cc0_scale=6.0, cc0_detail=0.7, bump=0.8, grime=(0.04, 0.4))
    M["root"] = B.src_mat("TW_root", (0.05, 0.034, 0.024), (0.2, 0.13, 0.08), nscale=14, rough=(0.65, 0.9), cc0="Bark012",
                          cc0_scale=10.0, cc0_detail=0.6, bump=0.7, grime=(0.03, 0.3), wear=(0.32, 0.22, 0.14), wear_amt=0.5)
    M["thorn"] = B.src_mat("TW_thorn", (0.03, 0.025, 0.022), (0.32, 0.27, 0.22), nscale=20, rough=(0.35, 0.6), grime=(0.02, 0.4),
                           wear=(0.55, 0.48, 0.4), wear_amt=0.7)
    M["antler"] = B.src_mat("TW_antler", (0.06, 0.045, 0.035), (0.32, 0.24, 0.17), nscale=10, rough=(0.5, 0.8), cc0="Bark012",
                            cc0_scale=12.0, cc0_detail=0.5, bump=0.5, grime=(0.03, 0.3), wear=(0.6, 0.52, 0.4), wear_amt=0.8)
    M["hoof"] = B.src_mat("TW_hoof", (0.015, 0.012, 0.012), (0.07, 0.055, 0.05), nscale=16, rough=(0.3, 0.6), grime=(0.02, 0.5),
                          wear=(0.2, 0.16, 0.13))
    M["berry"] = B.src_mat("TW_berry", (0.25, 0.01, 0.015), (0.6, 0.04, 0.03), nscale=30, rough=(0.15, 0.3), grime=None,
                           emit=((0.5, 0.03, 0.01), 0.3), sss=0.2)
    M["ember"] = B.src_mat("TW_ember", (0.3, 0.05, 0.01), (0.7, 0.16, 0.03), nscale=8, rough=(0.3, 0.5), grime=None,
                           emit=((1.0, 0.3, 0.05), 1.0))
    M["heart"] = B.src_mat("TW_heart", (0.06, 0.03, 0.02), (0.22, 0.12, 0.06), nscale=14, rough=(0.6, 0.85), cc0="Bark012",
                           cc0_scale=12.0, cc0_detail=0.6, bump=0.8, grime=(0.02, 0.2), emit=((1.0, 0.3, 0.05), 1.0),
                           emit_mask=("attr", "glow"))
    return M


# ------------------------------------------------------------------------------------------------------- the frame
def _loft(bm, spine_pts, sections, segs=24):
    """A closed loft: spine_pts (Vectors) with sections [(half width, half height, dz)] per point; capped both ends."""
    rings = []
    n = len(spine_pts)
    for i, p in enumerate(spine_pts):
        hw, hh, dz = sections[i]
        d = (spine_pts[min(i + 1, n - 1)] - spine_pts[max(i - 1, 0)]).normalized()
        up = d.cross(Vector((1, 0, 0))).normalized()        # the section's up (+Z for a spine running forward, -Y)
        side = up.cross(d).normalized()                     # its +X
        ring = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            # a flatter top, a fuller belly: superellipse
            ca, sa = math.cos(a), math.sin(a)
            ex = 2.0 / 2.4
            x = math.copysign(abs(ca) ** ex, ca) * hw
            z = math.copysign(abs(sa) ** ex, sa) * hh
            ring.append(bm.verts.new(p + side * x + up * (z + dz)))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(segs):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]))
    for ring, rev in ((rings[0], True), (rings[-1], False)):
        c = bm.verts.new(sum((v.co for v in ring), Vector()) / len(ring))
        for k in range(segs):
            a, b = ring[k], ring[(k + 1) % segs]
            bm.faces.new((c, b, a) if rev else (c, a, b))


def _limb(bm, pts, radii, segs=16):
    B = __import__("aaa.boss_lib", fromlist=["tube"])
    B.tube(bm, pts, radii, segs=segs)


def _bez(a, b, c, n):
    return [(1 - t) ** 2 * a + 2 * (1 - t) * t * b + t * t * c for t in [i / (n - 1) for i in range(n)]]


def build_body(ctx):
    """The frame lofted from anatomical sections, unioned by a voxel remesh, smoothed, then the muscle masses."""
    B = ctx.B
    V = Vector
    bm = bmesh.new()
    # the trunk: rump to brisket. (y, z of the spine line), (half width, half height, centre offset down)
    trunk = [(0.66, 1.07, 0.11, 0.12, -0.02), (0.58, 1.10, 0.19, 0.2, -0.05), (0.44, 1.12, 0.25, 0.26, -0.1),
             (0.28, 1.13, 0.24, 0.25, -0.12), (0.12, 1.15, 0.195, 0.22, -0.11), (-0.04, 1.17, 0.23, 0.29, -0.16),
             (-0.2, 1.2, 0.27, 0.36, -0.2), (-0.36, 1.23, 0.27, 0.38, -0.22), (-0.5, 1.24, 0.23, 0.36, -0.24),
             (-0.6, 1.2, 0.16, 0.28, -0.25), (-0.65, 1.16, 0.08, 0.16, -0.27)]
    _loft(bm, [V((0, y, z)) for y, z, *_ in trunk], [(w, h, -dz * 0 + dz) for _, _, w, h, dz in trunk], segs=32)
    # the neck: up and forward from the withers, deep at its base
    neck = _bez(V((0, -0.45, 1.18)), V((0, -0.66, 1.36)), V((0, -0.82, 1.56)), 7)
    nsec = [(0.16, 0.24, 0.0), (0.15, 0.21, 0.0), (0.135, 0.17, 0.0), (0.12, 0.14, 0.0), (0.105, 0.12, 0.0), (0.095, 0.11, 0.0),
            (0.09, 0.1, 0.0)]
    _loft(bm, neck, nsec, segs=24)
    # the head: a long stag skull, the cranium broad, the muzzle narrowing to a dark nose
    head = [V((0, -0.76, 1.6)), V((0, -0.84, 1.58)), V((0, -0.92, 1.535)), V((0, -1.0, 1.49)), V((0, -1.08, 1.44)),
            V((0, -1.14, 1.405)), V((0, -1.17, 1.39))]
    hsec = [(0.085, 0.09, 0.0), (0.098, 0.095, -0.01), (0.085, 0.085, -0.015), (0.062, 0.07, -0.02), (0.05, 0.058, -0.02),
            (0.044, 0.05, -0.02), (0.03, 0.035, -0.02)]
    _loft(bm, head, hsec, segs=24)
    # ears: leaves of bark laid back
    for x in (1, -1):
        _limb(bm, [V((x * 0.07, -0.82, 1.65)), V((x * 0.14, -0.76, 1.7)), V((x * 0.2, -0.72, 1.72))], [0.03, 0.028, 0.006], segs=10)
    # legs: anatomical radii down each chain
    for s, x in (("L", 1), ("R", -1)):
        sc0, sc1 = V(J[s + "Scapula"][0]), V(J[s + "Scapula"][1])
        _limb(bm, [sc0 + V((-x * 0.03, 0, 0)), sc0.lerp(sc1, 0.5), sc1], [0.09, 0.13, 0.11], segs=18)
        up0, up1 = V(J[s + "FUpper"][0]), V(J[s + "FUpper"][1])
        _limb(bm, [up0, up0.lerp(up1, 0.5) + V((0, 0.03, 0)), up1], [0.11, 0.095, 0.072], segs=18)
        lo1 = V(J[s + "FLower"][1])
        _limb(bm, [up1, up1.lerp(lo1, 0.3), up1.lerp(lo1, 0.75), lo1], [0.07, 0.062, 0.044, 0.04], segs=16)
        ca1 = V(J[s + "FCannon"][1])
        _limb(bm, [lo1, lo1.lerp(ca1, 0.5), ca1], [0.042, 0.03, 0.036], segs=14)
        th0, th1 = V(J[s + "HThigh"][0]), V(J[s + "HThigh"][1])
        _limb(bm, [th0 + V((0, 0.04, 0.05)), th0.lerp(th1, 0.35) + V((0, 0.05, 0)), th0.lerp(th1, 0.75), th1],
              [0.15, 0.155, 0.12, 0.08], segs=20)
        sh1 = V(J[s + "HShin"][1])
        _limb(bm, [th1, th1.lerp(sh1, 0.35) + V((0, 0.03, 0)), th1.lerp(sh1, 0.8), sh1], [0.08, 0.075, 0.05, 0.042], segs=16)
        hc1 = V(J[s + "HCannon"][1])
        _limb(bm, [sh1 + V((0, 0.025, 0)), sh1.lerp(hc1, 0.5), hc1], [0.04, 0.03, 0.036], segs=14)
    lump = B.obj(ctx.P + "_Lofts", bm)
    rm = lump.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = 0.011
    rm.adaptivity = 0.0
    ctx.K._apply_mod(lump, rm)
    sm = lump.modifiers.new("smooth", "CORRECTIVE_SMOOTH")
    sm.factor = 0.8
    sm.iterations = 12
    sm.smooth_type = "LENGTH_WEIGHTED"
    sm.use_only_smooth = True
    ctx.K._apply_mod(lump, sm)
    lump.name = lump.data.name = ctx.P + "_Base"
    # the muscle masses and the bony landmarks, as displacement on the base
    musc = []
    for s, x in (("L", 1), ("R", -1)):
        musc += [((x * 0.22, -0.42, 1.0), 0.13, 0.02),      # shoulder (deltoid/supraspinatus)
                 ((x * 0.23, -0.34, 0.78), 0.08, 0.018),    # triceps
                 ((x * 0.2, -0.45, 0.58), 0.05, 0.01),       # forearm extensors
                 ((x * 0.25, 0.42, 1.0), 0.16, 0.022),       # haunch (gluteals)
                 ((x * 0.22, 0.56, 0.8), 0.1, 0.018),        # hamstring
                 ((x * 0.22, 0.32, 0.74), 0.07, 0.012),      # stifle
                 ((x * 0.25, -0.1, 1.05), 0.2, 0.008),       # ribs' swell
                 ((x * 0.1, -0.7, 1.33), 0.1, 0.014)]        # neck muscle
    def fn(P, N):
        D = np.zeros(len(P))
        for c, r, a in musc:
            D += a * B.g(np.linalg.norm(P - np.array(c), axis=1), r)
        # a spine ridge and the withers
        D += 0.012 * B.g(np.abs(P[:, 0]), 0.03) * B.g(P[:, 2] - 1.3, 0.12) * (P[:, 1] < 0.6)
        # tendons down the cannons (sharp)
        for lx in (X_F, -X_F, X_H, -X_H):
            near = B.g(P[:, 0] - lx, 0.05) * (P[:, 2] < 0.38)
            D += 0.004 * near * B.g((P[:, 1] - (-0.40 if abs(lx - X_F) < 1e-3 or abs(lx + X_F) < 1e-3 else 0.58)), 0.012)
        return D
    B.displace(lump, fn)
    mm = mats(B)
    B.wear_mat(lump, mm["bark"])
    bpy.data.scenes[0]["aaa_kind"] = "quad"


def stage_high(ctx):
    """The high: the base subdivided once and given its hide: bark plates (Voronoi cells raised, the cracks between them
    deep, so the emission's ember cracks line up with real grooves), cord-like grain down the legs, mossy hollows."""
    B = ctx.B
    base = bpy.data.objects[ctx.P + "_Base"]
    hi = base.copy()
    hi.data = base.data.copy()
    hi.name = hi.data.name = ctx.P + "_Body"
    bpy.context.scene.collection.objects.link(hi)
    B.subdivide(hi, 1)
    P = B.verts(hi)
    hi.data.update()
    N = B.normals(hi)
    D = np.zeros(len(P))
    for i in range(len(P)):
        p = Vector(P[i])
        plate = noise.voronoi(p * 9.0, distance_metric="DISTANCE", exponent=2.5)
        f1, f2 = plate[0][0], plate[0][1]
        edge = f2 - f1
        leg = P[i][2] < 0.75
        grain = noise.noise(Vector((p.x * 90.0, p.y * 90.0, p.z * 6.0)))
        D[i] = (0.006 * min(edge / 0.12, 1.0) ** 0.5 - 0.004 * (edge < 0.025) + 0.0012 * noise.noise(p * 60.0)
                + (0.0025 * grain if leg else 0.0))
    hi.data.vertices.foreach_set("co", (P + N * D[:, None]).ravel())
    hi.data.update()
    # moss where the hide faces up and is sheltered: a mask as a second material slot by faces
    mm = mats(B)
    hi.data.materials.clear()
    hi.data.materials.append(mm["bark"])
    hi.data.materials.append(mm["moss"])
    for poly in hi.data.polygons:
        c = poly.center
        up = poly.normal.z
        m = noise.noise(c * 4.0) + 0.6 * up - (0.4 if c.z < 0.8 else 0.0)
        poly.material_index = 1 if (m > 0.75 and c.z > 0.9) else 0


def stage_parts(ctx):
    B, P = ctx.B, ctx.P
    M = mats(B)
    V = Vector
    rng = np.random.default_rng(23)
    body = bpy.data.objects[P + "_Body"]
    from mathutils.bvhtree import BVHTree
    deps = bpy.context.evaluated_depsgraph_get()
    tbm = bmesh.new()
    tbm.from_mesh(body.data)
    tree = BVHTree.FromBMesh(tbm)
    tbm.free()

    def onto(p, d):
        """The hide where a ray from p along d meets it, or None (25 Nov: a ray 0.8 m long missed the back from 0.7 m
        above it, and the miss left the part where the ray began: a row of hackles floating over the spine, roots hanging
        under the belly in the air)."""
        hit = tree.ray_cast(p - d * 1.0, d, 2.5)
        return (hit[0], hit[1]) if hit[0] is not None else (None, None)

    def near(p):
        """The nearest hide to p (p on a limb's axis: its own surface, never the next leg's, as a ray from outside met)."""
        loc, nrm, _, _ = tree.find_nearest(p)
        return loc, nrm
    # --- the briar antlers: two main beams sweeping up, back and out from the skull, branching thrice, thorned
    ant = bmesh.new()
    thorns_on = []

    def branch(p0, d0, ln, r0, depth, side):
        pts, rr = [], []
        n = 10
        d = d0.normalized()
        p = p0.copy()
        for i in range(n):
            t = i / (n - 1)
            pts.append(p.copy())
            rr.append(r0 * (1 - 0.82 * t) + 0.0012)
            bend = V((side * 0.08, 0.05, 0.12)) * (1 if depth == 0 else 0.6)
            d = (d + bend * 0.35 + V((noise.noise(p * 7.0), noise.noise(p * 7.0 + V((3, 0, 0))), 0)) * 0.15).normalized()
            p = p + d * (ln / (n - 1))
        B.tube(ant, pts, rr, segs=10 if depth < 2 else 6)
        for i in range(2, n - 1):
            if rng.random() < 0.55:
                thorns_on.append((pts[i], (pts[i + 1] - pts[i - 1]).normalized(), rr[i]))
        if depth < 3:
            for k in range(3 if depth == 0 else 2):
                i = int((n - 1) * (0.32 + 0.22 * k + 0.05 * rng.random()))
                dd = (d0 + V((side * (0.4 + 0.3 * rng.random()), -0.3 + 0.6 * rng.random(), 0.5))).normalized()
                branch(pts[i], dd, ln * (0.55 - 0.08 * depth), rr[i] * 0.8, depth + 1, side)
    for x in (1, -1):
        base = V((x * 0.055, -0.83, 1.66))
        branch(base, V((x * 0.55, 0.35, 1.0)), 0.48, 0.03, 0, x)
        # the burr: a knotted ring where the beam leaves the skull
        B.tube(ant, [base + V((0, 0, -0.02)), base + V((0, 0, 0.02))], [0.045, 0.04], segs=10)
    ao = B.obj(P + "_Antlers", ant)
    B.subdivide(ao, 1)
    B.chip(ao, 0.002, 40.0, seed=1.0)
    B.wear_mat(ao, M["antler"])
    # --- thorns: on the antlers, hackles down the spine and over the shoulders, thorned roots on the legs
    th = bmesh.new()

    def thorn(p, n, ln, r):
        side = n.cross(V((0, 0, 1)))
        if side.length < 1e-3:
            side = n.cross(V((1, 0, 0)))
        bendv = (side.normalized() * (rng.random() - 0.5) * 0.4 + V((0, 0.4, 0.1))).normalized()
        pts = [p - n * r * 0.3, p + n * ln * 0.45 + bendv * ln * 0.12, p + n * ln + bendv * ln * 0.38]
        B.tube(th, pts, [r, r * 0.45, r * 0.03], segs=7)
    for p, d, r in thorns_on:
        side = d.cross(V((0, 0, 1))).normalized()
        if side.length < 1e-3:
            continue
        n_ = (side * (1 if rng.random() < 0.5 else -1) + V((0, 0, 0.3))).normalized()
        thorn(p, n_, 0.03 + 0.03 * rng.random(), r * 0.6 + 0.003)
    # hackles: rows of long thorns along the spine (biggest at the withers) and fanned over the shoulders
    for i in range(46):
        t = i / 45
        y = 0.62 - 1.38 * t
        z = 1.42 if y > -0.5 else 1.42 + (-0.5 - y) * 0.9
        for xo in (-1, 0, 1):
            if xo and rng.random() < 0.4:
                continue
            q, nq = onto(V((xo * 0.07, y, z + 0.3)), V((-xo * 0.3, 0, -1)).normalized())
            if q is None:
                continue
            wither = math.exp(-((y + 0.38) / 0.25) ** 2)
            ln = (0.05 + 0.13 * wither + 0.04 * rng.random()) * (0.75 if xo else 1.0)
            thorn(q, (nq + V((0, 0.55, 0))).normalized(), ln, 0.012 + 0.01 * wither)
    for s in (1, -1):
        for k in range(26):
            a = rng.random() * 2 * math.pi
            c = V((s * 0.22, -0.4, 1.05)) + V((0, math.cos(a), math.sin(a))) * 0.14 * rng.random()
            q, nq = onto(c + V((s * 0.4, 0, 0)), V((-s, 0, 0)))
            if q is None:
                continue
            thorn(q, (nq + V((0, 0.4, 0.3))).normalized(), 0.04 + 0.05 * rng.random(), 0.009)
    tho = B.obj(P + "_Thorns", th)
    B.wear_mat(tho, M["thorn"])
    # --- roots: corded roots wound down each leg and dangling from the belly, a few breaking the hide at the haunch
    rt = bmesh.new()
    for s, x in (("L", 1), ("R", -1)):
        for leg in ("F", "H"):
            chain = (["Scapula", "FUpper", "FLower", "FCannon"] if leg == "F" else ["HThigh", "HShin", "HCannon"])
            path = [V(J[s + chain[0]][0])] + [V(J[s + b][1]) for b in chain]
            for strand in range(5):
                pts, rr = [], []
                ph = strand * 2 * math.pi / 5 + rng.random()
                n = 40
                for i in range(n):
                    t = i / (n - 1)
                    seg = min(int(t * (len(path) - 1)), len(path) - 2)
                    u = t * (len(path) - 1) - seg
                    c = path[seg].lerp(path[seg + 1], u)
                    d = (path[seg + 1] - path[seg]).normalized()
                    side = d.cross(V((0, 0, 1)))
                    side = side.normalized() if side.length > 1e-3 else V((1, 0, 0))
                    up = side.cross(d).normalized()
                    ang = ph + t * 2 * math.pi * 1.6
                    # the hide nearest a point just off the bone's axis toward this strand's side: its own leg
                    q, nq = near(c + (side * math.cos(ang) + up * math.sin(ang)) * 0.015)
                    pts.append(q + nq * 0.008)
                    rr.append((0.011 - 0.005 * t) * (1 + 0.25 * noise.noise(q * 30.0)))
                B.tube(rt, pts, rr, segs=7)
    for k in range(14):                 # the belly's hanging roots (the tail's kin): short, gnarled, tips curling
        x = (rng.random() - 0.5) * 0.3
        y = -0.3 + 0.7 * rng.random()
        q, nq = onto(V((x, y, 0.3)), V((0, 0, 1)))
        if q is None:
            continue
        ln = 0.08 + 0.14 * rng.random()
        pts = [q + V((0, 0, 0.01)), q - V((0, 0, ln * 0.5)) + V((0.02, 0.02, 0)), q - V((0, 0, ln)) + V((0.0, 0.05, 0.02))]
        B.tube(rt, pts, [0.012, 0.007, 0.002], segs=6)
    ro = B.obj(P + "_Roots", rt)
    B.wear_mat(ro, M["root"])
    # --- cloven hooves of black root-wood
    hf = bmesh.new()
    for s, x in (("L", 1), ("R", -1)):
        for leg in ("F", "H"):
            tip = V(J[s + leg + "Hoof"][1])
            top = V(J[s + leg + "Hoof"][0])
            for cl in (-1, 1):
                o = V((cl * 0.022, 0, 0))
                pts = [top + o * 0.5 + V((0, 0, -0.01)), top.lerp(tip, 0.5) + o + V((0, 0, -0.01)), tip + o * 0.8 + V((0, -0.015, 0.012))]
                B.tube(hf, pts, [0.03, 0.026, 0.006], segs=10, prof=lambda k, n: 1.0 - 0.3 * max(0.0, math.cos(2 * math.pi * k / n)))
    ho = B.obj(P + "_Hooves", hf)
    B.subdivide(ho, 1)
    B.wear_mat(ho, M["hoof"])
    # --- the heart-knot: a ball of woven roots at the brisket, an ember burning through the weave
    hk = bmesh.new()
    hc = V((0, -0.66, 0.98))
    for k in range(16):
        a0 = rng.random() * 2 * math.pi
        tilt = rng.random() * math.pi
        ax = V((math.cos(tilt), 0.4 * math.sin(tilt), math.sin(tilt))).normalized()
        perp = ax.cross(V((0, 1, 0)) if abs(ax.y) < 0.9 else V((1, 0, 0))).normalized()
        perp2 = ax.cross(perp)
        pts = [hc + (perp * math.cos(a0 + t) + perp2 * math.sin(a0 + t)) * 0.085 * (1 + 0.15 * math.sin(3 * t)) for t in
               np.linspace(0, 2 * math.pi * 0.85, 24)]
        B.tube(hk, pts, [0.012] * 24, segs=7)
    core = bmesh.ops.create_icosphere(hk, subdivisions=3, radius=0.07)
    bmesh.ops.translate(hk, verts=core["verts"], vec=hc)
    hko = B.obj(P + "_Heart", hk)
    Hp = B.verts(hko)
    B.attr(hko, "glow", np.clip(1.0 - (np.linalg.norm(Hp - np.array(hc), axis=1) - 0.06) / 0.03, 0.0, 1.0))
    B.wear_mat(hko, M["heart"])
    # --- eyes: embers set in the skull
    ey = bmesh.new()
    for x in (1, -1):
        e = bmesh.ops.create_uvsphere(ey, u_segments=14, v_segments=10, radius=0.022)
        bmesh.ops.translate(ey, verts=e["verts"], vec=V((x * 0.083, -0.93, 1.585)))
    eo = B.obj(P + "_Eyes", ey)
    B.wear_mat(eo, M["ember"])
    # --- the tail: braided roots from the rump, hanging (Cloth_tail chain)
    tl = bmesh.new()
    t0, t1, t2 = V((0, 0.66, 1.1)), V((0, 0.95, 0.98)), V((0, 1.5, 0.55))
    spine = _bez(t0, t1, t2, 30)
    for strand in range(4):
        pts, rr = [], []
        for i, c in enumerate(spine):
            t = i / 29
            d = (spine[min(i + 1, 29)] - spine[max(i - 1, 0)]).normalized()
            side = d.cross(V((1, 0, 0))).normalized()
            up = d.cross(side).normalized()
            a = strand * math.pi / 2 + t * 2 * math.pi * 3
            pts.append(c + (side * math.cos(a) + up * math.sin(a)) * 0.03 * (1 - 0.6 * t))
            rr.append(0.028 * (1 - 0.75 * t) + 0.003)
        B.tube(tl, pts, rr, segs=8)
    for k in range(9):                                   # thorns on the tail
        i = 4 + 3 * k
        c = spine[i]
        a = rng.random() * 2 * math.pi
        n_ = V((math.cos(a), 0.3, math.sin(a))).normalized()
        B.tube(tl, [c, c + n_ * 0.04, c + n_ * 0.07 + V((0, 0.03, 0))], [0.008, 0.004, 0.0004], segs=6)
    tlo = B.obj(P + "_Tail", tl)
    B.wear_mat(tlo, M["root"])
    tlo["spine"] = [list(t0), list(t1), list(t2)]
    # --- thorn-berries: clusters on the antler forks
    be = bmesh.new()
    for p, d, r in thorns_on[::3]:
        for k in range(3):
            o = V((rng.random() - 0.5, rng.random() - 0.5, rng.random() - 0.5)) * 0.025
            s_ = bmesh.ops.create_uvsphere(be, u_segments=8, v_segments=6, radius=0.009 + 0.004 * rng.random())
            bmesh.ops.translate(be, verts=s_["verts"], vec=p + o)
    bo = B.obj(P + "_Berries", be)
    B.wear_mat(bo, M["berry"])
    for nm in ("Antlers", "Thorns", "Roots", "Hooves", "Heart", "Tail", "Berries", "Eyes"):
        for poly in bpy.data.objects[P + "_" + nm].data.polygons:
            poly.use_smooth = True


# --------------------------------------------------------------------------------------------------------- the rig
def stage_rig(ctx):
    from aaa import quad_rig as Q
    arm = Q.build({k: (Vector(h), Vector(t)) for k, (h, t) in J.items()})
    B = ctx.B
    tl = bpy.data.objects[ctx.P + "_Tail"]
    t0, t1, t2 = [Vector(x) for x in tl["spine"]]
    pts = _bez(t0, t1, t2, 5)
    bones = [("Cloth_tail_0_%d" % i, "Hips" if i == 0 else "Cloth_tail_0_%d" % (i - 1), pts[i], pts[i + 1]) for i in range(4)]
    # the arm object is "UmbralQuad": boss_lib.add_bones wants "UmbralHumanoid"; add here
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for nm, par, h, t in bones:
        e = eb.new(nm)
        e.head, e.tail = h, t
        e.parent = eb[par]
    bpy.ops.object.mode_set(mode="OBJECT")


def stage_game(ctx):
    """Game copies (decimated), skinned on G_ (heat weights for the body, the rest by nearest bone or chain), one atlas."""
    B, K, P = ctx.B, ctx.K, ctx.P
    arm = bpy.data.objects["UmbralQuad"]
    coll = bpy.data.collections.get(P + "_Game") or bpy.data.collections.new(P + "_Game")
    if coll.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(coll)
    for o in list(coll.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    src = {"Body": P + "_Base"}
    for part in RATIOS:                       # UVs on the built parts, before decimation (see aaa_boss.stage_game)
        B.unwrap(bpy.data.objects[src.get(part, P + "_" + part)])
    for part, ratio in RATIOS.items():
        s = bpy.data.objects[src.get(part, P + "_" + part)]
        g = s.copy()
        g.data = s.data.copy()
        g.name = g.data.name = "G_" + part
        coll.objects.link(g)
        for m in list(g.modifiers):
            g.modifiers.remove(m)
        if ratio < 0.999:
            dec = g.modifiers.new("dec", "DECIMATE")
            dec.ratio = ratio
            dec.use_collapse_triangulate = True
            K._apply_mod(g, dec)
        g.data.materials.clear()
    # skin: the body by heat
    gb = bpy.data.objects["G_Body"]
    for x in bpy.context.selected_objects:
        x.select_set(False)
    gb.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    # rigid and chained parts: by the body's weights (roots, thorns, hooves, heart), the head (antlers, berries, eyes)
    for nm in ("Roots", "Thorns", "Hooves", "Heart"):
        B.transfer_from(bpy.data.objects["G_" + nm], gb, arm) if hasattr(B, "transfer_from") else _transfer(B, K, bpy.data.objects["G_" + nm], gb, arm)
    for nm in ("Antlers", "Berries", "Eyes"):
        _rigid(bpy.data.objects["G_" + nm], "Head", arm)
    _chain(B, bpy.data.objects["G_Tail"], arm, ["Cloth_tail_0_%d" % i for i in range(4)])
    for nm in RATIOS:
        B.normalize_weights(bpy.data.objects["G_" + nm])
    B.pack_uv([bpy.data.objects["G_" + p] for p in RATIOS])
    tot = {p: B.tris(bpy.data.objects["G_" + p]) for p in RATIOS}
    print("AAA_BOSS game tris", tot, "total", sum(tot.values()))


def _transfer(B, K, o, src, arm):
    o.vertex_groups.clear()
    for gp in src.vertex_groups:
        o.vertex_groups.new(name=gp.name)
    dt = o.modifiers.new("wt", "DATA_TRANSFER")
    dt.object = src
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    K._apply_mod(o, dt)
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


def _rigid(o, bone, arm):
    o.vertex_groups.clear()
    gp = o.vertex_groups.new(name=bone)
    gp.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


def _chain(B, o, arm, names):
    P_ = B.verts(o)
    o.vertex_groups.clear()
    segs = [(n, np.array(arm.data.bones[n].head_local), np.array(arm.data.bones[n].tail_local)) for n in names]
    W = np.zeros((len(P_), len(segs)))
    for k, (n, h, t) in enumerate(segs):
        d, _ = B.seg(P_, h, t)
        W[:, k] = 1.0 / np.maximum(d, 0.01) ** 3
    W /= W.sum(axis=1, keepdims=True)
    for k, (n, _, _) in enumerate(segs):
        gp = o.vertex_groups.new(name=n)
        for vi in np.nonzero(W[:, k] > 0.02)[0]:
            gp.add([int(vi)], float(W[vi, k]), "REPLACE")
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


# --------------------------------------------------------------------------------------------------------- clips
def clips(ctx, rig):
    from aaa import quad_rig as Q
    L = ctx.L
    P, add, sc = Q.pose, L.add, L.scale
    b = P(hips=(0, 0, -0.02), Neck0=(-4, 0, 0), Head=(6, 0, 0), FL=(0, 0, 0, 0, 0), FR=(0, 0, 0, 0, 0))

    def d(**kw):
        return add(b, P(**kw))
    lag = {"Head": 4.0, "Neck1": 5.0, "Jaw": 6.0}

    def breathe(t, f):
        w = 2 * math.pi * t / 3.2
        f["Chest.p"] = f.get("Chest.p", 0.0) - 0.8 * math.sin(w)
        f["hips.u"] = f.get("hips.u", 0.0) + 0.004 * math.sin(w)
        f["Neck0.p"] = f.get("Neck0.p", 0.0) + 0.6 * math.sin(w + 0.5)
    idle = Q.Clip("idle", 6.4, [(0.0, b), (1.4, d(Neck0=(-8, 0, 4), Head=(10, 0, 8), Jaw=(3, 0, 0))),
                                (2.6, d(Neck0=(10, 0, -2), Neck1=(8, 0, 0), Head=(14, 0, -6))),
                                (3.8, d(hips=(0.01, 0, -0.02), Head=(4, 4, -2))),
                                (5.0, d(Neck0=(-10, 0, -10), Head=(4, 0, -16))), ],
                  loop=True, post=breathe, lag=lag, meta={"loop": True})
    # (25 Nov) strides the legs reach: at 1.2 m and 2.2 m a hoof was out of reach by 0.19-0.2 m, a straight leg dragging it
    walk = Q.loco("walk", add(b, P(hips=(0, 0, -0.05))), dict(T=1.1, L=0.85, duty=0.66, lift_f=0.12, lift_h=0.1, fold_c=55.0, fold_h=40.0,
                                   ph={"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}, bob=0.012, sway=0.02, roll=2.0, yaw=3.0,
                                   flex=1.2, nod=3.0))
    run = Q.loco("run", d(hips=(0, 0, -0.08), Neck0=(6, 0, 0), Head=(-4, 0, 0)),
                 dict(T=0.66, L=1.5, duty=0.36, lift_f=0.22, lift_h=0.18, fold_c=80.0, fold_h=60.0,
                      ph={"HL": 0.0, "HR": 0.1, "FL": 0.5, "FR": 0.6}, bob=0.04, sway=0.01, roll=1.5, yaw=2.0,
                      flex=7.0, flex_n=1, flex_ph=0.3, nod=6.0))
    crouch = d(hips=(0, 0.06, -0.12), Spine=(4, 0, 0), Neck0=(14, 0, 0), Neck1=(10, 0, 0), Head=(16, 0, 0),
               FL=(0, 0.06, 0, 0, 0), FR=(0, 0.06, 0, 0, 0), HL=(0, -0.04, 0, 0, 0), HR=(0, -0.04, 0, 0, 0))
    coil = d(hips=(0, 0.1, -0.16), Hips=(-4, 0, 0), Spine=(6, 0, 0), Neck0=(20, 0, 0), Neck1=(14, 0, 0), Head=(22, 0, 0), Jaw=(14, 0, 0))
    windup = Q.Clip("windup", 0.7, [(0.0, b), (0.35, crouch), (0.7, coil, "in")], lag=lag, meta={"loop": False})

    def hold_post(t, f):
        w = 2 * math.pi * t
        f["Jaw.p"] = f.get("Jaw.p", 0.0) + 4 * math.sin(w * 3)
        f["Head.t"] = f.get("Head.t", 0.0) + 3 * math.sin(w)
        f["hips.u"] = f.get("hips.u", 0.0) + 0.006 * math.sin(w * 2)
    hold = Q.Clip("windup_hold", 1.0, [(0.0, coil)], loop=True, post=hold_post, meta={"loop": True})
    lunge = d(hips=(0, -0.12, -0.08), Hips=(4, 0, 0), Spine=(-6, 0, 0), Neck0=(-10, 0, 0), Neck1=(-6, 0, 0), Head=(30, 0, 0),
              Jaw=(4, 0, 0), FL=(0, 0.1, 0, 0, 0), FR=(0, 0.1, 0, 0, 0))
    gore = add(lunge, P(Head=(14, 0, 0), Neck0=(6, 0, 0)))
    # (25 Nov) the lunge over 0.14 s, not 0.1: the head started at 8 200 m/s³
    strike = Q.Clip("strike", 1.1, [(0.0, coil), (0.14, lunge, "in"), (0.22, gore, "in"), (0.6, d(Neck0=(8, 0, 0))), (1.1, b)],
                    lag=lag, meta={"loop": False, "contact": 0.22})
    fly = d(hips=(0, 0, 0.0), Spine=(-8, 0, 0), Neck0=(-14, 0, 0), Head=(10, 0, 0),
            FL=(0, 0.18, 0.28, 70, 40), FR=(0, 0.12, 0.26, 70, 40), HL=(0, -0.28, 0.22, -40, 30), HR=(0, -0.24, 0.2, -40, 30))
    air = Q.Clip("air", 1.0, [(0.0, fly), (0.5, add(fly, P(Neck0=(-4, 0, 0), Head=(14, 0, 0)))), (1.0, fly)], loop=True,
                 lag=lag, meta={"loop": True})
    land_p = d(hips=(0, 0.04, -0.22), Spine=(8, 0, 0), Neck0=(18, 0, 0), Head=(12, 0, 0), FL=(0, 0.05, 0, 0, 0), FR=(0, 0.05, 0, 0, 0))
    land = Q.Clip("land", 0.7, [(0.0, fly), (0.1, land_p, "in"), (0.45, d(Neck0=(8, 0, 0))), (0.7, b)], lag=lag,
                  meta={"loop": False, "contact": 0.1})
    reel = d(hips=(0.05, 0.08, -0.06), Hips=(0, 6, 8), Spine=(0, 4, 6), Neck0=(-16, 6, 18), Head=(-10, 8, 14),
             FL=(0, -0.08, 0.06, 20, 0))
    stagger = Q.Clip("stagger", 1.6, [(0.0, b), (0.12, reel, "out"), (0.6, d(hips=(0, 0, -0.08), Neck0=(24, 0, -4), Head=(20, 0, 0))),
                                      (1.6, b)], lag=lag, meta={"loop": False})
    roar = d(hips=(0, 0.04, -0.05), Spine=(-4, 0, 0), Chest=(-4, 0, 0), Neck0=(-26, 0, 0), Neck1=(-16, 0, 0), Head=(-20, 0, 0), Jaw=(36, 0, 0))

    def howl_post(t, f):
        if 0.85 < t < 1.6:
            k = math.sin(math.pi * (t - 0.85) / 0.75)
            # (a roar's tremor at 7 and 4 Hz: 11 Hz on 30 frames a second aliased to a jitter)
            f["Jaw.p"] = f.get("Jaw.p", 0.0) + 4 * k * math.sin(2 * math.pi * 7 * t)
            f["Head.t"] = f.get("Head.t", 0.0) + 2 * k * math.sin(2 * math.pi * 4 * t)
    howl = Q.Clip("howl", 2.0, [(0.0, b), (0.4, d(Neck0=(20, 0, 0), Head=(10, 0, 0))), (0.9, roar, "in"),
                                (1.6, add(roar, P(Head=(-8, 0, 0)))), (2.0, b)], post=howl_post, lag=lag, meta={"loop": False})
    side = d(hips=(0.25, 0.0, -0.78), Hips=(0, 80, 0), Spine=(0, 4, 0), Neck0=(10, 10, 10), Head=(10, 0, 20), Jaw=(16, 0, 0),
             FL=(0.4, -0.1, 0.55, 20, 10), FR=(-0.1, 0.1, 0.18, 30, 20), HL=(0.45, 0.0, 0.5, -20, 10), HR=(-0.05, -0.1, 0.12, -10, 10))
    death = Q.Clip("death", 2.6, [(0.0, b), (0.4, reel), (1.0, d(hips=(0.02, 0.05, -0.32), Neck0=(30, 0, 0), HL=(0, 0.1, 0, -40, 0),
                                                                 HR=(0, 0.1, 0, -40, 0))),
                                  (1.9, side, "in"), (2.2, add(side, P(Head=(4, 0, 0)))), (2.6, side)], lag=lag, meta={"loop": False})
    # --- its rites
    rear = d(hips=(0, 0.3, 0.22), Hips=(-50, 0, 0),           # (the hind hooves stay planted: hips 0.45 up left them 0.7 m short)
              Spine=(-8, 0, 0), Chest=(-6, 0, 0), Neck0=(10, 0, 0), Head=(26, 0, 0),
             FL=(0, -0.15, 1.05, 90, 60), FR=(0, -0.1, 0.98, 85, 60), HL=(0, -0.05, 0, -20, 0), HR=(0, -0.05, 0, -20, 0))
    rear2 = add(rear, P(Hips=(-6, 0, 0), Head=(-12, 0, 0), Jaw=(30, 0, 0), FL=(0, 0.05, 0.08, 0, 0)))
    crash = d(hips=(0, -0.1, -0.2), Hips=(10, 0, 0), Spine=(10, 0, 0), Neck0=(26, 0, 0), Head=(20, 0, 0),
              FL=(0, 0.25, 0, 0, 0), FR=(0, 0.2, 0, 0, 0))
    thornstorm = Q.Clip("thornstorm", 4.33, [(0.0, b), (0.6, crouch), (1.3, rear), (1.9, rear2), (2.5, rear), (2.9, rear2),
                                             (3.2, crash, "in"), (3.6, add(crash, P(Neck0=(6, 0, 0)))), (4.33, b)],
                        lag=lag, meta={"loop": False, "contact": 3.2})

    def rake(a):
        return d(hips=(0, 0.04, -0.1), Neck0=(30, 0, a * 0.8), Neck1=(14, 0, a * 0.6), Head=(30, 0, a * 0.4), Jaw=(10, 0, 0),
                 FL=(0, 0.08, 0, 0, 0), FR=(0, 0.08, 0, 0, 0))
    snare = Q.Clip("snare", 1.8, [(0.0, b), (0.4, rake(-28)), (0.7, rake(30)), (1.0, rake(-24)), (1.3, rake(14)), (1.8, b)],
                   lag=lag, meta={"loop": False})
    curl = d(hips=(0, 0.0, -0.62), Hips=(4, 0, 0), Neck0=(40, 0, -20), Neck1=(20, 0, -14), Head=(30, 0, -10),
             FL=(0, -0.2, 0.18, 90, 60), FR=(0, -0.22, 0.18, 90, 60), HL=(0, 0.12, 0.05, -70, 30), HR=(0, 0.12, 0.05, -70, 30))
    sip = add(curl, P(Neck0=(10, 0, 0), Head=(12, 0, 0), Jaw=(14, 0, 0)))
    mend = Q.Clip("mend", 3.7, [(0.0, b), (0.7, curl), (1.3, sip), (1.8, curl), (2.4, sip), (3.0, curl), (3.7, b)],
                  post=breathe, lag=lag, meta={"loop": False})
    sink = d(hips=(0, 0, -0.3), Neck0=(30, 0, 0), Head=(20, 0, 0), FL=(0, 0, -0.0, 30, 10), FR=(0, 0, -0.0, 30, 10),
             HL=(0, 0, 0, -30, 0), HR=(0, 0, 0, -30, 0))
    rooting = Q.Clip("rooting", 2.6, [(0.0, b), (0.8, d(Neck0=(-20, 0, 0), Head=(-14, 0, 0), Jaw=(30, 0, 0))), (1.4, sink, "in"),
                                      (2.0, add(sink, P(Neck0=(8, 0, 0)))), (2.6, sink)], lag=lag, meta={"loop": False})
    rooted_hold = Q.Clip("rooted_hold", 4.0, [(0.0, sink), (2.0, add(sink, P(Neck0=(10, 0, 0), Head=(8, 0, 0), Jaw=(8, 0, 0)))),
                                              (4.0, sink)], loop=True, post=breathe, lag=lag, meta={"loop": True})
    arch = d(hips=(0, 0, -0.04), Spine=(-6, 0, 0), Chest=(-3, 0, 0), Neck0=(-22, 0, 0), Head=(-12, 0, 0))   # (fore hooves kept on the ground)

    def shudder(t, f):
        if 0.6 < t < 1.4:
            k = math.sin(math.pi * (t - 0.6) / 0.8)
            for bn in ("Spine", "Chest", "Neck0"):
                f[bn + ".l"] = f.get(bn + ".l", 0.0) + 2.0 * k * math.sin(2 * math.pi * 6 * t)     # (13 Hz aliased on 30 fps: 11 800 m/s³)
    bloom = Q.Clip("bloom", 2.6, [(0.0, b), (0.6, arch), (1.2, arch), (1.4, d(Neck0=(-24, 0, 0), Head=(-16, 0, 0), Jaw=(30, 0, 0))),
                                  (2.6, b)], post=shudder, lag=lag, meta={"loop": False})
    return [idle, walk, run, windup, hold, strike, air, land, stagger, howl, death, thornstorm, snare, mend, rooting, rooted_hold,
            bloom]


def stage_anim(ctx):
    import json
    import os
    from aaa import quad_rig as Q
    arm = bpy.data.objects["UmbralQuad"]
    rig = Q.Rig(arm)
    cl = clips(ctx, rig)
    rep = []
    for c in cl:
        rig.clamp = 0.0
        c.bake(rig)
        if rig.clamp > 0.02:
            print("AAA_BOSS anim %s: a hoof out of reach by %.3f m" % (c.name, rig.clamp))
    Q.write(rig, cl)
    for c in cl:
        r = Q.analyse(rig, c)
        rep.append(r)
        print("AAA_CLIP " + ctx.BA.summary(r))
    with open(os.path.join(ctx.shots, "clips.json"), "w") as fh:
        json.dump(rep, fh, indent=1)


def stage_review(ctx):
    import os
    from aaa import quad_rig as Q
    B = ctx.B
    for o in bpy.data.objects:
        if o.type == "MESH" and not o.name.startswith("G_"):
            o.hide_render = True
    parts = [o for o in bpy.data.objects if o.name.startswith("G_")]
    m = B.game_material("RV_gear", ctx.tex, "%s_gear" % ctx.boss)
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Emission Strength"].default_value = 5.0
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(m)
    B.night_rig()
    arm = bpy.data.objects["UmbralQuad"]
    if arm.animation_data:
        arm.animation_data.use_nla = False
    rig = Q.Rig(arm)
    cl = {c.name: c for c in clips(ctx, rig)}

    def at(nm, t):
        c = cl[nm]
        c.bake(rig)
        Q.apply_frame(rig, c, min(int(round(t * 30)), c.nframes))
    at("idle", 0.0)
    B.render_views(parts, os.path.join(ctx.shots, "turntable.png"), [(0.5, -1, 0.15), (1, 0.1, 0.08), (0.5, 1, 0.2), (-1, -0.6, 0.1)],
                   res=(720, 640), samples=48)
    B.render_views(parts, os.path.join(ctx.shots, "closeup.png"),
                   [((0.6, -1, 0.15), Vector((0, -0.95, 1.55)), 1.3), ((1, -0.3, 0.0), Vector((0, -0.5, 0.95)), 1.4),
                    ((1, 0.3, -0.1), Vector((0.2, 0.4, 0.5)), 1.2)], res=(640, 640), samples=64)
    for nm, t in (("strike", 0.22), ("thornstorm", 1.9), ("walk", 0.3), ("run", 0.2), ("mend", 1.3), ("death", 2.6)):
        at(nm, t)
        B.render_views(parts, os.path.join(ctx.shots, "pose_%s_%.2f.png" % (nm, t)), [(1, -0.3, 0.15)], res=(640, 520),
                       samples=32, size=1.6)


def stage_export(ctx):
    import os
    B = ctx.B
    m = bpy.data.materials.get("thornwarden_gear") or bpy.data.materials.new("thornwarden_gear")
    objs = [bpy.data.objects["G_" + p] for p in RATIOS]
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(m)
    B.join(objs, "G_Gear")
    B.export(ctx.out, ["Gear"], anims=True)
    bpy.ops.wm.save_as_mainfile(filepath=ctx.blend.replace(".blend", "_export.blend"))
