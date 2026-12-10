"""The wanderer's cloth kept shut where its pieces meet when he moves his head (9 Dec; engine stills of the idle acts: the
mantle's front seam opened as a slit under the chin when he looked aside, the hood's hem stood off the mantle as a shelf, and the
coat's collar came up through the hood at the nape and beside the hem at the shoulders; the far levels showed the coat through
the hood's back and sides).

    tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup -P tools/blender/aaa/wanderer_seamfix.py -- [--dry] [--force] [--glb PATH] [--out PATH]

Run it after tools/blender/aaa/wanderer_hoodfix.py and wanderer_shoulderfix.py (again after any export that rewrites G_Mantle,
G_Hood or G_Coat). What it does, per level of detail (G_Mantle, G_Hood, G_Coat and their _LOD1/_LOD2), in this order:
  * weld: vertices of one mesh that lie on one another at rest (WELD; the glb splits a vertex per UV/normal seam) take one set of
    skin weights, the mean of theirs. The mantle's seams carried different weights on their two sides (Jaw 0.75 against 0.69
    under the chin, the cloak's springs against the arm at the shoulders: 218 of its 547 such pairs), so a turn of the head or
    the chest pulled the two sides apart;
  * front: the mantle's front (FRONT) has a cut between its panels from under the chin down his right side, its two edges near
    but not on one another, one riding the Jaw more than the other: the head's turn opened it as the slit. Every weight there
    is smoothed over the least radius of FRONT_R that keeps it shut (GAP_OK) in the gate clips;
  * hem (the levels of detail only: LOD0's hem was laid flush and skirted by hoodfix.py): a hood vertex on its bottom edge that
    stands off the mantle at rest is set SINK inside it, by at most HEM_MOST (the coat showed between them as a red slit);
  * seat: the hood's cloth near the mantle (HEM: from lying on it to standing that far off it, below HEM_LOW) takes the mantle's
    own weights at the place under it, by the share (CHOICES) that keeps the hem nearest its rest distance on the mantle over
    the gate clips without letting the head through the hood more: the hem goes as the cloth it lies on, not as the head inside
    it (it stood off as a shelf when he looked aside); then the same for cloth lying on the bare coat (COAT_NEAR);
  * chin: the coat's chest front under the chin (shoulderfix.py's CHIN, left alone there) takes the mantle's weights over it as
    shoulderfix.py does the rest of the yoke, and is set in where it still comes out (hidden vertices only);
  * collar: the coat's vertices under the hood (on the far levels also those through it at rest by up to OUT: the red windows)
    take the hood's weights over them by the share per vertex that is SEEN least over the gate clips (out of the hood where the
    mantle is not over it, or out of the mantle where the hood is not), then are set straight in under the hood by what they
    need (MOVE_MOST, LODS on the far levels; only inward).
Only WEIGHTS_0, JOINTS_0 and POSITION change, in place in the glb's binary (indices, normals, tangents, UVs, the skeleton, every
other mesh and every clip stay byte for byte). A mesh done is marked (its mesh's extras "seamfix"): a second run prints
"SEAMFIX: nothing to do" (--force works it again).
The check (printed per clip; the write is refused if a gate clip's seam or hem gets SLACK worse or MORE_OUT more coat vertices
come out): every clip of art/models/aaa/anim_wanderer.glb, the
idle acts finely, idle with the head turned and tipped as far as CharacterRig._look_tick goes, skinned as the engine does:
the mantle's seams' opening, the hood's hem off its rest distance on the mantle, the coat out through the hood and through the
mantle (where the hood does not lie over it), and the head and hair out through the hood.
Not modelled: the cloth springs' swing and the GPU push out of the body's capsules (core/anim/cloth_body.gd).
"""
import os
import struct
import sys

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wanderer_shoulderfix as sf  # noqa: E402  (its posing, skinning and the mantle's outer wall)

