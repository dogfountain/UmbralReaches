"""The wanderer's far hoods made again from the near one (9 Dec; engine stills of G_Hood_LOD1/_LOD2, seen from 12 m and 26 m: a
squared cap with a spike and ears at the crown, red coat through the hood's sides, back and base as windows and a long slit, the
chin's trim band open, its left tail apart and the black face showing outside it).

    tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup -P tools/blender/aaa/wanderer_lodfix.py -- [--dry] [--force] [--glb PATH] [--out PATH]

Run it after wanderer_hoodfix.py, wanderer_shoulderfix.py and wanderer_seamfix.py (again after any of them rewrites G_Hood).
Why: the far hoods were cut from the hood before hoodfix.py sewed, cut finer and fitted it round his head, and that fit could not
draw their few long faces into the new shape: 210 and 141 triangles against the near hood's 1,674 (13% and 8%, where every other
part of him keeps 50% and 25%), the crown a tent of six faces with no vertex where the skull is widest, standing up to 2 cm off
the near hood and 8.5 cm inside it at the back's hem; the coat's collar under the near hood's line came out through them.
What it does, on G_Hood_LOD1 and G_Hood_LOD2 (and the coats' levels above COAT_FROM):
  * rebuild: each far hood is cut again from the near hood as it is now, to SHARE of its triangles (reduce_lib.reduce_mesh, as
    reduce_lib.lod_chains rebuilds a level: collapse with the small pieces held, the normals carried over), and goes back into
    the glb through glb_splice.py (only those two meshes; skeleton, materials, clips and every other mesh byte for byte);
  * lay: every vertex of a far hood is set on the near hood's surface (the nearest point of the same piece: the wall on the
    wall, the trim band on the band) and OFF[level] out along its normal there (its faces' chords sag under the curve). It takes
    the near hood's skin weights and normal there (barycentric), so a far hood moves and is lit as the near one does: the switch
    at 12 m and 26 m shows no pop, in any pose. Its tangent is turned to the new normal;
  * chin: each of the band's two tails ends where the near band's do (its outer corner on the point under the chin where they
    meet, its inner corner on the near band's inner corner on that side), if the cut moved them (at most CHIN_MOST);
  * hem: the wall's bottom edge set seamfix.SINK inside the far mantle (seamfix.hem: it stands on the cloth it sits in), and the
    cloth near the far mantle given its weights by the share that keeps the hem on it (seamfix.seat: the far mantle's weights are
    not the near one's);
  * collar: the far coat's vertices under the far hood (above COAT_FROM only, down to COAT_UNDER under it) take the hood's weights by the share seen least
    and are set in under it by what they need (seamfix.collar, at most COAT_MOST; WEIGHTS_0, JOINTS_0, POSITION in place).
A far hood done is marked (its mesh's extras "lodfix"): a second run prints "LODFIX: nothing to do" (--force works it again).
The check (printed per level and clip, old far hood against the new, skinned as the engine does, seamfix.Check's columns; the
coat looked at is the same set both times: what the near hood hides at rest and what either far hood lies over): the hood's
hem off its rest on the mantle, the coat out through the hood and the mantle, the head through the hood; and at rest, where the
cloth is seen, the far hood off the near one both ways. The write is refused if a gate clip's coat comes out more
than both the old far level and the near level do (by seamfix.MORE_OUT twice) or a far hood's seen vertex stands further than NEAR off the near hood.
"""
import os
import struct
import sys

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wanderer_shoulderfix as sf  # noqa: E402  (posing, skinning, the mantle's outer wall)
import wanderer_seamfix as sm  # noqa: E402  (the checks, the hem, the collar)

