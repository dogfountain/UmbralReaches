"""THE HOLLOW KING (core/world/realm/wonders/r39/hollow_king.gd), SCULPTED. The 44 m dead oak was ~1.4k kit boxes (a 12-sided trunk
in flat facets, eight tube roots, nine tube limbs). Now the trunk, the roots and the crown are ONE signed-distance sculpt in the
manner of wonder_sleeper.py (quad_sdf: smooth unions of round cones and ellipsoids, carved, surface nets, displaced, decimated,
the weathering in the vertex colour): a gnarled shaft whose bark is cut by deep vertical fissures between silvered plates,
eight buttress roots that grip the terrace and creep away into it, the hollow hall inside (root seats round its wall) with the
door in the +x face, and the forked crown: nine limbs that fork and fork again, drooping, a black antler against the sky.

  tools/blender/run.sh wonder_hollow_king.py -- [--preview DIR]

  art/models/wonder_hollow_king.glb   HollowKing__bark  the sculpt (vertex colour: the weathering; the game dresses it with the kit's bark)
                                      HollowKing-colonly its collision (decimated; the outside of the shaft, the roots, the limbs, the hall's wall)

Game frame (y up, the tree's axis at x = z = 0, the terrace at y = 0), exactly the kit's: PROFILE radius by height, door at +x
(half width 1.9, up to 4.8 m, arched), hall radius 5.6 from 0.3 to 5.4 m, root bearings (i + 0.5) * 45 degrees with the kit's
control points, limbs from (h0 = 30 + 5 (i mod 3)) at bearing 40 deg * i + 0.3 rad, the lantern wire's point lerp(m2, m3, 0.4)
on its limb. Blender (x, y, z) = the game's (x, -z, y).
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quad_sdf as Q
import r37_west as W

VOX = 0.3
BOT = -3.0                       # the cut under the terrace
RENDER_TRIS = 80000
COL_TRIS = 9000
PROFILE = [[0.0, 8.2], [3.0, 7.0], [10.0, 5.9], [20.0, 5.1], [30.0, 4.5], [38.0, 4.0], [44.0, 3.2]]
HALL_R, HALL_Y0, HALL_Y1 = 5.6, -0.1, 5.4        # (the kit's own floor disc lies at 0.3 over the sculpt's floor)


def rprof(y):
    y = max(0.0, min(44.0, y))
    for i in range(len(PROFILE) - 1):
        a, b = PROFILE[i], PROFILE[i + 1]
        if y <= b[0]:
            return a[1] + (b[1] - a[1]) * (y - a[0]) / (b[0] - a[0])
    return 3.2


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a + 1e-9), 0.0, 1.0)
    return t * t * (3 - 2 * t)


class Cyl(Q.Prim):
    """A vertical cylinder (centre c, radius r, half height h) with a rounded rim: the hall's volume."""

    def __init__(self, c, r, h, rd=0.2):
        self.c = Q._n(c)
        self.r, self.h, self.rd = float(r), float(h), float(rd)
        self.lo = self.c - Q._n((r, h, r)) - rd
        self.hi = self.c + Q._n((r, h, r)) + rd

    def __call__(self, P):
        q = P - self.c
        dr = np.sqrt(q[:, 0] ** 2 + q[:, 2] ** 2) - (self.r - self.rd)
        dy = np.abs(q[:, 1]) - (self.h - self.rd)
        out = np.sqrt(np.maximum(dr, 0.0) ** 2 + np.maximum(dy, 0.0) ** 2)
        return out + np.minimum(np.maximum(dr, dy), 0.0) - self.rd


