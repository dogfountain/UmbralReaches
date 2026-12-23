"""The secrets' built structures (core/life/secrets/site_fen.gd, site_rim.gd), modelled in lore_props.py's prop pipeline (parts
`<Name>__<set>`, the tone in the vertex colour, chamfered worn stones, no coplanar faces). The kit boxes they replace stay as the colliders
(their visuals are off); every puzzle node, trigger and walk path is where it was.

  art/models/props/ss_barrow.glb    THE UPTURNED BARROW: the stone passage (coursed dry walls, capstones), the corbelled chamber, the bier,
                                    the facade's jambs, revetment and lintel, the paved floor, the turfed mound. Origin (BARROW.x, ground, BARROW.y):
                                    the passage mouth at x -3.8, the chamber x 1.2..4.2, y up, game z across (Blender y = -z)
  art/models/props/ss_crypt.glb     CORVIN'S CRYPT: the plinth (sunk to -2.5), the steps up out of the water on the west, the walls of dressed
                                    blocks with the arched door in the west gable, buttresses, the slate gable roof with its ridge and finial, the
                                    shelf. Origin (CRYPT.x, floor y -0.5, CRYPT.y)
  art/models/props/ss_tower.glb     THE FALLEN BELLS' TOWER: the floor, the four ruined walls (west with the doorway and its cracked lintel, north and
                                    south tall, east thrown down), the standing corners' quoins. Origin (TOWER.x, floor y, TOWER.y); the pier
                                    heights are the table in site_rim.gd

  tools/blender/run.sh secret_sites.py -- [--only a,b] [--preview DIR] [--export]
"""
import math
import os
import sys
import random

import bpy
import bmesh
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lore_props as LP                      # noqa: E402
import props_stones as ps                    # noqa: E402

if "slate" not in ps.SETS:
    ps.SETS.append("slate")
ps.TILE["slate"] = 1.2
Mk, pillow, sweep, beam, put = LP.Mk, LP.pillow, LP.sweep, LP.beam, LP.put
V = Vector


def G(x, y, z):
    """Game (x, y up, z) -> Blender (x, -z, y)."""
    return V((x, -z, y))


def course_wall(mk, a, b, y0, y1, thick, courses, per, seed, st="stone", jit=0.012, bev=0.03, closed=False):
    """Worn stones in courses along the game-plane line a -> b ((x, z) pairs), between heights y0 and y1."""
    r = random.Random(seed)
    ax, az = a
    bx, bz = b
    L = math.hypot(bx - ax, bz - az)
    ang = math.atan2(-(bz - az), bx - ax)                       # Blender plane angle
    dx, dz = (bx - ax) / L, (bz - az) / L
    ch = (y1 - y0) / courses
    for c in range(courses):
        cuts = [0.0] + sorted(r.uniform(0.15, 0.85) * (1 if per > 1 else 0) for _ in range(per - 1)) + [1.0]
        if c % 2:
            cuts = [0.0] + sorted(min(0.95, max(0.05, (i + 0.5 + r.uniform(-0.25, 0.25)) / per)) for i in range(per - 1)) + [1.0]
        else:
            cuts = [i / per + r.uniform(-0.12, 0.12) / per * (0 < i < per) for i in range(per + 1)]
        for i in range(per):
            t0, t1 = cuts[i], cuts[i + 1]
            tm = (t0 + t1) / 2
            w = (t1 - t0) * L
            hh = ch * r.uniform(0.9, 1.0)
            cx = ax + dx * L * tm + r.uniform(-jit, jit)
            cz = az + dz * L * tm + r.uniform(-jit, jit)
            pillow(mk, G(cx, y0 + ch * c + ch / 2, cz), (max(w - 0.02, 0.1), thick + r.uniform(-0.03, 0.03), hh), ang + r.uniform(-0.04, 0.04), r.randrange(99999), bev, 0.01, st,
                   chip=0.015, tilt=(r.uniform(-0.03, 0.03), r.uniform(-0.04, 0.04)), lite=not closed)