glb_splice = sf.glb_splice
LEVELS = ("", "_LOD1", "_LOD2")
WELD = 0.002                           # m: vertices of one mesh this near at rest are one place of the cloth
FRONT = (0.16, 0.05, 1.32)             # the mantle's front (glTF axes: |x| under, z over, y over), every weight smoothed there,
FRONT_FADE = 0.04                      # fading out over this. Its slit ran from under the chin down its right side (a cut
GAP_R = 0.015                          # between its panels: no vertex on another, so the weld did not shut it); two vertices this
FRONT_R = (0.0, 0.02, 0.035, 0.05, 0.07)   # near there that share no face are its two sides. Radii tried, least first
GAP_OK = 0.005                         # m: a slit opening no more than this is shut (LOD0 4.3 at 5 cm, as at 7)
HOOD_C = np.array([0.0, 1.62, 0.0])    # glTF axes: the hood's faces that face away from here are its outside
HEM = (0.01, 0.05)                     # m off the mantle at rest: a hood vertex takes all of its seat share at the first, none at the second
ON = 0.012                             # m: a hood vertex this near the mantle's face at rest lies on it (the hem)
COAT_NEAR = (0.02, 0.04)               # m off the coat at rest: likewise on the bare coat (the hood lies FIT_COAT, 15 mm, over it)
HEM_LOW = 1.62                         # m up: and only under this (above it the cowl goes with the head)
OUT = 0.012                            # m: a coat vertex this near out through a far level's hood at rest (its red windows) is set in too
UNDER = 0.03                           # m: a coat vertex this near under the hood's outer wall lies under the hood
CHIN_FADE = (1.36, 1.44)               # m up: the chest's front takes none of the mantle's weights at the first, its share from the second
COLLAR_FROM = 1.45                     # m up: and is over this
MOVE_MOST = 0.004                      # m: no coat vertex is set in further than this (LODS on the reduced levels: their coarse
LODS = 0.012                           # hoods stood 1 cm inside the coat's collar at rest, the red windows in the far hood's sides)
SINK = 0.006                           # m: a far level's hood hem is set this far inside the mantle,
HEM_MOST = 0.04                        # moving at most this far
CHOICES = sf.CHOICES
SAMPLES_ACTS = 25                      # times looked at in each idle act (the engine stills' beats: look t1.3, glance t1.1, landmark t2.0)
ACTS = ("idle_look", "idle_glance", "idle_landmark")
GATE = ("idle", "walk", "sprint", "cast_")   # (startswith: the idle acts and the head turns are idle_* / idle+*)
LOD_SLACK = 6                          # times that on the far levels (seen from 12 m and 26 m; their head-through counts are printed, not gated)
SLACK = 1.0                            # mm: a gate clip's seam or hem may come out this much worse
MORE_OUT = 2                           # and this many more coat vertices out (by over sf.OK_MM; the far levels twice as many, by
                                       # over sf.LOD_OK times it)


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"dry": "--dry" in a, "force": "--force" in a, "glb": sf.GLB, "out": None}
    for k in ("glb", "out"):
        if "--" + k in a:
            o[k] = a[a.index("--" + k) + 1]
    return o


class Wall(sf.Outer):
    """a mesh's faces that face away from `c` (its outer wall), as sf.Outer does it for the mantle round the chest"""
    def __init__(self, m, c):
        f = m.f
        cc = m.p[f].mean(1)
        n = m.nrm[f].mean(1)
        g = np.cross(m.p[f[:, 1]] - m.p[f[:, 0]], m.p[f[:, 2]] - m.p[f[:, 0]])
        keep = np.einsum('ij,ij->i', n, cc - c) > 0
        self.f = f[keep]
        self.sign = np.sign(np.einsum('ij,ij->i', g[keep], n[keep]))


def _turn(skel, trs, axis, ang):
    """trs with the Head turned by `ang` round `axis` (in its parent's frame), as sf.clips turns it"""
    head = skel.index["Head"]
    up = np.linalg.inv(skel.world(trs)[skel.parent[head]][:3, :3])
    a = up @ np.array(axis, dtype=float)
    a /= np.linalg.norm(a)
    x1, y1, z1 = a * np.sin(ang / 2)
    w1 = np.cos(ang / 2)
    tr, (x2, y2, z2, w2), sc = trs[head]
    r2 = np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                   w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])
    return {**trs, head: (tr, r2, sc)}


