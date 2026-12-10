"""The wanderer's hood and mantle sewn: no slit, crack or shard between their cloth pieces in any pose (10 Dec; engine stills: purple
and blue shards and a red scrap at the bottom of the hood's opening in the bows poses, red slivers and dark creases at the
mantle's shoulders, the coat showing through the far levels' mantle).

    tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup -P tools/blender/aaa/wanderer_chinfix.py -- [--dry] [--force] [--glb PATH] [--out PATH]

Run it after wanderer_lodfix.py (the last of hoodfix, shoulderfix, seamfix, foldfix, lodfix: docs/characters/aaa_pipeline.md), on
the glb as it is, not on a rebuilt one: the glb is the hood's and the mantle's source of truth (art/blender/aaa_wanderer.blend
still holds the old hood and is not rebuilt). In place in the glb's binary (tools/blender/glb_splice.py); the UVs and indices of the
meshes this does not name, every other mesh and every clip stay byte for byte.

Why: the hood's trim band and its wool wall, and the mantle's panels, are cut open along their rims and lie 0.3-8 mm apart at rest
with no face between them (a seam never sewn: the boundary chains' two sides). Seamfix.py welded only what was within 2 mm, and
each side carried its own skin weights (the band Jaw .63 / Head .29, the wall's notch Jaw .49 / UpperChest .37), so a pose that
turns or tips the head parts them by up to 12 cm: a crack with the coat, the mantle or the back of the hood showing through it,
and the cloth's back (lit dark blue) in slivers. What this does:
  * sew (G_Hood, G_Mantle, G_Hood_LOD1/2): every place of a cut rim (a boundary edge) with another rim's edge within SEW_R, the
    cloth lying on the far side (not a sharp tip: both rims face one another across the gap), is set onto that edge, the finer
    rim's places onto the coarser's, with the weights its place on that edge has (the two sides' mean); places that then coincide
    (EXACT) are made one (position and weights alike: no gap can open between them in any pose). A place whose move turns a
    triangle over at rest stays; the hood's hem on the mantle (seamfix.py seat) keeps its places;
  * T-junctions: a place of the finer rim that lies on the coarser rim's long edge (TJ) is put into that edge by cutting its triangle
    into a fan through a new vertex there (position, weights, UV, normal and tangent interpolated), so both sides of the seam have
    the same vertices and no posed straight edge can leave a vertex by cm;
  * normals: a vertex normal that faces against its triangles' winding (the far mantles had 50 of them) is set to their mean
    (foldfix.fix_normals, tangents squared again);
  * ease: the weights round the sewn rim smoothed over the cloth (foldfix.smoothed), the fewest rounds (EASE) that do not turn
    more triangles over (foldfix.flips, every pose) than there were;
  * strays: the UV islands foldfix.py left on the atlas's black (a hem strip a few texels wide, a triangle at the right shoulder,
    two at the throat) laid on a neighbouring island that is clean there (foldfix.fix_strays, loose: any neighbour, a mirrored one
    with its tangents' handedness turned), but only where the albedo there is the albedo they had (ALB_RATIO, each triangle): the two at the throat
    are the trim band's own dark tail (laid on the wool they turned the band's tail purple), and the shoulder's and the hem's lay
    nearest the trim band's black;
  * the far mantles (G_Mantle_LOD1/2, 50% and 25% of the mantle as it was before shoulderfix and seamfix, with slits of their own at
    the shoulders where the coat and the mantle's back came through) are the near mantle's arrays again (same UVs, weights, normals:
    no pop at 12 m and 26 m; 588 and 844 triangles more, in one draw each, as before);
  * the coat tucked in: a coat place (G_Coat and its two far levels) that lay under a cloth layer at rest and in a pose looked at
    (every TUCK_STEP-th of foldfix.poses) is out of it or closer than TUCK_MARGIN goes in along its normal by the most it needs (at
    most TUCK_MAX, its neighbours by 60%, a place's vertices alike: no crack opens in the coat).
Done meshes are marked (extras "chinfix"): a second run prints "CHINFIX: nothing to do" (--force works them again).
The check (printed): per mesh, over every pose of foldfix.poses, the widest a sewn seam stands open, and the triangles that turn
over (foldfix.flips); the gates of seamfix.Check (the mantle's front slit, the hood's hem, the coat out of the hood and the
mantle, the head out of the hood) must come out no worse than before (by seamfix.SLACK / MORE_OUT).
"""
import os
import struct
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wanderer_shoulderfix as sf   # noqa: E402  (posing, skinning)
import wanderer_seamfix as sm       # noqa: E402  (the poses, the head turn, the check)
import wanderer_foldfix as ff       # noqa: E402  (flips, smoothed, strays)

glb_splice = sf.glb_splice
LODS = ("", "_LOD1", "_LOD2")
MESHES = ("G_Hood", "G_Mantle", "G_Hood_LOD1", "G_Hood_LOD2")
COPIED = ("G_Mantle_LOD1", "G_Mantle_LOD2")   # the far mantles are the near one again (below)
TWIN = 0.0003                      # m: vertices this near at rest are one place (a UV or normal twin)
SEW_R = 0.008                      # m: a rim within this of another rim (not its own neighbours) is a seam left open
EXACT = 0.0004                     # m: places this near after sewing are made one
TJ = 0.008                         # m: a place this near another rim's edge (and TJ_END off its ends) lies in it (a T-junction: the
                                   # finer rim's vertices stand off the coarser one's straight edge by the bend of the rim)