def slab(mk, c, size, yaw, seed, st="hewn", bev=0.04, tilt=None):
    """A dressed block: c = game centre, size = game (x, y, z), yaw = game rotation about y."""
    pillow(mk, G(*c), (size[0], size[2], size[1]), yaw, seed, bev, 0.006, st, chip=0.01, tilt=tilt, lite=False)


def mound(mk, c, r_xyz, seed):
    res = bmesh.ops.create_icosphere(mk.bm, subdivisions=3, radius=1.0)
    for v in res["verts"]:
        p = v.co.copy()
        k = 1.0 + 0.1 * LP.fbm(p * 2.0 + V((seed, 1, 2)), 3)
        v.co = G(c[0] + p.x * r_xyz[0] * k, c[1] + max(p.z, -0.35) * r_xyz[2] * k, c[2] + p.y * r_xyz[1] * k)
    LP.face_set(mk, list({f for v in res["verts"] for f in v.link_faces}), "stone", LP.TAG_EARTH)


def barrow():
    mk = Mk(1100, "stone")
    r = random.Random(1101)
    x0, x1, x2 = -3.8, 1.2, 4.2
    slab(mk, ((x0 - 0.2 + x2) / 2, 0.06 - 0.23, 0), (x2 - x0 + 0.2, 0.46, 1.7), 0.0, 1102, "hewn", 0.03)               # the paved passage floor
    slab(mk, ((x1 + x2) / 2, 0.06 - 0.23, 0), (x2 - x1, 0.46, 3.2), 0.0, 1103, "hewn", 0.03)
    for s in (-1.0, 1.0):
        course_wall(mk, (x0, s * 1.0), (x1, s * 1.0), 0.0, 2.0, 0.4, 3, 4, 1110 + int(s))                                # the passage's dry walls
        course_wall(mk, (x1 - 0.2, s * 1.75), (x2 + 0.2, s * 1.75), 0.0, 2.4, 0.4, 3, 2, 1112 + int(s))                  # the chamber's sides
        slab(mk, (x1, 1.2, s * 1.35), (0.4, 2.4, 0.5), 0.0, 1114 + int(s), "stone")                                       # its jambs
    xx = x0 - 0.2
    k = 0
    while xx < x1:                                                                                                       # capstones
        w = r.uniform(0.8, 1.2)
        slab(mk, (xx + w / 2, 2.18, 0), (w - 0.04, 0.36, 2.6), r.uniform(-0.06, 0.06), 1120 + k, "hewn", 0.04)
        xx += w
        k += 1
    course_wall(mk, (x2 + 0.2, -1.95), (x2 + 0.2, 1.95), 0.0, 2.4, 0.4, 3, 3, 1130)                                      # the back wall
    for i in range(3):                                                                                                   # the corbelled roof
        inset = 0.3 * i
        slab(mk, ((x1 + x2) / 2, 2.5 + 0.28 * i + 0.15, 0), (x2 - x1 + 0.6 - inset * 2, 0.3, 3.9 - inset * 2), 0.0, 1140 + i, "hewn", 0.035)
    slab(mk, ((x1 + x2) / 2 + 0.2, 0.35, 0), (2.1, 0.7, 0.9), 0.0, 1145, "hewn", 0.05)                                  # the bier
    for s in (-1.0, 1.0):                                                                                                # the facade
        slab(mk, (x0 - 0.1, 1.15, s * 1.0), (0.6, 2.3, 0.55), 0.0, 1150 + int(s), "stone")
        for j in range(4):
            hh = 1.9 - 0.32 * j
            slab(mk, (x0 + 0.1 + 0.3 * j, hh / 2, s * (1.6 + 0.85 * j)), (0.6, hh, 0.85), s * 0.25 * j, 1160 + j + int(s) * 7, "stone", 0.05)
    slab(mk, (x0 - 0.1, 2.45 + 0.0, 0), (0.7, 0.45, 3.0), 0.0, 1170, "hewn", 0.05)                                       # the trilithon's lintel
    mound(mk, (2.2, -0.65, 0), (5.8, 4.4, 4.6), 5)   # over the whole stone roof
    return mk, 1.2