def poses(skel):
    """every clip (sf.SAMPLES a clip, idle with the head +-0.6 / +-0.35), the idle acts SAMPLES_ACTS times (and looking 0.5 aside
    on top), idle with the head as far as _look_tick takes it (yaw 0.75 + 0.38 into a turn, pitch 0.3 up / 0.34 down)"""
    out = [p for p in sf.clips(skel, sf.ANIM) if p[0] not in ACTS]
    keep = sf.SAMPLES
    sf.SAMPLES = SAMPLES_ACTS
    acts = [p for p in sf.clips(skel, sf.ANIM) if p[0] in ACTS]
    sf.SAMPLES = keep
    out += acts
    for _n, t, trs in [p for p in out if p[0] == "idle"][::3]:
        for ax, ang in (((0, 1, 0), 1.1), ((0, 1, 0), -1.1), ((1, 0, 0), 0.35), ((1, 0, 0), -0.35)):
            out.append(("idle+head1.1", t, _turn(skel, trs, ax, ang)))
    for n, t, trs in acts[::2]:
        for ang in (0.5, -0.5):
            out.append((n + "+look", t, _turn(skel, trs, (0, 1, 0), ang)))
    return out


def _dense(m, v, nj):
    d = np.zeros((len(v), nj))
    for k in range(4):
        np.add.at(d, (np.arange(len(v)), m.jn[v, k]), m.w[v, k])
    return d


def _top4(d):
    jn = np.argsort(-d, axis=1)[:, :4]
    w = np.take_along_axis(d, jn, 1)
    w /= w.sum(1, keepdims=True)
    return jn, w


def groups(m):
    """lists of vertex indices that lie within WELD of one another at rest (two or more)"""
    kd = KDTree(len(m.p))
    for i, p in enumerate(m.p):
        kd.insert(Vector(p), i)
    kd.balance()
    seen, out = set(), []
    for i, p in enumerate(m.p):
        if i in seen:
            continue
        g = sorted(k for _c, k, _d in kd.find_range(Vector(p), WELD))
        seen.update(g)
        if len(g) > 1:
            out.append(g)
    return out


def weld(m, nj):
    """each group's vertices take the mean of their weights (four largest, normalised); returns how many vertices changed"""
    n = 0
    for g in groups(m):
        d = _dense(m, np.array(g), nj)
        if np.abs(d - d[0]).max() < 1e-4:
            continue
        jn, w = _top4(d.mean(0, keepdims=True))
        m.jn[g], m.w[g] = jn[0], w[0]
        n += len(g)
    return n


def _front(p):
    """how much of the mantle's front a rest position is in (1 within FRONT, fading out over FRONT_FADE)"""
    def s(e0, e1, x):
        u = np.clip((x - e0) / (e1 - e0), 0, 1)
        return u * u * (3 - 2 * u)
    return s(FRONT[0] + FRONT_FADE, FRONT[0], np.abs(p[:, 0])) * s(FRONT[1] - FRONT_FADE, FRONT[1], p[:, 2]) * s(FRONT[2] - FRONT_FADE, FRONT[2], p[:, 1])


def gaps(m):
    """(pairs, rest distance): the mesh's vertices on one another (WELD), and in the mantle's front any two within GAP_R of one
    another that share no face (the two sides of a slit, or two layers of the cloth)"""
    kd = KDTree(len(m.p))
    for i, p in enumerate(m.p):
        kd.insert(Vector(p), i)
    kd.balance()
    face = {}
    for f in m.f:
        for v in f:
            face.setdefault(v, set()).update(f.tolist())
    front = _front(m.p) > 0.5
    out = []
    for i, p in enumerate(m.p):
        for _c, k, d in kd.find_range(Vector(p), GAP_R if front[i] else WELD):
            if k > i and (d <= WELD or k not in face.get(i, ())):
                out.append((i, k))
    pr = np.array(out, dtype=int).reshape(-1, 2)
    return pr, np.linalg.norm(m.p[pr[:, 0]] - m.p[pr[:, 1]], axis=1)


