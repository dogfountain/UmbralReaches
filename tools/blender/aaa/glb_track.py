"""Bone paths of an exported glb's clips, read from the file itself (what Godot plays): per bone the world position each
frame (30 fps), its peak speed and acceleration, and the loop seam (last sampled frame against the first, then the jump
from the clip's end back to its start). Run with Blender's own python (numpy):
    python3 glb_track.py file.glb clip [bone ...]"""
import json, struct, sys
import numpy as np

data = open(sys.argv[1], "rb").read()
jl = struct.unpack_from("<I", data, 12)[0]
js = json.loads(data[20:20 + jl])
bin0 = 20 + jl + 8
CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def acc(i):
    a = js["accessors"][i]
    bv = js["bufferViews"][a["bufferView"]]
    n = NC[a["type"]]
    arr = np.frombuffer(data, CT[a["componentType"]], a["count"] * n, bin0 + bv.get("byteOffset", 0) + a.get("byteOffset", 0))
    return arr.astype(np.float64).reshape(-1, n) if n > 1 else arr.astype(np.float64)


def qmat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


nodes = js["nodes"]
parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
names = {n.get("name"): i for i, n in enumerate(nodes)}
anim = next(a for a in js["animations"] if a["name"] == sys.argv[2])
chans = []
for ch in anim["channels"]:
    s = anim["samplers"][ch["sampler"]]
    chans.append((ch["target"]["node"], ch["target"]["path"], acc(s["input"]), acc(s["output"]), s.get("interpolation", "LINEAR")))
tmax = max(c[2].max() for c in chans)


def trs_at(t):
    trs = {i: [np.array(n.get("translation", [0, 0, 0]), float), np.array(n.get("rotation", [0, 0, 0, 1]), float),
               np.array(n.get("scale", [1, 1, 1]), float)] for i, n in enumerate(nodes)}
    for node, path, ts, vs, interp in chans:
        if interp == "CUBICSPLINE":
            vs = vs[1::3]
        if len(ts) == 1 or t <= ts[0]:
            v = vs[0]
        elif t >= ts[-1]:
            v = vs[-1]
        else:
            k = int(np.searchsorted(ts, t) - 1)
            f = (t - ts[k]) / (ts[k + 1] - ts[k])
            a, b = vs[k], vs[k + 1]
            if path == "rotation" and np.dot(a, b) < 0:
                b = -b
            v = a * (1 - f) + b * f if interp != "STEP" else a
        if path == "rotation":
            v = v / np.linalg.norm(v)
        trs[node][{"translation": 0, "rotation": 1, "scale": 2}[path]] = v
    return trs


def world(trs, i, W):
    if i in W:
        return W[i]
    t, r, s = trs[i]
    M = np.eye(4)
    M[:3, :3] = qmat(r) * s
    M[:3, 3] = t
    W[i] = world(trs, parent[i], W) @ M if i in parent else M
    return W[i]


bones = sys.argv[3:] or ["Hips", "LeftFoot", "RightFoot", "LeftHand", "RightHand", "Head"]
n = int(round(tmax * 30))
P = {b: [] for b in bones}
for f in range(n + 1):
    trs = trs_at(min(f / 30.0, tmax))
    W = {}
    for b in bones:
        P[b].append(world(trs, names[b], W)[:3, 3].copy())
print("%s: %.3f s, %d frames" % (sys.argv[2], tmax, n + 1))
for b in bones:
    p = np.array(P[b])
    v = np.diff(p, axis=0) * 30
    a = np.diff(v, axis=0) * 30
    sp = np.linalg.norm(v, axis=1)
    am = np.linalg.norm(a, axis=1)
    seam = np.linalg.norm(p[-1] - p[0])
    print("  %-10s vmax %.2f m/s at %.2fs  amax %.1f at %.2fs  end-start %.4f  last step %.4f  first step %.4f"
          % (b, sp.max(), sp.argmax() / 30, am.max(), (am.argmax() + 1) / 30, seam, np.linalg.norm(p[-1] - p[-2]),
             np.linalg.norm(p[1] - p[0])))
