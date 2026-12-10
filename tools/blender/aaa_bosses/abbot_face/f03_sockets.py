"""F-03/F-04 (round 3b): the Abbot's orbits cleaned and the maw closed.  Every layer inside each orbit (the eye dome, the ember ball, the pit floor: triangles in the
ellipse 22 x 16 mm round the eye, z < 0.122) is deleted and a clean dark bowl set behind the skin's rim: a matte dark chip all over, one small ember cap in
its bottom (the hot texel of the old ember).  The old nose/mouth pouch (the 208-triangle component) is deleted and a dark bowl set behind the window.
usage: f03_sockets.py in.glb out.glb"""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbedit as E, geo, texio, numpy as np
R = "/Users/luke/Developer/UmbralReaches/art/models/bosses/"
g = E.Glb(sys.argv[1]); a = g.read("G_Body"); P = a["POSITION"].astype(np.float64); I = a["INDICES"]; uv = a["TEXCOORD_0"].astype(np.float64)
alb = texio.load(R + "bone_abbot/bone_abbot_body_albedo.jpg").astype(float); emi = texio.load(R + "bone_abbot/bone_abbot_body_emit.jpg").astype(float); orm = texio.load(R + "bone_abbot/bone_abbot_body_orm.jpg").astype(float)
S = alb.shape[0]
def at(img, u): return img[np.clip((u[..., 1] * S).astype(int), 0, S - 1), np.clip((u[..., 0] * S).astype(int), 0, S - 1)]
cen = P[I].mean(1); cu = uv[I].mean(1)
em = at(emi, cu).sum(1); al = at(alb, cu).sum(1); ao = at(orm, cu)[:, 0]
head = (cen[:, 1] > 1.55) & (cen[:, 2] > 0.0)
# the ember texel: the hottest triangle in the orbits; the dark chip: a head triangle with albedo ~0, emit 0, AO ~0
ember = int(np.argmax(np.where(head, em, -1))); dark = int(np.argmin(np.where(head & (em < 3) & (ao < 6), al, 1e9)))
print("ember tri", ember, "emit", em[ember], "alb", at(alb, cu[ember]), "| dark tri", dark, "alb", at(alb, cu[dark]), "orm", at(orm, cu[dark]))
uv_ember = cu[ember].copy(); uv_dark = cu[dark].copy()
drop = np.zeros(len(I), bool)
eyes = []
for s in (1, -1):
    ec = np.array([s * 0.0282, 1.6729, 0.1160]); eyes.append(ec)
    inside = ((cen[:, 0] - ec[0]) / 0.022) ** 2 + ((cen[:, 1] - ec[1]) / 0.016) ** 2 < 1.0
    drop |= inside & (cen[:, 2] < 0.122) & (cen[:, 2] > 0.03)
old_t = np.arange(len(I)) < 12868          # the kept old triangles come first (ab_patch_merge); in the window only the pouch is old
pouch = np.nonzero(old_t & (np.abs(cen[:, 0]) < 0.04) & (cen[:, 1] > 1.575) & (cen[:, 1] < 1.642) & (cen[:, 2] > 0.03))[0]
print("orbit tris deleted", drop.sum(), "pouch tris", len(pouch))
drop[pouch] = True
# nearest head vertex for skin weights/tangent
hv = np.nonzero((P[:, 1] > 1.55) & (P[:, 2] > 0.0))[0]
def bowl(c, rx, ry, depth, nt=6, na=20, cap=0.0):
    """Ellipsoidal cup open to +z: rim at z = c[2] (t = pi/2), bottom at c[2] - depth. Returns P, N, UV, tris (CCW seen from +z)."""
    Pv, Nv, UVv, T = [], [], [], []
    for i in range(nt + 1):
        t = (np.pi / 2) * i / nt
        for j in range(na):
            ang = 2 * np.pi * j / na
            p = c + np.array([rx * np.sin(t) * np.cos(ang), ry * np.sin(t) * np.sin(ang), -depth * np.cos(t)])
            n = np.array([-np.sin(t) * np.cos(ang) / rx, -np.sin(t) * np.sin(ang) / ry, np.cos(t) / depth]); n /= np.linalg.norm(n)
            Pv.append(p); Nv.append(n); UVv.append(uv_ember if t <= cap else uv_dark)
    Pv = np.array(Pv); idx = lambda i, j: i * na + (j % na)
    for i in range(nt):
        for j in range(na):
            a_, b_, c_, d_ = idx(i, j), idx(i, j + 1), idx(i + 1, j), idx(i + 1, j + 1)
            if i == 0: T.append((a_, c_, d_))
            else: T += [(a_, c_, d_), (a_, d_, b_)]
    T = np.array(T)
    # orient: face normal should match the cup's inward normal
    fn = np.cross(Pv[T[:, 1]] - Pv[T[:, 0]], Pv[T[:, 2]] - Pv[T[:, 0]]); fa = np.array(Nv)[T].mean(1)
    flip = (fn * fa).sum(1) < 0; T[flip] = T[flip][:, [0, 2, 1]]
    return Pv, np.array(Nv), np.array(UVv), T
parts = []
for ec in eyes:
    # two meshes: the dark bowl (UV all dark) and the ember cap (UV ember): the cap = rings with t <= 0.45 of the same bowl
    Pv, Nv, UVv, T = bowl(ec + np.array([0, 0, 0.0055]), 0.0235, 0.0175, 0.017, nt=8, na=20, cap=0.0)
    # ember cap: vertices of rings 0..2 take the ember UV, a hard edge (rings are 12 deg apart in t, na=20)
    k = 3 * 20 if False else 20 * 3
    UVv[:k] = uv_ember
    parts.append((Pv, Nv, UVv, T))
# the maw: a dark cup behind the nose/mouth window (x +-0.037, y 1.587-1.639): centre (0, 1.613), rim behind the skin
Pm = bowl(np.array([0.0, 1.613, 0.112]), 0.046, 0.034, 0.045, nt=6, na=24)
parts.append(Pm)
base = len(P); new = {k: [] for k in a if k != "INDICES"}; tris = []
for Pv, Nv, UVv, T in parts:
    near = hv[np.argmin(((P[hv][None] - Pv.mean(0)[None, None]) ** 2).sum(2)[0])]
    for k in new:
        if k == "POSITION": new[k].append(Pv)
        elif k == "NORMAL": new[k].append(Nv)
        elif k == "TEXCOORD_0": new[k].append(UVv)
        else: new[k].append(np.repeat(a[k][near][None], len(Pv), 0))
    tris.append(T + base); base += len(Pv)
out = {k: np.vstack([a[k]] + [x.astype(a[k].dtype) for x in new[k]]) for k in new}
out["INDICES"] = np.vstack([I[~drop]] + tris)
out = geo.drop_tris(out, np.ones(len(out["INDICES"]), bool))
print("G_Body tris", len(I), "->", len(out["INDICES"]))
g.write("G_Body", out); g.save(sys.argv[2])