def smooth_front(m, nj, r):
    """the mantle's front's weights each the mean of the weights within `r` of it at rest (falling off with distance), blended in
    by _front: two sides of a slit there then go alike. Returns how many vertices changed"""
    a = _front(m.p)
    idx = np.nonzero(a > 1e-3)[0]
    kd = KDTree(len(m.p))
    for i, p in enumerate(m.p):
        kd.insert(Vector(p), i)
    kd.balance()
    d0 = _dense(m, np.arange(len(m.p)), nj)
    new = d0[idx].copy()
    for k, v in enumerate(idx):
        near = kd.find_range(Vector(m.p[v]), r)
        ws = np.array([(1 - d / r) ** 2 for _c, _i, d in near])
        new[k] = (ws[:, None] * d0[[i for _c, i, _d in near]]).sum(0) / ws.sum()
    new = a[idx, None] * new + (1 - a[idx, None]) * d0[idx]
    jn, w = _top4(new)
    m.jn[idx], m.w[idx] = jn, w
    return len(idx)


class Check:
    """the numbers of one level, per clip: {clip: [mantle seam mm, hood hem off mm, coat out of hood mm (n), coat out of mantle
    mm (n), head out of hood (n)]}"""
    def __init__(self, man, hood, coat, head, ok):
        self.ok = ok
        self.mw = sf.Outer(man)
        self.hw = Wall(hood, HOOD_C)
        self.pr, self.pr_rest = gaps(man)
        d, _ = self.mw.signed(self.mw.tree(man.p), hood.p)
        self.hh = np.nonzero((hood.p[:, 1] < HEM_LOW) & (np.abs(d) < ON))[0]
        tree = self.hw.tree(hood.p)
        d, _ = self.hw.signed(tree, coat.p)
        cand = np.nonzero((d < OUT) & (d > -UNDER) & (coat.p[:, 1] > COLLAR_FROM))[0]      # (and through it at rest: the far levels)
        self.cu = np.array([v for v in cand if abs(d[v]) >= 0.95 * tree.find_nearest(Vector(coat.p[v]))[3]], dtype=int)
        d, _ = self.mw.signed(self.mw.tree(man.p), coat.p)
        self.cm = np.nonzero((d < 0) & (d > -sf.DEEP) & (coat.p[:, 1] > 1.3))[0]
        hd = []
        for h in head:
            d, _ = self.hw.signed(tree, h.p)
            hd.append(np.nonzero((d < -0.002) & (d > -0.06))[0])
        self.head = list(zip(head, hd))
        self.where = {}

    def run(self, skel, poses, man, hood, coat):
        res = {}
        rest, _ = self.mw.signed(self.mw.tree(man.p), hood.p[self.hh])     # (a far level's hem is moved at rest: off its new rest)
        for name, _t, trs in poses:
            mats = skel.mats(trs)
            mp, hp, cp = sf.skin(man, mats), sf.skin(hood, mats), sf.skin(coat, mats)
            mt, ht = self.mw.tree(mp), self.hw.tree(hp)
            cover = BVHTree.FromPolygons([Vector(v) for v in hp], hood.f.tolist(), all_triangles=True)
            seam = (np.linalg.norm(mp[self.pr[:, 0]] - mp[self.pr[:, 1]], axis=1) - self.pr_rest).max() if len(self.pr) else 0.0
            e, _ = self.mw.signed(mt, hp[self.hh])
            a, _ = self.hw.signed(ht, cp[self.cu]) if len(self.cu) else (np.zeros(1), None)
            a[hidden(mt, self.mw, cp[self.cu])] = -1.0          # (out of the hood but under the mantle: not seen)
            c, _ = self.mw.signed(mt, cp[self.cm], cover)
            nh = 0
            for h, idx in self.head:
                if len(idx):
                    d, _ = self.hw.signed(ht, sf.skin(h, mats)[idx])
                    nh += int((d > 0.001).sum())
            v = [seam * 1000, np.abs(e - rest).max() * 1000, a.max() * 1000, int((a > self.ok).sum()),
                 c.max() * 1000, int((c > self.ok).sum()), nh]
            r = res.setdefault(name, v)
            if v[2] >= r[2] or v[4] >= r[4]:
                self.where[name] = (coat.p[self.cu[np.argmax(a)]].round(3).tolist(), coat.p[self.cm[np.argmax(c)]].round(3).tolist())
            res[name] = [max(x, y) for x, y in zip(r, v)]
        return res


