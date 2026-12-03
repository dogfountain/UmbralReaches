"""The wanderer's coat below the belt, rebuilt (W30/W96; Luke, 2 Dec: "at the bottom of the robe why does it triangle", "should it not
be straight down, vertical, then a horizontal strip", "why does the entire vertical middle of the robe look weird, should it not be a
straight hem instead of some parts open?"; then: a wrap-over front, not a sealed tube).

What it was: the outer cloth stopped at 0.33 m; under it hung a hem band (0.06-0.22 m), two trim strips, a dagged teeth piece and
the lining, each its own piece, their lowest edge anywhere between 0.03 and 0.19 m; the fronts were one sheet cut open and bent
over each other (clothfix rounds 6-10), the trim baked in hundreds of small islands.

What this makes of G_Coat (and, coarser, of its two levels of detail), from the belt down:
  * ONE sheet of cloth, cut under the belt (ZTOP, hidden by it) and sewn to the coat above vertex for vertex: it starts at the
    outer (his left) front's edge, a straight vertical line X_EDGE right of the centre front, goes round his left, the back and his
    right, and ends OVERLAP further on UNDER the outer front (the inner front lies GAP inside it): a wrap-over front, closed to
    the eye, free to part when the legs spread (core/anim/robe_grid.gd lays its columns from one edge to the other);
  * the same silhouette: the sheet lies on the old outer cloth (rays from outside, its gathered folds kept) at the sides and the
    back, on a smooth symmetric front in place of the old bent-over fronts, and falls straight from 0.36 m to a LEVEL hem at HEM;
  * a straight gold band BAND high whose lower edge is the hem, and one straight vertical band BAND wide down the outer front's
    edge, centred on the centre front, ending on the hem band at a right angle. Both are faces of the sheet itself (no layer to
    poke through) on new, unstretched texels: two rows of four runes made from the trims' own source (art/blender/wanderer/tex/
    trim.png, tinted as the trim material tints it) and one patch of the old skirt's own wool, unrolled (albedo, ORM, emission;
    the normal flat as the bake's is), put into free places of the cloth atlas. A band is cut at every fourth rune and its pieces
    take the two rows in turn; the wool's patch is laid in gores, every other one mirrored (no seam to see);
  * skin weights taken from the old cloth where each new vertex lies (at most four, normalised); UV2 (the weave) as clothfix makes it.
The levels of detail are not decimated skirts: stage_lods cuts each level's skirt off and lods() hangs every 2nd / 4th column and
row of this one under it (same places, same texels, same weights).

    tools/blender/run_guarded.sh blender -b --python tools/blender/wanderer_aaa.py -- --stage skirt,coat
then tools/blender/aaa/wanderer_hoodfix.py as after every export (stage coat leaves the hood alone; a second run changes nothing).
Idempotent: a rebuilt coat carries clothfix_skirt and its grid (the sk_col / sk_row / sk_s attributes); the tiles are kept as small PNGs
beside the atlas (textures/aaa_wanderer/skirt/) and stamped again after any re-bake.
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

VERSION = 1
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
if not os.path.isdir(os.path.join(ROOT, "art", "blender")):               # (a working copy outside the repo)
    ROOT = os.environ.get("UMBRAL_ROOT", "/Users/luke/Developer/UmbralReaches")
TEXD = os.path.join(ROOT, "art", "blender", "textures", "aaa_wanderer")
TRIM_SRC = os.path.join(ROOT, "art", "blender", "wanderer", "tex", "trim.png")

BAND = 0.10                 # m: the hem band's height and the front band's width (the old hem band's; the old double front band's)
STEP = BAND / 3.0           # m: a row of the sheet (the bands are three rows / four columns)
HEM = 0.08                  # m: the hem, level (the old lowest edge ran 0.03-0.19, 0.10 on average; the feet show under it)
ROWS = 30                   # rows of quads: HEM .. ZSKIRT
ZSKIRT = HEM + ROWS * STEP  # 1.08: the sheet's own top row
ZTOP = 1.09                 # m: the old coat is cut here, under the belt (1.06-1.11); a strip of triangles sews the two
CS = 0.025                  # m: a column at the hem (the bands' tiles are 8 columns: four runes)
X_EDGE = -BAND * 0.5        # m: the outer front's edge, a vertical line (his left front lies over his right)
OVERLAP = 0.11              # m: the inner front goes on this far under the outer one
GAP = 0.018                 # m: the inner front under the outer (at the belt GAP_TOP)
GAP_TOP = 0.008
RAMP = 0.12                 # m of cloth over which the inner front dips under
Z_EXT = 0.36                # m: under this the sheet falls straight (the old cloth ended at 0.33 in loose pieces)
EXT_D = 0.12                # m: its flare dies out over this
FRONT = (0.5, 0.8)          # rad from the centre front: all the smooth symmetric front inside, all the old cloth outside
WEAVE_TILE = 0.30
KT = 720                    # samples round him
LEVELS = {"": 1, "_LOD1": 2, "_LOD2": 4}     # every n-th column (LOD2: every 6th row; see _rows)
# the tiles in the cloth atlas (2048 px; x, y from the bottom-left as Blender has it; w, h): free once the old skirt is gone
ATLAS = 2048
TRIM_PX = 92                # the band's width in texels (a rune: half of it)
TILE_TRIM = ((787, 393, 184, 92), (858, 1303, 184, 92))
TILE_CLOTH = (188, 42, 291, 237)     # the wool, lying on its side: 291 texels up the cloth (x), 237 across it (y)
CLOTH_PXM = 291 / (ZTOP + 0.01 - (HEM + BAND))     # px per m (the patch: band top .. just over the cut)
CLOTH_AT = 2.25             # rad: the old skirt's meridian the patch is unrolled about (his back left: clean cloth)
GORE = 28                   # columns of the hem to a gore (0.70 m; the patch is 0.72 m wide there)
MAPS = ("albedo", "orm", "emit", "normal")
# the trim as its material makes it (wanderer_aaa.py stage_mats): colour x TRIM_TINT, emission TRIM_GLOW x alpha x 0.55,
# roughness 1.0 .. 0.48 by its brightness
TRIM_TINT = (0.50, 0.40, 0.24)
TRIM_GLOW = (1.0, 0.6, 0.24)


def _hips():
    arm = bpy.data.objects["UmbralHumanoid"]
    h = arm.matrix_world @ arm.data.bones["Hips"].head_local
    return h.x, h.y


def _smooth(e0, e1, x):
    t = np.clip((np.asarray(x, float) - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _blur(a, sigma):
    """circular Gaussian along the last axis (sigma in samples)"""
    if sigma <= 0:
        return a
    n = a.shape[-1]
    k = np.exp(-0.5 * (np.minimum(np.arange(n), n - np.arange(n)) / sigma) ** 2)
    return np.real(np.fft.ifft(np.fft.fft(a, axis=-1) * np.fft.fft(k / k.sum()), axis=-1))


def _rows(level):
    """the rows (indices into the full grid 0..ROWS) a level keeps: the hem, the band's top, the front band's tile joints"""
    if level == 1:
        return list(range(ROWS + 1))
    if level == 2:
        return [0, 3] + list(range(5, ROWS, 2)) + [ROWS]
    return [0, 3] + list(range(9, ROWS + 1, 6)) + [ROWS]


# ---------------------------------------------------------------------------------------------------------- the old cloth

class Old:
    """the coat as it was: its outward-facing cloth (rays, nearest points), its UVs and weights"""

    def __init__(self, ob):
        self.ob = ob
        self.cx, self.cy = _hips()
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()
        self.bm = bm
        mw = ob.matrix_world
        self.W = [mw @ v.co for v in bm.verts]
        out = []
        for f in bm.faces:
            c = mw @ f.calc_center_median()
            rad = Vector((c.x - self.cx, c.y - self.cy, 0.0))
            if rad.length > 1e-6 and (mw.to_3x3() @ f.normal).dot(rad.normalized()) > 0.15:
                out.append(f)
        self.out = out
        self.tree = BVHTree.FromPolygons(self.W, [[v.index for v in f.verts] for f in out])
        # the outer cloth alone (the largest outward piece, welded by position): what the weights and the wool are taken from
        key = lambda v: (round(self.W[v.index].x * 5000), round(self.W[v.index].y * 5000), round(self.W[v.index].z * 5000))
        par = {}

        def find(a):
            while par.setdefault(a, a) != a:
                par[a] = par[par[a]]
                a = par[a]
            return a
        for f in out:
            ks = [key(v) for v in f.verts]
            for k in ks[1:]:
                par[find(ks[0])] = find(k)
        area = {}
        for f in out:
            r = find(key(f.verts[0]))
            area[r] = area.get(r, 0.0) + f.calc_area()
        big = max(area, key=area.get)
        self.shell = [f for f in out if find(key(f.verts[0])) == big]
        self.stree = BVHTree.FromPolygons(self.W, [[v.index for v in f.verts] for f in self.shell])
        self.uvl = bm.loops.layers.uv["UVMap"]
        self.dl = bm.verts.layers.deform.verify()

    def radius(self, th, z):
        """the outermost cloth along the ray in from outside at angle th (0 his front, + his left) and height z; nan: none"""
        d = Vector((math.sin(th), -math.cos(th), 0.0))
        hit = self.tree.ray_cast(Vector((self.cx, self.cy, z)) + d * 1.5, -d, 1.5)
        return 1.5 - hit[3] if hit[0] is not None else float("nan")

    def hit_uv(self, th, z):
        """the old atlas' texel (u, v) where the ray in from outside at (th, z) meets the cloth; None: no cloth"""
        d = Vector((math.sin(th), -math.cos(th), 0.0))
        loc, _n, fi, _dist = self.tree.ray_cast(Vector((self.cx, self.cy, z)) + d * 1.5, -d, 1.5)
        if loc is None:
            return None
        f = self.out[fi]
        a, b, c = (self.W[v.index] for v in f.verts)
        v0, v1, v2 = b - a, c - a, loc - a
        d00, d01, d11, d20, d21 = v0.dot(v0), v0.dot(v1), v1.dot(v1), v2.dot(v0), v2.dot(v1)
        den = d00 * d11 - d01 * d01
        if abs(den) < 1e-14:
            return None
        v = (d11 * d20 - d01 * d21) / den
        w = (d00 * d21 - d01 * d20) / den
        u = Vector((0.0, 0.0))
        for l, k in zip(f.loops, (1.0 - v - w, v, w)):
            u += l[self.uvl].uv * k
        return u.x, u.y

    def near(self, p):
        """the outer cloth's face nearest p and p's barycentric weights on it"""
        loc, _n, fi, _d = self.stree.find_nearest(p)
        f = self.shell[fi]
        a, b, c = (self.W[v.index] for v in f.verts)
        v0, v1, v2 = b - a, c - a, loc - a
        d00, d01, d11, d20, d21 = v0.dot(v0), v0.dot(v1), v1.dot(v1), v2.dot(v0), v2.dot(v1)
        den = d00 * d11 - d01 * d01
        if abs(den) < 1e-14:
            return f, (1.0, 0.0, 0.0)
        v = (d11 * d20 - d01 * d21) / den
        w = (d00 * d21 - d01 * d20) / den
        return f, (1.0 - v - w, v, w)

    def weights(self, p):
        f, bc = self.near(p)
        acc = {}
        for v, k in zip(f.verts, bc):
            for g, w in v[self.dl].items():
                acc[g] = acc.get(g, 0.0) + w * k
        top = sorted(acc.items(), key=lambda t: -t[1])[:4]
        s = sum(w for _g, w in top) or 1.0
        return {g: w / s for g, w in top if w / s > 1e-4}

    def uv(self, p):
        f, bc = self.near(p)
        u = Vector((0.0, 0.0))
        for l, k in zip(f.loops, bc):
            u += l[self.uvl].uv * k
        return u

    def free(self):
        self.bm.free()