class Way(Q.Prim):
    """The room over one flight of the stair: a sloping passage from p0 to p1, half as wide as `hw`, `under` below the treads' line to `over` above it,
    with a round landing at its head."""

    def __init__(self, p0, p1, hw, under, over):
        self.a, self.b = Q._n(p0), Q._n(p1)
        d = self.b - self.a
        self.L = float(np.hypot(d[0], d[2]))
        self.t = np.array([d[0] / self.L, d[2] / self.L], dtype=np.float32)
        self.rise = float(d[1]) / self.L
        self.hw, self.under, self.over = float(hw), float(under), float(over)
        m = hw * 1.5 + 0.2
        self.lo = np.minimum(self.a, self.b) - Q._n((m, under, m))
        self.hi = np.maximum(self.a, self.b) + Q._n((m, over, m))

    def __call__(self, P):
        x, z = P[:, 0] - self.a[0], P[:, 2] - self.a[2]
        s = x * self.t[0] + z * self.t[1]
        q = np.abs(z * self.t[0] - x * self.t[1]) - self.hw
        line = self.a[1] + self.rise * np.clip(s, 0.0, self.L)
        h = np.maximum(line - self.under - P[:, 1], P[:, 1] - line - self.over)
        run = np.maximum(np.maximum(-s, s - self.L), q)
        land = np.hypot(P[:, 0] - self.b[0], P[:, 2] - self.b[2]) - self.hw * 1.3
        return np.maximum(np.minimum(run, land), h)


def P3(x, y, z):
    return np.array([x, y, z], dtype=np.float32)


def at(ang, rad, y):
    return P3(math.cos(ang) * rad, y, math.sin(ang) * rad)


class Tree(Q.Field):
    pass


def trunk(F):
    ys = [-3.0, 0.0, 1.5, 3.0, 5.4, 8.0, 10.0, 14.0, 20.0, 25.0, 30.0, 34.0, 38.0, 41.0, 44.0]
    for i in range(len(ys) - 1):
        y0, y1 = ys[i], ys[i + 1]

        def ctr(y):
            return P3(0.35 * math.sin(y * 0.19 + 0.6), y, 0.3 * math.cos(y * 0.13))
        k = 1.4 if y1 < 12 else 0.9
        F.add(Q.RoundCone(ctr(y0), ctr(y1), rprof(max(y0, 0.0)) * 0.97 + 0.15 * math.sin(i * 1.7), rprof(y1) * 0.97 + 0.12 * math.sin(i * 2.3)), k, "bark")
    # the skirt the roots spring from, buried in the terrace
    F.add(Q.Ell((0, -0.4, 0), (9.6, 1.5, 9.6)), 1.8, "bark")
    F.add(Q.RoundCone(P3(0, 38.0, 0), P3(0, 49.0, 0), 3.0, 0.35), 1.2, "bark")           # the top spire


def roots(F):
    for i in range(8):
        a = i * math.pi * 0.25 + math.pi * 0.125
        rr = 1.0 + 0.12 * math.sin(i * 2.3)
        pts = [at(a, 6.4, 6.4), at(a, 8.6 * rr, 2.6), at(a, 11.0 * rr, 0.9), at(a, 16.5 * rr, -0.5)]
        rad = [2.3, 1.8, 1.3, 0.8]
        for j in range(3):
            F.add(Q.RoundCone(pts[j], pts[j + 1], rad[j], rad[j + 1]), 0.9, "root")
        # the thin root creeping on along the ground, and a second that grips and dives
        F.add(Q.RoundCone(pts[3], at(a + 0.25, 22.0, -1.1), 0.8, 0.3), 0.5, "root")
        F.add(Q.RoundCone(pts[2] + P3(0, 0.2, 0), at(a - 0.35, 15.5, -0.9), 0.75, 0.3), 0.5, "root")


