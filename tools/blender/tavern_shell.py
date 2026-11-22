"""THE HOLLOW LANTERN's shell (core/world/tavern.gd), modelled once instead of ~2,300 kit boxes: the dressed stone ground storey with
its quoins, plinth, string course, lintels, sills, leaded lights and plank door; the jettied timber upper storey (joist ends,
dragon posts, close studding, braces, plaster panels, window frames); the slate roof (cut slates in courses, ridge, verge boards,
king posts, brackets); the chimney stack and pots; the ceiling slab.

  tools/blender/run.sh tavern_shell.py -- [--preview DIR] [--no-export]

  art/models/tavern_shell.glb   Tavern__stone / __daub / __timber / __iron / __slate, and Tavern-colonly (the walls with the
                                 window and door gaps, the door leaf, the ceiling slab, the roof, the chimney: the old kit's solids)
Frame: origin at the building's footprint centre (world 18, 30.2) at the floor's top (world y -0.7); Blender (x, y, z) = the game's
local (x, -z, y). Every dimension is the code's (tavern.gd: X0 10, X1 26, Z0 25.6, Z1 34.8, T 0.55, H1 3.0, JET 0.35, H2 2.6, door 1.6 x 2.6
at x 17.6, the openings as listed there). The kit keeps the ground-dependent parts (the foundation, the floor, the porch and its
steps, the chimney's foot, the yard wall), the interior, the lit window panes, the lamp post, the sign and the barrels.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Vector, Matrix
import polish_lib as PL
import r37_west as W
import masonry_lib as ML

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""
EXPORT = "--no-export" not in args

OX, OY, OZ = 18.0, -0.7, 30.2
X0, X1, Z0, Z1 = 10.0, 26.0, 25.6, 34.8
FY, T, H1, JET, H2 = -0.7, 0.55, 3.0, 0.35, 2.6
DOOR_X, DOOR = 17.6, (1.6, 2.6)
CHIM = (26.0, 29.4, 27.1, 31.0)
RND = random.Random(7341)


def B(v):
    """world (game) point -> the model's Blender frame."""
    return Vector((v[0] - OX, -(v[2] - OZ), v[1] - OY))


def D(v):
    """world direction -> Blender."""
    return Vector((v[0], -v[2], v[1]))


UP = Vector((0, 1, 0))


# ------------------------------------------------------------------------------------------ colour

def col_stone(co):
    t = W.tone_for("stone", co, Vector((0, 0, 0.3)), True)
    v = 0.92 + 0.12 * (W.fbm(co * 2.1 + Vector((3, 1, 2)), 2) - 0.5)
    return (min(t[0] * v, 1.0), min(t[1] * v, 1.0), min(t[2] * v, 1.0), 1.0)


def col_daub(co):
    damp = 1.0 - 0.28 * (1.0 - W.smoothstep(0.0, 2.2, co.z)) if co.z < 3.0 else 1.0
    soot = 0.12 * W.smoothstep(0.5, 1.0, W.fbm(co * 0.9, 2))
    v = (0.92 + 0.1 * (W.fbm(co * 1.7 + Vector((1, 4, 2)), 2) - 0.5)) * damp * (1.0 - soot)
    return (v, v * 0.94, v * 0.82, 1.0)


def col_timber(co):
    t = W.tone_for("timber", co, Vector((0, 0, 0.3)), True)
    return (t[0], t[1], t[2], 1.0)


def col_iron(co):
    v = 0.5 + 0.1 * W.fbm(co * 3.0, 2)
    return (v, v * 0.97, v * 0.94, 1.0)


def col_slate(co):
    v = 0.62 + 0.3 * (W.fbm(co * 1.3 + Vector((2, 5, 1)), 2) - 0.4) + 0.08 * RND.random()
    return (v * 0.92, v * 0.96, v, 1.0)


COL = {"hewn": col_stone, "daub": col_daub, "timber": col_timber, "iron": col_iron, "slate": col_slate}


# ------------------------------------------------------------------------------------------ boxes

P = PL.CP()


