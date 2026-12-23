"""Thornwarden: the forelegs of "mend" and "thornstorm" re-solved in the installed glb (23 Dec).

Both clips fold the front leg until the wrist is level with the shoulder; the two-bone solve (../../aaa/quad_rig.py) then
took the elbow's other side, so both elbows flicked from the ground to over the shoulders in one frame and back again.
Here the elbow keeps one side of the shoulder-to-wrist line whatever way that line points, and in "mend" the folded
forearm and cannon are laid on the ground under him (they hung 0.3 m over it).

usage: python3 -I tw_forelegs_fix.py in.glb out.glb      (plain numpy; run it again on a glb rebuilt from the old clips.
It refuses to write when a joint of any clip still jumps on its own.)"""
import json
import struct
import sys

import numpy as np

FPS = 30.0
LAY = {"mend": (-0.22, -0.10), "thornstorm": (0.0, 0.0)}      # up, forward: how far the folded wrist is taken down and back
LEGS = [[s + b for b in ("FUpper", "FLower", "FCannon", "FHoof")] for s in "LR"]
X = np.array([1.0, 0.0, 0.0])                                  # his left
S_TOP, S_LOW = 0.92, 0.23                                      # the shoulder's height standing and lain down in "mend"

raw = open(sys.argv[1], "rb").read()
n = struct.unpack("<I", raw[12:16])[0]
j = json.loads(raw[20:20 + n])
b0 = 20 + n + 8
buf = bytearray(raw[b0:b0 + struct.unpack("<I", raw[20 + n:24 + n])[0]])
N = j["nodes"]
par = {c: i for i, nd in enumerate(N) for c in nd.get("children", [])}
name = {nd.get("name"): i for i, nd in enumerate(N)}


def view(i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    k = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
    assert a["componentType"] == 5126 and v.get("byteStride", 4 * k) == 4 * k
    return np.frombuffer(buf, "<f4", a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(a["count"], k)


def mat(q):
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def quat(m):
    q = np.array([m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], 1.0 + m.trace()])
    if q[3] < 1e-3:                                # near a half turn: from the largest axis
        k = int(np.argmax(np.diag(m)))
        q = np.append(m[:, k] + np.eye(3)[k], 0.0)
    return q / np.linalg.norm(q)


def tracks(anim):
    out = {}
    for c in anim["channels"]:
        s = anim["samplers"][c["sampler"]]
        out[(c["target"]["node"], c["target"]["path"])] = (view(s["input"])[:, 0], view(s["output"]))
    return out


def local(tr, i, f):
    nd = N[i]
    v = {"translation": nd.get("translation", [0, 0, 0]), "rotation": nd.get("rotation", [0, 0, 0, 1])}
    for p in v:
        if (i, p) in tr:
            ts, vs = tr[(i, p)]
            v[p] = vs[min(int(np.argmin(np.abs(ts - f / FPS))), len(vs) - 1)]
    return np.asarray(v["translation"], float), mat(np.asarray(v["rotation"], float))


def pose(tr, f):
    P, R = {}, {}

    def go(i):
        if i in P:
            return
        t, r = local(tr, i, f)
        if i in par:
            go(par[i])
            P[i], R[i] = P[par[i]] + R[par[i]] @ t, R[par[i]] @ r
        else:
            P[i], R[i] = t, r
    for i in range(len(N)):
        go(i)
    return P, R


P0, R0 = pose({}, 0)                                 # the rest: every leg stands in a plane of constant x
unit = lambda v: v / np.linalg.norm(v)


def frames(anim):
    tr = tracks(anim)
    return tr, int(round(max(t[-1] for t, _ in tr.values()) * FPS)) + 1


def jumps(anim):
    """[frame, joint, metres]: joints that move over 0.3 m in one frame while their parent and child move under 0.06 m."""
    tr, nf = frames(anim)
    out, last = [], None
    for f in range(nf):
        P, _ = pose(tr, f)
        if last is not None:
            d = {i: np.linalg.norm(P[i] - last[i]) for i in P}
            for i in P:
                near = ([par[i]] if i in par else []) + N[i].get("children", [])
                if d[i] > 0.3 and near and max(d[k] for k in near) < 0.06:
                    out.append((f, N[i]["name"], round(float(d[i]), 2)))
        last = P
    return out


def frame(u, across):
    """The bone along u in the leg's plane, whose normal is the chest's own left-right."""
    x = across - u * (across @ u)
    x /= np.linalg.norm(x)
    return np.stack([x, u, np.cross(x, u)], 1)


for anim in j["animations"]:
    if anim["name"] not in LAY:
        continue
    print(anim["name"], "before:", jumps(anim))
    up, fwd = LAY[anim["name"]]
    tr, nf = frames(anim)
    P_all = [pose(tr, f) for f in range(nf)]         # read whole before anything is written
    low = 9.0
    body = name["Chest"]
    for leg in LEGS:
        top, mid, end, foot = (name[b] for b in leg)
        l1, l2 = np.linalg.norm(P0[mid] - P0[top]), np.linalg.norm(P0[end] - P0[mid])
        F1, F2 = (frame(unit(v), X).T for v in (P0[mid] - P0[top], P0[end] - P0[mid]))
        prev = {}
        for f in range(nf):
            P, R = P_all[f]
            k = np.clip((S_TOP - P[top][1]) / (S_TOP - S_LOW), 0.0, 1.0)
            k = k * k * (3 - 2 * k)
            d = P[end] + np.array([0.0, up * k, fwd * k]) - P[top]
            L = np.clip(np.linalg.norm(d), abs(l1 - l2) + 1e-4, (l1 + l2) * 0.9995)
            u = unit(d)
            a = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
            across = R[body] @ R0[body].T @ X
            side = unit(np.cross(across, u))         # behind the line as he stands, and always that side of it
            M = P[top] + u * a + side * np.sqrt(max(l1 * l1 - a * a, 0.0))
            W = P[top] + u * L
            Rn = {par[top]: R[par[top]], top: frame(unit(M - P[top]), across) @ F1 @ R0[top],
                  mid: frame(unit(W - M), across) @ F2 @ R0[mid], end: R[end]}
            low = min(low, M[1], W[1], (P[foot] + W - P[end])[1])
            for i in (top, mid, end):
                q = quat(Rn[par[i]].T @ Rn[i])
                if i in prev and q @ prev[i] < 0:
                    q = -q
                prev[i] = q
                ts, vs = tr[(i, "rotation")]
                assert abs(ts[f] - f / FPS) < 2e-3, "not keyed every frame"
                vs[f] = q
    print(anim["name"], "after:", jumps(anim), "lowest joint", round(float(low), 3))
left = {a["name"]: jumps(a) for a in j["animations"]}
left = {k: v for k, v in left.items() if v}
assert not left, left
open(sys.argv[2], "wb").write(raw[:b0] + bytes(buf) + raw[b0 + len(buf):])
