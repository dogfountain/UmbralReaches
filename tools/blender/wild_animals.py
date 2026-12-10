"""The Realm's wild animals (core/life/wildlife/life_beast_mesh.gd deer / fox / hare / boar, life_pet_mesh.gd hart for the stag and
the elk), modelled in Blender (1 Dec, the model check's family 9, after the dog and cat: pets.py). They keep the code's anatomy, key
for key (the same Catmull-Rom loft through the same sections, so every pivot of life_kit.gd's frames still falls where it did),
drawn finer: half again the rings and sides, closed ends, and what the code left out: cloven hooves (two toes and the dew claws),
nostrils, a lid ridge over the eye. The creature shader's channels as CreatureMesh wrote them: UV2.x part (0 body, 1 head, 4-7 legs,
8 tail), UV2.y 1 = eye, COLOR.rgb the coat, COLOR.a 0 = horn / hoof.

  art/models/life/{deer,stag,elk,fox,hare,boar}.glb      UMBRAL_REDUCE=0 tools/blender/run.sh wild_animals.py [-- --only fox]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Vector as V, noise
import prop_lib as P  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []
OUT = os.path.join(P.MODELS, "life")
BODY, HEAD, LEG_FR, LEG_FL, LEG_BR, LEG_BL, TAIL = 0, 1, 4, 5, 6, 7, 8
FINE = 1.5                      # rings and sides over the code's


# --- colour helpers (Godot's Color maths) -------------------------------------------------------------------------------
def C(r, g, b):
    return (r, g, b)


def dk(c, x):
    return (c[0] * (1 - x), c[1] * (1 - x), c[2] * (1 - x))


def lt(c, x):
    return (c[0] + (1 - c[0]) * x, c[1] + (1 - c[1]) * x, c[2] + (1 - c[2]) * x)


def mul(a, b):
    return (a[0] * b[0], a[1] * b[1], a[2] * b[2])


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def ss(e0, e1, x):
    if e1 == e0:
        return 0.0 if x < e0 else 1.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def coat_fn(coat, dorsal, belly, rump, rump_t=2.0, throat_t=-1.0, throat=(1, 1, 1)):
    def f(t, up, _side):
        c = coat
        c = lerp(c, mul(lt(coat, 0.08), (1.1, 1.0, 0.9)), (1.0 - abs(up)) * 0.5)
        c = lerp(c, dorsal, ss(0.15, 0.95, up) * (0.6 + 0.4 * math.sin(max(0.0, min(1.0, t * 1.25 - 0.1)) * math.pi)))
        c = lerp(c, belly, ss(0.05, -0.95, up))
        if rump_t < 1.5:
            c = lerp(c, rump, ss(rump_t, rump_t + 0.08, t) * (1.0 - ss(0.2, 0.75, up)))
        if throat_t > 0.0:
            c = lerp(c, throat, ss(throat_t + 0.05, throat_t - 0.35, t) * ss(0.2, -0.9, up) * 0.75)
        return c
    return f


def leg_fn(coat, dark, dark_t, inner=0.0, blend=0.4, inner_amt=0.4):
    def f(t, _up, side):
        c = lerp(coat, dark, ss(dark_t - blend * 0.25, dark_t + blend * 0.75, t))
        return lerp(c, mul(lt(coat, 0.2), (1.15, 1.0, 0.85)), ss(0.2, 0.9, side * inner) * inner_amt * (1.0 - ss(0.55, 0.9, t)))
    return f


# --- the mesh: CreatureMesh's loft / tube / blob, in the game's frame ---------------------------------------------------
class Mesh:
    def __init__(self):
        self.v, self.c, self.uv, self.uv2, self.a, self.f = [], [], [], [], [], []
        self.inside = []                       # per face: the point it faces away from (its ring's or blob's centre)

    def vert(self, p, col, uv, part, eye, horn):
        self.v.append(V(p))
        self.c.append(col)
        self.uv.append(uv)
        self.uv2.append((float(part), float(eye)))
        self.a.append(0.0 if horn else 1.0)
        return len(self.v) - 1

    def rings(self, pts, rx, ry, sides, col, colfn, part, ref, horn=False, eye=0.0, lumps=0.012):
        n = len(pts)
        ref = V(ref)
        tans = [(pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(n)]
        ids = []
        along = 0.0
        for i in range(n):
            if i:
                along += (pts[i] - pts[i - 1]).length
            tn = tans[i]
            u = ref - tn * ref.dot(tn)
            if u.length_squared < 0.01:
                u = V((0, 0, 1)) - tn * tn.z
            u.normalize()
            w = tn.cross(u).normalized()
            t = i / (n - 1)
            row = []
            for s in range(sides):
                a = math.tau * s / sides
                cs, sn = math.cos(a), math.sin(a)
                d = w * cs * rx[i] + u * sn * ry[i]
                nn = (w * cs / max(rx[i], 5e-4) + u * sn / max(ry[i], 5e-4)).normalized()
                q = pts[i] * 9.0 + nn * 1.7
                bump = 1.0 + lumps * (math.sin(q.x * 3.1 + q.y * 1.7) * math.sin(q.z * 2.3 - q.x * 1.1)) * 2.0   # (a smooth hash: cheaper than mathutils.noise)
                c = colfn(t, sn, cs) if colfn else col
                row.append(self.vert(pts[i] + d * bump, c, (s / sides * 3.0, along), part, eye, horn))
            ids.append(row)
        for i in range(n - 1):
            for s in range(sides):
                s2 = (s + 1) % sides
                self.f.append((ids[i][s], ids[i + 1][s], ids[i + 1][s2], ids[i][s2]))
                self.inside.append((pts[i] + pts[i + 1]) * 0.5)
        for end, sgn in ((0, -1), (n - 1, 1)):                     # closed ends: a fan to a point a little beyond the last ring
            r = (rx[end] + ry[end]) * 0.5
            cen = pts[end] + tans[end] * sgn * r * 0.35
            c = colfn(float(end) / (n - 1), 0.0, 0.0) if colfn else col
            ci = self.vert(cen, c, (0.0, along if end else 0.0), part, eye, horn)
            for s in range(sides):
                s2 = (s + 1) % sides
                self.f.append((ids[end][s], ids[end][s2], ci) if end else (ids[end][s2], ids[end][s], ci))
                self.inside.append(pts[end] - tans[end] * sgn * r * 0.35)

    def blob(self, c, r, col, part, eye=0.0, horn=False, rings=6, segs=10, basis=None):
        c = V(c)
        top = None
        rows = []
        for i in range(rings + 1):
            ph = math.pi * i / rings
            row = []
            for s in range(segs):
                th = math.tau * s / segs
                d = V((math.sin(ph) * math.cos(th) * r[0], math.cos(ph) * r[1], math.sin(ph) * math.sin(th) * r[2]))
                if basis is not None:
                    d = basis @ d
                row.append(self.vert(c + d, col, (s / segs, i / rings), part, eye, horn))
            rows.append(row)
        for i in range(rings):
            for s in range(segs):
                s2 = (s + 1) % segs
                self.f.append((rows[i][s], rows[i][s2], rows[i + 1][s2], rows[i + 1][s]))
                self.inside.append(c)

    def tube(self, pts, radii, sides, col, part, horn=False, squash=(1.0, 1.0), eye=0.0):
        pts = [V(p) for p in pts]
        self.rings(pts, [r * squash[0] for r in radii], [r * squash[1] for r in radii], sides, col, None, part, (0, 1, 0), horn, eye,
                   lumps=0.0)


def key(x, y, z, rx, ry):
    return (V((x, y, z)), rx, ry)


def cubic(b, c, a, d, t):
    """Godot's cubic_interpolate (Catmull-Rom)."""
    t2, t3 = t * t, t * t * t
    return 0.5 * ((b * 2.0) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2 + (-a + 3.0 * b - 3.0 * c + d) * t3)


