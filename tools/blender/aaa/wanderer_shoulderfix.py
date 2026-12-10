"""The wanderer's coat kept under his mantle at the shoulders when he moves (9 Dec; the coat's shoulder came through the
mantle beside the hood's hem in idle, walk and the casts: a red scrap and the black seam slit on each shoulder).

    tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup -P tools/blender/aaa/wanderer_shoulderfix.py -- [--dry] [--force] [--glb PATH] [--out PATH]

Why: at the shoulder the mantle (G_Mantle, the cape) rides UpperChest (+ Head) while the coat (G_Coat) under it rides the
Left/RightShoulder and UpperArm bones, so when the arm turns the two surfaces part and the coat comes out through the cape.
What this does, on G_Coat and its _LOD1/_LOD2 only: every coat vertex that lies under the mantle at rest (but the chest's
front under the chin, CHIN) takes the skin weights of the mantle at the point above it (barycentric on the mantle's face, the
four largest kept, normalised), all of them on the yoke, fading out down the chest (FADE). A coat vertex carried by the same
weights as the cloth over it keeps its gap under it in every pose (the head's turn and the cape's springs included). Where the
mantle's facets still bend past it (its own weights change fast across a face), the vertex is set straight in under the mantle
by what it needs (at most MOVE_MOST; only ever inward, only vertices hidden under the mantle). Only the coats' WEIGHTS_0,
JOINTS_0 and POSITION change, in place in the glb's binary (no Blender export round trip: normals, tangents, UVs, indices, the
skeleton, every other mesh and every clip stay byte for byte). Each coat vertex takes the share of the mantle's weights (CHOICES) that comes out
least over every clip. A coat done is marked (its mesh's extras "shoulderfix"): running it again says "SHOULDERFIX: nothing to
do" (--force would blend again: only on a freshly exported coat).
Run it again after any export that rewrites G_Coat or G_Mantle (wanderer_aaa.py --stage export).
The check (printed, the write refused if idle, walk, sprint or a cast fails it): every clip of art/models/aaa/anim_wanderer.glb
(and idle with the head turned and tipped, CharacterRig._look_tick), skinned as the engine does (joint world x inverse bind),
each reweighted coat vertex against the posed mantle's outer face, where the hood does not lie over it.
Not modelled: the engine's GPU push out of the body's capsules (core/anim/cloth_body.gd, 4 mm pads) and the cape's spring swing.
"""
import os
import struct
import sys

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
if not os.path.exists(os.path.join(HERE, "..", "glb_splice.py")):      # (a working copy outside the repo)
    ROOT = os.environ.get("UMBRAL_ROOT", "/Users/luke/Developer/UmbralReaches")
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
import glb_splice  # noqa: E402

GLB = os.path.join(ROOT, "art", "models", "aaa", "wanderer.glb")
ANIM = os.path.join(ROOT, "art", "models", "aaa", "anim_wanderer.glb")
PAIRS = (("G_Coat", "G_Mantle"), ("G_Coat_LOD1", "G_Mantle_LOD1"), ("G_Coat_LOD2", "G_Mantle_LOD2"))
CHEST = np.array([0.0, 1.35, 0.044])   # glTF axes (+Y up, +Z his front): "away from the chest" is away from here
FADE = (1.41, 1.47)                    # m (rest height): under the mantle the coat takes none of the mantle's weights at the first,
                                       # all of them from the second up (between them it lies 3-8 cm under the cape: room to bend)
CHIN = 0.09                            # m: half the width of the chest's front left alone
GATE = ("idle", "idle+head", "walk", "sprint", "cast_")   # the clips the write is refused on (every clip is printed)
DEEP = 0.08                            # m: a coat vertex this far or nearer under the mantle's outer wall lies under the mantle
HOOD_OVER = 0.015                      # m: coat out of the mantle with the hood this near over it is not seen
SAMPLES = 8                            # times looked at per clip
MARGIN = 0.0015                        # m: a vertex set in is set this far under the mantle's worst pose
MOVE_MOST = 0.004                      # m: no coat vertex is set in further than this (LODS on the reduced coats, seen from metres away)
LODS = 0.006
CHOICES = (0.0, 0.25, 0.5, 0.75, 1.0)    # how much of the mantle's weights a coat vertex may take (times its FADE share)
LOD_OK = 3                             # the reduced coats (seen from metres away) may come out this many times OK_MM
OK_MM = 1.0                            # the check: no coat vertex under the mantle at rest stands further out than this


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"dry": "--dry" in a, "force": "--force" in a, "glb": GLB, "out": None}
    for k in ("glb", "out"):
        if "--" + k in a:
            o[k] = a[a.index("--" + k) + 1]
    return o


