"""The lore kit's built pieces as in-house models (core/world/realm/lore/lore_kit.gd drew them from OssKit boxes and
CreatureMesh blobs). Same pipeline as props_stones.py (which this imports: Mk, finish, export, the preview material):
parts named `<Part>__<set>` (stone / ashlar / hewn / timber / iron / cloth / thatch; `lampglass` and `darkglass` for the
lantern), metric box UVs, the macro tone baked into the vertex colour, chamfered / warped forms, no coplanar faces.
Pivot at the ground (or the part's own footing), 1 BU = 1 m, Blender +Y = Godot -Z (a model's front looks along +Y).

  lore_headstone_rough        the rough fen marker (style 4)
  lore_grave_{0..3}           the kerb round a plot + the earth swell (bit 0 = left kerb, bit 1 = right kerb)
  lore_tuft_{a,b,c}           grass and moss at a stone's foot
  lore_rune_stone             the pagan rune slab
  lore_lectern_book           the open book on the lectern
  lore_plinth_block / _cap    the saint's plinth (block scaled to height)
  lore_saint_{0..3}           the carved robed saint (0 whole, 1 face cut away, 2 face + hand taken, 3 headless): one
                              signed-distance sculpt (quad_sdf), decimated
  lore_cart_{whole,broken}_{none,hay,sacks}
  lore_scarecrow, lore_lamp_post_{lit,dark}, lore_bench, lore_fence_{post,post_b,rail}
  lore_wall_{a,b,c}_{p,m}, lore_wall_stump_{p,m}, lore_wall_ashlar, lore_wall_cope   dry-stone and ashlar wall pieces
  lore_field_{a..d}_{p,m}     rounded field stones;  lore_rubble_{a..d}_{p,m}  angular tumbled chunks

  tools/blender/run.sh lore_props.py -- [--only a,b] [--preview DIR] [--export]
"""
import bpy
import bmesh
import math
import os
import sys
import random
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import props_stones as ps          # noqa: E402  (Mk, finish, preview material, export)
from props_stones import Mk, oct_ring, fbm, smooth  # noqa: E402

ROOT = ps.ROOT
PROPS = ps.PROPS
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""
DO_EXPORT = "--export" in args
CLOSE = [float(x) for x in args[args.index("--close") + 1].split(",")] if "--close" in args else None   # x,y,z,dist: aim the night front view
ps.PREVIEW = PREVIEW

# sets this script adds to props_stones' (appended: the existing indices stay)
for _s, _t in (("cloth", 0.8), ("thatch", 0.9), ("hewn", 1.5), ("lampglass", 1.0), ("darkglass", 1.0)):
    if _s not in ps.SETS:
        ps.SETS.append(_s)
    ps.TILE[_s] = _t
TAG_EARTH, TAG_GRASS, TAG_INK, TAG_SACK, TAG_HAY, TAG_RAG, TAG_IRONBAND, TAG_HAT = 7, 8, 9, 10, 11, 12, 13, 14

AO = {}                    # (x, y, z) rounded -> ambient occlusion factor (the sculpts fill it)
_tone0 = ps.tone


def tone(st, co, n, tag, seed, moss_k=1.0):
    if st == "lampglass":
        return (1.0, 1.0, 1.0)
    if st == "darkglass":
        return (0.16, 0.18, 0.22)
    off = Vector((seed * 1.3, seed * 0.7, seed * 1.9))
    if st == "cloth":
        v = 0.8 + 0.3 * fbm(co * 5.0 + off, 3)
        if tag == TAG_SACK:
            return (v * 0.96, v * 0.84, v * 0.62)
        if tag == TAG_INK:
            return (0.09, 0.075, 0.06)
        if tag == TAG_HAT:
            return (v * 0.4, v * 0.36, v * 0.33)
        if tag == TAG_RAG:
            v *= 0.85 + 0.2 * smooth(0.3, 1.0, fbm(co * 2.0 + off, 2))
            return (v * 0.62, v * 0.56, v * 0.5)
        return (v * 0.9, v * 0.82, v * 0.7)
    if st == "thatch":
        if tag == TAG_GRASS:
            t = smooth(0.0, 0.18, co.z)
            v = 0.7 + 0.3 * fbm(co * 9.0 + off, 2)
            return (v * (0.5 + 0.3 * t), v * (0.62 + 0.25 * t), v * (0.3 + 0.12 * t))
        v = 0.75 + 0.3 * fbm(co * 6.0 + off, 3)
        if tag == TAG_HAY:
            return (v * 1.02, v * 0.88, v * 0.5)
        return (v * 0.86, v * 0.74, v * 0.46)
    if st in ("stone", "ashlar", "hewn") and tag == TAG_EARTH:
        v = 0.7 + 0.35 * fbm(co * 6.0 + off, 3)
        g = smooth(0.1, 0.5, fbm(co * 3.0 + off, 2))
        return (v * (0.78 + 0.1 * g), v * (0.62 + 0.25 * g), v * (0.42 + 0.05 * g))
    if st == "iron" and tag == TAG_IRONBAND:
        return (0.7, 0.66, 0.62)
    c = _tone0(st, co, n, tag, seed, moss_k)
    if st in ("stone", "ashlar", "hewn"):
        a = AO.get((round(co.x, 3), round(co.y, 3), round(co.z, 3)))
        if a is not None:
            c = tuple(min(1.3, x * a) for x in c)
    return c


ps.tone = tone


# --- small geometry helpers -----------------------------------------------------------------------------------
def face_set(mk, faces, st, tag=0):
    for f in faces:
        f[mk.sk] = ps.SETS.index(st) + 1
        f[mk.tag] = tag


def done_ring(pts, M=None):
    return [(M @ Vector(p)) if M is not None else Vector(p) for p in pts]


def ring_poly(n, rx, ry, z, cx=0.0, cy=0.0, rot=0.0, e=1.0, r=None, j=0.0, wob=0.0, seed=0.0):
    """n points counter-clockwise from above; e < 1 squares the section (superellipse), j jitters it, wob warps by noise."""
    out = []
    for i in range(n):
        a = math.tau * i / n + rot
        c, s = math.cos(a), math.sin(a)
        x = rx * math.copysign(abs(c) ** e, c)
        y = ry * math.copysign(abs(s) ** e, s)
        if r is not None and j:
            x += r.uniform(-j, j)
            y += r.uniform(-j, j)
        if wob:
            k = 1.0 + wob * fbm(Vector((x * 3 + seed, y * 3, z * 3)), 2)
            x, y = x * k, y * k
        out.append(Vector((cx + x, cy + y, z)))
    return out


def frame_of(t, ref=Vector((0, 0, 1))):
    t = t.normalized()
    if abs(t.dot(ref)) > 0.96:
        ref = Vector((1, 0, 0))
    u = (ref - t * ref.dot(t)).normalized()
    v = t.cross(u)
    return u, v, t


def sweep(mk, path, secs, n=8, e=0.45, st=None, tag=0, cap_a=True, cap_b=True, rot=0.0, ref=Vector((0, 0, 1)), r=None, j=0.0, hull=False):
    """A tube along `path` (list of points); secs = [(rx, ry)] per point (or one pair); n-sided superellipse section."""
    if st:
        mk.cur = st
    if not isinstance(secs, list):
        secs = [secs] * len(path)
    rings = []
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)])
        u, v, _ = frame_of(t, ref)
        rx, ry = secs[i]
        ring = []
        for k in range(n):
            a = math.tau * k / n + rot
            c, s = math.cos(a), math.sin(a)
            x = rx * math.copysign(abs(c) ** e, c)
            y = ry * math.copysign(abs(s) ** e, s)
            if r is not None and j:
                x += r.uniform(-j, j)
                y += r.uniform(-j, j)
            ring.append(Vector(p) + u * x + v * y)
        rings.append(ring)
    return mk.loft(rings, top=cap_b, bot=cap_a, tag=tag, hull=hull)


def pillow(mk, c, size, rot=0.0, seed=1, bev=0.03, j=0.008, st=None, tag=0, tilt=None, chip=0.0, lite=False):
    """A worn block: chamfered corners, softened top and bottom edges, a little jitter. c = centre."""
    r = random.Random(seed)
    if st:
        mk.cur = st
    w, d, h = size
    bev = min(bev, w * 0.3, d * 0.3, h * 0.3)
    rings = []
    zk = ((-h / 2, 0.88), (0.0, 1.0), (h / 2, 0.9)) if lite else ((-h / 2, 0.84), (-h / 2 + bev, 1.0), (h / 2 - bev, 1.0), (h / 2, 0.86))
    for z, k in zk:
        rings.append(oct_ring(r, 0, 0, z, w * k, d * k, bev * 0.9, j, 0.0, None, chip if z > 0 else 0.0))
    M = Matrix.Translation(c) @ Matrix.Rotation(rot, 4, 'Z')
    if tilt:
        M = M @ Matrix.Rotation(tilt[0], 4, 'X') @ Matrix.Rotation(tilt[1], 4, 'Y')
    faces, vs = mk.loft([[M @ p for p in ring] for ring in rings], top=True, bot=not lite, tag=tag)
    return vs


