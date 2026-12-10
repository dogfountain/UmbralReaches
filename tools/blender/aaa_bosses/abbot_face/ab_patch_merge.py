"""Abbot: the shipped glb with the old face triangles replaced by the new patch (abp.npz), tangents for it, the tally off the gear;
the body textures = shipped + the baked island texels.  usage: ab_patch_merge.py"""
import sys, os; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, geo, tang, uvmap, texio, ab_seal, numpy as np
FC = "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC"; BK = FC + "/backup/art_models_bosses/"
g = E.Glb(BK + "vb_bone_abbot.glb"); a = g.read("G_Body"); I = a["INDICES"]; nv = len(a["POSITION"])
z = np.load(FC + "/tmp/abp.npz"); Q, T, Np, uvg, src, rm = z["Q"], z["T"], z["Np"], z["uvg"], z["src_old"], z["rm"]
assert len(rm) == len(I), (len(rm), len(I))
cg = lambda X: np.stack([X[:, 0], X[:, 2], -X[:, 1]], 1)
Qg, Ng = cg(Q), cg(Np)
rv = np.unique(I[rm]); print("removed tris %d, their vertices' y range %.2f..%.2f (head ~1.5-1.9)" % (rm.sum(), a["POSITION"][rv][:, 1].min(), a["POSITION"][rv][:, 1].max()))
out = {}
for k, v in a.items():
    if k == "INDICES": out[k] = np.vstack([I[~rm], T + nv]); continue
    if k == "POSITION": add = Qg
    elif k == "NORMAL": add = Ng
    elif k == "TEXCOORD_0": add = uvg
    elif k == "TANGENT": add = np.zeros((len(Qg), 4))
    else: add = v[src]
    out[k] = np.vstack([v, add.astype(v.dtype)])
P = out["POSITION"].astype(np.float64); Ia = out["INDICES"]
# tangents for the patch from the whole joined mesh's welded normals of the patch vertices (their own N)
Tn, w = tang.tangents(P, Ia, out["TEXCOORD_0"].astype(np.float64), out["NORMAL"].astype(np.float64), True)
out["TANGENT"][nv:, :3] = Tn[nv:].astype(np.float32); out["TANGENT"][nv:, 3] = 1.0
fn = np.cross(P[T[:, 1] + nv] - P[T[:, 0] + nv], P[T[:, 2] + nv] - P[T[:, 0] + nv]); cen = P[T + nv].mean(1)
print("patch tris %d verts %d; face normal vs vertex normal dot mean %.3f, <0: %d" % (len(T), len(Q), (fn / np.maximum(np.linalg.norm(fn, axis=1), 1e-12)[:, None] * out["NORMAL"][T + nv].astype(np.float64).mean(1)).sum(1).mean(),
      ((fn * out["NORMAL"][T + nv].astype(np.float64).mean(1)).sum(1) < 0).sum()))
out, Ia = ab_seal.seal(out, Ia, nv, int((~rm).sum()))
out["INDICES"] = Ia
out = geo.drop_tris(out, np.ones(len(Ia), bool))
g.write("G_Body", out)
b = g.read("G_Gear"); names = geo.joint_names(g, "G_Gear"); dj = geo.dom_joint(b, names)
tal = np.array([n.startswith("Cloth_belt_2_") for n in dj]); kill = tal[b["INDICES"]].all(1)
print("tally tris removed:", kill.sum(), "of", len(kill)); g.write("G_Gear", geo.drop_tris(b, ~kill))
os.makedirs(FC + "/cand/tree", exist_ok=True); g.save(FC + "/cand/tree/vb_bone_abbot_pre.glb")
# textures: shipped + island texels from the bake
cdir = FC + "/tex_comp/bone_abbot/"; os.makedirs(cdir, exist_ok=True)
uv = out["TEXCOORD_0"].astype(np.float64)
Tn_ = T + nv; ids, _ = uvmap.raster_ids(uvg, T, 2048, cover=1.5); isl = ids >= 0
print("island texels", isl.sum())
for nm, ext in (("albedo", "jpg"), ("orm", "jpg"), ("emit", "jpg"), ("normal", "png")):
    old = texio.load(BK + "bone_abbot/bone_abbot_body_%s.%s" % (nm, ext)).copy(); new = texio.load(FC + "/tex/bone_abbot/bone_abbot_body_%s.%s" % (nm, ext))
    old[isl] = new[isl]
    (texio.save_jpg if ext == "jpg" else texio.save_png)(old, cdir + "bone_abbot_body_%s.%s" % (nm, ext))