TJ_END = 0.0012                    # m
STITCH = 0.005                     # m: a place within this of the end of the rim edge it lies on joins that end
PATH = 2.5                         # a rim's two points this near over the cloth's edge (path along the rim / distance)
PATH_ADD = 0.004                   # + this are one stretch of rim, not two rims (path >= PATH * distance + PATH_ADD)
UNIFY = 0.0005                     # m: vertices this near at rest are a twin pair (a UV or normal split): one set of weights
TURN_AREA = 5e-6                   # m2: a triangle under this turned over at rest is not seen (5 mm2)
FACING = 0.5                       # the other rim must lie out from this one's cloth (its direction . the cloth's inward <= FACING)
TUCK_Y = 1.2                       # m: the coat above this is looked at (the mantle, the hood and the neck are all above it)
TUCK_T = 0.08                      # m: a cloth layer this far out along a coat vertex's normal covers it
TUCK_MARGIN = 0.003                # m: the coat is tucked to lie this far under the layer over it, in every pose looked at
PUSH_MOST = 0.03                   # m: the gate clips' coat set in by no more than this under the mantle and the hood (seamfix.collar's way)
TUCK_STEP = 20                     # every this-many-th pose is looked at
TUCK_MAX = 0.02                    # m: and by no more than this (a need over twice it is the ray missing its cover: left)
ALBEDO = os.path.join(sf.ROOT, "art", "models", "aaa", "wanderer_cloth_albedo.png")   # the cloth atlas's colour
ALB_RATIO = (0.4, 2.5)             # a stray island's new place keeps every triangle's mean albedo (each channel, linear) within these ratios, else it stays
EASE = ((0.02, 4), (0.03, 8), (0.05, 8), (0.08, 16))   # (radius m, rounds): the weights round the sewn rim smoothed this far
SLACK_FLIPS = 0                    # the triangles that turn over, over every pose, may rise by this many


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"dry": "--dry" in a, "force": "--force" in a, "glb": sf.GLB, "out": None}
    for k in ("glb", "out"):
        if "--" + k in a:
            o[k] = a[a.index("--" + k) + 1]
    return o


class Work:
    """a mesh's arrays: sf.Mesh's (positions, normals, joints, weights, triangles), tangents and both UV sets"""
    def __init__(self, j, b, name):
        m = sf.Mesh(j, b, name)
        self.name, self.mi, self.at = name, m.mi, m.at
        self.p, self.jn, self.w, self.f, self.nrm = m.p.copy(), m.jn.copy(), m.w.copy(), m.f.copy(), m.nrm.copy()
        self.tan = sf._acc(j, b, m.at['TANGENT'])
        self.uv0 = sf._acc(j, b, m.at['TEXCOORD_0'])
        self.uv1 = sf._acc(j, b, m.at['TEXCOORD_1'])

    def copy(self):
        o = object.__new__(Work)
        for k, v in self.__dict__.items():
            setattr(o, k, v.copy() if isinstance(v, np.ndarray) else v)
        return o


def twins(p, tol=TWIN):
    """per vertex the id of its place (vertices within `tol` of one another share one), by a hash grid of cells `tol` wide"""
    n = len(p)
    par = np.arange(n)

    def find(x):
        while par[x] != x:
            par[x] = par[par[x]]
            x = par[x]
        return x
    keys = np.floor(p / tol).astype(np.int64)
    grid = {}
    for i, k in enumerate(map(tuple, keys)):
        grid.setdefault(k, []).append(i)
    offs = [(a, b, c) for a in (-1, 0, 1) for b in (-1, 0, 1) for c in (-1, 0, 1)]
    for i, k in enumerate(map(tuple, keys)):
        for o in offs:
            for j in grid.get((k[0] + o[0], k[1] + o[1], k[2] + o[2]), ()):
                if j > i and np.linalg.norm(p[i] - p[j]) <= tol:
                    ri, rj = find(i), find(j)
                    if ri != rj:
                        par[max(ri, rj)] = min(ri, rj)
    _, ids = np.unique([find(i) for i in range(n)], return_inverse=True)
    return ids