def hidden(tree, wall, pts):
    """which points lie under the (posed) wall's faces, within sf.DEEP"""
    out = np.zeros(len(pts), dtype=bool)
    for k, p in enumerate(pts):
        loc, nrm, i, dist = tree.find_nearest(Vector(p))
        if loc is not None:
            d = (Vector(p) - loc).dot(nrm) * wall.sign[i]
            out[k] = -sf.DEEP < d < 0 and -d >= 0.95 * dist
    return out


def front_pick(skel, gate, man, nj, chk):
    """smooth_front at the least radius of FRONT_R that keeps the front's slits within GAP_OK over the gate clips (else the
    largest): (radius, vertices, worst opening mm)"""
    w0, j0 = man.w.copy(), man.jn.copy()
    for r in FRONT_R:
        man.w, man.jn = w0.copy(), j0.copy()
        n = smooth_front(man, nj, r) if r else 0
        worst = 0.0
        for _n, _t, trs in gate:
            mp = sf.skin(man, skel.mats(trs))
            worst = max(worst, (np.linalg.norm(mp[chk.pr[:, 0]] - mp[chk.pr[:, 1]], axis=1) - chk.pr_rest).max())
        print("SEAMFIX   front smoothed over %.3f m: its slits open %.1f mm at worst" % (r, worst * 1000))
        if worst <= GAP_OK:
            break
    return r, n, round(worst * 1000, 1)


def seat(skel, gate, man, hood, mw, head, skip=(), near=HEM):
    """the hood near `man` (the mantle, then the bare coat) toward its weights under it: the share (of CHOICES x its `near` fade)
    that keeps the hem nearest its rest distance off it over the gate clips, of those that do not let the head through the hood
    more (the far levels' hoods are coarse). Returns (vertices changed, share taken, their indices)"""
    d, fi = mw.signed(mw.tree(man.p), hood.p)
    idx = np.array([v for v in np.nonzero((hood.p[:, 1] < HEM_LOW) & (d < near[1]) & (d > -0.03))[0] if v not in skip], dtype=int)
    if not len(idx):
        return 0, 0.0, idx
    on_ = near[0] + 0.002
    u = np.clip((d[idx] - near[0]) / (near[1] - near[0]), 0, 1)
    fade = 1.0 - u * u * (3 - 2 * u)
    rest = d[idx]
    on = np.abs(rest) < on_                # (judged where it lies on the mantle: the cowl over it goes with the head)
    hw = Wall(hood, HOOD_C)
    tried = []
    for c in CHOICES:
        jn, w = sf.target(hood, man, mw, idx, fade * c, fi[idx])
        worst, out = 0.0, 0
        for _n, _t, trs in gate:
            mats = skel.mats(trs)
            hp = sf.skin(hood, mats, w, jn)
            e, _ = mw.signed(mw.tree(sf.skin(man, mats)), hp[idx])
            worst = max(worst, np.abs(e - rest)[on].max())
            ht = hw.tree(hp)
            out += sum(int((hw.signed(ht, sf.skin(h, mats)[hi])[0] > 0.001).sum()) for h, hi in head if len(hi))
        print("SEAMFIX   seat on %s share %.2f: the hem worst %.1f mm off its rest distance, head and hair out of the hood %d times" % ("the mantle" if near is HEM else "the coat", c, worst * 1000, out))
        tried.append((worst, c, jn, w, out))
    # (of the shares that halve the hem's worst, the one that lets the head through least; else none)
    ok = [t for t in tried if t[0] <= 0.5 * tried[0][0]] or tried[:1]
    _w, c, jn, w, _o = min(ok, key=lambda t: (t[4], t[0]))
    hood.jn[idx], hood.w[idx] = jn[idx], w[idx]
    return int((fade * c > 1e-3).sum()), c, idx[fade * c > 1e-3]


