"""Warden BM9/F-15: the gold five-pronged 'comb' at the cone's edge is a foot: the toes (G_Body components RightToes 1492 / LeftToes 1320 tris and their ankle bits, y 0.2-0.25)
poke out of the robe's slit and clip into the light cone.  He hovers on a cone of light; the feet go.  usage: wa_toes_rm.py in.glb out.glb"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, geo, numpy as np
g = E.Glb(sys.argv[1]); a = g.read("G_Body"); P = a["POSITION"].astype(float); I = a["INDICES"]
lab = geo.components(P, I); kill = np.zeros(len(I), bool)
for c in np.unique(lab):
    t = np.nonzero(lab == c)[0]
    if len(t) > 3000: continue
    X = P[I[t]].reshape(-1, 3)
    if X.mean(0)[1] < 0.45: kill[t] = True; print("component", c, "tris", len(t), "cen", X.mean(0).round(2))
print("removed", kill.sum(), "of", len(I)); assert 2000 < kill.sum() < 4000
g.write("G_Body", geo.drop_tris(a, ~kill)); g.save(sys.argv[2])
