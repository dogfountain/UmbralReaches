"""F-03: the Abbot's orbit skin (every triangle within 24 mm of an eye, front) matte: ORM roughness >= 0.9, metal 0 (the hot spots on the goggle rings).
usage: f03_matte.py glb_in orm_in orm_out"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, texio, uvmap, numpy as np
g = E.Glb(sys.argv[1]); a = g.read("G_Body"); P = a["POSITION"].astype(float); I = a["INDICES"]; uv = a["TEXCOORD_0"].astype(float)
cen = P[I].mean(1); sel = np.zeros(len(I), bool)
for s in (1, -1):
    e = np.array([s * 0.029, 1.672, 0.11])
    sel |= (np.hypot(cen[:, 0] - e[0], cen[:, 1] - e[1]) < 0.026) & (cen[:, 2] > 0.06) & (cen[:, 2] < 0.16)
ids, _ = uvmap.raster_ids(uv, I[sel], 2048, cover=1.0)
m = ids >= 0
orm = texio.load(sys.argv[2]).copy()
before = orm[m].astype(float).mean(0)
orm[m, 1] = np.maximum(orm[m, 1], 232); orm[m, 2] = 0
print("orbit tris", sel.sum(), "texels", m.sum(), "orm mean before", before.round(0), "after", orm[m].astype(float).mean(0).round(0))
texio.save_jpg(orm, sys.argv[3])