def loft(m, keys, s, n, sides, col, colfn=None, part=0, ref=(0, 1, 0), horn=False, lumps=0.012):
    n = int(round(n * FINE))
    sides = int(round(sides * FINE))
    k = len(keys)
    pts, rx, ry = [], [], []
    for j in range(n):
        f = j / (n - 1) * (k - 1)
        i = min(int(f), k - 2)
        t = f - i
        a, b, c, d = keys[max(i - 1, 0)], keys[i], keys[i + 1], keys[min(i + 2, k - 1)]
        pts.append(cubic(b[0], c[0], a[0], d[0], t) * s)
        rx.append(max(cubic(b[1], c[1], a[1], d[1], t) * s, 0.0))
        ry.append(max(cubic(b[2], c[2], a[2], d[2], t) * s, 0.0))
    m.rings(pts, rx, ry, sides, col, colfn, part, ref, horn, lumps=lumps)


def hoof(m, x, z, s, part, col, w=0.026):
    """Cloven: two toes and the dew claws behind (the code's was one rounded cup)."""
    for side in (-1, 1):
        loft(m, [key(x + side * w * 0.42, 0.085, z + 0.004, w * 0.5, w * 0.85), key(x + side * w * 0.5, 0.04, z - 0.006, w * 0.56, w * 1.25),
                 key(x + side * w * 0.52, 0.0, z - 0.026, w * 0.5, w * 1.4)], s, 5, 7, col, None, part, (0, 0, 1), horn=True, lumps=0.0)
        m.blob(V((x + side * w * 0.5, 0.1, z + w * 1.1)) * s, (w * 0.28 * s, w * 0.3 * s, w * 0.28 * s), col, part, horn=True, rings=3, segs=5)