def chunk(mk, c, half, rot=0.0, seed=1, subd=2, cuts=4, rough=0.14, st=None, tag=0, flat_base=True, tilt=(0.0, 0.0), hull=False):
    """A hand-split stone: an icosphere cut by random planes and roughened by noise (angular for cuts >= 4, round for 0)."""
    r = random.Random(seed)
    if st:
        mk.cur = st
    res = bmesh.ops.create_icosphere(mk.bm, subdivisions=subd, radius=1.0)
    vs = res["verts"]
    planes = []
    for _ in range(cuts):
        n = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1) * 0.7)).normalized()
        planes.append((n, r.uniform(0.62, 0.88)))
    off = Vector((seed * 3.1, seed * 1.7, seed * 2.3))
    M = Matrix.Translation(c) @ Matrix.Rotation(rot, 4, 'Z') @ Matrix.Rotation(tilt[0], 4, 'X') @ Matrix.Rotation(tilt[1], 4, 'Y')
    for v in vs:
        p = v.co.copy()
        p *= 1.0 + rough * fbm(p * 1.6 + off, 2)
        for n, d in planes:
            s = p.dot(n)
            if s > d:
                p -= n * (s - d)
        if flat_base and p.z < -0.72:
            p.z = -0.72
        v.co = M @ Vector((p.x * half[0], p.y * half[1], p.z * half[2]))
    fs = list({f for v in vs for f in v.link_faces})
    face_set(mk, fs, st or mk.cur, tag)
    if hull:
        mk.hullv += vs
    return vs


def jitter(mk, verts, amp, freq=2.5, seed=0):
    off = Vector((seed * 1.9, seed * 0.6, seed * 2.7))
    for v in verts:
        if v.is_valid:
            p = v.co
            v.co = p + Vector((fbm(p * freq + off, 2), fbm(p * freq + off + Vector((5, 1, 9)), 2), fbm(p * freq + off + Vector((2, 7, 3)), 2))) * amp


def recalc(mk):
    bmesh.ops.recalc_face_normals(mk.bm, faces=mk.bm.faces[:])


# --- field stones, rubble ---------------------------------------------------------------------------------------
def field_stone(i, moss):
    """Unit 1 x 0.8 x 0.9 (the old boulder's size): z 0..0.8, a rounded flat-based stone, a little lopsided."""
    mk = Mk(500 + i * 7 + (3 if moss else 0))
    chunk(mk, Vector((0, 0, 0.4)), (0.5 + 0.03 * (i % 2), 0.45, 0.4), rot=i * 1.3, seed=520 + i, subd=3, cuts=1 + i % 2, rough=0.26)
    return mk, 1.7 if moss else 0.5


def rubble_chunk(i, moss):
    """Unit 1 cube-ish, z 0..1: an angular tumbled block."""
    mk = Mk(600 + i * 5 + (3 if moss else 0))
    chunk(mk, Vector((0, 0, 0.5)), (0.5, 0.5, 0.5), rot=i * 1.7, seed=630 + i, subd=2, cuts=5 + i % 3, rough=0.1, tilt=(0.05 * i, -0.05))
    return mk, 1.5 if moss else 0.4


# --- rough fen marker, graves, tufts, rune stone ------------------------------------------------------------------
def headstone_rough():
    """The rough fen marker: a lozenge of unworked stone leaning, thicker low, a split-off top. Unit h = 1 (z -0.3 .. 1.0), w 0.5."""
    mk = Mk(171, "stone")
    r = mk.r
    spec = [(-0.30, 0.50, 0.19), (0.0, 0.53, 0.2), (0.25, 0.50, 0.185), (0.55, 0.43, 0.17), (0.8, 0.34, 0.15), (0.93, 0.22, 0.12), (1.0, 0.1, 0.08)]
    rings = []
    for k, (z, w, d) in enumerate(spec):
        ring = oct_ring(r, 0.02 * math.sin(z * 4), 0, z, w, d, 0.045, 0.022, 0.0, (lambda x, y: -x * 0.28) if k >= 5 else None, 0.02 if k > 1 else 0.0)
        rings.append(ring)
    faces, vs = mk.loft(rings, hull=False)
    allv = [v for ring in vs for v in ring]
    jitter(mk, allv, 0.016, 3.0, 3)
    return mk, 1.3


def grave(mask):
    """Kerb stones round a plot (Godot frame: the plot runs along local z, head toward +z, the headstone at the origin's
    +z end). Pivot: the plot's centre on the ground. x = Blender x, long axis = Blender y. bit 0: left kerb, bit 1: right."""
    mk = Mk(180 + mask, "stone")
    r = mk.r
    for bit, sx in ((1, -1.0), (2, 1.0)):
        if mask & bit:
            # the side kerb in 4 laid stones rather than one long box
            n = 4
            for i in range(n):
                y0 = -0.875 + 1.75 * i / n
                y1 = -0.875 + 1.75 * (i + 1) / n - 0.02
                h = 0.2 + r.uniform(-0.02, 0.03)
                pillow(mk, Vector((sx * 0.42, (y0 + y1) / 2, h / 2 - 0.06)), (0.11 + r.uniform(0, 0.025), y1 - y0, h), r.uniform(-0.04, 0.04), r.randrange(999), 0.025, 0.006, chip=0.01,
                       tilt=(0.0, r.uniform(-0.05, 0.05)), lite=True)
    pillow(mk, Vector((0, 0.85, 0.04)), (0.94, 0.11, 0.2), 0.0, 77, 0.025, 0.006, lite=True)
    # the earth swell: a low mound, lumpy
    res = bmesh.ops.create_icosphere(mk.bm, subdivisions=2, radius=1.0)
    for v in res["verts"]:
        p = v.co.copy()
        k = 1.0 + 0.18 * fbm(p * 2.2 + Vector((mask, 3, 1)), 3)
        v.co = Vector((p.x * 0.38 * k, p.y * 0.84 * k, max(p.z, -0.2) * 0.1 * k - 0.0))
    fs = list({f for v in res["verts"] for f in v.link_faces})
    face_set(mk, fs, "stone", TAG_EARTH)
    return mk, 0.9


def tuft(i):
    """A small clump: a moss lump with a spray of curved blades. Pivot at the ground."""
    mk = Mk(190 + i, "thatch")
    r = mk.r
    res = bmesh.ops.create_icosphere(mk.bm, subdivisions=1, radius=1.0)
    for v in res["verts"]:
        v.co = Vector((v.co.x * 0.13, v.co.y * 0.11, max(v.co.z, 0.0) * 0.05 + (v.co.z * 0.02 if v.co.z < 0 else 0)))
    face_set(mk, list({f for v in res["verts"] for f in v.link_faces}), "thatch", TAG_GRASS)
    nb = 9 + i * 2
    for b in range(nb):
        a = math.tau * b / nb + i + r.uniform(-0.3, 0.3)
        ln = r.uniform(0.09, 0.17)
        bend = r.uniform(0.04, 0.09)
        base = Vector((math.cos(a) * 0.035, math.sin(a) * 0.035, 0.005))
        d = Vector((math.cos(a), math.sin(a), 0))
        path = [base, base + d * bend * 0.3 + Vector((0, 0, ln * 0.4)), base + d * bend * 0.8 + Vector((0, 0, ln * 0.8)), base + d * bend + Vector((0, 0, ln))]
        sweep(mk, path, [(0.0065, 0.0022), (0.0055, 0.002), (0.0035, 0.0015), (0.0006, 0.0006)], 4, 1.0, "thatch", TAG_GRASS, True, True, a)
    return mk, 1.0


def slab_ring(r, z, w, d, ch, cx=0.0, j=0.0, jb=0.0, rot=0.0, zoff=None, chip=0.0):
    """Like props_stones.oct_ring but the front (+Y) face is dead flat: the carved panel sits on it."""
    ch = min(ch, w * 0.4, d * 0.4)
    hw, hd = w / 2, d / 2
    pts = [(hw, -hd + ch), (hw, hd - ch), (hw - ch, hd), (-hw + ch, hd), (-hw, hd - ch), (-hw, -hd + ch), (-hw + ch, -hd), (hw - ch, -hd)]
    ca, sa = math.cos(rot), math.sin(rot)
    out = []
    ci = r.randrange(8) if (chip and r.random() < 0.7) else -1
    for i, (x, y) in enumerate(pts):
        x, y = x * ca - y * sa, x * sa + y * ca
        front = i in (1, 2, 3, 4)
        x += cx + r.uniform(-j, j)
        if not front:
            y += r.uniform(-jb, jb)
        zz = z + r.uniform(-j, j) * 0.5
        if zoff:
            zz += zoff(x, y)
        if i == ci:
            x, y, zz = cx + (x - cx) * (1 - chip * 3), y * (1 - chip * 2) if not front else y, zz - chip * 1.5
        out.append(Vector((x, y, zz)))
    return out


def rune_stone():
    """The pagan rune slab, unit h = 1.4 (z -0.1 .. 1.4), 0.85 x 0.32: a split slab, flat dressed face (y = +0.16), a wild back."""
    mk = Mk(201, "stone")
    r = mk.r
    spec = [(-0.10, 0.84), (0.0, 0.86), (0.18, 0.88), (0.6, 0.85), (0.95, 0.80), (1.2, 0.72), (1.33, 0.62), (1.4, 0.5)]
    zoff = lambda x, y: -x * 0.22 + 0.025 * math.sin(x * 14)
    rings = []
    for k, (z, w) in enumerate(spec):
        d = 0.32 - 0.04 * smooth(0.5, 1.4, z)
        rings.append(slab_ring(r, z, w, d, 0.07, 0.015 * math.sin(z * 3), 0.012, 0.03, 0.0, zoff if k >= 6 else None, 0.025 if k >= 5 else 0.0))
    faces, vs = mk.loft(rings, hull=False)
    allv = [v for ring in vs for v in ring]
    jitter(mk, [v for v in allv if v.co.y < 0.1], 0.02, 3.0, 5)
    return mk, 1.7


