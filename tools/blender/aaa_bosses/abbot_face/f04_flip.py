"""Flip the winding of every head triangle whose face normal opposes its vertices' normals (the patch's inverted ones: a two-sided shader flips
the normal of a back-facing triangle, so they were lit from inside: the dark rings, the snarl).  usage: f04_flip.py in.glb out.glb"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, numpy as np
g = E.Glb(sys.argv[1]); a = g.read("G_Body"); P = a["POSITION"].astype(float); I = a["INDICES"].copy(); N = a["NORMAL"].astype(float)
A,B,C = P[I[:,0]],P[I[:,1]],P[I[:,2]]
fn = np.cross(B-A, C-A); fn /= np.maximum(np.linalg.norm(fn,axis=1)[:,None],1e-20)
dot = (fn*N[I].mean(1)).sum(1); cen = (A+B+C)/3
bad = (cen[:,1] > 1.5) & (dot < -0.05)
print("flipping", bad.sum(), "of head tris", (cen[:,1]>1.5).sum())
I[bad] = I[bad][:, [0, 2, 1]]
a["INDICES"] = I; g.write("G_Body", a); g.save(sys.argv[2])