# --- the species (life_beast_mesh.gd / life_pet_mesh.gd, key for key) ----------------------------------------------------
def deer(m, s, antler):
    elk = antler == 2
    coat = C(0.44, 0.24, 0.11) if not elk else C(0.34, 0.19, 0.09)
    dorsal = dk(coat, 0.4)
    belly = C(0.54, 0.38, 0.25) if not elk else C(0.42, 0.32, 0.22)
    rump = C(0.78, 0.66, 0.47)
    throat = C(0.64, 0.48, 0.32)
    legc = C(0.2, 0.11, 0.06)
    hoofc = C(0.05, 0.04, 0.035)
    mane = C(0.2, 0.11, 0.06)
    thick = 1.22 if antler > 0 else 1.0
    pull = 0.86 if antler == 0 else 0.9
    pv = V((0, 1.0, -0.5))

    def sh(v):
        return pv + (V(v) - pv) * pull

    def kh(x, y, z, rx, ry):
        return (sh((x, y, z)), rx, ry)

    loft(m, [key(0, 0.97, -0.52, 0.1, 0.17), key(0, 0.985, -0.43, 0.16, 0.26), key(0, 1.0, -0.26, 0.19, 0.295), key(0, 1.0, -0.02, 0.195, 0.285),
             key(0, 1.015, 0.2, 0.17, 0.235), key(0, 1.03, 0.38, 0.19, 0.255), key(0, 1.02, 0.52, 0.15, 0.22), key(0, 1.0, 0.62, 0.09, 0.14),
             key(0, 0.98, 0.68, 0.025, 0.05)], s, 22, 16, coat, coat_fn(coat, dorsal, belly, rump, 0.84), BODY)
    loft(m, [key(0, 1.07, 0.66, 0.035, 0.05), key(0, 1.03, 0.71, 0.032, 0.05), key(0, 0.97, 0.725, 0.012, 0.03)], s, 5, 7, rump, None, TAIL,
         (0, 0, 1))
    for side in (1.0, -1.0):
        x = 0.12 * side
        fp = LEG_FR if side > 0 else LEG_FL
        bp = LEG_BR if side > 0 else LEG_BL
        fl = [key(x * 0.85, 0.93, -0.36, 0.055, 0.09), key(x * 1.0, 0.82, -0.36, 0.07, 0.105), key(x, 0.6, -0.362, 0.05, 0.06),
              key(x * 0.98, 0.47, -0.365, 0.042, 0.05), key(x * 0.97, 0.37, -0.365, 0.026, 0.03), key(x * 0.97, 0.17, -0.365, 0.023, 0.027),
              key(x * 0.97, 0.12, -0.366, 0.028, 0.03), key(x * 0.97, 0.075, -0.372, 0.02, 0.022)]
        loft(m, fl, s, 14, 9, coat, leg_fn(dk(coat, 0.1), legc, 0.4, side), fp, (0, 0, 1))
        hoof(m, x * 0.97, -0.372, s, fp, hoofc)
        hl = [key(x * 0.85, 0.97, 0.37, 0.07, 0.12), key(x * 1.08, 0.84, 0.4, 0.09, 0.16), key(x, 0.64, 0.46, 0.058, 0.08),
              key(x * 0.97, 0.47, 0.52, 0.04, 0.05), key(x * 0.97, 0.36, 0.5, 0.027, 0.032), key(x * 0.97, 0.17, 0.46, 0.023, 0.027),
              key(x * 0.97, 0.12, 0.452, 0.028, 0.03), key(x * 0.97, 0.075, 0.445, 0.02, 0.022)]
        loft(m, hl, s, 14, 9, coat, leg_fn(dk(coat, 0.1), legc, 0.44, side), bp, (0, 0, 1))
        hoof(m, x * 0.97, 0.445, s, bp, hoofc)
        ec = sh((0.066 * side, 1.5, -0.875)) * s
        m.blob(ec, (0.027 * s, 0.025 * s, 0.022 * s), hoofc, HEAD, rings=5, segs=8)
        m.blob(ec + V((0.012 * side, 0.0, -0.004)) * s, (0.018 * s, 0.017 * s, 0.015 * s), hoofc, HEAD, eye=1.0, rings=4, segs=7)
        m.blob(ec + V((0.004 * side, 0.018, 0.0)) * s, (0.03 * s, 0.008 * s, 0.024 * s), dk(coat, 0.2), HEAD, rings=3, segs=7)   # the lid ridge
        eb = rotz_game(-side * (0.75 if antler == 0 else 0.95)) @ rotx_game(-0.35)
        ear_c = sh((0.095 * side, 1.585, -0.82)) * s
        er = (0.036, 0.09, 0.016) if antler == 0 else (0.03, 0.072, 0.014)
        m.blob(ear_c, (er[0] * s, er[1] * s, er[2] * s), coat, HEAD, rings=6, segs=10, basis=eb)
        m.blob(ear_c + eb @ V((0, 0, -0.008 * s)), (er[0] * 0.7 * s, er[1] * 0.8 * s, er[2] * 0.5 * s), belly, HEAD, rings=4, segs=8, basis=eb)
        if antler == 1:
            antler_stag(m, side, s, sh)
        elif elk:
            antler_elk(m, side, s, sh)
        m.blob(sh((0.016 * side, 1.378, -1.08)) * s, (0.007 * s, 0.006 * s, 0.006 * s), C(0.02, 0.015, 0.012), HEAD, rings=3, segs=5)   # nostril
    neck = coat_fn(coat, dorsal, belly, rump, 2.0, 0.85, throat)
    loft(m, [kh(0, 1.0, -0.48, 0.12 * thick, 0.19), kh(0, 1.12, -0.55, 0.115 * thick, 0.17), kh(0, 1.27, -0.64, 0.095 * thick, 0.135),
             kh(0, 1.39, -0.76, 0.075 * thick, 0.1), kh(0, 1.48, -0.82, 0.062, 0.085)], s, 12, 14, coat, neck, HEAD)
    if antler > 0:
        for k_ in range(8):
            t = k_ / 7.0
            root = sh((0.0, (1.0 + 0.36 * t) - (0.17 - 0.1 * t), -0.45 - 0.32 * t)) * s
            tuft = V((0.012 * math.sin(k_ * 2.3), -0.12 + 0.04 * t, -0.03)) * s
            m.tube([root, root + tuft * 0.5, root + tuft], [0.028 * s, 0.022 * s, 0.0], 5, mane, HEAD, squash=(0.5, 1.0))

    def head(t, up, _side):
        c = lerp(coat, dorsal, ss(0.6, 0.95, up) * 0.6)
        c = lerp(c, belly, ss(-0.2, -0.8, up) * 0.8)
        return lerp(c, lt(belly, 0.1), ss(0.72, 0.95, t))

    loft(m, [kh(0, 1.505, -0.78, 0.056, 0.078), kh(0, 1.5, -0.84, 0.07, 0.09), kh(0, 1.465, -0.92, 0.056, 0.07), kh(0, 1.43, -0.99, 0.042, 0.05),
             kh(0, 1.4, -1.05, 0.038, 0.042), kh(0, 1.375, -1.082, 0.033, 0.033)], s, 12, 12, coat, head, HEAD)
    loft(m, [kh(0, 1.44, -0.88, 0.03, 0.025), kh(0, 1.395, -0.97, 0.026, 0.02), kh(0, 1.365, -1.05, 0.02, 0.016)], s, 5, 8, belly, None, HEAD)
    m.blob(sh((0, 1.38, -1.086)) * s, (0.032 * s, 0.024 * s, 0.016 * s), hoofc, HEAD, horn=True, rings=4, segs=8)


def rotz_game(a):
    """The game's Basis(FORWARD, a): a turn about -Z."""
    from mathutils import Matrix
    return Matrix.Rotation(-a, 3, 'Z')


def rotx_game(a):
    from mathutils import Matrix
    return Matrix.Rotation(a, 3, 'X')


def antler_stag(m, side, s, sh):
    horn = C(0.46, 0.27, 0.12)
    tip = C(0.8, 0.62, 0.38)
    beam = [sh(p) * s for p in [(0.05 * side, 1.575, -0.83), (0.09 * side, 1.65, -0.825), (0.16 * side, 1.78, -0.79), (0.22 * side, 1.93, -0.72),
                                 (0.26 * side, 2.08, -0.64), (0.26 * side, 2.18, -0.59)]]
    m.blob(beam[0], (0.04 * s, 0.025 * s, 0.04 * s), horn, HEAD, horn=True, rings=4, segs=8)
    m.tube(beam, [0.042 * s, 0.038 * s, 0.033 * s, 0.029 * s, 0.025 * s, 0.021 * s], 9, horn, HEAD, horn=True)
    for bi, d1, d2 in ((1, (0.03, 0.06, -0.2), (0.02, 0.07, -0.05)), (2, (0.05, 0.05, -0.17), (0.0, 0.06, -0.04)), (3, (0.06, 0.06, -0.15), (0.0, 0.06, -0.03))):
        b = beam[bi]
        mm = b + V((d1[0] * side, d1[1], d1[2])) * s
        e = mm + V((d2[0] * side, d2[1], d2[2])) * s
        m.tube([b, mm, e], [0.026 * s, 0.018 * s, 0.002 * s], 6, horn, HEAD, horn=True)
        m.tube([mm.lerp(e, 0.4), e], [0.01 * s, 0.0], 5, tip, HEAD, horn=True)
    top = beam[5]
    for d in ((0.0, 0.13, -0.06), (0.06, 0.11, 0.0), (-0.02, 0.1, 0.07)):
        e = top + V((d[0] * side, d[1], d[2])) * s
        m.tube([top, e], [0.016 * s, 0.0], 6, horn, HEAD, horn=True)
        m.tube([top.lerp(e, 0.55), e], [0.008 * s, 0.0], 5, tip, HEAD, horn=True)