def lectern_book():
    """The open book on the lectern (the board's frame: rotated -0.45 about x at z 1.10). Two curled leaves, a spine, ink lines
    standing a hair proud of the leaf. Pivot = the lectern's."""
    mk = Mk(211, "cloth")
    r = mk.r
    M = Matrix.Translation(Vector((0, 0, 1.10))) @ Matrix.Rotation(-0.45, 4, 'X')
    z0, th = 0.062, 0.012

    def lift(xa):
        t = min(1.0, xa / 0.125)
        return 0.022 * (1 - t) ** 2 + 0.014 * t ** 3

    for sx in (-1.0, 1.0):
        rings = []
        for k in range(6):
            xa = 0.012 + 0.125 * k / 5
            x, zl = sx * xa, z0 + lift(xa)
            rings.append([M @ Vector((x, -0.16, zl)), M @ Vector((x, 0.16, zl)), M @ Vector((x, 0.16, zl + th)), M @ Vector((x, -0.16, zl + th))])
        mk.loft(rings if sx < 0 else list(reversed(rings)), top=True, bot=True, hull=False)
        for i in range(7):                                         # ink lines
            y = -0.12 + 0.04 * i
            ln = 0.095 - (0.035 if i in (3, 6) else 0.0)
            xa0, xa1 = 0.03, 0.03 + ln
            zt = z0 + th + max(lift(xa0), lift(xa1)) * 1.0 + 0.0006
            q = [(xa0, y - 0.004, zt), (xa1, y - 0.004, zt), (xa1, y + 0.004, zt), (xa0, y + 0.004, zt)]
            vb = [mk.bm.verts.new(M @ Vector((sx * a_, b_, c_))) for a_, b_, c_ in q]
            vt = [mk.bm.verts.new(M @ Vector((sx * a_, b_, c_ + 0.0012))) for a_, b_, c_ in q]
            mk.face(list(reversed(vb)) if sx > 0 else vb, TAG_INK, "cloth")
            mk.face(vt if sx > 0 else list(reversed(vt)), TAG_INK, "cloth")
            for j in range(4):
                mk.face([vb[j], vb[(j + 1) % 4], vt[(j + 1) % 4], vt[j]][::(1 if sx > 0 else -1)], TAG_INK, "cloth")
    return mk, 1.0


# --- walls -----------------------------------------------------------------------------------------------------------
def wall_body(seed, moss, tall=1.0, stump=False, ashlar=False):
    """A wall segment, unit: 1.0 long (x), z -0.2 .. top (the kit scales z to the wall's height and x to the segment's
    width), 0.62 thick tapering. Courses of 2-3 worn stones; a ragged top when `stump`."""
    st = "hewn" if ashlar else "stone"
    mk = Mk(seed, st)
    r = mk.r
    z = -0.2
    course = 0
    top = 0.5 if stump else tall
    while z < top - 0.02:
        ch = r.uniform(0.17, 0.34) if not ashlar else 0.28
        ch = min(ch, top - z + 0.04) if not stump else ch
        wv = max(0.62 - 0.07 * course, 0.38)
        n = 2 if r.random() < 0.6 and not ashlar else (3 if not ashlar else 2)
        if ashlar and course % 2:
            cuts = [0.0, 0.25, 0.75, 1.0]
        else:
            cuts = [0.0] + sorted(r.uniform(0.28, 0.72) for _ in range(n - 1)) + [1.0] if not ashlar else [0.0, 0.5, 1.0]
        for i in range(len(cuts) - 1):
            x0, x1 = cuts[i] - 0.5, cuts[i + 1] - 0.5
            hh = ch * (r.uniform(0.9, 1.0) if not stump else r.uniform(0.7, 1.05))
            if stump and z + ch > top - 0.1:
                hh = max(0.12, hh * r.uniform(0.5, 1.0))
            pillow(mk, Vector(((x0 + x1) / 2 + r.uniform(-0.015, 0.015), r.uniform(-0.055, 0.055) if not ashlar else r.uniform(-0.01, 0.01), z + hh / 2)),
                   ((x1 - x0) - 0.02, wv + r.uniform(-0.03, 0.03), hh), r.uniform(-0.12, 0.12) if not ashlar else 0.0, r.randrange(99999), 0.03 if not ashlar else 0.02, 0.012 if not ashlar else 0.003,
                   chip=0.015 if not ashlar else 0.0, tilt=(r.uniform(-0.05, 0.05), r.uniform(-0.06, 0.06)) if not ashlar else None, lite=True)
        z += ch * 0.97
        course += 1
    return mk, (1.6 if moss else 0.5)


def wall_cope():
    """A cope stone set on edge: 1.0 x 0.2 x 0.26, centre at the origin."""
    mk = Mk(260, "stone")
    pillow(mk, Vector((0, 0, 0.0)), (0.98, 0.22, 0.26), 0.0, 261, 0.05, 0.01, chip=0.02)
    return mk, 1.0


# --- the saint's plinth ------------------------------------------------------------------------------------------
def plinth_block():
    """A unit block (1 x 1 x 1, base at z 0): dressed ashlar worn at the edges, scaled to (0.95 s, 0.85 s, height)."""
    mk = Mk(301, "hewn")
    r = mk.r
    rings = [oct_ring(r, 0, 0, z, w, w, 0.045, 0.006, 0.0, None, 0.006 if z > 0.5 else 0.0) for z, w in ((0.0, 0.97), (0.04, 1.0), (0.5, 1.0), (0.94, 1.0), (1.0, 0.97))]
    faces, vs = mk.loft(rings, bot=True, hull=False)
    return mk, 1.0


def plinth_cap():
    """The moulded cap: 1.08 x 0.98 x 0.1, centred."""
    mk = Mk(302, "hewn")
    r = mk.r
    rings = [oct_ring(r, 0, 0, z, w * 1.08, w * 0.98, 0.03, 0.004) for z, w in ((-0.05, 0.9), (-0.035, 0.9), (-0.02, 0.97), (0.0, 0.96), (0.015, 1.03), (0.04, 1.04), (0.05, 0.93))]
    mk.loft(rings, bot=True, hull=False)
    return mk, 1.0


def plinth_base():
    """The plinth's moulded foot: two steps and a torus roll, 1.12 x 1.0, 0.13 high, base at z 0."""
    mk = Mk(303, "hewn")
    r = mk.r
    rings = [oct_ring(r, 0, 0, z, w * 1.12, w * 1.0, 0.03, 0.004) for z, w in ((0.0, 0.97), (0.04, 1.0), (0.06, 1.0), (0.075, 0.93), (0.095, 0.95), (0.115, 0.93), (0.13, 0.86))]
    mk.loft(rings, bot=True, hull=False)
    return mk, 1.0


# --- the saint (a signed-distance sculpt) ------------------------------------------------------------------------------
def _keys_at(keys, z):
    ks = sorted(keys)
    for i in range(len(ks) - 1):
        if ks[i][0] <= z <= ks[i + 1][0]:
            t = (z - ks[i][0]) / max(ks[i + 1][0] - ks[i][0], 1e-6)
            return [ks[i][j] + (ks[i + 1][j] - ks[i][j]) * t for j in range(6)]
    return list(ks[-1] if z > ks[-1][0] else ks[0])