def crypt():
    mk = Mk(1200, "hewn")
    hx, hz, wh = 1.9, 2.4, 2.9
    slab(mk, (0, -1.25, 0), (5.5, 2.5, 6.3), 0.0, 1201, "hewn", 0.06)                                                    # the plinth's core, sunk
    # (2 Dec, the plinth read as a plain box: dressed facing in two courses of long blocks round the core, a projecting coping
    # course of slabs at the top, a battered footing course at the water line)
    rp = random.Random(1270)
    for ci, (y0, y1, proud) in enumerate(((-1.25, -0.75, 0.1), (-0.75, -0.3, 0.05), (-0.3, 0.0, 0.1))):
        for (ax_, az_, bx_, bz_) in ((-2.75, -3.15, 2.75, -3.15), (2.75, -3.15, 2.75, 3.15), (2.75, 3.15, -2.75, 3.15), (-2.75, 3.15, -2.75, -3.15)):
            L_ = math.hypot(bx_ - ax_, bz_ - az_)
            dx_, dz_ = (bx_ - ax_) / L_, (bz_ - az_) / L_
            nx_, nz_ = dz_, -dx_                                                                                         # outward
            t = -proud
            while t < L_ + proud - 0.05:
                ln = min(rp.uniform(0.9, 1.5) if ci != 2 else rp.uniform(0.7, 1.1), L_ + proud - t)
                m = t + ln / 2
                cx_ = ax_ + dx_ * m + nx_ * (proud - 0.12)
                cz_ = az_ + dz_ * m + nz_ * (proud - 0.12)
                yaw = math.atan2(-dz_, dx_)
                slab(mk, (cx_, (y0 + y1) / 2, cz_), (ln - 0.025, y1 - y0 - 0.02, 0.3), yaw, rp.randrange(99999), "hewn", 0.035)
                t += ln
    for i in range(3):                                                                                                   # the steps up out of the water
        sy = -0.14 * (i + 1)
        slab(mk, (-3.05 - 0.38 * i, (sy - 2.5) / 2, 0), (0.4, sy + 2.5, 2.2), 0.0, 1202 + i, "hewn", 0.03)
    for s in (-1.0, 1.0):
        course_wall(mk, (-hx - 0.2, s * hz), (hx + 0.2, s * hz), 0.0, wh, 0.4, 5, 3, 1210 + int(s), "hewn", 0.006, 0.03, closed=True)
        for sx in (-1.2, 1.2):
            slab(mk, (sx, 0.9, s * (hz + 0.3)), (0.5, 1.8, 0.4), 0.0, 1215 + int(s + sx * 3), "hewn", 0.04)             # the buttresses
    course_wall(mk, (hx, -hz), (hx, hz), 0.0, wh, 0.4, 5, 3, 1220, "hewn", 0.006, 0.03, closed=True)                                  # the east wall
    # the west gable: jambs either side of the arched door (1.3 half width, springing at 1.5), voussoirs, the fill over it
    for s in (-1.0, 1.0):
        course_wall(mk, (-hx, s * 1.3), (-hx, s * hz), 0.0, 1.5, 0.4, 3, 1, 1225 + int(s), "hewn", 0.004, 0.03, closed=True)
        course_wall(mk, (-hx, s * 1.3), (-hx, s * hz), 1.5, wh, 0.4, 3, 1, 1228 + int(s), "hewn", 0.004, 0.03, closed=True)
    for j in range(7):                                                                                                   # the arch's voussoirs
        a = math.pi * (j + 0.5) / 7
        cz = -math.cos(a) * 1.3
        cy = 1.5 + math.sin(a) * 0.9
        slab(mk, (-hx, cy, cz), (0.42, 0.3, 0.34), 0.0, 1231 + j, "hewn", 0.03, tilt=(0.0, 0.0))
    slab(mk, (-hx, 2.45, 0), (0.4, 0.9, 2.2), 0.0, 1240, "hewn", 0.03)                                                   # over the arch
    # the walls' rubble core behind the dressed faces (1 Dec, the model eye review: the chamfered blocks' ends left diamond holes
    # through every wall between the courses)
    for s in (-1.0, 1.0):
        slab(mk, (0, wh / 2 - 0.03, s * hz), (2 * hx + 0.3, wh - 0.02, 0.26), 0.0, 1241 + int(s), "hewn", 0.01)      # (2 Dec: down into the plinth)
        slab(mk, (-hx, wh / 2 - 0.03, s * (1.36 + hz) / 2), (0.26, wh - 0.02, hz - 1.36), 0.0, 1243 + int(s), "hewn", 0.01)
    slab(mk, (hx, wh / 2 - 0.03, 0), (0.26, wh - 0.02, 2 * hz), 0.0, 1245, "hewn", 0.01)
    rise = 1.5
    slope = math.atan2(rise, hz + 0.35)
    ln = math.hypot(rise, hz + 0.35)
    for s in (-1.0, 1.0):                                                                                                # the slate gable roof
        for k in range(5):
            f = (k + 0.5) / 5
            vs = pillow(mk, V((0, 0, 0)), (2 * hx + 0.7, ln / 5 * 1.4, 0.1), 0.0, 1250 + k, 0.02, 0.006, "slate", lite=False)   # (closed, 1 Dec: open slivers)
            cz = s * (hz + 0.35) * (1 - f)
            cy = wh + rise * f + 0.05 + 0.03 * k                                                                        # (2 Dec: courses not coplanar)
            put(mk, vs, Matrix.Translation(G(0, cy, cz)) @ Matrix.Rotation(s * slope, 4, 'X'))
    beam(mk, G(-hx - 0.35, wh + rise + 0.1, 0), G(hx + 0.35, wh + rise + 0.1, 0), 0.22, 0.22, "hewn", 1260, None, 6, 0.55)
    for sx in (-1.0, 1.0):                                                                                               # the gable triangles
        # (2 Dec: five-sided, its rakes up under the slates (a wedge of sky showed at each eave) and its foot sunk into the
        # wall's top course)
        rf = wh + rise * (1.0 - hz / (hz + 0.35)) + 0.07                                                            # (into the slates: level with their underside the flicker pass dropped their faces)
        tri = [G(sx * hx, wh - 0.15, -hz), G(sx * hx, wh - 0.15, hz), G(sx * hx, rf, hz), G(sx * hx, wh + rise - 0.05, 0), G(sx * hx, rf, -hz)]
        t2 = [v + V((sx * 0.2, 0, 0)) for v in tri]
        mk.cur = "hewn"
        mk.loft([tri, t2] if sx > 0 else [t2, tri], top=True, bot=True, hull=False)
    slab(mk, (-hx - 0.05, wh + rise + 0.35, 0), (0.2, 0.7, 0.14), 0.0, 1262, "hewn", 0.02)                              # the finial
    slab(mk, (hx - 0.45, 0.5, 0), (0.6, 1.0, 2.6), 0.0, 1263, "hewn", 0.04)                                              # the shelf
    return mk, 1.0


