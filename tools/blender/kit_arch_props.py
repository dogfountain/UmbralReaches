"""Family 1 of the model check's Job 2 (1 Dec): the kit architecture's box-built fittings, modelled. The walls, stairs and terraces the
kit fits to the ground (the tavern's yard wall and porch, Thorn Henge's flight and terrace, the summit's, the Ossuary's masonry) stay
kit: bevelled, triplanar, laid on the land each build. What was a stack of boxes standing alone is modelled here; the game keeps
each old box's collision (OssKit.visual off round them) and places the model over it.

  props/tavern_hearth.glb      the Kindled Keg's hearth: a flagged hearthstone, two corbelled cheeks, a moulded oak mantel beam on
                               stone corbels, the chimney breast to the ceiling (3.0 m), a sooted fireback, a log grate with four
                               logs. Origin at the hearth's back wall on the floor, the room toward -x (the game's frame)
  props/tavern_lamp_post.glb   the porch lantern: a forged square post (1.7 m of it underground), a scrolled bracket, a cage
                               lantern with a pyramid hat (its lit glass stays the kit's glow), origin at the post's foot
  props/tavern_tap.glb         a barrel's brass-and-iron tap, its spout toward -x
  props/tavern_duckboard.glb   the slatted board behind the bar (7.8 x 0.56 x 0.3 m), origin at its middle on the floor
  props/tavern_footstep.glb    the oak foot step along the counter (6.8 x 0.39 x 0.22 m)
  props/tavern_rushes.glb      strewn rushes by the door (2.0 x 1.3 m), loose strands, no mat
  props/hw_hearthstone.glb     Hearthward's hearthstone on the green: a dressed plinth, a sloped top slab with a burnt hollow
  props/chop_block.glb         a chopping block: an elm round with its bark, a hatchet in it, chips; split logs round it apart
                               (props/split_log.glb, one billet)

  UMBRAL_REDUCE=0 tools/blender/run.sh kit_arch_props.py [-- --only hearth,post]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prop_lib as P  # noqa: E402
import bpy  # noqa: E402
from prop_lib import V, rotz, rotx, roty  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []


def G(x, y, z):
    """The game's local (x, y, z) in Blender."""
    return V((x, -z, y))