def saint_field(variant):
    """A hooded saint, ~2.0 m, feet at z 0, facing +y. Crisp carved folds: two tiers of pleat cones (smooth-united with a tight blend, so the
    creases stay sharp) offset at the knee, a rope belt, a pooled hem; a cowl with the face in its shadow; sleeves; hands on one object per
    variant: 0 a bowl of coals (whole), 1 a lantern (face struck away), 2 a book (face and right hand taken), 3 a sword (headless)."""
    import quad_sdf as Q
    F = Q.Field()
    rr = random.Random(11 + variant)
    keys = [(0.0, 0, 0, 0.36, 0.27, 0.26), (0.14, 0, 0, 0.36, 0.27, 0.26), (0.6, 0, 0.0, 0.29, 0.215, 0.2), (1.1, 0, 0.01, 0.24, 0.18, 0.16),
            (1.45, 0, 0.0, 0.23, 0.17, 0.15), (1.6, 0, 0.0, 0.15, 0.12, 0.11), (1.68, 0, 0.0, 0.07, 0.06, 0.06)]
    F.add(Q.Loft(keys), 0.02, "robe")

    def surf(z, th, grow=1.0):
        k = _keys_at(keys, z)
        c, s = math.cos(th), math.sin(th)
        return Vector((k[3] * c * grow, (k[4] if s > 0 else k[5]) * s * grow, z))

    # broad folds of different widths: each starts at the belt or the knee, tapers and merges into the flat cloth between
    folds = [(30, 0.6, 0.085, 1.08), (58, 0.95, 0.06, 1.1), (80, 0.56, 0.115, 1.14), (108, 0.95, 0.07, 1.1), (131, 0.6, 0.13, 1.16),
             (158, 0.92, 0.075, 1.1), (190, 0.9, 0.11, 1.12), (232, 0.6, 0.15, 1.16), (274, 0.95, 0.12, 1.12), (318, 0.6, 0.1, 1.14), (352, 0.9, 0.075, 1.1)]
    for deg, ztop, rad, gr in folds:
        th = math.radians(deg + rr.uniform(-3, 3))
        zb = rr.choice((0.02, 0.05, 0.1, 0.14))                      # the hem breaks unevenly
        a_ = surf(zb, th, gr)
        m_ = surf((zb + ztop) * 0.5, th + 0.05 * rr.uniform(-1, 1), 1.04)
        b_ = surf(ztop, th, 1.0)
        F.add(Q.RoundCone(a_, m_, rad, rad * 0.62), 0.02, "fold")
        F.add(Q.RoundCone(m_, b_, rad * 0.62, 0.02), 0.02, "fold")
    # one knee pushes the cloth forward, the folds draping from it
    F.add(Q.Ell((-0.085, 0.215, 0.62), (0.115, 0.1, 0.17), (0.35, 0.0, 0.0)), 0.07, "knee")
    F.add(Q.RoundCone((-0.085, 0.24, 0.5), (-0.1, 0.27, 0.2), 0.085, 0.07), 0.05, "knee")
    # the pooled hem and a few heavy drops of cloth over it
    F.add(Q.Ell((0, 0, 0.05), (0.45, 0.36, 0.07)), 0.05, "hem")
    for i in range(6):
        th = math.tau * i / 6 + 0.5 + rr.uniform(-0.3, 0.3)
        sz = rr.uniform(0.07, 0.15)
        F.add(Q.Ell((math.cos(th) * 0.42, math.sin(th) * 0.34, 0.05), (sz, sz * 0.8, 0.05), (0, 0, th)), 0.05, "hem")
    # the scapular hanging down the front, the rope belt with its knot and tails
    F.add(Q.Box((0, 0.2, 0.86), (0.07, 0.026, 0.5), 0.01), 0.012, "stole")
    for i in range(16):
        t0, t1 = math.tau * i / 16, math.tau * (i + 1) / 16
        k = _keys_at(keys, 0.98)
        F.add(Q.RoundCone(Vector((math.cos(t0) * (k[3] + 0.012), math.sin(t0) * (k[4] + 0.012), 0.98)), Vector((math.cos(t1) * (k[3] + 0.012), math.sin(t1) * (k[4] + 0.012), 0.98)), 0.019, 0.019), 0.01, "cord")
    F.add(Q.Ell((0.07, 0.205, 0.98), (0.04, 0.03, 0.04)), 0.015, "cord")
    F.add(Q.RoundCone((0.06, 0.215, 0.95), (0.075, 0.235, 0.52), 0.017, 0.02), 0.01, "cord")
    F.add(Q.RoundCone((0.09, 0.21, 0.95), (0.11, 0.23, 0.6), 0.015, 0.017), 0.01, "cord")
    # the mantle over the shoulders
    F.add(Q.Ell((0, 0.0, 1.47), (0.31, 0.225, 0.14)), 0.05, "mantle")
    F.add(Q.Ell((0, -0.1, 1.58), (0.2, 0.13, 0.2)), 0.07, "mantle")
    # arms: upper arms, wide sleeves forward, a hanging sleeve panel below the elbow
    for s in (-1.0, 1.0):
        sh, el = Vector((0.235 * s, 0.0, 1.47)), Vector((0.27 * s, 0.05, 1.12))
        wr = Vector((0.085 * s, 0.27, 1.1))
        F.add(Q.RoundCone(sh, el, 0.085, 0.098), 0.03, "arm")
        F.add(Q.RoundCone(el + Vector((0.01 * s, -0.02, -0.06)), Vector((0.31 * s, 0.07, 0.62)), 0.07, 0.045), 0.045, "sleeve")
        if variant == 2 and s > 0:
            F.add(Q.RoundCone(el, el + Vector((-0.06, 0.1, -0.02)), 0.1, 0.085), 0.03, "arm")
            F.sub(Q.Box(el + Vector((-0.06, 0.17, -0.02)), (0.12, 0.05, 0.12), 0.01, (0.4, 0.2, 0.3)), 0.01)
            continue
        F.add(Q.RoundCone(el, wr, 0.098, 0.118), 0.025, "arm")
        F.add(Q.Ell(wr + Vector((0.0, 0.0, -0.01)), (0.125, 0.09, 0.07)), 0.03, "cuff")
        F.add(Q.Ell(wr + Vector((-0.01 * s, 0.07, 0.0)), (0.042, 0.06, 0.038)), 0.015, "hand")
        for j in range(3):
            F.add(Q.RoundCone(wr + Vector((-0.02 * s + 0.017 * j * s, 0.1, 0.005)), wr + Vector((-0.02 * s + 0.017 * j * s, 0.15, -0.02)), 0.011, 0.009), 0.008, "hand")
    # the object
    ox, oy, oz = 0.0, 0.31, 1.12
    if variant == 0:
        F.add(Q.Ell((0, 0.33, 1.1), (0.12, 0.12, 0.045)), 0.03, "bowl")
        F.add(Q.RoundCone((0, 0.33, 1.11), (0, 0.33, 1.185), 0.095, 0.17), 0.02, "bowl")
        F.sub(Q.Ell((0, 0.33, 1.235), (0.15, 0.15, 0.07)), 0.015)
        for q in range(7):
            ca = q * 0.9
            F.add(Q.Ell((math.cos(ca) * 0.06 * (q > 0), 0.33 + math.sin(ca) * 0.06 * (q > 0), 1.16), (0.04, 0.04, 0.025)), 0.02, "coals")
    elif variant == 1:                                              # a lantern: a frame with its windows cut, a pyramid hat, a ring
        F.add(Q.Box((ox, oy, oz + 0.03), (0.065, 0.065, 0.1), 0.008), 0.01, "lantern")
        F.sub(Q.Box((ox, oy, oz + 0.03), (0.047, 0.1, 0.075), 0.004), 0.004)
        F.sub(Q.Box((ox, oy, oz + 0.03), (0.1, 0.047, 0.075), 0.004), 0.004)
        F.add(Q.Box((ox, oy, oz + 0.14), (0.085, 0.085, 0.015), 0.006), 0.01, "lantern")
        F.add(Q.RoundCone((ox, oy, oz + 0.155), (ox, oy, oz + 0.215), 0.07, 0.012), 0.008, "lantern")
        F.add(Q.Box((ox, oy, oz - 0.085), (0.075, 0.075, 0.012), 0.005), 0.008, "lantern")
        for i in range(8):
            a0, a1 = math.pi * i / 8, math.pi * (i + 1) / 8
            F.add(Q.RoundCone((ox + math.cos(a0) * 0.05, oy, oz + 0.2 + math.sin(a0) * 0.05), (ox + math.cos(a1) * 0.05, oy, oz + 0.2 + math.sin(a1) * 0.05), 0.008, 0.008), 0.005, "lantern")
    elif variant == 2:                                              # a book held to the chest in the left hand
        F.add(Q.Box((-0.05, 0.285, 1.2), (0.09, 0.024, 0.115), 0.006, (-0.2, 0.0, 0.0)), 0.008, "book")
        F.sub(Q.Box((-0.05, 0.31, 1.2), (0.078, 0.004, 0.103), 0.002, (-0.2, 0.0, 0.0)), 0.003)
        F.add(Q.Box((-0.05, 0.285, 1.2), (0.094, 0.009, 0.119), 0.004, (-0.2, 0.0, 0.0)), 0.004, "book")
    else:                                                           # a sword, point down, both hands on the pommel
        F.add(Q.Box((0, 0.31, 0.52), (0.032, 0.012, 0.44), 0.004), 0.004, "sword")
        F.add(Q.RoundCone((0, 0.31, 0.08), (0, 0.31, 0.04), 0.014, 0.003), 0.003, "sword")
        F.add(Q.Box((0, 0.31, 0.97), (0.14, 0.022, 0.022), 0.008), 0.006, "sword")
        F.add(Q.RoundCone((0, 0.31, 0.98), (0, 0.31, 1.12), 0.015, 0.015), 0.006, "sword")
        F.add(Q.Ell((0, 0.31, 1.15), (0.028, 0.028, 0.028)), 0.006, "sword")
    # the head: a pointed cowl, the face deep in its shadow, or a broken neck
    if variant == 3:
        F.add(Q.RoundCone((0, 0, 1.55), (0, 0, 1.69), 0.13, 0.095), 0.04, "neck")
        F.sub(Q.Box((0.0, 0.0, 1.8), (0.2, 0.2, 0.1), 0.01, (0.3, 0.2, 0.0)), 0.01)
    else:
        F.add(Q.Ell((0, -0.04, 1.78), (0.185, 0.19, 0.22)), 0.05, "hood")
        F.add(Q.RoundCone((0, -0.06, 1.86), (0, -0.13, 2.02), 0.11, 0.03), 0.06, "hood")
        F.add(Q.RoundCone((-0.17, 0.02, 1.66), (-0.14, 0.12, 1.84), 0.04, 0.035), 0.02, "hood")    # the cowl's rolled edge
        F.add(Q.RoundCone((0.17, 0.02, 1.66), (0.14, 0.12, 1.84), 0.04, 0.035), 0.02, "hood")
        F.sub(Q.Ell((0, 0.235, 1.775), (0.15, 0.13, 0.19)), 0.025)
        F.add(Q.Ell((0, 0.04, 1.76), (0.095, 0.1, 0.135)), 0.02, "face")
        F.add(Q.Ell((0, 0.115, 1.805), (0.08, 0.035, 0.02)), 0.025, "face")
        if variant != 1:
            F.add(Q.Ell((0, 0.138, 1.757), (0.02, 0.035, 0.046)), 0.015, "face")
            F.add(Q.Ell((0, 0.12, 1.69), (0.045, 0.035, 0.03)), 0.015, "face")
            F.add(Q.Ell((0, 0.123, 1.718), (0.032, 0.012, 0.009)), 0.008, "face")
            for s in (-1.0, 1.0):
                F.add(Q.Ell((0.05 * s, 0.1, 1.735), (0.032, 0.028, 0.035)), 0.02, "face")
                F.sub(Q.Ell((0.036 * s, 0.128, 1.782), (0.019, 0.016, 0.011)), 0.008)
        else:
            F.sub(Q.Box((0.0, 0.215, 1.74), (0.14, 0.09, 0.17), 0.01, (0.0, 0.0, 0.0)), 0.012)
            for q in range(5):
                F.sub(Q.Box((rr.uniform(-0.05, 0.05), 0.126, 1.67 + 0.045 * q), (0.03, 0.015, 0.008), 0.003, (0.3, rr.uniform(-0.5, 0.5), rr.uniform(-0.6, 0.6))), 0.004)
    return F


