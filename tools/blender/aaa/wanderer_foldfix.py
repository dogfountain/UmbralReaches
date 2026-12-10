"""The wanderer's mantle and hood (LOD0) lit from the side they face, and kept from turning inside out when he moves (9 Dec;
engine stills: a flat dark quad on the mantle by the shoulder in idle, dark wedges on its front; torn purple shards and flat
dark patches on the hood and the mantle's hem in the bends and with the head turned).

    tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup -P tools/blender/aaa/wanderer_foldfix.py -- [--dry] [--force] [--glb PATH] [--out PATH]

Run it after wanderer_seamfix.py (again after any export that rewrites G_Mantle or G_Hood). On G_Mantle and G_Hood only (not
their _LOD1/_LOD2, not the coat), in place in the glb's binary like seamfix.py:
  * normals: the cloth is drawn double-sided (core/player/wanderer_cloth.gdshader, cull_disabled) and the engine lights a face
    seen from behind with its normals turned round, so a corner whose normal points against its face's winding is lit from
    inside from either side: the dark quad and wedges. Every such vertex takes the mean of its faces' (area-weighted) normals,
    its UV twins at the same place too (they stay one smooth surface); its tangent is set square to it again (w kept);
  * strays: the mantle's UVs are cut into ~100 islands; a few small ones (ISLAND_MOST triangles) lie on the atlas's black (the
    bake's gutter round them, AO 0: dark facets on the chest's front and under the arms). Such an island is laid on the panel
    next to it (its vertices' twins' UVs there, else that panel's own map fitted round it), only where the panel is clean;
  * folds: a triangle whose posed winding turns against its own skinned normals in a pose (it is drawn from its back there: the
    shards) is a fold of the skin weights (a narrow band between the Head and the chest, the cloak's springs against the arm).
    Tried, per mesh: the weights round those triangles smoothed over the cloth (each place toward the mean of its neighbours',
    faded out over RADII, ITERS rounds), and each such triangle's corners taken toward their mean (EQ). The one with the
    fewest flips over every pose wins, if seamfix.py's own numbers (the mantle's seams, the hood's hem on the mantle, the coat
    out of the hood or the mantle, the head out of the hood) get no worse in its gate clips (by seamfix.SLACK / MORE_OUT); the
    hood's hem on the mantle, the mantle's front slit and the mantle's yoke over EQ_TOP keep their weights (the coat under it
    and the hood's hem ride them: shoulderfix.py, seamfix.py).
Only NORMAL, TANGENT, TEXCOORD_0, WEIGHTS_0 and JOINTS_0 change (indices, positions, every other mesh and every clip byte for byte).
Done meshes are marked (extras "foldfix"): a second run prints "FOLDFIX: nothing to do" (--force works them again).
The poses: every clip of art/models/aaa/anim_wanderer.glb (seamfix.poses: the idle acts finely, idle with the head as far as
CharacterRig._look_tick takes it), and every other sample of each clip with the head turned 1.13 rad (yaw 0.75 + 0.38 into a
turn) and tipped 0.34 rad, skinned as the engine does (joint world x inverse bind; normals by the blended basis).
Not modelled: the cloth springs' swing and the GPU push out of the body's capsules (core/anim/cloth_body.gd).
"""
import os
import struct
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wanderer_shoulderfix as sf  # noqa: E402  (posing, skinning)
import wanderer_seamfix as sm      # noqa: E402  (the poses, the head turn, the check)

