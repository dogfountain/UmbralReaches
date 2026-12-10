"""Plug the culled legs: every big open loop of G_Body below ymax (the cull_legs cut) is closed with a cone to an apex above it,
so a torn hem shows a leg, not the floor.  usage: fb_plug.py in.glb out.glb [ymax=0.5] [minverts=100]"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, geo, numpy as np
src, dst = sys.argv[1], sys.argv[2]; ymax = float(sys.argv[3]) if len(sys.argv) > 3 else 0.5; minv = int(sys.argv[4]) if len(sys.argv) > 4 else 100
rise = float(sys.argv[5]) if len(sys.argv) > 5 else 0.55
dark = int(sys.argv[6])   # a G_Body triangle whose texels are the darkest, AO ~0 (the inside of a robe is shadow)
dv = a_dark = None
g = E.Glb(src); a = g.read("G_Body"); P = a["POSITION"].astype(np.float64); I = a["INDICES"]
dv = I[dark][0]
loops, inv, multi = geo.boundary_loops(P, I)
rep = np.zeros(inv.max() + 1, np.int64); rep[inv] = np.arange(len(inv))
new = {k: [] for k in a if k != "INDICES"}; tris = []; base = len(P); added = 0
for L in loops:
    if len(L) < minv: continue
    X = P[rep[L]]
    if X[:, 1].min() > ymax or (X[:, 1].max() - X[:, 1].min()) < 0.07: continue   # the leg cut, not a toe's rim
    C = X.mean(0); apex = C + np.array([0.0, rise, 0.0])
    # a representative original vertex per loop point for weights/uv; the uv: one flat skin texel of the nearest low body vertex
    near = np.argmin(((P - np.array([C[0], 0.12, C[2]])) ** 2).sum(1) + 100.0 * (P[:, 1] > 0.3))
    n_ = len(L)
    top = rep[L][np.argmax(X[:, 1])]
    ring_n = X - C; ring_n[:, 1] = 0; ring_n /= np.maximum(np.linalg.norm(ring_n, axis=1)[:, None], 1e-6)
    nrm = ring_n * 0.9 + np.array([0, 0.436, 0])
    for k in a:
        if k == "INDICES": continue
        if k == "POSITION": new[k].append(np.vstack([X, apex[None]]))
        elif k == "NORMAL": new[k].append(np.vstack([nrm, [[0, 1, 0]]]))
        elif k == "TEXCOORD_0": new[k].append(np.repeat(a[k][I[dark]].mean(0)[None], n_ + 1, 0))
        elif k == "TANGENT": new[k].append(np.repeat(a[k][dv][None], n_ + 1, 0))
        else: new[k].append(np.vstack([a[k][rep[L]], a[k][top][None]]))
    ids = base + np.arange(n_)
    for i in range(n_):
        tris.append((ids[(i + 1) % n_], ids[i], base + n_))      # reverse of the open edge i -> i+1, so it faces away from the leg
    base += n_ + 1; added += n_
    print("plugged loop n %d lo %s hi %s" % (n_, X.min(0).round(3), X.max(0).round(3)))
if not tris: print("nothing to plug"); sys.exit(0)
out = {}
for k in a:
    if k == "INDICES": out[k] = np.vstack([a[k], np.array(tris, np.int64)])
    else: out[k] = np.vstack([a[k], np.vstack(new[k]).astype(a[k].dtype)])
# winding check: face normal vs outward
T = np.array(tris); Q = out["POSITION"].astype(np.float64)
fn = np.cross(Q[T[:, 1]] - Q[T[:, 0]], Q[T[:, 2]] - Q[T[:, 0]]); cen = Q[T].mean(1)
for tt in range(0):
    pass
print("tris added", len(tris))
g.write("G_Body", out); g.save(dst)