def seen(skel, trs, coat, hood, man, hw, mw, idx, w=None, jn=None, p=None):
    """per coat vertex how far it stands where it is seen (+): out of the hood where the mantle is not over it, or out of the
    mantle where the hood is not over it"""
    mats = skel.mats(trs)
    hp, mp = sf.skin(hood, mats), sf.skin(man, mats)
    cp = sf.skin(coat, mats, coat.w[idx] if w is None else w, coat.jn[idx] if jn is None else jn, coat.p[idx] if p is None else p)
    ht, mt = hw.tree(hp), mw.tree(mp)
    a, _ = hw.signed(ht, cp)
    a[hidden(mt, mw, cp)] = -1.0
    cover = BVHTree.FromPolygons([Vector(v) for v in hp], hood.f.tolist(), all_triangles=True)
    c, _ = mw.signed(mt, cp, cover)
    return np.maximum(a, c)


def collar(skel, gate, coat, hood, man, hw, most, out=0.0):
    """the coat under the hood toward the hood's weights over it: per vertex the share (CHOICES) that is seen least over the gate
    clips (under the mantle too it had shoulderfix.py's mantle weights: those are the share 0), then set in under the hood"""
    mw = sf.Outer(man)
    tree = hw.tree(hood.p)
    d, fi = hw.signed(tree, coat.p)
    cand = np.nonzero((d < out) & (d > -UNDER) & (coat.p[:, 1] > COLLAR_FROM))[0]
    idx = np.array([v for v in cand if abs(d[v]) >= 0.95 * tree.find_nearest(Vector(coat.p[v]))[3]], dtype=int)
    if not len(idx):
        return 0, 0, 0.0
    cands = [sf.target(coat, hood, hw, idx, np.full(len(idx), c), fi[idx]) for c in CHOICES]
    worst = np.full((len(CHOICES), len(idx)), -1.0)
    for _n, _t, trs in gate:
        for ci, (cj, cw) in enumerate(cands):
            worst[ci] = np.maximum(worst[ci], seen(skel, trs, coat, hood, man, hw, mw, idx, cw[idx], cj[idx]))
    pick = np.argmax(worst <= worst.min(0) + 5e-4, axis=0)
    jn, w = coat.jn.copy(), coat.w.copy()
    for k, v in enumerate(idx):
        jn[v], w[v] = cands[pick[k]][0][v], cands[pick[k]][1][v]
    print("SEAMFIX   collar: of %d coat vertices under the hood %s took that share of its weights" % (
        len(idx), {c: int((pick == i).sum()) for i, c in enumerate(CHOICES)}))
    p = sf.push(skel, gate, coat, hood, hw, idx, fi[idx], w, jn, most)
    mv = np.linalg.norm(p - coat.p, axis=1)
    coat.jn, coat.w, coat.p = jn, w, p
    return len(idx), int((mv > 1e-5).sum()), mv.max()


def chin(skel, poses, coat, man, mw, most):
    """the coat's chest front under the chin (shoulderfix.py's CHIN, left alone there) toward the mantle's weights over it, as
    shoulderfix.py does the rest of the yoke: the mantle's collar there goes with the Jaw and stands 4-6 cm off the coat, so the
    head's turn swung it off the coat and showed it (orange under the hood's hem). Hidden vertices only, then set in"""
    tree = mw.tree(man.p)
    d, fi = mw.signed(tree, coat.p)
    sel = np.nonzero((np.abs(coat.p[:, 0]) < sf.CHIN + 0.02) & (coat.p[:, 2] > 0.04) & (coat.p[:, 1] > CHIN_FADE[0]) & (d < 0) & (d > -sf.DEEP))[0]
    idx = np.array([v for v in sel if -d[v] >= 0.95 * tree.find_nearest(Vector(coat.p[v]))[3]], dtype=int)
    if not len(idx):
        return 0, 0, 0.0
    u = np.clip((coat.p[idx, 1] - CHIN_FADE[0]) / (CHIN_FADE[1] - CHIN_FADE[0]), 0, 1)
    jn, w, took = sf.choose(skel, poses, coat, man, mw, idx, u * u * (3 - 2 * u), fi[idx])
    p = sf.push(skel, poses, coat, man, mw, idx, fi[idx], w, jn, most)
    mv = np.linalg.norm(p - coat.p, axis=1)
    coat.jn, coat.w, coat.p = jn, w, p
    return len(idx), int((mv > 1e-5).sum()), mv.max()


