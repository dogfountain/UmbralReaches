"""The quest props the camera frames (core/story/quest_props.gd: Edda's tongs, a name-slate, the Keg's mug, Father Harrow's
lantern, Joram's staff), modelled (30 Nov, the model check's code-built list, item 2: they were OssKit boxes; a mug of eight flat
staves, a square lantern). Round where the real thing is round: a turned stave mug with hoops and a handle, an eight-sided lantern
with a stepped hat and a bail, a tapering knotted staff, tongs whose jaws curve to meet. The parts are `<Part>__<set>` in the kit's
prop sets (iron, timber, slate, stone, cloth, daub; the lantern's glass `lampglass`, lit or dark at load), box UVs at the props'
tile, a vertex tone (darker underneath and into hollows). Origin at the foot, 1 BU = 1 m; Blender -Y is Godot +Z (the holders
turn them). The satchel is its own node, `Satchel__cloth`. Small: 60-400 triangles each, built at budget (reduce_lib.KEEP spares them the 10x export cut).

  props/quest_tongs.glb    two crossed iron arms, a rivet, curved jaws, cloth-bound grips, lying flat (0.55 m)
  props/quest_slate.glb    a chipped roof-slate with three chalked name lines, leaning on a stone
  props/quest_mug.glb      a stave mug, two iron hoops, a handle (origin at its base's centre, upright)
  props/quest_lantern.glb  foot, four posts, eight-sided glass belly, mid band, stepped hat, ring and bail (origin at the foot)
  props/quest_staff.glb    a 1.7 m knotted staff with a pale cloth grip, and the satchel he left (the staff stands from the origin)
What the tasks ask you to find (23 Dec: some seventy of them stood as one squared quarry block); the small ones lie on a flat
stone, so they are seen from standing height:
  props/quest_jar.glb  a corked oil jar     quest_weight.glb  a brass weight, or a hand-bell     quest_nail.glb  a door-nail
  quest_tags.glb  a box of iron tags        quest_token.glb   a pewter token on its cord         quest_key.glb   the sluice key
  quest_gauge.glb  a scored brass staff     quest_halter.glb  a leather strap with its bell      quest_haft.glb  a split axe-haft
  quest_axe.glb  an axe laid down           quest_rope.glb    a rope's end, coiled and knotted   quest_salt.glb  a block of salt
  quest_boots.glb  a pair of old boots      quest_shoe.glb    one of them, on its side           quest_peg.glb   a notched stake
  quest_keg.glb  a small roped keg          quest_board.glb   a tally-board

  tools/blender/run_guarded.sh blender -b -P tools/blender/quest_props.py [-- --only mug,lantern]
Runs in a live Blender too (scene "QuestProps"; the other scenes are left alone).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PROPS = os.path.join(ROOT, "art", "models", "props")
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []
TILE = 0.5            # metres per texture repeat on these small things
V = Vector


LEATHER = (0.42, 0.29, 0.21)      # a set's vertex tint (Part.tint): the kit has no leather, and its cloth is pale


class Part:
    def __init__(self):
        self.sets = {}
        self.tint = {}

    def bm(self, st):
        if st not in self.sets:
            self.sets[st] = bmesh.new()
        return self.sets[st]

    def tube(self, st, rings, n, cap0=True, cap1=True, rot=0.0, side=None):
        """Loft round rings [(centre, rx, rz)]; rx along `side` (default world X, or Y for a ring whose axis runs along X)."""
        bm = self.bm(st)
        loops = []
        for i, (c, rx, rz) in enumerate(rings):
            c = V(c)
            t = (V(rings[min(i + 1, len(rings) - 1)][0]) - V(rings[max(i - 1, 0)][0])).normalized()
            sd = V(side) if side else (V((1, 0, 0)) if abs(t.x) < 0.8 else V((0, 1, 0)))
            sd = (sd - t * sd.dot(t)).normalized()
            up = t.cross(sd).normalized()
            if rx <= 0.0:
                loops.append([bm.verts.new(c)])
                continue
            loops.append([bm.verts.new(c + sd * (math.cos(math.tau * (k + 0.5) / n + rot) * rx)
                                       + up * (math.sin(math.tau * (k + 0.5) / n + rot) * rz)) for k in range(n)])
        for a, b in zip(loops, loops[1:]):
            for k in range(n):
                k2 = (k + 1) % n
                if len(a) == 1:
                    bm.faces.new([a[0], b[k], b[k2]])
                elif len(b) == 1:
                    bm.faces.new([a[k], a[k2], b[0]])
                else:
                    bm.faces.new([a[k], a[k2], b[k2], b[k]])
        if cap0 and len(loops[0]) > 2:
            bm.faces.new(loops[0])
        if cap1 and len(loops[-1]) > 2:
            bm.faces.new(loops[-1])

    def lathe(self, st, prof, n, cap0=True, cap1=True, z0=V((0, 0, 0))):
        """Revolve [(r, z)] round Z in a fixed frame (a profile that turns back down, a lip, stays untwisted: tube() takes its frame
        from the rings' run and mirrors where it reverses)."""
        bm = self.bm(st)
        rings = []
        for r, z in prof:
            rings.append([bm.verts.new(z0 + V((math.cos(math.tau * k / n) * r, math.sin(math.tau * k / n) * r, z))) for k in range(n)])
        for a, b in zip(rings, rings[1:]):
            for k in range(n):
                k2 = (k + 1) % n
                bm.faces.new([a[k], a[k2], b[k2], b[k]])
        if cap0:
            bm.faces.new(rings[0][::-1])
        if cap1:
            bm.faces.new(rings[-1])

    def box(self, st, c, size, m=Matrix.Identity(3)):
        bm = self.bm(st)
        h = V(size) * 0.5
        vs = []
        for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
            vs.append(bm.verts.new(V(c) + m @ V((sx * h.x, sy * h.y, sz * h.z))))
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            bm.faces.new([vs[i] for i in f])


def rotz(a):
    return Matrix.Rotation(a, 3, 'Z')


def rotx(a):
    return Matrix.Rotation(a, 3, 'X')


# --- the props ---------------------------------------------------------------------------------------------------------
def tongs(p):
    # two long arms crossed at a rivet 0.12 m behind the jaws; each jaw bends in to meet the other; grips wrapped in cloth
    for s in (-1.0, 1.0):
        a = 0.17 * s
        d = V((math.sin(a), -math.cos(a), 0.0))          # the arm's line, toward the jaws (-Y)
        piv = V((0.0, -0.12, 0.018))
        grip0 = piv - d * 0.38
        p.tube("iron", [(tuple(grip0), 0.011, 0.008), (tuple(piv), 0.013, 0.009),
                        (tuple(piv + d * 0.1), 0.012, 0.009), (tuple(piv + d * 0.13 + V((-0.012 * s, -0.01, 0))), 0.016, 0.012),
                        (tuple(piv + d * 0.15 + V((-0.03 * s, -0.025, 0))), 0.012, 0.01)], 6)
        p.tube("cloth", [(tuple(grip0 + d * 0.02), 0.016, 0.013), (tuple(grip0 + d * 0.16), 0.017, 0.014)], 6)
    p.tube("iron", [((0, -0.12, 0.0), 0.018, 0.018), ((0, -0.12, 0.04), 0.018, 0.018)], 6, rot=0.3)


def slate(p):
    # a roof-slate (a chipped eight-sided outline, 0.34 x 0.42 x 0.03) leaning back on a stone, three chalked lines
    m = rotx(-0.32)
    out = [(-0.16, 0.0), (0.15, 0.0), (0.17, 0.05), (0.165, 0.38), (0.12, 0.42), (-0.13, 0.42), (-0.17, 0.37), (-0.17, 0.04)]
    bm = p.bm("slate")
    front = [bm.verts.new(m @ V((x, -0.0175, y))) for x, y in out]
    back = [bm.verts.new(m @ V((x, 0.0175, y))) for x, y in out]
    bm.faces.new(front[::-1])
    bm.faces.new(back)
    for i in range(len(out)):
        j = (i + 1) % len(out)
        bm.faces.new([front[i], front[j], back[j], back[i]])
    for (x, y, w) in ((0.0, 0.27, 0.22), (-0.02, 0.21, 0.17), (0.03, 0.15, 0.12)):
        p.box("daub", m @ V((x, -0.019, y)), (w, 0.003, 0.017), m)
    p.tube("stone", [((0.0, 0.11, 0.0), 0.15, 0.08), ((0.0, 0.11, 0.07), 0.13, 0.07), ((0.0, 0.11, 0.09), 0.08, 0.04)], 7,
           side=(1, 0, 0))


def mug(p):
    # a stave mug 0.13 high, 0.09 across, wider at the foot; hollow (a rim and an inner wall to a floor), two hoops, a handle
    p.lathe("timber", [(0.047, 0.0), (0.0425, 0.124), (0.0405, 0.1315), (0.0375, 0.132), (0.0362, 0.125), (0.038, 0.012)], 12)
    for z, r in ((0.025, 0.048), (0.105, 0.044)):           # (a rolled lip, the hoops as bands: lathes, W31's scan)
        p.lathe("iron", [(r - 0.003, z - 0.006), (r, z - 0.006), (r, z + 0.006), (r - 0.003, z + 0.006)], 12)
    pts = [(0.036, 0.0, 0.1), (0.07, 0.0, 0.1), (0.083, 0.0, 0.065), (0.072, 0.0, 0.03), (0.038, 0.0, 0.028)]   # (its ends set into the wall)
    p.tube("timber", [(q, 0.009, 0.009) for q in pts], 5, side=(0, 1, 0))


def lantern(p):
    # 0.33 tall: a square iron foot, four posts at the corners, an eight-sided glass belly, a mid band, a stepped hat, ring, bail
    p.tube("iron", [((0, 0, 0.0), 0.1, 0.1), ((0, 0, 0.025), 0.1, 0.1)], 4, rot=math.pi / 4 - math.pi / 4)
    p.tube("iron", [((0, 0, 0.0), 0.07, 0.07), ((0, 0, -0.0), 0.07, 0.07)], 8, cap0=False, cap1=False)
    p.tube("lampglass", [((0, 0, 0.025), 0.05, 0.05), ((0, 0, 0.06), 0.068, 0.068), ((0, 0, 0.2), 0.068, 0.068),
                         ((0, 0, 0.24), 0.05, 0.05)], 8)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box("iron", (sx * 0.07, sy * 0.07, 0.14), (0.016, 0.016, 0.24))
    p.tube("iron", [((0, 0, 0.125), 0.076, 0.076), ((0, 0, 0.14), 0.076, 0.076)], 8)
    p.tube("iron", [((0, 0, 0.25), 0.095, 0.095), ((0, 0, 0.27), 0.085, 0.085), ((0, 0, 0.3), 0.05, 0.05),
                    ((0, 0, 0.32), 0.025, 0.025), ((0, 0, 0.335), 0, 0)], 8)
    arc = [(-0.05, 0.0, 0.3), (-0.045, 0.0, 0.37), (0.0, 0.0, 0.395), (0.045, 0.0, 0.37), (0.05, 0.0, 0.3)]
    p.tube("iron", [(q, 0.006, 0.006) for q in arc], 4, side=(0, 1, 0))


def staff(p):
    # a staff of ash 1.7 m, thicker at the head, two knots, a pale cloth grip; the satchel at its foot (0.25, -0.35 m)
    rs = [(0.0, 0.021), (0.4, 0.023), (0.62, 0.028), (0.66, 0.023), (1.0, 0.024), (1.18, 0.03), (1.22, 0.025), (1.55, 0.027),
          (1.68, 0.031), (1.7, 0.0)]
    p.tube("timber", [((0.004 * math.sin(z * 9.0), 0.0, z), r, r * 0.92) for z, r in rs], 7)
    p.tube("cloth", [((0.0, 0.0, 1.38), 0.031, 0.03), ((0.0, 0.0, 1.52), 0.032, 0.031)], 7)
    c = V((0.25, -0.35, 0.0))
    p.tube("satchel:cloth", [(tuple(c + V((0, 0, 0.0))), 0.12, 0.08), (tuple(c + V((0, 0, 0.06))), 0.15, 0.1),
                     (tuple(c + V((0, 0, 0.12))), 0.13, 0.09), (tuple(c + V((0, 0, 0.15))), 0.09, 0.05)], 8)
    p.tube("satchel:cloth", [(tuple(c + V((-0.1, 0, 0.1))), 0.012, 0.012), (tuple(c + V((-0.02, 0, 0.26))), 0.012, 0.012),
                      (tuple(c + V((0.1, 0, 0.1))), 0.012, 0.012)], 4, cap0=False, cap1=False, side=(0, 1, 0))


def flat_stone(p, r=0.16, h=0.035, seed=0.0):
    # the flat stone a small thing lies on: seven uneven sides, a worn top
    n = 7
    bm = p.bm("stone")
    rr = [r * (0.88 + 0.16 * math.sin(k * 2.4 + seed)) for k in range(n)]
    rows = [[bm.verts.new((math.cos(math.tau * k / n) * rr[k] * q, math.sin(math.tau * k / n) * rr[k] * q, z)) for k in range(n)]
            for q, z in ((0.96, 0.0), (1.0, h * 0.6), (0.9, h))]
    for a, b in zip(rows, rows[1:]):
        for k in range(n):
            bm.faces.new([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]])
    bm.faces.new(rows[-1])
    return h


