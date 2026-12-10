"""Small numpy geometry helpers for the boss glb edits."""
import numpy as np
def components(P, I, tol=1e-4):
    """tri -> component id, vertices welded by position (a seam does not split a part)."""
    key = np.round(P / tol).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel()
    w = inv[I]; nv = inv.max() + 1
    par = np.arange(nv)
    def find(x):
        while par[x] != x:
            par[x] = par[par[x]]; x = par[x]
        return x
    for a, b, c in w:
        for u, v in ((a, b), (b, c)):
            ru, rv = find(u), find(v)
            if ru != rv: par[ru] = rv
    root = np.array([find(i) for i in range(nv)])
    r = root[w[:, 0]]
    _, lab = np.unique(r, return_inverse=True)
    return lab.ravel()
def dom_joint(a, names):
    J, W = a["JOINTS_0"], a["WEIGHTS_0"]
    return np.array(names)[J[np.arange(len(J)), W.argmax(1)]]
def joint_names(g, mesh_name):
    node = next(n for n in g.js["nodes"] if "mesh" in n and n["name"] == mesh_name)
    return [g.js["nodes"][j]["name"] for j in g.js["skins"][node["skin"]]["joints"]]
def drop_tris(a, keep):
    """Remove triangles (keep: bool per tri) and any vertex nothing uses; returns a new attribute dict."""
    I = a["INDICES"][keep]
    used = np.unique(I); remap = np.full(len(a["POSITION"]), -1, np.int64); remap[used] = np.arange(len(used))
    out = {}
    for k, v in a.items():
        out[k] = remap[I] if k == "INDICES" else v[used]
    return out

def boundary_loops(P, I, tol=1e-4):
    """Boundary edges of the welded mesh chained into loops. Returns (loops, inv): loops = list of arrays of welded ids, inv = vertex -> welded id."""
    key = np.round(P / tol).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel()
    w = inv[I]
    e = np.concatenate([w[:, [0, 1]], w[:, [1, 2]], w[:, [2, 0]]])
    es = np.sort(e, axis=1)
    u, idx, cnt = np.unique(es, axis=0, return_index=True, return_counts=True)
    b = e[idx[cnt == 1]]                 # directed as in the one triangle that has it
    nxt = {}
    multi = 0
    for a_, c_ in b:
        if a_ in nxt: multi += 1
        nxt.setdefault(a_, []).append(c_)
    loops = []; seen = set()
    for s in list(nxt):
        if s in seen: continue
        loop = [s]; seen.add(s); cur = s
        while True:
            outs = [x for x in nxt.get(cur, []) if x not in seen or x == s]
            if not outs: break
            n_ = outs[0]
            if n_ == s: break
            loop.append(n_); seen.add(n_); cur = n_
        loops.append(np.array(loop))
    return loops, inv, multi
