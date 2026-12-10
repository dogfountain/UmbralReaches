"""A thin second skin under the hood's lower lip and the mantle's hem underside (10 Dec). Built for the dark navy spikes beside the hood
opening's tip and the dark flaps over the mantle's hem band in the bows poses. STATUS: NOT applied to the shipping glb. The mantle part (`--only Mantle`, m5) changed no still and was taken out again in m6; the hood part
would move `WandererLayers._face_plane`'s rim at the tip by 28 mm (the plane takes the nearest hood vertex to the opening's centre per
sector). Kept as the record of what was tried (docs/characters/aaa_pipeline.md); the mantle's flaps were fixed by wanderer_wallfix.py.

    tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup -P tools/blender/aaa/wanderer_lipfix.py -- [--dry] [--force] [--only Mantle|Hood] [--glb PATH] [--out PATH]

Each selected triangle (the hood's lip underside: rest centroid y 1.485-1.585, z over 0.16, |x| under 0.13, normal down; the mantle's hem
underside: y 1.25-1.40, normal y under -0.6) is copied SHELL m inward along the area-weighted normal (EDGE m at the patch's border) with its
winding and vertex normals turned over and its tangents' handedness turned over, the same UVs, joints and weights: a camera that sees the
underside from above meets the copy's front face. In place in the glb's binary (tools/blender/glb_splice.py); done meshes are marked
(extras "lipfix"): a second run prints "LIPFIX: nothing to do" (--force copies the shell again, so run it on a glb without the mark).
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wanderer_shoulderfix as sf   # noqa: E402  (the mesh, the skeleton)
import wanderer_chinfix as cf       # noqa: E402  (Work, put)

glb_splice = sf.glb_splice
MESHES = ("G_Hood", "G_Hood_LOD1", "G_Hood_LOD2", "G_Mantle", "G_Mantle_LOD1", "G_Mantle_LOD2")
LIP_Y = (1.485, 1.585)             # m: the lip's triangles' centroids at rest
LIP_Z = 0.16                       # m: and in front of this
LIP_X = 0.13                       # m: and within this of the middle
LIP_DOWN = -0.2                    # the triangle's normal's y: facing down
SHELL = float(os.environ.get("LIP_I", 0.005))   # m: the copy lies this far inside the lip
EDGE = float(os.environ.get("LIP_B", 0.0002))    # m: and this far at the lip patch's border (a ray looking along the lip would slip past a copy that stood off there)


def face_normals(p, f):
    n = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def lip(m):
    """the triangles of the lower lip's underside"""
    c = m.p[m.f].mean(1)
    n = face_normals(m.p, m.f)
    return np.nonzero((c[:, 1] > LIP_Y[0]) & (c[:, 1] < LIP_Y[1]) & (c[:, 2] > LIP_Z) & (np.abs(c[:, 0]) < LIP_X) & (n[:, 1] < LIP_DOWN))[0]


HEM_Y = (1.25, 1.40)               # m: the mantle's hem ring's underside: the triangles facing down (n_y under HEM_DOWN) at rest in this height
HEM_DOWN = -0.6


def hem(m):
    """the triangles of the mantle's hem underside (the ring of the lower tier's bottom face: 199 of 1202)"""
    c = m.p[m.f].mean(1)
    n = face_normals(m.p, m.f)
    return np.nonzero((c[:, 1] > HEM_Y[0]) & (c[:, 1] < HEM_Y[1]) & (n[:, 1] < HEM_DOWN))[0]


def shell(m, ts):
    """m with the copies of the triangles `ts` added (new vertices, triangles with the winding turned over); returns the new count"""
    f = m.f[ts]
    n = face_normals(m.p, f)
    vs = np.unique(f)
    area = np.linalg.norm(np.cross(m.p[f[:, 1]] - m.p[f[:, 0]], m.p[f[:, 2]] - m.p[f[:, 0]]), axis=1)
    acc = np.zeros((len(m.p), 3))
    for k in range(3):
        np.add.at(acc, f[:, k], n * area[:, None])
    dirs = acc[vs] / np.maximum(np.linalg.norm(acc[vs], axis=1, keepdims=True), 1e-12)
    # (an edge with one triangle of the patch is its border)
    ed = {}
    for t in f:
        for a, c in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            k = (min(a, c), max(a, c))
            ed[k] = ed.get(k, 0) + 1
    border = {v for (a, c), k in ed.items() if k == 1 for v in (a, c)}
    depth = np.array([EDGE if v in border else SHELL for v in vs])
    new = np.full(len(m.p), -1)
    new[vs] = len(m.p) + np.arange(len(vs))
    tan = m.tan[vs].copy()
    tan[:, 3] = -tan[:, 3]
    m.p = np.vstack([m.p, m.p[vs] - dirs * depth[:, None]])
    m.nrm = np.vstack([m.nrm, -m.nrm[vs]])
    m.uv0, m.uv1 = np.vstack([m.uv0, m.uv0[vs]]), np.vstack([m.uv1, m.uv1[vs]])
    m.tan = np.vstack([m.tan, tan])
    m.jn, m.w = np.vstack([m.jn, m.jn[vs]]), np.vstack([m.w, m.w[vs]])
    m.f = np.vstack([m.f, new[f][:, [0, 2, 1]]])
    return len(ts)


def main():
    o = cf._args()
    j, b = glb_splice.parse(open(o["glb"], 'rb').read())
    only = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else ""      # --only Mantle: the meshes whose name holds it
    todo = [n for n in MESHES if only in n and (o["force"] or not j['meshes'][sf.Mesh(j, b, n).mi].get('extras', {}).get('lipfix'))]
    if not todo:
        print("LIPFIX: nothing to do")
        return
    buf = bytearray(b)
    for name in todo:
        m = cf.Work(j, b, name)
        ts = (hem if "Mantle" in name else lip)(m)
        t0, v0 = len(m.f), len(m.p)
        assert len(ts) >= 4, "the lip or hem of %s: %d triangles (the rest geometry moved?)" % (name, len(ts))
        shell(m, ts)
        print("LIPFIX %s: lip triangles %s; shell of %d triangles, %d vertices (%d -> %d triangles)" % (name, ts.tolist(), len(ts), len(m.p) - v0, t0, len(m.f)))
        cf.put(j, buf, m)
        j['meshes'][m.mi]['extras']['lipfix'] = 1
    if o["dry"]:
        print("LIPFIX: dry run, nothing written")
        return
    j['buffers'] = [{'byteLength': len(buf)}]
    glb = glb_splice.repack(j, bytes(buf))
    dst = o["out"] or o["glb"]
    if dst == o["glb"]:
        glb_splice.write_safe(dst, glb)
    else:
        with open(dst, "wb") as fh:
            fh.write(glb)
    print("LIPFIX wrote", dst, len(glb) // 1024, "KB;", todo)


if __name__ == "__main__":
    main()