def ring(p, st, c, r, t, n=10, m=Matrix.Identity(3), seg=5):
    # a closed ring of round section (radius r, thickness t) about c, lying flat unless turned by m
    bm = p.bm(st)
    c = V(c)
    loops = []
    for i in range(n):
        a = math.tau * i / n
        o = V((math.cos(a), math.sin(a), 0.0))
        loops.append([bm.verts.new(c + m @ (o * (r + math.cos(math.tau * k / seg) * t) + V((0, 0, math.sin(math.tau * k / seg) * t)))) for k in range(seg)])
    for i in range(n):
        a, b = loops[i], loops[(i + 1) % n]
        for k in range(seg):
            bm.faces.new([a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]])


def jar(p):
    p.tint["daub"] = (0.62, 0.42, 0.28)               # a brown glaze
    p.lathe("daub", [(0.052, 0.0), (0.078, 0.035), (0.092, 0.095), (0.088, 0.15), (0.06, 0.2), (0.041, 0.222), (0.05, 0.24), (0.047, 0.25), (0.036, 0.25)], 14)
    p.lathe("timber", [(0.036, 0.235), (0.035, 0.272), (0.028, 0.278)], 9)
    ring(p, "cloth", (0, 0, 0.222), 0.044, 0.006, 10, rotx(0.06), 4)
    p.tube("cloth", [((0.044, 0.0, 0.222), 0.005, 0.005), ((0.07, -0.02, 0.19), 0.005, 0.005), ((0.092, -0.03, 0.13), 0.006, 0.003)], 4)


