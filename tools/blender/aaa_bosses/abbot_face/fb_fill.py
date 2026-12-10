"""Generic fill of unpainted (pure black albedo AND orm) texels inside UV islands, push-pull from the painted neighbours + grain from
elsewhere, then every island dilated 8 texels into the margin.  usage: fb_fill.py boss body|gear srcdir [outdir] [stats]"""
import sys, os; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, uvmap, texio, inpaint, numpy as np, time
FC = "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC"
BK = FC + "/backup/art_models_bosses/"
boss, which, src = sys.argv[1], sys.argv[2], sys.argv[3]
out = sys.argv[4] if len(sys.argv) > 4 else FC + "/cand/tree/" + boss + "/"
stats_only = len(sys.argv) > 5
os.makedirs(out, exist_ok=True)
t0 = time.time()
g = E.Glb(os.environ.get("FB_GLB", BK + "vb_%s.glb" % boss)); a = g.read("G_Body" if which == "body" else "G_Gear")
uv = a["TEXCOORD_0"].astype(np.float64); I = a["INDICES"]
stem = "%s_%s_" % (boss, which)
alb = texio.load(src + stem + "albedo.jpg"); orm = texio.load(src + stem + "orm.jpg"); emi = texio.load(src + stem + "emit.jpg")
nrm = texio.load(src + stem + "normal.png")
size = alb.shape[0]
ids, _ = uvmap.raster_ids(uv, I, size)
cov = ids >= 0
blk = (alb.max(2) < 10) & (orm.max(2) < 10) & cov
hole = inpaint.grow(blk, 2) & cov
tot = np.bincount(ids[cov], minlength=len(I)); b = np.bincount(ids[blk], minlength=len(I))
print("%s %s size %d: black covered texels %d (%.2f%% of covered), mask grown %d, tris touched %d (%.1fs)" % (
    boss, which, size, blk.sum(), 100 * blk.sum() / max(cov.sum(), 1), hole.sum(), (b > 0).sum(), time.time() - t0))
if stats_only:
    sys.exit(0)

def box(x, r):
    """(2r+1)^2 box blur, edge padded"""
    c = np.cumsum(np.pad(x, ((r + 1, r), (0, 0), (0, 0)), mode="edge"), axis=0)
    x = (c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)
    c = np.cumsum(np.pad(x, ((0, 0), (r + 1, r), (0, 0)), mode="edge"), axis=1)
    return (c[:, 2 * r + 1:] - c[:, :-2 * r - 1]) / (2 * r + 1)

def pushpull(img, valid):
    """fill ~valid texels of img (h,w,c float32) smoothly from the valid ones"""
    h, w, c = img.shape
    C = [img * valid[..., None]]; W = [valid.astype(np.float32)]
    while C[-1].shape[0] > 1:
        c_, w_ = C[-1], W[-1]; n = c_.shape[0] // 2
        C.append(c_.reshape(n, 2, n, 2, c).sum((1, 3))); W.append(w_.reshape(n, 2, n, 2).sum((1, 3)))
    res = C[-1] / max(float(W[-1].sum()), 1e-6) if W[-1].sum() > 0 else np.zeros_like(C[-1])
    for k in range(len(C) - 2, -1, -1):
        avg = C[k] / np.maximum(W[k], 1e-6)[..., None]
        up = np.repeat(np.repeat(res, 2, 0), 2, 1)
        if up.shape[0] > 8: up = box(box(up, 2), 2)
        res = np.where((W[k] > 0)[..., None], avg, up).astype(np.float32)
    return res

valid = cov & ~hole
# only the holes' surroundings matter: crop to the holes' bounding rows/cols plus margin would save time, the atlas is 4096 at most
def fill(img, grain=True, clamp_min=None):
    f = img.astype(np.float32)
    sm = pushpull(f, valid)
    res = sm.copy()
    if grain:
        low = box(np.where(valid[..., None], f, sm), 3)
        det = f - low
        okd = valid & inpaint.grow(~valid, 0)  # valid texels
        okd = ~inpaint.grow(~valid, 3) & valid   # whose 7x7 box is entirely valid
        got = np.zeros((size, size), bool); acc = np.zeros_like(f)
        for dy, dx in ((0, 61), (0, -67), (59, 0), (-71, 0), (47, 53), (-43, -57), (89, 29), (-83, 37)):
            sd = np.roll(det, (dy, dx), (0, 1)); so = np.roll(okd, (dy, dx), (0, 1))
            take = hole & so & ~got
            acc[take] = sd[take]; got |= take
        res = np.where(hole[..., None], sm + 0.8 * acc, sm)
    if clamp_min is not None: res = np.maximum(res, clamp_min)
    o = img.astype(np.float32).copy(); o[hole] = res[hole]
    return np.clip(o, 0, 255)

if hole.any():
    alb2 = fill(alb)
    orm2 = fill(orm, grain=False); orm2[hole] = np.clip(orm2[hole], 8, 255)
else:
    alb2 = alb.astype(np.float32); orm2 = orm.astype(np.float32)
emi2 = emi.astype(np.float32).copy(); emi2[hole] = 0
nrm2 = nrm.copy(); nrm2[hole] = (128, 128, 255)
DIL = int(os.environ.get('FB_DIL', 8))
for nm, im, f in (("albedo", alb2, "jpg"), ("orm", orm2, "jpg"), ("emit", emi2, "jpg"), ("normal", nrm2, "png")):
    d, _ = inpaint.dilate(np.clip(im + 0.5, 0, 255).astype(np.uint8) if im.dtype != np.uint8 else im, cov, DIL)
    p = out + stem + nm + "." + f
    (texio.save_jpg if f == "jpg" else texio.save_png)(d, p)
    print("saved", p, "%.1fs" % (time.time() - t0))