def antler_elk(m, side, s, sh):
    horn = C(0.46, 0.28, 0.13)
    tip = C(0.8, 0.62, 0.38)
    beam = [sh(p) * s for p in [(0.05 * side, 1.575, -0.83), (0.16 * side, 1.65, -0.77), (0.32 * side, 1.75, -0.67), (0.46 * side, 1.89, -0.59)]]
    m.tube(beam, [0.042 * s, 0.036 * s, 0.03 * s, 0.025 * s], 9, horn, HEAD, horn=True)
    pb = rotz_game(side * 0.5) @ P.rotz(-side * 0.35)
    m.blob(sh((0.48 * side, 1.95, -0.56)) * s, (0.2 * s, 0.14 * s, 0.03 * s), horn, HEAD, horn=True, rings=6, segs=14, basis=pb)
    for k_ in range(7):
        t0 = sh(((0.32 + 0.055 * k_) * side, 1.98 + 0.05 * math.sin(k_), -0.6 + 0.012 * k_)) * s
        m.tube([t0, t0 + V((0.03 * side, 0.15, 0.0)) * s], [0.022 * s, 0.0], 5, tip, HEAD, horn=True)
    m.tube([sh((0.1 * side, 1.63, -0.83)) * s, sh((0.13 * side, 1.7, -0.99)) * s], [0.022 * s, 0.0], 5, horn, HEAD, horn=True)