def _acc(j, b, i):
    a = j['accessors'][i]
    return np.array(glb_splice.acc_values(j, b, i), dtype=np.float64).reshape(a['count'], -1)


def _span(j, i):
    """(offset, length) of a tightly packed accessor in the binary chunk"""
    a = j['accessors'][i]
    bv = j['bufferViews'][a['bufferView']]
    elem = glb_splice.CSIZE[a['componentType']] * glb_splice.NCOMP[a['type']]
    assert (bv.get('byteStride') or elem) == elem, "interleaved accessor"
    return bv.get('byteOffset', 0) + a.get('byteOffset', 0), a['count'] * elem


class Mesh:
    def __init__(self, j, b, name):
        node = next(n for n in j['nodes'] if n.get('name') == name)
        self.mi = node['mesh']
        prims = j['meshes'][node['mesh']]['primitives']
        assert len(prims) == 1, name
        self.at = prims[0]['attributes']
        self.p = _acc(j, b, self.at['POSITION'])
        self.jn = _acc(j, b, self.at['JOINTS_0']).astype(int)
        self.w = _acc(j, b, self.at['WEIGHTS_0'])
        self.f = _acc(j, b, prims[0]['indices']).astype(int).reshape(-1, 3)
        self.nrm = _acc(j, b, self.at['NORMAL'])


class Skeleton:
    """the glb's node tree, posed by a clip of anim_wanderer.glb (by node name), skinned as glTF says: world x inverse bind"""
    def __init__(self, j, b):
        self.nodes = j['nodes']
        self.parent = {c: i for i, n in enumerate(self.nodes) for c in n.get('children', [])}
        sk = j['skins'][0]
        self.joints = sk['joints']
        self.ibm = _acc(j, b, sk['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)
        self.index = {n.get('name'): i for i, n in enumerate(self.nodes)}

    def mats(self, trs=None):
        return self.world(trs)[self.joints] @ self.ibm

    def world(self, trs=None):
        trs = trs or {}
        cache = {}

        def world(i):
            if i not in cache:
                n = self.nodes[i]
                t, r, s = trs.get(i, (n.get('translation', [0, 0, 0]), n.get('rotation', [0, 0, 0, 1]), n.get('scale', [1, 1, 1])))
                m = np.array(glb_splice.node_local({'translation': list(t), 'rotation': list(r), 'scale': list(s)}) if 'matrix' not in n
                             else n['matrix']).reshape(4, 4).T
                cache[i] = world(self.parent[i]) @ m if i in self.parent else m
            return cache[i]
        return np.array([world(i) for i in range(len(self.nodes))])


def clips(skel, path):
    """[(clip name, time, {node index: (t, r, s)})] at SAMPLES times of every clip"""
    j, b = glb_splice.parse(open(path, 'rb').read())
    out = []
    for an in j['animations']:
        chans = []
        for c in an['channels']:
            node = skel.index.get(j['nodes'][c['target']['node']].get('name'))
            if node is None:
                continue
            s = an['samplers'][c['sampler']]
            chans.append((node, c['target']['path'], _acc(j, b, s['input'])[:, 0], _acc(j, b, s['output'])))
        end = max(ch[2][-1] for ch in chans)
        for k in range(SAMPLES):
            t = end * k / max(SAMPLES - 1, 1)
            trs = {}
            for node, path_, ti, vo in chans:
                n = skel.nodes[node]
                cur = list(trs.get(node, (n.get('translation', [0, 0, 0]), n.get('rotation', [0, 0, 0, 1]), n.get('scale', [1, 1, 1]))))
                i = int(np.clip(np.searchsorted(ti, t) - 1, 0, len(ti) - 1))
                i2 = min(i + 1, len(ti) - 1)
                u = 0.0 if i2 == i else float(np.clip((t - ti[i]) / (ti[i2] - ti[i]), 0, 1))
                a, c2 = vo[i], vo[i2]
                if path_ == 'rotation':
                    c2 = -c2 if np.dot(a, c2) < 0 else c2
                    v = a * (1 - u) + c2 * u
                    v /= np.linalg.norm(v)
                else:
                    v = a * (1 - u) + c2 * u
                cur[{'translation': 0, 'rotation': 1, 'scale': 2}[path_]] = v
                trs[node] = tuple(cur)
            out.append((an['name'].replace("wanderer_refit_", ""), t, trs))
    # the engine turns his head toward what he looks at (CharacterRig._look_tick): idle with the head turned and tipped
    head = skel.index["Head"]
    for name, t, trs in [p for p in out if p[0] == "idle"][::4]:
        up = np.linalg.inv(skel.world(trs)[skel.parent[head]][:3, :3])
        for axis, ang in (((0, 1, 0), 0.6), ((0, 1, 0), -0.6), ((1, 0, 0), 0.35), ((1, 0, 0), -0.35)):
            a = up @ np.array(axis, dtype=float)
            a /= np.linalg.norm(a)
            q = np.r_[a * np.sin(ang / 2), np.cos(ang / 2)]
            tr, r, sc = trs[head]
            x1, y1, z1, w1 = q
            x2, y2, z2, w2 = r
            r2 = np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                           w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])
            out.append(("idle+head", t, {**trs, head: (tr, r2, sc)}))
    return out