def decimate(P, quads, target):
    """quad_sdf output -> a bpy mesh decimated to ~`target` triangles; returns (verts [Vector], faces [[i]])."""
    me = bpy.data.meshes.new("sdf")
    me.from_pydata([tuple(p) for p in P.tolist()], [], [tuple(int(i) for i in q) for q in quads])
    ob = bpy.data.objects.new("sdf", me)
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    ntri = len(bm.faces)
    bm.to_mesh(me)
    bm.free()
    md = ob.modifiers.new("d", 'DECIMATE')
    md.ratio = min(1.0, target / max(ntri, 1))
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    verts = [v.co.copy() for v in me2.vertices]
    faces = [list(p.vertices) for p in me2.polygons]
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    bpy.data.meshes.remove(me2)
    return verts, faces


def sdf_into(mk, F, voxel, target, st, ao_samples=(0.03, 0.08, 0.16), wear=0.0025):
    import quad_sdf as Q
    import numpy as np
    P, quads = Q.mesh(F, voxel=voxel, log=lambda *a: None)
    verts, faces = decimate(P, quads, target)
    bm = mk.bm
    bv = [bm.verts.new(v) for v in verts]
    for f in faces:
        mk.face([bv[i] for i in f], 0, st)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    # a little chisel wear along the normal, then the occlusion from the field itself
    for v in bv:
        v.co += v.normal * (wear * fbm(v.co * 9.0 + Vector((mk.seed, 0, 0)), 2))
    arr = np.array([tuple(v.co) for v in bv], dtype=np.float32)
    nrm = np.array([tuple(v.normal) for v in bv], dtype=np.float32)
    ao = np.zeros(len(arr), dtype=np.float32)
    for d in ao_samples:
        ao += np.clip(F.eval_culled(arr + nrm * d, pad=0.3) / d, 0.0, 1.0)
    ao = 0.5 + 0.5 * ao / len(ao_samples)
    for v, a in zip(bv, ao):
        AO[(round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3))] = float(a)
    return bv


def saint(variant):
    mk = Mk(400 + variant, "hewn")
    sdf_into(mk, saint_field(variant), 0.013, 9000, "hewn")
    return mk, 1.1


# --- the cart ---------------------------------------------------------------------------------------------------------
def put(mk, vs, M):
    flat = [v for item in vs for v in (item if isinstance(item, list) else [item])]
    bmesh.ops.transform(mk.bm, matrix=M, verts=[v for v in flat if v.is_valid])


def beam(mk, a, b, w, h, st="timber", seed=1, M=None, n=6, e=0.55, j=0.004, tag=0, ref=Vector((0, 0, 1)), taper=1.0, bow=0.0):
    """A squared, worn beam a -> b (section w x h about the beam's frame)."""
    r = random.Random(seed)
    a, b = Vector(a), Vector(b)
    pts = [a.lerp(b, t) + Vector((0, 0, 1)).cross(b - a).normalized() * 0 for t in (0.0, 0.25, 0.75, 1.0)]
    if bow:
        pts[1] += Vector((0, 0, bow))
        pts[2] += Vector((0, 0, bow))
    secs = [(w * 0.88, h * 0.88), (w, h), (w * taper, h * taper), (w * 0.9 * taper, h * 0.9 * taper)]
    faces, vs = sweep(mk, pts, secs, n, e, st, tag, True, True, 0.0, ref, r, j)
    if M is not None:
        put(mk, vs, M)
    return vs


def lathe_x(mk, prof, n=8, st=None, tag=0, M=None, j=0.0, r=None):
    """A solid of revolution about the x axis: prof = [(x, radius)]."""
    if st:
        mk.cur = st
    rings = []
    for x, rad in prof:
        ring = []
        for k in range(n):
            a = math.tau * k / n
            q = rad + (r.uniform(-j, j) if r else 0)
            ring.append(Vector((x, math.cos(a) * q, math.sin(a) * q)))
        rings.append(ring)
    faces, vs = mk.loft(rings, top=True, bot=True, tag=tag, hull=False)
    if M is not None:
        put(mk, vs, M)
    return vs


def wheel(mk, M, r=0.55, seed=3):
    """A spoked cart wheel, axle along local x, rolling on local y-z: felloes, an iron tyre, eight spokes, a hub."""
    rn = random.Random(seed)
    nf = 8
    rm = r * 0.9
    for i in range(nf):
        a0 = math.tau * i / nf + 0.02
        a1 = math.tau * (i + 1) / nf - 0.02
        path = []
        for t in (0.0, 0.33, 0.66, 1.0):
            a = a0 + (a1 - a0) * t
            path.append(Vector((0.0, math.cos(a) * rm, math.sin(a) * rm)))
        _, vs = sweep(mk, path, [(0.042, 0.032)] * 4, 6, 0.6, "timber", 0, True, True, 0.0, Vector((1, 0, 0)), rn, 0.003)
        put(mk, vs, M)
    path = [Vector((0.0, math.cos(math.tau * k / 18) * r, math.sin(math.tau * k / 18) * r)) for k in range(19)]
    _, vs = sweep(mk, path, [(0.046, 0.012)] * 19, 4, 0.5, "iron", TAG_IRONBAND, False, False, 0.0, Vector((1, 0, 0)))
    put(mk, vs, M)
    for i in range(8):
        a = math.tau * i / 8 + 0.1
        d = Vector((0.0, math.cos(a), math.sin(a)))
        path = [d * 0.08, d * (rm - 0.03)]
        _, vs = sweep(mk, path, [(0.026, 0.021), (0.017, 0.014)], 6, 0.6, "timber", 0, True, True, 0.0, Vector((1, 0, 0)), rn, 0.002)
        put(mk, vs, M)
    lathe_x(mk, [(-0.1, 0.07), (-0.08, 0.1), (-0.02, 0.115), (0.04, 0.115), (0.08, 0.1), (0.1, 0.07)], 10, "timber", 0, M, 0.004, rn)
    lathe_x(mk, [(-0.14, 0.04), (-0.1, 0.05), (0.1, 0.05), (0.14, 0.04)], 8, "iron", 0, M)


