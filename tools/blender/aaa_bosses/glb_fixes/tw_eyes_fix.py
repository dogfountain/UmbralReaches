"""Thornwarden F-09: the eye spheres (G_Gear components of 252 triangles at x +-0.083, y 1.585, z 0.93) sit on the head's narrow tube (half width 0.081 there): half of each ball
stood outside the skull (a bug-eye, the far one outside the silhouette).  Each is pressed in to a flat lens whose outer face is 2 mm proud of the skull.  usage: tw_eyes_fix.py in out"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, geo, numpy as np
g = E.Glb(sys.argv[1]); a = g.read("G_Gear"); P = a["POSITION"].astype(float); I = a["INDICES"]
lab = geo.components(P, I)
for k in np.unique(lab):
    t = np.nonzero(lab == k)[0]; X = P[I[t]].reshape(-1, 3)
    if len(t) == 252 and abs(abs(X.mean(0)[0]) - 0.083) < 0.003 and abs(X.mean(0)[1] - 1.585) < 0.005:
        vs = np.unique(I[t]); s = np.sign(X.mean(0)[0])
        P[vs, 0] = s * (0.070 + (np.abs(P[vs, 0]) - 0.083) * 0.6); print("eye comp", k, "moved", len(vs), "verts, x now", P[vs, 0].min().round(3), P[vs, 0].max().round(3))
a["POSITION"] = P.astype(np.float32)
# normals flattened the same way are left (a lens lit from the side stays round)
g.write("G_Gear", a); g.save(sys.argv[2])
