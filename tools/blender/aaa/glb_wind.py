"""Winding check of a glb's meshes: per connected island (by shared vertex index), the signed volume of its triangles
(positive = faces wound outward, as a closed solid should be) and whether the stored normals agree with the winding.
usage: python3 glbwind.py file.glb"""
import json, struct, sys
import numpy as np

data = open(sys.argv[1], "rb").read()
jl = struct.unpack_from("<I", data, 12)[0]
js = json.loads(data[20:20 + jl])
bin0 = 20 + jl + 8
CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def acc(i):
    a = js["accessors"][i]
    bv = js["bufferViews"][a["bufferView"]]
    n = NC[a["type"]]
    arr = np.frombuffer(data, CT[a["componentType"]], a["count"] * n, bin0 + bv.get("byteOffset", 0) + a.get("byteOffset", 0))
    return arr.astype(np.float64).reshape(-1, n) if n > 1 else arr.astype(np.int64)


for m in js["meshes"]:
    for pr in m["primitives"]:
        P = acc(pr["attributes"]["POSITION"])
        N = acc(pr["attributes"]["NORMAL"])
        I = acc(pr["indices"]).reshape(-1, 3)
        # islands by shared POSITION (glTF splits vertices on UV seams): weld by rounded position
        key = np.round(P * 1e4).astype(np.int64)
        _, wid = np.unique(key, axis=0, return_inverse=True)
        wid = wid.ravel()
        par = np.arange(wid.max() + 1)

        def find(x):
            while par[x] != x:
                par[x] = par[par[x]]
                x = par[x]
            return x
        for a, b, c in wid[I]:
            ra, rb, rc = find(a), find(b), find(c)
            par[rb] = ra
            par[find(rc)] = ra
        root = np.array([find(x) for x in range(len(par))])
        isl = root[wid[I[:, 0]]]
        A, B, C = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
        cr = np.cross(B - A, C - A)
        vol = (A * cr).sum(1) / 6.0
        fn = cr / np.maximum(np.linalg.norm(cr, axis=1, keepdims=True), 1e-12)
        agree = ((N[I[:, 0]] + N[I[:, 1]] + N[I[:, 2]]) * fn).sum(1) > 0
        ids, inv = np.unique(isl, return_inverse=True)
        # island volume about its own centroid (translation-invariant only when closed; good enough to read the sign)
        cen = np.zeros((len(ids), 3))
        np.add.at(cen, inv, (A + B + C) / 3.0)
        cnt = np.bincount(inv)
        cen /= cnt[:, None]
        Ac = A - cen[inv]
        v = np.zeros(len(ids))
        np.add.at(v, inv, (Ac * cr).sum(1) / 6.0)
        big = cnt >= 20
        print("%s: %d tris, %d islands (%d with >=20 tris): outward %d inward %d; normals agree with winding on %.1f%% of tris"
              % (m["name"], len(I), len(ids), big.sum(), (v[big] > 0).sum(), (v[big] < 0).sum(), 100 * agree.mean()))
        order = np.argsort(-cnt)[:12]
        print("   biggest islands (tris, vol sign, centroid z-up):",
              ["%d %s (%.2f %.2f %.2f)" % (cnt[k], "+" if v[k] > 0 else "-", cen[k][0], -cen[k][2], cen[k][1]) for k in order])