def profile(old):
    """R[row 0..ROWS + 1][KT]: the sheet's outer surface (the last row at ZTOP), from the old cloth"""
    zs = [HEM + j * STEP for j in range(ROWS + 1)] + [ZTOP]
    th = (np.arange(KT) / KT) * 2.0 * math.pi
    th = np.where(th > math.pi, th - 2.0 * math.pi, th)

    def ring(z):
        r = np.array([old.radius(t, z) for t in th])
        bad = np.isnan(r)
        if not bad.all():                                 # a ray through a gap of the old cloth (a seam left open) lands on an
            ok = np.where(bad, np.nanmedian(r), r)        # inner layer: nothing lies deeper than the cloth round it
            n3 = np.stack([np.roll(ok, k) for k in range(-12, 13)])
            bad |= ok < np.median(n3, axis=0) - 0.02
        if bad.any():
            idx = np.arange(KT)
            r[bad] = np.interp(idx[bad], idx[~bad], r[~bad], period=KT)
        return r

    def front(r, zq):
        """the old fronts were bent over each other (the left 3.5 cm out, the right in): the outer of the two, mirrored and
        smoothed, inside FRONT[0], the old cloth as it is outside FRONT[1]"""
        sym = np.maximum(r, r[(-np.arange(KT)) % KT])
        sym = _blur(sym, 0.14 / (2.0 * math.pi / KT))
        w = _smooth(FRONT[1], FRONT[0], np.abs(th)) * float(_smooth(ZTOP, ZTOP - 0.12, zq))      # (as cut at the belt: sewn to it)
        return r * (1.0 - w) + sym * w
    ext = front(_blur(ring(Z_EXT), 2.4), Z_EXT)
    up = front(_blur(ring(Z_EXT + 0.16), 2.4), Z_EXT + 0.16)
    slope = np.clip(_blur(ext - up, 20.0) / 0.16, 0.0, 0.35)
    R = np.empty((len(zs), KT))
    for j, z in enumerate(zs):
        if z < Z_EXT:
            R[j] = ext + slope * EXT_D * (1.0 - math.exp(-(Z_EXT - z) / EXT_D))
        else:
            R[j] = front(_blur(ring(z), 2.4), z)
    # down each meridian: the old cloth's facets taken out (not the cut's row, the coat above is sewn to it)
    S = R.copy()
    for j in range(1, len(zs) - 2):
        S[j] = 0.25 * R[j - 1] + 0.5 * R[j] + 0.25 * R[j + 1]
    return S, th