def hem(hood, man, mw):
    """a far level's hood: the bottom edge's vertices standing off the mantle at rest set SINK inside it (HEM_MOST at most)"""
    e = {}
    for f in hood.f:
        for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
            k = (min(a, b), max(a, b))
            e[k] = e.get(k, 0) + 1
    # (open edges by position: the glb splits vertices at UV seams, so an edge open by index may be shut by place)
    key = lambda v: tuple(np.round(hood.p[v] / WELD).astype(int))
    pe = {}
    for (a, b), n in e.items():
        k = tuple(sorted((key(a), key(b))))
        pe[k] = pe.get(k, 0) + n
    edge = {v for (a, b), n in e.items() if pe[tuple(sorted((key(a), key(b))))] == 1 for v in (a, b)}
    low = np.array(sorted(v for v in edge if hood.p[v, 1] < 1.56), dtype=int)
    if not len(low):
        return 0, 0.0
    tree = mw.tree(man.p)
    moved, most = 0, 0.0
    for v in low:
        loc, nrm, i, _dist = tree.find_nearest(Vector(hood.p[v]))
        if loc is None:
            continue
        n = np.array(nrm) * mw.sign[i]
        to = np.array(loc) - n * SINK
        step = to - hood.p[v]
        if (hood.p[v] - np.array(loc)).dot(n) > -SINK * 0.5 and np.linalg.norm(step) <= HEM_MOST:
            hood.p[v] = to
            moved += 1
            most = max(most, float(np.linalg.norm(step)))
    return moved, most


def _write(j, binb, m, attrs):
    for attr in attrs:
        arr, fmt = {'WEIGHTS_0': (m.w, 'f'), 'JOINTS_0': (m.jn, 'B'), 'POSITION': (m.p, 'f')}[attr]
        off, ln = sf._span(j, m.at[attr])
        raw = struct.pack('<%d%s' % (arr.size, fmt), *(arr.astype(np.float32 if fmt == 'f' else np.uint8).ravel().tolist()))
        assert len(raw) == ln, attr
        binb[off:off + ln] = raw
    if 'POSITION' in attrs:
        a = j['accessors'][m.at['POSITION']]
        a['min'], a['max'] = m.p.min(0).tolist(), m.p.max(0).tolist()
    j['meshes'][m.mi].setdefault('extras', {})['seamfix'] = 1


def _print(level, before, after):
    cols = ("seam", "hem off", "coat>hood", "n", "coat>mantle", "n", "head>hood")
    print("SEAMFIX %-5s %-20s %s" % (level or "LOD0", "clip", "  ".join("%11s" % c for c in cols)))
    for k in sorted(before, key=lambda k: -max(before[k][0], before[k][1], before[k][2])):
        if k.startswith(GATE) or k.startswith(("pivot", "start", "turn")):
            print("SEAMFIX %-5s %-20s %s" % (level or "LOD0", k, "  ".join(
                "%5.1f->%5.1f" % (b, a) if i not in (3, 5, 6) else "%4d->%4d " % (b, a) for i, (b, a) in enumerate(zip(before[k], after[k])))))