glb_splice = sf.glb_splice
LEVELS = ("_LOD1", "_LOD2")
SHARE = {"_LOD1": 0.5, "_LOD2": 0.25}    # of the near hood's triangles (reduce_lib.LOD_RATIO a level, as every other part of him)
OFF = {"_LOD1": 0.002, "_LOD2": 0.003}   # m: a far hood's vertex this far out of the near hood (its faces' chords sag under it)
WELD = 0.002                             # m: vertices this near at rest are one place of the cloth (the glb splits them per UV)
CHIN_X = 0.012                           # m: the near band's meeting point under the chin lies this near the middle
COAT_FROM = 1.2                          # m up: no coat vertex under this is moved (the coat's trim and shards are another tool's)
COAT_OUT = 0.03                          # m: a coat vertex this near out through the far hood at rest is looked at (seamfix.OUT 0.012)
COAT_UNDER = 0.06                        # m: and those this far under it (seamfix.UNDER 0.03: the nape's collar lies 3-5 cm under the cowl)
COAT_MOST = 0.02                         # m: and set in at most this far (hidden under the hood: seen from 12 m and more)
UV_TOL = 0.002                           # a far vertex whose UV lies this near the near wall's patch of the atlas is the wall's
CHIN_MOST = 0.02                         # m: chin() moves a tail's end no further than this (else it is not the tail's end)
NEAR = 0.015                             # m: a far hood's vertex stands at most this far off the near hood (the LOD pop)


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"dry": "--dry" in a, "force": "--force" in a, "glb": sf.GLB, "out": None}
    for k in ("glb", "out"):
        if "--" + k in a:
            o[k] = a[a.index("--" + k) + 1]
    return o


def pieces(m):
    """per face, the piece it belongs to (faces joined through vertices on one another, WELD)"""
    key = {}
    vid = np.array([key.setdefault(tuple(np.round(p / WELD).astype(int)), len(key)) for p in m.p])
    par = list(range(len(key)))

    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    for f in m.f:
        r = find(vid[f[0]])
        for v in f[1:]:
            par[find(vid[v])] = r
    return np.array([find(vid[f[0]]) for f in m.f])


class Surface:
    """the near hood's faces of one piece: nearest point, and what the near hood carries there (barycentric)"""
    def __init__(self, h0, faces):
        self.h0, self.f = h0, faces
        self.tree = BVHTree.FromPolygons([Vector(v) for v in h0.p], faces.tolist(), all_triangles=True)

    def at(self, p, nj):
        loc, _n, i, dist = self.tree.find_nearest(Vector(p))
        tri = self.f[i]
        bc = np.array(poly_3d_calc([Vector(self.h0.p[k]) for k in tri], loc))
        n = (bc[:, None] * self.h0.nrm[tri]).sum(0)
        d = np.zeros(nj)
        for c, k in zip(bc, tri):
            np.add.at(d, self.h0.jn[k], c * self.h0.w[k])
        return np.array(loc), n / np.linalg.norm(n), d, dist


def _top4(d):
    jn = np.argsort(-d)[:4]
    w = d[jn] / d[jn].sum()
    return jn, w


def labels(h0, uv00, hood, uv0):
    """(the near hood's piece per face, the far hood's per vertex and per face): the far one's by its UV, the wall's patch of the atlas
    or the band's (the cut can weld the band's edge onto the wall, so its pieces by place are not the near one's)"""
    lab0 = pieces(h0)
    wall = max(np.unique(lab0), key=lambda c: (lab0 == c).sum())
    rest = [c for c in np.unique(lab0) if c != wall]
    assert len(rest) == 1, "the near hood is not one wall and one band"
    uw = uv00[np.unique(h0.f[lab0 == wall])]
    lo, hi = uw.min(0) - UV_TOL, uw.max(0) + UV_TOL
    vlab = np.where(((uv0 >= lo) & (uv0 <= hi)).all(1), wall, rest[0])
    flab = np.where((vlab[hood.f] == wall).sum(1) >= 2, wall, rest[0])
    return lab0, vlab, flab


def lay(h0, lab0, hood, vlab, nj, off):
    """every vertex of the far hood on the near hood's same piece, `off` out, with the near hood's normal and weights there:
    (positions, normals, joints, weights)"""
    surf = {c: Surface(h0, h0.f[lab0 == c]) for c in np.unique(lab0)}
    p, n, jn, w = hood.p.copy(), hood.nrm.copy(), hood.jn.copy(), hood.w.copy()
    for v in range(len(p)):
        loc, nn, d, _dist = surf[vlab[v]].at(hood.p[v], nj)
        p[v], n[v] = loc + nn * off, nn
        jn[v], w[v] = _top4(d)
    return p, n, jn, w


