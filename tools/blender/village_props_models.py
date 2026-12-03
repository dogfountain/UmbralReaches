"""Family 2 of the model check's Job 2 (1 Dec): the village props (core/life/village/village_props.gd) that were kit boxes and
blobs, modelled. Each is drawn at the anchor the code already uses (the game's frame, origin at that anchor's ground), so the
code swaps its boxes for one placement. Built with prop_lib (`<Part>__<set>` in the game's PBR sets, box UVs, a vertex tone).

  props/camp_firepit.glb     nine fire-blackened stones in a ring (r 0.48), three crossed half-burnt logs
  props/log_seat.glb         a 1.4 m log with its bark, flattened on top where it is sat on, a branch stub
  props/lean_to_frame.glb    two forked posts, a ridge pole lashed on, seven branch rafters (the hide stays the code's sheet)
  props/stake_lantern.glb    a split stake 1.5 m, a hook, a cage lantern round the kit's glow (its glass at 1.35)
  props/stake_lantern_s.glb  the same on a 1.2 m stake (the sexton's, glass at 1.1)
  props/ash_cart.glb         the ash-wife's handcart: a boarded bed with sides, shafts, legs, two spoked wheels with iron tyres, an
                             axle, three ash bins, three oil jars, a rope coil, the lamp pole and bracket (its glass is the kit's)
  props/ladder.glb           a 3.0 m ladder (split rails, eight round rungs) along +z from its foot
  props/well_boards.glb      the boards nailed over the fouled well (five warped planks on two battens, a chalked cross)
  props/turf_stack.glb       six cut turves drying, grass side down, a capping turf
  props/quarry_block.glb     a squared block on two skids, spalls round it
  props/moor_windbreak.glb   seven moor stones set in an arc (r 1.4) on the windward side
  props/bell_mould.glb       a cracked bell mould on its side (clay shell in six sherds), a pig of cold bronze
  props/graft_trestle.glb    a grafting trestle: a plank on two crossed legs, a knife, scions bound with bast
  props/fallen_headstone.glb a fallen headstone with four candle stubs on it (their flames are the kit's glow)
  props/punt.glb             an upturned punt: a flat bottom, sides and a transom, tarred seams
  props/mooring_post.glb     a leaning oak post, a rope round it
  props/downs_camp.glb       a hurdle leaned on two stakes, a feed sack, a coil of rope

  UMBRAL_REDUCE=0 tools/blender/run.sh village_props_models.py [-- --only cart,ladder]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prop_lib as P  # noqa: E402
from prop_lib import V, rotz, rotx, roty  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []


def G(x, y, z):
    return V((x, -z, y))


def yaw(a):
    """The game's Basis(UP, a) in Blender."""
    return rotz(a)


def firepit():
    st = P.Part(101)
    tm = P.Part(102)
    for i in range(9):
        a = math.tau * i / 9.0
        st.blob("stone", G(math.cos(a) * 0.48, 0.03, math.sin(a) * 0.48), (0.14, 0.11, 0.09), m=yaw(a * 1.7), sub=2, rough=0.22, flat=0.5)
    for j in range(3):
        a2 = j * 1.05
        m = yaw(a2) @ rotx(0.0) @ roty(0.25)
        c = G(0, 0.1, 0)
        d = m @ V((0.35, 0, 0))
        tm.rod("timber", c - d, c + d, 0.06, n=7, r1=0.05, lump=0.08)
    return [("Firepit", st), ("FirepitLogs", tm)]


def log_seat():
    tm = P.Part(111)
    rings = []
    for i in range(7):
        t = i / 6.0
        z = -0.7 + 1.4 * t
        r = 0.19 + 0.01 * math.sin(t * math.pi) - 0.01 * t
        rings.append((G(0, 0.17 + 0.02 * math.sin(t * math.pi), z), r, r * 0.93))
    tm.tube("timber", rings, 11, lump=0.05)
    tm.box("timber", G(0, 0.345, 0), (0.24, 0.9, 0.02))                                                    # the sat-on flat
    tm.rod("timber", G(0.12, 0.25, 0.35), G(0.3, 0.38, 0.42), 0.035, n=5, r1=0.02)                           # a branch stub
    return [("LogSeat", tm)]