class Rim:
    """a mesh's cut rims, by place: its places' positions, the boundary edges, each rim place's way into the cloth, its chain (the
    rim it belongs to) and its neighbours along the rim (with the lengths) for telling one stretch of rim from two"""
    def __init__(self, m):
        self.pl = twins(m.p)
        npl = self.pl.max() + 1
        self.members = [[] for _ in range(npl)]
        for v, r in enumerate(self.pl):
            self.members[r].append(v)
        self.pos = np.array([m.p[vs].mean(0) for vs in self.members])
        F = self.pl[m.f]
        edge = {}
        for t, f in enumerate(F):
            for k in range(3):
                a, b = int(f[k]), int(f[(k + 1) % 3])
                if a != b:
                    edge.setdefault((min(a, b), max(a, b)), []).append(t)
        self.edges = np.array([e for e, ts in edge.items() if len(ts) == 1], dtype=int).reshape(-1, 2)
        tri = [ts[0] for e, ts in edge.items() if len(ts) == 1]
        self.adj = {}
        for a, b in self.edges:
            ln = np.linalg.norm(self.pos[a] - self.pos[b])
            self.adj.setdefault(int(a), []).append((int(b), ln))
            self.adj.setdefault(int(b), []).append((int(a), ln))
        self.places = np.array(sorted(self.adj), dtype=int)
        self.comp, n = {}, 0
        for v in self.places:
            if int(v) in self.comp:
                continue
            todo = [int(v)]
            self.comp[int(v)] = n
            while todo:
                x = todo.pop()
                for y, _ln in self.adj[x]:
                    if y not in self.comp:
                        self.comp[y] = n
                        todo.append(y)
            n += 1
        # the way into the cloth at each rim place: the mean of its rim edges' faces' third corners' directions, in the face's plane
        acc = {}
        self.ein = np.zeros((len(self.edges), 3))
        for k, ((a, b), t) in enumerate(zip(self.edges, tri)):
            c = [x for x in F[t] if x != a and x != b]
            c = c[0] if c else a
            e = self.pos[b] - self.pos[a]
            e /= max(np.linalg.norm(e), 1e-12)
            d = self.pos[c] - self.pos[a]
            d -= e * (d @ e)
            d /= max(np.linalg.norm(d), 1e-12)
            self.ein[k] = d
            for v in (a, b):
                acc[int(v)] = acc.get(int(v), 0) + d
        self.inward = {v: d / max(np.linalg.norm(d), 1e-12) for v, d in acc.items()}
        self._reach = {}

    def reach(self, v, limit):
        """{rim place: path length along the rim from v} within `limit`"""
        if v in self._reach:
            return self._reach[v]
        dist = {v: 0.0}
        todo = [v]
        while todo:
            x = todo.pop()
            for y, ln in self.adj[x]:
                if dist[x] + ln <= limit and dist.get(y, 1e9) > dist[x] + ln:
                    dist[y] = dist[x] + ln
                    todo.append(y)
        self._reach[v] = dist
        return dist


def partners(rim, pos, free, radius=None, among=None, mask=None):
    """for each free rim place, the nearest rim edge (c, e, t, distance) across a gap of the cloth within `radius` (SEW_R), one per rim
    (chain) it lies near, those of the chains `among` only if given: {place: [(c, e, t, d), ...]}"""
    radius = SEW_R if radius is None else radius
    ea, eb = pos[rim.edges[:, 0]], pos[rim.edges[:, 1]]
    ab = eb - ea
    ll = np.maximum((ab * ab).sum(1), 1e-18)
    ok = np.ones(len(rim.edges), bool) if among is None else np.array([rim.comp[int(c)] in among for c in rim.edges[:, 0]])
    if mask is not None:
        ok &= mask
    out = {}
    for v in rim.places:
        if v not in free:
            continue
        p = pos[v]
        t = np.clip(((p - ea) * ab).sum(1) / ll, 0, 1)
        q = ea + ab * t[:, None]
        d = np.linalg.norm(q - p, axis=1)
        d[~ok] = 1e9
        reach = rim.reach(v, SEW_R * 8)
        seen, found = set(), []
        for k in np.argsort(d):
            if d[k] > radius:
                break
            c, e = int(rim.edges[k, 0]), int(rim.edges[k, 1])
            if c == v or e == v or rim.comp[c] in seen:
                continue
            ln = np.sqrt(ll[k])
            path = min(reach.get(c, 1e9) + t[k] * ln, reach.get(e, 1e9) + (1 - t[k]) * ln)
            if path < PATH * d[k] + PATH_ADD:
                continue                        # (the same stretch of rim, or its next bend)
            gap = q[k] - p
            if d[k] > 1e-9 and (gap @ rim.inward[v] > FACING * d[k] or -gap @ rim.ein[k] > FACING * d[k]):
                continue                        # (the cloth lies across the gap: a sharp tip, not a slit)
            seen.add(rim.comp[c])
            found.append((c, e, float(t[k]), float(d[k])))
        if found:
            out[v] = found
    return out


def _turned(F, pos, pos0):
    """the triangles (of places F) of any size (over TURN_AREA) whose rest normal turned over from pos0 to pos, or that were and whose
    area fell under a twentieth"""
    g0 = np.cross(pos0[F[:, 1]] - pos0[F[:, 0]], pos0[F[:, 2]] - pos0[F[:, 0]])
    g1 = np.cross(pos[F[:, 1]] - pos[F[:, 0]], pos[F[:, 2]] - pos[F[:, 0]])
    n0, n1 = np.linalg.norm(g0, axis=1), np.linalg.norm(g1, axis=1)
    big = (n0 > 2 * TURN_AREA) | (n1 > 2 * TURN_AREA)
    return big & (n0 > 1e-10) & ((np.einsum('ij,ij->i', g0, g1) < 0.0) | ((n0 > 2 * TURN_AREA) & (n1 < 0.05 * n0)))


