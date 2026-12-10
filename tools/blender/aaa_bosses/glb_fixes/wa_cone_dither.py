"""Warden F-14: the light cone's gradient is 8-bit stepped (banding rings): luminance noise (sigma 2.2) on its texels in the gear albedo and emission breaks the steps.
usage: wa_cone_dither.py out_albedo.jpg out_emit.jpg"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, geo, glbread as G, uvmap, texio, numpy as np
R = "/Users/luke/Developer/UmbralReaches/art/models/bosses/"
g = E.Glb(R + "vb_ascended_warden.glb"); a = g.read("G_Gear"); P = a["POSITION"].astype(float); I = a["INDICES"]; uv = a["TEXCOORD_0"].astype(float)
lab = geo.components(P, I); hit = None
for c in np.unique(lab):
    t = np.nonzero(lab == c)[0]
    if len(t) == 128:
        X = P[I[t]].reshape(-1, 3)
        if X.mean(0)[1] < 0.3 and (X.max(0) - X.min(0)).max() < 0.6: hit = t
assert hit is not None
ids, _ = uvmap.raster_ids(uv, I[hit], 4096); m = ids >= 0; print("cone texels", m.sum())
rng = np.random.default_rng(7); n = rng.normal(0, 2.2, (int(m.sum()), 1))
for nm, out in (("albedo", sys.argv[1]), ("emit", sys.argv[2])):
    t = G.img(R + "ascended_warden/ascended_warden_gear_%s.jpg" % nm).astype(float)
    print(nm, "cone mean", t[m].mean(0).round(1), "std", t[m].std(0).round(1))
    t[m] = np.clip(t[m] + n, 0, 255)
    texio.save_jpg(t.astype(np.uint8), out, q=95)
