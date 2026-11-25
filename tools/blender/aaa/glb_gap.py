"""Exposed body under a robe, from an exported boss glb, in the rest pose and posed through each clip: body vertices
between z0 and z1 (rest heights) whose outward normal ray meets no gear triangle within `reach` and that are NOT exposed
in the rest pose (rest exposure is hands/feet by design) = flesh poking through or a slit opening in motion.
usage: python3 glbgap.py file.glb z0 z1 reach [clip ...]"""
import json, struct, sys
import numpy as np

path = sys.argv[1]
z0, z1, reach = (float(a) for a in sys.argv[2:5])
want = sys.argv[5:]
data = open(path, "rb").read()
jl = struct.unpack_from("<I", data, 12)[0]
js = json.loads(data[20:20 + jl])
bin0 = 20 + jl + 8
CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def acc(i):
    a = js["accessors"][i]
    bv = js["bufferViews"][a["bufferView"]]
    off = bin0 + bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    n = NC[a["type"]]
    arr = np.frombuffer(data, CT[a["componentType"]], a["count"] * n, off).astype(np.float64)
    if a.get("normalized") and a["componentType"] == 5121:
        arr = arr / 255.0
    if a.get("normalized") and a["componentType"] == 5123:
        arr = arr / 65535.0
    return arr.reshape(-1, n) if n > 1 else arr


def mesh(name):
    for m in js["meshes"]:
        if m["name"] == name or m["name"].startswith(name + "."):
            out = {k: [] for k in ("P", "N", "J", "W", "I")}
            base = 0
            for pr in m["primitives"]:
                at = pr["attributes"]
                p = acc(at["POSITION"])
                out["P"].append(p)
                out["N"].append(acc(at["NORMAL"]))
                out["J"].append(acc(at["JOINTS_0"]).astype(int))
                out["W"].append(acc(at["WEIGHTS_0"]))
                out["I"].append(acc(pr["indices"]).astype(np.int64) + base)
                base += len(p)
            r = {k: np.vstack(v) for k, v in out.items() if k != "I"}
            r["I"] = np.concatenate(out["I"]).reshape(-1, 3)
            return r
    raise SystemExit("no mesh %s" % name)


def qmat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


nodes = js["nodes"]
parent = {}
for i, n in enumerate(nodes):
    for c in n.get("children", []):
        parent[c] = i
skin = js["skins"][0]
joints = skin["joints"]
ibm = acc(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)


def pose_mats(trs):
    W = {}

    def world(i):
        if i in W:
            return W[i]
        t, r, s = trs[i]
        M = np.eye(4)
        M[:3, :3] = qmat(r) * np.array(s)
        M[:3, 3] = t
        W[i] = (world(parent[i]) @ M) if i in parent else M
        return W[i]
    return np.array([world(j) @ ibm[k] for k, j in enumerate(joints)])


def rest_trs():
    return {i: (n.get("translation", [0, 0, 0]), n.get("rotation", [0, 0, 0, 1]), n.get("scale", [1, 1, 1]))
            for i, n in enumerate(nodes)}


def clip_trs(anim, t):
    trs = {i: list(v) for i, v in rest_trs().items()}
    for ch in anim["channels"]:
        smp = anim["samplers"][ch["sampler"]]
        ts, vs = acc(smp["input"]), acc(smp["output"])
        k = int(np.clip(np.searchsorted(ts, t) - 1, 0, len(ts) - 2)) if len(ts) > 1 else 0
        f = 0.0 if len(ts) < 2 else float(np.clip((t - ts[k]) / max(ts[k + 1] - ts[k], 1e-9), 0, 1))
        v = vs[k] if len(ts) < 2 else vs[k] * (1 - f) + vs[k + 1] * f
        if ch["target"]["path"] == "rotation":
            v = v / np.linalg.norm(v)
        idx = {"translation": 0, "rotation": 1, "scale": 2}[ch["target"]["path"]]
        trs[ch["target"]["node"]][idx] = v
    return trs


def skinned(m, mats):
    S = np.einsum("vk,vkij->vij", m["W"], mats[m["J"]])
    P = np.einsum("vij,vj->vi", S[:, :3, :3], m["P"]) + S[:, :3, 3]
    N = np.einsum("vij,vj->vi", S[:, :3, :3], m["N"])
    return P, N / np.linalg.norm(N, axis=1, keepdims=True)


def zup(a):
    return np.stack([a[:, 0], -a[:, 2], a[:, 1]], 1)


body, gear = mesh("G_Body"), mesh("G_Gear")
sel = np.where((zup(body["P"])[:, 2] > z0) & (zup(body["P"])[:, 2] < z1))[0]


def exposed(mats):
    bp, bn = skinned(body, mats)
    gp, _ = skinned(gear, mats)
    bp, bn, gp = zup(bp), zup(bn), zup(gp)
    gi = gear["I"]
    A, B, C = gp[gi[:, 0]], gp[gi[:, 1]], gp[gi[:, 2]]
    e1, e2 = B - A, C - A
    out = []
    for i in sel:
        o, d = bp[i] + bn[i] * 0.002, bn[i]
        h = np.cross(d, e2)
        a = (e1 * h).sum(1)
        ok = np.abs(a) > 1e-9
        f = np.where(ok, 1.0 / np.where(ok, a, 1), 0)
        s = o - A
        u = f * (s * h).sum(1)
        q = np.cross(s, e1)
        v = f * (q @ d)
        t = f * (e2 * q).sum(1)
        if not (ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0) & (t < reach)).any():
            out.append(i)
    return set(out), bp


rest, _ = exposed(pose_mats(rest_trs()))
print("band %d verts, rest-exposed %d" % (len(sel), len(rest)))
for an in js["animations"]:
    if want and an["name"] not in want:
        continue
    tmax = max(acc(s["input"]).max() for s in an["samplers"])
    worst, wt, wpts = -1, 0, None
    for t in np.linspace(0, tmax, 7):
        ex, bp = exposed(pose_mats(clip_trs(an, t)))
        new = sorted(ex - rest)
        if len(new) > worst:
            worst, wt, wpts = len(new), t, bp[new]
    where = ""
    if worst > 0:
        az = (np.degrees(np.arctan2(wpts[:, 0], -wpts[:, 1])) + 360) % 360
        where = "z %.2f-%.2f az median %.0f" % (wpts[:, 2].min(), wpts[:, 2].max(), np.median(az))
    print("%-12s new exposed %4d at t=%.2f  %s" % (an["name"], worst, wt, where))