def weight(p):
    p.lathe("bronze", [(0.05, 0.0), (0.052, 0.008), (0.047, 0.02), (0.037, 0.05), (0.031, 0.075), (0.02, 0.088), (0.009, 0.092), (0.009, 0.1)], 14)
    ring(p, "bronze", (0, 0, 0.12), 0.021, 0.0055, 10, rotx(math.pi / 2))


def nail(p):
    z = flat_stone(p, 0.15, 0.035, 1.0) + 0.011
    d = V((0.86, 0.5, 0.0))
    a = V((-0.08, -0.05, z))
    p.tube("iron", [(tuple(a), 0.011, 0.011), (tuple(a + d * 0.13), 0.008, 0.008), (tuple(a + d * 0.2), 0.0, 0.0)], 4)
    p.box("iron", a - d * 0.006, (0.012, 0.04, 0.04), rotz(math.atan2(d.y, d.x)))


def tags(p):
    w, l, h, t = 0.2, 0.32, 0.1, 0.014
    p.box("timber", (0, 0, t / 2), (l, w, t))
    for s in (-1, 1):
        p.box("timber", (0, s * (w / 2 - t / 2), h / 2 + t * 0.3), (l, t, h))
        p.box("timber", (s * (l / 2 - t / 2), 0, h / 2 + t * 0.3), (t, w - 2 * t - 0.001, h))
    for i in range(11):
        a = i * 2.39
        r = 0.03 + 0.05 * ((i * 7) % 5) / 5.0
        m = rotz(a) @ rotx(0.25 + 0.5 * ((i * 3) % 4) / 4.0)
        p.box("iron", (math.cos(a) * r * 1.4, math.sin(a) * r * 0.7, 0.05 + 0.0062 * i), (0.075, 0.042, 0.005), m)
    ring(p, "iron", (0.03, 0.0, 0.122), 0.055, 0.005, 12, rotx(0.3))