def chin(h0, lab0, hood, p, n, lab, off):
    """the far band's two tails end where the near band's do: per side its lowest two places, the outer (forward) on the point
    where the near tails meet, the inner on the near band's lowest place on that side. Returns the vertices moved"""
    band0 = np.unique(h0.f[lab0 != max(np.unique(lab0), key=lambda c: (lab0 == c).sum())])
    bf = hood.f[lab != max(np.unique(lab), key=lambda c: (lab == c).sum())]
    q = h0.p[band0]
    mid = band0[np.abs(q[:, 0]) < CHIN_X]
    meet = mid[np.argmin(h0.p[mid, 1])]
    moved = []
    for side in (-1, 1):
        inner0 = band0[q[:, 0] * side > CHIN_X]
        inner0 = inner0[np.argmin(h0.p[inner0, 1])]
        places = {}
        for v in np.unique(bf[np.sign(p[bf].mean(1)[:, 0]) == side]):
            places.setdefault(tuple(np.round(hood.p[v] / WELD).astype(int)), []).append(v)
        low = sorted(places.values(), key=lambda g: p[g[0], 1])[:2]
        outer, inner = sorted(low, key=lambda g: -p[g[0], 2])
        for g, v0 in ((outer, meet), (inner, inner0)):
            to = h0.p[v0] + h0.nrm[v0] * off
            if 1e-4 < np.linalg.norm(to - p[g[0]]) <= CHIN_MOST:
                for v in g:
                    p[v], n[v] = to, h0.nrm[v0]
                    moved.append(int(v))
    return moved


class Seen(sm.Check):
    """seamfix.Check, also on the coat the NEAR hood hides at rest"""
    def __init__(self, man, hood, coat, head, ok, h0):
        super().__init__(man, hood, coat, head, ok)
        w0 = sm.Wall(h0, sm.HOOD_C)
        t0 = w0.tree(h0.p)
        d, _ = w0.signed(t0, coat.p)
        cand = np.nonzero((d < 0.004) & (d > -sm.UNDER) & (coat.p[:, 1] > sm.COLLAR_FROM))[0]
        hid = np.array([v for v in cand if abs(d[v]) >= 0.95 * t0.find_nearest(Vector(coat.p[v]))[3]], dtype=int)
        self.cu = np.union1d(self.cu, hid)


def apart(h0, hood, man):
    """at rest (mm), where the cloth is seen (not on or in the mantle): the far hood's vertices off the near hood (most, mean), and
    the near hood's vertices out of the far one's wall (most, how many by over 3 mm)"""
    t0 = BVHTree.FromPolygons([Vector(v) for v in h0.p], h0.f.tolist(), all_triangles=True)
    mw = sf.Outer(man)
    mt = mw.tree(man.p)
    far = hood.p[mw.signed(mt, hood.p)[0] > 0.008]
    a = np.array([t0.find_nearest(Vector(v))[3] for v in far])
    seen = h0.p[mw.signed(mt, h0.p)[0] > 0.008]
    hw = sm.Wall(hood, sm.HOOD_C)
    d, _ = hw.signed(hw.tree(hood.p), seen)
    return float(round(a.max() * 1000, 1)), float(round(a.mean() * 1000, 1)), float(round(d.max() * 1000, 1)), int((d > 0.003).sum())


def rebuild(path, levels):
    """the glb's bytes with each far hood of `levels` cut again from G_Hood (SHARE of its triangles); {level: (old, new) triangles}"""
    import bpy
    sys.path.insert(0, os.path.dirname(HERE))
    import reduce_lib
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path, import_shading='NORMALS', bone_heuristic='TEMPERANCE', disable_bone_shape=True,
                              guess_original_bind_pose=False, import_scene_extras=True, merge_vertices=True)
    src = bpy.data.objects["G_Hood"]
    n0 = reduce_lib.tri_count(src.data)
    log, names = {}, []
    for L in levels:
        old = bpy.data.objects["G_Hood" + L]
        was = reduce_lib.tri_count(old.data)
        ob = src.copy()                           # (its armature modifier, parent and vertex groups: the near hood's)
        ob.data = src.data.copy()
        for c in old.users_collection:
            c.objects.link(ob)
        bpy.data.objects.remove(old)
        ob.name = "G_Hood" + L
        if reduce_lib.reduce_mesh(ob, int(n0 * SHARE[L])) is None:
            raise SystemExit("LODFIX: the cut of %s was refused (reduce_lib's gates)" % ob.name)
        log[L] = (was, reduce_lib.tri_count(ob.data))
        names.append(ob.name)
    arm = next(x for x in bpy.context.scene.objects if x.type == 'ARMATURE')
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for x in [arm] + [bpy.data.objects[n] for n in names]:
        x.hide_set(False)
        x.select_set(True)
    bpy.context.view_layer.objects.active = arm
    tmp = os.path.join(os.environ.get("TMPDIR", "/tmp"), "wanderer_lodfix_%d.glb" % os.getpid())
    bpy.ops.export_scene.gltf(filepath=tmp, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
                              export_materials='EXPORT', export_normals=True, export_texcoords=True, export_tangents=True,
                              export_cameras=False, export_lights=False, export_extras=True, export_skins=True,
                              export_animations=False, export_image_format='AUTO')
    with open(path, "rb") as f:
        old = f.read()
    with open(tmp, "rb") as f:
        new = f.read()
    os.remove(tmp)
    glb, report = glb_splice.splice(old, new, only=set(names))
    if report:
        raise SystemExit("LODFIX: the splice kept an old mesh: %s" % report)
    return glb, log