def limbs(F):
    for i in range(9):
        a = math.tau * i / 9.0 + 0.3
        h0 = 30.0 + 5.0 * (i % 3)
        r0 = rprof(h0)
        s0 = at(a, r0 * 0.7, h0)
        m1 = at(a, r0 + 7.0, h0 + 7.0 + 2.0 * (i % 2))
        m2 = at(a + 0.15, r0 + 15.0 + 3.0 * (i % 3), h0 + 12.0 + 3.0 * (i % 2))
        m3 = at(a + 0.3, r0 + 21.0, h0 + 8.0 + 4.0 * (i % 3))
        F.add(Q.RoundCone(s0, m1, 1.6, 1.05), 0.8, "limb")
        F.add(Q.RoundCone(m1, m2, 1.05, 0.6), 0.6, "limb")
        F.add(Q.RoundCone(m2, m3, 0.6, 0.26), 0.4, "limb")
        fk = m1 + (m2 - m1) * 0.5
        tip = fk + P3(math.cos(a - 0.7), 0.5, math.sin(a - 0.7)) * 6.0
        F.add(Q.RoundCone(fk, tip, 0.55, 0.22), 0.4, "limb")
        # the antler: more forks off every limb, twigs that droop at the tips
        for q, (src, f, side, ln, up) in enumerate(((m2, 0.35, 1.0, 5.5, 0.7), (m2, 0.7, -1.0, 4.5, 0.5), (m3, 0.0, 1.0, 3.5, -0.2), (tip, 0.0, -1.0, 3.0, 0.6))):
            d = P3(math.cos(a + side * 0.9 + q), up, math.sin(a + side * 0.9 + q))
            d = d / np.linalg.norm(d)
            base = src if f == 0.0 else m2 + (m3 - m2) * f
            F.add(Q.RoundCone(base, base + d * ln, 0.34 - 0.04 * q, 0.15), 0.3, "twig")
            F.add(Q.RoundCone(base + d * ln, base + d * ln + P3(d[0] * 0.5, -0.9, d[2] * 0.5) * (ln * 0.5), 0.15, 0.1), 0.2, "twig")


def hall(F):
    """The hollow hall carved in the root: the cylinder, the door's arch, a ceiling that is the shaft's own wood; root seats."""
    F.sub(Cyl(P3(0, (HALL_Y0 + HALL_Y1) * 0.5, 0), HALL_R, (HALL_Y1 - HALL_Y0) * 0.5, 0.45), 0.35)
    # the door in the +x face: 3.8 wide, 4.8 high, arched
    F.sub(Q.Box((7.5, 2.1, 0.0), (4.5, 2.2, 1.9), 0.5), 0.3)
    F.sub(Q.Ell((7.5, 4.0, 0.0), (4.5, 1.0, 1.9)), 0.3)
    # the jambs of living wood on either side, a lintel root over it
    for s in (-1.0, 1.0):
        F.add(Q.RoundCone(P3(7.0, 0.0, s * 2.3), P3(7.2, 4.6, s * 2.1), 0.65, 0.5), 0.35, "frame")
    F.add(Q.RoundCone(P3(7.2, 5.0, -2.3), P3(7.2, 5.15, 2.3), 0.55, 0.55), 0.35, "frame")
    # seats of root round the wall (the kit's collision boxes stay where they were)
    for i in range(5):
        a = 1.1 + 0.85 * i
        if abs((a - 0.0 + math.pi) % math.tau - math.pi) < 0.8:
            continue
        F.add(Q.Ell(at(a, 4.9, 0.7), (0.95, 0.5, 0.65), (0, -a, 0)), 0.5, "frame")


def stairway(F):
    """The stair (hollow_king.gd _flights: 28 flights of 30 degrees from bearing 45, 1.08 m each, 2.3 m off the bark, 2.4 wide) goes through what
    it meets on its way up, not into it: the first flights through the buttresses, the last under the limb that springs from the fork. The
    deck's outer walk (its boards r 4.3 to 7.7 at 30.54) passes under the other two limbs that start there."""
    for i in list(range(7)) + [25, 26, 27]:
        y = 0.3 + 1.08 * i
        a0, a1 = math.pi / 4 + math.pi / 6 * i, math.pi / 4 + math.pi / 6 * (i + 1)
        F.sub(Way(at(a0, rprof(y) + 2.3, y), at(a1, rprof(y + 1.08) + 2.3, y + 1.08), 1.45, 0.4 if i else 0.2, 2.9 if i < 7 else 2.4), 0.25)
    for i in (0, 6):
        a = math.tau * i / 9.0 + 0.3
        F.sub(Way(at(a - 0.4, 7.1, 30.54), at(a + 0.4, 7.1, 30.54), 0.95, 0.1, 2.35), 0.25)