def skin(m, mats, w=None, jn=None, p=None):
    w = m.w if w is None else w
    jn = m.jn if jn is None else jn
    p = m.p if p is None else p
    ph = np.c_[p, np.ones(len(p))]
    out = np.zeros((len(p), 3))
    for k in range(4):
        out += w[:, k:k + 1] * np.einsum('nij,nj->ni', mats[jn[:, k]], ph)[:, :3]
    return out


class Outer:
    """the mantle's faces that face away from the chest (its outer wall), as a BVH of the given positions"""
    def __init__(self, mantle):
        f = mantle.f
        c = mantle.p[f].mean(1)
        n = mantle.nrm[f].mean(1)
        g = np.cross(mantle.p[f[:, 1]] - mantle.p[f[:, 0]], mantle.p[f[:, 2]] - mantle.p[f[:, 0]])
        keep = np.einsum('ij,ij->i', n, c - CHEST) > 0
        self.f = f[keep]
        self.sign = np.sign(np.einsum('ij,ij->i', g[keep], n[keep]))     # the winding against the authored normal

    def tree(self, pos):
        return BVHTree.FromPolygons([Vector(v) for v in pos], self.f.tolist(), all_triangles=True)

    def signed(self, tree, pts, cover=None):
        """(signed distance out of the outer wall, nearest face) per point (+ = outside); with `cover` (a BVH of the posed hood)
        a point out of the wall that the hood lies over (a ray out along the wall's normal meets it) counts as not out"""
        d = np.zeros(len(pts))
        fi = np.zeros(len(pts), dtype=int)
        for k, p in enumerate(pts):
            loc, nrm, i, dist = tree.find_nearest(Vector(p))
            fi[k] = i
            d[k] = (Vector(p) - loc).dot(nrm) * self.sign[i] if loc is not None else -1.0
            if cover is not None and d[k] > 0 and cover.ray_cast(Vector(p), nrm * float(self.sign[i]), HOOD_OVER)[0] is not None:
                d[k] = -d[k]
        return d, fi


def under(coat, mantle, outer):
    """coat vertices above FADE[0] that lie under the mantle's outer wall at rest: (indices, how much of the mantle's weights, nearest face)"""
    sel = np.nonzero(coat.p[:, 1] > FADE[0])[0]
    tree = outer.tree(mantle.p)
    d, fi = outer.signed(tree, coat.p[sel])
    # under a face, not beside the mantle's rim (there the nearest point is on its edge: that coat is the bare collar's)
    inside = np.array([-dk >= 0.95 * tree.find_nearest(Vector(p))[3] for p, dk in zip(coat.p[sel], d)])
    # (not the chest's front under the chin: there the mantle rides the Jaw and stands 4-6 cm off the coat, the hood's collar on it)
    chin = (np.abs(coat.p[sel, 0]) < CHIN) & (coat.p[sel, 2] > 0.05)
    ok = (d < 0) & (d > -DEEP) & ~chin & inside
    u = np.clip((coat.p[sel[ok], 1] - FADE[0]) / (FADE[1] - FADE[0]), 0, 1)
    return sel[ok], u * u * (3 - 2 * u), fi[ok]