def token(p):
    z = flat_stone(p, 0.15, 0.035, 2.0)
    m = rotz(0.5) @ rotx(0.1)
    c = V((0.02, -0.02, z + 0.009))
    bm = p.bm("iron")
    n = 12
    lo = [bm.verts.new(c + m @ V((math.cos(math.tau * k / n) * 0.043, math.sin(math.tau * k / n) * 0.043, -0.004))) for k in range(n)]
    hi = [bm.verts.new(c + m @ V((math.cos(math.tau * k / n) * 0.041, math.sin(math.tau * k / n) * 0.041, 0.004))) for k in range(n)]
    for k in range(n):
        bm.faces.new([lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]])
    bm.faces.new(hi)
    for x in (-0.011, 0.011):                          # the open door in relief: two jambs and a lintel
        p.box("iron", c + m @ V((x, -0.003, 0.005)), (0.004, 0.034, 0.003), m)
    p.box("iron", c + m @ V((0, 0.015, 0.005)), (0.026, 0.004, 0.003), m)
    pts = [(0.03, 0.02, 0.012), (0.07, 0.05, 0.01), (0.09, 0.0, 0.009), (0.05, -0.07, 0.009), (-0.04, -0.085, 0.009), (-0.09, -0.03, 0.009), (-0.06, 0.05, 0.009), (0.0, 0.055, 0.011)]
    p.tube("cloth", [((x, y, z + dz - 0.005), 0.0035, 0.0035) for x, y, dz in pts], 4)