def _join(par, pos, D, fixed, rim, F, pos0):
    """places within STITCH of the end of the rim edge they lie on (and within a third of their own rim's shortest edge there: no
    rim is folded up) join that end; returns (positions, weights, places joined)"""
    short = {v: min(ln for _y, ln in rim.adj[v]) for v in rim.places}
    join = [(v, c if t < 0.5 else e) for v, lst in par.items() for c, e, t, _d in lst
            if np.linalg.norm(pos[v] - pos[c if t < 0.5 else e]) <= min(STITCH, 0.4 * short[v], 0.4 * short[c if t < 0.5 else e])]
    if not join:
        return pos, D, 0
    parent = {}

    def root(x):
        while parent.get(x, x) != x:
            x = parent[x]
        return x
    for v, x in join:
        a, b = root(v), root(x)
        if a != b:
            parent[max(a, b)] = min(a, b)
    groups = {}
    for v in {x for pair in join for x in pair}:
        groups.setdefault(root(v), []).append(v)
    newp, newd = pos.copy(), D.copy()
    for g in groups.values():
        fx = [q for q in g if q in fixed]
        src = fx if fx else g
        newp[g] = pos[src].mean(0)
        newd[g] = D[src].mean(0)
    for _try in range(6):
        bad = _turned(F, newp, pos0)
        if not bad.any():
            break
        vs = np.unique(F[bad])
        newp[vs], newd[vs] = pos[vs], D[vs]
    return newp, newd, len(join)


def sew(m, nj, keep=()):
    """the rims across a gap from one another sewn: the rims are taken finest first (the kept places' rim, then the shortest mean
    edge) and each rim's places are set onto the nearest edge of the rims before it that lie within SEW_R with the weights of that
    point on it (the finer rim stays as it is, the coarser comes to it); a place near the end of the edge it lies on joins that
    end, places that coincide are one place. A move that turns a triangle over at rest is halved, then dropped. Returns (positions
    per vertex, joints, weights, the changed vertices, widest gap before mm, after mm, rim places sewn)"""
    rim = Rim(m)
    pos = rim.pos.copy()
    pos0 = pos.copy()
    F = rim.pl[m.f]
    D = np.array([sm._dense(m, np.array(vs), nj).mean(0) for vs in rim.members])
    D0 = D.copy()
    fixed = set(int(rim.pl[v]) for v in keep)
    free = set(int(v) for v in rim.places) - fixed
    first = partners(rim, pos, free)
    widest0 = max([x[3] for lst in first.values() for x in lst] or [0.0])
    local = {int(v): np.mean([ln for _y, ln in rim.adj[int(v)]]) for v in rim.places}
    order = sorted((int(v) for v in rim.places), key=lambda v: (v not in fixed, local[v], v))
    placed = np.zeros(len(rim.pos), bool)
    sewn = set()
    for v in order:                                            # finest first: a place comes to the finer places already set
        if v not in fixed:
            lst = partners(rim, pos, {v}, mask=placed[rim.edges].all(1)).get(v)
            if lst:
                a, b, t, _d = min(lst, key=lambda x: x[3])
                for share in (1.0, 0.5):                       # (a move that turns a triangle over at rest is halved, then dropped)
                    cand = pos.copy()
                    cand[v] = pos[v] + share * (pos[a] + (pos[b] - pos[a]) * t - pos[v])
                    if not _turned(F, cand, pos0).any():
                        pos = cand
                        D[v] = (1 - share) * D[v] + share * ((1 - t) * D[a] + t * D[b])
                        sewn.add(v)
                        break
        placed[v] = True
    widest1 = max([x[3] for lst in partners(rim, pos, free).values() for x in lst] or [0.0])
    for _ in range(3):
        par = partners(rim, pos, free | fixed)
        pos, D, n = _join(par, pos, D, fixed, rim, F, pos0)
        if not n:
            break
    ids = twins(pos[rim.places], EXACT)
    for g in np.unique(ids):
        ps = rim.places[ids == g]
        if len(ps) > 1:
            fx = [p for p in ps if p in fixed]
            src = fx if fx else list(ps)
            pos[ps] = pos[src].mean(0)
            D[ps] = D[src].mean(0)
    moved = np.nonzero((np.abs(pos - rim.pos).max(1) > 1e-7) | (np.abs(D - D0).max(1) > 1e-6))[0]
    p = m.p.copy()
    jn, w = m.jn.copy(), m.w.copy()
    rj, rw = sm._top4(D[moved]) if len(moved) else (None, None)
    changed = []
    for k, r in enumerate(moved):
        for v in rim.members[r]:
            p[v] = pos[r]
            jn[v], w[v] = rj[k], rw[k]
            changed.append(v)
    return p, jn, w, np.array(sorted(changed), dtype=int), widest0 * 1000, widest1 * 1000, len(sewn)


def unify(m, nj):
    """the twins (vertices within UNIFY at rest) take the mean of their weights, as seamfix.weld did (foldfix.smoothed groups by a grid
    of WELD cells: two twins either side of a cell's edge were each smoothed alone and parted by mm in a pose). Returns how many changed"""
    ids = twins(m.p, UNIFY)
    order = np.argsort(ids, kind="stable")
    cuts = np.nonzero(np.diff(ids[order]))[0] + 1
    n = 0
    for g in np.split(order, cuts):
        if len(g) > 1:
            d = sm._dense(m, g, nj)
            if np.abs(d - d[0]).max() > 1e-5:
                jn, w = sm._top4(d.mean(0, keepdims=True))
                m.jn[g], m.w[g] = jn[0], w[0]
                n += len(g)
    return n


def seams(m, mats_by_pose, rim=None):
    """per pose the widest a seam stands open: the pairs of rim places within SEW_R at rest (across a gap, as `partners`) and how far
    apart they stand posed; returns (widest mm, pose, pairs)"""
    rim = rim or Rim(m)
    par = partners(rim, rim.pos, set(int(v) for v in rim.places))
    pairs = [(v, c, e, t) for v, lst in par.items() for c, e, t, _d in lst]
    worst, where = 0.0, ""
    for name, mats in mats_by_pose:
        P = sf.skin(m, mats)
        Q = np.array([P[vs[0]] for vs in rim.members])
        for v, c, e, t in pairs:
            q = Q[c] + (Q[e] - Q[c]) * t
            d = np.linalg.norm(Q[v] - q)
            if d > worst:
                worst, where = d, name
    return worst * 1000, where, len(pairs)