def hearth():
    st = P.Part(11)
    tm = P.Part(12)
    ir = P.Part(13)
    # hearthstone: three flags over a 0.3 m plinth, 0.9 deep, 2.8 wide (kit: x -0.9..0, z -1.4..1.4)
    st.stone("stone", G(-0.45, 0.13, 0.0), (0.9, 2.8, 0.26), bevel=0.03, chip=0.01)
    for i, (z0, z1) in enumerate(((-1.4, -0.45), (-0.45, 0.5), (0.5, 1.4))):
        st.stone("stone", G(-0.46, 0.285, (z0 + z1) * 0.5), (0.92, z1 - z0 - 0.02, 0.05), bevel=0.012, chip=0.006)
    # cheeks: coursed blocks, each a little different (kit: x -0.55..0, z +-1.3 +- 0.2, to 1.5)
    for s in (-1.0, 1.0):
        y = 0.3
        for i, hh in enumerate((0.34, 0.3, 0.32, 0.24)):
            d = 0.55 - 0.02 * (i % 2)
            st.stone("stone", G(-d * 0.5, y + hh * 0.5, s * 1.3), (d, 0.4 + 0.02 * (i % 2), hh - 0.01), bevel=0.025, chip=0.012)
            y += hh
        # a corbel stepping out under the mantel
        st.stone("stone", G(-0.62, 1.42, s * 1.3), (0.24, 0.36, 0.16), bevel=0.02)
    # the mantel: an oak beam 0.25 deep with a chamfered soffit, a stone shelf over it (kit: x -0.7..0, y 1.5..1.75, z +-1.6)
    tm.plank("timber", G(-0.38, 1.6, 0.0), (0.62, 3.2, 0.2), warp=0.006, bevel=0.025)
    st.stone("stone", G(-0.36, 1.73, 0.0), (0.72, 3.3, 0.06), bevel=0.012)
    # the breast to the ceiling (kit: x -0.45..0, y 1.75..3.0, z +-1.2): coursed ashlar, the joints broken course to course,
    # a weathered drip course two thirds up (1 Dec, section 3: it was two plain slabs)
    y = 1.76
    for i, hh in enumerate((0.3, 0.28, 0.06, 0.3, 0.3)):
        if hh < 0.1:
            st.stone("stone", G(-0.25, y + hh * 0.5, 0.0), (0.5, 2.5, hh), bevel=0.015, chip=0.004)                     # the drip
            y += hh
            continue
        d = 0.45 - 0.02 * (i > 2)
        cuts = [-1.2, -0.55, 0.15, 0.7, 1.2] if i % 2 == 0 else [-1.2, -0.85, -0.1, 0.5, 1.2]
        for z0, z1 in zip(cuts, cuts[1:]):
            st.stone("stone", G(-d * 0.5, y + hh * 0.5, (z0 + z1) * 0.5), (d, z1 - z0 - 0.012, hh - 0.012), bevel=0.02, chip=0.012)
        y += hh
    # the firebox (1 Dec, section 3: it read as a flat dark panel, "a TV screen"): a real chamber 0.5 m deep behind a lintel,
    # its jambs splayed in to a narrower back (2.2 m at the mouth, 1.5 at the back), the back upright to 0.95 then leaning
    # forward in corbelled courses to the throat, all of it in sooted brick courses; the kit's dark panel stays behind it
    FX, BX, FZ, BZ, Y0, Y1 = -0.53, -0.08, 1.1, 0.75, 0.31, 1.31
    n = 8
    hc = (Y1 + 0.17 - Y0) / n
    for s in (-1.0, 1.0):
        a, b = V((FX, -s * FZ, 0)), V((BX, -s * BZ, 0))
        d = b - a
        ang = math.atan2(d.y, d.x)
        out = V((-d.y, d.x, 0)).normalized()
        if out.dot(V((0, -s, 0))) < 0:
            out = -out
        for i in range(n):
            c = (a + b) * 0.5 + out * 0.06 + d.normalized() * (0.03 if i % 2 else -0.03)
            st.stone("stone", V((c.x, c.y, Y0 + hc * (i + 0.5))), (d.length + 0.08, 0.12, hc - 0.008), m=rotz(ang), bevel=0.012,
                     chip=0.008)
    for i in range(5):                                                         # the back, upright
        y = Y0 + 0.128 * (i + 0.5)
        cuts = [-BZ - 0.06, -0.25, 0.3, BZ + 0.06] if i % 2 == 0 else [-BZ - 0.06, 0.0, BZ + 0.06]
        for z0, z1 in zip(cuts, cuts[1:]):
            st.stone("stone", G(BX + 0.06, y, (z0 + z1) * 0.5), (0.12, z1 - z0 - 0.008, 0.12), bevel=0.012, chip=0.008)
    for i in range(4):                                                         # the back, leaning to the throat
        y = Y0 + 0.64 + 0.13 * (i + 0.5)
        x = BX + 0.06 - 0.04 * (i + 1)
        st.stone("stone", G(x, y, 0.0), (0.14 + 0.05 * (i + 1), 2 * BZ + 0.12, 0.122), bevel=0.012, chip=0.008)
    st.stone("stone", G(-0.25, 1.49, 0.0), (0.45, 2.3, 0.04), bevel=0.006)    # the throat's soffit, under the mantel
    # the lintel over the mouth: a dressed stone, a keystone proud in its middle
    st.stone("stone", G(-0.5, Y1 + 0.095, 0.0), (0.2, 2.36, 0.19), bevel=0.02, chip=0.01)
    st.stone("stone", G(-0.51, Y1 + 0.08, 0.0), (0.22, 0.32, 0.22), bevel=0.02, chip=0.008)
    # the fireback: a cast plate on the upright back with an arched head, a raised rim and a boss
    ir.box("iron", G(BX - 0.012, 0.475, 0.0), (0.025, 0.6, 0.29))
    ir.lathe("iron", [(0.0, 0.0), (0.3, 0.0), (0.3, 0.025), (0.0, 0.025)], 18, at=G(BX - 0.025, 0.62, 0.0), m=roty(math.pi / 2))
    rim = [(G(BX - 0.03, 0.33, -0.3), 0.012, 0.012), (G(BX - 0.03, 0.62, -0.3), 0.012, 0.012)]
    rim += [(G(BX - 0.03, 0.62 + 0.3 * math.sin(t), -0.3 * math.cos(t)), 0.012, 0.012) for t in [math.pi * k / 8 for k in range(1, 8)]]
    rim += [(G(BX - 0.03, 0.62, 0.3), 0.012, 0.012), (G(BX - 0.03, 0.33, 0.3), 0.012, 0.012)]
    ir.tube("iron", rim, 6)
    ir.lathe("iron", [(0.08, 0.0), (0.08, 0.012), (0.05, 0.028), (0.0, 0.033)], 14, at=G(BX - 0.022, 0.62, 0.0), m=roty(-math.pi / 2))
    # ash banked against the back and round the grate (the kit's coals glow on top of it)
    for z, w in ((-0.5, 0.3), (0.45, 0.35), (0.0, 0.5)):
        st.blob("stone", G(-0.2, 0.315, z), (0.16, w, 0.05), sub=2, rough=0.2, flat=0.8)
    # a log grate: two firedogs and bars, four logs (kit logs: x -0.3, y 0.45.., z -0.4..0.35)
    for s in (-0.45, 0.45):
        ir.tube("iron", [(G(-0.55, 0.3, s), 0.02, 0.02), (G(-0.5, 0.62, s), 0.018, 0.018), (G(-0.56, 0.7, s), 0.026, 0.026)], 6)
        ir.rod("iron", G(-0.55, 0.42, s), G(-0.12, 0.42, s), 0.016)
    for i in range(4):
        a = 0.4 * i - 0.6
        c = G(-0.3, 0.47 + 0.07 * (i % 2), -0.4 + 0.25 * i)
        d = rotz(a) @ V((0, -0.35, 0))
        tm.rod("timber", c - d, c + d, 0.06, n=7, r1=0.055, lump=0.06)
    return {"Hearth": None, "parts": [("Hearth", st), ("HearthOak", tm), ("HearthIron", ir)]}