def _write(j, binb, m, arrs):
    for attr, arr in arrs.items():
        fmt = 'B' if attr == 'JOINTS_0' else 'f'
        off, ln = sf._span(j, m.at[attr])
        raw = struct.pack('<%d%s' % (arr.size, fmt), *(arr.astype(np.uint8 if fmt == 'B' else np.float32).ravel().tolist()))
        assert len(raw) == ln, attr
        binb[off:off + ln] = raw
    if 'POSITION' in arrs:
        a = j['accessors'][m.at['POSITION']]
        a['min'], a['max'] = m.p.min(0).tolist(), m.p.max(0).tolist()


def main():
    o = _args()
    jo, bo = glb_splice.parse(open(o["glb"], 'rb').read())
    todo = [L for L in LEVELS if o["force"] or not jo['meshes'][sf.Mesh(jo, bo, "G_Hood" + L).mi].get('extras', {}).get('lodfix')]
    if not todo:
        print("LODFIX: nothing to do")
        return
    skel = sf.Skeleton(jo, bo)
    assert np.allclose(skel.mats(), np.eye(4), atol=1e-4), "the glb's rest is not its bind pose"
    nj = len(skel.joints)
    glb, cut = rebuild(o["glb"], todo)
    j, b = glb_splice.parse(glb)
    ps = sm.poses(skel)
    gate = [p for p in ps if p[0].startswith(sm.GATE) and not p[0].endswith("+look")]
    print("LODFIX: %d poses (%d in the gate clips); cut %s (triangles old, new)" % (len(ps), len(gate), cut))
    binb = bytearray(b)
    h0 = sf.Mesh(j, b, "G_Hood")
    uv00 = sf._acc(j, b, h0.at['TEXCOORD_0'])
    fails = []
    ok = sf.OK_MM / 1000 * sf.LOD_OK
    # (the near level's own numbers: a far level may come out as much as the near one does, which the engine stills pass)
    m0 = [sf.Mesh(j, b, n) for n in ("G_Mantle", "G_Hood", "G_Coat")]
    lod0 = sm.Check(*m0, [sf.Mesh(j, b, n) for n in ("G_BodyHead", "G_Hair")], ok).run(skel, ps, *m0)
    for L in todo:
        man, hood, coat = (sf.Mesh(j, b, n + L) for n in ("G_Mantle", "G_Hood", "G_Coat"))
        head = [sf.Mesh(j, b, n + L) for n in ("G_BodyHead", "G_Hair")]
        old = sf.Mesh(jo, bo, "G_Hood" + L)
        tan = sf._acc(j, b, hood.at['TANGENT'])
        coat0 = coat.p.copy()
        cut0 = hood.p.copy()
        lab0, vlab, lab = labels(h0, uv00, hood, sf._acc(j, b, hood.at['TEXCOORD_0']))
        hood.p, hood.nrm, hood.jn, hood.w = lay(h0, lab0, hood, vlab, nj, OFF[L])
        moved_chin = chin(h0, lab0, hood, hood.p, hood.nrm, lab, OFF[L])
        band = np.unique(hood.f[lab != max(np.unique(lab), key=lambda c: (lab == c).sum())])
        print("LODFIX %s: %d of its %d faces the band's" % (L, int((lab != np.bincount(lab).argmax()).sum()), len(lab)))
        keep = hood.p[band].copy()
        n_hem, hem_most = sm.hem(hood, man, sf.Outer(man))
        hood.p[band] = keep                       # (the band's tails under the chin are not the hem)
        t = tan[:, :3] - (tan[:, :3] * hood.nrm).sum(1, keepdims=True) * hood.nrm
        tan[:, :3] = t / np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        mv = np.linalg.norm(hood.p - cut0, axis=1)
        # the old far hood and the new, on one set of coat vertices
        c_old, c_new = Seen(man, old, coat, head, ok, h0), Seen(man, hood, coat, head, ok, h0)
        c_old.cu = c_new.cu = np.union1d(c_old.cu, c_new.cu)
        before = c_old.run(skel, ps, man, old, coat)
        ap0 = apart(h0, old, man)
        seat = sm.seat(skel, gate, man, hood, sf.Outer(man), c_new.head)[:2]
        keep, sm.UNDER = sm.UNDER, COAT_UNDER
        nc = sm.collar(skel, gate, coat, hood, man, sm.Wall(hood, sm.HOOD_C), COAT_MOST, COAT_OUT)
        sm.UNDER = keep
        low = coat0[:, 1] < COAT_FROM
        assert np.abs(coat.p[low] - coat0[low]).max() < 1e-7, "a coat vertex under COAT_FROM moved"
        after = c_new.run(skel, ps, man, hood, coat)
        ap1 = apart(h0, hood, man)
        sm._print(L, before, after)
        for k in sorted((k for k in after if k.startswith(sm.GATE)), key=lambda k: -after[k][2])[:4]:
            print("LODFIX %s worst left in %-20s coat out of the hood at %s, out of the mantle at %s (rest, glTF axes)" % (L, k, *c_new.where[k]))
        print("LODFIX %s: far hood %d -> %d vertices, laid on the near hood (moved most %.1f mm, median %.1f mm; %d of the band's under "
              "the chin); hem %d set in (most %.1f mm), seated on the mantle %s (vertices, share); coat under the hood %s (looked at, set in, most m)" % (
                  L, len(old.p), len(hood.p), mv.max() * 1000, np.median(mv) * 1000, len(moved_chin), n_hem, hem_most * 1000, seat, nc))
        print("LODFIX %s at rest, where seen: far hood off the near (most, mean mm), near hood out of the far's wall (most mm, n > 3 mm): %s -> %s" % (L, ap0, ap1))
        if ap1[0] > NEAR * 1000:
            fails.append((L, "far hood off the near hood", ap1[0]))
        for k in before:
            if k.startswith(sm.GATE) and not k.endswith("+look"):
                if any(after[k][i + 1] > max(before[k][i + 1], lod0[k][i + 1]) + sm.MORE_OUT * 2 for i in (2, 4)):
                    fails.append((L, k, [round(float(x), 1) for x in before[k]], [round(float(x), 1) for x in after[k]],
                                  "LOD0", [round(float(x), 1) for x in lod0[k]], c_new.where.get(k)))
        _write(j, binb, hood, {'POSITION': hood.p, 'NORMAL': hood.nrm, 'TANGENT': tan, 'WEIGHTS_0': hood.w, 'JOINTS_0': hood.jn})
        _write(j, binb, coat, {'POSITION': coat.p, 'WEIGHTS_0': coat.w, 'JOINTS_0': coat.jn})
        j['meshes'][hood.mi].setdefault('extras', {})['lodfix'] = 1
    for f in fails:
        print("LODFIX worse:", f)
    if fails and not o["force"]:
        raise SystemExit("LODFIX: %d checks got worse; nothing written" % len(fails))
    if o["dry"]:
        print("LODFIX: dry run, nothing written")
        return
    glb = glb_splice.build(j, bytes(binb))
    dst = o["out"] or o["glb"]
    if dst == o["glb"]:
        glb_splice.write_safe(dst, glb)
    else:
        with open(dst, "wb") as f:
            f.write(glb)
    print("LODFIX wrote", dst, len(glb) // 1024, "KB; levels", todo)


if __name__ == "__main__":
    main()
