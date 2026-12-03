"""wanderer_legs.py: his legs under the robe made new (2 Dec, late; PROBLEMS W96: "the legs' meshes are 133-triangle tubes").
What they were: G_ThighL/R and G_ShinL/R, MakeHuman's legs grown and cut 4.5x by the export's reduction (599 -> 133 triangles), a
faceted tube from the hip to the boot with its texels in five strips of the cloth atlas. They show where the robe parts or lifts:
in the saddle (shins and boots in the stirrups), a sprint, a strafe, the heavy cast's lunge.

Made here, on the old legs' own line (the mesh stands straight down at x 0.11, its centre read off the old tube at each height; the
bones' pivots lie off it, as before) and at the old radii (the cloth's colliders and the skirt were fitted to them):
  * the trousers (G_Thigh*): wool from over the hip joint, closed at the top under the coat, down to a hand under the knee where
    they are tucked into the wraps; fuller at the seat, a soft kneecap in front and the cloth bunched in folds behind the knee,
    three long folds down the thigh and a side seam; 16 round x 32 rings;
  * the wraps (G_Shin*): puttee bands wound in a spiral from under the knee into the boot (each band rounded, a groove where one
    overlaps the next), a rolled top edge; 20 round x 42 rings;
  * their texels: the clean middle of the old legs' own atlas strips (the trousers' plain grey, the wraps' cream; WandererLook
    dyes them charcoal and dark brown in the game), laid in four mirrored gores round the leg (no seam to see), unstretched;
  * weights: the upper leg, handed to the hips over the joint, to the lower leg across the knee (over 11 cm, as a trouser leg
    bends); the wraps the lower leg's, and the boot's own weights where they go into it (they move as the boot does);
  * one level (the glb has no levels of the legs; build() makes them too if G_<leg>_LOD1/2 are ever added); reduce_lib.KEEP
    keeps them whole.
Idempotent (clothfix_legs on each mesh). Run by wanderer_aaa.py --stage legs (exported alone and spliced into the shipped glb)."""
import math

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

VERSION = 1
WEAVE_TILE = 0.30            # m: the linen weave's tile on UV2 (wanderer_skirt.WEAVE_TILE)
# the old legs' clean texels (u0, u1, v0, v1): the middle of each leg's widest atlas strip, under the baked marks at its ends
UV_THIGH = (0.675, 0.702, 0.597, 0.680)
UV_SHIN = (0.837, 0.855, 0.722, 0.755)
GORES = 4                    # mirrored gores of texels round a leg
THIGH = {"z": (0.405, 1.012), "seg": 16, "rings": 32}
SHIN = {"z": (0.115, 0.478), "seg": 20, "rings": 42}
STEP = {"": 1, "_LOD1": 2, "_LOD2": 4}
KNEE_Z = 0.535               # the knee's joint (LeftLowerLeg's head)
PITCH = 0.064                # m: a wrap's band, down the leg (one turn)


def _old_line(ob):
    """the old leg's centre and its two radii (x across him, y front-back) at each height, from its own vertices"""
    mw = ob.matrix_world
    W = [mw @ v.co for v in ob.data.vertices]
    out = []
    zs = sorted(w.z for w in W)
    z0, z1 = zs[0], zs[-1]
    n = 24
    for i in range(n + 1):
        z = z0 + (z1 - z0) * i / n
        sl = [w for w in W if abs(w.z - z) < 0.025]
        if len(sl) < 4:
            continue
        cx = sum(w.x for w in sl) / len(sl)
        cy = sum(w.y for w in sl) / len(sl)
        out.append((z, cx, cy, max(abs(w.x - cx) for w in sl), max(abs(w.y - cy) for w in sl)))
    # the old tube's slices are noisy (its facets: +-5 mm from one to the next, which drew as lumps): each of the centre and the
    # two radii is fitted by a quadratic in z (least squares)
    import numpy as np
    A = np.array(out)
    fit = [np.polyval(np.polyfit(A[:, 0], A[:, i], 2), A[:, 0]) for i in range(1, 5)]
    return [(float(A[j, 0]),) + tuple(float(f[j]) for f in fit) for j in range(len(out))]


def _at(line, z):
    """the old line at height z (clamped at its ends)"""
    if z <= line[0][0]:
        return line[0][1:]
    for a, b in zip(line, line[1:]):
        if z <= b[0]:
            t = (z - a[0]) / max(b[0] - a[0], 1e-6)
            return tuple(a[i] + (b[i] - a[i]) * t for i in range(1, 5))
    return line[-1][1:]