def lean_to():
    tm = P.Part(121)
    for s in (-1.0, 1.0):
        tm.rod("timber", G(s * 0.9, -0.15, 0.4), G(s * 0.9, 1.3, 0.4), 0.045, n=6, r1=0.038, lump=0.06)
        tm.rod("timber", G(s * 0.9, 1.15, 0.4), G(s * 0.9 + s * 0.12, 1.48, 0.42), 0.03, n=5, r1=0.02)       # the fork
    tm.rod("timber", G(-1.05, 1.38, 0.4), G(1.05, 1.38, 0.4), 0.045, n=6, lump=0.05)
    for s in (-1.0, 1.0):                                                                                    # lashings
        tm.tube("timber", [(G(s * 0.9, 1.38, 0.32), 0.06, 0.06), (G(s * 0.9, 1.38, 0.48), 0.06, 0.06)], 6)
    for i in range(7):
        x = -0.9 + 0.3 * i
        tm.rod("timber", G(x, 1.42, 0.5), G(x + 0.04 * ((i % 3) - 1), 0.02, -0.95), 0.025, n=5, r1=0.02, lump=0.08)
    return [("LeanTo", tm)]


def stake_lantern(h=1.5):
    tm = P.Part(131)
    ir = P.Part(132)
    s = h / 1.5
    tm.tube("timber", [(G(0, -0.25, 0), 0.03, 0.03), (G(0, 0.0, 0), 0.036, 0.034), (G(0, h * 0.6, 0), 0.034, 0.032),
                       (G(0, h, 0), 0.03, 0.028)], 6, lump=0.06)
    g = 1.35 * s                                                                                              # the glass's centre
    for sx in (-1, 1):
        for sz in (-1, 1):
            ir.box("iron", G(sx * 0.065, g, sz * 0.065), (0.012, 0.012, 0.22))
    ir.box("iron", G(0, g - 0.105, 0), (0.16, 0.16, 0.025))
    ir.box("iron", G(0, g + 0.115, 0), (0.17, 0.17, 0.02))
    bm = ir.bm("iron")
    vs = [bm.verts.new(G(sx * 0.085, g + 0.125, sz * 0.085)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    tip = bm.verts.new(G(0, g + 0.21, 0))
    for i in range(4):
        bm.faces.new([vs[i], vs[(i + 1) % 4], tip])
    bm.faces.new(vs[::-1])
    ir.tube("iron", [(G(0, g + 0.2, 0), 0.025, 0.006), (G(0, g + 0.25, 0), 0.025, 0.006)], 6)
    return [("StakeLantern", tm), ("StakeLanternIron", ir)]


def wheel(p_tm, p_ir, c, side, r=0.42):
    """A spoked wheel at c, its axle along the game's z (side = +-1)."""
    m = rotx(math.pi / 2)                                                                                     # lathe Z -> Blender -Y (game +z)
    p_tm.lathe("timber", [(r - 0.06, -0.035), (r - 0.01, -0.035), (r - 0.01, 0.035), (r - 0.06, 0.035)], 18, at=c, m=m, cap0=False, cap1=False)
    p_tm.lathe("timber", [(r - 0.06, 0.035), (r - 0.06, -0.035)], 18, at=c, m=m, cap0=False, cap1=False)
    p_ir.lathe("iron", [(r - 0.012, -0.04), (r + 0.008, -0.04), (r + 0.008, 0.04), (r - 0.012, 0.04), (r - 0.012, -0.04)], 22, at=c, m=m,
               cap0=False, cap1=False)
    p_tm.lathe("timber", [(0.0, -0.09), (0.07, -0.09), (0.085, -0.03), (0.085, 0.03), (0.07, 0.09), (0.0, 0.09)], 10, at=c, m=m)
    for k in range(10):
        a = math.tau * k / 10
        d = V((math.cos(a), 0, math.sin(a)))
        p_tm.rod("timber", c + d * 0.07, c + d * (r - 0.05), 0.018, n=5, r1=0.014)


def ash_cart():
    tm = P.Part(141)
    ir = P.Part(142)
    st = P.Part(143)
    bed = 0.72
    tm.plank("timber", G(0, bed, 0), (1.5, 0.9, 0.06), warp=0.004)
    for i in range(5):                                                                                       # bed boards' seams on top
        tm.box("timber", G(-0.6 + 0.3 * i, bed + 0.032, 0), (0.008, 0.88, 0.004))
    for s in (-1.0, 1.0):
        tm.plank("timber", G(0, bed + 0.16, s * 0.43), (1.5, 0.04, 0.28), warp=0.006)
        tm.plank("timber", G(s * 0.73, bed + 0.16, 0), (0.04, 0.82, 0.28), warp=0.004)
        tm.rod("timber", G(0.6, bed - 0.03, s * 0.36), G(1.42, bed + 0.02, s * 0.34), 0.03, n=6, r1=0.024)          # shafts
        tm.plank("timber", G(-0.68, bed - 0.38, s * 0.38), (0.07, 0.07, 0.72), warp=0.0)                              # legs
        for x in (-0.73, 0.73):                                                                                       # corner irons
            ir.box("iron", G(x, bed + 0.16, s * 0.43), (0.05, 0.05, 0.3))
    tm.rod("timber", G(1.4, bed + 0.02, -0.34), G(1.4, bed + 0.02, 0.34), 0.022)                                      # the cross-bar
    ir.rod("iron", G(0.25, 0.42, -0.6), G(0.25, 0.42, 0.6), 0.025, n=8)                                               # axle
    for s2 in (-1.0, 1.0):
        wheel(tm, ir, G(0.25, 0.42, s2 * 0.53), s2)
    for j in range(3):                                                                                                # ash bins
        bc = G(-0.45 + 0.42 * j, bed + 0.1, -0.12)
        tm.lathe("timber", [(0.15, 0.0), (0.17, 0.17), (0.155, 0.17), (0.135, 0.02), (0.0, 0.02)], 10, at=bc, cap0=True, cap1=False)
        ir.lathe("iron", [(0.164, 0.11), (0.168, 0.13)], 10, at=bc, cap0=False, cap1=False)
        st.blob("stone", bc + V((0, 0, 0.14)), (0.14, 0.13, 0.06), sub=2, rough=0.25, flat=0.8)                      # the ash heap
    for j2 in range(3):                                                                                               # oil jars
        jc = G(-0.4 + 0.2 * j2, bed + 0.04, 0.24)
        st.lathe("daub", [(0.06, 0.0), (0.09, 0.1), (0.085, 0.17), (0.04, 0.23), (0.035, 0.27), (0.04, 0.28), (0.0, 0.28)], 10, at=jc)
    for q in range(26):                                                                                               # a rope coil
        pass
    pts = []
    for q in range(40):
        a = q * 0.5
        pts.append((G(0.45 + math.cos(a) * 0.14, bed + 0.05 + q * 0.0025, 0.2 + math.sin(a) * 0.14), 0.018, 0.018))
    tm.tube("cloth", pts, 6)
    pole = G(-0.72, bed, 0.42)
    tm.rod("timber", pole, pole + V((0, 0, 1.5)), 0.025, n=6, r1=0.022)
    ir.box("iron", G(-0.6, bed + 1.5, 0.42), (0.25, 0.025, 0.025))
    lamp = G(-0.48, bed + 1.36, 0.42)
    for sx in (-1, 1):
        for sz in (-1, 1):
            ir.box("iron", lamp + V((sx * 0.055, sz * 0.055, 0)), (0.01, 0.01, 0.18))
    ir.box("iron", lamp + V((0, 0, -0.09)), (0.13, 0.13, 0.02))
    ir.box("iron", lamp + V((0, 0, 0.1)), (0.14, 0.14, 0.04))
    ir.tube("iron", [(lamp + V((0, 0, 0.12)), 0.006, 0.006), (lamp + V((0, 0, 0.14)), 0.006, 0.006)], 4)
    return [("AshCart", tm), ("AshCartIron", ir), ("AshCartLoad", st)]


def ladder():
    tm = P.Part(151)
    L = 3.0
    for s in (-1.0, 1.0):
        tm.tube("timber", [(G(s * 0.22, 0, z), 0.032, 0.026) for z in (0.0, L * 0.33, L * 0.66, L)], 6, lump=0.05)
    for r in range(8):
        z = (r + 0.6) / 8.4 * L
        tm.rod("timber", G(-0.25, 0, z), G(0.25, 0, z), 0.02, n=6)
    return [("Ladder", tm)]


def well_boards():
    tm = P.Part(161)
    ir = P.Part(162)
    st = P.Part(163)
    w = 1.0
    for i in range(5):
        z = -0.8 + 0.4 * i
        tm.plank("timber", G(0.02 * (i % 2), 0.72 + 0.03, z), (2.15, 0.3, 0.06), m=yaw(0.04 * (i - 2)), warp=0.012)
        for sx in (-0.6, 0.6):
            ir.box("iron", G(sx, 0.785, z), (0.02, 0.02, 0.012))                                               # nail heads
    for sx in (-0.6, 0.6):
        tm.plank("timber", G(sx, 0.77 + 0.03, 0), (0.1, 1.9, 0.05), warp=0.006)
    st.box("daub", G(0.2, 0.83, -0.2), (0.5, 0.06, 0.006), m=yaw(0.7))                                          # the chalked cross
    st.box("daub", G(0.2, 0.83, -0.2), (0.5, 0.06, 0.006), m=yaw(-0.7))
    return [("WellBoards", tm), ("WellNails", ir), ("WellChalk", st)]


def turf_stack():
    """s3 fix (1 Dec: the capping turf floated well clear of the stack, the bottom row stood 2.5 cm off the ground): each turf is
    its 0.1 m earth on a 0.04 m mat of grass, bedded 1 cm into what it lies on, two rows of three grass side down, the cap grass up."""
    dt = P.Part(171)
    th = P.Part(172)
    for i in range(6):
        a = 0.25 + 0.08 * (i % 2)
        z0 = -0.01 + 0.13 * (i // 3)                                   # the row's foot: on the ground, then on the row below
        c = G((i % 3) * 0.4 - 0.4 + 0.02 * (i // 3), 0, 0)
        m = yaw(a)
        th.stone("thatch", c + V((0, 0, z0 + 0.02)), (0.42, 0.3, 0.04), m=m, bevel=0.012, chip=0.015)        # the grass side, down
        dt.stone("daub", c + V((0, 0, z0 + 0.09)), (0.4, 0.28, 0.11), m=m, bevel=0.025, chip=0.015)
    m = yaw(0.29)
    dt.stone("daub", G(0, 0, 0) + V((0, 0, 0.25 + 0.045)), (1.14, 0.3, 0.09), m=m, bevel=0.025, chip=0.015)   # the cap, grass up
    th.stone("thatch", G(0, 0, 0) + V((0, 0, 0.25 + 0.1)), (1.2, 0.32, 0.04), m=m, bevel=0.012, chip=0.015)
    return [("Turf", dt), ("TurfGrass", th)]


def quarry_block():
    st = P.Part(181)
    tm = P.Part(182)
    st.stone("ashlar", G(0, 0.36, 0), (0.95, 0.62, 0.56), m=yaw(0.1), bevel=0.02, chip=0.015)
    for s2 in (-0.3, 0.3):
        tm.plank("timber", G(s2, 0.04, 0), (0.1, 0.9, 0.08), m=yaw(0.1), warp=0.004)
    for i in range(5):
        a = i * 1.4
        st.blob("stone", G(0.7 + math.cos(a) * 0.22, 0.03, 0.4 + math.sin(a) * 0.18), (0.09, 0.07, 0.04), m=yaw(a), sub=1, rough=0.3,
                flat=0.6)
    return [("QuarryBlock", st), ("QuarrySkids", tm)]


def moor_windbreak():
    st = P.Part(191)
    for i in range(7):
        a = -0.9 + 0.3 * i
        c = G(math.cos(a + math.pi) * 1.4, 0.0, math.sin(a + math.pi) * 1.4)
        hh = 0.44 - 0.04 * (i % 3)
        st.blob("stone", c + V((0, 0, hh * 0.45)), (0.24, 0.13, hh * 0.55), m=yaw(-(a + math.pi)), sub=2, rough=0.2, flat=0.3)
    return [("Windbreak", st)]


def bell_mould():
    dt = P.Part(201)
    ir = P.Part(202)
    # a bell-shaped clay shell lying on its side, cracked into six sherds with gaps between
    prof = [(0.38, 0.0), (0.36, 0.08), (0.27, 0.38), (0.2, 0.56), (0.12, 0.62)]
    for i in range(6):
        a0 = i * math.tau / 6 + 0.04
        a1 = (i + 1) * math.tau / 6 - 0.04
        bm = dt.bm("daub")
        n = 4
        outer = []
        inner = []
        for r, z in prof:
            ro = [bm.verts.new(V((math.cos(a0 + (a1 - a0) * k / n) * r, math.sin(a0 + (a1 - a0) * k / n) * r, z))) for k in range(n + 1)]
            ri = [bm.verts.new(V((math.cos(a0 + (a1 - a0) * k / n) * (r - 0.05), math.sin(a0 + (a1 - a0) * k / n) * (r - 0.05), z)))
                  for k in range(n + 1)]
            outer.append(ro)
            inner.append(ri)
        for A, B in zip(outer, outer[1:]):
            for k in range(n):
                bm.faces.new([A[k], A[k + 1], B[k + 1], B[k]])
        for A, B in zip(inner, inner[1:]):
            for k in range(n):
                bm.faces.new([A[k], B[k], B[k + 1], A[k + 1]])
        for j in range(len(prof) - 1):                                                                        # the crack faces
            bm.faces.new([outer[j][0], outer[j + 1][0], inner[j + 1][0], inner[j][0]])
            bm.faces.new([outer[j][n], inner[j][n], inner[j + 1][n], outer[j + 1][n]])
        for k in range(n):                                                                                    # the rims
            bm.faces.new([outer[0][k], inner[0][k], inner[0][k + 1], outer[0][k + 1]])
            bm.faces.new([outer[-1][k], outer[-1][k + 1], inner[-1][k + 1], inner[-1][k]])
    # lay it on its side: rotate the lot (done by moving the verts)
    m = yaw(0.3) @ roty(math.pi / 2 - 0.1)
    for v in dt.bm("daub").verts:
        v.co = m @ v.co + G(0, 0.36, 0)
    ir.stone("iron", G(0.6, 0.06, 0.6), (0.5, 0.16, 0.12), m=yaw(0.4), bevel=0.03, chip=0.012)
    return [("BellMould", dt), ("BronzePig", ir)]


def graft_trestle():
    tm = P.Part(211)
    ir = P.Part(212)
    cl = P.Part(213)
    tm.plank("timber", G(0, 0.72, 0), (1.3, 0.36, 0.05), warp=0.006)
    for s3 in (-0.5, 0.5):
        for k in (-1, 1):
            tm.rod("timber", G(s3, 0.0, -0.15 * k), G(s3, 0.7, 0.15 * k), 0.025, n=5)
    for i in range(5):
        tm.rod("timber", G(-0.3 + 0.03 * i, 0.765, -0.3 + 0.025 * i), G(-0.3 + 0.03 * i + 0.03, 0.765, 0.2 + 0.025 * i), 0.008, n=4)
    cl.tube("cloth", [(G(-0.24, 0.765, -0.05), 0.07, 0.03), (G(-0.24, 0.765, 0.02), 0.07, 0.03)], 6)
    ir.box("iron", G(0.35, 0.752, 0.0), (0.16, 0.025, 0.004), m=yaw(0.3))
    tm.rod("timber", G(0.27, 0.755, -0.03), G(0.2, 0.755, -0.06), 0.012, n=5)
    return [("Trestle", tm), ("TrestleKnife", ir), ("TrestleBast", cl)]


def fallen_headstone():
    st = P.Part(221)
    wx = P.Part(222)
    st.stone("stone", G(0, 0.1, 0), (0.62, 0.9, 0.2), m=yaw(0.2), bevel=0.03, chip=0.02, seg=2)
    for i in range(4):
        c = G(-0.18 + 0.12 * i, 0.2, -0.2 + 0.1 * (i % 2))
        hh = 0.12 - 0.02 * (i % 3)
        wx.lathe("wax", [(0.022, 0.0), (0.02, hh), (0.012, hh + 0.008), (0.0, hh + 0.008)], 7, at=c)
        wx.blob("wax", c + V((0.0, 0.0, 0.01)), (0.04, 0.035, 0.012), sub=1, rough=0.3)                       # the drip pool
    return [("Headstone", st), ("Candles", wx)]


def punt():
    tm = P.Part(231)
    bb = yaw(0.4)
    tm.plank("timber", G(0, 0.36, 0), (0.9, 2.6, 0.05), m=bb, warp=0.01)
    for s4 in (-1.0, 1.0):
        tm.plank("timber", G(0, 0.18, 0) + bb @ V((s4 * 0.44, 0, 0)), (0.05, 2.5, 0.34), m=bb, warp=0.008)
    tm.plank("timber", G(0, 0.18, 0) + bb @ V((0, -1.28, 0)), (0.84, 0.05, 0.34), m=bb, warp=0.0)
    tm.plank("timber", G(0, 0.18, 0) + bb @ V((0, 1.22, 0)), (0.84, 0.05, 0.3), m=bb @ rotx(0.5), warp=0.0)       # the raked bow
    for i in range(3):                                                                                                # ribs
        tm.box("timber", G(0, 0.31, 0) + bb @ V((0, -0.8 + 0.8 * i, 0)), (0.86, 0.05, 0.05), m=bb)
    return [("Punt", tm)]


def mooring_post():
    tm = P.Part(241)
    cl = P.Part(242)
    m = rotx(0.0) @ roty(0.12)
    tm.tube("timber", [(m @ G(0, -0.3, 0), 0.07, 0.065), (m @ G(0, 0.5, 0), 0.068, 0.064), (m @ G(0, 1.08, 0), 0.06, 0.056),
                       (m @ G(0, 1.1, 0), 0.03, 0.03)], 8, lump=0.06)
    cl.tube("cloth", [(m @ G(0, 0.8, 0), 0.085, 0.085), (m @ G(0, 0.86, 0), 0.085, 0.085)], 8)
    cl.tube("cloth", [(m @ G(0.07, 0.83, 0), 0.015, 0.015), (G(0.35, 0.3, 0.5), 0.015, 0.015), (G(0.5, 0.02, 1.0), 0.015, 0.015)], 5)
    return [("MooringPost", tm), ("MooringRope", cl)]


def downs_camp():
    tm = P.Part(251)
    cl = P.Part(252)
    db = yaw(0.3)
    hm = db @ rotx(-0.18)
    for i in range(5):                                                                                                 # the hurdle: hazel woven on
        tm.rod("timber", G(0, 0.12 + 0.18 * i, 0) + hm @ V((-0.8, 0, 0)), G(0, 0.12 + 0.18 * i, 0) + hm @ V((0.8, 0, 0)), 0.018, n=5,
               lump=0.08)
    for k in range(7):
        x = -0.75 + 0.25 * k
        tm.rod("timber", G(0, 0.08, 0) + hm @ V((x, 0, 0)), G(0, 1.02, 0) + hm @ V((x, 0, 0)), 0.02, n=5)
    for s6 in (-0.7, 0.7):
        tm.rod("timber", G(0, -0.15, 0) + db @ V((s6, -0.2, 0)), G(0, 0.82, 0) + db @ V((s6, -0.2, 0)), 0.03, n=6)
    cl.blob("cloth", G(0, 0.15, 0) + db @ V((1.3, -0.7, 0)), (0.26, 0.18, 0.16), m=db, sub=2, rough=0.12, flat=0.6)
    cl.tube("cloth", [(G(0, 0.29, 0) + db @ V((1.3, -0.7, 0)), 0.07, 0.07), (G(0, 0.34, 0) + db @ V((1.3, -0.7, 0)), 0.05, 0.05)], 6)
    pts = []
    for q in range(36):
        a = q * 0.55
        pts.append((G(0, 0.02 + q * 0.0022, 0) + db @ V((-1.2 + math.cos(a) * 0.18, -0.9 + math.sin(a) * 0.18, 0)), 0.018, 0.018))
    cl.tube("cloth", pts, 6)
    return [("Hurdle", tm), ("DownsKit", cl)]


REG = {"firepit": ("props/camp_firepit.glb", firepit), "seat": ("props/log_seat.glb", log_seat),
       "leanto": ("props/lean_to_frame.glb", lean_to), "stake": ("props/stake_lantern.glb", lambda: stake_lantern(1.5)),
       "stake_s": ("props/stake_lantern_s.glb", lambda: stake_lantern(1.2)), "cart": ("props/ash_cart.glb", ash_cart),
       "ladder": ("props/ladder.glb", ladder), "boards": ("props/well_boards.glb", well_boards),
       "turf": ("props/turf_stack.glb", turf_stack), "quarry": ("props/quarry_block.glb", quarry_block),
       "windbreak": ("props/moor_windbreak.glb", moor_windbreak), "mould": ("props/bell_mould.glb", bell_mould),
       "trestle": ("props/graft_trestle.glb", graft_trestle), "headstone": ("props/fallen_headstone.glb", fallen_headstone),
       "punt": ("props/punt.glb", punt), "mooring": ("props/mooring_post.glb", mooring_post), "downs": ("props/downs_camp.glb", downs_camp)}


def main():
    out = {}
    sc = P.scene("VillageProps")
    for k, (rel, fn) in REG.items():
        if ONLY and k not in ONLY:
            continue
        out[k] = P.export(rel, dict(fn()), sc=sc)
    return out


result = main()
