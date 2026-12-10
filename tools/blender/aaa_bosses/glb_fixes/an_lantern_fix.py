"""Anchoress F-13: the lantern's glass (G_Gear, joint Cloth_lantern_0, 12 triangles) has emission 603 (rgb sum) over its whole face: a blown-out white octagon.  Its texels' emission x0.5.
usage: an_lantern_fix.py out_emit.jpg"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, geo, glbread as G, uvmap, texio, numpy as np
R = "/Users/luke/Developer/UmbralReaches/art/models/bosses/"
g = E.Glb(R + "vb_anchoress.glb"); a = g.read("G_Gear"); I = a["INDICES"]; uv = a["TEXCOORD_0"].astype(float)
P = a["POSITION"].astype(float); lab = geo.components(P, I); dj = geo.dom_joint(a, geo.joint_names(g, "G_Gear"))[I[:, 0]]
sel = np.zeros(len(I), bool)
for c in np.unique(lab):
    t = np.nonzero(lab == c)[0]
    if len(t) == 12 and dj[t[0]] == "Cloth_lantern_0": sel[t] = True
print("lantern glass tris", sel.sum())
assert sel.sum() == 12
ids, _ = uvmap.raster_ids(uv, I[sel], 4096); m = ids >= 0
emi = G.img(R + "anchoress/anchoress_gear_emit.jpg").astype(float); print("texels", m.sum(), "emit mean", emi[m].mean(0).round(0))
emi[m] *= 0.5; texio.save_jpg(np.clip(emi, 0, 255).astype(np.uint8), sys.argv[1], q=95)