def build_field():
    F = Tree()
    trunk(F)
    roots(F)
    limbs(F)
    hall(F)
    stairway(F)
    return F


# ------------------------------------------------------------------------------------------------- bark
def displace(P, N):
    """Bark: deep vertical fissures between plates (cellular noise stretched along the grain), a coarse crumple, scale shrinking up
    the crown and out along the limbs."""
    rho = np.sqrt(P[:, 0] ** 2 + P[:, 2] ** 2)
    ang = np.arctan2(P[:, 2], P[:, 0])
    thick = np.clip(rho / np.maximum(np.array([rprof(float(y)) for y in np.clip(P[:, 1], 0, 44)]), 1.0), 0.0, 1.6)
    on_trunk = thick < 1.12
    # grain coordinates: round the shaft by arc length, tall along it
    arc = ang * np.maximum(rho, 2.0)
    G = np.stack([arc * 1.0, P[:, 1] * 0.16, rho * 0.0 + (P[:, 0] * 0.0)], 1).astype(np.float32)
    g1, g2 = Q.voronoi(np.stack([arc, P[:, 1] * 0.2, np.where(on_trunk, 0.0, P[:, 2] * 0.5 + P[:, 0] * 0.5)], 1).astype(np.float32), 0.42, 17)
    ridge = smooth(0.02, 0.2, g2 - g1)                     # 0 in a fissure, 1 on a plate
    big = (Q.fbm(P, 0.06, 3, 23) - 0.5) * 2.0
    fine = (Q.fbm(P, 0.7, 3, 29) - 0.5) * 2.0
    y = P[:, 1]
    scale = np.where(on_trunk, 1.0 - 0.55 * smooth(24.0, 44.0, y), 0.3)
    scale = np.where(P[:, 1] < 1.5, 0.55 * scale + 0.3, scale)
    hallside = (rho < 6.4) & (y > 0.0) & (y < 5.6) & (np.sqrt((P[:, 0] - 0.0) ** 2 + P[:, 2] ** 2) < 6.4)
    scale = np.where(hallside, 0.35, scale)
    scale = np.where((rho > 9.0) & (y < 3.0), 0.12, scale)        # the roots creeping away: smooth, not beaded
    dn = scale * (-0.62 * (1.0 - ridge) + 0.18 * ridge) + scale * (0.25 * big + 0.08 * fine)
    return P + N * dn[:, None], ridge


def tones(P, N, ridge, ao):
    """A dead oak: charcoal in the fissures, silver-grey plates (lighter on the up-faces), moss and damp at the foot, soot in the hall."""
    y = P[:, 1]
    v = 0.34 + 0.14 * Q.fbm(P, 0.09, 3, 41) + 0.08 * Q.fbm(P, 0.8, 2, 43)
    col = np.stack([v * 1.05, v * 0.98, v * 0.9], 1)
    silver = (0.25 + 0.6 * smooth(0.3, 1.0, ridge)) * (0.5 + 0.5 * np.clip(N[:, 1] * 0.5 + 0.5, 0, 1))
    col = col * (0.55 + 0.9 * silver[:, None])
    col *= (0.25 + 0.75 * smooth(0.0, 0.6, ridge))[:, None]
    foot = 1.0 - smooth(-0.5, 4.0, y)
    moss = np.clip(Q.fbm(P, 0.13, 3, 47) - 0.42, 0.0, 1.0) * 2.2 * np.clip(N[:, 1] * 1.3, 0.0, 1.0) * (0.35 + 0.65 * foot)
    moss = np.clip(moss, 0.0, 0.7)
    col = col * (1.0 - moss[:, None]) + np.array([0.24, 0.3, 0.14], dtype=np.float32) * moss[:, None]
    rho = np.sqrt(P[:, 0] ** 2 + P[:, 2] ** 2)
    sooty = (rho < 6.3) & (y > 0.0) & (y < 5.8)
    col = np.where(sooty[:, None], col * 0.45, col)
    col *= (0.4 + 0.6 * ao)[:, None]
    # the tips of the antler are blacker
    tip = smooth(33.0, 52.0, y) * smooth(7.0, 14.0, rho)
    col *= (1.0 - 0.55 * tip)[:, None]
    return np.clip(col, 0.0, 1.0).astype(np.float32)