TOWER_H = [[4.0, 5.4, 0.0, 0.0, 5.0, 3.6], [4.4, 6.0, 6.2, 5.6, 6.1, 3.9], [3.2, 4.3, 4.0, 4.5, 3.4, 2.6], [0.9, 1.2, 0.6, 1.1, 0.8, 1.3]]   # = site_rim.gd TOWER_H
TOWER_N = [(-1, 0), (0, -1), (0, 1), (1, 0)]


def tower_base():
    """The floor, the cracked lintel and the standing corners' quoins (the walls are coursed masonry: tower_walls)."""
    mk = Mk(1300, "stone")
    h = 2.3
    slab(mk, (0, -0.44, 0), (2 * h, 1.12, 2 * h), 0.0, 1302, "hewn", 0.05)
    slab(mk, (-(h - 0.35), 2.55, 0), (0.8, 0.4, 1.9), 0.06, 1310, "hewn", 0.04)
    for sx, sz in ((-1, -1), (-1, 1)):
        for j in range(6):
            w = 0.62 if j % 2 == 0 else 0.48
            d = 0.62 if j % 2 == 1 else 0.48
            slab(mk, (sx * (h - 0.1), 0.45 + j * 0.8, sz * (h - 0.1)), (w, 0.38, d), 0.0, 1320 + j + (3 if sz > 0 else 0), "hewn", 0.04)
    return mk, 1.3