glb_splice = sf.glb_splice
MESHES = ("G_Mantle", "G_Hood")
WELD = sm.WELD                     # m: vertices this near at rest are one place of the cloth (UV/normal twins)
TURNS = (((0, 1, 0), 1.13, "yaw"), ((0, 1, 0), -1.13, "yaw"), ((1, 0, 0), 0.34, "pitch"), ((1, 0, 0), -0.34, "pitch"))
RADII = (0.03, 0.05, 0.08, 0.12)   # m: the weights smoothed this far round a folding triangle (fading out to the edge)
ITERS = (4, 8, 16, 32)             # rounds of neighbour means
RATE = 0.5                         # each round's step toward the neighbours' mean
ORM = os.path.join(sf.ROOT, "art", "models", "aaa", "wanderer_cloth_orm.png")   # the cloth atlas's occlusion (red)
NEAR_FIT = 0.08                    # m: a stray island's new map is fitted to its neighbour island's vertices this near
AO_PCT = 10                        # a triangle's AO: this percentile of its samples over its UV triangle
AO_DARK = 0.45                     # a triangle this dark under it is on the bake's black (the cloth round it lies near 0.8-0.9)
AO_GAP = 0.3                       # and this much darker than the cloth round it
AO_MIP = 8                         # AO is read box-averaged over this many texels a side (the mip a distant camera reads:
                                   # a piece a few texels wide drowns in the black gutter round it there)
ISLAND_MOST = 6                    # triangles: only a UV island this small is moved (a stray piece, not a panel)
EQ = ((0.5, 1), (1.0, 1), (0.5, 3))   # (step, passes) of a turning triangle's corners toward their mean
EQ_TOP = 1.41                      # m up (rest): the mantle's weights over this are left (shoulderfix.FADE[0]: the coat takes them)


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"dry": "--dry" in a, "force": "--force" in a, "glb": sf.GLB, "out": None}
    for k in ("glb", "out"):
        if "--" + k in a:
            o[k] = a[a.index("--" + k) + 1]
    return o


def poses(skel):
    """seamfix.poses, and every other sample of each clip with the head turned and tipped (TURNS)"""
    ps = sm.poses(skel)
    extra = []
    for n, t, trs in ps[::2]:
        if "+" not in n:
            extra += [(n + "+" + lab, t, sm._turn(skel, trs, ax, ang)) for ax, ang, lab in TURNS]
    return ps + extra


def places(m):
    """per vertex the index of its place (vertices within WELD at rest share one), and the places' vertex lists"""
    key = [tuple(k) for k in np.round(m.p / WELD).astype(int)]
    ids = {}
    rep = np.array([ids.setdefault(k, len(ids)) for k in key])
    groups = [[] for _ in ids]
    for v, r in enumerate(rep):
        groups[r].append(v)
    return rep, groups


def face_normals(p, f):
    g = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    return g                       # (length = twice the area: area-weighted)


def fix_normals(m):
    """vertices with a corner normal against its face's winding take their faces' mean normal (and so do their twins at that
    place, the place's faces' mean); returns the vertices changed"""
    f = m.f
    g = face_normals(m.p, f)
    d = np.einsum('ij,ikj->ik', g, m.nrm[f])
    bad = np.unique(f[d < 0])
    if not len(bad):
        return bad
    rep, groups = places(m)
    acc = np.zeros((len(groups), 3))
    for k in range(3):
        np.add.at(acc, rep[f[:, k]], g)
    out = []
    for r in np.unique(rep[bad]):
        n = acc[r] / max(np.linalg.norm(acc[r]), 1e-12)
        for v in groups[r]:
            # (a twin with a face the place's mean faces against keeps its own faces' mean: a hard edge stays)
            own = g[(f == v).any(1)].sum(0)
            nv = n if np.dot(n, own) > 0 and all(np.dot(n, gg) > 0 for gg in g[(f == v).any(1)]) else own / max(np.linalg.norm(own), 1e-12)
            if np.dot(nv, m.nrm[v]) < 0.9999:
                m.nrm[v] = nv
                out.append(v)
    return np.array(sorted(set(out)), dtype=int)