def post():
    ir = P.Part(21)
    # a forged post 0.1 square from 1.7 m under the ground to 2.6, a collar, a ball finial
    ir.stone("iron", G(0, 0.45, 0), (0.1, 0.1, 4.3), bevel=0.012, chip=0.0)
    ir.lathe("iron", [(0.08, -0.02), (0.08, 0.12), (0.065, 0.16), (0.05, 0.16)], 8, at=G(0, 0, 0))          # the foot's collar
    ir.lathe("iron", [(0.06, 2.55), (0.075, 2.6), (0.06, 2.64), (0.0, 2.64)], 8, at=G(0, 0, 0))
    ir.blob("iron", G(0, 2.72, 0), (0.05, 0.05, 0.06), sub=1, rough=0.0)
    # the bracket: a flat bar out to -z with a scroll under it, the hook at its end
    ir.box("iron", G(0, 2.5, -0.26), (0.035, 0.5, 0.035))
    pts = []
    for k in range(9):
        t = k / 8.0
        a = t * math.pi * 1.4
        pts.append((G(0, 2.48 - 0.18 * math.sin(a) * (1 - 0.4 * t), -0.06 - 0.36 * t), 0.012, 0.012))
    ir.tube("iron", pts, 5)
    ir.tube("iron", [(G(0, 2.5, -0.5), 0.008, 0.008), (G(0, 2.46, -0.5), 0.008, 0.008), (G(0, 2.43, -0.5), 0.008, 0.008)], 5)
    # the lantern round the kit's glow (0.22 x 0.3 x 0.22 at y 2.25): corner posts, a foot tray, a pyramid hat and ring
    for sx in (-1, 1):
        for sz in (-1, 1):
            ir.box("iron", G(sx * 0.12, 2.25, -0.5 + sz * 0.12), (0.018, 0.018, 0.34))
    ir.box("iron", G(0, 2.085, -0.5), (0.27, 0.27, 0.03))
    for y in (2.15, 2.35):
        for sz in (-1, 1):
            ir.box("iron", G(0, y, -0.5 + sz * 0.12), (0.25, 0.012, 0.012))
            ir.box("iron", G(sz * 0.12, y, -0.5), (0.012, 0.25, 0.012))
    bm = ir.bm("iron")
    base = [G(sx * 0.15, 2.42, -0.5 + sz * 0.15) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    vs = [bm.verts.new(p) for p in base]
    tip = bm.verts.new(G(0, 2.56, -0.5))
    for i in range(4):
        bm.faces.new([vs[i], vs[(i + 1) % 4], tip])
    bm.faces.new(vs[::-1])
    ir.tube("iron", [(G(0, 2.56, -0.5), 0.01, 0.01), (G(0, 2.6, -0.5), 0.01, 0.01)], 5)
    return {"parts": [("LampPost", ir)]}


def tap():
    ir = P.Part(31)
    ir.lathe("iron", [(0.03, 0.0), (0.03, 0.03), (0.022, 0.035), (0.02, 0.12), (0.024, 0.13), (0.0, 0.13)], 8, m=roty(-math.pi / 2))
    ir.tube("iron", [(G(-0.11, 0.0, 0), 0.012, 0.012), (G(-0.13, -0.03, 0), 0.011, 0.011), (G(-0.135, -0.07, 0), 0.01, 0.01)], 6)
    ir.box("iron", G(-0.07, 0.05, 0), (0.016, 0.016, 0.07))
    ir.box("iron", G(-0.07, 0.085, 0), (0.016, 0.07, 0.014))
    return {"parts": [("Tap", ir)]}


def duckboard(length=7.8, depth=0.56, high=0.3):
    tm = P.Part(41)
    # bearers across, slats along with gaps (the kit block: length x depth x high, origin at its middle on the floor)
    nb = int(length / 0.9) + 1
    for i in range(nb):
        x = -length * 0.5 + 0.06 + (length - 0.12) * i / (nb - 1)
        tm.plank("timber", G(x, (high - 0.05) * 0.5, 0), (0.08, depth - 0.02, high - 0.05), warp=0.0, bevel=0.006)
    ns = 6
    w = depth / ns
    for j in range(ns):
        z = -depth * 0.5 + w * (j + 0.5)
        tm.plank("timber", G(0, high - 0.024, z), (length, w - 0.018, 0.045), warp=0.006, bevel=0.006)
    return {"parts": [("Duckboard", tm)]}


def footstep():
    tm = P.Part(42)
    length, depth, high = 6.8, 0.39, 0.22
    tm.plank("timber", G(0, high - 0.03, 0), (length, depth, 0.06), warp=0.005, bevel=0.012)            # the tread
    tm.plank("timber", G(0, (high - 0.06) * 0.5, -depth * 0.5 + 0.025), (length - 0.04, 0.05, high - 0.06), warp=0.0, bevel=0.008)
    for i in range(6):
        x = -length * 0.5 + 0.1 + (length - 0.2) * i / 5
        tm.plank("timber", G(x, (high - 0.06) * 0.5, 0.03), (0.07, depth - 0.1, high - 0.06), warp=0.0, bevel=0.006)
    return {"parts": [("Footstep", tm)]}


def rushes():
    th = P.Part(51)
    rng = th.rng
    for i in range(70):
        x = rng.uniform(-0.95, 0.95)
        z = rng.uniform(-0.6, 0.6)
        a = rng.uniform(0, math.tau)
        ln = rng.uniform(0.25, 0.55)
        d = V((math.cos(a), math.sin(a), 0)) * ln * 0.5
        c = G(x, 0.006 + 0.004 * (i % 3), z)
        mid = c + V((0, 0, 0.008 + rng.uniform(0, 0.012)))
        th.tube("thatch", [(c - d, 0.006, 0.003), (mid, 0.007, 0.003), (c + d, 0.004, 0.002)], 3)
    return {"parts": [("Rushes", th)]}


def hearthstone():
    st = P.Part(61)
    st.stone("stone", G(0, 0.12, 0), (1.3, 0.9, 0.5), bevel=0.045, chip=0.02, seg=2)                         # kit: 1.3 x 0.5 x 0.9 at 0.12
    m = rotx(-0.25)                                                                                          # the kit's top: Basis(RIGHT, -0.25)
    st.stone("stone", G(0, 0.42, 0), (1.1, 0.7, 0.12), m=m, bevel=0.03, chip=0.012)
    st.blob("stone", G(0, 0.505, 0.1), (0.24, 0.14, 0.008), m=m, sub=2, rough=0.25)                         # the burnt hollow's lip
    return {"parts": [("Hearthstone", st)]}


def chop_block():
    tm = P.Part(71)
    ir = P.Part(72)
    # an elm round (1 Dec, section 3: it was a 14-sided faceted drum and a hatchet with no head): 30 sides, the bark in
    # vertical ridges and furrows that run the height (the same phase every ring), a flared foot, the sawn top a shallow
    # dish inside a bark lip; top at 0.5 (Maud's page lies on it, at -0.08)
    bm = tm.bm("timber")
    N = 30
    ridge = [1.0 + 0.05 * abs(math.sin(k * 1.31)) ** 0.5 - 0.035 * (k % 3 == 0) + 0.015 * math.sin(k * 5.1 + 1.0) for k in range(N)]
    prof = [(0.315, -0.04), (0.31, 0.03), (0.285, 0.12), (0.272, 0.3), (0.268, 0.47), (0.262, 0.495), (0.245, 0.502)]
    rings = []
    for i, (r, y) in enumerate(prof):
        rr = [r * (ridge[k] if i < len(prof) - 1 else 1.0 + 0.3 * (ridge[k] - 1.0)) * (1.0 + 0.02 * math.sin(k * 0.7 + y * 9.0))
              for k in range(N)]
        rings.append([bm.verts.new(G(math.cos(math.tau * k / N) * rr[k], y, math.sin(math.tau * k / N) * rr[k])) for k in range(N)])
    for r, y in ((0.2, 0.497), (0.1, 0.492)):                                # the sawn face, worn into a dish
        rings.append([bm.verts.new(G(math.cos(math.tau * k / N) * r, y, math.sin(math.tau * k / N) * r)) for k in range(N)])
    for A, B in zip(rings, rings[1:]):
        for k in range(N):
            bm.faces.new([A[k], A[(k + 1) % N], B[(k + 1) % N], B[k]])
    bm.faces.new(rings[0][::-1])
    c = bm.verts.new(G(0, 0.49, 0))
    for k in range(N):
        bm.faces.new([rings[-1][k], rings[-1][(k + 1) % N], c])
    # a hatchet bitten 3 cm into the top: a forged head (poll, eye, neck, a flared bit with a beard, the cheeks thinning to the
    # edge) in the plane of its haft, the haft through the eye rising 25 degrees out over the bark
    o, up = V((1.0, 0.0, 0.0)), V((0.0, 1.0, 0.0))
    tl = math.radians(25)
    h = o * math.cos(tl) + up * math.sin(tl)
    b = o * math.sin(tl) - up * math.cos(tl)
    t = h.cross(b).normalized()
    # (2 Dec: the head read as a small wedge beside the 0.42 m haft at a yard's distance: 1.4x, a 0.18 m head with a
    # 0.16 m bit, cheeks 4.4 cm at the eye; the edge stays where it bites)
    K = 1.4
    edge = V((0.15, 0.487, 0.06))
    E = edge - b * 0.125 * K
    prof2 = [(u * K, v * K) for u, v in
             [(-0.03, -0.021), (-0.03, 0.021), (0.0, 0.027), (0.028, 0.024), (0.05, 0.018), (0.1, 0.042), (0.12, 0.046), (0.128, 0.0),
              (0.12, -0.066), (0.1, -0.07), (0.055, -0.024), (0.028, -0.024), (0.0, -0.027)]]

    def th(u):
        u /= K
        return 0.044 if u < 0.028 else 0.044 + (0.004 - 0.044) * min(1.0, (u - 0.028) / 0.1)
    bi = ir.bm("iron")
    fr = [bi.verts.new(G(*(E + b * u + h * v + t * th(u) * 0.5))) for u, v in prof2]
    bk = [bi.verts.new(G(*(E + b * u + h * v - t * th(u) * 0.5))) for u, v in prof2]
    bi.faces.new(fr)
    bi.faces.new(bk[::-1])
    for i in range(len(prof2)):
        j = (i + 1) % len(prof2)
        bi.faces.new([fr[j], fr[i], bk[i], bk[j]])
    # the haft: ash, oval, through the eye with its wedge proud, swelling to a knob at the grip
    hp = [(E - h * 0.05, 0.022, 0.016), (E + h * 0.06, 0.021, 0.015), (E + h * 0.24 + up * 0.008, 0.018, 0.014),
          (E + h * 0.4 + up * 0.004, 0.02, 0.016), (E + h * 0.44, 0.025, 0.02), (E + h * 0.46, 0.015, 0.012)]
    tm.tube("timber", [(G(*p), rx, ry) for p, rx, ry in hp], 8)
    rng = tm.rng
    for i in range(7):                                                                                       # chips at its foot
        a = i * 0.9 + rng.uniform(-0.2, 0.2)
        r = rng.uniform(0.36, 0.55)
        tm.stone("timber", G(math.cos(a) * r, 0.008, math.sin(a) * r), (rng.uniform(0.05, 0.1), rng.uniform(0.025, 0.04), 0.014),
                 m=rotz(rng.uniform(0, 3.1)) @ rotx(rng.uniform(-0.2, 0.2)), bevel=0.004, chip=0.004)
    return {"parts": [("ChopBlock", tm), ("ChopIron", ir)]}


def split_log():
    tm = P.Part(73)
    # a billet split in quarters: a wedge section with its bark side
    bm = tm.bm("timber")
    r = 0.075
    ring = []
    for z in (-0.22, 0.22):
        pts = [V((0, 0, 0))] + [V((math.cos(a) * r, math.sin(a) * r, 0)) for a in [math.radians(t) for t in range(0, 91, 18)]]
        ring.append([bm.verts.new(V((p.x - 0.03, z, p.y - 0.03))) for p in pts])
    a, b = ring
    n = len(a)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([a[i], a[j], b[j], b[i]])
    bm.faces.new(a[::-1])
    bm.faces.new(b)
    return {"parts": [("SplitLog", tm)]}


REG = {"hearth": ("props/tavern_hearth.glb", hearth), "post": ("props/tavern_lamp_post.glb", post), "tap": ("props/tavern_tap.glb", tap),
       "duckboard": ("props/tavern_duckboard.glb", duckboard), "footstep": ("props/tavern_footstep.glb", footstep),
       "rushes": ("props/tavern_rushes.glb", rushes), "hearthstone": ("props/hw_hearthstone.glb", hearthstone),
       "chop": ("props/chop_block.glb", chop_block), "split": ("props/split_log.glb", split_log)}


def main():
    out = {}
    sc = P.scene("KitArch")
    for k, (rel, fn) in REG.items():
        if ONLY and k not in ONLY:
            continue
        d = fn()
        parts = {}
        for nm, p in d["parts"]:
            parts[nm] = p
        out[k] = P.export(rel, parts, sc=sc, tile=0.6) if k not in FINISH else export_finished(rel, parts, sc, *FINISH[k])
    return out


def _soot(x, y, z):
    """How sooted a point of the hearth is (game frame): inside the firebox, darker to the back and up to the throat; the
    breast's face stained over the mantel's middle."""
    if x > -0.62 and abs(z) < 1.16 and 0.3 < y < 1.53:
        return min(0.93, 0.45 + 0.35 * min(1.0, (x + 0.6) / 0.5) + 0.2 * min(1.0, max(0.0, y - 0.4)))
    if 1.74 < y < 2.6 and abs(z) < 0.9 and x < -0.2:
        return 0.25 * (1.0 - abs(z) / 0.9) * (1.0 - (y - 1.74) / 0.86)
    return 0.0


# (1 Dec, section 3) per model: (dark(x, y, z) in the game's frame or None, part names drawn smooth)
FINISH = {"hearth": (_soot, ()), "chop": (None, ("ChopBlock",))}


def export_finished(rel, parts, sc, dark, smooth):
    """P.export (copied, prop_lib stays as it is) with the built tone multiplied down by `dark` and `smooth` parts smoothed."""
    P.clear_objects(sc)
    objs = []
    for nm, p in parts.items():
        objs += P.finish(nm, p, sc, 0.6)
    for o in objs:
        me = o.data
        if o.name.split("__")[0] in smooth:
            for pg in me.polygons:
                pg.use_smooth = True
        if dark is None:
            continue
        ca = me.color_attributes["Col"]
        for i, lp in enumerate(me.loops):
            co = me.vertices[lp.vertex_index].co
            f = 1.0 - dark(co.x, co.z, -co.y)
            c = ca.data[i].color
            ca.data[i].color = (c[0] * f, c[1] * f, c[2] * f, 1.0)
    for o in sc.objects:
        o.select_set(o in objs)
    with bpy.context.temp_override(scene=sc):
        bpy.ops.export_scene.gltf(filepath=os.path.join(P.MODELS, rel), export_format='GLB', use_selection=True, use_active_scene=True,
                                  export_apply=True, export_yup=True, export_materials='EXPORT', export_image_format='NONE',
                                  export_normals=True, export_texcoords=True, export_vertex_color='ACTIVE')
    tris = sum(len(pg.vertices) - 2 for o in objs for pg in o.data.polygons)
    print("PROP_LIB %-40s %6d tris  %s" % (rel, tris, [o.name for o in objs]))
    return tris


result = main()