def tower_walls():
    """The four ruined walls as coursed masonry (masonry_lib: a rubble core and facing stones in staggered courses with varied lengths, recessed
    joints, the broken top following the pier heights, the doorway cut through the west wall)."""
    import masonry_lib as ML
    M = ML.Mason(seed=77)
    h = 2.3
    rnd = random.Random(78)
    for wi, (nx, nz) in enumerate(TOWER_N):
        c = (nx * (h - 0.35), nz * (h - 0.35))
        al = (-nz, nx)
        a_g = (c[0] - al[0] * h, c[1] - al[1] * h)
        b_g = (c[0] + al[0] * h, c[1] + al[1] * h)
        A, B = G(a_g[0], 0, a_g[1]), G(b_g[0], 0, b_g[1])
        F = ML.Flat((A.x, A.y), (B.x, B.y), 0.0)
        hs = TOWER_H[wi]
        pw = 2 * h / 6

        def solid(u, v, hs=hs, wi=wi, pw=pw):
            i = min(5, max(0, int(u / pw)))
            if wi == 0 and 2 <= i <= 3:
                return False                                         # the doorway
            return v < hs[i] + 0.12 * math.sin(u * 7.0)
        M.wall(F, 0.35, 6.6, solid, rnd, ch=0.5, blk=(0.55, 1.3), skip_below=0.0)
    return M.objects("SsTower")


def block(i):
    """A worn dressed block, unit 1 x 1 x 1 centred: eased edges, a hair of bulge, chipped corners. The game scales it to a box's size and draws it
    with a world-triplanar stone (GroundedKit.blocks), so the grain never stretches."""
    mk = Mk(1400 + i, "hewn")
    r = mk.r
    rings = [LP.oct_ring(r, 0, 0, z, w, w, 0.09 + 0.02 * i, 0.012, 0.0, None, 0.02 if z > 0 else 0.0) for z, w in ((-0.5, 0.86), (-0.44, 0.97), (-0.1, 1.0), (0.1, 1.0), (0.44, 0.97), (0.5, 0.88))]
    mk.loft(rings, bot=True, hull=False)
    LP.jitter(mk, list(mk.bm.verts), 0.012, 3.0, i)
    return mk, 1.0


def plank(i):
    """A worn timber beam/plank, unit 1 x 1 x 1 centred: eased edges, a little bow, split ends (drawn with world-triplanar timber)."""
    mk = Mk(1500 + i, "timber")
    r = mk.r
    rings = [LP.oct_ring(r, 0, 0, z, w, w, 0.07 + 0.02 * i, 0.01, 0.0, None, 0.015 if z > 0 else 0.0) for z, w in ((-0.5, 0.88), (-0.46, 0.98), (-0.1, 1.0), (0.1, 1.0), (0.46, 0.98), (0.5, 0.9))]
    mk.loft(rings, bot=True, hull=False)
    LP.jitter(mk, list(mk.bm.verts), 0.01, 3.0, 10 + i)
    return mk, 1.0


for _i in range(3):
    LP.reg("ss_plank_%s" % "abc"[_i], (lambda i=_i: plank(i)), (), 60.0)

for _i in range(3):
    LP.reg("ss_block_%s" % "abc"[_i], (lambda i=_i: block(i)), ("hewn",), 60.0)

for _n, _f in (("ss_barrow", barrow), ("ss_crypt", crypt), ("ss_tower_base", tower_base)):
    LP.reg(_n, _f, ("stone",), 55.0)

if __name__ == "__main__":
    for nm in (LP.ONLY or [n for n in LP.REG if n.startswith("ss_") and n != "ss_oak"]):
        ps.reset()
        b = LP.build(nm)
        meshes = b["objs"]
        if nm == "ss_tower_base":
            meshes = meshes + tower_walls()
        print("TRIS %-12s %5d  parts %s" % (nm, ps.tri_total(meshes), [o.name for o in meshes]))
        if LP.DO_EXPORT:
            ps.export(meshes + b["empties"], os.path.join(ps.PROPS, nm.replace("_base", "") + ".glb"))
        if LP.PREVIEW:
            pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
            LP.preview(nm.replace('_base', ''), meshes, sum(pts, Vector()) / len(pts))