def occlusion(D, origin, P, N):
    acc = np.zeros(len(P), dtype=np.float32)
    for dist, wt in ((0.5, 0.3), (1.2, 0.35), (2.4, 0.35)):
        v, _ = Q._trilinear(D, (P + N * dist - origin) / VOX)
        acc += wt * np.clip(v / dist, 0.0, 1.0)
    return acc


def make_object(name, Pg, quads, rgba=None):
    Pb = np.stack([Pg[:, 0], -Pg[:, 2], Pg[:, 1]], 1)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(Pb))
    me.vertices.foreach_set("co", Pb.astype(np.float32).ravel())
    nq = len(quads)
    me.loops.add(nq * 4)
    me.loops.foreach_set("vertex_index", quads.astype(np.int32).ravel())
    me.polygons.add(nq)
    me.polygons.foreach_set("loop_start", (np.arange(nq, dtype=np.int32) * 4))
    me.update(calc_edges=True)
    me.validate(clean_customdata=False)
    if rgba is not None:
        ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
        ca.data.foreach_set("color", rgba.astype(np.float32).ravel())
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = 0
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def decimate(ob, target):
    cur = W.tris(ob)
    if cur <= target:
        return
    md = ob.modifiers.new("dec", 'DECIMATE')
    md.ratio = target / float(cur)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=md.name)
    ob.select_set(False)


def asset():
    W.reset()
    F = build_field()
    D, origin = Q.sample(F, VOX, 16)
    P, quads = Q.surface_nets(D, origin, VOX, relax=4)
    _, gr = Q._trilinear(D, (P - origin) / VOX)
    N = gr / np.maximum(np.linalg.norm(gr, axis=1, keepdims=True), 1e-6)
    keepq = (P[quads][:, :, 1] > BOT + 0.4).any(1)
    quads = quads[keepq]
    used = np.unique(quads)
    remap = np.full(len(P), -1, dtype=np.int64)
    remap[used] = np.arange(len(used))
    P, N, quads = P[used], N[used], remap[quads]
    ao = occlusion(D, origin, P, N)
    P2, ridge = displace(P, N)
    # the threshold: the cut's own floor lies under the earth all the way in (a ripple of it stood up in the doorway as a loose splinter)
    sill = (P[:, 0] > 4.5) & (P[:, 0] < 9.6) & (np.abs(P[:, 2]) < 1.75) & (P[:, 1] < 0.7) & (N[:, 1] > 0.5)
    P2[sill, 1] = np.minimum(P2[sill, 1], -0.15)
    P[sill, 1] = np.minimum(P[sill, 1], -0.15)
    col = tones(P, N, ridge, ao)
    rgba = np.concatenate([col, np.ones((len(col), 1), dtype=np.float32)], 1)
    print("HOLLOW KING sculpt: %d verts, %d quads" % (len(P2), len(quads)))
    body = make_object("HollowKing__bark", P2, quads, rgba)
    body.data.materials.append(W.make_mat("bark"))
    col_ob = make_object("HollowKing-colonly", P, quads)           # the collision keeps the smooth form (no fissures to catch a boot)
    decimate(body, RENDER_TRIS)
    decimate(col_ob, COL_TRIS)
    objs = [body, col_ob]
    print("HOLLOW KING %d tris (render), %d (collision)" % (W.tris(body), W.tris(col_ob)))
    W.export(objs, os.path.join(W.MODELS, "wonder_hollow_king.glb"), "hollow_king")
    W.preview(objs, "hollow_king", [((30, 34, 7), (0, 0, 8), 28), ((12, 0, 3), (0, 0, 2), 36), ((60, 20, 30), (0, 0, 28), 30),
                                    ((-4, -22, 18), (0, 0, 22), 40), ((120, 100, 20), (0, 0, 24), 36), ((9, -4, 2), (0, 0, 2.4), 50)])


asset()