def key(p):
    z = flat_stone(p, 0.2, 0.035, 0.4) + 0.012
    m = rotz(0.35)
    p.tube("iron", [(tuple(m @ V((-0.13, 0, z))), 0.011, 0.011), (tuple(m @ V((0.17, 0, z))), 0.01, 0.01)], 7)
    ring(p, "iron", m @ V((-0.175, 0, z)), 0.043, 0.01, 12)
    for x, w in ((0.115, 0.06), (0.15, 0.075)):
        p.box("iron", m @ V((x, -w / 2, z)), (0.02, w, 0.012), m)
    ring(p, "iron", m @ V((-0.12, 0, z)), 0.012, 0.005, 8, m @ Matrix.Rotation(math.pi / 2, 3, 'Y'))


def gauge(p):
    # a square staff a metre long lying in the shallows, a collar at each hand and a finger's score between
    m = rotz(0.4) @ Matrix.Rotation(-0.045, 3, 'Y')
    o = V((0, 0, 0.045))
    p.box("bronze", o, (1.04, 0.026, 0.026), m)
    for i in range(6):
        p.box("bronze", o + m @ V((-0.45 + 0.18 * i, 0, 0)), (0.018, 0.036, 0.036), m)
    for i in range(25):
        if i % 5:
            p.box("iron", o + m @ V((-0.45 + 0.036 * i, 0, 0.0132)), (0.004, 0.02, 0.002), m)
    p.box("bronze", o + m @ V((0.53, 0, 0)), (0.02, 0.07, 0.07), m)
    p.tube("stone", [((-0.33, -0.14, 0.0), 0.1, 0.075), ((-0.33, -0.14, 0.022), 0.08, 0.06)], 7)


def halter(p):
    p.tint["cloth"] = LEATHER
    z = flat_stone(p, 0.17, 0.035, 3.1)
    def strap(pts):
        p.tube("cloth", [((x, y, z + dz), 0.014, 0.0035) for x, y, dz in pts], 6)
    strap([(-0.13, -0.02, 0.006), (-0.1, 0.07, 0.007), (0.0, 0.105, 0.007), (0.1, 0.06, 0.007), (0.12, -0.03, 0.006), (0.05, -0.09, 0.007), (-0.06, -0.09, 0.007), (-0.125, -0.03, 0.01)])
    strap([(0.1, 0.055, 0.012), (0.03, 0.0, 0.016), (-0.05, -0.01, 0.014), (-0.12, -0.02, 0.015)])
    for x, y in ((0.1, 0.06), (-0.12, -0.02)):
        ring(p, "iron", (x, y, z + 0.016), 0.018, 0.004, 9)
    c = V((0.03, -0.03, z + 0.034))
    m = rotx(1.25) @ rotz(0.4)
    bm = p.bm("bronze")
    rows = [[bm.verts.new(c + m @ V((math.cos(math.tau * k / 11) * r, math.sin(math.tau * k / 11) * r, h))) for k in range(11)]
            for r, h in ((0.034, -0.03), (0.031, -0.02), (0.022, 0.01), (0.012, 0.024), (0.002, 0.027))]
    for a, b in zip(rows, rows[1:]):
        for k in range(11):
            bm.faces.new([a[k], a[(k + 1) % 11], b[(k + 1) % 11], b[k]])


def haft(p):
    # the butt end of a split haft driven in like a stake: two splinters at the break, the family's burned ring under them
    m = rotx(0.14) @ Matrix.Rotation(0.08, 3, 'Y')
    p.tube("timber", [(tuple(m @ V((0, 0, -0.12))), 0.02, 0.026), (tuple(m @ V((0, 0, 0.3))), 0.019, 0.026), (tuple(m @ V((0, 0, 0.5))), 0.021, 0.028)], 8)
    p.tube("timber", [(tuple(m @ V((0.006, 0.006, 0.48))), 0.013, 0.02), (tuple(m @ V((0.004, 0.012, 0.6))), 0.007, 0.014), (tuple(m @ V((0.006, 0.02, 0.68))), 0.0, 0.0)], 5)
    p.tube("timber", [(tuple(m @ V((-0.007, -0.012, 0.48))), 0.011, 0.013), (tuple(m @ V((-0.012, -0.022, 0.57))), 0.0, 0.0)], 5)
    p.tint["brand:timber"] = (0.12, 0.1, 0.09)
    p.tube("brand:timber", [(tuple(m @ V((0, 0, 0.4))), 0.0215, 0.0285), (tuple(m @ V((0, 0, 0.425))), 0.0218, 0.0288)], 8)