def tjunctions(m):
    """the places of one rim that lie on another rim's edge (a vertex of the finer panel on the long edge of the coarser one: the
    edge's posed straight line then leaves the vertex by cm when the bones along it bend) are put into that edge: its triangle is
    cut into a fan through a new vertex at each such place (its position, joints and weights, the UVs, normal and tangent
    interpolated along the edge), so both sides of the seam have the same vertices. Returns (vertices added, edges cut)"""
    rim = Rim(m)
    par = partners(rim, rim.pos, set(int(v) for v in rim.places))
    cuts = {}
    for v, lst in par.items():
        for c, e, t, d in lst:
            k = np.nonzero((rim.edges[:, 0] == c) & (rim.edges[:, 1] == e))[0][0]
            ln = np.linalg.norm(rim.pos[c] - rim.pos[e])
            if d <= TJ and t * ln > TJ_END and (1 - t) * ln > TJ_END:
                cuts.setdefault(int(k), []).append((t, int(v)))
    tris = [f.copy() for f in m.f]
    new = {a: [] for a in ('p', 'nrm', 'tan', 'uv0', 'uv1', 'jn', 'w')}
    nv = len(m.p)
    n_added = 0
    for k in sorted(cuts, key=lambda k: -len(cuts[k])):
        c, e = (int(x) for x in rim.edges[k])
        items = sorted(cuts[k])
        ti = None
        for q, f in enumerate(tris):                              # the triangle that has this rim edge now
            pls = [int(rim.pl[x]) if x < len(rim.pl) else -1 for x in f]
            if c in pls and e in pls:
                ti = q
                break
        if ti is None:
            continue
        f = tris[ti]
        pls = [int(rim.pl[x]) if x < len(rim.pl) else -1 for x in f]
        ia, ib = pls.index(c), pls.index(e)
        rc, re_ = f[ia], f[ib]
        rx = f[3 - ia - ib]
        ids = []
        for t, v in items:
            r0 = rim.members[v][0]
            for key in ('nrm', 'tan', 'uv0', 'uv1'):
                a = getattr(m, key)
                x = a[rc] + (a[re_] - a[rc]) * t
                if key == 'nrm':
                    x = x / max(np.linalg.norm(x), 1e-12)
                elif key == 'tan':
                    x = np.r_[x[:3] / max(np.linalg.norm(x[:3]), 1e-12), a[rc][3]]
                new[key].append(x)
            new['p'].append(m.p[r0].copy())
            new['jn'].append(m.jn[r0].copy())
            new['w'].append(m.w[r0].copy())
            ids.append(nv)
            nv += 1
            n_added += 1
        chain = [rc] + ids + [re_]
        if (ia + 1) % 3 != ib:                                    # (the triangle winds from the edge's end to its start)
            chain = chain[::-1]
        pieces = [np.array([chain[i], chain[i + 1], rx]) for i in range(len(chain) - 1)]
        tris[ti] = pieces[0]
        tris.extend(pieces[1:])
    for a in ('p', 'nrm', 'tan', 'uv0', 'uv1', 'jn', 'w'):
        if new[a]:
            setattr(m, a, np.vstack([getattr(m, a), np.array(new[a]).reshape(-1, getattr(m, a).shape[1])]))
    m.f = np.array(tris, dtype=int)
    return n_added, len(cuts)


def _lines(O, D, P, F, chunk=256):
    """per origin the nearest hit of the line O + t D with the triangles (P, F) on each side: (least t > 0 or inf, greatest t < 0 or -inf),
    both within TUCK_T (Moeller-Trumbore, both ways round)"""
    a, e1, e2 = P[F[:, 0]], P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]
    tp, tn = np.full(len(O), np.inf), np.full(len(O), -np.inf)
    for s in range(0, len(O), chunk):
        o, d = O[s:s + chunk, None, :], D[s:s + chunk, None, :]
        pv = np.cross(d, e2[None])
        det = np.einsum('ctk,tk->ct', pv, e1)
        ok = np.abs(det) > 1e-12
        inv = 1.0 / np.where(ok, det, 1.0)
        tv = o - a[None]
        u = np.einsum('ctk,ctk->ct', tv, pv) * inv
        qv = np.cross(tv, e1[None])
        v = np.einsum('ctk,ctk->ct', d, qv) * inv
        t = np.einsum('tk,ctk->ct', e2, qv) * inv
        hit = ok & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6) & (np.abs(t) <= TUCK_T)
        tp[s:s + chunk] = np.where(hit & (t > 0), t, np.inf).min(1)
        tn[s:s + chunk] = np.where(hit & (t < 0), t, -np.inf).max(1)
    return tp, tn