def target(coat, mantle, outer, idx, share, fi):
    """the coat's new weights: its own blended toward the mantle's over it (barycentric), 4 largest, normalised"""
    jn, w = coat.jn.copy(), coat.w.copy()
    for k, v in enumerate(idx):
        tri = outer.f[fi[k]]
        a, b, c = mantle.p[tri]
        p = coat.p[v]
        # barycentric of the point's projection on the face (clamped: a point beside the face takes its nearest corners)
        m = np.array([b - a, c - a]).T
        uv = np.linalg.lstsq(m, p - a, rcond=None)[0]
        bc = np.clip(np.array([1 - uv.sum(), uv[0], uv[1]]), 0, None)
        bc /= bc.sum()
        f = float(share[k])
        acc = {}
        for jj, ww in zip(coat.jn[v], coat.w[v]):
            acc[jj] = acc.get(jj, 0.0) + ww * (1 - f)
        for corner, bw in zip(tri, bc):
            for jj, ww in zip(mantle.jn[corner], mantle.w[corner]):
                acc[jj] = acc.get(jj, 0.0) + ww * bw * f
        top = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
        s = sum(x for _, x in top)
        top += [(0, 0.0)] * (4 - len(top))
        jn[v] = [jj for jj, _ in top]
        w[v] = [x / s for _, x in top]
    return jn, w


def choose(skel, poses, coat, mantle, outer, idx, share, fi):
    """per vertex, how far toward the mantle's weights (CHOICES of its share): the least that comes out least in every clip
    (the mantle's large facets bend past a vertex carried by their corners' blend: there its own weights may sit better)"""
    cands = [target(coat, mantle, outer, idx, share * c, fi) for c in CHOICES]
    worst = np.full((len(CHOICES), len(idx)), -1.0)
    for _name, _t, trs in poses:
        mats = skel.mats(trs)
        tree = outer.tree(skin(mantle, mats))
        for ci, (jn, w) in enumerate(cands):    # (raw, not the hood's cover: a vertex the hood hides now may not be in the engine)
            d, _ = outer.signed(tree, skin(coat, mats, w[idx], jn[idx], coat.p[idx]))
            worst[ci] = np.maximum(worst[ci], d)
    pick = np.argmax(worst <= worst.min(0) + 5e-4, axis=0)    # (the first within half a millimetre of the best)
    jn, w = coat.jn.copy(), coat.w.copy()
    for k, v in enumerate(idx):
        jn[v], w[v] = cands[pick[k]][0][v], cands[pick[k]][1][v]
    return jn, w, np.array(CHOICES)[pick]


def push(skel, poses, coat, mantle, outer, idx, fi, w, jn, most=MOVE_MOST):
    """the coat's positions with each vertex under the mantle that still comes out in a pose set in by what it needs (+ MARGIN,
    at most MOVE_MOST), straight in under the mantle's face over it at rest: only ever inward"""
    f = outer.f[fi]
    g = np.cross(mantle.p[f[:, 1]] - mantle.p[f[:, 0]], mantle.p[f[:, 2]] - mantle.p[f[:, 0]]) * outer.sign[fi][:, None]
    out_n = g / np.linalg.norm(g, axis=1)[:, None]
    p = coat.p.copy()
    for _ in range(3):         # (a vertex set in is looked at again: the skin turns the step a little)
        need = np.full(len(idx), -1.0)
        for _name, _t, trs in poses:
            mats = skel.mats(trs)
            d, _ = outer.signed(outer.tree(skin(mantle, mats)), skin(coat, mats, w, jn, p)[idx])
            need = np.maximum(need, d)
        step = np.clip(need + MARGIN, 0, None)
        step = np.minimum(step, most - np.einsum('ij,ij->i', coat.p[idx] - p[idx], out_n))
        if step.max() < 1e-4:
            break
        p[idx] -= step[:, None] * out_n
    return p