def hart(m, s, elk):
    """life_pet_mesh.gd hart(): the white hart ("stag") and the Great Elk ("elk", s 1.75)."""
    coat = C(0.3, 0.19, 0.1) if elk else C(0.86, 0.85, 0.82)
    dark = C(0.14, 0.09, 0.05) if elk else C(0.62, 0.6, 0.57)
    pale = C(0.74, 0.62, 0.45) if elk else C(0.95, 0.94, 0.92)
    hoofc = C(0.06, 0.05, 0.04)
    horn = C(0.42, 0.3, 0.18) if elk else C(0.7, 0.66, 0.58)
    tip = C(0.82, 0.72, 0.55) if elk else C(0.92, 0.9, 0.84)
    heft = 1.18 if elk else 0.92

    def hide(t, up, _s):
        c = lerp(coat, pale, ss(-0.1, -0.85, up) * 0.6)
        c = lerp(c, dark, ss(0.55, 1.0, up) * 0.5)
        return lerp(c, pale, ss(0.86, 0.94, t) * (1.0 - ss(0.1, 0.7, up)) * (0.9 if elk else 0.4))

    hump = 0.06 if elk else 0.0
    loft(m, [key(0, 0.97, -0.56, 0.09 * heft, 0.14 * heft), key(0, 1.0 + hump, -0.44, 0.15 * heft, 0.25 * heft),
             key(0, 1.01 + hump * 0.6, -0.24, 0.17 * heft, 0.27 * heft), key(0, 0.99, 0.0, 0.16 * heft, 0.24 * heft), key(0, 1.0, 0.2, 0.15 * heft, 0.21 * heft),
             key(0, 1.03, 0.4, 0.16 * heft, 0.22 * heft), key(0, 1.01, 0.56, 0.12 * heft, 0.17 * heft), key(0, 0.99, 0.65, 0.05, 0.08)], s, 20, 14, coat, hide, BODY)
    loft(m, [key(0, 1.05, 0.63, 0.03, 0.04), key(0, 1.0, 0.69, 0.026, 0.035), key(0, 0.94, 0.7, 0.008, 0.012)], s, 5, 7, pale, None, TAIL, (0, 0, 1))
    lw = 1.15 if elk else 0.9
    for side in (1.0, -1.0):
        x = 0.115 * side
        fp = LEG_FR if side > 0 else LEG_FL
        bp = LEG_BR if side > 0 else LEG_BL
        loft(m, [key(x * 0.85, 0.92, -0.36, 0.06 * lw, 0.1 * lw), key(x, 0.72, -0.36, 0.05 * lw, 0.075 * lw), key(x, 0.5, -0.364, 0.035 * lw, 0.045 * lw),
                 key(x, 0.44, -0.365, 0.032 * lw, 0.038 * lw), key(x, 0.2, -0.366, 0.022 * lw, 0.026 * lw), key(x, 0.08, -0.37, 0.02 * lw, 0.022 * lw)],
             s, 12, 8, coat, leg_fn(coat, dark, 0.55, side), fp, (0, 0, 1))
        hoof(m, x, -0.372, s, fp, hoofc, 0.024 * lw)
        loft(m, [key(x * 0.85, 0.97, 0.38, 0.075 * lw, 0.13 * lw), key(x * 1.05, 0.8, 0.42, 0.075 * lw, 0.12 * lw), key(x, 0.62, 0.48, 0.045 * lw, 0.065 * lw),
                 key(x, 0.48, 0.52, 0.033 * lw, 0.04 * lw), key(x, 0.3, 0.48, 0.024 * lw, 0.028 * lw), key(x, 0.08, 0.448, 0.02 * lw, 0.022 * lw)],
             s, 12, 8, coat, leg_fn(coat, dark, 0.6, side), bp, (0, 0, 1))
        hoof(m, x, 0.445, s, bp, hoofc, 0.024 * lw)
        m.blob(V((0.062 * side, 1.5, -0.93)) * s, (0.022 * s, 0.02 * s, 0.018 * s), hoofc, HEAD, eye=1.0, rings=4, segs=7)
        m.blob(V((0.064 * side, 1.516, -0.926)) * s, (0.028 * s, 0.007 * s, 0.022 * s), dk(coat, 0.15), HEAD, rings=3, segs=7)   # the lid ridge
        eb = rotz_game(-side * 0.9) @ rotx_game(-0.4)
        m.blob(V((0.1 * side, 1.58, -0.85)) * s, (0.03 * s, 0.075 * s, 0.014 * s), coat, HEAD, rings=6, segs=10, basis=eb)
        m.blob(V((0.1 * side, 1.58, -0.85)) * s + eb @ V((0, 0, -0.007 * s)), (0.021 * s, 0.06 * s, 0.007 * s), pale, HEAD, rings=4, segs=8, basis=eb)
        m.blob(V((0.014 * side, 1.392, -1.116)) * s, (0.006 * s, 0.005 * s, 0.005 * s), C(0.02, 0.015, 0.012), HEAD, rings=3, segs=5)   # nostril
        if elk:
            beam = [V(p) * s for p in [(0.05 * side, 1.58, -0.83), (0.17 * side, 1.66, -0.78), (0.31 * side, 1.77, -0.7), (0.42 * side, 1.88, -0.63)]]
            m.tube(beam, [0.04 * s, 0.035 * s, 0.03 * s, 0.026 * s], 9, horn, HEAD, horn=True)
            pb = rotz_game(side * 0.55) @ P.rotz(-side * 0.3)
            m.blob(V((0.46 * side, 1.95, -0.6)) * s, (0.19 * s, 0.12 * s, 0.025 * s), horn, HEAD, horn=True, rings=6, segs=14, basis=pb)
            for k_ in range(6):
                p0 = V(((0.34 + 0.05 * k_) * side, 2.02 + 0.04 * math.sin(k_ * 1.3), -0.62 + 0.01 * k_)) * s
                m.tube([p0, p0 + V((0.025 * side, 0.12, -0.01)) * s], [0.018 * s, 0.0], 5, tip, HEAD, horn=True)
            m.tube([beam[1], beam[1] + V((0.02 * side, 0.06, -0.16)) * s], [0.02 * s, 0.0], 5, horn, HEAD, horn=True)
        else:
            beam = [V(p) * s for p in [(0.045 * side, 1.6, -0.86), (0.13 * side, 1.74, -0.8), (0.21 * side, 1.93, -0.72), (0.25 * side, 2.12, -0.65),
                                       (0.23 * side, 2.28, -0.6)]]
            m.tube(beam, [0.028 * s, 0.024 * s, 0.02 * s, 0.017 * s, 0.013 * s], 8, horn, HEAD, horn=True)
            for bi, d in ((1, V((0.02 * side, 0.06, -0.17))), (2, V((0.03 * side, 0.08, -0.15)))):
                a = beam[bi]
                m.tube([a, a + d * s * 0.55, a + d * s], [0.015 * s, 0.01 * s, 0.0], 6, tip, HEAD, horn=True)
            for d in (V((0.05 * side, 0.13, -0.03)), V((-0.03 * side, 0.12, 0.05)), V((0.0, 0.1, -0.08))):
                m.tube([beam[4], beam[4] + d * s], [0.012 * s, 0.0], 6, tip, HEAD, horn=True)
    loft(m, [key(0, 1.0, -0.48, 0.11 * heft, 0.18 * heft), key(0, 1.14, -0.58, 0.1 * heft, 0.16 * heft), key(0, 1.3, -0.7, 0.08 * heft, 0.12 * heft),
             key(0, 1.44, -0.82, 0.065, 0.09)], s, 10, 12, coat, hide, HEAD)

    def face(t, up, _s):
        return lerp(lerp(coat, dark, ss(0.65, 1.0, t) * 0.7), pale, ss(-0.2, -0.8, up) * 0.35)

    loft(m, [key(0, 1.52, -0.84, 0.06, 0.075), key(0, 1.53, -0.9, 0.058, 0.07), key(0, 1.48, -0.99, 0.045, 0.06), key(0, 1.42, -1.07, 0.034, 0.045),
             key(0, 1.39, -1.11, 0.026, 0.034)], s, 10, 12, coat, face, HEAD)
    m.blob(V((0, 1.39, -1.115)) * s, (0.026 * s, 0.022 * s, 0.012 * s), hoofc, HEAD, horn=True, rings=3, segs=6)
    if elk:
        m.tube([V((0, 1.08, -0.62)) * s, V((0, 1.18, -0.72)) * s, V((0, 1.3, -0.8)) * s], [0.05 * s, 0.045 * s, 0.02 * s], 7, dark, HEAD, squash=(1.0, 0.5))
        m.tube([V((0, 1.22, -0.84)) * s, V((0, 1.1, -0.86)) * s, V((0, 1.0, -0.85)) * s], [0.035 * s, 0.03 * s, 0.0], 6, dark, HEAD, squash=(0.6, 1.0))