# ---------------------------------------------------------------------------------------------------------- the sheet

def _path(Rrow, th, z, cx, cy):
    """one row of the sheet as a dense polyline: from the outer front's edge (x = X_EDGE) round his left, the back and his right
    to the inner front's edge, OVERLAP on under the outer; returns its points, their arc lengths and the arc where it passes
    under the outer edge"""
    o = np.argsort(th)
    ths, Rs = th[o], Rrow[o]
    rad = lambda a: np.interp((a + math.pi) % (2.0 * math.pi) - math.pi, ths, Rs, period=2.0 * math.pi)
    gap = GAP_TOP + (GAP - GAP_TOP) * float(_smooth(ZTOP, ZTOP - 0.15, z))
    a0 = 0.0
    for _ in range(8):                                   # the outer edge: x = X_EDGE on the outer surface
        a0 = math.asin(max(min(X_EDGE / float(rad(a0)), 0.99), -0.99))
    a1 = 0.0
    for _ in range(8):                                   # the inner edge: x = X_EDGE + OVERLAP on the inner surface
        a1 = math.asin(max(min((X_EDGE + OVERLAP) / (float(rad(a1)) - gap), 0.99), -0.99))
    n = 2400
    a = np.linspace(a0, 2.0 * math.pi + a1, n)
    r = rad(a)
    d = (a - (2.0 * math.pi + a0)) * r                   # m along the cloth past the outer edge's line (second time round)
    r = r - gap * _smooth(-RAMP, -0.015, d)
    P = np.stack([cx + r * np.sin(a), cy - r * np.cos(a), np.full(n, z)], axis=1)
    s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    under = float(np.interp(0.0, d, s))
    return P, s, under


def grid(R, th, cx, cy):
    """the sheet's vertices P[row][col] (row 0 the hem), each row's column arcs, the hem's length and where the cloth passes
    under the outer edge"""
    paths = [_path(R[j], th, HEM + j * STEP, cx, cy) for j in range(ROWS + 1)]
    L0 = paths[0][1][-1]
    ncol = int(math.ceil(L0 / CS - 1e-6)) + 1
    s0 = np.minimum(np.arange(ncol) * CS, L0)            # the hem's columns: CS apart, the last at the inner edge
    P = np.empty((ROWS + 1, ncol, 3))
    S = np.empty((ROWS + 1, ncol))
    for j, (pts, s, _u) in enumerate(paths):
        L = s[-1]
        sj = np.where(s0 <= BAND, s0, BAND + (s0 - BAND) * (L - BAND) / (L0 - BAND))     # the front band: the same width all the way up
        S[j] = sj
        for k in range(3):
            P[j, :, k] = np.interp(sj, s, pts[:, k])
    return P, S, [p[2] for p in paths]


def _trim_uv(tile, along, across):
    """a band's texel: `along` in tiles of four runes (0..1 within the tile), `across` 0 (its outer edge) .. 1"""
    x, y, w, h = TILE_TRIM[tile]
    return ((x + along * w) / ATLAS, (y + across * h) / ATLAS)


def _cloth_uv(s_frac, z):
    """the wool's texel: s_frac the place across the gore from its middle (texels, mirrored by the caller), z the height;
    the gore narrows upward with the skirt, so the texels are not squeezed (a fan, as the cloth is cut)"""
    x, y, w, h = TILE_CLOTH
    return ((x + (z - (HEM + BAND)) * CLOTH_PXM) / ATLAS, (y + h * 0.5 + s_frac) / ATLAS)


def _uv_at(i, j, S, cols, zone):
    """the UV of grid vertex (i, j) as a corner of a face of `zone` (('hem', tile) | ('front', tile) | ('cloth', gore))"""
    z = HEM + j * STEP
    if zone[0] == "hem":                                  # along the hem from the outer edge, runes upright
        return _trim_uv(zone[1] % 2, (S[0][i] - zone[1] * 2.0 * BAND) / (2.0 * BAND), (z - HEM) / BAND)
    if zone[0] == "front":                                # up the front from the hem band's top, the band's outer edge the sheet's
        return _trim_uv(zone[1] % 2, (z - (HEM + BAND) - zone[1] * 2.0 * BAND) / (2.0 * BAND), S[j][i] / BAND)
    g = zone[1]
    i0, i1 = 4 + g * GORE, min(4 + (g + 1) * GORE, cols - 1)
    mid = 0.5 * (S[j][i0] + S[j][4 + (g + 1) * GORE] if 4 + (g + 1) * GORE < cols else S[j][i0] * 2.0 + (S[j][i0 + 1] - S[j][i0]) * GORE)
    off = (S[j][i] - mid) * CLOTH_PXM
    return _cloth_uv(-off if g % 2 else off, z)