def measure(skel, poses, coat, mantle, hood, outer, idx, w, jn, p=None):
    """{clip: (worst mm out, vertices out by > OK_MM)} over the poses, where the hood does not cover it"""
    res = {}
    for name, _t, trs in poses:
        mats = skel.mats(trs)
        hp = skin(hood, mats)
        cover = BVHTree.FromPolygons([Vector(v) for v in hp], hood.f.tolist(), all_triangles=True)
        d, _ = outer.signed(outer.tree(skin(mantle, mats)), skin(coat, mats, w, jn, p)[idx], cover)
        worst, n = res.get(name, (-1e9, 0))
        res[name] = (max(worst, d.max() * 1000), max(n, int((d * 1000 > OK_MM).sum())))
    return res


def main():
    o = _args()
    data = open(o["glb"], 'rb').read()
    j, b = glb_splice.parse(data)
    skel = Skeleton(j, b)
    assert np.allclose(skel.mats(), np.eye(4), atol=1e-4), "the glb's rest is not its bind pose"
    poses = clips(skel, ANIM)
    binb = bytearray(b)
    changed, fails = [], []
    for cname, mname in PAIRS:
        coat, mantle, hood = Mesh(j, b, cname), Mesh(j, b, mname), Mesh(j, b, cname.replace("Coat", "Hood"))
        outer = Outer(mantle)
        idx, share, fi = under(coat, mantle, outer)
        mark = j['meshes'][coat.mi].setdefault('extras', {})
        if mark.get('shoulderfix') and not o["force"]:      # (set below: a coat done once would blend again)
            continue
        jn, w, took = choose(skel, poses, coat, mantle, outer, idx, share, fi)
        print("SHOULDERFIX %s: of %d coat vertices under the mantle %s took that much of the mantle's weights" % (
            cname, len(idx), {c: int((took == c).sum()) for c in CHOICES}))
        before = measure(skel, poses, coat, mantle, hood, outer, idx, coat.w, coat.jn)
        p = push(skel, poses, coat, mantle, outer, idx, fi, w, jn, LODS if "_LOD" in cname else MOVE_MOST)
        mv = np.linalg.norm(p - coat.p, axis=1)
        after = measure(skel, poses, coat, mantle, hood, outer, idx, w, jn, p)
        for k in sorted(before, key=lambda k: -before[k][0]):
            print("SHOULDERFIX %s %-18s worst %+6.1f mm (%3d out) -> %+6.1f mm (%3d out)" % (cname, k, *before[k], *after[k]))
        worst = max(v for k, v in after.items() if k.startswith(GATE))
        print("SHOULDERFIX %s: %d coat vertices under the mantle reweighted, %d of them set in (by up to %.1f mm); worst over idle, walk, sprint and the casts %+.1f mm -> %+.1f mm, over every clip %+.1f -> %+.1f" % (
            cname, len(idx), int((mv > 1e-5).sum()), mv.max() * 1000, max(v for k, v in before.items() if k.startswith(GATE))[0], worst[0],
            max(before.values())[0], max(after.values())[0]))
        if worst[0] > OK_MM * (LOD_OK if "_LOD" in cname else 1):
            fails.append(cname)
        a = j['accessors'][coat.at['POSITION']]
        a['min'], a['max'] = p.min(0).tolist(), p.max(0).tolist()
        for attr, arr, fmt in (('WEIGHTS_0', w, 'f'), ('JOINTS_0', jn, 'B'), ('POSITION', p, 'f')):
            off, ln = _span(j, coat.at[attr])
            raw = struct.pack('<%d%s' % (arr.size, fmt), *(arr.astype(np.float32 if fmt == 'f' else np.uint8).ravel().tolist()))
            assert len(raw) == ln
            binb[off:off + ln] = raw
        mark['shoulderfix'] = 1
        changed.append(cname)
    if not changed:
        print("SHOULDERFIX: nothing to do")
        return
    if fails:
        raise SystemExit("SHOULDERFIX: %s still come through the mantle by more than %.1f mm; nothing written" % (fails, OK_MM))
    if o["dry"]:
        print("SHOULDERFIX: dry run, nothing written")
        return
    glb = glb_splice.build(j, bytes(binb))         # (the same JSON but the coats' bounds and marks; the binary changed in place)
    dst = o["out"] or o["glb"]
    if dst == o["glb"]:
        glb_splice.write_safe(dst, glb)
    else:
        with open(dst, "wb") as f:
            f.write(glb)
    print("SHOULDERFIX wrote", dst, len(glb) // 1024, "KB; reweighted", changed)


if __name__ == "__main__":
    main()
