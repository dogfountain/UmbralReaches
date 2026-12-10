"""Abbot face patch: close the seam between the new patch and the old game mesh, and the holes the patch carries.
seal(out, Ia, nv, ntri_old): out = merged vertex attributes (old verts then patch verts), Ia = merged indices (old kept tris, then patch tris);
returns (out, Ia) with strip triangles added (old-side copies take the nearest patch vertex's UV so the strip samples the island) and centre fans for the holes."""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import geo, numpy as np

def _loops(P, I, tol=1e-5):
    loops, inv, multi = geo.boundary_loops(P, I, tol)
    rep = np.zeros(inv.max() + 1, np.int64); rep[inv] = np.arange(len(inv))
    return [rep[L] for L in loops]

def _zip(P, A, B):
    """Triangles (as index triples into P) bridging loop A (directed along its own tris) to loop B (directed along its tris; it runs the other way round the seam)."""
    C = B[::-1]                                                    # same direction as A in space
    best = None
    for rev in (False, True):
        c = C[::-1] if rev else C
        j0 = int(np.argmin(((P[c] - P[A[0]]) ** 2).sum(1))); c = np.roll(c, -j0)
        # total zipper length as the orientation test
        best_ = (sum(np.linalg.norm(P[c[(k * len(c)) // len(A)]] - P[A[k]]) for k in range(len(A))), c)
        if best is None or best_[0] < best[0]: best = best_
    c = best[1]; na, nc = len(A), len(c); i = j = 0; tris = []
    while i < na or j < nc:
        ai, ai1 = A[i % na], A[(i + 1) % na]; cj, cj1 = c[j % nc], c[(j + 1) % nc]
        if i >= na: adv_a = False
        elif j >= nc: adv_a = True
        else: adv_a = np.linalg.norm(P[ai1] - P[cj]) <= np.linalg.norm(P[ai] - P[cj1])
        if adv_a: tris.append((ai1, ai, cj)); i += 1
        else: tris.append((cj, cj1, ai)); j += 1
    return tris, c

def seal(out, Ia, nv, n_old):
    P = out["POSITION"].astype(np.float64); keys = [k for k in out if k != "INDICES"]
    old_t, pat_t = Ia[:n_old], Ia[n_old:]
    PL = _loops(P, pat_t); OL = _loops(P, old_t)
    OL = [L for L in OL if P[L][:, 1].mean() > 1.5]               # the face's, not the neck's
    print("seal: patch loops", [len(L) for L in PL], "old loops (head)", [len(L) for L in OL])
    add = {k: [] for k in keys}; base = len(P); tris = []; used = set(); nzip = nplug = 0
    def newv(src_idx, **over):
        nonlocal base
        for k in keys:
            add[k].append(over[k] if k in over else out[k][src_idx])
        base += 1; return base - 1
    for A in PL:
        # twin old loop: the one whose points lie nearest
        d = [(np.sqrt(((P[A][::max(1, len(A) // 40)][:, None] - P[B][None]) ** 2).sum(2).min(1)).mean(), n) for n, B in enumerate(OL) if n not in used]
        if d and min(d)[0] < 0.006:
            n = min(d)[1]; used.add(n); B = OL[n]
            ts, c = _zip(P, A, B)
            cache = {}
            def copy_of(bv):
                # old-side vertex copy: old position/normal/skin, the nearest patch outline vertex's UV and tangent (the strip samples the island)
                if bv not in cache:
                    pn = A[int(np.argmin(((P[A] - P[bv]) ** 2).sum(1)))]
                    cache[bv] = newv(bv, TEXCOORD_0=out["TEXCOORD_0"][pn], TANGENT=out["TANGENT"][pn])
                return cache[bv]
            Aset = set(int(a) for a in A)
            for t in ts: tris.append(tuple(int(v) if int(v) in Aset else copy_of(int(v)) for v in t))
            nzip += len(ts)
            print("seal: zipped patch loop %d to old loop %d: %d tris, mean gap %.2f mm" % (len(A), len(B), len(ts), 1000 * d_min(P, A, B)))
        else:
            C = P[A].mean(0); nrm = out["NORMAL"][A].astype(np.float64).mean(0); nrm /= max(np.linalg.norm(nrm), 1e-9)
            c = newv(A[0], POSITION=C, NORMAL=nrm, TEXCOORD_0=out["TEXCOORD_0"][A].astype(np.float64).mean(0), TANGENT=out["TANGENT"][A[0]])
            for i in range(len(A)): tris.append((int(A[(i + 1) % len(A)]), int(A[i]), c))
            nplug += len(A); print("seal: plugged hole loop %d (extent %s mm)" % (len(A), (np.ptp(P[A], axis=0) * 1000).round(1)))
    res = {}
    for k in keys: res[k] = np.vstack([out[k], np.array(add[k]).astype(out[k].dtype)]) if add[k] else out[k]
    return res, np.vstack([Ia, np.array(tris, Ia.dtype)]) if tris else Ia

def d_min(P, A, B): return float(np.sqrt(((P[A][:, None] - P[B][None]) ** 2).sum(2).min(1)).mean())