def _ao_sampler():
    import bpy
    im = bpy.data.images.load(ORM)
    w, h = im.size
    px = np.array(im.pixels[:], np.float32).reshape(h, w, im.channels)[:, :, 0]
    px = px.reshape(h // AO_MIP, AO_MIP, w // AO_MIP, AO_MIP).mean((1, 3)).repeat(AO_MIP, 0).repeat(AO_MIP, 1)

    def ao(uvs):                   # glTF UVs (v down) -> the red channel (Blender's rows run up)
        x = np.clip((uvs[:, 0] % 1.0) * w, 0, w - 1).astype(int)
        y = np.clip(h - 1 - (uvs[:, 1] % 1.0) * h, 0, h - 1).astype(int)
        return px[y, x]
    return ao


BARY = np.array([(a, b_, 1 - a - b_) for a in np.linspace(0.02, 0.96, 9) for b_ in np.linspace(0.02, 0.96, 9) if a + b_ <= 0.98])


def tri_ao(ao, uv, f):
    """per triangle the AO under it (its PCT-th lowest sample over the UV triangle)"""
    pts = np.einsum('kc,tcd->tkd', BARY, uv[f])
    return np.percentile(ao(pts.reshape(-1, 2)).reshape(len(f), -1), AO_PCT, axis=1)


def islands(f, n):
    par = list(range(n))

    def fd(x):
        while par[x] != x:
            par[x] = par[par[x]]
            x = par[x]
        return x
    for t in f:
        for a, b_ in ((t[0], t[1]), (t[1], t[2])):
            ra, rb = fd(a), fd(b_)
            if ra != rb:
                par[ra] = rb
    return np.array([fd(t[0]) for t in f])


def _uvsign(uv, f):
    d1, d2 = uv[f[:, 1]] - uv[f[:, 0]], uv[f[:, 2]] - uv[f[:, 0]]
    return d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]


def fix_strays(m, uv, tan, ao, loose=False):
    """a small UV island (ISLAND_MOST triangles) whose cloth samples the atlas's black (its AO under AO_DARK, AO_GAP darker than
    the cloth round it: the bake's gutter, or another piece's shadow) is laid on the island next to it: each vertex takes its
    twin's UV and tangent at the same place there, else the UV and tangent of the nearest point on that island's surface
    (needs 3 of its vertices within NEAR_FIT); only if the island is clean under it there and keeps that
    island's winding; else the lightest place that is clean or AO_GAP/2 lighter. `loose` (wanderer_chinfix.py, for the islands this
    left): a neighbour of the same size or a smaller one will do, and one with the opposite winding (the island's tangents' handedness
    turned over with its UVs). Returns [(island's triangles, AO before, after or None)]"""
    f = m.f
    rep, groups = places(m)
    isl = islands(f, len(m.p))
    a = tri_ao(ao, uv, f)
    by_place = {}
    for t in range(len(f)):
        for r in rep[f[t]]:
            by_place.setdefault(r, []).append(t)
    out = []
    for i in np.unique(isl):
        ts = np.nonzero(isl == i)[0]
        if len(ts) > ISLAND_MOST:
            continue
        near = sorted({u for t in ts for r in rep[f[t]] for u in by_place[r] if isl[u] != i})
        if not near or a[ts].min() >= AO_DARK or np.median(a[near]) - a[ts].min() < AO_GAP:
            continue
        vs = np.unique(f[ts])
        best, spare, why = None, None, []
        for j_ in sorted({isl[u] for u in near}, key=lambda j_: -np.isin(isl[near], [j_]).sum()):
            tj = np.nonzero(isl == j_)[0]
            mine = np.unique(f[tj])
            if len(tj) <= len(ts) and not loose:
                why.append("%d: smaller" % len(tj))
                continue                       # (onto a larger piece, not another stray)
            close = mine[np.linalg.norm(m.p[mine][:, None] - m.p[vs][None], axis=2).min(1) < NEAR_FIT]
            if len(close) < 3:
                why.append("%d: %d near" % (len(tj), len(close)))
                continue
            new, nt = uv.copy(), tan.copy()
            ms = set(mine.tolist())
            for v in vs:
                c = [u for u in groups[rep[v]] if u != v and u in ms]
                if c:
                    new[v], nt[v] = uv[c[0]], tan[c[0]]
                else:                                       # (the UV of the nearest point on that island's surface)
                    b, k = min(((b_, k_) for k_ in f[tj] for b_ in [_bary(m.p[v], m.p[k_])]),
                               key=lambda bk: np.linalg.norm(bk[0] @ m.p[bk[1]] - m.p[v]))
                    new[v], nt[v] = b @ uv[k], tan[k[np.argmax(b)]]
            want = np.sign(np.median(_uvsign(uv, f[tj])))
            d1 = _uvsign(new, f[ts])
            if loose and np.all(np.sign(d1) == -want):
                nt[vs, 3] *= -1
                want = -want
            a1 = tri_ao(ao, new, f[ts])
            if a1.min() >= AO_DARK and np.all(np.sign(d1) == want) and np.all(np.abs(d1) > 1e-9):
                best = (new, nt, a1)
                break
            if (a1.min() >= AO_DARK or a1.min() - a[ts].min() >= AO_GAP / 2) and a1.min() > a[ts].min() and (spare is None or a1.min() > spare[2].min()):
                spare = (new, nt, a1)      # (lighter, if squashed, mirrored or near a gutter: the stray is cm across, the black is worse)
            why.append("%d: winding %s/%s, AO %s" % (len(tj), np.sign(d1).astype(int).tolist(), int(want), a1.round(2).tolist()))
        best = best or spare
        if best:
            uv[vs], tan[vs] = best[0][vs], best[1][vs]
            out.append((ts.tolist(), a[ts].round(2).tolist(), best[2].round(2).tolist(), []))
        else:
            out.append((ts.tolist(), a[ts].round(2).tolist(), None, why))
    return out