def tuck(coat, covers, mats_list):
    """how far each place of the coat must go in along its normal to lie under the cloth over it (TUCK_MARGIN) in every pose of
    mats_list: where the coat was under a cover (the mantle's or the hood's triangles) at rest and is in a pose out of every
    one of them (or closer than the margin under it), the outermost the coat stands there. Returns (places' ids, depth per place,
    unit direction per place): the vertices of one place all move by the same, so no crack opens in the coat"""
    ids = twins(coat.p)
    npl = ids.max() + 1
    nrm = np.zeros((npl, 3)); np.add.at(nrm, ids, coat.nrm)
    nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
    first = np.unique(ids, return_index=True)[1]
    pos0 = coat.p[first]
    cand = np.nonzero(pos0[:, 1] > TUCK_Y)[0]

    def cover_world(mats):
        Ps, Fs, off = [], [], 0
        for c in covers:
            Ps.append(sf.skin(c, mats)); Fs.append(c.f + off); off += len(c.p)
        return np.vstack(Ps), np.vstack(Fs)
    P, F = cover_world(np.eye(4)[None].repeat(len(mats_list[0]), 0))
    tp0, _ = _lines(pos0[cand], nrm[cand], P, F)
    covered = cand[np.isfinite(tp0)]
    need = np.zeros(npl)
    for mats in mats_list:
        cp, cn = sf.skin(coat, mats)[first], ff.skin_n(coat, mats)[first]
        cn /= np.maximum(np.linalg.norm(cn, axis=1, keepdims=True), 1e-9)
        P, F = cover_world(mats)
        tp, tn = _lines(cp[covered], cn[covered], P, F)
        want = np.where(np.isfinite(tp), TUCK_MARGIN - tp, np.where(np.isfinite(tn), TUCK_MARGIN - tn, 0.0))
        need[covered] = np.maximum(need[covered], want)
    need = np.where(need > 2 * TUCK_MAX, 0.0, np.minimum(need, TUCK_MAX))
    # neighbours go in too, a little less (no ridge between a tucked place and the one beside it)
    nb = {}
    for tri in ids[coat.f]:
        for x in range(3):
            nb.setdefault(tri[x], set()).update((tri[(x + 1) % 3], tri[(x + 2) % 3]))
    cov = np.zeros(npl, bool); cov[covered] = True
    for _ in range(2):
        new = need.copy()
        for v, ns in nb.items():
            if cov[v]:
                new[v] = max(new[v], 0.6 * max(need[k] for k in ns if cov[k]) if any(cov[k] for k in ns) else 0.0)
        need = new
    return ids, need, nrm