def main():
    o = _args()
    data = open(o["glb"], 'rb').read()
    j, b = glb_splice.parse(data)
    skel = sf.Skeleton(j, b)
    assert np.allclose(skel.mats(), np.eye(4), atol=1e-4), "the glb's rest is not its bind pose"
    nj = len(skel.joints)
    todo = [L for L in LEVELS if o["force"] or not all(
        j['meshes'][sf.Mesh(j, b, n + L).mi].get('extras', {}).get('seamfix') for n in ("G_Mantle", "G_Hood", "G_Coat"))]
    if not todo:
        print("SEAMFIX: nothing to do")
        return
    ps = poses(skel)
    gate = [p for p in ps if p[0].startswith(GATE) and not p[0].endswith("+look")]   # (an act's turn and the look's on top: printed only)
    print("SEAMFIX: %d poses (%d in the gate clips)" % (len(ps), len(gate)))
    binb = bytearray(b)
    fails = []
    for L in todo:
        man, hood, coat = (sf.Mesh(j, b, n + L) for n in ("G_Mantle", "G_Hood", "G_Coat"))
        head = [sf.Mesh(j, b, n + L) for n in ("G_BodyHead", "G_Hair")]
        rest = {n: m.p.copy() for n, m in (("mantle", man), ("hood", hood), ("coat", coat))}
        chk = Check(man, hood, coat, head, sf.OK_MM / 1000 * (sf.LOD_OK if L else 1))
        before = chk.run(skel, ps, man, hood, coat)
        log = {"weld": {n: weld(m, nj) for n, m in (("mantle", man), ("hood", hood), ("coat", coat))}}
        log["front"] = front_pick(skel, gate, man, nj, chk)
        if L:
            log["hem"] = hem(hood, man, sf.Outer(man))
        n1, c1, on_man = seat(skel, gate, man, hood, sf.Outer(man), chk.head)
        # the hood's cloth lying on the bare coat takes the coat's weights (hoodfix.py gave it them; shoulderfix.py since moved the coat's)
        n2, c2, _ = seat(skel, gate, coat, hood, sf.Outer(coat), chk.head, skip=set(on_man.tolist()), near=COAT_NEAR)
        log["seat"] = (n1, c1, n2, c2)
        log["chin"] = chin(skel, ps, coat, man, sf.Outer(man), LODS if L else MOVE_MOST)
        log["collar"] = collar(skel, gate, coat, hood, man, Wall(hood, HOOD_C), LODS if L else MOVE_MOST, OUT if L else 0.0)
        after = chk.run(skel, ps, man, hood, coat)
        _print(L, before, after)
        print("SEAMFIX %s: welded weights of %s vertices; hem %s (moved, most m); hood seated %s (on the mantle: vertices, share; on the coat: vertices, share); "
              "chest under the chin %s, coat under the hood %s (reweighted, set in, most m); rest moved (m): %s" % (
                  L or "LOD0", log["weld"], log.get("hem"), log["seat"], log["chin"], log["collar"],
                  {n: round(float(np.linalg.norm(m.p - rest[n], axis=1).max()), 4) for n, m in (("mantle", man), ("hood", hood), ("coat", coat))}))
        for k in sorted(after, key=lambda k: -max(after[k][2], after[k][4]))[:6]:
            print("SEAMFIX %s worst left in %-20s coat out of the hood at %s, out of the mantle at %s (rest, glTF axes)" % (L or "LOD0", k, *chk.where[k]))
        for k in before:
            b_, a_ = before[k], after[k]
            sl = SLACK * (LOD_SLACK if L else 1)
            if k.startswith(GATE) and not k.endswith("+look") and (a_[0] > b_[0] + sl or a_[1] > b_[1] + sl or any(
                    a_[i + 1] > b_[i + 1] + MORE_OUT * (2 if L else 1) for i in (2, 4))):
                fails.append((L or "LOD0", k, [round(x, 1) for x in before[k]], [round(x, 1) for x in after[k]]))
            if k.startswith(GATE) and not k.endswith("+look") and after[k][6] > before[k][6] + (0 if not L else 5) and not L:
                fails.append((L or "LOD0", k, "head out of the hood", before[k][6], after[k][6]))
        _write(j, binb, man, ('WEIGHTS_0', 'JOINTS_0'))
        _write(j, binb, hood, ('WEIGHTS_0', 'JOINTS_0') + (('POSITION',) if L else ()))
        _write(j, binb, coat, ('WEIGHTS_0', 'JOINTS_0', 'POSITION'))
    for f in fails:
        print("SEAMFIX worse:", f)
    if fails and not o["force"]:
        raise SystemExit("SEAMFIX: %d gate clip checks got worse; nothing written" % len(fails))
    if o["dry"]:
        print("SEAMFIX: dry run, nothing written")
        return
    glb = glb_splice.build(j, bytes(binb))
    dst = o["out"] or o["glb"]
    if dst == o["glb"]:
        glb_splice.write_safe(dst, glb)
    else:
        with open(dst, "wb") as f:
            f.write(glb)
    print("SEAMFIX wrote", dst, len(glb) // 1024, "KB; levels", [L or "LOD0" for L in todo])


if __name__ == "__main__":
    main()