def obox(key, c, ex, ey, ez, size, bevel=0.0, warp=0.0):
    """A box centred at world `c`, its local axes the world vectors ex, ey, ez (orthonormal; ey up for an upright box), `size` along each.
    Bevelled (one segment) and a little warped when asked: a dressed block, not a cuboid."""
    bm = P.of(key)
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    cx, cy, cz = D(ex), D(ez), D(ey)           # Blender: x = along ex, y (cube) = along ez, z = along ey
    rot = Matrix(((cx.x, cy.x, cz.x), (cx.y, cy.y, cz.y), (cx.z, cy.z, cz.z))).to_4x4()
    M = Matrix.Translation(B(c)) @ rot @ Matrix.Diagonal((size[0], size[2], size[1], 1.0))
    before = set(bm.verts)
    r = bmesh.ops.create_cube(bm, size=1.0, matrix=M)
    w = min(bevel, min(size) * 0.3)
    if w > 0.004:
        geom = list({e for v in r["verts"] for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=geom, offset=w, segments=1, affect='EDGES')
    mine = set(bm.verts) - before
    if warp:
        for v in mine:
            v.co += Vector((RND.uniform(-1, 1), RND.uniform(-1, 1), RND.uniform(-1, 1))) * warp
    bm.normal_update()
    f = COL[key]
    flat = f(B(c)) if key == "slate" else None        # (a slate is one tone: per-corner tones made a triangle pattern)
    for v in mine:
        v[lay] = flat if flat is not None else f(v.co)
    return mine


X_, Y_, Z_ = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def abox(key, lo, hi, bevel=0.0, warp=0.0):
    """An axis-aligned box between two world corners."""
    lo, hi = Vector(lo), Vector(hi)
    obox(key, (lo + hi) * 0.5, X_, Y_, Z_, (hi.x - lo.x, hi.y - lo.y, hi.z - lo.z), bevel, warp)


COLSOL = []          # (lo, hi) world boxes for the collision proxy, or (centre, ex, ey, ez, size)


def solid(lo, hi):
    COLSOL.append((Vector(lo), Vector(hi), None))


def solid_o(c, ex, ey, ez, size):
    COLSOL.append((Vector(c), (ex, ey, ez, size), "o"))


MAS = ML.Mason(34011)


def mason_wall(a, b, t, h, openings):
    """The ground storey's wall as coursed masonry: a recessed mortared core and dressed, chamfered, slightly warped facing stones
    in courses of varied length (a rough third of them closers), cut to the window and door openings, whose reveals are stones too."""
    a, b = Vector(a), Vector(b)
    along = (b - a).normalized()
    inward = along.cross(Vector((0, 1, 0))).normalized()
    ca, cb = a + inward * (t * 0.5), b + inward * (t * 0.5)

    def bl(v):
        return (v.x - OX, -(v.z - OZ))
    F = ML.Flat(bl(ca), bl(cb), 0.0)
    ops = [(o["at"] - o["w"] * 0.5, o["at"] + o["w"] * 0.5, o["sill"], o["top"]) for o in openings]

    def solid(u, v):
        for (u0, u1, v0, v1) in ops:
            if u0 < u < u1 and v0 < v < v1:
                return False
        return True
    MAS.wall(F, t * 0.5 - 0.045, h, solid, random.Random(int(a.x * 7 + a.z * 13)), ch=0.4, blk=(0.6, 1.25), dress_ends=False)


# ------------------------------------------------------------------------------------------ a wall with openings (tavern.gd _wall)

def wall(key, a, b, t, h, openings, lintel=0.18, quoin_ends=False):
    a, b = Vector(a), Vector(b)
    along = (b - a).normalized()
    inward = along.cross(Vector((0, 1, 0))).normalized()
    length = (b - a).length

    def seg(u0, u1, v0, v1, d0=0.0, d1=None, bevel=0.0, warp=0.0, col=False, k=None):
        d1 = t if d1 is None else d1
        if u1 - u0 < 0.01 or v1 - v0 < 0.01:
            return
        c = a + along * ((u0 + u1) * 0.5) + Vector((0, 1, 0)) * ((v0 + v1) * 0.5) + inward * ((d0 + d1) * 0.5)
        obox(k or key, c, along, Vector((0, 1, 0)), inward, (u1 - u0, v1 - v0, d1 - d0), bevel, warp)
        if col:
            solid_o(c, along, Vector((0, 1, 0)), inward, (u1 - u0, v1 - v0, d1 - d0))

    def piece(u0, u1, v0, v1):
        """A run of wall. The solids are the old kit's boxes (the collision proxy is unchanged); a dressed-stone wall is laid by masonry_lib
        (mason_wall, below); a plaster panel is set back 0.07 m behind the timber frame's face."""
        if u1 - u0 < 0.01 or v1 - v0 < 0.01:
            return
        c = a + along * ((u0 + u1) * 0.5) + Vector((0, 1, 0)) * ((v0 + v1) * 0.5) + inward * (t * 0.5)
        solid_o(c, along, Vector((0, 1, 0)), inward, (u1 - u0, v1 - v0, t))
        if key != "hewn":
            seg(u0, u1, v0, v1, 0.07 if key == "daub" else 0.0, t)

    if key == "hewn":
        mason_wall(a, b, t, h, openings)

    cursor = 0.0
    for o in sorted(openings, key=lambda q: q["at"]):
        x0, x1 = o["at"] - o["w"] * 0.5, o["at"] + o["w"] * 0.5
        piece(cursor, x0, 0.0, h)
        piece(x0, x1, 0.0, o["sill"])
        piece(x0, x1, o["top"], h)
        mid = a + along * o["at"]
        if lintel > 0.0:
            # a dressed lintel, jambs and a projecting sill
            seg(x0 - 0.2, x1 + 0.2, o["top"], o["top"] + 0.26, -0.04, t + 0.03, 0.04, 0.012)
            for u in (x0 - 0.16, x1 - 0.02):
                seg(u, u + 0.18, o["sill"], o["top"], -0.04, t * 0.45, 0.03, 0.01)
            if o["sill"] > 0.0:
                seg(x0 - 0.1, x1 + 0.1, o["sill"] - 0.08, o["sill"] + 0.03, -0.08, t * 0.9, 0.025, 0.008)
        else:
            for s in (-1.0, 1.0):                 # timber window frame
                u = (x0 - 0.1) if s < 0 else x1
                seg(u, u + 0.1, o["sill"] - 0.08, o["top"] + 0.08, -0.04, t + 0.06, 0.012, 0.004, False, "timber")
            seg(x0 - 0.1, x1 + 0.1, o["sill"] - 0.08, o["sill"] + 0.04, -0.06, t + 0.1, 0.012, 0.004, False, "timber")
            seg(x0 - 0.1, x1 + 0.1, o["top"] - 0.02, o["top"] + 0.1, -0.04, t + 0.06, 0.012, 0.004, False, "timber")
        if o.get("glow"):
            hgt = o["top"] - o["sill"]
            pc = a + along * o["at"] + inward * (t * 0.6) + Vector((0, 1, 0)) * ((o["sill"] + o["top"]) * 0.5)
            ww = o["w"]
            def came(off, size):
                obox("iron", pc - inward * 0.025 + off, along, Vector((0, 1, 0)), inward, size)
            came(Vector((0, 0, 0)), (0.06, hgt, 0.06))                                    # mullion
            came(Vector((0, 1, 0)) * (hgt * 0.12), (ww, 0.06, 0.06))                       # transom
            for q in range(3):
                came(Vector((0, 1, 0)) * (((q + 0.5) / 3.0 - 0.5) * hgt), (ww, 0.02, 0.02))
            for q in (-0.25, 0.25):
                came(along * (q * ww), (0.02, hgt, 0.02))
        if o.get("door"):
            # a heavy plank door standing open inward, hinged on the left jamb; its frame, a threshold
            hinge = a + along * x0 + inward * (t + 0.03)
            ang = math.radians(-100.0)
            # the leaf's axes: along rotated about up by -100 degrees (the kit's Basis(UP, -100) * bas)
            ca, sa = math.cos(ang), math.sin(ang)
            lx = Vector((along.x * ca + along.z * sa, 0.0, -along.x * sa + along.z * ca))
            lz = Vector((inward.x * ca + inward.z * sa, 0.0, -inward.x * sa + inward.z * ca))
            lc = hinge + lx * (o["w"] * 0.5) + Vector((0, 1, 0)) * (o["top"] * 0.5)
            obox("timber", lc, lx, Vector((0, 1, 0)), lz, (o["w"] - 0.05, o["top"] - 0.05, 0.09), 0.012, 0.004)
            solid_o(lc, lx, Vector((0, 1, 0)), lz, (o["w"] - 0.05, o["top"] - 0.05, 0.09))
            for i in range(5):                                                        # planks' joints: vertical battens on the leaf
                u = -o["w"] * 0.5 + 0.1 + i * (o["w"] - 0.2) / 4.0
                obox("timber", lc + lx * u - lz * 0.055, lx, Vector((0, 1, 0)), lz, (0.09, o["top"] - 0.2, 0.025), 0.006)
            for yy in (0.5, 2.0):
                obox("iron", hinge + lx * (o["w"] * 0.45) + Vector((0, 1, 0)) * yy - lz * 0.05, lx, Vector((0, 1, 0)), lz, (o["w"] * 0.85, 0.06, 0.025), 0.006)
            seg(x0, x1, 0.0, 0.06, -0.1, t + 0.2, 0.01, 0.004, False, "hewn")       # the threshold
            # door frame: jambs and a timber head
            seg(x0 - 0.12, x0, 0.0, o["top"] + 0.1, -0.02, t + 0.04, 0.01, 0.004, False, "timber")
            seg(x1, x1 + 0.12, 0.0, o["top"] + 0.1, -0.02, t + 0.04, 0.01, 0.004, False, "timber")
            seg(x0 - 0.12, x1 + 0.12, o["top"], o["top"] + 0.16, -0.04, t + 0.06, 0.02, 0.006, False, "timber")
        cursor = x1
    piece(cursor, length, 0.0, h)


# ------------------------------------------------------------------------------------------ the parts

def ground_storey():
    y0 = FY
    win = {"w": 1.0, "sill": 1.0, "top": 2.2, "glow": True}

    def o(base, at):
        d = dict(base)
        d["at"] = at
        return d
    door = {"at": DOOR_X - X0, "w": DOOR[0], "sill": 0.0, "top": DOOR[1], "door": True}
    wall("hewn", (X0, y0, Z0), (X1, y0, Z0), T, H1, [o(win, 1.8), o(win, 4.8), o(win, 10.6), o(win, 13.6), door])
    wall("hewn", (X1, y0, Z1), (X0, y0, Z1), T, H1, [o(win, 2.2), o(win, 5.6), o(win, 10.4), o(win, 13.8)])
    wall("hewn", (X0, y0, Z1), (X0, y0, Z0), T, H1, [o(win, 2.2), o(win, 6.8)])
    wall("hewn", (X1, y0, Z0), (X1, y0, Z1), T, H1, [])
    # the plinth: a splayed course at the foot (below it the kit's foundation), and a string course at the storey's top
    for (a, b, out) in (((X0, Z0), (X1, Z0), Vector((0, 0, -1))), ((X0, Z1), (X1, Z1), Vector((0, 0, 1)))):
        pass
    for (lo, hi) in (((X0 - 0.07, y0 - 0.1, Z0 - 0.07), (X1 + 0.07, y0 + 0.32, Z0 + 0.04)), ((X0 - 0.07, y0 - 0.1, Z1 - 0.04), (X1 + 0.07, y0 + 0.32, Z1 + 0.07)),
                     ((X0 - 0.07, y0 - 0.1, Z0), (X0 + 0.04, y0 + 0.32, Z1)), ((X1 - 0.04, y0 - 0.1, Z0), (X1 + 0.07, y0 + 0.32, Z1))):
        abox("hewn", lo, hi, 0.04, 0.008)
    sy = y0 + H1 - 0.28
    for (lo, hi) in (((X0 - 0.06, sy, Z0 - 0.06), (X1 + 0.06, sy + 0.22, Z0 + 0.02)), ((X0 - 0.06, sy, Z1 - 0.02), (X1 + 0.06, sy + 0.22, Z1 + 0.06)),
                     ((X0 - 0.06, sy, Z0), (X0 + 0.02, sy + 0.22, Z1)), ((X1 - 0.02, sy, Z0), (X1 + 0.06, sy + 0.22, Z1))):
        abox("hewn", lo, hi, 0.03, 0.008)
    # quoins: larger corner stones, alternating (tavern.gd's)
    for c in ((X0, Z0), (X1, Z0), (X0, Z1), (X1, Z1)):
        y = y0 - 0.2
        i = 0
        while y < y0 + H1 - 0.2:
            lx = 0.5 if i % 2 == 0 else 0.3
            lz = 0.3 if i % 2 == 0 else 0.5
            abox("hewn", (c[0] - (T + lx) * 0.5, y, c[1] - (T + lz) * 0.5), (c[0] + (T + lx) * 0.5, y + 0.34, c[1] + (T + lz) * 0.5), 0.045, 0.012)
            y += 0.38
            i += 1


def upper_storey():
    uy = FY + H1
    ux0, ux1, uz0, uz1 = X0 - JET, X1 + JET, Z0 - JET, Z1 + JET
    tim = 0.22
    abox("timber", (X0 + 0.1, uy, Z0 + 0.1), (X1 - 0.1, uy + 0.28, Z1 - 0.1), 0.01)           # the ceiling slab
    solid((X0 + 0.1, uy, Z0 + 0.1), (X1 - 0.1, uy + 0.28, Z1 - 0.1))
    for i in range(15):                                              # joist ends carrying the jetty (and corbels under them)
        x = X0 + 0.4 + (X1 - X0 - 0.8) * i / 14.0
        for zz, s in ((Z0, -1.0), (Z1, 1.0)):
            abox("timber", (x - 0.09, uy + 0.02, zz - JET - 0.15 if s < 0 else zz - 0.15), (x + 0.09, uy + 0.22, zz + 0.15 if s < 0 else zz + JET + 0.15), 0.0, 0.006)
            if i % 2 == 0:
                abox("timber", (x - 0.06, uy - 0.22, zz + s * (JET * 0.5) - 0.08), (x + 0.06, uy + 0.02, zz + s * (JET * 0.5) + 0.08), 0.02, 0.006)
    for (lo, hi) in (((ux0, uy + 0.22, uz0), (ux1, uy + 0.42, uz0 + 0.3)), ((ux0, uy + 0.22, uz1 - 0.3), (ux1, uy + 0.42, uz1)),
                     ((ux0, uy + 0.22, uz0), (ux0 + 0.3, uy + 0.42, uz1)), ((ux1 - 0.3, uy + 0.22, uz0), (ux1, uy + 0.42, uz1))):
        abox("timber", lo, hi, 0.03, 0.008)                           # the sole plate
    solid((ux0, uy + 0.22, uz0), (ux1, uy + 0.42, uz1))
    up = {"w": 0.9, "sill": 0.7, "top": 1.8, "glow": True}

    def o(at):
        d = dict(up)
        d["at"] = at
        return d
    hh = H2 - 0.42
    y = uy + 0.42
    wall("daub", (ux0, y, uz0), (ux1, y, uz0), tim, hh, [o(2.4), o(5.6), o(8.8), o(12.0), o(14.8)], 0.0)
    wall("daub", (ux1, y, uz1), (ux0, y, uz1), tim, hh, [o(3.0), o(6.5), o(10.2), o(13.7)], 0.0)
    wall("daub", (ux0, y, uz1), (ux0, y, uz0), tim, hh, [o(2.8), o(7.0)], 0.0)
    wall("daub", (ux1, y, uz0), (ux1, y, uz1), tim, hh, [], 0.0)
    frames = ((Vector((ux0, y, uz0)), Vector((ux1, y, uz0)), Vector((0, 0, -1))), (Vector((ux1, y, uz1)), Vector((ux0, y, uz1)), Vector((0, 0, 1))),
              (Vector((ux0, y, uz1)), Vector((ux0, y, uz0)), Vector((-1, 0, 0))), (Vector((ux1, y, uz0)), Vector((ux1, y, uz1)), Vector((1, 0, 0))))
    for a, b, out in frames:
        timber_frame(a, b, hh, out)


def timber_frame(a, b, h, out):
    along = (b - a).normalized()
    length = (b - a).length
    face = out * 0.03
    n = max(2, round(length / 1.1))
    for i in range(n + 1):
        x = length * i / n
        post = 0.2 if i in (0, n) else 0.16
        obox("timber", a + along * x + Vector((0, 1, 0)) * (h * 0.5) + face, along, Vector((0, 1, 0)), out, (post, h, 0.08), 0.02 if i in (0, n) else 0.0, 0.006)
    for yy, ht, th in ((h - 0.08, 0.16, 0.09), (0.55, 0.1, 0.07), (h * 0.5, 0.08, 0.06)):
        obox("timber", a + along * (length * 0.5) + Vector((0, 1, 0)) * yy + face, along, Vector((0, 1, 0)), out, (length, ht, th), 0.015, 0.005)
    for i in (0, n - 1):                                                           # K-braces at both ends
        x0, x1 = length * i / n, length * (i + 1) / n
        p0 = a + along * x0 + Vector((0, 1, 0)) * 0.6
        p1 = a + along * x1 + Vector((0, 1, 0)) * (h - 0.15)
        if i != 0:
            p0 = a + along * x1 + Vector((0, 1, 0)) * 0.6
            p1 = a + along * x0 + Vector((0, 1, 0)) * (h - 0.15)
        d = p1 - p0
        ang = math.atan2(d.y, d.dot(along))
        ey = (Vector((0, 1, 0)) * math.cos(ang) - along * math.sin(ang))
        ex = along * math.cos(ang) + Vector((0, 1, 0)) * math.sin(ang)
        obox("timber", (p0 + p1) * 0.5 + face, ex, ey, out, (d.length, 0.14, 0.07), 0.015, 0.005)


def gable_prism(key, x0, x1, pts):
    """A slab of the given (z, y) outline (world), x0..x1 thick, with a raking top: no steps under the verge."""
    bm = P.of(key)
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    f = COL[key]
    vs = []
    for x in (x0, x1):
        for (z, y) in pts:
            v = bm.verts.new(B((x, y, z)))
            v[lay] = f(v.co)
            vs.append(v)
    n = len(pts)
    bm.faces.new(vs[:n][::-1])
    bm.faces.new(vs[n:])
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([vs[i], vs[j], vs[n + j], vs[n + i]])


def roof():
    uy = FY + H1
    ux0, ux1, uz0, uz1 = X0 - JET, X1 + JET, Z0 - JET, Z1 + JET
    ey = uy + H2
    ry = ey + 3.6
    ov = 0.55
    rx0, rx1 = ux0 - 0.45, ux1 + 0.45
    zm = (Z0 + Z1) * 0.5
    for s in (-1.0, 1.0):
        ze = (uz0 - ov) if s < 0.0 else (uz1 + ov)
        drop = ov * (ry - ey) / (zm - uz0)
        a = Vector((rx0, ey - drop, ze))
        c = Vector((rx1, ry, zm))
        slope = Vector((0.0, ry - (ey - drop), zm - ze)).normalized()
        out = Vector((1, 0, 0)).cross(slope).normalized()
        if out.y < 0:
            out = -out
        ex = Vector((1, 0, 0))
        length = (Vector((0, ry, zm)) - Vector((0, ey - drop, ze))).length
        # the rafters' deck underneath, and the slates over it in courses, each row's slates a little proud and uneven
        mid = Vector(((rx0 + rx1) * 0.5, (ey - drop + ry) * 0.5, (ze + zm) * 0.5))
        obox("timber", mid - out * 0.1, ex, slope, out, (rx1 - rx0, length, 0.12), 0.01)
        solid_o(mid - out * 0.04, ex, slope, out, (rx1 - rx0, length, 0.3))
        rows = 11
        rh = length / rows
        for r in range(rows):
            for half in range(2):                                           # each row cut into runs of slates (two staggered rows of boards)
                t = (r + 0.5) / rows
                p = a.lerp(Vector((rx0, ry, zm)), t)
                n = 14
                sw = (rx1 - rx0) / n
                for q in range(n):
                    if (q + r) % 2 != half:
                        continue
                    cx = rx0 + sw * (q + 0.5) + (RND.uniform(-0.02, 0.02))
                    cc = Vector((cx, p.y, p.z)) + out * (0.025 + 0.012 * RND.random())
                    obox("slate", cc, ex, slope, out, (sw * 0.96, rh * 1.18, 0.035), 0.0, 0.0)
        obox("slate", Vector(((rx0 + rx1) * 0.5, ey - drop, ze)) + out * 0.02, ex, slope, out, (rx1 - rx0, 0.05, 0.09), 0.01)      # the drip edge
    abox("timber", (rx0 - 0.05, ry - 0.05, zm - 0.15), (rx1 + 0.05, ry + 0.17, zm + 0.15), 0.04, 0.006)                              # the ridge board
    # gable ends: daub triangles, a king post, verge boards, a collar, brackets
    for gx in (ux0, ux1):
        s = -1.0 if gx == ux0 else 1.0
        gable_prism("daub", gx - 0.11, gx + 0.11, [(uz0, ey), (uz1, ey), (zm, ry - 0.05)])        # one raking slab: its top edge is the roof's underside line
        solid((gx - 0.11, ey, uz0), (gx + 0.11, ey + 0.4, uz1))
        abox("timber", (gx + s * 0.03 - 0.04, ey, zm - 0.1), (gx + s * 0.03 + 0.04, ry - 0.05, zm + 0.1), 0.02, 0.005)
        abox("timber", (gx + s * 0.03 - 0.04, ey, uz0), (gx + s * 0.03 + 0.04, ey + 0.2, uz1), 0.02, 0.005)
        abox("timber", (gx + s * 0.03 - 0.04, ey + 1.5, zm - 1.8), (gx + s * 0.03 + 0.04, ey + 1.68, zm + 1.8), 0.015, 0.005)
        for zs in (-1.0, 1.0):
            e = Vector((gx + s * 0.5, ey - 0.35, zm + zs * (zm - uz0 + ov)))
            r = Vector((gx + s * 0.5, ry + 0.05, zm))
            d = (r - e)
            ln = d.length
            ex2 = Vector((0, 0, 1)).cross(Vector((1, 0, 0)))
            bz = d.normalized()
            ey2 = Vector((1, 0, 0)).cross(bz).normalized()
            obox("timber", (e + r) * 0.5, Vector((1, 0, 0)), ey2, bz, (0.08, 0.26, ln), 0.02, 0.005)


def chimney():
    cb = FY + 0.3
    ry = FY + H1 + H2 + 3.6
    abox("hewn", (CHIM[0], cb, CHIM[1]), (CHIM[2], ry + 1.3, CHIM[3]), 0.05, 0.01)
    solid((CHIM[0], cb, CHIM[1]), (CHIM[2], ry + 1.3, CHIM[3]))
    for yy in (FY + 2.1, FY + 4.4, ry - 0.2):                                         # weathering offsets up the stack
        abox("hewn", (CHIM[0] - 0.06, yy, CHIM[1] - 0.06), (CHIM[2] + 0.06, yy + 0.18, CHIM[3] + 0.06), 0.03, 0.008)
    abox("hewn", (CHIM[0] - 0.1, ry + 1.1, CHIM[1] - 0.1), (CHIM[2] + 0.1, ry + 1.35, CHIM[3] + 0.1), 0.04, 0.008)
    cx, cz = (CHIM[0] + CHIM[2]) * 0.5, (CHIM[1] + CHIM[3]) * 0.5
    for o in (-0.35, 0.35):                                                          # the iron pots
        abox("iron", (cx - 0.14, ry + 1.35, cz + o - 0.14), (cx + 0.14, ry + 1.9, cz + o + 0.14), 0.03, 0.005)
        abox("iron", (cx - 0.19, ry + 1.85, cz + o - 0.19), (cx + 0.19, ry + 1.93, cz + o + 0.19), 0.02)


# ------------------------------------------------------------------------------------------ build, collision, export

def collision():
    bm = bmesh.new()
    for lo, hi, kind in COLSOL:
        if kind is None:
            c = (lo + hi) * 0.5
            M = Matrix.Translation(B(c)) @ Matrix.Diagonal((hi.x - lo.x, hi.z - lo.z, hi.y - lo.y, 1.0))
        else:
            ex, ey, ez, size = hi
            cx, cy, cz = D(ex), D(ez), D(ey)
            rot = Matrix(((cx.x, cy.x, cz.x), (cx.y, cy.y, cz.y), (cx.z, cy.z, cz.z))).to_4x4()
            M = Matrix.Translation(B(lo)) @ rot @ Matrix.Diagonal((size[0], size[2], size[1], 1.0))
        bmesh.ops.create_cube(bm, size=1.0, matrix=M)
    me = bpy.data.meshes.new("Tavern-colonly")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Tavern-colonly", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def textured_preview(objs):
    """Cycles stills as the game will draw them: each object's set image (art/textures/r37_<set>_albedo.png, the WestKit set) tiled by the
    model's own UVs, multiplied by the vertex colour, with the set's normal map (hewn at the game's 0.45)."""
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 28
    sc.cycles.use_denoising = True
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.1, 0.12, 0.18, 1)
    tex = os.path.join(W.ROOT, "art", "textures") if hasattr(W, "ROOT") else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "textures")
    mats = {}
    for o in objs:
        setn = o.name.split("__")[-1]
        if setn not in mats:
            m = bpy.data.materials.new("pv_" + setn)
            m.use_nodes = True
            nt = m.node_tree
            bsdf = nt.nodes["Principled BSDF"]
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            alb = os.path.join(tex, "r37_%s_albedo.png" % setn)
            if os.path.exists(alb):
                img = nt.nodes.new("ShaderNodeTexImage")
                img.image = bpy.data.images.load(alb)
                mul = nt.nodes.new("ShaderNodeMixRGB")
                mul.blend_type = 'MULTIPLY'
                mul.inputs[0].default_value = 1.0
                nt.links.new(img.outputs[0], mul.inputs[1])
                nt.links.new(vc.outputs[0], mul.inputs[2])
                nt.links.new(mul.outputs[0], bsdf.inputs["Base Color"])
                nrm = os.path.join(tex, "r37_%s_normal.png" % setn)
                if os.path.exists(nrm):
                    ni = nt.nodes.new("ShaderNodeTexImage")
                    ni.image = bpy.data.images.load(nrm)
                    ni.image.colorspace_settings.name = 'Non-Color'
                    nm = nt.nodes.new("ShaderNodeNormalMap")
                    nm.inputs[0].default_value = 0.45 if setn == "hewn" else 1.0
                    nt.links.new(ni.outputs[0], nm.inputs[1])
                    nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
            else:
                nt.links.new(vc.outputs[0], bsdf.inputs["Base Color"])
            bsdf.inputs["Roughness"].default_value = 0.85
            mats[setn] = m
        o.data.materials.clear()
        o.data.materials.append(mats[setn])
    bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, -0.3))
    g = bpy.context.active_object
    gm = bpy.data.materials.new("g")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.1, 0.11, 0.07, 1)
    g.data.materials.append(gm)
    for n, rot, e, c in (("moon", (math.radians(50), 0, math.radians(215)), 4.0, (0.7, 0.78, 1.0)), ("lamp", (math.radians(75), 0, math.radians(140)), 1.4, (1.0, 0.8, 0.55))):
        ld = bpy.data.lights.new(n, 'SUN')
        ld.energy = e
        ld.color = c
        lo = bpy.data.objects.new(n, ld)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cd.clip_end = 400
    views = [("door_3m", (-1.6, 7.7, 1.7), (0.0, 4.6, 1.5), 32), ("wall_3m", (-5.0, 7.6, 1.8), (-5.0, 4.6, 1.6), 30), ("corner_3m", (-10.4, 8.6, 1.9), (-7.6, 4.8, 1.7), 30),
             ("jetty_3m", (-3.0, 7.9, 1.2), (-3.0, 4.6, 3.4), 30), ("gable_3m", (-11.8, 0.0, 2.0), (-8.0, 0.0, 2.2), 30), ("gable_top", (-13.5, 1.5, 3.5), (-9.5, 0.0, 6.5), 34),
             ("front_30m", (6.0, 34.0, 6.0), (0.0, 0.0, 3.5), 40), ("back_30m", (-8.0, -33.0, 6.0), (0.0, 0.0, 3.5), 40)]
    for name, loc, tgt, lens in views:
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cd.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = 1100, 700
        sc.render.filepath = os.path.join(PREVIEW, name + ".png")
        bpy.ops.render.render(write_still=True)


def build():
    W.reset()
    ground_storey()
    upper_storey()
    roof()
    chimney()
    objs = PL.finish(P, "Tavern", uv_tile={"hewn": 1.9, "daub": 2.5, "timber": 2.0, "iron": 2.0, "slate": 1.5})
    objs = objs + MAS.objects("TavernMasonry")
    col = collision()
    allobj = objs + [col]
    tot = sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)
    print("TAVERN shell", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs}, "total", tot,
          "col", sum(len(p.vertices) - 2 for p in col.data.polygons))
    if EXPORT:
        W.export(allobj, os.path.join(W.MODELS, "tavern_shell.glb"), "tavern_shell")
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        col.hide_render = True
        textured_preview(objs)


build()