def _bary(q, abc):
    """barycentrics of the point of triangle abc nearest q (clamped onto the triangle)"""
    a, b, c = abc
    e0, e1, d = b - a, c - a, q - a
    m = np.array([[e0 @ e0, e0 @ e1], [e0 @ e1, e1 @ e1]])
    try:
        u, v = np.linalg.solve(m, [d @ e0, d @ e1])
    except np.linalg.LinAlgError:
        return np.array([1.0, 0.0, 0.0])
    u, v = max(u, 0.0), max(v, 0.0)
    if u + v > 1.0:
        u, v = u / (u + v), v / (u + v)
    return np.array([1.0 - u - v, u, v])


def square_tangents(m, tan, vs):
    for v in vs:
        t = tan[v, :3] - m.nrm[v] * np.dot(tan[v, :3], m.nrm[v])
        if np.linalg.norm(t) < 1e-6:                    # (the tangent lay along the new normal: any square one)
            t = np.cross(m.nrm[v], [0.0, 1.0, 0.0] if abs(m.nrm[v][1]) < 0.9 else [1.0, 0.0, 0.0])
        tan[v, :3] = t / np.linalg.norm(t)


def skin_n(m, mats, w=None, jn=None):
    w = m.w if w is None else w
    jn = m.jn if jn is None else jn
    out = np.zeros((len(m.p), 3))
    for k in range(4):
        out += w[:, k:k + 1] * np.einsum('nij,nj->ni', mats[jn[:, k]][:, :3, :3], m.nrm)
    return out


def flips(m, mats, w=None, jn=None):
    """the triangles whose posed winding faces against their corners' skinned normals"""
    P = sf.skin(m, mats, w, jn)
    N = skin_n(m, mats, w, jn)
    return np.einsum('ij,ij->i', face_normals(P, m.f), N[m.f].sum(1)) < 0


def count(m, allmats, names, w=None, jn=None):
    """{clip: most triangles flipped in one of its poses}, per triangle the poses it flips in, the total over every pose"""
    per, hot = {}, np.zeros(len(m.f), int)
    for n, mats in zip(names, allmats):
        fl = flips(m, mats, w, jn)
        per[n] = max(per.get(n, 0), int(fl.sum()))
        hot += fl
    return per, hot, int(hot.sum())


