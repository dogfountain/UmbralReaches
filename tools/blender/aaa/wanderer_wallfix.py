"""The wanderer's mantle is two walls 3-11 mm apart (outer: wool facing out; inner: facing the body); in the engine the inner wall comes through
the outer in the bowed poses (dark flaps over the hem band, shots/char_m4_bows_hitb_q34.png) and where the neck ring lies 3 mm under the
collar (a red patch and a dark crease on the right shoulder, char_m4_hood_idle_hood_q34r.png). This opens the walls: every place of the
inner wall that touches only inner-wall triangles moves DEPTH m further in along its inner triangles' normals; the places it shares with
the outer wall, the rims and the seams stay (so the shell stays closed), the skin weights, UVs, normals and triangles are untouched.
Positions only (one new POSITION accessor per mesh). G_Mantle and its two far levels (the same arrays).

    tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup -P tools/blender/aaa/wanderer_wallfix.py -- [--dry] [--force] [--depth 0.012] [--glb PATH] [--out PATH]

The inner wall: a triangle facing the body (its normal . (body axis point under it - its centre) over 0) that has a triangle facing out
within 12 mm behind it. Done meshes are marked (extras "wallfix"); a second run prints "WALLFIX: nothing to do".
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wanderer_shoulderfix as sf   # noqa: E402
import wanderer_chinfix as cf       # noqa: E402

glb_splice = sf.glb_splice
MESHES = ("G_Mantle", "G_Mantle_LOD1", "G_Mantle_LOD2")
PARTNER = 0.012                    # m: the outer wall's triangle this near behind an inner one is its partner
SAMPLES = ((1 / 3, 1 / 3, 1 / 3), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6))


def inner_wall(p, f):
    """boolean per triangle: the inner wall"""
    a, b, c = p[f[:, 0]], p[f[:, 1]], p[f[:, 2]]
    e1, e2 = b - a, c - a
    n = np.cross(e1, e2)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    ctr = p[f].mean(1)
    axis = np.stack([np.zeros(len(f)), ctr[:, 1] - 0.2, np.zeros(len(f))], 1)
    facing_in = (n * (axis - ctr)).sum(1) > 0.0
    inner = np.zeros(len(f), bool)
    for t in np.nonzero(facing_in)[0]:
        d = -n[t]
        for s in SAMPLES:
            o = (p[f[t]] * np.array(s)[:, None]).sum(0)
            h = np.cross(d, e2)
            det = (e1 * h).sum(1)
            ok = np.abs(det) > 1e-12
            inv = np.where(ok, 1 / np.where(ok, det, 1), 0)
            q0 = o - a
            u = inv * (q0 * h).sum(1)
            q = np.cross(q0, e1)
            v = inv * (d * q).sum(1)
            dist = inv * (e2 * q).sum(1)
            hit = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (dist > 1e-5) & (dist < PARTNER) & ~facing_in
            if hit.any():
                inner[t] = True
                break
    return inner, n


def moved(m, depth):
    """the mesh's new positions"""
    inner, n = inner_wall(m.p, m.f)
    place = cf.twins(m.p)
    area = np.linalg.norm(np.cross(m.p[m.f[:, 1]] - m.p[m.f[:, 0]], m.p[m.f[:, 2]] - m.p[m.f[:, 0]]), axis=1)
    touch_in, touch_out = np.zeros(place.max() + 1, bool), np.zeros(place.max() + 1, bool)
    for k in range(3):
        touch_in[place[m.f[inner, k]]] = True
        touch_out[place[m.f[~inner, k]]] = True
    free = touch_in & ~touch_out
    acc = np.zeros((len(m.p), 3))
    for k in range(3):
        np.add.at(acc, m.f[inner, k], n[inner] * area[inner, None])
    dirs = acc / np.maximum(np.linalg.norm(acc, axis=1, keepdims=True), 1e-12)
    go = free[place] & (np.linalg.norm(acc, axis=1) > 0)
    p = m.p.copy()
    p[go] += dirs[go] * depth
    return p, int(inner.sum()), int(free.sum()), int(touch_in.sum() - free.sum())


def main():
    o = cf._args()
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    depth = float(a[a.index("--depth") + 1]) if "--depth" in a else 0.012
    single = "--single" in a                  # shortcut: the second way (--single): the inner wall's triangles are deleted instead of moved (one skin)
    j, b = glb_splice.parse(open(o["glb"], 'rb').read())
    todo = [n for n in MESHES if o["force"] or not j['meshes'][sf.Mesh(j, b, n).mi].get('extras', {}).get('wallfix')]
    if not todo:
        print("WALLFIX: nothing to do")
        return
    buf = bytearray(b)
    for name in todo:
        m = cf.Work(j, b, name)
        if single:
            inner, _n = inner_wall(m.p, m.f)
            assert inner.sum() >= 100
            m.f = m.f[~inner]
            print("WALLFIX %s: single skin: %d inner-wall triangles deleted (%d left)" % (name, int(inner.sum()), len(m.f)))
            cf.put(j, buf, m)
            j['meshes'][m.mi]['extras']['wallfix'] = 2
            continue
        p, ni, nfree, nseam = moved(m, depth)
        assert ni >= 100 and nfree >= 50, "%s: %d inner triangles, %d free places (the rest geometry moved?)" % (name, ni, nfree)
        print("WALLFIX %s: %d inner-wall triangles, %d places moved %.0f mm in, %d seam places stay; widest move %.1f mm" % (
            name, ni, nfree, depth * 1000, nseam, float(np.linalg.norm(p - m.p, axis=1).max()) * 1000))
        cf.put_positions(j, buf, m.mi, p)
        j['meshes'][m.mi]['extras']['wallfix'] = 1
    if o["dry"]:
        print("WALLFIX: dry run, nothing written")
        return
    j['buffers'] = [{'byteLength': len(buf)}]
    glb = glb_splice.repack(j, bytes(buf))
    dst = o["out"] or o["glb"]
    if dst == o["glb"]:
        glb_splice.write_safe(dst, glb)
    else:
        with open(dst, "wb") as fh:
            fh.write(glb)
    print("WALLFIX wrote", dst, len(glb) // 1024, "KB;", todo)


if __name__ == "__main__":
    main()