def cart(broken, load):
    """Godot frame notes: bed long axis = Blender y (front = +y: the shafts), width = x. Broken: tilted bed (a wheel off)."""
    mk = Mk(430 + (5 if broken else 0) + {"none": 0, "hay": 1, "sacks": 2}[load], "timber")
    r = mk.r
    wr = 0.55
    drop = 0.3 if broken else 0.0
    tilt = (Matrix.Rotation(0.22, 4, 'Y') @ Matrix.Rotation(0.06, 4, 'X')) if broken else Matrix.Identity(4)
    bedz = wr + 0.12 - drop
    B = Matrix.Translation(Vector((0, 0, bedz))) @ tilt            # the bed's frame (its origin the bed's centre)
    # bed boards
    for i in range(5):
        x = -0.52 + 0.26 * i
        vs = pillow(mk, Vector((x, 0, 0)), (0.255, 2.2, 0.07), 0.0, 40 + i, 0.012, 0.004, "timber", chip=0.0, lite=True)
        put(mk, vs, B)
    for sx in (-0.4, 0.4):                                         # the bearers under the boards
        beam(mk, (sx, -1.05, -0.075), (sx, 1.05, -0.075), 0.045, 0.04, "timber", 60, B)
    for sx in (-1.0, 1.0):                                         # the side boards, two to a side, on stakes
        for zc, hh in ((0.12, 0.14), (0.31, 0.12)):
            vs = pillow(mk, Vector((sx * 0.635, 0.0, zc)), (0.055, 2.2, hh), 0.0, 70 + int(zc * 10), 0.012, 0.004, "timber", lite=True)
            put(mk, vs, B)
        for yy in (-1.05, -0.35, 0.35, 1.05):
            beam(mk, (sx * 0.665, yy, -0.04), (sx * 0.665, yy, 0.42), 0.032, 0.032, "timber", 80 + int(yy * 10), B, 6, 0.6)
    for k, zc in enumerate((0.1, 0.27)):                           # the tailboard (-y)
        vs = pillow(mk, Vector((0, -1.08, zc + 0.04)), (1.3, 0.055, 0.16), 0.0, 90 + k, 0.012, 0.004, "timber", lite=True)
        put(mk, vs, B)
    beam(mk, (-0.85, 0.12, -0.1), (0.85, 0.12, -0.1), 0.05, 0.045, "timber", 95, B, 8, 0.8)      # the axle tree under the bed
    # shafts to the ground in front, tied by a cross bar
    tips = []
    for sx in (-1.0, 1.0):
        s0 = (B @ Vector((sx * 0.45, 0.95, -0.05)))
        s1 = Vector((sx * 0.4, 2.6, 0.07))
        mid = s0.lerp(s1, 0.5) + Vector((0, 0, 0.02))
        sweep(mk, [s0 - Vector((0, 0.9, 0)) * 0 + (B @ Vector((sx * 0.45, -0.4, -0.05)) - s0) * 0.0, s0, mid, s1], [(0.042, 0.04), (0.04, 0.038), (0.036, 0.034), (0.03, 0.028)], 6, 0.6, "timber", 0, True, True, 0.0, Vector((0, 0, 1)), r, 0.003)
        tips.append(s1)
    beam(mk, Vector((-0.4, 1.9, 0.45)) * 0 + (tips[0] + Vector((0, -0.6, 0.18))), tips[1] + Vector((0, -0.6, 0.18)), 0.025, 0.025, "timber", 96, None, 6, 0.8)
    # wheels
    for sx in (-1.0, 1.0):
        if broken and sx > 0:
            Mw = Matrix.Translation(Vector((1.6, -0.8, 0.07))) @ Matrix.Rotation(math.pi / 2, 4, 'Y') @ Matrix.Rotation(-0.3, 4, 'X')
            wheel(mk, Mw, wr, 11)
        else:
            wheel(mk, Matrix.Translation(Vector((sx * 0.78, -0.1, wr))), wr, 12 + int(sx))
            beam(mk, (sx * 0.5, -0.1, wr), (sx * 0.9, -0.1, wr), 0.034, 0.034, "iron", 97, None, 8, 0.9)
    if load == "hay":
        res = bmesh.ops.create_icosphere(mk.bm, subdivisions=3, radius=1.0)
        for v in res["verts"]:
            p = v.co.copy()
            k = 1.0 + 0.16 * fbm(p * 2.4 + Vector((3, 1, 2)), 3)
            p = Vector((p.x * 0.6 * k, p.y * 1.0 * k, max(p.z, -0.18) * 0.36 * k))
            v.co = B @ (p + Vector((0, 0, 0.3)))
        face_set(mk, list({f for v in res["verts"] for f in v.link_faces}), "thatch", TAG_HAY)
        for i in range(14):                                        # straw ends sticking out
            a = r.uniform(0, math.tau)
            c = B @ Vector((math.cos(a) * 0.5, math.sin(a) * 0.9, 0.38 + 0.1 * math.sin(a * 2)))
            d = Vector((math.cos(a), math.sin(a), 0.5)).normalized()
            sweep(mk, [c, c + d * 0.1, c + d * 0.2 + Vector((0, 0, -0.04))], [(0.006, 0.0025), (0.005, 0.002), (0.0008, 0.0008)], 4, 1.0, "thatch", TAG_HAY, True, True)
    elif load == "sacks":
        for i in range(4):
            res = bmesh.ops.create_icosphere(mk.bm, subdivisions=2, radius=1.0)
            yaw = r.uniform(-0.6, 0.6)
            cx = r.uniform(-0.3, 0.3)
            cy = 0.6 - 0.4 * i
            M2 = B @ Matrix.Translation(Vector((cx, cy, 0.04 + 0.2))) @ Matrix.Rotation(yaw, 4, 'Z')
            for v in res["verts"]:
                p = v.co.copy()
                neck = smooth(0.45, 1.0, p.z)
                k = 1.0 + 0.14 * fbm(p * 2.0 + Vector((i, 4, 2)), 2)
                v.co = M2 @ Vector((p.x * 0.25 * k * (1 - 0.65 * neck), p.y * 0.36 * k * (1 - 0.65 * neck), p.z * 0.2 * k + 0.02 * neck))
            face_set(mk, list({f for v in res["verts"] for f in v.link_faces}), "cloth", TAG_SACK)
    return mk, 1.0


def lone_wheel():
    """A wheel on its own (a fallen cart's): hub at the origin, axle along x, radius 0.55."""
    mk = Mk(440, "timber")
    wheel(mk, Matrix.Identity(4), 0.55, 21)
    return mk, 1.0


# --- the scarecrow -----------------------------------------------------------------------------------------------------
def scarecrow():
    mk = Mk(450, "timber")
    r = mk.r
    sweep(mk, [Vector((0, 0, -0.2)), Vector((0, 0, 0.5)), Vector((0, 0, 1.5)), Vector((0, 0, 2.2))], [(0.045, 0.045)] * 3 + [(0.035, 0.035)], 7, 0.7, "timber", 0, True, True, 0.0, Vector((1, 0, 0)), r, 0.004)
    sweep(mk, [Vector((-0.78, 0, 1.55)), Vector((-0.3, 0, 1.55)), Vector((0.3, 0, 1.55)), Vector((0.78, 0, 1.56))], [(0.034, 0.034)] * 4, 6, 0.7, "timber", 0, True, True, 0.0, Vector((0, 1, 0)), r, 0.003)
    # the coat: a ragged cloth bell, flattened front-back, hem torn into tongues
    rings = []
    for z, rx, ry in ((1.64, 0.2, 0.12), (1.45, 0.27, 0.15), (1.1, 0.31, 0.17), (0.78, 0.34, 0.19)):
        rings.append(ring_poly(12, rx, ry, z, 0, 0, 0.0, 0.8, r, 0.01, 0.06, z))
    for k, p in enumerate(rings[-1]):
        p.z -= (0.24 if k % 3 == 1 else (0.1 if k % 3 == 2 else 0.0)) + r.uniform(0.0, 0.08)
    for k, p in enumerate(rings[-2]):
        p.x *= 1.0 + 0.05 * math.sin(k * 2.1)
    mk.cur = "cloth"
    mk.loft(rings, top=True, bot=False, tag=TAG_RAG, hull=False)
    for s in (-1.0, 1.0):                                          # sleeves along the crossbar, ragged cuffs
        path = [Vector((0.1 * s, 0.0, 1.57)), Vector((0.42 * s, 0.0, 1.55)), Vector((0.72 * s, 0.02, 1.4)), Vector((0.8 * s, 0.03, 1.28))]
        _, vs = sweep(mk, path, [(0.1, 0.085), (0.095, 0.08), (0.085, 0.07), (0.06, 0.055)], 8, 0.9, "cloth", TAG_RAG, True, False, 0.0, Vector((0, 0, 1)), r, 0.012)
        for k, v in enumerate(vs[-1]):
            v.co.z -= 0.0 if k % 2 else 0.07
        for i in range(5):                                         # straw out of the cuff
            a = i * 1.2 + (0.0 if s > 0 else 2.0)
            c = path[-1] + Vector((0.0, math.cos(a) * 0.03, math.sin(a) * 0.03 - 0.04))
            d = Vector((0.3 * s, math.cos(a) * 0.3, -0.7)).normalized()
            sweep(mk, [c, c + d * 0.09, c + d * 0.2], [(0.006, 0.0025), (0.005, 0.002), (0.0008, 0.0008)], 4, 1.0, "thatch", TAG_HAY, True, True)
    # a sack head, a patched face, a floppy hat
    res = bmesh.ops.create_icosphere(mk.bm, subdivisions=3, radius=1.0)
    for v in res["verts"]:
        p = v.co.copy()
        k = 1.0 + 0.1 * fbm(p * 2.5 + Vector((9, 2, 1)), 2)
        v.co = Vector((p.x * 0.16 * k, p.y * 0.155 * k, p.z * 0.2 * k + 1.98))
    face_set(mk, list({f for v in res["verts"] for f in v.link_faces}), "cloth", TAG_SACK)
    for s in (-1.0, 1.0):
        res = bmesh.ops.create_icosphere(mk.bm, subdivisions=1, radius=1.0)
        for v in res["verts"]:
            v.co = Vector((v.co.x * 0.026 + 0.055 * s, v.co.y * 0.012 + 0.15, v.co.z * 0.03 + 2.02))
        face_set(mk, list({f for v in res["verts"] for f in v.link_faces}), "cloth", TAG_INK)
    for q in range(5):                                             # the stitched mouth
        x = -0.06 + 0.03 * q
        res = bmesh.ops.create_icosphere(mk.bm, subdivisions=1, radius=1.0)
        for v in res["verts"]:
            v.co = Vector((v.co.x * 0.008 + x, v.co.y * 0.006 + 0.15, v.co.z * 0.02 + 1.92 + (0.01 if q % 2 else 0.0)))
        face_set(mk, list({f for v in res["verts"] for f in v.link_faces}), "cloth", TAG_INK)
    for i in range(7):                                             # tufts of straw at the neck
        a = i * 0.9
        c = Vector((math.cos(a) * 0.09, math.sin(a) * 0.09, 1.7))
        d = Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 0.6)).normalized()
        sweep(mk, [c, c + d * 0.07, c + d * 0.15], [(0.006, 0.0025), (0.005, 0.002), (0.0008, 0.0008)], 4, 1.0, "thatch", TAG_HAY, True, True)
    hat = []
    Mh = Matrix.Translation(Vector((0, 0, 2.15))) @ Matrix.Rotation(0.2, 4, 'X') @ Matrix.Translation(Vector((0, 0, -2.15)))
    for z, rad in ((2.12, 0.33), (2.14, 0.31), (2.15, 0.17), (2.24, 0.115), (2.31, 0.075), (2.37, 0.03)):
        hat.append(ring_poly(12, rad, rad, z, 0, 0, 0.0, 1.0, r, 0.008, 0.08, z))
    mk.cur = "cloth"
    faces, vs = mk.loft(hat, top=True, bot=True, tag=TAG_HAT, hull=False)
    put(mk, vs, Mh)
    return mk, 1.0