def _zone(i, j):
    """the zone of the quad whose lower-left corner is grid vertex (i, j) of the FULL grid"""
    if j < 3:
        return ("hem", i // 8)
    if i < 4:
        return ("front", (j - 3) // 6)
    return ("cloth", (i - 4) // GORE)


def build(coat, level=1, base=None):
    """G_Coat's skirt cut off and the sheet hung under it. level 1 measures the old cloth; a coarser level takes every `level`-th
    column (and _rows) of `base`, the rebuilt G_Coat."""
    cx, cy = _hips()
    me = coat.data
    if level == 1:
        old = Old(coat)
        R, th = profile(old)
        P, S, _under = grid(R, th, cx, cy)
        cols = P.shape[1]
        Wt = [[old.weights(Vector(P[j, i])) for i in range(cols)] for j in range(ROWS + 1)]
        names = [g.name for g in coat.vertex_groups]
        Wt = [[{names[g]: w for g, w in d.items()} for d in row] for row in Wt]
        old.free()
    else:
        P, S, Wt = read_grid(base)
        cols = P.shape[1]
    ci = [i for i in range(cols) if i % level == 0 or i == cols - 1]
    rj = _rows(level)
    bm = bmesh.new()
    bm.from_mesh(me)
    uvl = bm.loops.layers.uv["UVMap"]
    uv2 = bm.loops.layers.uv["UV2"]
    dl = bm.verts.layers.deform.verify()
    lc = bm.verts.layers.int.get("sk_col") or bm.verts.layers.int.new("sk_col")
    lr = bm.verts.layers.int.get("sk_row") or bm.verts.layers.int.new("sk_row")
    ls = bm.verts.layers.float.get("sk_s") or bm.verts.layers.float.new("sk_s")
    for v in bm.verts:
        v[lc] = v[lr] = -1
        v[ls] = 0.0
    inv = coat.matrix_world.inverted()
    mw = coat.matrix_world
    # the old coat cut under the belt: everything below goes (the cloth, its lining, the bands, the teeth, the panel)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=inv @ Vector((0, 0, ZTOP)),
                           plane_no=inv.to_3x3() @ Vector((0, 0, 1)), clear_inner=True)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    gi = {g.name: g.index for g in coat.vertex_groups}
    V = {}
    for j in rj:
        for i in ci:
            v = bm.verts.new(inv @ Vector(P[j, i]))
            v[lc], v[lr], v[ls] = i, j, S[j][i]              # (its place along the row as cut: the levels' texels read it)
            for nm, w in Wt[j][i].items():
                v[dl][gi[nm]] = w
            V[(i, j)] = v
    new_faces = []

    def face(vs, uvs):
        f = bm.faces.new(vs)
        f.smooth = True
        for l, u in zip(f.loops, uvs):
            l[uvl].uv = u
            w = mw @ l.vert.co
            l[uv2].uv = ((w.x + 0.6 * w.y) / WEAVE_TILE, w.z / WEAVE_TILE)
        new_faces.append(f)
        return f
    for b in range(len(rj) - 1):
        j0, j1 = rj[b], rj[b + 1]
        for a in range(len(ci) - 1):
            i0, i1 = ci[a], ci[a + 1]
            zone = _zone(i0, j0)
            cs = ((i0, j0), (i1, j0), (i1, j1), (i0, j1))
            face([V[c] for c in cs], [_uv_at(c[0], c[1], S, cols, zone) for c in cs])
    _sew(bm, V, ci, rj[-1], S, cols, cx, cy, mw, face, dl)
    for v in bm.verts:                                    # the cut's own vertices lie between two of the old ones: four bones at most
        if v[lr] < 0 and abs((mw @ v.co).z - ZTOP) < 2e-4 and len(v[dl]) > 4:
            top = sorted(v[dl].items(), key=lambda t: -t[1])[:4]
            tot = sum(w for _g, w in top) or 1.0
            v[dl].clear()
            for g, w in top:
                v[dl][g] = w / tot
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.update()
    coat["clothfix_skirt"] = VERSION
    return {"cols": len(ci), "rows": len(rj), "verts": len(me.vertices), "tris": sum(len(p.vertices) - 2 for p in me.polygons)}


def _sew(bm, V, ci, jtop, S, cols, cx, cy, mw, face, dl):
    """the sheet's top row sewn to the cut coat: triangles between the row (one turn of it: from the outer edge round to where
    the cloth passes under that edge) and the cut's own vertices, both walked round him by angle"""
    W = {v: mw @ v.co for v in bm.verts}
    ang = lambda p: math.atan2(p.x - cx, -(p.y - cy))
    # the cut's rim: boundary edges at ZTOP of the cloth that faces out, the largest connected run of them
    rim = [e for e in bm.edges if e.is_boundary and all(abs(W[v].z - ZTOP) < 2e-4 for v in e.verts)]
    rim = [e for e in rim if (mw.to_3x3() @ e.link_faces[0].normal).dot(Vector((W[e.verts[0]].x - cx, W[e.verts[0]].y - cy, 0.0)).normalized()) > 0.15]
    comp = {}
    for e in rim:
        for v in e.verts:
            comp.setdefault(v, []).append(e)
    seen, runs = set(), []
    for e in rim:
        if e in seen:
            continue
        st, run = [e], []
        seen.add(e)
        while st:
            x = st.pop()
            run.append(x)
            for v in x.verts:
                for y in comp[v]:
                    if y not in seen:
                        seen.add(y)
                        st.append(y)
        runs.append(run)
    run = max(runs, key=lambda r: sum(x.calc_length() for x in r))
    top = sorted({v for e in run for v in e.verts}, key=lambda v: ang(W[v]))
    # the row's one turn: its columns from the edge until their angle has come round to the edge's again
    a_edge = ang(W[V[(ci[0], jtop)]])
    row, un, prev = [], 0.0, a_edge
    for i in ci:
        a = ang(W[V[(i, jtop)]])
        un += (a - prev + math.pi) % (2.0 * math.pi) - math.pi
        prev = a
        if un > 2.0 * math.pi + 1e-6:
            break
        row.append((un, i))
    # the rim unrolled from the edge's angle the same way
    rimu = sorted((((ang(W[v]) - a_edge) % (2.0 * math.pi)), v) for v in top)
    rimu.append((rimu[0][0] + 2.0 * math.pi, rimu[0][1]))
    zc = lambda i: ("front", 4) if i < 4 else ("cloth", (i - 4) // GORE)

    def uv_rim(u_ang, zone, i_ref):
        """a rim vertex's texel in the zone of the face it closes: the row's own mapping carried up to the cut"""
        k = np.interp(u_ang, [r[0] for r in row], np.arange(len(row)))
        k0 = int(min(math.floor(k), len(row) - 2))
        ia, ib = row[k0][1], row[k0 + 1][1]
        ua = np.array(_uv_at(ia, jtop, S, cols, zone))
        ub = np.array(_uv_at(ib, jtop, S, cols, zone))
        u = ua + (ub - ua) * (k - k0)
        dz = (ZTOP - (HEM + jtop * STEP))
        if zone[0] == "front":
            u[0] += dz / (2.0 * BAND) * TILE_TRIM[zone[1] % 2][2] / ATLAS
        else:
            u[0] += dz * CLOTH_PXM / ATLAS
        return tuple(u)
    a, b = 0, 0
    while a < len(row) - 1 or b < len(rimu) - 1:
        take_row = b >= len(rimu) - 1 or (a < len(row) - 1 and row[a + 1][0] <= rimu[b + 1][0])
        if take_row:
            i0, i1 = row[a][1], row[a + 1][1]
            zone = zc(i0)
            vs = [V[(i0, jtop)], V[(i1, jtop)], rimu[b][1]]
            if len(set(vs)) == 3:
                face(vs, [_uv_at(i0, jtop, S, cols, zone), _uv_at(i1, jtop, S, cols, zone), uv_rim(rimu[b][0], zone, i0)])
            a += 1
        else:
            i0 = row[a][1]
            zone = zc(min(i0, row[max(a - 1, 0)][1]) if a == len(row) - 1 else i0)
            vs = [V[(i0, jtop)], rimu[b + 1][1], rimu[b][1]]
            if len(set(vs)) == 3 and bm.faces.get(vs) is None:
                face(vs, [_uv_at(i0, jtop, S, cols, zone), uv_rim(rimu[b + 1][0], zone, i0), uv_rim(rimu[b][0], zone, i0)])
            b += 1


def read_grid(base):
    """the rebuilt coat's sheet back as arrays: P[row][col], each row's column arcs, the weights by group name"""
    me = base.data
    col = np.array([d.value for d in me.attributes["sk_col"].data])
    row = np.array([d.value for d in me.attributes["sk_row"].data])
    arc = np.array([d.value for d in me.attributes["sk_s"].data])
    cols = int(col.max()) + 1
    P = np.full((ROWS + 1, cols, 3), np.nan)
    S = np.zeros((ROWS + 1, cols))
    Wt = [[{} for _ in range(cols)] for _ in range(ROWS + 1)]
    names = [g.name for g in base.vertex_groups]
    mw = base.matrix_world
    for v in me.vertices:
        i, j = col[v.index], row[v.index]
        if i < 0:
            continue
        P[j, i] = mw @ v.co
        S[j, i] = arc[v.index]
        Wt[j][i] = {names[g.group]: g.weight for g in v.groups if g.weight > 1e-4}
    if np.isnan(P).any():
        raise SystemExit("WA skirt: %s does not carry the whole sheet (run --stage skirt first)" % base.name)
    return P, S, Wt


def is_built(ob):
    return int(ob.get("clothfix_skirt", 0)) >= VERSION and "sk_row" in ob.data.attributes and "sk_s" in ob.data.attributes


# ---------------------------------------------------------------------------------------------------------- the texels

PAD = 4                     # texels of the tile's own continuation round it (the mips and the filter read past its edge)


def _load(path):
    """a PNG's texels as stored (0..1, rows from the bottom), no colour management"""
    im = bpy.data.images.load(path, check_existing=False)
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)


def _save(a, path):
    h, w = a.shape[:2]
    im = bpy.data.images.new("sk_save", w, h, alpha=False)
    b = np.ones((h, w, 4), np.float32)
    b[..., :3] = np.clip(a[..., :3], 0.0, 1.0)
    im.pixels.foreach_set(b.ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)


def _lin(c):
    c = np.asarray(c, np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _srgb(c):
    c = np.clip(np.asarray(c, np.float64), 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1.0 / 2.4) - 0.055)


def _area(a, w, h):
    """a resampled to w x h, each texel the mean of what it covers"""
    def axis(x, n, ax):
        m = x.shape[ax]
        e = np.linspace(0.0, m, n + 1)
        c = np.concatenate([np.zeros_like(np.take(x, [0], axis=ax)), np.cumsum(x, axis=ax)], axis=ax)
        i = np.minimum(np.floor(e).astype(int), m - 1)
        fr = e - i
        at = np.take(c, i, axis=ax) + np.take(x, i, axis=ax) * fr.reshape([-1 if k == ax else 1 for k in range(x.ndim)])
        return np.diff(at, axis=ax) / (m / n)
    return axis(axis(a.astype(np.float64), w, 1), h, 0)


def trim_tiles():
    """the two rows of four runes, per map, PAD round them (along the band the next runes, across it the edge again)"""
    src = _load(TRIM_SRC)                                # 1024 x 256: eight runes between two gold lines, alpha the glow
    k = src.shape[1] // 2
    out = []
    for t in range(2):
        w, h = TILE_TRIM[t][2], TILE_TRIM[t][3]
        xs = np.arange(t * k - k, t * k + 2 * k) % src.shape[1]          # the runes before, the tile's four, the runes after
        a = _area(src[:, xs], 3 * w, h)[:, w - PAD:2 * w + PAD]
        a = np.concatenate([np.repeat(a[:1], PAD, axis=0), a, np.repeat(a[-1:], PAD, axis=0)], axis=0)
        rgb = _lin(a[..., :3])
        al = a[..., 3:4]
        bw = (rgb * (0.2126, 0.7152, 0.0722)).sum(axis=2, keepdims=True)
        rough = np.clip(1.0 + (bw - 0.25) / 0.6 * (0.48 - 1.0), 0.48, 1.0)
        m = {"albedo": _srgb(rgb * TRIM_TINT), "emit": _srgb(np.asarray(TRIM_GLOW) * al * 0.55),
             "orm": np.concatenate([np.full_like(bw, 0.62), rough, np.zeros_like(bw)], axis=2),
             "normal": np.broadcast_to(np.array([0.5, 0.5, 1.0]), rgb.shape).copy()}
        out.append(m)
    return out


def cloth_tile(old, atlas):
    """the old skirt's wool unrolled about the meridian CLOTH_AT into the cloth tile (lying on its side: x up the cloth), per map,
    PAD round it. Under Z_EXT the old cloth was loose pieces under bands: the cloth just above, mirrored down."""
    x0, y0, w, h = TILE_CLOTH
    W, H = w + 2 * PAD, h + 2 * PAD
    out = {k: np.zeros((H, W, 3)) for k in MAPS}
    out["normal"][:] = (0.5, 0.5, 1.0)
    rz = {}
    S = atlas["albedo"].shape[0]
    for ix in range(W):
        z = HEM + BAND + (ix - PAD + 0.5) / CLOTH_PXM
        zq = z if z >= Z_EXT else 2.0 * Z_EXT - z
        zq = min(zq, ZTOP + 0.03)
        r = old.radius(CLOTH_AT, zq)
        r = r if r == r else 0.3
        for iy in range(H):
            th = CLOTH_AT + ((iy - PAD + 0.5) - h * 0.5) / CLOTH_PXM / r
            uv = old.hit_uv(th, zq)
            if uv is None:
                continue
            fx, fy = uv[0] * S - 0.5, uv[1] * S - 0.5
            ax, ay = int(math.floor(fx)), int(math.floor(fy))
            tx, ty = fx - ax, fy - ay
            ax0, ax1, ay0, ay1 = max(ax, 0), min(ax + 1, S - 1), max(ay, 0), min(ay + 1, S - 1)
            for k in ("albedo", "orm"):
                A = atlas[k]
                out[k][iy, ix] = (A[ay0, ax0, :3] * (1 - tx) + A[ay0, ax1, :3] * tx) * (1 - ty) + (A[ay1, ax0, :3] * (1 - tx) + A[ay1, ax1, :3] * tx) * ty
    # a texel the rays missed, or one off the wool (a trim, the lining through a gap): the wool beside it
    al = out["albedo"]
    med = np.median(al.reshape(-1, 3), axis=0)
    bad = (np.abs(al - med).sum(axis=2) > 0.22) | (al.sum(axis=2) < 0.05)
    for _ in range(max(W, H)):
        if not bad.any():
            break
        ok = ~bad
        cnt = np.zeros(bad.shape)
        acc = {k: np.zeros_like(out[k]) for k in ("albedo", "orm")}
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            g = np.roll(ok, (dy, dx), (0, 1))
            cnt += g
            for k in acc:
                acc[k] += np.roll(out[k], (dy, dx), (0, 1)) * g[..., None]
        fill = bad & (cnt > 0)
        for k in acc:
            out[k][fill] = acc[k][fill] / cnt[fill][:, None]
        bad = bad & ~fill
    # the wool as its height makes it (dirt toward the hem, the shade under the belt), not as that one place had it: the old bake's
    # shadows of the pouch and the straps, and its folds' occlusion (the sheet's folds lie elsewhere under each gore), would come
    # round with every gore. Each height's middle value across the patch, and the wool's own fine mottle over it.
    for k in ("albedo", "orm"):
        A = out[k]
        base = np.median(A, axis=0, keepdims=True)
        kx = np.exp(-0.5 * (np.arange(-4, 5) / 1.5) ** 2)
        base = np.stack([np.convolve(np.pad(base[0, :, c], 4, mode="edge"), kx / kx.sum(), mode="valid") for c in range(3)], axis=1)[None]
        ky = np.exp(-0.5 * (np.arange(-24, 25) / 8.0) ** 2)
        low = np.stack([np.stack([np.convolve(np.pad(A[:, x, c], 24, mode="reflect"), ky / ky.sum(), mode="valid") for x in range(W)], axis=1) for c in range(3)], axis=2)
        out[k] = base + np.clip(A - low, -0.02, 0.02)
    out["orm"][..., 2] = 0.0
    return out


def tiles_dir(texd=None):
    return os.path.join(texd or TEXD, "skirt")


def make_tiles(old, texd=None):
    """the tiles made (the wool from the old coat, which must still have its skirt) and kept as PNGs beside the atlas"""
    texd = texd or TEXD
    d = tiles_dir(texd)
    os.makedirs(d, exist_ok=True)
    atlas = {k: _load(os.path.join(texd, "cloth_%s.png" % k)) for k in ("albedo", "orm")}
    tr = trim_tiles()
    cl = cloth_tile(old, atlas)
    for k in MAPS:
        _save(tr[0][k], os.path.join(d, "trim_a_%s.png" % k))
        _save(tr[1][k], os.path.join(d, "trim_b_%s.png" % k))
        _save(cl[k], os.path.join(d, "cloth_%s.png" % k))


RECTS = (("trim_a", TILE_TRIM[0]), ("trim_b", TILE_TRIM[1]), ("cloth", TILE_CLOTH))


def stamp(texd=None):
    """the kept tiles written into the atlas maps (cloth_albedo / orm / emit / normal, and the bake's cloth_ao / cloth_rough the ORM is
    packed from). Returns the maps changed."""
    texd = texd or TEXD
    d = tiles_dir(texd)
    rects = RECTS
    changed = []
    for k in MAPS + ("ao", "rough"):
        path = os.path.join(texd, "cloth_%s.png" % k)
        if not os.path.exists(path):
            continue
        A = _load(path)
        B = A.copy()
        for nm, (x, y, w, h) in rects:
            T = _load(os.path.join(d, "%s_%s.png" % (nm, "orm" if k in ("ao", "rough") else k)))[..., :3]
            if k == "ao":
                T = np.repeat(T[..., 0:1], 3, axis=2)
            elif k == "rough":
                T = np.repeat(T[..., 1:2], 3, axis=2)
            B[y - PAD:y + h + PAD, x - PAD:x + w + PAD, :3] = T
        if np.abs(B - A).max() > 0.5 / 255.0:
            _save(B, path)
            changed.append(k)
    return changed


def clash(objs):
    """{mesh: faces} whose texels lie under a tile (their UV boxes, PAD + 2 texels round the tile): must be empty before the
    tiles go in. The coat's old skirt (faces wholly under ZTOP) and the sheet's own faces are not counted."""
    out = {}
    for o in objs:
        me = o.data
        if "UVMap" not in me.uv_layers or not len(me.polygons):
            continue
        uv = np.empty(len(me.loops) * 2, np.float32)
        me.uv_layers["UVMap"].data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2) * ATLAS
        ls = np.empty(len(me.polygons), np.int32)
        me.polygons.foreach_get("loop_start", ls)
        lo = np.minimum.reduceat(uv, ls, axis=0)
        hi = np.maximum.reduceat(uv, ls, axis=0)
        keep = np.ones(len(me.polygons), bool)
        if o.name.startswith("G_Coat"):
            lv = np.empty(len(me.loops), np.int32)
            me.loops.foreach_get("vertex_index", lv)
            co = np.empty(len(me.vertices) * 3, np.float32)
            me.vertices.foreach_get("co", co)
            z = (np.array(o.matrix_world) @ np.c_[co.reshape(-1, 3), np.ones(len(me.vertices))].T).T[:, 2]
            if "sk_row" in me.attributes:
                row = np.empty(len(me.vertices), np.int32)
                me.attributes["sk_row"].data.foreach_get("value", row)
                keep &= np.maximum.reduceat(row[lv], ls) < 0
                keep &= np.maximum.reduceat(z[lv], ls) > ZTOP + 1e-4          # (and the strip that sews the sheet on)
            else:
                keep &= np.maximum.reduceat(z[lv], ls) >= ZTOP
        n = 0
        for _nm, (x, y, w, h) in RECTS:
            m = PAD + 2
            for pi in np.nonzero(keep & (hi[:, 0] > x - m) & (lo[:, 0] < x + w + m) & (hi[:, 1] > y - m) & (lo[:, 1] < y + h + m))[0]:
                # the box meets the tile: does the face itself (texel centres of the part of its box over the tile)?
                t = uv[list(me.polygons[pi].loop_indices)]
                xs, ys = np.meshgrid(np.arange(max(lo[pi, 0], x - m), min(hi[pi, 0], x + w + m) + 1.0), np.arange(max(lo[pi, 1], y - m), min(hi[pi, 1], y + h + m) + 1.0))
                for k in range(1, len(t) - 1):
                    (ax, ay), (bx, by), (qx, qy) = t[0], t[k], t[k + 1]
                    den = (by - qy) * (ax - qx) + (qx - bx) * (ay - qy)
                    if abs(den) < 1e-9:
                        continue
                    l1 = ((by - qy) * (xs - qx) + (qx - bx) * (ys - qy)) / den
                    l2 = ((qy - ay) * (xs - qx) + (ax - qx) * (ys - qy)) / den
                    if ((l1 >= 0) & (l2 >= 0) & (l1 + l2 <= 1)).any():
                        n += 1
                        break
        if n:
            out[o.name] = n
    return out


# ---------------------------------------------------------------------------------------------------------- the stages

def cloth_meshes():
    return [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("G_") and o.data.materials
            and o.data.materials[0] is not None and o.data.materials[0].name.split(".")[0] == "WA_Cloth"]


def run(texd=None):
    """stage skirt: the tiles (made once, from the old skirt), the atlas, G_Coat's sheet"""
    texd = texd or TEXD
    coat = bpy.data.objects["G_Coat"]
    have = all(os.path.exists(os.path.join(tiles_dir(texd), "%s_%s.png" % (nm, k))) for nm, _r in RECTS for k in MAPS)
    if not is_built(coat):
        bad = clash(cloth_meshes())
        if bad:
            raise SystemExit("WA skirt: the atlas has faces under the tiles' places (it was packed again?): %s" % bad)
        if not have:
            old = Old(coat)
            make_tiles(old, texd)
            old.free()
        print("WA skirt: G_Coat rebuilt", build(coat, 1))
    elif not have:
        raise SystemExit("WA skirt: the coat is rebuilt but its tiles (%s) are gone" % tiles_dir(texd))
    else:
        print("WA skirt: G_Coat already carries the sheet")
    print("WA skirt: atlas maps written:", stamp(texd) or "none (the tiles are in)")
    front_band(coat)
    mantle_even(texd)
    trim_tunic(bpy.data.objects.get("G_Tunic"), coat)


def front_band(coat):
    """the front band above the belt (2 Dec: the old double band, two 5 cm strips of the old stretched texels, met the new single
    band under the buckle): the old strips and the placket's fill between them (small pieces of their own on the coat's front,
    above the cut) go, and one strip BAND wide, centred, is laid on the coat's front from under the belt to where they ended, on
    the same rune texels and in step with the band below (its tiles go on up)."""
    if int(coat.get("clothfix_band", 0)) >= VERSION:
        print("WA skirt: the front band above the belt already laid")
        return
    mw = coat.matrix_world
    inv = mw.inverted()
    bm = bmesh.new()
    bm.from_mesh(coat.data)
    bm.faces.ensure_lookup_table()
    W = {v: mw @ v.co for v in bm.verts}
    seen, dead, top = set(), [], ZTOP
    for f in bm.faces:
        if f in seen:
            continue
        st, fs = [f], []
        seen.add(f)
        while st:
            g = st.pop()
            fs.append(g)
            for e in g.edges:
                for k in e.link_faces:
                    if k not in seen:
                        seen.add(k)
                        st.append(k)
        vs = {v for g in fs for v in g.verts}
        if len(fs) < 400 and all(abs(W[v].x) < 0.08 and W[v].y < -0.04 and W[v].z > ZTOP - 2e-3 for v in vs):
            dead += fs
            top = max(top, max(W[v].z for v in vs))
    if not dead:
        bm.free()
        print("WA skirt: no old front band found above the belt")
        return
    verts = list(bm.verts)
    tree = BVHTree.FromPolygons([W[v] for v in verts], [[v.index for v in f.verts] for f in bm.faces])
    faces = list(bm.faces)
    dl = bm.verts.layers.deform.verify()
    uvl = bm.loops.layers.uv["UVMap"]
    uv2 = bm.loops.layers.uv["UV2"]
    lc = bm.verts.layers.int.get("sk_col")
    lr = bm.verts.layers.int.get("sk_row")
    zs = [ZSKIRT + j * STEP for j in range(int((top - 0.01 - ZSKIRT) / STEP) + 1)]
    xs = [X_EDGE + i * CS for i in range(5)]
    pts, wts = {}, {}
    for j, z in enumerate(zs):
        for i, x in enumerate(xs):
            loc, _n, fi, _d = tree.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)), 2.0)
            if loc is None:
                continue
            pts[(i, j)] = Vector((x, loc.y - 0.003, z))
            acc = {}
            for v in faces[fi].verts:
                for g, w in v[dl].items():
                    acc[g] = acc.get(g, 0.0) + w
            t4 = sorted(acc.items(), key=lambda t: -t[1])[:4]
            tot = sum(w for _g, w in t4) or 1.0
            wts[(i, j)] = {g: w / tot for g, w in t4}
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    V = {}
    for key, p in pts.items():
        v = bm.verts.new(inv @ p)
        for g, w in wts[key].items():
            v[dl][g] = w
        if lc is not None:
            v[lc] = v[lr] = -1
        V[key] = v
    n = 0
    for j in range(len(zs) - 1):
        for i in range(4):
            cs = ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))
            if not all(c in V for c in cs):
                continue
            f = bm.faces.new([V[c] for c in cs])
            f.smooth = True
            tile = int(math.floor((zs[j] + 1e-6 - (HEM + BAND)) / (2.0 * BAND)))
            for l, c in zip(f.loops, cs):
                l[uvl].uv = _trim_uv(tile % 2, (zs[c[1]] - (HEM + BAND) - tile * 2.0 * BAND) / (2.0 * BAND), (xs[c[0]] - X_EDGE) / BAND)
                w = mw @ l.vert.co
                l[uv2].uv = ((w.x + 0.6 * w.y) / WEAVE_TILE, w.z / WEAVE_TILE)
            n += 1
    bm.normal_update()
    bm.to_mesh(coat.data)
    bm.free()
    coat.data.update()
    coat["clothfix_band"] = VERSION
    print("WA skirt: the front band above the belt: %d old faces out, %d laid, to %.2f m" % (len(dead), n, zs[-1]))