def smoothed(m, nj, seeds, radius, iters, keep=()):
    """the weights with those round the seed vertices (within `radius` at rest, fading out) smoothed toward their neighbours'
    means over the cloth, `iters` rounds; twins at one place keep one set; the places of `keep` keep theirs"""
    rep, groups = places(m)
    nr = len(groups)
    nb = [set() for _ in range(nr)]
    for f in m.f:
        a, b, c = rep[f]
        nb[a].update((b, c)); nb[b].update((a, c)); nb[c].update((a, b))
    D = np.zeros((nr, nj))
    for r, vs in enumerate(groups):
        D[r] = sm._dense(m, np.array(vs), nj).mean(0)
    pr = np.array([m.p[vs[0]] for vs in groups])
    sp = m.p[seeds]
    dist = np.array([np.linalg.norm(sp - q, axis=1).min() for q in pr])
    u = np.clip(1 - dist / radius, 0, 1)
    fade = u * u * (3 - 2 * u)
    fade[rep[np.asarray(keep, dtype=int)]] = 0.0
    reg = np.nonzero(fade > 1e-3)[0]
    for _ in range(iters):
        mean = np.array([D[list(nb[r])].mean(0) if nb[r] else D[r] for r in reg])
        D[reg] += RATE * fade[reg, None] * (mean - D[reg])
    jn, w = m.jn.copy(), m.w.copy()
    rj, rw = sm._top4(D[reg])
    for k, r in enumerate(reg):
        for v in groups[r]:
            jn[v], w[v] = rj[k], rw[k]
    return jn, w, sum(len(groups[r]) for r in reg)


def equalize(m, nj, tris, keep, beta, passes):
    """the corners of each triangle in `tris` taken toward their mean weights by `beta`, `passes` times (a triangle whose corners
    ride one blend moves as one piece and cannot turn over); the places of `keep` keep theirs. Returns (joints, weights, vertices)"""
    rep, groups = places(m)
    D = np.zeros((len(groups), nj))
    for r, vs in enumerate(groups):
        D[r] = sm._dense(m, np.array(vs), nj).mean(0)
    fixed = np.zeros(len(groups), bool)
    fixed[rep[np.asarray(keep, dtype=int)]] = True
    touched = set()
    for _ in range(passes):
        for t in tris:
            rs = np.unique(rep[m.f[t]])
            tgt = D[rs].mean(0)
            for r in rs[~fixed[rs]]:
                D[r] += beta * (tgt - D[r])
                touched.add(int(r))
    jn, w = m.jn.copy(), m.w.copy()
    tr = sorted(touched)
    if tr:
        rj, rw = sm._top4(D[tr])
        for k, r in enumerate(tr):
            jn[groups[r]], w[groups[r]] = rj[k], rw[k]
    return jn, w, sum(len(groups[r]) for r in tr)


def _write(j, binb, m, arrays):
    for attr, (arr, fmt) in arrays.items():
        off, ln = sf._span(j, m.at[attr])
        raw = struct.pack('<%d%s' % (arr.size, fmt), *(arr.astype(np.float32 if fmt == 'f' else np.uint8).ravel().tolist()))
        assert len(raw) == ln, attr
        binb[off:off + ln] = raw
    j['meshes'][m.mi].setdefault('extras', {})['foldfix'] = 1