def fox(m):
    red = C(0.84, 0.36, 0.08)
    dark = dk(red, 0.3)
    white = C(0.9, 0.87, 0.8)
    cream = C(0.82, 0.66, 0.46)
    black = C(0.05, 0.04, 0.035)
    loft(m, [key(0, 0.335, -0.2, 0.05, 0.075), key(0, 0.345, -0.14, 0.078, 0.1), key(0, 0.34, -0.03, 0.078, 0.098), key(0, 0.335, 0.07, 0.07, 0.09),
             key(0, 0.34, 0.16, 0.086, 0.1), key(0, 0.335, 0.24, 0.074, 0.088), key(0, 0.325, 0.31, 0.035, 0.05), key(0, 0.32, 0.34, 0.008, 0.016)],
         1.0, 20, 14, red, coat_fn(red, dark, cream, red, 2.0, 0.3, white), BODY)

    def stock(t, _u, _s):
        return lerp(red, black, ss(0.42, 0.62, t))

    for side in (1.0, -1.0):
        x = 0.05 * side
        fp = LEG_FR if side > 0 else LEG_FL
        bp = LEG_BR if side > 0 else LEG_BL
        loft(m, [key(x * 0.55, 0.32, -0.16, 0.03, 0.045), key(x * 0.9, 0.25, -0.17, 0.026, 0.036), key(x, 0.17, -0.178, 0.02, 0.026),
                 key(x, 0.09, -0.186, 0.014, 0.017), key(x, 0.04, -0.19, 0.013, 0.016)], 1.0, 12, 8, red, stock, fp, (0, 0, 1))
        loft(m, [key(x, 0.04, -0.188, 0.015, 0.02), key(x, 0.017, -0.2, 0.017, 0.026), key(x, 0.006, -0.225, 0.013, 0.02)], 1.0, 5, 8, black, None, fp)
        loft(m, [key(x * 0.5, 0.32, 0.17, 0.03, 0.05), key(x * 0.85, 0.27, 0.175, 0.03, 0.045), key(x, 0.2, 0.17, 0.022, 0.032),
                 key(x, 0.14, 0.2, 0.016, 0.02), key(x, 0.08, 0.195, 0.013, 0.016), key(x, 0.04, 0.19, 0.013, 0.016)], 1.0, 12, 8, red, stock, bp, (0, 0, 1))
        loft(m, [key(x, 0.04, 0.188, 0.015, 0.02), key(x, 0.017, 0.178, 0.017, 0.026), key(x, 0.006, 0.153, 0.013, 0.02)], 1.0, 5, 8, black, None, bp)

        def ear(t, up, _sd):
            c = lerp(red, cream, ss(0.0, -0.8, up) * 0.5)
            c = lerp(c, black, ss(0.1, 0.8, up) * 0.8)
            return lerp(c, black, ss(0.75, 0.95, t))

        loft(m, [key(0.038 * side, 0.47, -0.322, 0.034, 0.03), key(0.05 * side, 0.52, -0.315, 0.03, 0.026), key(0.064 * side, 0.575, -0.305, 0.019, 0.014),
                 key(0.078 * side, 0.635, -0.292, 0.004, 0.003)], 1.0, 10, 8, red, ear, HEAD, (0.55 * side, 0, 0.85))
        m.blob(V((0.036 * side, 0.466, -0.374)), (0.012, 0.01, 0.009), black, HEAD, eye=1.0, rings=4, segs=7)
        m.blob(V((0.036 * side, 0.474, -0.37)), (0.016, 0.004, 0.012), dark, HEAD, rings=3, segs=7)                      # the lid ridge
        m.blob(V((0.05 * side, 0.428, -0.365)), (0.02, 0.022, 0.038), dk(white, 0.08), HEAD, rings=5, segs=9)            # the cheek ruff
    loft(m, [key(0, 0.35, -0.16, 0.06, 0.085), key(0, 0.405, -0.23, 0.052, 0.072), key(0, 0.44, -0.29, 0.046, 0.058)], 1.0, 6, 12, red,
         coat_fn(red, dark, white, red, 2.0, 0.9, white), HEAD)

    def head(t, up, _s):
        c = lerp(red, dark, ss(0.7, 1.0, up) * 0.4)
        c = lerp(c, white, ss(-0.15, -0.7, up))
        c = lerp(c, white, ss(0.35, 0.55, t) * ss(0.3, -0.4, up) * 0.8)
        return lerp(c, black, ss(0.88, 0.98, t))

    loft(m, [key(0, 0.455, -0.29, 0.056, 0.054), key(0, 0.452, -0.335, 0.07, 0.058), key(0, 0.442, -0.385, 0.048, 0.04), key(0, 0.432, -0.44, 0.026, 0.024),
             key(0, 0.424, -0.485, 0.014, 0.014), key(0, 0.421, -0.502, 0.01, 0.01)], 1.0, 12, 12, red, head, HEAD)
    m.blob(V((0, 0.422, -0.504)), (0.014, 0.011, 0.01), black, HEAD, horn=True, rings=4, segs=7)

    def tail(t, up, _s):
        c = lerp(dk(red, 0.08), dark, ss(0.4, 1.0, up) * 0.45)
        return lerp(lerp(c, cream, ss(-0.1, -0.9, up) * 0.5), white, ss(0.78, 0.9, t))

    loft(m, [key(0, 0.335, 0.26, 0.028, 0.03), key(0, 0.32, 0.34, 0.06, 0.06), key(0, 0.27, 0.46, 0.078, 0.075), key(0, 0.22, 0.56, 0.06, 0.06),
             key(0, 0.195, 0.64, 0.028, 0.03), key(0, 0.185, 0.675, 0.004, 0.006)], 1.0, 12, 12, red, tail, TAIL, (0, 1, 0), lumps=0.03)