def mantle_even(texd=None):
    """the mantle's dark blotches (the critique's 6; baked shade of the hood and of its own folds, in the albedo and the occlusion):
    on the mantle's wool texels (not its trim) what is darker than the mantle's middle value is brought 60 % of the way up to it,
    and its occlusion is not let under 0.78. Once: a marker beside the tiles says it is done."""
    texd = texd or TEXD
    mark = os.path.join(tiles_dir(texd), "mantle_even_v%d" % VERSION)
    ob = bpy.data.objects.get("G_Mantle")
    if ob is None or os.path.exists(mark):
        print("WA skirt: the mantle's texels already evened")
        return
    me = ob.data
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UVMap"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * ATLAS
    mask = np.zeros((ATLAS, ATLAS), bool)
    for p in me.polygons:
        t = uv[list(p.loop_indices)]
        x0, x1 = int(max(t[:, 0].min() - 1, 0)), int(min(t[:, 0].max() + 2, ATLAS))
        y0, y1 = int(max(t[:, 1].min() - 1, 0)), int(min(t[:, 1].max() + 2, ATLAS))
        xs, ys = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        (ax, ay), (bx, by), (qx, qy) = t[0], t[1], t[2]
        den = (by - qy) * (ax - qx) + (qx - bx) * (ay - qy)
        if abs(den) < 1e-9:
            continue
        l1 = ((by - qy) * (xs - qx) + (qx - bx) * (ys - qy)) / den
        l2 = ((qy - ay) * (xs - qx) + (ax - qx) * (ys - qy)) / den
        mask[y0:y1, x0:x1] |= (l1 >= -0.3) & (l2 >= -0.3) & (l1 + l2 <= 1.3)
    alb_p = os.path.join(texd, "cloth_albedo.png")
    A = _load(alb_p)
    rgb = A[..., :3]
    wool = mask & (rgb[..., 0] > 1.5 * rgb[..., 1]) & (rgb[..., 0] > 0.10)
    med = np.median(rgb[wool], axis=0)
    lum = rgb.mean(axis=2)
    dark = wool & (lum < med.mean())
    out = rgb.copy()
    out[dark] = med - (med - rgb[dark]) * 0.4
    A[..., :3] = out
    _save(A, alb_p)
    for k, ch in (("orm", 0), ("ao", None)):
        path = os.path.join(texd, "cloth_%s.png" % k)
        if not os.path.exists(path):
            continue
        O = _load(path)
        if ch is None:
            O[..., :3][wool] = np.maximum(O[..., :3][wool], 0.78)
        else:
            O[..., ch][wool] = np.maximum(O[..., ch][wool], 0.78)
        _save(O, path)
    with open(mark, "w") as f:
        f.write("done\n")
    print("WA skirt: the mantle's texels evened: %d wool texels, %d brought up" % (int(wool.sum()), int(dark.sum())))