def main():
    o = _args()
    j, b = glb_splice.parse(open(o["glb"], 'rb').read())
    skel = sf.Skeleton(j, b)
    assert np.allclose(skel.mats(), np.eye(4), atol=1e-4), "the glb's rest is not its bind pose"
    nj = len(skel.joints)
    todo = [n for n in MESHES if o["force"] or not j['meshes'][sf.Mesh(j, b, n).mi].get('extras', {}).get('foldfix')]
    if not todo:
        print("FOLDFIX: nothing to do")
        return
    ps = poses(skel)
    names = [n for n, _t, _trs in ps]
    allmats = [skel.mats(trs) for _n, _t, trs in ps]
    print("FOLDFIX: %d poses" % len(ps))
    binb = bytearray(b)
    meshes = {n: sf.Mesh(j, b, n) for n in MESHES}
    man, hood, coat = meshes["G_Mantle"], meshes["G_Hood"], sf.Mesh(j, b, "G_Coat")
    head = [sf.Mesh(j, b, n) for n in ("G_BodyHead", "G_Hair")]
    gate = [p for p in sm.poses(skel) if p[0].startswith(sm.GATE) and not p[0].endswith("+look")]
    chk = sm.Check(man, hood, coat, head, sf.OK_MM / 1000)
    before_chk = chk.run(skel, gate, man, hood, coat)

    def worse(res):
        return [(k, [round(x, 1) for x in before_chk[k]], [round(x, 1) for x in res[k]]) for k in before_chk
                if res[k][0] > before_chk[k][0] + sm.SLACK or res[k][1] > before_chk[k][1] + sm.SLACK or res[k][3] > before_chk[k][3] + sm.MORE_OUT
                or res[k][5] > before_chk[k][5] + sm.MORE_OUT or res[k][6] > before_chk[k][6]]

    ao = _ao_sampler()
    report, write = {}, {}
    for name in todo:
        m = meshes[name]
        tan = sf._acc(j, b, m.at['TANGENT'])
        nrm0 = m.nrm.copy()
        per0, hot0, tot0 = count(m, allmats, names)
        vs = fix_normals(m)
        uv = sf._acc(j, b, m.at['TEXCOORD_0'])
        uv0 = uv.copy()
        strays = fix_strays(m, uv, tan, ao)
        moved_uv = np.nonzero(np.abs(uv - uv0).max(1) > 0)[0]
        square_tangents(m, tan, np.union1d(vs, moved_uv))
        for ts, a0_, a1_, why in strays:
            print("FOLDFIX %s: UV island of triangles %s at %s sampled the atlas's black (AO %s): %s" % (
                name, ts, m.p[m.f[ts]].mean((0, 1)).round(3).tolist(), a0_, "laid on its neighbour's island (AO %s)" % a1_ if a1_ else "LEFT %s" % why))
        turned = float(np.degrees(np.arccos(np.clip(np.einsum('ij,ij->i', nrm0[vs], m.nrm[vs]), -1, 1))).max()) if len(vs) else 0.0
        print("FOLDFIX %s: %d vertices' normals faced against their faces (turned by up to %.0f deg): %s" % (name, len(vs), turned, vs.tolist()))
        per1, hot1, tot1 = count(m, allmats, names)
        cands = [(tot1, "normals only", m.jn, m.w, 0)]       # (estimated flips over every pose, what, joints, weights, vertices)
        if hot1.any():
            seeds = np.unique(m.f[hot1 > 0])
            # (the hood's hem seated on the mantle and the two sides of the mantle's front slit, seamfix.py's, keep their weights)
            # and the mantle's yoke over EQ_TOP (the coat under it and the hood's hem on it ride its weights there)
            keep = chk.hh if name == "G_Hood" else np.union1d(np.unique(chk.pr), np.nonzero(m.p[:, 1] >= EQ_TOP)[0])
            sub_m, sub_n = allmats[::3], names[::3]
            for r in RADII:
                for it in ITERS:
                    jn, w, nv = smoothed(m, nj, seeds, r, it, keep)
                    tot = count(m, sub_m, sub_n, w, jn)[2]
                    print("FOLDFIX %s   weights smoothed over %.2f m, %d rounds (%d vertices): %d flipped triangles over a third of the poses" % (name, r, it, nv, tot))
                    cands.append((tot * 3, "smoothed over %.2f m x %d" % (r, it), jn, w, nv))
            # then each triangle that still turns over (on the best smoothing, and on the weights as they were) moved as one
            # piece: its corners toward their mean (the kept places as above)
            top = min(cands[1:], key=lambda c: c[0])
            for what, bj, bw in (("", m.jn, m.w), (top[1] + ", then ", top[2], top[3])):
                j0, w0_ = m.jn, m.w
                m.jn, m.w = bj, bw
                _p, hot, _t = count(m, sub_m, sub_n)
                tris = [t for t in np.argsort(-hot)[:int((hot > 0).sum())] if name == "G_Hood" or m.p[m.f[t]].max(0)[1] < EQ_TOP]
                for beta, passes in EQ:
                    jn, w, nv = equalize(m, nj, tris, keep, beta, passes)
                    tot = count(m, sub_m, sub_n, w, jn)[2]
                    print("FOLDFIX %s   %s%d turning triangles' corners %.1f toward their mean x %d (%d vertices): %d flipped triangles over a third of the poses" % (
                        name, what, len(tris), beta, passes, nv, tot))
                    cands.append((tot * 3, "%scorners %.1f to their mean x %d" % (what, beta, passes), jn, w, nv))
                m.jn, m.w = j0, w0_
        # (the fewest flips whose seams, hem and coat seamfix.py's check passes; the normals' pass alone always does)
        jn0, w0 = m.jn, m.w
        best = cands[0]
        for c in sorted(cands[1:], key=lambda c: c[0]):
            if c[0] >= cands[0][0]:
                break
            m.jn, m.w = c[2], c[3]
            bad = worse(chk.run(skel, gate, man, hood, coat))
            print("FOLDFIX %s   %s: seamfix's check %s" % (name, c[1], "passes" if not bad else "fails %s" % bad[:3]))
            if not bad:
                best = c
                break
            m.jn, m.w = jn0, w0
        per2, hot2, tot2 = count(m, allmats, names)
        report[name] = (per0, per2)
        print("FOLDFIX %s: flipped triangles over every pose %d (normals as they were) -> %d (normals) -> %d (weights: %s, %d vertices); triangles that flip in some pose %d -> %d" % (
            name, tot0, tot1, tot2, best[1], best[4], int((hot0 > 0).sum()), int((hot2 > 0).sum())))
        for t in np.argsort(-hot2)[:int((hot2 > 0).sum())][:40]:
            jw = sorted(zip(m.w[m.f[t][0]], [skel.nodes[skel.joints[q]].get('name') for q in m.jn[m.f[t][0]]]), reverse=True)
            print("FOLDFIX %s   still flips: tri %d in %d poses at %s (rest, glTF axes), its first corner's joints %s" % (
                name, t, hot2[t], m.p[m.f[t]].mean(0).round(3).tolist(), [(n_, round(float(w_), 2)) for w_, n_ in jw if w_ > 0.02]))
        write[name] = {'NORMAL': (m.nrm, 'f'), 'TANGENT': (tan, 'f'), 'WEIGHTS_0': (m.w, 'f'), 'JOINTS_0': (m.jn, 'B'), 'TEXCOORD_0': (uv, 'f')}
    after_chk = chk.run(skel, gate, man, hood, coat)
    fails = []
    for k in before_chk:
        b_, a_ = before_chk[k], after_chk[k]
        if k.startswith(sm.GATE) and not k.endswith("+look") and (
                a_[0] > b_[0] + sm.SLACK or a_[1] > b_[1] + sm.SLACK or a_[3] > b_[3] + sm.MORE_OUT or a_[5] > b_[5] + sm.MORE_OUT or a_[6] > b_[6]):
            fails.append((k, [round(x, 1) for x in b_], [round(x, 1) for x in a_]))
    sm._print("", before_chk, after_chk)
    clips = sorted(set(k.split("+")[0] for k in names))
    print("FOLDFIX %-22s %s" % ("clip: most flipped in a pose", "  ".join("%-34s" % (n + " (as authored | head turned)") for n in todo)))
    for c in clips:
        cells = []
        for name in todo:
            p0, p2 = report[name]
            cell = []
            for turned_ in (False, True):
                ks = [k for k in p0 if k.split("+")[0] == c and ("+" in k) == turned_]
                cell.append("%3d -> %3d" % (max([p0[k] for k in ks] or [0]), max([p2[k] for k in ks] or [0])))
            cells.append("%-34s" % " | ".join(cell))
        print("FOLDFIX %-22s %s" % (c, "  ".join(cells)))
    for f_ in fails:
        print("FOLDFIX worse:", f_)
    if fails and not o["force"]:
        raise SystemExit("FOLDFIX: %d gate clip checks got worse; nothing written" % len(fails))
    if o["dry"]:
        print("FOLDFIX: dry run, nothing written")
        return
    for name in todo:
        _write(j, binb, meshes[name], write[name])
    glb = glb_splice.build(j, bytes(binb))
    dst = o["out"] or o["glb"]
    if dst == o["glb"]:
        glb_splice.write_safe(dst, glb)
    else:
        with open(dst, "wb") as fh:
            fh.write(glb)
    print("FOLDFIX wrote", dst, len(glb) // 1024, "KB;", todo)


if __name__ == "__main__":
    main()
