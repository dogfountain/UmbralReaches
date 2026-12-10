"""Warden F-16: hands and forearms are metal 0.99 / roughness 0.28 (a chrome mirror in the summit light): roughness floored at 0.47 on their body-atlas texels.  usage: wa_gloss.py out.jpg"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, glbread as G, uvmap, hands, texio, numpy as np
R = "/Users/luke/Developer/UmbralReaches/art/models/bosses/"
g = E.Glb(R + "vb_ascended_warden.glb"); orm = G.img(R + "ascended_warden/ascended_warden_body_orm.jpg").copy()
a, tm, names = hands.part_tris(g, "G_Body", lambda n: any(k in n for k in ("Hand", "Thumb", "Index", "Middle", "Ring", "Little", "Pinky", "LowerArm")))
ids, _ = uvmap.raster_ids(a["TEXCOORD_0"].astype(float), a["INDICES"][tm], 2048, cover=2.0); m = ids >= 0
print("texels", m.sum(), "rough before p10/p50/p90", np.percentile(orm[m][:, 1], [10, 50, 90]))
orm[m, 1] = np.maximum(orm[m, 1], 120)
texio.save_jpg(orm, sys.argv[1]); print("after", np.percentile(orm[m][:, 1], [10, 50, 90]))