def put_positions(j, buf, mi, p):
    """the mesh's new positions only (one new accessor, the rest of its primitive as it is)"""
    prim = j['meshes'][mi]['primitives'][0]
    raw = np.ascontiguousarray(p, dtype='<f4').tobytes()
    buf.extend(b'\0' * ((4 - len(buf) % 4) % 4))
    j['bufferViews'].append({'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(raw), 'target': 34962})
    buf.extend(raw)
    j['accessors'].append({'bufferView': len(j['bufferViews']) - 1, 'componentType': 5126, 'count': len(p), 'type': 'VEC3',
                           'min': p.min(0).tolist(), 'max': p.max(0).tolist()})
    prim['attributes']['POSITION'] = len(j['accessors']) - 1
    j['meshes'][mi].setdefault('extras', {})['chinfix'] = 1


def put(j, buf, m):
    """the mesh's arrays as new accessors (appended to `buf`, the mesh's primitive pointed at them; repack drops the old ones)"""
    prim = j['meshes'][m.mi]['primitives'][0]
    spec = (('POSITION', m.p, 5126, 'VEC3'), ('NORMAL', m.nrm, 5126, 'VEC3'), ('TEXCOORD_0', m.uv0, 5126, 'VEC2'),
            ('TEXCOORD_1', m.uv1, 5126, 'VEC2'), ('TANGENT', m.tan, 5126, 'VEC4'), ('JOINTS_0', m.jn, 5121, 'VEC4'),
            ('WEIGHTS_0', m.w, 5126, 'VEC4'))
    ind = m.f.astype(np.uint16 if m.f.max() < 65536 else np.uint32).ravel()
    for name, arr, ct, ty in spec + (('indices', ind, 5123 if ind.dtype == np.uint16 else 5125, 'SCALAR'),):
        raw = np.ascontiguousarray(arr, dtype={5126: '<f4', 5121: 'u1', 5123: '<u2', 5125: '<u4'}[ct]).tobytes()
        buf.extend(b'\0' * ((4 - len(buf) % 4) % 4))
        j['bufferViews'].append({'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(raw), 'target': 34963 if name == 'indices' else 34962})
        buf.extend(raw)
        acc = {'bufferView': len(j['bufferViews']) - 1, 'componentType': ct, 'count': len(arr) if name != 'indices' else len(ind), 'type': ty}
        if name == 'POSITION':
            acc['min'], acc['max'] = arr.min(0).tolist(), arr.max(0).tolist()
        j['accessors'].append(acc)
        if name == 'indices':
            prim['indices'] = len(j['accessors']) - 1
        else:
            prim['attributes'][name] = len(j['accessors']) - 1
    j['meshes'][m.mi].setdefault('extras', {})['chinfix'] = 1


def poses(skel):
    """foldfix.poses (every clip, the idle acts, the head turned and tipped)"""
    return ff.poses(skel)


def _albedo_sampler():
    import bpy
    im = bpy.data.images.load(ALBEDO)
    w, h = im.size
    px = np.array(im.pixels[:], np.float32).reshape(h, w, im.channels)[:, :, :3]
    px = np.where(px <= 0.04045, px / 12.92, ((px + 0.055) / 1.055) ** 2.4)

    def rgb(uvs):                  # glTF UVs (v down) -> the colour under them (Blender's rows run up)
        x = np.clip((uvs[:, 0] % 1.0) * w, 0, w - 1).astype(int)
        y = np.clip(h - 1 - (uvs[:, 1] % 1.0) * h, 0, h - 1).astype(int)
        return px[y, x]
    return rgb


def _rgb_over(rgb, uv, f):
    """per triangle of f the mean colour over its inside (its UVs from uv; foldfix.BARY's points)"""
    pts = np.einsum('pk,tkc->tpc', ff.BARY, uv[f])
    return rgb(pts.reshape(-1, 2)).reshape(len(f), len(ff.BARY), 3).mean(1)


def ease(m, nj, seeds, keep, allmats, names):
    """the weights smoothed over the cloth round the sewn places (`seeds`; foldfix.smoothed): of EASE (radius, rounds) the least that
    turns the fewest triangles over (foldfix.flips, every pose), if fewer than none does; the places of `keep` keep theirs. Returns
    (jn, w, what, flips before, after)"""
    base = ff.count(m, allmats, names)[2]
    best = (base, "none", m.jn, m.w)
    sub_m, sub_n = allmats[::2], names[::2]
    for r, it in EASE:
        jn, w, nv = ff.smoothed(m, nj, seeds, r, it, keep)
        tot = ff.count(m, sub_m, sub_n, w, jn)[2] * 2
        print("CHINFIX %s   weights smoothed over %.2f m x %d (%d vertices): ~%d flipped triangles over every pose (none: %d)" % (m.name, r, it, nv, tot, base))
        if tot < best[0] - SLACK_FLIPS:
            best = (tot, "smoothed over %.2f m x %d" % (r, it), jn, w)
    return best[2], best[3], best[1], base, best[0]


def main():
    o = _args()
    j, b = glb_splice.parse(open(o["glb"], 'rb').read())
    skel = sf.Skeleton(j, b)
    assert np.allclose(skel.mats(), np.eye(4), atol=1e-4), "the glb's rest is not its bind pose"
    nj = len(skel.joints)
    todo = [n for n in MESHES if o["force"] or not j['meshes'][sf.Mesh(j, b, n).mi].get('extras', {}).get('chinfix')]
    if not todo:
        print("CHINFIX: nothing to do")
        return
    ps = poses(skel)
    names = [n for n, _t, _trs in ps]
    allmats = [skel.mats(trs) for _n, _t, trs in ps]
    print("CHINFIX: %d poses" % len(ps))
    work = {n: Work(j, b, n) for n in MESHES}
    ao = None if os.environ.get("CHINFIX_NOCHECK") else ff._ao_sampler()
    alb = None if ao is None else _albedo_sampler()
    man0, hood0 = work["G_Mantle"].copy(), work["G_Hood"].copy()
    coat = sf.Mesh(j, b, "G_Coat")
    head = [sf.Mesh(j, b, n) for n in ("G_BodyHead", "G_Hair")]
    gate = [p for p in sm.poses(skel) if p[0].startswith(sm.GATE) and not p[0].endswith("+look")]
    check = not os.environ.get("CHINFIX_NOCHECK")
    if check:
        chk = sm.Check(man0, hood0, coat, head, sf.OK_MM / 1000)
        before_chk = chk.run(skel, gate, man0, hood0, coat)
    for name in todo:
        m = work[name]
        seam0 = seams(m, list(zip(names, allmats))[::4])
        flips0 = ff.count(m, allmats, names)[2]
        keep = ()           # (the hood's hem on the mantle and the front slit's two sides, seamfix.py's, keep their places)
        if check and name in ("G_Hood", "G_Mantle"):
            keep = chk.hh if name == "G_Hood" else np.unique(chk.pr)
        p, jn, w, ch, w0_, w1_, ns = sew(m, nj, keep)
        moved = float(np.linalg.norm(p - m.p, axis=1).max()) * 1000
        m.p, m.jn, m.w = p, jn, w
        print("CHINFIX %s: sewed %d rim places (%d vertices changed, moved by up to %.1f mm): widest rest gap %.2f -> %.2f mm" % (name, ns, len(ch), moved, w0_, w1_))
        added, cut = tjunctions(m)
        print("CHINFIX %s: %d T-junctions put into %d rim edges (%d vertices, %d triangles now)" % (name, added, cut, len(m.p), len(m.f)))
        vs = ff.fix_normals(m)          # (a normal that faces against its triangles: the far levels' mantles had 50 of them, the near one 8 once sewn)
        ff.square_tangents(m, m.tan, vs)
        print("CHINFIX %s: %d vertices' normals faced against their faces; now set to those" % (name, len(vs)))
        if ao:
            uv0, tan0 = m.uv0.copy(), m.tan.copy()
            strays = ff.fix_strays(m, m.uv0, m.tan, ao, loose=True)
            shown = []
            for ts, a0_, a1_, why in strays:
                vs_ = np.unique(m.f[ts])
                ratio = (_rgb_over(alb, m.uv0, m.f[ts]) + 0.002) / (_rgb_over(alb, uv0, m.f[ts]) + 0.002)
                if a1_ and not (ALB_RATIO[0] <= ratio.min() and ratio.max() <= ALB_RATIO[1]):
                    m.uv0[vs_], m.tan[vs_] = uv0[vs_], tan0[vs_]
                    a1_, why = None, "its colour on the neighbour's island is %.2f to %.2f of what it is, so it stays" % (ratio.min(), ratio.max())
                shown.append((ts, a0_, a1_, why))
            ff.square_tangents(m, m.tan, np.nonzero(np.abs(m.uv0 - uv0).max(1) > 0)[0])
            for ts, a0_, a1_, why in shown:
                print("CHINFIX %s: UV island of triangles %s at %s sampled the atlas's black (AO %s): %s" % (
                    name, ts, m.p[m.f[ts]].mean((0, 1)).round(3).tolist(), a0_, "laid on its neighbour's island (AO %s)" % a1_ if a1_ else "LEFT %s" % why))
        rim = Rim(m)
        seeds = np.array(sorted({v for r in rim.places for v in rim.members[r]} & set(ch.tolist()) | set(range(len(m.p) - added, len(m.p)))), dtype=int)
        jn, w, what, fb, fa = ease(m, nj, seeds, np.union1d(seeds, keep), allmats, names)
        m.jn, m.w = jn, w
        print("CHINFIX %s: %d twin vertices' weights made one again" % (name, unify(m, nj)))
        seam1 = seams(m, list(zip(names, allmats))[::4])
        flips1 = ff.count(m, allmats, names)[2]
        print("CHINFIX %s: widest a seam stands open over every pose %.1f mm (%s) -> %.1f mm (%s); flipped triangles over every pose %d -> %d (weights %s)" % (
            name, seam0[0], seam0[1], seam1[0], seam1[1], flips0, flips1, what))
    if "G_Mantle" in todo:                  # (the far mantles: cut from the mantle before shoulderfix and seamfix, 50% and 25% of its triangles,
        for n in COPIED:                   # they had their own slits at the shoulders where the coat's red and the mantle's back came through)
            mi = sf.Mesh(j, b, n).mi
            work[n] = work["G_Mantle"].copy()
            work[n].mi, work[n].name = mi, n
            todo.append(n)
    tucked = {}
    for lod in LODS:
        c = coat if not lod else sf.Mesh(j, b, "G_Coat" + lod)
        ids, depth, nrm = tuck(c, [work["G_Mantle" + lod], work["G_Hood" + lod]], allmats[::TUCK_STEP])
        c.p = c.p - (depth[:, None] * nrm)[ids]
        tucked[lod] = c
        print("CHINFIX G_Coat%s: %d of %d places tucked in under the cloth (by up to %.1f mm, %.1f mm mean)" % (
            lod, (depth > 1e-4).sum(), len(depth), depth.max() * 1000, depth[depth > 1e-4].mean() * 1000 if (depth > 1e-4).any() else 0))
    if check:
        # (a check made again on the new cloth: its front slit's pairs and rest gaps, the mantle's outer wall and the coat looked at are the new ones)
        man, hood = work["G_Mantle"], work["G_Hood"]
        chk2 = sm.Check(man, hood, coat, head, sf.OK_MM / 1000)
        for wall, cloth, idx in ((chk2.mw, man, chk2.cm), (chk2.hw, hood, chk2.cu)):     # (seamfix.py's own: what the gate clips still show comes in)
            fi = wall.signed(wall.tree(cloth.p), coat.p)[1]
            before = coat.p.copy()
            coat.p = sf.push(skel, gate, coat, cloth, wall, idx, fi[idx], coat.w, coat.jn, PUSH_MOST)
            mv = np.linalg.norm(coat.p - before, axis=1)
            print("CHINFIX G_Coat: %d places under the %s that a gate clip still showed set in (%d moved, by up to %.1f mm)" % (len(idx), cloth.name, (mv > 1e-5).sum(), mv.max() * 1000))
        tucked[""] = coat
        after_chk = chk2.run(skel, gate, man, hood, coat)
        sm._print("", before_chk, after_chk)
        fails = [(k, [round(x, 1) for x in before_chk[k]], [round(x, 1) for x in after_chk[k]]) for k in before_chk
                 if k.startswith(sm.GATE) and not k.endswith("+look") and (
                     after_chk[k][0] > before_chk[k][0] + sm.SLACK or after_chk[k][1] > before_chk[k][1] + sm.SLACK
                     or after_chk[k][3] > before_chk[k][3] + sm.MORE_OUT or after_chk[k][5] > before_chk[k][5] + sm.MORE_OUT
                     or after_chk[k][6] > before_chk[k][6])]
        for f_ in fails:
            print("CHINFIX worse:", f_)
        if fails and not o["force"]:
            raise SystemExit("CHINFIX: %d gate clip checks got worse; nothing written" % len(fails))
    if o["dry"]:
        print("CHINFIX: dry run, nothing written")
        return
    buf = bytearray(b)
    for name in todo:
        put(j, buf, work[name])
    for c in tucked.values():
        put_positions(j, buf, c.mi, c.p)
    j['buffers'] = [{'byteLength': len(buf)}]
    glb = glb_splice.repack(j, bytes(buf))
    dst = o["out"] or o["glb"]
    if dst == o["glb"]:
        glb_splice.write_safe(dst, glb)
    else:
        with open(dst, "wb") as fh:
            fh.write(glb)
    print("CHINFIX wrote", dst, len(glb) // 1024, "KB;", todo)


if __name__ == "__main__":
    main()