# --- the lamp post -----------------------------------------------------------------------------------------------------
def lamp_post(lit):
    mk = Mk(470, "hewn")
    r = mk.r
    pillow(mk, Vector((0, 0, 0.06)), (0.46, 0.46, 0.12), 0.0, 471, 0.03, 0.004, "hewn")
    pillow(mk, Vector((0, 0, 0.2)), (0.32, 0.32, 0.18), 0.0, 472, 0.025, 0.004, "hewn")
    sweep(mk, [Vector((0, 0, 0.27)), Vector((0, 0, 0.8)), Vector((0, 0, 1.6)), Vector((0, 0, 2.42))], [(0.075, 0.075), (0.07, 0.07), (0.066, 0.066), (0.06, 0.06)], 8, 0.85, "timber", 0, True, True, 0.0, Vector((1, 0, 0)), r, 0.003)
    for zb in (0.7, 1.5):
        sweep(mk, [Vector((0, 0, zb - 0.025)), Vector((0, 0, zb + 0.025))], [(0.088, 0.088)] * 2, 8, 0.85, "iron", TAG_IRONBAND, True, True, 0.0, Vector((1, 0, 0)))
    pillow(mk, Vector((0, 0, 2.46)), (0.19, 0.19, 0.07), 0.0, 473, 0.02, 0.003, "timber")
    beam(mk, (0, -0.06, 2.3), (0, 0.56, 2.3), 0.04, 0.04, "timber", 474, None, 6, 0.6)
    beam(mk, (0, 0.0, 1.95), (0, 0.42, 2.28), 0.016, 0.016, "iron", 475, None, 4, 0.9)
    lz = 1.95
    ly = 0.48
    for sx in (-0.1, 0.1):                                         # the cage: four posts, top and bottom plates
        for sy in (-0.1, 0.1):
            sweep(mk, [Vector((sx, ly + sy, lz - 0.15)), Vector((sx, ly + sy, lz + 0.2))], [(0.013, 0.013)] * 2, 4, 0.9, "iron", 0, True, True)
    pillow(mk, Vector((0, ly, lz + 0.2)), (0.26, 0.26, 0.035), 0.0, 476, 0.01, 0.002, "iron", lite=True)
    pillow(mk, Vector((0, ly, lz - 0.16)), (0.22, 0.22, 0.035), 0.0, 477, 0.01, 0.002, "iron", lite=True)
    hat = [ring_poly(8, rad, rad, z, 0, ly, math.pi / 8, 1.0) for z, rad in ((lz + 0.215, 0.15), (lz + 0.25, 0.1), (lz + 0.3, 0.035), (lz + 0.33, 0.012))]
    mk.cur = "iron"
    mk.loft(hat, top=True, bot=True, hull=False)
    for dz in (0.0, 0.07):                                         # the ring the lantern hangs by
        pass
    sweep(mk, [Vector((0, ly, 2.28)), Vector((0, ly, 2.27 - 0.02)), Vector((0, ly, lz + 0.34))], [(0.006, 0.006)] * 3, 4, 1.0, "iron", 0, True, True)
    gst = "lampglass" if lit else "darkglass"
    glass = [ring_poly(8, rad, rad, z, 0, ly, math.pi / 8, 1.0) for z, rad in ((lz - 0.14, 0.075), (lz - 0.05, 0.112), (lz + 0.07, 0.115), (lz + 0.19, 0.08))]
    mk.cur = gst
    mk.loft(glass, top=True, bot=True, hull=False)
    return mk, 1.0


# --- the bench ---------------------------------------------------------------------------------------------------------
def bench():
    mk = Mk(480, "timber")
    r = mk.r
    vs = pillow(mk, Vector((0, 0, 0.44)), (1.6, 0.38, 0.08), 0.0, 481, 0.02, 0.006, "timber", chip=0.012)
    for sx in (-0.6, 0.6):
        pillow(mk, Vector((sx, 0, 0.19)), (0.22, 0.34, 0.37), r.uniform(-0.04, 0.04), r.randrange(99), 0.035, 0.007, "hewn", chip=0.01, tilt=(0.0, r.uniform(-0.02, 0.02)))
        pillow(mk, Vector((sx, 0, 0.035)), (0.27, 0.4, 0.07), 0.0, r.randrange(99), 0.03, 0.005, "hewn", lite=True)
    for sx in (-0.6, 0.6):
        for sy in (-0.1, 0.1):
            beam(mk, (sx, sy, 0.46), (sx, sy, 0.5), 0.014, 0.014, "iron", 482, None, 6, 0.8)
    return mk, 1.0


# --- fence -------------------------------------------------------------------------------------------------------------
def fence_post(split):
    mk = Mk(490 + split, "timber")
    r = mk.r
    path = [Vector((0, 0, -0.3)), Vector((0, 0, 0.0)), Vector((0, 0, 0.5)), Vector((0, 0, 1.0)), Vector((0, 0, 1.06))]
    secs = [(0.052, 0.05), (0.056, 0.054), (0.054, 0.052), (0.05, 0.048), (0.032, 0.03)]
    faces, vs = sweep(mk, path, secs, 8, 0.55, "timber", 0, True, True, 0.0, Vector((1, 0, 0)), r, 0.006)
    jitter(mk, [v for ring in vs for v in ring], 0.008, 4.0, 7)
    if split:                                                      # a split-off top
        for v in vs[-1] + vs[-2]:
            v.co.z -= max(0.0, v.co.x) * 0.9
    return mk, 1.0


def fence_rail():
    """Unit rail 1.0 long (x), 0.08 tall x 0.06 deep, a little bow and tapered ends."""
    mk = Mk(495, "timber")
    r = mk.r
    path = [Vector((-0.5, 0, 0.0)), Vector((-0.25, 0, 0.004)), Vector((0.25, 0, 0.004)), Vector((0.5, 0, 0.0))]
    secs = [(0.034, 0.026), (0.04, 0.03), (0.04, 0.03), (0.034, 0.026)]
    sweep(mk, path, secs, 6, 0.55, "timber", 0, True, True, 0.0, Vector((0, 0, 1)), r, 0.003)
    return mk, 1.0


# --- the site dressing's flagstones and rubble (core/world/realm/site_props.gd: Dress_flag, Dress_flag2, Dress_rubble, Dress_rubble2) ----------
def flagstone(i, moss, w, d):
    """A laid flagstone, w x d x ~0.13, foot at z 0: dressed edges chipped and worn; variant 1 is cracked across into two leaning halves."""
    mk = Mk(800 + i * 3 + (1 if moss else 0), "stone")
    r = mk.r
    h = 0.13 if w > 0.9 else 0.115
    if i % 2:
        gap = 0.03
        a = w * r.uniform(0.42, 0.58)
        pillow(mk, Vector((-(w - a) / 2 - gap / 2 + 0.0, 0.0, h / 2)), (a - gap / 2, d, h), r.uniform(-0.03, 0.03), r.randrange(99), 0.03, 0.01, chip=0.02, tilt=(0.0, 0.05))
        pillow(mk, Vector((a / 2 + gap / 2 + (w - a) / 2 - a / 2 + 0.0, 0.0, h / 2 - 0.01)), ((w - a) - gap / 2, d, h), r.uniform(-0.03, 0.03), r.randrange(99), 0.03, 0.01, chip=0.02, tilt=(0.0, -0.06))
    else:
        pillow(mk, Vector((0, 0, h / 2)), (w, d, h), r.uniform(-0.02, 0.02), r.randrange(99), 0.035, 0.012, chip=0.025)
    return mk, 1.7 if moss else 0.5


def site_rubble(i, moss):
    """A tumbled block ~0.42 x 0.36 x 0.26 with one or two broken chips beside it. Foot at z 0."""
    mk = Mk(820 + i * 3 + (1 if moss else 0), "stone")
    r = mk.r
    chunk(mk, Vector((0, 0, 0.13)), (0.21, 0.18, 0.15), rot=i * 1.3, seed=830 + i, subd=2, cuts=5, rough=0.12, tilt=(r.uniform(-0.15, 0.15), r.uniform(-0.15, 0.15)))
    for q in range(1 + i % 2):
        a = r.uniform(0, math.tau)
        chunk(mk, Vector((math.cos(a) * 0.27, math.sin(a) * 0.24, 0.05)), (0.08, 0.07, 0.06), rot=a, seed=850 + i * 3 + q, subd=1, cuts=3, rough=0.1)
    return mk, 1.5 if moss else 0.4


# MODELS-INSERT-MARKER (more builders go above)
# --- registry, export, preview -----------------------------------------------------------------------------------
REG = {}


def reg(name, fn, smooth_sets=(), sharp=50.0):
    REG[name] = (fn, smooth_sets, sharp)