def axe(p):
    m = rotz(0.3)
    p.tube("timber", [(tuple(m @ V((x, y, 0.028 + 0.012 * (x > 0)))), 0.016, 0.022) for x, y in ((-0.4, 0.02), (-0.2, 0.0), (0.1, 0.0), (0.34, 0.012))], 7, side=(0, 0, 1))
    bm = p.bm("iron")
    prof = [(0.29, 0.035, 0.022), (0.37, 0.035, 0.022), (0.375, -0.03, 0.02), (0.41, -0.13, 0.003), (0.24, -0.13, 0.003), (0.285, -0.03, 0.02)]
    up = [bm.verts.new(m @ V((x, y, 0.04 + t))) for x, y, t in prof]
    dn = [bm.verts.new(m @ V((x, y, 0.04 - t))) for x, y, t in prof]
    bm.faces.new(up)
    bm.faces.new(dn[::-1])
    for i in range(len(prof)):
        j = (i + 1) % len(prof)
        bm.faces.new([up[i], dn[i], dn[j], up[j]])


def rope(p):
    # three turns and a half laid down, the end brought over the coil with a ringer's knot and a frayed tail
    pts = []
    for i in range(43):
        a = math.tau * i / 12
        r = 0.17 - 0.014 * (i / 12.0)
        pts.append((math.cos(a) * r, math.sin(a) * r * 0.93, 0.018 + 0.024 * (i / 12.0)))
    pts += [(-0.11, 0.05, 0.115), (-0.03, 0.02, 0.112), (0.05, -0.05, 0.1), (0.12, -0.13, 0.062), (0.19, -0.2, 0.02)]
    p.tube("cloth", [(q, 0.016, 0.016) for q in pts], 6)
    p.tube("cloth", [((0.03, -0.03, 0.108), 0.014, 0.014), ((0.047, -0.047, 0.106), 0.031, 0.031), ((0.07, -0.07, 0.098), 0.031, 0.031), ((0.086, -0.09, 0.086), 0.014, 0.014)], 7)
    for k in range(5):
        a = -0.8 + 0.18 * (k - 2)
        p.tube("cloth", [((0.187, -0.197, 0.02), 0.007, 0.007), ((0.187 + math.cos(a) * 0.07, -0.197 + math.sin(a) * 0.07, 0.01), 0.0, 0.0)], 4)


def salt(p):
    bm = p.bm("daub")
    x, y, h, c = 0.17, 0.125, 0.2, 0.022
    rows = [[bm.verts.new((sx, sy, z)) for sx, sy in ((-x + q, -y), (x - q, -y), (x, -y + q), (x, y - q), (x - q, y), (-x + q, y), (-x, y - q), (-x, -y + q))]
            for q, z in ((c, 0.0), (c, h - c))]
    q = c * 1.6
    rows.append([bm.verts.new((sx, sy, h)) for sx, sy in ((-x + q, -y + c), (x - q, -y + c), (x - c, -y + q), (x - c, y - q), (x - q, y - c), (-x + q, y - c), (-x + c, y - q), (-x + c, -y + q))])
    for a, b in zip(rows, rows[1:]):
        for k in range(8):
            bm.faces.new([a[k], a[(k + 1) % 8], b[(k + 1) % 8], b[k]])
    bm.faces.new(rows[-1])
    for cx, cz, w, t in ((-0.03, 0.1, 0.012, 0.07), (0.03, 0.1, 0.012, 0.07)):       # Nella's mark, an N, in the end
        p.box("slate", (cx, -y - 0.0005, cz), (w, 0.004, t))
    p.box("slate", (0.0, -y - 0.0005, 0.1), (0.011, 0.004, 0.088), Matrix.Rotation(-0.72, 3, 'Y'))