def hare(m):
    fur = C(0.56, 0.37, 0.19)
    dark = C(0.3, 0.19, 0.1)
    belly = C(0.74, 0.66, 0.54)
    black = C(0.07, 0.055, 0.045)
    white = C(0.9, 0.88, 0.84)
    loft(m, [key(0, 0.16, -0.12, 0.04, 0.06), key(0, 0.19, -0.07, 0.056, 0.082), key(0, 0.215, 0.0, 0.068, 0.098), key(0, 0.23, 0.08, 0.082, 0.108),
             key(0, 0.215, 0.15, 0.08, 0.1), key(0, 0.17, 0.205, 0.056, 0.075), key(0, 0.14, 0.235, 0.02, 0.035), key(0, 0.135, 0.245, 0.006, 0.012)],
         1.0, 20, 14, fur, coat_fn(fur, dark, belly, fur, 2.0), BODY, lumps=0.008)

    def paw(t, _u, _s):
        return lerp(fur, lt(fur, 0.15), ss(0.6, 1.0, t))

    for side in (1.0, -1.0):
        x = 0.045 * side
        fp = LEG_FR if side > 0 else LEG_FL
        bp = LEG_BR if side > 0 else LEG_BL
        loft(m, [key(x * 0.7, 0.16, -0.1, 0.028, 0.04), key(x * 0.95, 0.11, -0.105, 0.02, 0.026), key(x, 0.06, -0.11, 0.013, 0.016),
                 key(x, 0.02, -0.115, 0.012, 0.015)], 1.0, 9, 7, fur, paw, fp, (0, 0, 1))
        loft(m, [key(x, 0.02, -0.113, 0.013, 0.012), key(x, 0.008, -0.13, 0.014, 0.012), key(x, 0.004, -0.15, 0.01, 0.008)], 1.0, 4, 7, fur, None, fp)
        loft(m, [key(x * 0.5, 0.21, 0.1, 0.04, 0.07), key(x * 1.0, 0.15, 0.13, 0.052, 0.092), key(x * 1.05, 0.1, 0.18, 0.038, 0.058),
                 key(x, 0.055, 0.205, 0.026, 0.036), key(x, 0.03, 0.205, 0.022, 0.026)], 1.0, 14, 10, fur, None, bp, (0, 0, 1))
        loft(m, [key(x, 0.03, 0.205, 0.024, 0.02), key(x, 0.018, 0.14, 0.03, 0.018), key(x, 0.01, 0.07, 0.032, 0.016), key(x, 0.007, 0.03, 0.02, 0.012)],
             1.0, 10, 8, fur, paw, bp)
        m.blob(V((0.04 * side, 0.283, -0.19)), (0.016, 0.018, 0.015), black, HEAD, rings=5, segs=8)
        m.blob(V((0.046 * side, 0.283, -0.194)), (0.011, 0.012, 0.01), black, HEAD, eye=1.0, rings=4, segs=7)

        def ear(t, up, _sd):
            c = lerp(fur, belly, ss(0.0, -0.8, up) * 0.35)
            return lerp(c, black, ss(0.75, 0.93, t))

        loft(m, [key(0.02 * side, 0.3, -0.16, 0.012, 0.02), key(0.03 * side, 0.36, -0.135, 0.012, 0.03), key(0.04 * side, 0.43, -0.105, 0.011, 0.03),
                 key(0.046 * side, 0.485, -0.08, 0.008, 0.02), key(0.048 * side, 0.52, -0.065, 0.002, 0.004)], 1.0, 10, 8, fur, ear, HEAD, (0.45 * side, 0, 0.9))
    loft(m, [key(0, 0.2, -0.1, 0.044, 0.062), key(0, 0.24, -0.14, 0.042, 0.055)], 1.0, 4, 10, fur, None, HEAD)

    def head(t, up, _s):
        c = lerp(fur, dark, ss(0.6, 0.95, up) * 0.5)
        return lerp(c, belly, min(1.0, ss(0.65, 0.95, t) * 0.6 + ss(-0.2, -0.8, up) * 0.6))

    loft(m, [key(0, 0.285, -0.13, 0.03, 0.04), key(0, 0.29, -0.165, 0.045, 0.055), key(0, 0.28, -0.205, 0.048, 0.054), key(0, 0.268, -0.235, 0.038, 0.042),
             key(0, 0.26, -0.255, 0.028, 0.03), key(0, 0.255, -0.268, 0.018, 0.02)], 1.0, 10, 12, fur, head, HEAD)
    m.blob(V((0, 0.256, -0.272)), (0.017, 0.014, 0.01), black, HEAD, horn=True, rings=4, segs=7)
    m.blob(V((0, 0.185, 0.24)), (0.036, 0.04, 0.03), white, TAIL, rings=5, segs=8)


def boar(m):
    coat = C(0.2, 0.13, 0.08)
    bristle = C(0.38, 0.27, 0.15)
    dark = C(0.09, 0.07, 0.06)
    belly = C(0.33, 0.24, 0.16)
    tusk = C(0.86, 0.82, 0.7)
    snout = C(0.3, 0.2, 0.17)

    def body(t, up, _s):
        c = lerp(coat, belly, ss(-0.1, -0.8, up))
        return lerp(c, bristle, ss(0.6, 1.0, up) * 0.8)

    loft(m, [key(0, 0.54, -0.42, 0.14, 0.21), key(0, 0.6, -0.3, 0.215, 0.31), key(0, 0.62, -0.1, 0.225, 0.31), key(0, 0.58, 0.12, 0.2, 0.275),
             key(0, 0.54, 0.32, 0.17, 0.235), key(0, 0.5, 0.48, 0.115, 0.17), key(0, 0.47, 0.57, 0.03, 0.06)], 1.0, 18, 14, coat, body, BODY, lumps=0.02)
    for k_ in range(30):                                                     # the bristle ridge, shaggiest at the shoulders
        t = k_ / 29.0
        z = -0.55 + 0.91 * t
        y = 0.87 + 0.04 * math.sin(min(t * 1.4, 1.0) * math.pi) - 0.17 * t * t
        lb = 0.13 + (0.06 - 0.13) * t
        m.tube([V((0, y - 0.07, z)), V((0, y + lb * 0.5, z + 0.025)), V((0, y + lb, z + 0.07))], [0.03, 0.02, 0.0], 5, dk(bristle, 0.15 * t), BODY,
               squash=(0.55, 1.0))
    loft(m, [key(0, 0.5, 0.56, 0.012, 0.012), key(0, 0.5, 0.62, 0.01, 0.01), key(0, 0.44, 0.68, 0.01, 0.01)], 1.0, 3, 5, coat, None, TAIL)
    m.tube([V((0, 0.44, 0.67)), V((0, 0.4, 0.71))], [0.016, 0.0], 4, dark, TAIL, squash=(0.4, 1.0))
    for side in (1.0, -1.0):
        x = 0.135 * side
        fp = LEG_FR if side > 0 else LEG_FL
        bp = LEG_BR if side > 0 else LEG_BL
        loft(m, [key(x * 0.8, 0.6, -0.28, 0.07, 0.1), key(x * 1.0, 0.5, -0.285, 0.085, 0.12), key(x, 0.4, -0.29, 0.06, 0.08), key(x * 0.98, 0.3, -0.295, 0.042, 0.05),
                 key(x * 0.97, 0.16, -0.3, 0.033, 0.038), key(x * 0.97, 0.08, -0.305, 0.036, 0.04)], 1.0, 14, 9, coat, leg_fn(coat, dark, 0.5), fp, (0, 0, 1))
        hoof(m, x * 0.97, -0.31, 1.0, fp, dark, 0.034)
        loft(m, [key(x * 0.8, 0.6, 0.34, 0.08, 0.12), key(x * 1.08, 0.5, 0.36, 0.1, 0.15), key(x * 1.0, 0.4, 0.4, 0.07, 0.09), key(x, 0.31, 0.42, 0.045, 0.055),
                 key(x * 0.97, 0.17, 0.4, 0.034, 0.04), key(x * 0.97, 0.08, 0.395, 0.036, 0.04)], 1.0, 14, 9, coat, leg_fn(coat, dark, 0.5), bp, (0, 0, 1))
        hoof(m, x * 0.97, 0.395, 1.0, bp, dark, 0.034)
        m.tube([V((0.085 * side, 0.745, -0.62)), V((0.12 * side, 0.81, -0.6)), V((0.125 * side, 0.86, -0.58))], [0.045, 0.03, 0.0], 6, coat, HEAD,
               squash=(1.0, 0.4))
        m.blob(V((0.09 * side, 0.63, -0.77)), (0.012, 0.012, 0.011), dark, HEAD, eye=1.0, rings=4, segs=6)
        m.blob(V((0.09 * side, 0.645, -0.765)), (0.02, 0.006, 0.016), dk(coat, 0.2), HEAD, rings=3, segs=7)
        m.tube([V((0.05 * side, 0.4, -0.93)), V((0.085 * side, 0.4, -0.97)), V((0.1 * side, 0.46, -0.99)), V((0.095 * side, 0.52, -0.985))],
               [0.016, 0.014, 0.01, 0.0], 6, tusk, HEAD, horn=True)
        m.blob(V((0.02 * side, 0.39, -1.072)), (0.01, 0.014, 0.006), C(0.02, 0.015, 0.012), HEAD, horn=True, rings=3, segs=5)   # nostril

    def head(t, up, _s):
        c = lerp(lerp(coat, bristle, ss(0.7, 1.0, up) * 0.5), belly, ss(-0.2, -0.8, up))
        return lerp(c, snout, ss(0.7, 0.95, t))

    loft(m, [key(0, 0.58, -0.32, 0.16, 0.24), key(0, 0.58, -0.5, 0.15, 0.22), key(0, 0.55, -0.66, 0.125, 0.17), key(0, 0.48, -0.8, 0.095, 0.12),
             key(0, 0.42, -0.93, 0.07, 0.08), key(0, 0.39, -1.03, 0.058, 0.062)], 1.0, 12, 12, coat, head, HEAD)
    m.blob(V((0, 0.385, -1.05)), (0.062, 0.058, 0.02), dark, HEAD, horn=True, rings=5, segs=10)