for _m in (True, False):
    _t = "m" if _m else "p"
    for _i, _l in enumerate("abcd"):
        reg("field_%s_%s" % (_l, _t), (lambda i=_i, m=_m: field_stone(i, m)), ("stone",), 70.0)
        reg("rubble_%s_%s" % (_l, _t), (lambda i=_i, m=_m: rubble_chunk(i, m)), (), 40.0)
    for _i, _l in enumerate("abc"):
        reg("wall_%s_%s" % (_l, _t), (lambda i=_i, m=_m: wall_body(700 + i * 11, m)))
    reg("wall_stump_" + _t, (lambda m=_m: wall_body(790, m, stump=True)))
reg("wall_ashlar", lambda: wall_body(801, False, 1.0, False, True))
reg("wall_cope", wall_cope)
for _i, _l in enumerate("ab"):
    reg("flag_" + _l, (lambda i=_i: flagstone(i, False, 1.05, 0.8)), (), 40.0)
    reg("flag2_" + _l, (lambda i=_i: flagstone(i, True, 0.8, 0.62)), (), 40.0)
for _i, _l in enumerate("ab"):
    reg("site_rubble_" + _l, (lambda i=_i: site_rubble(i, False)), (), 40.0)
    reg("site_rubble2_" + _l, (lambda i=_i: site_rubble(i + 2, True)), (), 40.0)
reg("headstone_rough", headstone_rough)
for _k in range(4):
    reg("grave_%d" % _k, (lambda k=_k: grave(k)), ("stone",), 70.0)
for _i, _l in enumerate("abc"):
    reg("tuft_" + _l, (lambda i=_i: tuft(i)), ("thatch",), 80.0)
reg("rune_stone", rune_stone)
reg("lectern_book", lectern_book)
reg("plinth_block", plinth_block)
reg("plinth_cap", plinth_cap)
reg("plinth_base", plinth_base)
for _v in range(4):
    reg("saint_%d" % _v, (lambda v=_v: saint(v)), ("hewn",), 80.0)
for _b in (False, True):
    for _l in ("none", "hay", "sacks"):
        reg("cart_%s_%s" % ("broken" if _b else "whole", _l), (lambda b=_b, l=_l: cart(b, l)))
reg("scarecrow", scarecrow)
reg("wheel", lone_wheel)
reg("lamp_post_lit", lambda: lamp_post(True))
reg("lamp_post_dark", lambda: lamp_post(False))
reg("bench", bench)
reg("fence_post", lambda: fence_post(0))
reg("fence_post_b", lambda: fence_post(1))
reg("fence_rail", fence_rail)


def build(name):
    fn, sm, sharp = REG[name]
    out = fn()
    mk, moss = out[0], out[1]
    cname = "".join(w.capitalize() for w in name.split("_"))
    recalc(mk)
    objs = ps.finish(mk, cname, moss_k=moss, smooth_sets=sm, sharp=sharp)
    if not name.startswith("saint"):                    # doubled coplanar faces shimmer: lift or drop them (the sculpts have none)
        import flicker_lib
        flicker_lib.fix_objects(objs, label=name)
    for o in objs:                                      # the lit lantern's glass keeps its material name for the game
        if o.name.endswith("__lampglass"):
            o.data.materials.clear()
            o.data.materials.append(bpy.data.materials.new("lamp_glass"))
    return dict(objs=objs, empties=ps.empties(mk), path=os.path.join(PROPS, "lore_%s.glb" % name))


def montage(paths, out, size=480):
    import numpy as np
    ims = [bpy.data.images.load(p) for p in paths]
    W = sum(i.size[0] for i in ims)
    H = max(i.size[1] for i in ims)
    buf = np.zeros((H, W, 4), dtype=np.float32)
    x = 0
    for im in ims:
        a = np.empty(im.size[0] * im.size[1] * 4, dtype=np.float32)
        im.pixels.foreach_get(a)
        a = a.reshape(im.size[1], im.size[0], 4)
        buf[:a.shape[0], x:x + a.shape[1]] = a
        x += a.shape[1]
    res = bpy.data.images.new("montage", W, H)
    res.pixels.foreach_set(buf.ravel())
    res.filepath_raw = out
    res.file_format = 'PNG'
    res.save()
    for im in ims:
        bpy.data.images.remove(im)
    bpy.data.images.remove(res)


def preview(label, meshes, focus, far_m=30.0):
    """Four renders (q3 neutral at ~3 m, night front close, side, and a 30 m crop) joined into one strip."""
    os.makedirs(PREVIEW, exist_ok=True)
    sc = bpy.context.scene
    pvm = {}
    for o in meshes:
        st = o.data.materials[0].name if o.data.materials else "stone"
        if st not in pvm:
            if st in ("lampglass", "darkglass", "lamp_glass"):
                m = bpy.data.materials.new("pv_" + st)
                m.use_nodes = True
                b = m.node_tree.nodes["Principled BSDF"]
                lit = st != "darkglass"
                b.inputs["Base Color"].default_value = (1.0, 0.7, 0.3, 1) if lit else (0.04, 0.05, 0.07, 1)
                b.inputs["Emission Color"].default_value = (1.0, 0.55, 0.2, 1)
                b.inputs["Emission Strength"].default_value = 3.0 if lit else 0.0
                b.inputs["Roughness"].default_value = 0.2
                pvm[st] = m
            else:
                pvm[st] = ps.preview_material(st)
        o.data.materials.clear()
        o.data.materials.append(pvm[st])
    sc.render.engine = 'BLENDER_EEVEE'
    try:
        sc.eevee.taa_render_samples = 24
    except Exception:
        pass
    sc.view_settings.view_transform = 'Standard'
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    mn = Vector((min(p[i] for p in pts) for i in range(3)))
    mx = Vector((max(p[i] for p in pts) for i in range(3)))
    ctr = (mn + mx) / 2
    size = (mx - mn).length
    bpy.ops.mesh.primitive_circle_add(vertices=48, radius=max(size * 1.2, 2.0), fill_type='NGON', location=(ctr.x, ctr.y, -0.002))
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.09, 0.11, 0.07, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    bpy.context.active_object.data.materials.append(gm)
    cam_d = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam_d.lens = 50
    outs = []
    for light in ("neutral", "night"):
        for o in list(bpy.data.objects):
            if o.type == 'LIGHT':
                bpy.data.objects.remove(o)
        w = bpy.data.worlds.new(light)
        w.use_nodes = True
        bg = w.node_tree.nodes["Background"]
        sc.world = w
        if light == "neutral":
            bg.inputs[0].default_value = (0.55, 0.55, 0.58, 1)
            bg.inputs[1].default_value = 0.7
            sun = bpy.data.lights.new("sun", 'SUN')
            sun.energy = 2.6
            so = bpy.data.objects.new("sun", sun)
            sc.collection.objects.link(so)
            so.rotation_euler = (math.radians(50), 0, math.radians(150))
            views = [("q3", Vector((0.8, 0.85, 0.45)), size * 1.9, ctr, 480, None),
                     ("side", Vector((1.0, 0.06, 0.22)), size * 1.9, ctr, 480, None)]
        else:
            bg.inputs[0].default_value = (0.05, 0.07, 0.2, 1)
            bg.inputs[1].default_value = 0.8
            moon = bpy.data.lights.new("moon", 'SUN')
            moon.energy = 2.2
            moon.color = (0.62, 0.7, 1.0)
            mo = bpy.data.objects.new("moon", moon)
            sc.collection.objects.link(mo)
            mo.rotation_euler = (math.radians(55), 0, math.radians(145))
            warm = bpy.data.lights.new("fire", 'POINT')
            warm.energy = 90 * max(1.0, size) ** 2
            warm.color = (1.0, 0.62, 0.32)
            warm.shadow_soft_size = 0.1
            wo = bpy.data.objects.new("fire", warm)
            sc.collection.objects.link(wo)
            wo.location = ctr + Vector((size * 0.9, size * 1.0, -size * 0.1))
            views = [("front", Vector((0.25, 1.0, 0.25)), CLOSE[3] if CLOSE else size * 1.7, Vector(CLOSE[:3]) if CLOSE else ctr, 480, None),
                     ("far", Vector((0.5, 1.0, 0.05)), far_m, ctr, 1920, (0.46, 0.54))]
        for vn, d, dd, tgt, res, border in views:
            sc.render.resolution_x = sc.render.resolution_y = res
            sc.render.use_border = border is not None
            sc.render.use_crop_to_border = border is not None
            if border:
                sc.render.border_min_x = sc.render.border_min_y = border[0]
                sc.render.border_max_x = sc.render.border_max_y = border[1]
            cam.location = tgt + d.normalized() * dd
            cam.rotation_euler = (tgt - cam.location).to_track_quat('-Z', 'Y').to_euler()
            fp = os.path.join(PREVIEW, "_%s_%s_%s.png" % (label, light, vn))
            sc.render.filepath = fp
            bpy.ops.render.render(write_still=True)
            outs.append(fp)
    montage(outs, os.path.join(PREVIEW, "%s.png" % label))
    for fp in outs:
        os.remove(fp)


if __name__ == "__main__":
    names = ONLY or list(REG)
    for nm in names:
        ps.reset()
        b = build(nm)
        meshes = b["objs"]
        print("TRIS %-22s %5d  parts %s" % (nm, ps.tri_total(meshes), [o.name for o in meshes]))
        if DO_EXPORT:
            ps.export(meshes + b["empties"], b["path"])
        if PREVIEW:
            pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
            focus = sum(pts, Vector()) / len(pts)
            preview(nm, meshes, focus)
