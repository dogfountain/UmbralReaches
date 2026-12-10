"""Anchoress F-12: the face/neck skin is grey (129,120,117) against the hands' tan (124,98,86): the head's body-atlas texels scaled to the hands' tone (0.9 blend),
detail kept.  usage: an_face_fix.py out.jpg"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, glbread as G, uvmap, hands, texio, numpy as np
R = "/Users/luke/Developer/UmbralReaches/art/models/bosses/"
g = E.Glb(R + "vb_anchoress.glb"); alb = G.img(R + "anchoress/anchoress_body_albedo.jpg").astype(float)
def cov(pred, grow=0.0):
    a, tm, names = hands.part_tris(g, "G_Body", pred)
    ids, _ = uvmap.raster_ids(a["TEXCOORD_0"].astype(float), a["INDICES"][tm], 2048, cover=grow); return ids >= 0
face = cov(lambda n: n in ("Head", "Neck", "Jaw") or "Eye" in n, 4.0)
hand = cov(lambda n: any(k in n for k in ("Hand", "Thumb", "Index", "Middle", "Ring", "Little", "Pinky")))
others = cov(lambda n: not (n in ("Head", "Neck", "Jaw") or "Eye" in n))
m = face & ~others            # texels only the head uses (no arm/hand/robe overlap from the growth)
r = alb[hand].mean(0) / alb[face & ~hand].mean(0)
print("texels", m.sum(), "scale", r.round(3))
out = alb.copy(); out[m] = np.clip(alb[m] * (1 + 0.9 * (r - 1)), 0, 255)
print("face mean before", alb[m].mean(0).round(0), "after", out[m].mean(0).round(0))
texio.save_jpg(out.astype(np.uint8), sys.argv[1])