def build(name, m, sc=None):
    """The mesh, triangles built here (no bmesh needed): each face turned to face away from its
    inside point, split into triangles, slivers and twins dropped, then the corner channels."""
    tris = []
    seen = set()
    for f, ins in zip(m.f, m.inside):
        f = list(dict.fromkeys(f))
        if len(f) < 3:
            continue
        c = sum((m.v[i] for i in f), V((0, 0, 0))) / len(f)
        nrm = (m.v[f[1]] - m.v[f[0]]).cross(m.v[f[2]] - m.v[f[0]])
        if len(f) == 4:
            nrm = nrm + (m.v[f[2]] - m.v[f[0]]).cross(m.v[f[3]] - m.v[f[0]])
        if nrm.dot(c - V(ins)) < 0.0:
            f.reverse()
        for k in range(1, len(f) - 1):
            t = (f[0], f[k], f[k + 1])
            a, b, d = m.v[t[0]], m.v[t[1]], m.v[t[2]]
            if (b - a).cross(d - a).length < 1e-10:
                continue
            key_ = tuple(sorted(t))
            if key_ in seen:
                continue
            seen.add(key_)
            tris.append(t)
    me = bpy.data.meshes.new(name)
    verts = [(p.x, -p.z, p.y) for p in m.v]                                # the game's frame -> Blender's (a mirror-free turn: winding kept)
    me.from_pydata(verts, [], tris)
    me.update(calc_edges=True)
    # every layer made first, then each looked up again by name right before it is written: a wrapper taken before the next layer was
    # added kept a pointer into loop data the new layer reallocated, and its foreach_set wrote into freed memory (1 Dec: the root of the
    # SIGBUS crashes, list_dealloc / BM_mesh_bm_from_me, and of numpy arrays found full of float bits)
    me.uv_layers.new(name="UVMap")
    me.uv_layers.new(name="UV2")
    me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    import numpy as np
    # the corners in order are the triangles' (from_pydata keeps them)
    lv = np.array(tris, dtype=np.int64).ravel()
    assert lv.size == len(me.loops)
    UV = np.array(m.uv, dtype=np.float32)
    UV2 = np.array(m.uv2, dtype=np.float32)
    UV2[:, 1] = 1.0 - UV2[:, 1]             # glTF turns V over on export: the shader reads UV2.y 1 = eye (9 Dec: every body drew as an eye)
    CO = np.clip(np.array(m.c, dtype=np.float32), 0.0, 1.0)
    A = np.array(m.a, dtype=np.float32)
    me.uv_layers["UVMap"].data.foreach_set("uv", UV[lv].ravel())
    me.uv_layers["UV2"].data.foreach_set("uv", UV2[lv].ravel())
    me.color_attributes["Col"].data.foreach_set("color", np.concatenate([CO[lv], A[lv][:, None]], axis=1).astype(np.float32).ravel())
    sm = np.ones(len(me.polygons), dtype=bool)
    me.polygons.foreach_set("use_smooth", sm)
    P._active_col(me)
    me.materials.append(bpy.data.materials.get("creature") or bpy.data.materials.new("creature"))
    ob = bpy.data.objects.new(name, me)
    (sc or bpy.context.scene).collection.objects.link(ob)
    return ob


SPECIES = {"deer": lambda m: deer(m, 1.0, 0), "stag": lambda m: hart(m, 1.0, False), "elk": lambda m: hart(m, 1.75, True), "fox": fox, "hare": hare,
           "boar": boar}


def main():
    sc = P.scene("WildAnimals")
    os.makedirs(OUT, exist_ok=True)
    out = {}
    for nm, fn in SPECIES.items():
        if ONLY and nm not in ONLY:
            continue
        P.clear_objects(sc)
        m = Mesh()
        fn(m)
        ob = build(nm.capitalize(), m, sc)
        for o in sc.objects:
            o.select_set(o is ob)
        o = None
        with bpy.context.temp_override(scene=sc):
            bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, nm + ".glb"), export_format='GLB', use_selection=True, use_active_scene=True,
                                      export_apply=True, export_yup=True, export_materials='EXPORT', export_image_format='NONE',
                                      export_normals=True, export_texcoords=True, export_vertex_color='ACTIVE')
        out[nm] = len(ob.data.polygons)
        print("WILD %s %d tris" % (nm, out[nm]))
        ob = None                                              # (no reference survives into the next species' clear_objects)
    return out


result = main()