def _boot(p, o, m, s=1.0):
    def q(x, y, z):
        return tuple(V(o) + m @ (V((x, y, z)) * s))
    p.tint["cloth"] = LEATHER
    p.tint["sole:cloth"] = (0.14, 0.11, 0.1)
    p.tube("cloth", [(q(0, 0.0, 0.05), 0.043 * s, 0.05 * s), (q(0, 0.004, 0.11), 0.041 * s, 0.047 * s), (q(0, 0.008, 0.18), 0.049 * s, 0.054 * s), (q(0.004, 0.012, 0.225), 0.053 * s, 0.058 * s),
                     (q(0.004, 0.012, 0.227), 0.044 * s, 0.049 * s), (q(0, 0.006, 0.14), 0.034 * s, 0.038 * s)], 10, side=tuple(m @ V((1, 0, 0))), cap1=False)
    p.tube("cloth", [(q(0, 0.052, 0.045), 0.026 * s, 0.03 * s), (q(0, 0.03, 0.05), 0.041 * s, 0.045 * s), (q(0, -0.05, 0.05), 0.041 * s, 0.043 * s), (q(0.004, -0.115, 0.038), 0.046 * s, 0.032 * s),
                     (q(0.004, -0.16, 0.031), 0.036 * s, 0.024 * s), (q(0.003, -0.178, 0.026), 0.014 * s, 0.012 * s)], 10, side=tuple(m @ V((1, 0, 0))))
    p.tube("sole:cloth", [(q(0, 0.062, 0.009), 0.026 * s, 0.009 * s), (q(0, 0.035, 0.009), 0.04 * s, 0.009 * s), (q(0, -0.04, 0.009), 0.034 * s, 0.009 * s), (q(0.004, -0.12, 0.009), 0.049 * s, 0.009 * s),
                          (q(0.003, -0.182, 0.009), 0.026 * s, 0.009 * s)], 8, side=tuple(m @ V((1, 0, 0))))
    p.tint["lace:cloth"] = (0.7, 0.62, 0.5)
    for z, y in ((0.085, -0.052), (0.105, -0.047), (0.125, -0.044)):
        p.tube("lace:cloth", [(q(-0.022, y + 0.012, z), 0.0035 * s, 0.0035 * s), (q(0, y - 0.002, z + 0.004), 0.0035 * s, 0.0035 * s), (q(0.022, y + 0.012, z), 0.0035 * s, 0.0035 * s)], 4)


def boots(p):
    _boot(p, (-0.07, 0.0, 0.0), rotz(0.1))
    _boot(p, (0.07, 0.015, 0.0), rotz(-0.16))


def shoe(p):
    # fallen on its side, the sole to the wanderer
    _boot(p, (0.02, 0.05, 0.05), rotz(0.5) @ Matrix.Rotation(math.pi / 2 - 0.12, 3, 'Y'), 0.95)


def peg(p):
    m = rotx(0.05) @ Matrix.Rotation(-0.06, 3, 'Y')
    p.tube("timber", [(tuple(m @ V((0, 0, -0.15))), 0.03, 0.03), (tuple(m @ V((0, 0, 0.5))), 0.036, 0.034), (tuple(m @ V((0, 0, 0.92))), 0.033, 0.034), (tuple(m @ V((0.004, 0, 0.95))), 0.024, 0.024)], 6)
    p.tint["cut:timber"] = (0.14, 0.1, 0.08)
    for i in range(9):
        p.box("cut:timber", m @ V((0.0, -0.0285, 0.42 + 0.034 * i)), (0.034, 0.008, 0.007), m)
    ring(p, "cloth", m @ V((0, 0, 0.83)), 0.037, 0.006, 9, m, 4)
    p.tube("cloth", [(tuple(m @ V((0.036, -0.01, 0.83))), 0.013, 0.003), (tuple(m @ V((0.062, -0.022, 0.74))), 0.014, 0.003), (tuple(m @ V((0.052, -0.02, 0.63))), 0.011, 0.003)], 4)


def keg(p):
    p.lathe("timber", [(0.108, 0.012), (0.112, 0.0), (0.122, 0.0), (0.143, 0.09), (0.149, 0.16), (0.143, 0.23), (0.122, 0.32), (0.112, 0.32), (0.108, 0.306)], 16)
    for z, r in ((0.03, 0.13), (0.29, 0.13)):
        p.lathe("iron", [(r - 0.002, z - 0.011), (r + 0.003, z - 0.011), (r + 0.003, z + 0.011), (r - 0.002, z + 0.011)], 16)
    p.tint["cloth"] = (0.3, 0.25, 0.2)                # tarred rope
    for z in (0.1, 0.124, 0.196, 0.22):
        ring(p, "cloth", (0, 0, z), 0.149, 0.0115, 16, seg=5)
    p.tube("wax", [((0.03, 0.02, 0.304), 0.022, 0.022), ((0.03, 0.02, 0.322), 0.018, 0.018)], 8)


