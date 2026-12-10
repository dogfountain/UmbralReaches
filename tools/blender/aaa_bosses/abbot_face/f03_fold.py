"""F-03/F-04: delete the face patch's folded-over triangles (normals facing back, at the orbits and the nose/mouth window: the goggle rings and the snarl's
inside-out shards).  usage: f03_fold.py in.glb out.glb [zmax_normal=-0.02]"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, geo, numpy as np
g = E.Glb(sys.argv[1]); a = g.read("G_Body"); P = a["POSITION"].astype(float); I = a["INDICES"]
thr = float(sys.argv[3]) if len(sys.argv) > 3 else -0.02
A, B, C = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
fn = np.cross(B - A, C - A); fn /= np.maximum(np.linalg.norm(fn, axis=1)[:, None], 1e-20)
cen = (A + B + C) / 3
zone = (cen[:, 1] > 1.575) & (cen[:, 1] < 1.745) & (np.abs(cen[:, 0]) < 0.075) & (cen[:, 2] > 0.05)
patch = np.arange(len(I)) >= 12868
bad = zone & patch & (fn[:, 2] < thr)
print("zone patch tris", (zone & patch).sum(), "folded (normal z <", thr, "):", bad.sum())
out = geo.drop_tris(a, ~bad); print("tris", len(I), "->", len(out["INDICES"]))
g.write("G_Body", out); g.save(sys.argv[2])