def trim_tunic(tunic, coat):
    """what is left of the tunic under the belt filled the old coat's gaps: under the sheet it is never seen, and a face of it
    outside the sheet would be: every tunic face with a corner under ZTOP goes"""
    if tunic is None:
        return
    bm = bmesh.new()
    bm.from_mesh(tunic.data)
    mw = tunic.matrix_world
    dead = [f for f in bm.faces if min((mw @ v.co).z for v in f.verts) < ZTOP]
    if dead:
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(tunic.data)
        tunic.data.update()
    bm.free()
    print("WA skirt: %s, %d faces under the belt removed" % (tunic.name, len(dead)))


def lod_strip(g):
    """a level's copy of the rebuilt coat before it is decimated: the sheet's faces go but for its top rows (the decimation
    then has cloth on both sides of the cut and leaves its line alone)"""
    bm = bmesh.new()
    bm.from_mesh(g.data)
    lr = bm.verts.layers.int.get("sk_row")
    dead = [f for f in bm.faces if all(0 <= v[lr] <= ROWS - 3 for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(g.data)
    bm.free()
    g.data.update()


def lod(g, base, tag):
    """a decimated level (made from lod_strip's copy): cut under the belt again and every LEVELS[tag]-th column of the base's
    sheet hung under it"""
    return build(g, LEVELS["_" + tag], base)


def glb_images(glb_bytes, texd=None):
    """the glb's embedded cloth maps replaced by the atlas files where they differ (stage coat splices meshes only); returns
    (bytes, names changed). Pure bytes: nothing else in the file moves but the offsets."""
    import json
    import struct
    texd = texd or TEXD
    l = struct.unpack("<I", glb_bytes[12:16])[0]
    j = json.loads(glb_bytes[20:20 + l])
    off = 20 + l
    bl = struct.unpack("<I", glb_bytes[off:off + 4])[0]
    binb = glb_bytes[off + 8:off + 8 + bl]
    new = {}
    for im in j.get("images", []):
        path = os.path.join(texd, "%s.png" % im.get("name", ""))
        if im.get("name", "").startswith("cloth_") and "bufferView" in im and os.path.exists(path):
            with open(path, "rb") as f:
                data = f.read()
            bv = j["bufferViews"][im["bufferView"]]
            if data != binb[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]:
                new[im["bufferView"]] = (im["name"], data)
    if not new:
        return glb_bytes, []
    nb = bytearray()
    for k, bv in enumerate(j["bufferViews"]):
        raw = new[k][1] if k in new else binb[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        nb.extend(b"\0" * ((4 - len(nb) % 4) % 4))
        bv["byteOffset"] = len(nb)
        bv["byteLength"] = len(raw)
        nb.extend(raw)
    nb.extend(b"\0" * ((4 - len(nb) % 4) % 4))
    j["buffers"][0]["byteLength"] = len(nb)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    out = struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(js) + 8 + len(nb)) + struct.pack("<I4s", len(js), b"JSON") + js
    out += struct.pack("<I4s", len(nb), b"BIN\0") + bytes(nb)
    return out, [v[0] for v in new.values()]