def _ss(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def _thigh_r(z, ph, side):
    """the trouser's radius bump at height z and angle ph (0 = his outside, pi/2 = front): folds, kneecap, the bunch behind the knee"""
    front = math.sin(ph)                               # +1 front, -1 back
    out = math.cos(ph)                                 # +1 his outside
    d = 0.0
    k = math.exp(-((z - (KNEE_Z + 0.01)) / 0.045) ** 2)
    d += 0.008 * max(front, 0.0) ** 2 * k              # the kneecap under the wool
    kb = math.exp(-((z - (KNEE_Z + 0.005)) / 0.06) ** 2)
    d += 0.008 * max(-front, 0.0) ** 1.5 * kb * (0.5 + 0.5 * math.sin((z - KNEE_Z) * 2.0 * math.pi / 0.032 + 3.0 * ph))
    up = _ss(KNEE_Z + 0.05, KNEE_Z + 0.25, z) * (1.0 - _ss(0.86, 0.98, z))
    d += 0.0042 * math.sin(3.0 * ph + 0.9 + 3.5 * z) * up          # three long folds down the thigh
    d += 0.0012 * math.exp(-((ph % (2 * math.pi) - 0.0) / 0.12) ** 2)  # the side seam (outside), a welt
    d += 0.004 * max(-front, 0.0) * _ss(0.80, 0.95, z)              # fuller over the seat
    lo = _ss(0.405, 0.50, z)                                         # tapered into the wraps' top
    return d * lo, lo


def _wrap_r(z, ph):
    """the wraps' radius bump: a band wound in a spiral (rounded, a groove where it overlaps the next), a rolled top"""
    s = ((z + ph / (2.0 * math.pi) * PITCH) / PITCH) % 1.0
    band = 0.0028 * math.sin(math.pi * s) ** 0.6 - 0.0018 * math.exp(-((s - 0.04) / 0.05) ** 2)
    top = 0.0035 * math.exp(-((z - (SHIN["z"][1] - 0.012)) / 0.009) ** 2)
    return band + top


def build(side, tag=""):
    """G_Thigh<side><tag> and G_Shin<side><tag> made new; returns their triangle counts"""
    s = side[0]
    sign = 1.0 if s == "L" else -1.0                   # his left is +x in the blend
    old_t = bpy.data.objects["G_Thigh%s" % s]
    old_s = bpy.data.objects["G_Shin%s" % s]
    line_t = old_t.get("legs_line") or None
    if line_t is None:
        line_t = _old_line(old_t)
        line_s = _old_line(old_s)
    else:
        line_t = [tuple(r) for r in old_t["legs_line"]]
        line_s = [tuple(r) for r in old_s["legs_line"]]
    boot = bpy.data.objects["G_Boot%s" % s]
    bw = boot.matrix_world
    BW = [bw @ v.co for v in boot.data.vertices]
    btree = BVHTree.FromPolygons(BW, [list(p.vertices) for p in boot.data.polygons])
    bnames = [g.name for g in boot.vertex_groups]
    out = {}
    for part, spec, line in (("Thigh", THIGH, line_t), ("Shin", SHIN, line_s)):
        ob = bpy.data.objects.get("G_%s%s%s" % (part, s, tag))
        if ob is None:
            continue
        step = STEP[tag]
        n = spec["seg"] // step
        nr = spec["rings"] // step
        z0, z1 = spec["z"]
        zs = [z0 + (z1 - z0) * j / nr for j in range(nr + 1)]
        ob.vertex_groups.clear()
        gi = {}

        def group(name):
            if name not in gi:
                gi[name] = ob.vertex_groups.new(name=name).index
            return gi[name]
        bm = bmesh.new()
        dl = bm.verts.layers.deform.verify()
        uvl = bm.loops.layers.uv.new("UVMap")
        uv2 = bm.loops.layers.uv.new("UV2")
        inv = ob.matrix_world.inverted()
        V, P = [], []
        for z in zs:
            cx, cy, rx, ry = _at(line, z)
            row, prow = [], []
            for k in range(n):
                ph = 2.0 * math.pi * k / n                 # 0 = his outside, pi/2 = his front (-y in the blend)
                if part == "Thigh":
                    d, lo = _thigh_r(z, ph, s)
                    rxx = rx * (0.86 + 0.14 * lo) + d
                    ryy = ry * (0.86 + 0.14 * lo) + d
                else:
                    d = _wrap_r(z, ph)
                    rxx, ryy = rx + d, ry + d
                p = Vector((cx + sign * math.cos(ph) * rxx, cy - math.sin(ph) * ryy, z))
                x = bm.verts.new(inv @ p)
                acc = {}
                if part == "Thigh":
                    wl = 1.0 - _ss(KNEE_Z - 0.06, KNEE_Z + 0.05, z)
                    wh = 0.45 * _ss(0.90, 1.012, z)
                    acc[side + "LowerLeg"] = wl
                    acc[side + "UpperLeg"] = (1.0 - wl) * (1.0 - wh)
                    acc["Hips"] = (1.0 - wl) * wh
                else:
                    wb = 1.0 - _ss(0.17, 0.25, z)          # into the boot: the boot's own weights there
                    acc[side + "LowerLeg"] = 1.0 - wb
                    if wb > 0.0:
                        loc, _n, fi, _d = btree.find_nearest(p)
                        vs = boot.data.polygons[fi].vertices
                        sub = {}
                        for i in vs:
                            wk = 1.0 / max((BW[i] - loc).length, 1e-5)
                            for g in boot.data.vertices[i].groups:
                                sub[bnames[g.group]] = sub.get(bnames[g.group], 0.0) + g.weight * wk
                        tot = sum(sub.values()) or 1.0
                        for g, w in sub.items():
                            acc[g] = acc.get(g, 0.0) + wb * w / tot
                tot = sum(acc.values()) or 1.0
                for g, w in acc.items():
                    if w / tot > 0.004:
                        x[dl][group(g)] = w / tot
                row.append(x)
                prow.append(p)
            V.append(row)
            P.append(prow)
        u0, u1, v0, v1 = UV_THIGH if part == "Thigh" else UV_SHIN
        # along the leg: arc length (texels unstretched); round it: GORES mirrored gores
        along = [0.0]
        for j in range(1, len(zs)):
            along.append(along[-1] + (P[j][0] - P[j - 1][0]).length)
        circ = sum((P[len(zs) // 2][k] - P[len(zs) // 2][(k + 1) % n]).length for k in range(n))
        gore = circ / GORES                                 # m round a gore
        vk = (u1 - u0) / gore                                # texels per m round a gore, taken along the leg too (square texels)
        span = v1 - v0

        def uv(j, k):
            g = k * GORES / n                                # gores along the ring (0..GORES)
            f = g % 2.0
            f = f if f <= 1.0 else 2.0 - f                   # mirrored
            t = (along[j] * vk) % (2.0 * span)
            t = t if t <= span else 2.0 * span - t           # mirrored down the leg too (the strip is shorter than the leg)
            return (u0 + f * (u1 - u0), v0 + t)
        for j in range(len(zs) - 1):
            for k in range(n):
                k2 = (k + 1) % n
                f = bm.faces.new((V[j][k], V[j][k2], V[j + 1][k2], V[j + 1][k]))
                kk2 = k + 1                                   # (the seam's last column reads gore n, not 0)
                for l, (jj, kk) in zip(f.loops, ((j, k), (j, kk2), (j + 1, kk2), (j + 1, k))):
                    l[uvl].uv = uv(jj, kk)
                    w = P[jj][kk % n]
                    l[uv2].uv = ((w.x + 0.6 * w.y) / WEAVE_TILE, w.z / WEAVE_TILE)
        # the top closed (the trousers under the coat; the wraps' bottom inside the boot): a fan to the ring's middle
        for j, up in ((len(zs) - 1, True), (0, False)):
            if part == "Shin" and up:
                continue
            ring = V[j]
            c = sum(P[j], Vector()) / n
            if up:
                c.z += 0.008
            cv = bm.verts.new(inv @ c)
            for g, w in ring[0][dl].items():
                cv[dl][g] = w
            for k in range(n):
                a, b = ring[k], ring[(k + 1) % n]
                f = bm.faces.new((a, b, cv) if not up else (b, a, cv))
                for l in f.loops:
                    l[uvl].uv = uv(j, k)
                    w = inv.inverted() @ l.vert.co
                    l[uv2].uv = ((w.x + 0.6 * w.y) / WEAVE_TILE, w.z / WEAVE_TILE)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        mats = list(ob.data.materials)
        me = ob.data
        bm.to_mesh(me)                                       # (not clear_geometry(): it takes the vertex groups' names with it)
        bm.free()
        for i, m in enumerate(mats):
            if i >= len(me.materials):
                me.materials.append(m)
        for p in me.polygons:
            p.use_smooth = True
            p.material_index = 0
        me.update()
        ob["clothfix_legs"] = VERSION
        out[ob.name] = sum(len(p.vertices) - 2 for p in me.polygons)
    return out


def run():
    out = {}
    for side in ("Left", "Right"):
        s = side[0]
        if int(bpy.data.objects["G_Thigh%s" % s].get("clothfix_legs", 0)) >= VERSION:
            print("WA legs: G_Thigh%s / G_Shin%s already made" % (s, s))
            continue
        # the old line read once from the old full meshes, kept on them (the levels are built after the full mesh is replaced)
        for part in ("Thigh", "Shin"):
            o = bpy.data.objects["G_%s%s" % (part, s)]
            o["legs_line"] = [list(r) for r in _old_line(o)]
        for tag in ("_LOD1", "_LOD2", ""):
            out.update(build(side, tag))
    print("WA legs:", out)
    return out