def board(p):
    m = rotz(0.25) @ rotx(0.03)
    p.box("timber", (0, 0, 0.02), (0.56, 0.15, 0.026), m)
    p.tint["cut:timber"] = (0.14, 0.1, 0.08)
    for i in range(14):
        p.box("cut:timber", V((0, 0, 0.02)) + m @ V((-0.24 + 0.034 * i, -0.0755, 0.0)), (0.009, 0.004, 0.028), m)
    for x, y, w, l, a in ((0.0, 0.02, 0.012, 0.07, 0.0), (0.03, 0.03, 0.012, 0.05, 0.9), (-0.16, 0.0, 0.012, 0.08, 0.2), (0.17, 0.01, 0.012, 0.07, -0.3)):
        p.box("cut:timber", V((0, 0, 0.0332)) + m @ V((x, y, 0)), (w, l, 0.002), m @ rotz(a))


REG = {"tongs": tongs, "slate": slate, "mug": mug, "lantern": lantern, "staff": staff, "jar": jar, "weight": weight, "nail": nail,
       "tags": tags, "token": token, "key": key, "gauge": gauge, "halter": halter, "haft": haft, "axe": axe, "rope": rope, "salt": salt,
       "boots": boots, "shoe": shoe, "peg": peg, "keg": keg, "board": board}


def finish(name, p, sc):
    objs = []
    for st, bm in p.sets.items():
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.normal_update()
        uv = bm.loops.layers.uv.new("UVMap")
        col = bm.loops.layers.color.new("Col")
        zs = [v.co.z for v in bm.verts]
        z0, z1 = min(zs), max(zs) + 1e-6
        for f in bm.faces:
            f.smooth = not st.endswith("slate")
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for l in f.loops:
                co = l.vert.co
                l[uv].uv = ((co.y, co.z) if ax == 0 else (co.x, co.z) if ax == 1 else (co.x, co.y))
                l[uv].uv = (l[uv].uv[0] / TILE, l[uv].uv[1] / TILE)
                k = 0.72 + 0.28 * max(0.0, min(1.0, (l.vert.normal.z + 1.0) * 0.5)) * (0.8 + 0.2 * (co.z - z0) / (z1 - z0))
                t = p.tint.get(st, (1.0, 1.0, 1.0))
                l[col] = (k * t[0], k * t[1], k * t[2], 1.0)
        part, _, mat = st.rpartition(":")                      # "satchel:cloth": its own node (the holder leans the staff alone)
        nm = "%s__%s" % ((part or name).capitalize(), mat)
        me = bpy.data.meshes.new(nm)
        bm.to_mesh(me)
        if me.color_attributes:                     # the built layer as COLOR_0 (unset, the export wrote a white COLOR_0 first)
            me.color_attributes.active_color = me.color_attributes[0]
            me.color_attributes.render_color_index = 0
        bm.free()
        m = bpy.data.materials.get(mat)
        if m is None or m.library is not None:
            m = bpy.data.materials.new(mat)
        me.materials.append(m)
        ob = bpy.data.objects.new(nm, me)
        sc.collection.objects.link(ob)
        objs.append(ob)
    return objs


def main():
    sc = bpy.data.scenes.get("QuestProps") or bpy.data.scenes.new("QuestProps")
    if bpy.context.window:
        bpy.context.window.scene = sc
    for o in list(sc.objects):
        bpy.data.objects.remove(o)
    out = {}
    for i, name in enumerate(ONLY or list(REG)):
        p = Part()
        REG[name](p)
        objs = finish(name, p, sc)
        for o in sc.objects:
            o.select_set(o in objs)
        path = os.path.join(PROPS, "quest_%s.glb" % name)
        with bpy.context.temp_override(scene=sc):
            bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, use_active_scene=True, export_apply=True,
                                      export_yup=True, export_materials='EXPORT', export_image_format='NONE', export_normals=True,
                                      export_texcoords=True, export_vertex_color='ACTIVE')
        tris = sum(len(pg.vertices) - 2 for o in objs for pg in o.data.polygons)
        for o in objs:                                # (its name given back: two props with a `Cut__timber` each made the second a
            o.location.x = i * 0.8                    # `Cut__timber.001`, a set nothing knows)
            o.name = o.data.name = "%s %s" % (name, o.name)
        out[name] = (tris, [o.name for o in objs])
        print("QUEST_PROP %-8s %4d tris  %s" % (name, tris, out[name][1]))
    return out


result = main()
