"""The flora's card atlases, rendered from real modelled twigs, leaves, needles, berries and fronds.

  tools/blender/run_guarded.sh blender -b --python tools/blender/flora/flora_cards.py -- --atlas leaf --cell 0     (one cell)
  tools/blender/run_guarded.sh blender -b --python tools/blender/flora/flora_cards.py -- --atlas leaf --stage assemble

Each cell is a small modelled branchlet (leaves are cupped, folded, curled meshes with a midrib; twigs are tubes; berries
are spheres) seen by an orthographic camera straight down onto the card plane, with its pivot (where it is held) at the
bottom centre of the cell. Three passes (Cycles CPU, transparent film, 16 samples for soft alpha edges):
    albedo   the per-leaf colour with its veins (alpha = coverage)
    normal   the surface normal facing the camera (tangent space of the card: +X right, +Y up, +Z out), veins bumped
    trans    r = translucency (thin leaf 1, twig 0), g = depth in the card (0 behind -> 1 in front), b = glow
assembled into (art/textures/flora/):
    flora_leaf_{albedo,normal,trans}.png     2048 px, 4 x 4 cells of 512 (trees and bushes)
    flora_ground_{albedo,normal,trans}.png   1024 px, 4 x 2 cells of 256 x 512 (grass, ferns, heather, seed heads)
Colours are linear, dark values, jewel hues (emerald, deep teal, crimson and copper, gold); the colour lifts albedo only
through the leaves' own variation: the region palette multiplies in Godot.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Matrix, Vector

import flora_lib as F

# atlas -> (size px, cols, rows, cell px w, cell px h)
ATLASES = {"leaf": (2048, 4, 4, 512, 512), "ground": (1024, 4, 2, 256, 512), "floor": (1024, 2, 2, 512, 512)}
# the floor atlas (1 Dec, the model check's family 7): what lies on or rises a hand off the ground, its own textures so the leaf and
# ground atlases (and every GLB on them) are untouched: 0 wildflowers (an upright spray), 1 leaf litter, 2 moss, 3 ash (flat, seen
# from above). (name, width m, height m)
FLOOR = {0: ("flowers", 0.45, 0.45), 1: ("litter", 0.8, 0.8), 2: ("moss", 0.8, 0.8), 3: ("ash", 0.8, 0.8)}
# the ground atlas is 1024 x 2048: its top 1024 rows are the 4 x 2 cells of 256 x 512 (blade, ferns, heather, seed heads); below them
# 2 x 2 clump cells of 512 x 512 (cells 8-11, 25 Nov): a whole tuft of blades on one card (flora_ground.py's grass is crossed cards
# of these, not 200 blades). Cell c -> (x px, y px from the top, w px, h px)
GROUND_H = 2048


def ground_px(c):
    if c < 8:
        return (c % 4) * 256, (c // 4) * 512, 256, 512
    return ((c - 8) % 2) * 512, 1024 + ((c - 8) // 2) * 512, 512, 512

# leaf atlas cells (tree / bush cards). World size of a cell (m square).
LEAF = {
    0: ("oak", 0.95), 1: ("birch", 0.8), 2: ("pine", 0.9), 3: ("willow", 1.1), 4: ("cypress", 0.8), 5: ("yew", 0.8),
    6: ("thorn", 0.8), 7: ("russet", 0.8), 8: ("deadtwig", 1.0), 9: ("hangmoss", 1.1), 10: ("shrub", 0.7),
    11: ("bramble", 0.8), 12: ("gorse", 0.7), 13: ("copper", 0.95), 14: ("lantern", 0.9), 15: ("goldbirch", 0.8),
}
# ground atlas cells: (name, width m, height m)
GROUND = {
    0: ("fern", 0.45, 0.9), 1: ("bracken", 0.5, 1.0), 2: ("heather", 0.2, 0.4), 3: ("ling", 0.2, 0.4),
    4: ("blade", 0.3, 0.6), 5: ("panicle", 0.25, 0.5), 6: ("sedgehead", 0.2, 0.4), 7: ("ashblade", 0.3, 0.6),
    8: ("tuft", 0.8, 0.8), 9: ("finetuft", 0.8, 0.8), 10: ("embertuft", 0.8, 0.8), 11: ("talltuft", 0.8, 0.8),
}


# --- a render-only builder: colour, translucency (r: thin, g: leaf veins on, b: glow), leaf UV ---------------------

class RB:
    def __init__(self):
        self.v = []
        self.f = []
        self.col = []
        self.tr = []
        self.luv = []

    def quad(self, ps, cols, trs, luvs):
        o = len(self.v)
        self.v.extend(ps)
        self.f.append(tuple(range(o, o + len(ps))))
        self.col.extend(cols)
        self.tr.extend(trs)
        self.luv.extend(luvs)

    def build(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        me.update(calc_edges=True)
        n = len(me.loops)
        for nm, data in (("Col", self.col), ("Tr", self.tr)):
            ca = me.color_attributes.new(nm, "FLOAT_COLOR", "CORNER")
            a = np.ones((n, 4), np.float32)
            a[:, :3] = np.array(data, np.float32)
            ca.data.foreach_set("color", a.reshape(-1))
        uv = me.uv_layers.new(name="LUV")
        uv.data.foreach_set("uv", np.array(self.luv, np.float32).reshape(-1))
        for p in me.polygons:
            p.use_smooth = True
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def jit(rng, c, k=0.18):
    """A colour varied in value and a little in hue."""
    v = rng.uniform(1 - k, 1 + k)
    return (c[0] * v * rng.uniform(0.9, 1.1), c[1] * v, c[2] * v * rng.uniform(0.9, 1.1))


def tube(rb, pts, r0, r1, colr, sides=6, tr=(0.0, 0.0, 0.0)):
    n = len(pts)
    rings = []
    a0, _ = F.ortho_frame(pts[1] - pts[0])
    for k in range(n):
        t = (pts[min(k + 1, n - 1)] - pts[max(k - 1, 0)]).normalized()
        a, b = F.ortho_frame(t)
        r = F.lerp(r0, r1, k / (n - 1))
        rings.append([pts[k] + (a * math.cos(2 * math.pi * j / sides) + b * math.sin(2 * math.pi * j / sides)) * r for j in range(sides)])
    for k in range(n - 1):
        for j in range(sides):
            j2 = (j + 1) % sides
            rb.quad([rings[k][j], rings[k][j2], rings[k + 1][j2], rings[k + 1][j]], [colr] * 4, [tr] * 4, [(0.5, 1.0)] * 4)


def sphere(rb, c, r, colr, tr=(0.0, 0.0, 0.0), seg=8):
    for i in range(seg // 2):
        t0 = math.pi * i / (seg // 2) - math.pi / 2
        t1 = math.pi * (i + 1) / (seg // 2) - math.pi / 2
        for j in range(seg):
            p0 = 2 * math.pi * j / seg
            p1 = 2 * math.pi * (j + 1) / seg
            pts = [c + Vector((math.cos(t) * math.cos(p), math.cos(t) * math.sin(p), math.sin(t))) * r
                   for t, p in ((t0, p0), (t0, p1), (t1, p1), (t1, p0))]
            rb.quad(pts, [colr] * 4, [tr] * 4, [(0.5, 1.0)] * 4)


def leaf(rb, base, d, up, length, width, shape, colr, rng, *, fold=0.25, curl=0.15, twist=0.0, tr=1.0, glow=0.0,
         holes=0.0, n=10):
    """A leaf: along `d` from its stalk at `base`, its face toward `up`. shape(t) -> half width factor 0..1 at t along."""
    d = Vector(d).normalized()
    side = d.cross(Vector(up)).normalized()
    nrm = side.cross(d).normalized()
    across = (-1.0, -0.5, 0.0, 0.5, 1.0)
    grid = []
    for i in range(n + 1):
        t = i / n
        hw = width * shape(t)
        tw = twist * t
        sd = side * math.cos(tw) + nrm * math.sin(tw)
        nn = nrm * math.cos(tw) - side * math.sin(tw)
        row = []
        for a in across:
            p = base + d * (length * t) + sd * (hw * a) + nn * (fold * hw * abs(a) - curl * length * t * t)
            row.append(p)
        grid.append(row)
    for i in range(n):
        for k in range(len(across) - 1):
            ps = [grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]]
            luv = [(i / n, across[k]), (i / n, across[k + 1]), ((i + 1) / n, across[k + 1]), ((i + 1) / n, across[k])]
            # (a hole eaten by a grub: a missing quad here and there on the older leaves)
            if holes > 0 and 0 < i < n - 1 and rng.random() < holes:
                continue
            g = glow * (i / n) ** 2
            rb.quad(ps, [colr] * 4, [(tr, 1.0, g)] * 4, [(u, abs(v)) for u, v in luv])


# leaf outlines: half width 0..1 along the leaf
def ovate(t):
    return math.sin(math.pi * min(t, 0.999) ** 0.75) ** 0.8


def lanceolate(t):
    return math.sin(math.pi * t) ** 0.9 * (1.0 - 0.3 * t)


def lobed(k):
    def f(t):
        return math.sin(math.pi * min(t, 0.999) ** 0.85) ** 0.7 * (0.62 + 0.38 * abs(math.cos(math.pi * k * t)))
    return f


def serrate(base_fn, teeth=14, depth=0.12):
    def f(t):
        return base_fn(t) * (1.0 - depth * ((t * teeth) % 1.0))
    return f


def needle(t):
    return 1.0 - t * 0.7


# --- the branchlets ------------------------------------------------------------------------------------------------

def twig_path(rng, base, d, length, seg=10, wig=0.25, bend=(0, 0, 0)):
    pts = [Vector(base)]
    dd = Vector(d).normalized()
    for i in range(seg):
        dd = (dd + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * wig / seg + Vector(bend) / seg).normalized()
        pts.append(pts[-1] + dd * (length / seg))
    return pts


def leafy_shoot(rb, rng, S, *, leaf_shape, leaf_len, leaf_w, cols, bark, n_side=4, per=6, rosette=False, fold=0.25,
                curl=0.15, holes=0.0, glow=0.0, droop=0.0, alt_len=1.0, berry=None, thorns=0.0, sub=0):
    """A shoot from the pivot (bottom centre) with side twigs and leaves: rosettes at the tips (oak) or alternate along."""
    base = Vector((0, -S * 0.5 + 0.01, 0))
    main = twig_path(rng, base, (rng.uniform(-0.15, 0.15), 1, 0), S * 0.78, 12, 0.5, (0, -droop, 0))
    tube(rb, main, S * 0.012, S * 0.004, bark)
    shoots = [(main, 1.0)]
    for i in range(n_side):
        t = 0.25 + 0.6 * (i + rng.random() * 0.5) / n_side
        k = int(t * (len(main) - 1))
        p = main[k]
        sgn = -1 if i % 2 else 1
        d = Vector((sgn * rng.uniform(0.7, 1.2), rng.uniform(0.5, 1.0), 0)).normalized()
        sp = twig_path(rng, p, d, S * rng.uniform(0.25, 0.4) * alt_len, 8, 0.6, (0, -droop, 0))
        tube(rb, sp, S * 0.007, S * 0.003, bark)
        shoots.append((sp, 0.7))
        for j in range(sub):
            k2 = int((0.35 + 0.4 * (j + rng.random()) / max(sub, 1)) * (len(sp) - 1))
            dd = (sp[k2 + 1] - sp[k2]).normalized()
            s2 = -sgn if j % 2 == 0 else sgn
            d2 = (dd * 0.6 + Vector((-dd.y, dd.x, 0)) * s2 * 0.8).normalized()
            ssp = twig_path(rng, sp[k2], d2, S * rng.uniform(0.14, 0.22) * alt_len, 6, 0.6, (0, -droop, 0))
            tube(rb, ssp, S * 0.005, S * 0.002, bark)
            shoots.append((ssp, 0.55))
    for sp, wgt in shoots:
        if thorns > 0:
            for k in range(1, len(sp) - 1):
                if rng.random() < thorns:
                    d = (sp[k + 1] - sp[k]).normalized()
                    side = Vector((-d.y, d.x, 0)) * (1 if rng.random() < 0.5 else -1)
                    tip = sp[k] + (side * 0.8 + d * 0.4).normalized() * S * 0.035
                    tube(rb, [sp[k], tip], S * 0.004, S * 0.0005, bark, 4)
        m = per if rosette else int(per * wgt) + 1
        for j in range(m):
            if rosette:
                p = sp[-1]
                a = 2 * math.pi * j / m + rng.uniform(-0.3, 0.3)
                tip = (sp[-1] - sp[-2]).normalized()
                d = (tip * 0.6 + Vector((math.cos(a), math.sin(a), 0)) * 0.9).normalized()
            else:
                t = 0.15 + 0.85 * (j + 0.5) / m
                k = min(int(t * (len(sp) - 1)), len(sp) - 2)
                p = sp[k]
                dd = (sp[k + 1] - sp[k]).normalized()
                sgn = 1 if j % 2 else -1
                d = (dd * 0.55 + Vector((-dd.y, dd.x, 0)) * sgn).normalized()
            d = (d + Vector((0, 0, rng.uniform(-0.25, 0.25)))).normalized()
            up = Vector((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), 1)).normalized()
            L = leaf_len * rng.uniform(0.75, 1.15) * (S / 0.9)
            leaf(rb, p + d * L * 0.06, d, up, L, leaf_w * L, leaf_shape, jit(rng, rng.choice(cols)), rng,
                 fold=fold * rng.uniform(0.6, 1.4), curl=curl * rng.uniform(0.5, 1.5), twist=rng.uniform(-0.4, 0.4),
                 holes=holes, glow=glow if rng.random() < 0.3 else 0.0)
        if berry and rng.random() < berry[0]:
            p = sp[-1] if rosette else sp[len(sp) // 2]
            for b in range(berry[1]):
                off = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0, 1))) * S * 0.035
                sphere(rb, p + off, S * berry[2] * rng.uniform(0.8, 1.2), jit(rng, rng.choice(berry[3]), 0.1),
                       (0.0, 0.0, berry[4] if len(berry) > 4 else 0.0))


def needles(rb, rng, S, cols, bark, *, n_len=0.1, density=60, spread=0.9, two_rank=False, glow_dots=None, nw=0.035):
    base = Vector((0, -S * 0.5 + 0.01, 0))
    main = twig_path(rng, base, (0, 1, 0), S * 0.82, 14, 0.35)
    tube(rb, main, S * 0.011, S * 0.004, bark)
    shoots = [main]
    nsh = 9 if not two_rank else 7
    for i in range(nsh):
        t = 0.12 + 0.78 * i / nsh
        p = main[int(t * (len(main) - 1))]
        sgn = -1 if i % 2 else 1
        sp = twig_path(rng, p, (sgn * 1.0, 0.7, 0), S * rng.uniform(0.22, 0.34) * (1.0 - t * 0.5), 8, 0.4)
        tube(rb, sp, S * 0.007, S * 0.003, bark)
        shoots.append(sp)
    for sp in shoots:
        L = F.plen(sp)
        cnt = int(density * L / S * 3)
        for j in range(cnt):
            t = (j + rng.random()) / cnt
            k = min(int(t * (len(sp) - 1)), len(sp) - 2)
            p = sp[k].lerp(sp[k + 1], rng.random())
            dd = (sp[k + 1] - sp[k]).normalized()
            if two_rank:
                sgn = 1 if j % 2 else -1
                d = (dd * 0.35 + Vector((-dd.y, dd.x, 0)) * sgn).normalized()
                up = Vector((0, 0, 1))
                nl = n_len * rng.uniform(0.8, 1.1) * (1.0 - 0.4 * t)
                leaf(rb, p, d, up, nl, nw * nl, needle, jit(rng, rng.choice(cols), 0.12), rng, fold=0.1, curl=0.05, n=3)
            else:
                a = rng.uniform(0, 2 * math.pi)
                d = (dd * 0.8 + Vector((math.cos(a), math.sin(a), rng.uniform(-0.6, 0.6))) * spread).normalized()
                up = Vector((math.cos(a + 1.3), math.sin(a + 1.3), 0.7)).normalized()
                nl = n_len * rng.uniform(0.75, 1.1)
                leaf(rb, p, d, up, nl, nw * nl, needle, jit(rng, rng.choice(cols), 0.12), rng, fold=0.0, curl=0.08, n=2)
        if glow_dots and rng.random() < 0.6:
            for b in range(glow_dots[1]):
                p = sp[rng.randrange(len(sp))] + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0.3)) * S * 0.04
                sphere(rb, p, S * glow_dots[0], glow_dots[2], (0.0, 0.0, glow_dots[3]))


def scale_spray(rb, rng, S, cols, bark, depth=4):
    """Cypress: flattened fans of scale-leaf shoots (ribbons that fork)."""
    def grow(p, d, L, lv):
        q = twig_path(rng, p, d, L, 5, 0.3)
        w = S * 0.022 * (0.55 ** (depth - lv) if lv < depth else 0.5) + S * 0.006
        for k in range(len(q) - 1):
            dd = (q[k + 1] - q[k]).normalized()
            sd = Vector((-dd.y, dd.x, 0))
            hw = w * (1.0 - 0.6 * k / len(q))
            c = jit(rng, rng.choice(cols), 0.1)
            rb.quad([q[k] - sd * hw, q[k] + sd * hw, q[k + 1] + sd * hw * 0.9, q[k + 1] - sd * hw * 0.9], [c] * 4,
                    [(0.8, 1.0, 0.0)] * 4, [(k / len(q), 1.0), (k / len(q), 0.0), ((k + 1) / len(q), 0.0), ((k + 1) / len(q), 1.0)])
        if lv <= 0:
            return
        for s in (-1, 1):
            for t in (0.35, 0.7):
                k = int(t * (len(q) - 1))
                dd = (q[k + 1] - q[k]).normalized()
                nd = (dd * 0.7 + Vector((-dd.y, dd.x, 0)) * s * 0.75).normalized()
                grow(q[k], nd, L * rng.uniform(0.42, 0.55), lv - 1)
    base = Vector((0, -S * 0.5 + 0.01, 0))
    grow(base, Vector((0, 1, 0)), S * 0.85, depth)


def bare_twigs(rb, rng, S, bark, depth=4):
    def grow(p, d, L, r, lv):
        q = twig_path(rng, p, d, L, 6, 1.4)
        tube(rb, q, r, r * 0.55, jit(rng, bark, 0.15), 5)
        if lv <= 0:
            return
        for i in range(rng.randint(2, 3)):
            t = rng.uniform(0.35, 0.9)
            k = int(t * (len(q) - 1))
            dd = (q[min(k + 1, len(q) - 1)] - q[k]).normalized()
            s = 1 if i % 2 else -1
            nd = (dd * 0.75 + Vector((-dd.y, dd.x, 0)) * s * rng.uniform(0.4, 0.9)).normalized()
            grow(q[k], nd, L * rng.uniform(0.4, 0.6), r * 0.6, lv - 1)
    grow(Vector((0, -S * 0.5 + 0.01, 0)), Vector((0.05, 1, 0)), S * 0.7, S * 0.014, depth)


def strands(rb, rng, S, cols, n=60, glow=0.0, leafy=None, thin=1.0):
    """Hanging strands from a short twig at the pivot (the texture's 'up' hangs down in the crown)."""
    base = Vector((0, -S * 0.5 + 0.01, 0))
    top = twig_path(rng, base, (0, 1, 0), S * 0.18, 4, 0.3)
    tube(rb, top, S * 0.01, S * 0.006, (0.05, 0.045, 0.04))
    for i in range(n):
        p = top[-1] + Vector((rng.uniform(-1, 1) * S * 0.28, -rng.uniform(0.0, 0.12) * S if leafy else rng.uniform(-0.1, 0.25) * S, rng.uniform(-0.02, 0.02)))
        L = S * rng.uniform(0.35, 0.78)
        q = [p]
        d = Vector((rng.uniform(-0.25, 0.25), 1, 0)).normalized()
        segs = 16
        for k in range(segs):
            d = (d + Vector((math.sin(k * 1.7 + i) * 0.35, 0, 0)) / segs * 3).normalized()
            q.append(q[-1] + d * L / segs)
        c = jit(rng, rng.choice(cols), 0.2)
        if leafy:
            tube(rb, q, S * 0.003, S * 0.0015, leafy[1])
            for k in range(1, len(q), 1):
                dd = (q[min(k + 1, len(q) - 1)] - q[k - 1]).normalized()
                sgn = 1 if k % 2 else -1
                ld = (dd * 0.9 + Vector((-dd.y, dd.x, 0)) * sgn * 0.45).normalized()
                L2 = leafy[0] * S * rng.uniform(0.8, 1.2)
                leaf(rb, q[k], ld, Vector((0, 0, 1)), L2, 0.16 * L2, lanceolate, jit(rng, rng.choice(cols)), rng,
                     fold=0.2, curl=0.1, twist=rng.uniform(-0.6, 0.6), n=5)
        else:
            w = S * rng.uniform(0.006, 0.012) * thin
            for k in range(len(q) - 1):
                dd = (q[k + 1] - q[k]).normalized()
                sd = Vector((-dd.y, dd.x, 0)) * w * (1.0 - 0.5 * k / segs) * (1.6 if k % 3 == 0 else 1.0)
                g = glow if (k > segs - 3 and i % 9 == 0) else 0.0
                rb.quad([q[k] - sd, q[k] + sd, q[k + 1] + sd, q[k + 1] - sd], [c] * 4, [(0.9, 0.0, g)] * 4, [(0.5, 1.0)] * 4)


def frond(rb, rng, W, H, cols, rach, pinnate=2, glow=0.0):
    """A fern / bracken frond lying in the card: a rachis with alternating pinnae, each of lobed pinnules."""
    base = Vector((0, -H * 0.5 + 0.005, 0))
    main = twig_path(rng, base, (0, 1, 0), H * 0.95, 20, 0.15)
    tube(rb, main, W * 0.018, W * 0.004, rach)
    n = 18
    for i in range(n):
        t = 0.08 + 0.9 * i / n
        k = min(int(t * (len(main) - 1)), len(main) - 2)
        p = main[k]
        dd = (main[k + 1] - main[k]).normalized()
        for s in (-1, 1):
            plen = W * 0.48 * math.sin(math.pi * min(0.98, 0.15 + t * 0.95)) ** 0.8
            d = (Vector((-dd.y, dd.x, 0)) * s + dd * 0.35).normalized()
            pp = p + dd * (0.012 * H * (s + 1))
            if pinnate >= 2:
                q = twig_path(rng, pp, d, plen, 6, 0.2)
                tube(rb, q, W * 0.006, W * 0.002, rach, 4)
                m = 8
                for j in range(m):
                    tj = (j + 0.5) / m
                    kk = min(int(tj * (len(q) - 1)), len(q) - 2)
                    qd = (q[kk + 1] - q[kk]).normalized()
                    for s2 in (-1, 1):
                        L = plen * 0.22 * (1.0 - 0.7 * tj)
                        ld = (Vector((-qd.y, qd.x, 0)) * s2 + qd * 0.8).normalized()
                        leaf(rb, q[kk], ld, Vector((0, 0, 1)), L, 0.35 * L, ovate, jit(rng, rng.choice(cols), 0.12), rng,
                             fold=0.15, curl=0.1, n=3, glow=glow)
            else:
                leaf(rb, pp, d, Vector((0, 0, 1)), plen, 0.22 * plen, serrate(lanceolate, 10, 0.25), jit(rng, rng.choice(cols)),
                     rng, fold=0.2, curl=0.15, n=6)


def heather_spray(rb, rng, W, H, cols, flower):
    base = Vector((0, -H * 0.5 + 0.005, 0))
    for s in range(5):
        d = Vector((rng.uniform(-0.5, 0.5), 1, 0)).normalized()
        q = twig_path(rng, base + Vector((rng.uniform(-0.01, 0.01), 0, 0)), d, H * rng.uniform(0.6, 0.95), 12, 0.6)
        tube(rb, q, W * 0.02, W * 0.008, (0.06, 0.035, 0.025), 4)
        for k in range(2, len(q)):
            dd = (q[min(k + 1, len(q) - 1)] - q[k - 1]).normalized()
            for j in range(6):
                a = rng.uniform(0, 2 * math.pi)
                ld = (dd * 0.5 + Vector((math.cos(a), math.sin(a), 0.3))).normalized()
                L = W * 0.12
                leaf(rb, q[k], ld, Vector((0, 0, 1)), L, 0.25 * L, needle, jit(rng, rng.choice(cols), 0.15), rng, fold=0, curl=0, n=2)
            if k > len(q) * 0.45:
                for j in range(3):
                    a = rng.uniform(0, 2 * math.pi)
                    off = Vector((math.cos(a), math.sin(a) * 0.4, 0.4)) * W * 0.07
                    sphere(rb, q[k] + off, W * rng.uniform(0.035, 0.05), jit(rng, flower, 0.2), seg=12)


def blade_tex(rb, W, H, colr, ember=False, rng=None):
    """One wide blade filling the cell (the geometric blades map across it): veins along, a dry or ember tip."""
    n = 24
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        for k in range(4):
            a0, a1 = -1 + k * 0.5, -1 + (k + 1) * 0.5
            ps = [Vector((a0 * W * 0.5, -H * 0.5 + t0 * H, 0)), Vector((a1 * W * 0.5, -H * 0.5 + t0 * H, 0)),
                  Vector((a1 * W * 0.5, -H * 0.5 + t1 * H, 0)), Vector((a0 * W * 0.5, -H * 0.5 + t1 * H, 0))]
            tip = F.smooth(0.65, 1.0, t1)
            c = F.mixc(colr, (0.62, 0.58, 0.45) if not ember else (0.03, 0.02, 0.02), tip * (0.25 if not ember else 0.7))
            g = (F.smooth(0.82, 1.0, t1) * 0.9) if ember else 0.0
            rb.quad(ps, [c] * 4, [(1.0, 1.0, g)] * 4, [(0.0, abs(a0)), (0.0, abs(a1)), (0.0, abs(a1)), (0.0, abs(a0))])


def clump_tex(rb, rng, W, H, kind):
    """A whole tuft seen from the side: curved, tapering blades fanning out of one root, each a strip of 6 rows with a midrib
    (what a crossed-card clump of the game's grass shows; the Blender blades of the old 200-triangle clump, drawn into one texture).
    kind: tuft (broad), fine (thin, many), ember (ash grass, glowing tips), tall (sparse, tall, leaning)."""
    P = {"tuft": dict(n=30, w=(0.07, 0.11), h=(0.5, 1.0), lean=(0.0, 0.5), curl=(0.1, 0.4), col=(0.6, 0.62, 0.55)),
         "fine": dict(n=58, w=(0.035, 0.055), h=(0.4, 0.95), lean=(0.0, 0.55), curl=(0.2, 0.55), col=(0.6, 0.6, 0.52)),
         "ember": dict(n=26, w=(0.05, 0.08), h=(0.4, 0.95), lean=(0.0, 0.5), curl=(0.1, 0.4), col=(0.12, 0.11, 0.1)),
         "tall": dict(n=20, w=(0.05, 0.075), h=(0.55, 1.0), lean=(0.05, 0.4), curl=(0.15, 0.45), col=(0.6, 0.62, 0.55))}[kind]
    ember = kind == "ember"
    by = -H * 0.5 + H * 0.01
    n = P["n"]
    for i in range(n):
        f = (i + rng.random() * 0.8) / n * 2 - 1                     # root across the cell's width
        rx = f * W * 0.36
        hh = rng.uniform(*P["h"]) * H * (1.0 - 0.35 * abs(f))        # the middle taller
        side = 1.0 if rx >= 0 else -1.0
        lean = rng.uniform(*P["lean"]) * side * H * 0.3 + rng.uniform(-0.05, 0.05) * H
        curl = rng.uniform(*P["curl"]) * H * 0.35 * (side if rng.random() < 0.7 else -side)
        w0 = rng.uniform(*P["w"]) * W * 0.5
        depth = rng.uniform(-0.01, 0.01) * W
        shade = rng.uniform(0.75, 1.15)
        rows = 6
        pts = []
        for r in range(rows + 1):
            t = r / rows
            pts.append((rx + lean * t * t + curl * t ** 3, by + hh * t, t))
        for r in range(rows):
            (x0, y0, t0), (x1, y1, t1) = pts[r], pts[r + 1]
            hw0 = w0 * (1.0 - t0 ** 1.5) + 0.0015 * W
            hw1 = w0 * (1.0 - t1 ** 1.5) + 0.0015 * W
            tip = F.smooth(0.6, 1.0, t1)
            base = F.smooth(0.0, 0.5, t1)
            dry = (0.62, 0.58, 0.45) if not ember else (0.03, 0.02, 0.02)
            c = F.mixc(tuple(k * shade * (0.45 + 0.55 * base) for k in P["col"]), dry, tip * (0.3 if not ember else 0.7))
            g = (F.smooth(0.8, 1.0, t1) * 0.9) if ember else 0.0
            for a0, a1 in ((-1.0, 0.0), (0.0, 1.0)):
                ps = [Vector((x0 + a0 * hw0, y0, depth)), Vector((x0 + a1 * hw0, y0, depth)),
                      Vector((x1 + a1 * hw1, y1, depth)), Vector((x1 + a0 * hw1, y1, depth))]
                rb.quad(ps, [c] * 4, [(1.0, 1.0, g)] * 4, [(0.0, abs(a0)), (0.0, abs(a1)), (0.0, abs(a1)), (0.0, abs(a0))])


def panicle(rb, rng, W, H, cols, glow=0.0, spikelet=0.025):
    base = Vector((0, -H * 0.5 + 0.005, 0))
    main = twig_path(rng, base, (0, 1, 0), H * 0.95, 14, 0.2)
    tube(rb, main, W * 0.015, W * 0.005, (0.18, 0.14, 0.06), 4)
    for k in range(3, len(main)):
        dd = (main[min(k + 1, len(main) - 1)] - main[k - 1]).normalized()
        for s in (-1, 1):
            br = twig_path(rng, main[k], (dd * 0.6 + Vector((-dd.y, dd.x, 0)) * s).normalized(), W * 0.35 * (1.1 - k / len(main)), 4, 0.4)
            tube(rb, br, W * 0.006, W * 0.003, (0.16, 0.12, 0.05), 3)
            for q in br[1:]:
                ld = (dd + Vector((rng.uniform(-0.4, 0.4), 0, 0))).normalized()
                L = H * spikelet * rng.uniform(0.8, 1.3)
                g = glow if rng.random() < 0.35 else 0.0
                leaf(rb, q, ld, Vector((0, 0, 1)), L, 0.3 * L, ovate, jit(rng, rng.choice(cols), 0.15), rng, fold=0.2, curl=0.0,
                     n=3, glow=g, tr=0.6)


def build_leaf_cell(name, S, rng):
    rb = RB()
    bark = (0.045, 0.032, 0.025)
    if name in ("oak", "copper"):
        cols = [(0.022, 0.075, 0.03), (0.035, 0.1, 0.035), (0.02, 0.065, 0.045), (0.06, 0.085, 0.022)] if name == "oak" else \
               [(0.2, 0.04, 0.015), (0.26, 0.1, 0.015), (0.13, 0.025, 0.03), (0.3, 0.16, 0.02)]
        leafy_shoot(rb, rng, S, leaf_shape=lobed(4.5), leaf_len=0.165, leaf_w=0.36, cols=cols, bark=bark, n_side=7, per=8,
                    rosette=True, fold=0.3, curl=0.2, holes=0.02, sub=2)
    elif name in ("birch", "goldbirch"):
        cols = [(0.05, 0.1, 0.025), (0.035, 0.085, 0.04), (0.07, 0.1, 0.02)] if name == "birch" else \
               [(0.32, 0.2, 0.02), (0.24, 0.13, 0.015), (0.36, 0.26, 0.04)]
        leafy_shoot(rb, rng, S, leaf_shape=serrate(ovate, 16, 0.1), leaf_len=0.08, leaf_w=0.62, cols=cols,
                    bark=(0.06, 0.035, 0.03), n_side=8, per=12, droop=0.9, fold=0.2, curl=0.1, sub=1)
    elif name == "pine":
        needles(rb, rng, S, [(0.012, 0.05, 0.04), (0.02, 0.065, 0.045), (0.01, 0.04, 0.045)], (0.07, 0.035, 0.022), n_len=0.15, density=210, nw=0.05)
    elif name == "willow":
        strands(rb, rng, S, [(0.05, 0.09, 0.06), (0.06, 0.1, 0.05), (0.04, 0.085, 0.075)], n=24, leafy=(0.1, (0.07, 0.06, 0.03)))
    elif name == "lantern":
        leafy_shoot(rb, rng, S, leaf_shape=ovate, leaf_len=0.06, leaf_w=0.75, cols=[(0.03, 0.09, 0.07), (0.04, 0.1, 0.08)],
                    bark=bark, n_side=7, per=10, droop=0.5, sub=1, berry=(0.85, 5, 0.018, [(0.35, 0.9, 0.85)], 1.0))
    elif name == "cypress":
        scale_spray(rb, rng, S, [(0.018, 0.075, 0.05), (0.025, 0.085, 0.055), (0.014, 0.065, 0.06)], bark)
    elif name == "yew":
        needles(rb, rng, S, [(0.006, 0.03, 0.016), (0.01, 0.036, 0.02)], (0.09, 0.03, 0.025), n_len=0.05, density=260, two_rank=True, nw=0.14,
                glow_dots=(0.012, 3, (0.4, 0.02, 0.02), 0.0))
    elif name == "thorn":
        leafy_shoot(rb, rng, S, leaf_shape=lobed(2.5), leaf_len=0.05, leaf_w=0.7, cols=[(0.025, 0.07, 0.03), (0.04, 0.08, 0.025)],
                    bark=(0.05, 0.04, 0.035), n_side=8, per=10, sub=1, thorns=0.25, berry=(0.8, 6, 0.012, [(0.32, 0.015, 0.02), (0.22, 0.01, 0.015)]))
    elif name == "russet":
        leafy_shoot(rb, rng, S, leaf_shape=lobed(3), leaf_len=0.09, leaf_w=0.45, cols=[(0.2, 0.05, 0.012), (0.12, 0.03, 0.01), (0.24, 0.1, 0.015)],
                    bark=(0.015, 0.013, 0.012), n_side=4, per=3, rosette=True, fold=0.6, curl=0.5, holes=0.12, glow=0.35)
    elif name == "deadtwig":
        bare_twigs(rb, rng, S, (0.07, 0.065, 0.06), 4)
    elif name == "hangmoss":
        strands(rb, rng, S, [(0.2, 0.25, 0.22), (0.16, 0.22, 0.21), (0.24, 0.26, 0.2)], n=110, glow=0.45, thin=0.3)
    elif name == "shrub":
        leafy_shoot(rb, rng, S, leaf_shape=ovate, leaf_len=0.07, leaf_w=0.5, cols=[(0.012, 0.05, 0.022), (0.02, 0.06, 0.03), (0.01, 0.045, 0.035)],
                    bark=bark, n_side=8, per=12, sub=1, fold=0.35, curl=0.25, berry=(0.6, 7, 0.011, [(0.06, 0.03, 0.22), (0.1, 0.03, 0.18)]))
    elif name == "bramble":
        leafy_shoot(rb, rng, S, leaf_shape=serrate(ovate, 12, 0.18), leaf_len=0.08, leaf_w=0.62,
                    cols=[(0.02, 0.055, 0.02), (0.035, 0.05, 0.015), (0.05, 0.03, 0.02)], bark=(0.12, 0.03, 0.05), n_side=7, per=9, sub=1,
                    thorns=0.4, droop=0.4, berry=(0.85, 9, 0.011, [(0.02, 0.005, 0.03), (0.3, 0.02, 0.03), (0.03, 0.0, 0.02)]))
    elif name == "gorse":
        needles(rb, rng, S, [(0.03, 0.07, 0.025), (0.025, 0.06, 0.03)], (0.06, 0.05, 0.03), n_len=0.055, density=240, spread=1.2,
                nw=0.12, glow_dots=(0.016, 12, (0.55, 0.38, 0.015), 0.0))
    else:
        raise SystemExit("no cell " + name)
    return rb


def build_ground_cell(name, W, H, rng):
    rb = RB()
    if name == "fern":
        frond(rb, rng, W, H, [(0.02, 0.085, 0.03), (0.03, 0.1, 0.025), (0.015, 0.07, 0.04)], (0.04, 0.06, 0.02))
    elif name == "bracken":
        frond(rb, rng, W, H, [(0.2, 0.07, 0.015), (0.26, 0.11, 0.02), (0.14, 0.05, 0.015)], (0.12, 0.05, 0.02))
    elif name == "heather":
        heather_spray(rb, rng, W, H, [(0.02, 0.05, 0.025), (0.03, 0.045, 0.02)], (0.13, 0.03, 0.2))
    elif name == "ling":
        heather_spray(rb, rng, W, H, [(0.025, 0.05, 0.03)], (0.34, 0.12, 0.24))
    elif name == "blade":
        blade_tex(rb, W, H, (0.6, 0.62, 0.55))
    elif name == "ashblade":
        blade_tex(rb, W, H, (0.06, 0.055, 0.05), ember=True)
    elif name in ("tuft", "finetuft", "embertuft", "talltuft"):
        clump_tex(rb, rng, W, H, {"tuft": "tuft", "finetuft": "fine", "embertuft": "ember", "talltuft": "tall"}[name])
    elif name == "panicle":
        panicle(rb, rng, W, H, [(0.28, 0.2, 0.07), (0.22, 0.15, 0.06), (0.3, 0.24, 0.1)])
    elif name == "sedgehead":
        panicle(rb, rng, W, H, [(0.1, 0.07, 0.03), (0.08, 0.06, 0.03)], glow=0.9, spikelet=0.05)
    else:
        raise SystemExit("no cell " + name)
    return rb


def build_floor_cell(name, W, H, rng):
    """The floor atlas's cells. `flowers` stands on the cell's bottom edge (an upright card); the rest lie flat, seen from above, the
    cell's middle the patch's middle (their cards lie on the ground)."""
    rb = RB()
    up = Vector((0, 0, 1))
    if name == "flowers":
        base = Vector((0, -H * 0.5 + 0.004, 0))
        heads = [(0.62, 0.5, 0.06), (0.55, 0.12, 0.28), (0.6, 0.55, 0.12), (0.48, 0.46, 0.4), (0.42, 0.08, 0.06)]
        for s_ in range(9):
            d = Vector((rng.uniform(-0.55, 0.55), 1, rng.uniform(-0.2, 0.2))).normalized()
            q = twig_path(rng, base + Vector((rng.uniform(-0.03, 0.03), 0, 0)), d, H * rng.uniform(0.45, 0.9), 8, 0.35)
            tube(rb, q, W * 0.008, W * 0.005, (0.04, 0.08, 0.03), 4, tr=(0.5, 0.0, 0.0))
            for k in range(2, len(q) - 2, 2):                                    # a few narrow leaves up the stem
                dd = (q[k + 1] - q[k - 1]).normalized()
                sd = 1 if k % 4 == 0 else -1
                ld = (dd * 0.6 + Vector((sd, 0.0, 0.25))).normalized()
                leaf(rb, q[k], ld, up, W * 0.12, W * 0.025, lanceolate, jit(rng, (0.04, 0.09, 0.03), 0.15), rng, fold=0.3, curl=0.1, n=4)
            top = q[-1]
            col = jit(rng, rng.choice(heads), 0.12)
            np_ = rng.choice((5, 6, 8))
            pr = W * rng.uniform(0.035, 0.055)
            for j in range(np_):
                a = 2 * math.pi * j / np_ + rng.uniform(-0.1, 0.1)
                pd = Vector((math.cos(a), math.sin(a), 0.35)).normalized()
                leaf(rb, top, pd, up, pr, pr * 0.45, ovate, col, rng, fold=0.2, curl=-0.15, n=4, tr=0.9)
            sphere(rb, top + Vector((0, 0, 0.004)), pr * 0.28, (0.5, 0.36, 0.05), seg=8)
    elif name == "litter":
        browns = [(0.2, 0.09, 0.03), (0.28, 0.14, 0.04), (0.14, 0.08, 0.04), (0.3, 0.2, 0.07), (0.12, 0.05, 0.03)]
        for i in range(58):
            c = Vector((rng.uniform(-W * 0.42, W * 0.42), rng.uniform(-H * 0.42, H * 0.42), 0.002 * i))
            a = rng.uniform(0, 2 * math.pi)
            L = W * rng.uniform(0.07, 0.13)
            shape = rng.choice((ovate, lanceolate, lobed(5)))
            leaf(rb, c, Vector((math.cos(a), math.sin(a), 0)), up, L, L * rng.uniform(0.3, 0.5), shape, jit(rng, rng.choice(browns), 0.2), rng,
                 fold=0.15, curl=rng.uniform(-0.15, 0.25), n=6, tr=0.4, holes=0.015)
        for i in range(6):                                                       # twigs
            c = Vector((rng.uniform(-W * 0.35, W * 0.35), rng.uniform(-H * 0.35, H * 0.35), 0.08))
            a = rng.uniform(0, 2 * math.pi)
            dv = Vector((math.cos(a), math.sin(a), 0))
            tube(rb, [c, c + dv * W * 0.12 + Vector((0, 0, 0.002)), c + dv * W * rng.uniform(0.2, 0.3)], W * 0.007, W * 0.004, (0.07, 0.045, 0.03), 4)
    elif name == "moss":
        greens = [(0.05, 0.12, 0.03), (0.08, 0.15, 0.03), (0.04, 0.09, 0.04), (0.1, 0.13, 0.04)]
        for cu in range(9):                                                      # cushions of tiny fronds
            cc = Vector((rng.uniform(-W * 0.3, W * 0.3), rng.uniform(-H * 0.3, H * 0.3), 0))
            rr = W * rng.uniform(0.09, 0.17)
            g = rng.choice(greens)
            for i in range(int(rr * 2600)):
                a = rng.uniform(0, 2 * math.pi)
                d_ = math.sqrt(rng.random()) * rr
                p = cc + Vector((math.cos(a) * d_, math.sin(a) * d_, (1 - (d_ / rr) ** 2) * rr * 0.45))
                sphere(rb, p, W * rng.uniform(0.011, 0.02), jit(rng, g, 0.25), tr=(0.3, 1.0, 0.0), seg=6)
        for i in range(14):                                                      # a few sporophyte stalks, seen from above as dots
            p = Vector((rng.uniform(-W * 0.35, W * 0.35), rng.uniform(-H * 0.35, H * 0.35), W * 0.09))
            sphere(rb, p, W * 0.006, (0.22, 0.12, 0.04), seg=6)
    elif name == "ash":
        greys = [(0.17, 0.16, 0.155), (0.24, 0.23, 0.22), (0.12, 0.115, 0.11), (0.3, 0.29, 0.28)]
        for i in range(130):                                                     # flakes and crusts of ash, curled at the edge
            c = Vector((rng.uniform(-W * 0.44, W * 0.44), rng.uniform(-H * 0.44, H * 0.44), 0.001 * i))
            a = rng.uniform(0, 2 * math.pi)
            L = W * rng.uniform(0.025, 0.07)
            leaf(rb, c, Vector((math.cos(a), math.sin(a), 0)), up, L, L * rng.uniform(0.6, 1.0), ovate, jit(rng, rng.choice(greys), 0.2), rng,
                 fold=0.05, curl=-0.2, n=4, tr=0.0)
        for i in range(9):                                                       # a few live cinders, glowing
            p = Vector((rng.uniform(-W * 0.35, W * 0.35), rng.uniform(-H * 0.35, H * 0.35), 0.09))
            sphere(rb, p, W * rng.uniform(0.008, 0.016), (0.4, 0.12, 0.03), tr=(0.0, 1.0, 1.0), seg=8)
    else:
        raise SystemExit("no floor cell " + name)
    return rb


# --- passes ----------------------------------------------------------------------------------------------------------

def _node(nt, kind, **kw):
    n = nt.nodes.new(kind)
    for k, v in kw.items():
        setattr(n, k, v)
    return n


def pass_material(which, zlo, zhi):
    m = bpy.data.materials.new("pass_" + which)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        if nd.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(nd)
    out = next(nd for nd in nt.nodes if nd.type == "OUTPUT_MATERIAL")
    em = _node(nt, "ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs[0])
    col = _node(nt, "ShaderNodeVertexColor", layer_name="Col")
    tr = _node(nt, "ShaderNodeVertexColor", layer_name="Tr")
    trs = _node(nt, "ShaderNodeSeparateColor")
    nt.links.new(tr.outputs[0], trs.inputs[0])
    uv = _node(nt, "ShaderNodeUVMap", uv_map="LUV")
    xyz = _node(nt, "ShaderNodeSeparateXYZ")
    nt.links.new(uv.outputs[0], xyz.inputs[0])

    def math_(op, a, b=None, c=None):
        n = _node(nt, "ShaderNodeMath", operation=op)
        for i, x in enumerate((a, b, c)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                n.inputs[i].default_value = x
            else:
                nt.links.new(x, n.inputs[i])
        return n.outputs[0]

    # veins: the midrib (|v| small) and laterals running out and forward, on leaves only (Tr.g)
    u = xyz.outputs[0]
    v = xyz.outputs[1]
    mid = math_("SUBTRACT", 1.0, math_("MINIMUM", math_("DIVIDE", v, 0.07), 1.0))
    lat = math_("FRACT", math_("SUBTRACT", math_("MULTIPLY", u, 9.0), math_("MULTIPLY", v, 1.6)))
    latv = math_("SUBTRACT", 1.0, math_("MINIMUM", math_("DIVIDE", math_("ABSOLUTE", math_("SUBTRACT", lat, 0.5)), 0.08), 1.0))
    latv = math_("MULTIPLY", math_("SUBTRACT", 1.0, math_("ABSOLUTE", math_("SUBTRACT", lat, 0.5))), 0.0) if False else latv
    vein = math_("MULTIPLY", math_("MAXIMUM", mid, math_("MULTIPLY", latv, math_("SUBTRACT", 1.0, v))), trs.outputs[1])
    if which == "albedo":
        edge = math_("MULTIPLY", math_("SUBTRACT", 1.0, math_("MULTIPLY", math_("POWER", v, 4.0), 0.3)), math_("ADD", 1.0, math_("MULTIPLY", vein, 0.45)))
        mix = _node(nt, "ShaderNodeVectorMath", operation="SCALE")
        nt.links.new(col.outputs[0], mix.inputs[0])
        nt.links.new(edge, mix.inputs["Scale"])
        nt.links.new(mix.outputs[0], em.inputs[0])
    elif which == "normal":
        bump = _node(nt, "ShaderNodeBump", invert=False)
        bump.inputs["Strength"].default_value = 0.35
        bump.inputs["Distance"].default_value = 0.002
        nt.links.new(math_("SUBTRACT", 0.0, vein), bump.inputs["Height"])
        geo = _node(nt, "ShaderNodeNewGeometry")
        # face the camera: a back face shows its back, flip it
        sgn = math_("MULTIPLY_ADD", geo.outputs["Backfacing"], -2.0, 1.0)
        sc = _node(nt, "ShaderNodeVectorMath", operation="SCALE")
        nt.links.new(bump.outputs[0], sc.inputs[0])
        nt.links.new(sgn, sc.inputs["Scale"])
        half = _node(nt, "ShaderNodeVectorMath", operation="MULTIPLY_ADD")
        nt.links.new(sc.outputs[0], half.inputs[0])
        half.inputs[1].default_value = (0.5, 0.5, 0.5)
        half.inputs[2].default_value = (0.5, 0.5, 0.5)
        nt.links.new(half.outputs[0], em.inputs[0])
    else:
        geo = _node(nt, "ShaderNodeNewGeometry")
        pz = _node(nt, "ShaderNodeSeparateXYZ")
        nt.links.new(geo.outputs["Position"], pz.inputs[0])
        mr = _node(nt, "ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = zlo
        mr.inputs["From Max"].default_value = zhi
        nt.links.new(pz.outputs[2], mr.inputs["Value"])
        cc = _node(nt, "ShaderNodeCombineColor")
        nt.links.new(trs.outputs[0], cc.inputs[0])
        nt.links.new(mr.outputs[0], cc.inputs[1])
        nt.links.new(trs.outputs[2], cc.inputs[2])
        nt.links.new(cc.outputs[0], em.inputs[0])
    return m


def render_cell(atlas, cell):
    size, cols, rows, cw, ch = ATLASES[atlas]
    if atlas == "ground":
        cw, ch = ground_px(cell)[2:]
    F.reset()
    sc = F.cycles(16)
    sc.cycles.filter_width = 1.2
    sc.cycles.max_bounces = 0
    F.view(sc, "Raw")                        # data passes: no display transform (the PNGs carry linear values)
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "16"
    rng = random.Random(7919 * (cell + 1) + (0 if atlas == "leaf" else 50021))
    if atlas == "leaf":
        name, S = LEAF[cell]
        rb = build_leaf_cell(name, S, rng)
        W, H = S, S
    elif atlas == "floor":
        name, W, H = FLOOR[cell]
        rb = build_floor_cell(name, W, H, rng)
    else:
        name, W, H = GROUND[cell]
        rb = build_ground_cell(name, W, H, rng)
    # fit the branchlet inside its cell with a margin (a leaf cut by the cell's edge is a straight edge on every card), its pivot
    # staying at the bottom centre
    if rb.v and not (atlas == "floor" and name != "flowers"):
        by = -H * 0.5
        mx = max(abs(v[0]) for v in rb.v)
        my = max(v[1] for v in rb.v) - by
        k = min(1.0, (W * 0.5 * 0.96) / max(mx, 1e-4), (H * 0.97) / max(my, 1e-4))
        if k < 1.0:
            rb.v = [(v[0] * k, by + (v[1] - by) * k, v[2] * k) for v in rb.v]
    ob = rb.build("Cell_" + name)
    zs = [v[2] for v in rb.v] or [0.0]
    zlo, zhi = min(zs), max(zs) + 1e-4
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(W, H)
    cam.location = (0, 0, 5)
    cam.data.clip_end = 20
    sc.render.resolution_x, sc.render.resolution_y = cw, ch
    if cw != ch:
        cam.data.sensor_fit = "VERTICAL"
    out = {}
    for which in ("albedo", "normal", "trans"):
        ob.data.materials.clear()
        ob.data.materials.append(pass_material(which, zlo, zhi))
        p = os.path.join(F.CELLS, "%s_%02d_%s.png" % (atlas, cell, which))
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        out[which] = p
    print("FLORA cell", atlas, cell, name, "tris", sum(len(f) - 2 for f in rb.f))


def assemble(atlas):
    size, cols, rows, cw, ch = ATLASES[atlas]
    F.reset()
    H_ = GROUND_H if atlas == "ground" else rows * ch
    A = np.zeros((H_, cols * cw, 4), np.float32)
    N = np.zeros((H_, cols * cw, 3), np.float32)
    T = np.zeros((H_, cols * cw, 3), np.float32)
    n = cols * rows if atlas != "ground" else 12
    for c in range(n):
        pa = os.path.join(F.CELLS, "%s_%02d_albedo.png" % (atlas, c))
        if not os.path.exists(pa):
            print("FLORA missing cell", atlas, c)
            continue
        alb = F.load_png(pa)
        nrm = F.load_png(os.path.join(F.CELLS, "%s_%02d_normal.png" % (atlas, c)))
        trn = F.load_png(os.path.join(F.CELLS, "%s_%02d_trans.png" % (atlas, c)))
        a = alb[..., 3]
        cov = np.maximum(a, 1e-4)[..., None]
        rgb = np.clip(alb[..., :3] / cov, 0, 1)                      # (the transparent film premultiplies)
        rgb = F.dilate(rgb, a, 40) ** (1 / 2.2)
        nn = np.clip(nrm[..., :3] / cov, 0, 1)
        nn = F.dilate(nn, a, 40)
        tt = np.clip(trn[..., :3] / cov, 0, 1)
        tt = F.dilate(tt, a, 40)
        tt[..., 1] = 0.35 + 0.65 * tt[..., 1]                       # depth -> occlusion: the back of the branchlet darker
        # soft alpha: a slight shoulder so the 0.42 scissor keeps the modelled outline and the edge stays soft
        a2 = np.clip(a * 1.12, 0, 1)
        y0 = (c // cols) * ch
        x0 = (c % cols) * cw
        wc, hc = cw, ch
        if atlas == "ground":
            x0, y0, wc, hc = ground_px(c)
        A[y0:y0 + hc, x0:x0 + wc, :3] = rgb
        A[y0:y0 + hc, x0:x0 + wc, 3] = a2
        N[y0:y0 + hc, x0:x0 + wc] = nn
        T[y0:y0 + hc, x0:x0 + wc] = tt
    F.save_png(os.path.join(F.TEX, "flora_%s_albedo.png" % atlas), A, True)
    F.save_png(os.path.join(F.TEX, "flora_%s_normal.png" % atlas), N, False)
    F.save_png(os.path.join(F.TEX, "flora_%s_trans.png" % atlas), T, False)
    print("FLORA atlas", atlas, A.shape)


def sheet(atlas):
    """The assembled atlas over a dark ground and lit with its own normals, for the eye (review)."""
    F.reset()
    A = F.load_png(os.path.join(F.TEX, "flora_%s_albedo.png" % atlas))
    N = F.load_png(os.path.join(F.TEX, "flora_%s_normal.png" % atlas))
    T = F.load_png(os.path.join(F.TEX, "flora_%s_trans.png" % atlas))
    alb = A[..., :3] ** 2.2
    n = N[..., :3] * 2 - 1
    L = np.array([-0.4, 0.5, 0.75])
    L /= np.linalg.norm(L)
    lit = np.clip((n * L).sum(axis=2), 0, 1)[..., None]
    shade = alb * (0.15 + 2.4 * lit) * T[..., 1:2] + T[..., 2:3] * np.array([0.4, 1.0, 0.8]) * 1.5
    bg = np.array([0.012, 0.015, 0.03])
    a = (A[..., 3:4] > 0.42).astype(np.float32)
    img = (shade * a + bg * (1 - a)) ** (1 / 2.2)
    out = os.path.join(F.REVIEW, "atlas_%s.png" % atlas)
    F.save_png(out, np.clip(img, 0, 1), False)
    print("FLORA review", out)


if __name__ == "__main__":
    a = F.args()
    atlas = a.get("atlas", "leaf")
    st = a.get("stage", "cell")
    if st == "cell":
        for c in str(a.get("cell", "0")).split(","):
            render_cell(atlas, int(c))
    elif st == "assemble":
        assemble(atlas)
    else:
        sheet(atlas)
