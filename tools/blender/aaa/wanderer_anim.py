"""The wanderer's clips (archetype "wanderer" of the shared library, tools/blender/aaa_anim.py), keyed in-house on
UmbralHumanoid with the prop bones (anim_lib.add_prop_bones): the staff in the right fist, the lantern hanging from the
left. The runtime that plays them is core/player/wanderer_clips.gd (its contract: core/player/wanderer_clip_spec.gd), the
design docs/world_aaa/animation_plan.md, the clip table and the review numbers docs/world_aaa/wanderer_clips.md.

Rules the runtime relies on:
  * in place: the Player moves and turns the body; the clips pose it (the Hips carry no travel);
  * every locomotion loop puts the LEFT foot down at phase 0 and the right at 0.5, its stance foot travelling back at exactly
    stride / cycle (the runtime advances the phase by ground covered / stride), so the loops blend by one shared phase;
  * the casts are authored at the rig's gameplay lengths (CharacterRig.CAST_LEN) with the blow on the gameplay frame;
  * every one-shot ends on the base pose (the idle's first frame) or the cycle it hands to (`phase_out`).

The arms are IK (anim_lib "arms.ik"): each grip is placed in the upper chest's frame from its shoulder, the staff is aimed
in the root's frame and the right fist closes on it; the legs are IK from the ankle offsets. So a pose here reads as where
the hands, the staff and the feet are.
"""
import math

from mathutils import Vector

from . import anim_lib as L
from . import skeleton

P = L.pose
add = L.add
sc = L.scale
c = math.cos
s = math.sin
PI2 = 2.0 * math.pi
FPS = L.FPS
ARM1, ARM2, GRIP = 0.29, 0.26, 0.045        # upper arm, forearm, wrist to grip (the 1.8 m rig)


def frames(sec):
    """A duration rounded to whole frames (a loop closes exactly; a cycle's speed is exact)."""
    return round(sec * FPS) / float(FPS)


def sm(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def env(t, a0, a1, r0, r1):
    """0 before a0, smooth up to 1 by a1, held, smooth down to 0 from r0 to r1."""
    return sm((t - a0) / max(a1 - a0, 1e-6)) * (1.0 - sm((t - r0) / max(r1 - r0, 1e-6)))


def delta(a, b):
    """b - a, channel by channel."""
    return add(b, sc(a, -1.0))


def mix(a, b, k):
    return add(a, sc(delta(a, b), k))


ABS = ("armL.", "armR.", "handL.", "handR.", "staffA.", "grab.", "wristL.", "wristR.", "lant.")


def put(base, *parts):
    """A pose from a base and parts: the IK's targets (hands, staff, grab, wrists) in a part replace the base's, every other
    channel adds (offsets on the body and the feet)."""
    out = dict(base)
    for p in parts:
        for k, v in p.items():
            if k.startswith(ABS):
                out[k] = v
            else:
                out[k] = out.get(k, 0.0) + v
    return out


def arm(side, swing, flex, out=0.0, rise=0.0):
    """A grip target from swing angles: the upper arm `swing` degrees forward of hanging, the elbow `flex` degrees more,
    `out` metres out from the body and `rise` metres up (the IK's arm.o/.f/.u channels)."""
    a, b = math.radians(swing), math.radians(swing + flex)
    f = ARM1 * s(a) + (ARM2 + GRIP) * s(b)
    u = -ARM1 * c(a) - (ARM2 + GRIP) * c(b)
    k = "armL" if side == "L" else "armR"
    return {k + ".o": out, k + ".f": f, k + ".u": u + rise}


def staff(p, y=0.0):
    return {"staffA.p": float(p), "staffA.y": float(y)}


# ---------------------------------------------------------------------------------------------------------------------
# the body at rest: a traveller under a hood, upright and easy, the staff carried upright in the right fist at the belt,
# the lantern hanging from the left a hand's breadth off the thigh
# ---------------------------------------------------------------------------------------------------------------------
BASE = add(P(hips=(0.0, 0.0, -0.018), Hips=(2, 0, 0), Spine=(1, 0, 0), Chest=(2, 0, 0), UpperChest=(1, 0, 0),
             Neck=(5, 0, 0), Head=(-4, 0, 0),
             LeftShoulder=(1, -2, 0), RightShoulder=(2, -1, 0),
             handL=0.85, handR=1.0,
             footL=(0.025, 0.0, 0.0, 0.0, 4.0, 0.0, 0.0), footR=(0.025, -0.02, 0.0, 0.0, -5.0, 0.0, 0.0)),
           arm("L", 7, 16, 0.1), arm("R", 10, 60, 0.05), staff(7, -3),
           {"wristL.p": 4.0, "footL.ty": 1.0, "footR.ty": 1.0, "arms.ik": 1.0})


# ---------------------------------------------------------------------------------------------------------------------
# locomotion: one generator for every cycle and direction
# ---------------------------------------------------------------------------------------------------------------------
# T cycle (s), L stride (m per cycle), duty (share of the cycle a foot is down), ctr (the stance's centre ahead of the hip),
# lift (swing height), drop (pelvis under standing: soft knees), bounce (its rise and fall), sway (pelvis over the stance
# foot), roll (pelvis list: the swing side's hip drops as the stance leg takes the weight), pt (pelvis twist), sh (the
# shoulders' twist in the world, against the pelvis), lean (torso pitch), pk (the chest's dip at each footfall), heel / toe
# (heel-strike and toe-off foot pitch), turn (the hips' yaw toward a sideways travel); arms: aL (the lantern arm's swing),
# fL / kL (its elbow and the elbow's follow-through), r0 / aR / fR / kR (the staff arm's carry, swing, elbow,
# follow-through), sp / sa (the staff's tilt forward and its rock with the arm).
# Round 7 (Luke, 25 Nov: "extremely stiff"): the pelvis turns, lists and shifts over the planted foot and drops into each
# footfall on soft knees, the shoulders counter-turn in the world with a lag up the spine, the trunk rights the pelvis' list
# in a soft C, the head is steadied against the trunk a beat late (not locked to it), both arms swing from the shoulder
# with the elbows following through and the shoulder girdle riding with them, the staff rocks with its arm, the lean grows
# with speed. The walk is a longer, slower stride (1.45 m in 0.97 s: a traveller's pace, not a shuffle).
GAIT = {
    "walk": dict(T=frames(0.967), L=1.45, duty=0.6, ctr=-0.03, lift=0.09, drop=0.03, bounce=0.026, sway=0.034,
                 roll=5.5, pt=9.0, sh=5.5, lean=3.0, pk=1.4, heel=18.0, toe=28.0, run=False, turn=45.0,
                 aL=21.0, fL=18.0, kL=18.0, r0=9.0, aR=12.0, fR=58.0, kR=8.0, sp=8.0, sa=7.0),
    "jog": dict(T=frames(0.733), L=2.2, duty=0.33, ctr=-0.05, lift=0.15, drop=0.045, bounce=0.045, sway=0.024,
                roll=4.5, pt=11.0, sh=8.0, lean=8.0, pk=2.2, heel=9.0, toe=32.0, run=True, turn=52.0, m0=0.2, m1=0.85,
                aL=32.0, fL=64.0, kL=24.0, r0=3.0, aR=16.0, fR=70.0, kR=10.0, sp=16.0, sa=8.0),
    "run": dict(T=frames(0.667), L=3.0, duty=0.28, ctr=-0.05, lift=0.2, drop=0.055, bounce=0.056, sway=0.02, roll=4.0,
                pt=13.0, sh=10.0, lean=12.0, pk=3.0, heel=7.0, toe=40.0, run=True, turn=58.0, m0=0.15, m1=0.8,
                aL=42.0, fL=76.0, kL=26.0, r0=-3.0, aR=20.0, fR=74.0, kR=10.0, sp=24.0, sa=10.0),
    "sprint": dict(T=frames(0.533), L=4.0, duty=0.21, ctr=-0.03, lift=0.26, drop=0.06, bounce=0.062, sway=0.014,
                   roll=3.5, pt=14.0, sh=12.0, lean=16.0, pk=3.5, heel=5.0, toe=40.0, run=True, turn=64.0, m0=0.1,
                   m1=0.75, aL=56.0, fL=86.0, kL=26.0, r0=-8.0, aR=24.0, fR=76.0, kR=12.0, sp=32.0, sa=12.0),
}
# the overlap up the body, as a share of the cycle each part trails the pelvis: the spine's twist segment by segment, the
# arms after the legs, the elbows after their upper arms, the staff after its fist
LAG = {"spine": 0.025, "chest": 0.05, "uchest": 0.075, "arm": 0.05, "elbow": 0.11, "staff": 0.1}
DIRS = {"": (0.0, 1.0), "_b": (0.0, -1.0), "_l": (1.0, 0.0), "_r": (-1.0, 0.0)}      # (to the left, forward) of travel


def foot_cycle(ph, G, back):
    """(along, up, pitch) of one ankle at phase `ph` (0 = its touchdown): `along` in metres along the travel (+ ahead of
    the neutral), the stance travelling back at exactly the ground speed, the swing a Hermite arc that leaves and meets
    the ground at that speed. A forward foot strikes with the heel and leaves off the toe; backing, the reverse."""
    D, Lg = G["duty"], G["L"]
    a = Lg * D * 0.5
    ctr = G["ctr"] if not back else -G["ctr"] * 0.5
    toe, heel = G["toe"], G["heel"]
    if ph < D:
        u = ph / D
        along = a - 2.0 * a * u + ctr
        pitch = 0.0
        if not back:
            if u < 0.16:                                        # heel strike, the foot slapping down onto the sole
                k = (1.0 - u / 0.16)
                pitch = heel * k * k * (3.0 - 2.0 * k)
            elif u > 0.55:                                      # the heel rising, the foot rolling over the ball
                k = (u - 0.55) / 0.45
                pitch = -toe * k ** 1.6
        else:
            if u < 0.18:                                        # down on the ball first, the heel settling
                k = (1.0 - u / 0.18)
                pitch = -heel * 1.4 * k * k * (3.0 - 2.0 * k)
            elif u > 0.62:                                      # off the heel, the toes lifting last
                k = (u - 0.62) / 0.38
                pitch = toe * 0.3 * k ** 1.6
        return along, 0.0, pitch
    u = (ph - D) / (1.0 - D)
    m = -Lg * (1.0 - D)                                          # the ground speed, in the swing's own time
    h00, h10, h01, h11 = 2 * u ** 3 - 3 * u * u + 1, u ** 3 - 2 * u * u + u, -2 * u ** 3 + 3 * u * u, u ** 3 - u * u
    # it leaves still drifting back (a running heel kicks up behind rather than out) and reaches out to sweep back and
    # meet the ground near the ground's speed
    along = h00 * (-a) + h10 * m * G.get("m0", 1.0) + h01 * a + h11 * m * G.get("m1", 1.0) + ctr
    if G["run"]:
        up = G["lift"] * s(math.pi * u ** 0.62) ** 0.9            # the heel up quickly, the knee driving through high
    else:
        up = G["lift"] * s(math.pi * u ** 0.85) ** 1.2
    if not back:
        pitch = -toe * (max(0.0, 1.0 - u / 0.4) ** 1.5) + heel * sm((u - 0.5) / 0.5)
    else:
        pitch = toe * 0.3 * max(0.0, 1.0 - u / 0.35) ** 1.5 - heel * 1.4 * sm((u - 0.5) / 0.5)
    return along, up, pitch


def heel_pivot(pitch):
    """Ankle (along the foot, up) shifts so a pitched foot rolls about its heel (toes up) or its ball (toes down)."""
    r = math.radians(pitch)
    if pitch > 0.0:                                              # the heel: 0.05 m behind the ankle, 0.08 under it
        hx, hz = -0.05, -0.08
    else:                                                        # the ball: 0.14 m ahead of the ankle, 0.06 under it
        hx, hz = 0.14, -0.06
    ca, sa = c(r), s(r)
    return hx - (hx * ca - hz * sa), hz - (hx * sa + hz * ca)


def gait_post(G, dv):
    """The procedural channels of a cycle travelling along `dv` (to the left, forward) of the body."""
    D, T = G["duty"], G["T"]
    run = G["run"]
    back = dv[1] < -0.5
    lat = dv[0]
    turn = G["turn"] * lat                       # hips yawed toward a sideways travel (+ left), the chest back to the front
    tr = math.radians(turn)
    wid = 0.1 + 0.035 * abs(lat)                 # sideways the feet go a little wider: the knees pass clear
    bph = D * 0.5 + (0.25 if run else 0.0)
    bk = -1.0 if back else 1.0

    def post(t, f):
        ph = (t / T) % 1.0
        def cy(lag):
            return c(PI2 * (ph - lag))
        c1 = cy(0.0)
        wph = D * (0.5 if run else 0.22)                   # the weight over the left foot: early in a walk's stance
        cs = cy(wph)
        if run:
            # lowest at mid-stance (the knee taking the landing), up through the push into the flight
            bounce = G["bounce"] * 0.5 * (1.0 - c(2 * PI2 * (ph - D * 0.5)))
        else:
            # the inverted pendulum: lowest just after each heel strike (the knee giving), highest at mid-stance; the drop
            # into the loading quicker than the rise (a skewed wave)
            w = 2 * PI2 * (ph - bph)
            bounce = -G["bounce"] * 0.5 * (1.0 - c(w + 0.35 * s(w)))
        g = f.get
        f["hips.u"] = g("hips.u", 0.0) - G["drop"] + bounce
        f["hips.x"] = g("hips.x", 0.0) + G["sway"] * cy(D * 0.45)      # the body over the foot by its mid-stance
        f["Hips.t"] = g("Hips.t", 0.0) - G["pt"] * c1 * bk + turn
        f["Hips.l"] = g("Hips.l", 0.0) + G["roll"] * cs
        twist = -turn                            # spine, chest, upper chest and neck bring the shoulders back square
        # the shoulders turn against the pelvis, each segment up the spine a little later than the one below (overlap):
        # the chain undoes the pelvis' turn and carries the shoulders `sh` past square
        chain = G["pt"] + G["sh"]
        f["Spine.t"] = g("Spine.t", 0.0) + chain * 0.3 * cy(LAG["spine"]) * bk + twist * 0.3
        f["Chest.t"] = g("Chest.t", 0.0) + chain * 0.4 * cy(LAG["chest"]) * bk + twist * 0.35
        f["UpperChest.t"] = g("UpperChest.t", 0.0) + chain * 0.3 * cy(LAG["uchest"]) * bk + twist * 0.25
        # the trunk rights the pelvis' list in a soft C, a beat late
        csl = cy(wph + LAG["chest"])
        f["Spine.l"] = g("Spine.l", 0.0) - 0.45 * G["roll"] * csl
        f["Chest.l"] = g("Chest.l", 0.0) - 0.5 * G["roll"] * csl
        # the head steadied: it takes back most of the shoulders' turn, later still (carried, then caught)
        hy = -G["sh"] * cy(LAG["uchest"] + 0.06) * bk
        f["Neck.t"] = g("Neck.t", 0.0) + twist * 0.1 + 0.3 * hy
        f["Head.t"] = g("Head.t", 0.0) + 0.5 * hy
        f["Head.l"] = g("Head.l", 0.0) - 0.1 * G["roll"] * cy(wph + 0.12)
        lean = G["lean"] * (-0.4 if back else 1.0) * (1.0 - 0.3 * abs(lat))
        # each footfall: the chest dips forward a little as the weight lands and comes back up; the head counters it late
        kick = G["pk"] * s(2 * PI2 * (ph - (0.03 if not run else D * 0.25)))
        f["Spine.p"] = g("Spine.p", 0.0) + lean * 0.35 + 0.3 * kick
        f["Chest.p"] = g("Chest.p", 0.0) + lean * 0.4 + 0.5 * kick
        f["UpperChest.p"] = g("UpperChest.p", 0.0) + lean * 0.25 + 0.2 * kick
        f["Head.p"] = g("Head.p", 0.0) - lean * 0.5 - 0.75 * G["pk"] * s(2 * PI2 * (ph - 0.09))
        f["hips.f"] = g("hips.f", 0.0) + 0.012 * lean
        f["Hips.p"] = g("Hips.p", 0.0) + lean * 0.3                    # the lean from the hips too, not the spine alone
        # arms: each swings from the shoulder against its leg (the lantern arm back when the left foot strikes), a beat
        # behind the legs; the elbow follows through after its upper arm (still bending as the arm turns back), the shoulder
        # girdle rides with the swing; the staff rocks in the fist after its hand (the top forward as the fist comes forward)
        ac = -cy(LAG["arm"]) * bk
        ae = -cy(LAG["elbow"]) * bk
        f.update(arm("L", 6.0 + G["aL"] * ac, G["fL"] + G["kL"] * (0.5 + 0.5 * ae), 0.1 + (0.03 if run else 0.0)))
        # the staff arm swings forward fully and back only part way (the staff's weight in the fist; a fist taken far
        # behind the hip turned the solved upper arm over on itself)
        rs = -G["aR"] * ac * (0.725 - 0.275 * ac)          # +aR forward, -0.45 aR back, smooth through the middle
        f.update(arm("R", G["r0"] + rs, G["fR"] + G["kR"] * (0.5 - 0.5 * ae), 0.06 + 0.012 * ae))
        f.update(staff(G["sp"] - G["sa"] * cy(LAG["staff"]) * bk, -3.0))
        f["LeftShoulder.p"] = g("LeftShoulder.p", 0.0) + 0.16 * G["aL"] * ac
        f["RightShoulder.p"] = g("RightShoulder.p", 0.0) - 0.16 * G["aR"] * ac
        # feet: each runs along the travel from a neutral under the (yawed) hips; a pitched foot rolls about its heel or
        # ball, so the contact point, not the ankle, is what holds still on the ground
        yaw = turn * 0.9
        for left in (True, False):
            sd = "L" if left else "R"
            sx = 1.0 if left else -1.0
            key = "foot" + sd
            along, up, pc = foot_cycle((ph if left else ph + 0.5) % 1.0, G, back)
            fy = math.radians(yaw + g(key + ".y", 0.0))
            dx, dz = heel_pivot(pc)
            X = sx * wid * c(tr) + dv[0] * along + s(fy) * dx     # left of the root
            F = -sx * wid * s(tr) + dv[1] * along + c(fy) * dx    # ahead of the root
            f[key + ".o"] = g(key + ".o", 0.0) + sx * X - 0.1
            f[key + ".f"] = g(key + ".f", 0.0) + F
            f[key + ".u"] = g(key + ".u", 0.0) + up + dz
            f[key + ".p"] = g(key + ".p", 0.0) + pc
            f[key + ".y"] = g(key + ".y", 0.0) + yaw
            f[key + ".ky"] = 1.0
    return post


# the legs' reach: the pelvis sinks where a stride would otherwise stretch a leg straight (a clamp would snap the knee)
_J = skeleton._joints(dict(skeleton.PROP_DEFAULTS))
_HIP0 = _J["Hips"][0]
_LEG = {sx: (_J[sd + "UpperLeg"][0] - _HIP0, _J[sd + "LowerLeg"][1]) for sd, sx in (("Left", 1.0), ("Right", -1.0))}
LEG_LEN = (_J["LeftUpperLeg"][1] - _J["LeftUpperLeg"][0]).length + (_J["LeftLowerLeg"][1] - _J["LeftLowerLeg"][0]).length


def hip_room(f, limit=0.99):
    """How far the pelvis must sink (m) so both ankles are within `limit` of the leg's length."""
    g = f.get
    th = Vector((g("hips.x", 0.0), -g("hips.f", 0.0), g("hips.u", 0.0)))
    R = L.rz(g("Hips.t", 0.0)) @ L.ry(g("Hips.l", 0.0)) @ L.rx(g("Hips.p", 0.0))
    need = 0.0
    lim = LEG_LEN * limit
    for sx, k in ((1.0, "L"), (-1.0, "R")):
        off, ank = _LEG[sx]
        hj = _HIP0 + th + R @ off
        tg = ank + Vector((sx * g("foot%s.o" % k, 0.0), -g("foot%s.f" % k, 0.0), g("foot%s.u" % k, 0.0)))
        d = tg - hj
        hz = math.hypot(d.x, d.y)
        if hz >= lim:
            need = max(need, hj.z - tg.z)
            continue
        need = max(need, hj.z - (tg.z + math.sqrt(lim * lim - hz * hz)))
    return need


def fit_pelvis(post, base, T, n=120):
    """A post that also sinks the pelvis wherever the legs need it, by a smooth periodic curve (dilated, then blurred)."""
    need = []
    for i in range(n):
        f = dict(base)
        post(i / n * T, f)
        need.append(max(hip_room(f), 0.0))
    # a smooth periodic curve over the need: its first harmonics (two a stride, one per foot, and their overtones),
    # lifted until no sample of the need sticks out above it, so it is smooth by construction
    w = 6
    dil = [max(need[(i + j) % n] for j in range(-w, w + 1)) for i in range(n)]
    lo = [0.0] * n
    for h in range(0, 3):
        a = sum(dil[i] * c(PI2 * h * i / n) for i in range(n)) * (1.0 if h == 0 else 2.0) / n
        b = sum(dil[i] * s(PI2 * h * i / n) for i in range(n)) * 2.0 / n
        for i in range(n):
            lo[i] += a * c(PI2 * h * i / n) + b * s(PI2 * h * i / n)
    lift = max(need[i] - lo[i] for i in range(n))
    adj = [max(lo[i] + max(lift, 0.0), 0.0) for i in range(n)]

    def post2(t, f):
        post(t, f)
        x = (t / T) % 1.0 * n
        i0 = int(x) % n
        u = x - int(x)
        f["hips.u"] = f.get("hips.u", 0.0) - (adj[i0] * (1 - u) + adj[(i0 + 1) % n] * u)
    return post2, max(need)


def fit_clip(clip):
    """Any clip's pelvis sunk where its legs would otherwise be stretched straight (a clamp snaps a knee): the need per
    frame, dilated and blurred (periodic for a loop), taken off the Hips' height."""
    if getattr(clip, "sink", None) is not None or clip.meta.get("nofit"):
        return clip
    n = clip.nframes + 1
    T = clip.length
    need = []
    for i in range(n):
        t = i / FPS
        f = clip.sample(t if not (clip.loop and i == n - 1) else 0.0)
        if clip.post:
            clip.post(t if not (clip.loop and i == n - 1) else 0.0, f)
        need.append(max(hip_room(f), 0.0))
    clip.sink = max(need)
    if clip.sink < 1e-4:
        return clip
    w, sig, rad = 3, 1.4, 4

    def at(i):
        return need[i % (n - 1)] if clip.loop else need[min(max(i, 0), n - 1)]
    dil = [max(at(i + j) for j in range(-w, w + 1)) for i in range(n)]

    def dat(i):
        return dil[i % (n - 1)] if clip.loop else dil[min(max(i, 0), n - 1)]
    ker = [math.exp(-0.5 * (j / sig) ** 2) for j in range(-rad, rad + 1)]
    ks = sum(ker)
    adj = [min(max(sum(dat(i + j) * ker[j + rad] for j in range(-rad, rad + 1)) / ks, need[i]), 0.12) for i in range(n)]
    post0 = clip.post

    def post(t, f):
        if post0:
            post0(t, f)
        x = min(max(t * FPS, 0.0), n - 1.0)
        i0 = int(x)
        i1 = min(i0 + 1, n - 1)
        u = x - i0
        f["hips.u"] = f.get("hips.u", 0.0) - (adj[i0] * (1.0 - u) + adj[i1] * u)
    clip.post = post
    del T
    return clip


def loco(name, kind, suffix):
    G = dict(GAIT[kind])
    dv = DIRS[suffix]
    if suffix == "_b":                                 # backing: shorter, quicker steps, the same ground speed
        G["L"] *= 0.72
        G["T"] = frames(G["T"] * 0.72)
        G["lift"] *= 0.75
        G["duty"] = min(G["duty"] + 0.06, 0.66)
    elif suffix in ("_l", "_r"):
        G["L"] *= 0.88
        G["T"] = frames(G["T"] * 0.88)
    post, sink = fit_pelvis(gait_post(G, dv), BASE, G["T"])
    lag = {"Head": 5.0, "Neck": 6.0, "armL": 5.5, "armR": 6.0, "staffA": 4.5}
    meta = {"loop": True, "stride": round(G["L"], 4), "cycle": G["T"], "speed": round(G["L"] / G["T"], 4),
            "duty": round(G["duty"], 4), "travel": (dv[0], -dv[1])}
    clip = L.Clip(name, G["T"], [(0.0, BASE)], loop=True, post=post, lag=lag, meta=meta)
    clip.sink = sink
    return clip


# ---------------------------------------------------------------------------------------------------------------------
# standing
# ---------------------------------------------------------------------------------------------------------------------
def idle_clip():
    """Six seconds: two slow breaths, the weight rocking onto the right leg and back onto the left, a glance off and back,
    the staff resettled in the fist; the first frame is BASE (every one-shot ends there)."""
    b = BASE

    def br(k, shift, glance, extra=None):
        # round 7: a real contrapposto (the hips out over the loaded leg, the free hip dropped so its knee eases, the
        # trunk and shoulders tilting back against it, the head righting last), a fuller breath in the chest
        d = P(UpperChest=(-2.6 * k, shift * 45.0, 0), Chest=(-1.4 * k, -shift * 20.0, 0), Spine=(-0.5 * k, -shift * 75.0, 0),
              LeftShoulder=(0, 2.0 * k, 0), RightShoulder=(0, 1.7 * k, 0), Head=(0.9 * k, shift * 40.0, glance),
              Neck=(0, 0, glance * 0.25), hips=(shift, 0, -0.008 * abs(shift) / 0.025), Hips=(0, -shift * 95.0, 0))
        d["armL.u"] = 0.006 * k
        d["armR.u"] = 0.008 * k
        return add(b, d, extra or {})

    regrip = {"armR.f": 0.015, "armR.u": 0.012, "staffA.p": 3.0, "staffA.y": 2.0}
    keys = [(0.0, br(0.0, 0.0, 0.0)),
            (1.4, br(1.0, -0.034, 4.0)),
            (2.3, br(0.4, -0.03, 9.0)),
            (3.1, br(-0.15, -0.006, 6.0, regrip)),
            (4.4, br(1.0, 0.03, -3.0)),
            (5.2, br(0.35, 0.024, -1.0)),
            ]
    lag = {"Head": 2.8, "Neck": 3.2, "armL": 3.0, "armR": 3.4, "staffA": 3.0}
    return L.Clip("idle", 6.0, keys, loop=True, lag=lag, meta={"loop": True})


# ---------------------------------------------------------------------------------------------------------------------
# feet in the world: starts, stops, pivots and turns are planned as footsteps on the ground while the root moves and turns
# the way the Player moves it (player.gd accel / decel, the facing's exponential turn), then read back in the root's frame,
# so a planted foot holds still on the ground however the body travels
# ---------------------------------------------------------------------------------------------------------------------
ANK = {"L": (0.1, -0.02), "R": (-0.1, -0.02)}           # the ankles' rest places (left, forward) from the root


def rot2(x, f, yaw):
    """A (left, forward) vector turned `yaw` degrees to the left."""
    a = math.radians(yaw)
    return x * c(a) + f * s(a), -x * s(a) + f * c(a)


def mj(u):
    """Minimum jerk 0..1: a foot leaves and arrives at rest."""
    u = min(max(u, 0.0), 1.0)
    return u * u * u * (10.0 - 15.0 * u + 6.0 * u * u)


def foot_abs(f, k):
    """A pose's foot as (left, forward, up, pitch, yaw) from the root, the ankle's absolute place."""
    sx = 1.0 if k == "L" else -1.0
    g = f.get
    return [sx * (g("foot%s.o" % k, 0.0) + 0.1), ANK[k][1] + g("foot%s.f" % k, 0.0), g("foot%s.u" % k, 0.0),
            g("foot%s.p" % k, 0.0), g("foot%s.y" % k, 0.0)]


def set_foot(f, k, X, F, U, pitch, yaw):
    sx = 1.0 if k == "L" else -1.0
    f["foot%s.o" % k] = sx * X - 0.1
    f["foot%s.f" % k] = F - ANK[k][1]
    f["foot%s.u" % k] = U
    f["foot%s.p" % k] = pitch
    f["foot%s.y" % k] = yaw
    f["foot%s.ky" % k] = 1.0


class Feet:
    """Footsteps on the ground. `traj(t)` -> (left, forward, yaw) of the root in the world (it starts at the origin facing
    forward). Each foot has plants [(t0, t1, X, F, yaw, kind)] in the world: kind "flat", or "pivot" (spinning on the ball
    with the body, the heel up a little); between two plants it swings (minimum jerk, an arc, rolling off the toe and
    striking with the heel by the length of the step). A first plant may carry a height (a foot still in the air)."""

    def __init__(self, traj, plants, lift=0.1, toe=24.0, heel=10.0):
        self.traj = traj
        self.plants = plants
        self.lift = lift
        self.toe = toe
        self.heel = heel

    def world(self, k, t):
        """(X, F, U, pitch, yaw) of the foot in the world at t."""
        ps = self.plants[k]
        for i, p in enumerate(ps):
            t0, t1 = p[0], p[1]
            if t0 <= t <= t1:
                return self._planted(k, i, t)
            nxt = ps[i + 1] if i + 1 < len(ps) else None
            if nxt is not None and t1 < t < nxt[0]:
                return self._swing(k, i, t)
        return self._planted(k, len(ps) - 1, t)

    def _place(self, k, i, t):
        p = self.plants[k][i]
        X, F, yaw = p[2], p[3], p[4]
        U = p[6] if len(p) > 6 else 0.0
        if p[5] == "pivot":                                    # the ball holds, the foot turns with the body
            rx_, rf, ry = self.traj(max(min(t, p[1]), p[0]))
            r0 = self.traj(p[0])[2]
            yaw = p[4] + (ry - r0)
            bx, bf = rot2(0.0, 0.14, p[4])                      # the ball, from where the plant began
            ax, af = rot2(0.0, 0.14, yaw)
            X, F = X + bx - ax, F + bf - af
        return X, F, U, yaw

    def _planted(self, k, i, t):
        p = self.plants[k][i]
        X, F, U, yaw = self._place(k, i, t)
        pitch = 0.0
        ps = self.plants[k]
        if i > 0 and t - p[0] < 0.09:                          # the heel strike rolls down onto the sole
            u = (t - p[0]) / 0.09
            pitch = self._step_heel(k, i) * (1.0 - mj(u))
        if i + 1 < len(ps) and p[1] - t < 0.1:                 # the heel rising before the lift
            u = 1.0 - (p[1] - t) / 0.1
            pitch -= self._step_toe(k, i) * mj(u)
        if p[5] == "pivot":
            pitch -= 8.0 * mj(min((t - p[0]) / 0.08, 1.0))
        return X, F, U, pitch, yaw

    def _len(self, k, i):
        a, b = self.plants[k][i], self.plants[k][i + 1]
        return math.hypot(b[2] - a[2], b[3] - a[3])

    def _step_toe(self, k, i):
        return min(self.toe, 70.0 * self._len(k, i))

    def _step_heel(self, k, i):
        return min(self.heel, 30.0 * self._len(k, i - 1))

    def _swing(self, k, i, t):
        a = self.plants[k][i]
        b = self.plants[k][i + 1]
        u = (t - a[1]) / max(b[0] - a[1], 1e-6)
        X0, F0, U0, y0 = self._place(k, i, a[1])
        X1, F1, U1, y1 = self._place(k, i + 1, b[0])
        m = mj(u)
        dist = math.hypot(X1 - X0, F1 - F0)
        h = self.lift * min(1.0, 0.35 + dist * 1.2)
        up = U0 + (U1 - U0) * m + h * s(math.pi * u) ** 1.1
        pitch = -self._step_toe(k, i) * (1.0 - mj(u / 0.55)) + self._step_heel(k, i + 1) * mj((u - 0.45) / 0.55)
        return X0 + (X1 - X0) * m, F0 + (F1 - F0) * m, up, pitch, y0 + (y1 - y0) * m

    def apply(self, t, f):
        rx_, rf, ry = self.traj(t)
        for k in ("L", "R"):
            X, F, U, pitch, yaw = self.world(k, t)
            lx, lf = rot2(X - rx_, F - rf, -ry)
            dx, dz = heel_pivot(pitch)
            fx, ff = rot2(0.0, dx, yaw - ry)
            set_foot(f, k, lx + fx, lf + ff, U + dz, pitch, yaw - ry)


def root_start(V, theta, k_turn=15.0):
    """The root starting from rest toward `theta` degrees (+ left) at the Player's accel, turning to face it."""
    t0 = 0.0093                                           # the start is seen at 0.55 m/s

    def traj(t):
        t = max(t, 0.0)                                   # at rest before it
        x = V * (t + (math.exp(-14.0 * (t + t0)) - math.exp(-14.0 * t0)) / 14.0)
        dx, df = rot2(0.0, 1.0, theta)
        return dx * x, df * x, theta * (1.0 - math.exp(-k_turn * t))
    return traj


def root_pivot(V, side):
    """The root at speed reversing (decel then accel the other way) and turning 180 degrees to the `side` (+1 left)."""
    def traj(t):
        if t < 0.0:                                       # running on before it
            return 0.0, V * t, 0.0
        x = V * (-t + 2.0 * (1.0 - math.exp(-14.0 * t)) / 14.0)
        return 0.0, x, side * 180.0 * (1.0 - math.exp(-15.0 * max(t - 0.05, 0.0)))     # the facing turns once the run reverses
    return traj


def root_still(t):
    return 0.0, 0.0, 0.0


def cycle_feet(cyc, ph):
    """The cycle's feet at phase `ph`: {k: (X, F, U, pitch, yaw)} in the root's frame."""
    f = dict(BASE)
    cyc.post(ph * cyc.length, f)
    return {k: foot_abs(f, k) for k in ("L", "R")}


def to_world(traj, t, X, F):
    rx_, rf, ry = traj(t)
    a, b = rot2(X, F, ry)
    return rx_ + a, rf + b, ry


def into_cycle(post, cyc, phase_out, T, xf):
    """A post that ends in the cycle: over the last `xf` seconds every channel is eased onto the cycle's pose at the
    phase it reaches at T (the clip hands over at `phase_out`)."""
    def p(t, f):
        post(t, f)
        if t > T - xf:
            w = mj((t - (T - xf)) / xf)
            g = dict(BASE)
            cyc.post(((phase_out - (T - t) / cyc.length) % 1.0) * cyc.length, g)
            for k in set(f) | set(g):
                a = f.get(k, BASE.get(k, 0.0))
                f[k] = a + (g.get(k, BASE.get(k, 0.0)) - a) * w
    return p


def out_of_cycle(post, cyc, phase_in, xf):
    """A post that begins in the cycle at `phase_in` (running on), eased off it over the first `xf` seconds (the feet
    are the post's own from the first frame: they start where the cycle had them and plant)."""
    def p(t, f):
        post(t, f)
        if t < xf:
            w = 1.0 - mj(t / xf)
            g = dict(BASE)
            cyc.post(((phase_in + t / cyc.length) % 1.0) * cyc.length, g)
            for k in set(f) | set(g):
                if k.startswith("foot"):
                    continue
                a = f.get(k, BASE.get(k, 0.0))
                f[k] = a + (g.get(k, BASE.get(k, 0.0)) - a) * w
    return p


_CYC = {}


def cycle(kind, suffix=""):
    key = kind + suffix
    if key not in _CYC:
        _CYC[key] = loco(key, kind, suffix)
    return _CYC[key]


def start_clip(name, theta, lock=False):
    """From rest into the run toward `theta` (0 ahead, 90 left, -90 right, 180 behind): the body leans into the push,
    the head leads the turn, the near foot steps out onto the cycle's touchdown while the other pushes and follows.
    lock: locked on, the body does not turn: into the strafe (or backing) cycle, the lean along the push, eyes ahead."""
    V = 4.5
    sfx = {90.0: "_l", -90.0: "_r", 180.0: "_b"}.get(theta, "") if lock else ""
    cyc = cycle("run", sfx)
    V = cyc.meta["speed"] if lock else V
    T = frames(0.3 if theta == 0 else 0.36)
    traj = root_start(V, theta, 0.0 if lock else 15.0)
    lead = "R" if theta < -1.0 else "L"                   # the foot that steps out toward the travel
    other = "L" if lead == "R" else "R"
    phase_out = 0.5 if lead == "R" else 0.0
    rest = {k: foot_abs(BASE, k) for k in ("L", "R")}
    land = cycle_feet(cyc, phase_out)[lead]
    LX, LF, ly = to_world(traj, T, land[0], land[1])
    nxt = cycle_feet(cyc, (phase_out + 0.5) % 1.0)[other]
    t_next = T + 0.5 * cyc.length
    NX, NF, ny = to_world(traj, t_next, nxt[0], nxt[1])
    # the pushing foot leaves when the body has gone past it to the cycle's toe-off
    t_off = 0.12 if abs(theta) < 1 else 0.09
    turning = abs(theta) > 1 and not lock
    plants = {lead: [(-9.0, 0.02, rest[lead][0], rest[lead][1], rest[lead][4], "flat"),
                     (T, 9.0, LX, LF, land[4] + ly, "flat")],
              other: [(-9.0, t_off, rest[other][0], rest[other][1], rest[other][4], "pivot" if turning else "flat"),
                      (t_next, 9.0, NX, NF, nxt[4] + ny, "flat")]}
    feet = Feet(traj, plants, lift=0.16, toe=30.0, heel=float(GAIT["run"]["heel"]))
    side = 1.0 if theta > 0 else -1.0

    def body(t, f):
        feet.apply(t, f)
        rx_, rf, ry = traj(t)
        lead_yaw = 0.0 if lock else (theta - ry)           # the head and chest look where the body goes (locked: ahead)
        f["Head.t"] = f.get("Head.t", 0.0) + max(-70.0, min(70.0, lead_yaw * 0.55))
        f["Neck.t"] = f.get("Neck.t", 0.0) + max(-30.0, min(30.0, lead_yaw * 0.2))
        f["UpperChest.t"] = f.get("UpperChest.t", 0.0) + max(-25.0, min(25.0, lead_yaw * 0.18))
        f["Chest.t"] = f.get("Chest.t", 0.0) + max(-20.0, min(20.0, lead_yaw * 0.12))
        a = math.exp(-14.0 * (t + 0.0093))                 # the push: lean with the acceleration
        fw, lw = (c(math.radians(theta)), s(math.radians(theta))) if lock else (1.0, 0.0)
        f["Spine.p"] = f.get("Spine.p", 0.0) + (8.0 * a * sm(t / 0.05) + 2.0) * fw
        f["Chest.p"] = f.get("Chest.p", 0.0) + (7.0 * a * sm(t / 0.05) + 2.0) * fw
        f["Spine.l"] = f.get("Spine.l", 0.0) + 8.0 * a * sm(t / 0.05) * lw
        f["hips.f"] = f.get("hips.f", 0.0) + 0.06 * sm(t / 0.12) * fw
        f["hips.x"] = f.get("hips.x", 0.0) + 0.05 * sm(t / 0.12) * lw
        f["hips.u"] = f.get("hips.u", 0.0) - 0.025 * env(t, 0.0, 0.06, 0.1, 0.25) - 0.02 * sm(t / T)
        if turning:
            f["Hips.l"] = f.get("Hips.l", 0.0) + side * 6.0 * env(t, 0.0, 0.1, 0.18, T)
            f["Spine.l"] = f.get("Spine.l", 0.0) + side * 5.0 * env(t, 0.0, 0.1, 0.18, T)
        # the arms swing against the stepping leg: the lantern arm back as the left leg goes
        k = env(t, 0.0, 0.12, T, T + 1.0)
        sgn = 1.0 if lead == "L" else -1.0
        f.update(arm("L", 6.0 - 34.0 * k * sgn, 30.0 + 40.0 * k, 0.12))
        f.update(arm("R", 8.0 + 12.0 * k * sgn, 64.0, 0.06))
        f.update(staff(9.0 + 16.0 * k + 8.0 * a, -3.0))

    post = into_cycle(body, cyc, phase_out, T, 0.12)
    meta = {"loop": False, "phase_out": round(phase_out, 4), "exit": round(T * 0.8, 4)}
    clip = L.Clip(name, T, [(0.0, BASE)], post=post, lag={"Head": 9.0, "armL": 9.0, "armR": 11.0, "staffA": 8.0},
                  meta=meta)
    clip.traj = traj
    return clip


def stop_clip(name, kind, foot):
    """A run brought to a halt: the foot in the air (`foot`) plants as a brake, the body's momentum surges over it and
    is caught, the other foot steps up beside it, a last settle; it ends on the idle's first pose."""
    cyc = cycle(kind)
    G = GAIT[kind]
    k = {"walk": 0.4, "jog": 0.7, "run": 1.0}[kind]
    T = frames({"walk": 0.6, "jog": 0.72, "run": 0.86}[kind])
    other = "R" if foot == "L" else "L"
    ph_in = 0.75 if foot == "L" else 0.25                 # the stopping foot mid-swing, the other late in its stance
    start = cycle_feet(cyc, ph_in)
    rest = {kk: foot_abs(BASE, kk) for kk in ("L", "R")}
    a = start[foot]
    b = start[other]
    brake_f = rest[foot][1] + 0.1 + 0.08 * k
    t_plant = 0.1 + 0.03 * k
    t_up = t_plant + 0.06
    t_set = t_up + 0.2 + 0.06 * k
    t_fix = t_set + 0.06
    plants = {foot: [(-9.0, 0.0, a[0], a[1], a[4], "flat", a[2]),
                     (t_plant, t_fix, rest[foot][0], brake_f, rest[foot][4], "flat"),
                     (t_fix + 0.14, 9.0, rest[foot][0], rest[foot][1], rest[foot][4], "flat")],
              other: [(-9.0, t_up, b[0], b[1], b[4], "flat"),
                      (t_set, 9.0, rest[other][0], rest[other][1] + 0.02, rest[other][4], "flat")]}
    feet = Feet(root_still, plants, lift=0.06 + 0.04 * k, toe=26.0, heel=8.0)

    def body(t, f):
        feet.apply(t, f)
        surge = env(t, 0.0, t_plant + 0.08, t_plant + 0.12, T * 0.75)
        catch = env(t, t_plant + 0.05, t_plant + 0.2, t_plant + 0.25, T)
        f["hips.f"] = f.get("hips.f", 0.0) + (0.07 * k + 0.02) * surge - 0.015 * k * catch
        f["hips.u"] = f.get("hips.u", 0.0) - (0.035 + 0.04 * k) * env(t, 0.0, t_plant + 0.05, t_plant + 0.1, T * 0.8)
        f["Spine.p"] = f.get("Spine.p", 0.0) - 5.0 * k * env(t, 0.0, t_plant, t_plant + 0.02, t_plant + 0.15) + 6.0 * k * catch
        f["Chest.p"] = f.get("Chest.p", 0.0) - 4.0 * k * env(t, 0.0, t_plant, t_plant + 0.02, t_plant + 0.15) + 7.0 * k * catch
        f["Head.p"] = f.get("Head.p", 0.0) - 4.0 * k * catch
        # round 7: the trunk does not stop with the feet: once both are down it rocks on past upright and back and settles
        # (a decaying swing), the head a beat behind it, the free arm carried on with it
        if t > t_set:
            u = t - t_set
            osc = (1.0 - math.exp(-u * 30.0)) * math.exp(-u * 5.5) * s(PI2 * u / 0.5)
            f["Spine.p"] += 3.0 * (0.4 + k) * osc
            f["Chest.p"] += 3.5 * (0.4 + k) * osc
            f["hips.f"] += 0.012 * (0.4 + k) * osc
            f["Head.p"] -= 2.0 * (0.4 + k) * s(PI2 * (u - 0.06) / 0.5) * math.exp(-u * 5.5) * (1.0 - math.exp(-u * 30.0))
        sx = 1.0 if foot == "L" else -1.0
        f["Hips.t"] = f.get("Hips.t", 0.0) + sx * 5.0 * k * env(t, 0.0, t_plant, t_set, T)
        # the arms carried on by the momentum, then back
        f.update(arm("L", 6.0 + 28.0 * k * surge - 6.0 * catch, 16.0 + 30.0 * k * surge, 0.1))
        f.update(arm("R", 10.0 + 12.0 * k * surge, 60.0 + 8.0 * surge, 0.05))
        f.update(staff(7.0 + 22.0 * k * surge - 6.0 * k * catch, -3.0))

    post = out_of_cycle(body, cyc, ph_in, 0.14)
    del G
    return L.Clip(name, T, [(0.0, BASE)], post=post,
                  lag={"Head": 4.5, "Neck": 5.5, "armL": 4.5, "armR": 5.0, "staffA": 4.0},
                  meta={"loop": False, "exit": round(T * 0.55, 4)})


def pivot_clip(name, side):
    """A reversal at speed: the outside foot plants and the body brakes, low, leaning back against the run, spins on its
    ball while the inside foot steps round into the new way, and the run picks up again."""
    V = 4.5
    cyc = cycle("run")
    traj = root_pivot(V, side)
    plant_k, step_k = ("R", "L") if side > 0 else ("L", "R")
    T = frames(0.34)
    t_land = 0.2
    phase_out = ((T - t_land) / cyc.length + (0.0 if step_k == "L" else 0.5)) % 1.0
    st = cycle_feet(cyc, 0.75 if plant_k == "R" else 0.25)       # the planting foot just swinging through
    rest = {k: foot_abs(BASE, k) for k in ("L", "R")}
    pf = st[plant_k]
    sf = st[step_k]
    PX, PF, _ = to_world(traj, 0.05, pf[0], 0.2)
    land = cycle_feet(cyc, 0.0 if step_k == "L" else 0.5)[step_k]
    LX, LF, ly = to_world(traj, t_land, land[0], land[1])
    nxt = cycle_feet(cyc, 0.5 if step_k == "L" else 0.0)[plant_k]
    t_next = t_land + 0.5 * cyc.length
    NX, NF, ny = to_world(traj, t_next, nxt[0], nxt[1])
    plants = {plant_k: [(-9.0, 0.0, pf[0], pf[1], pf[4], "flat", pf[2]),
                        (0.05, 0.14, PX, PF, pf[4], "pivot"),
                        (t_next, 9.0, NX, NF, nxt[4] + ny, "flat")],
              step_k: [(-9.0, 0.03, sf[0], sf[1], sf[4], "flat", sf[2]),
                       (t_land, 9.0, LX, LF, land[4] + ly, "flat")]}
    feet = Feet(traj, plants, lift=0.14, toe=24.0, heel=6.0)
    del rest

    def body(t, f):
        feet.apply(t, f)
        rx_, rf, ry = traj(t)
        brake = env(t, 0.0, 0.06, 0.12, 0.26)
        lead = side * 180.0 - ry
        f["Head.t"] = f.get("Head.t", 0.0) + max(-80.0, min(80.0, lead * 0.5))
        f["Neck.t"] = f.get("Neck.t", 0.0) + max(-30.0, min(30.0, lead * 0.2))
        f["UpperChest.t"] = f.get("UpperChest.t", 0.0) + max(-30.0, min(30.0, lead * 0.18))
        f["Chest.t"] = f.get("Chest.t", 0.0) + max(-20.0, min(20.0, lead * 0.12))
        f["hips.u"] = f.get("hips.u", 0.0) - 0.08 * env(t, 0.0, 0.08, 0.16, 0.32)
        f["Spine.p"] = f.get("Spine.p", 0.0) - 10.0 * brake + 8.0 * env(t, 0.16, 0.24, 0.3, T)
        f["Chest.p"] = f.get("Chest.p", 0.0) - 6.0 * brake + 6.0 * env(t, 0.16, 0.24, 0.3, T)
        f["Hips.l"] = f.get("Hips.l", 0.0) + side * 8.0 * env(t, 0.03, 0.1, 0.16, 0.3)
        f["Spine.l"] = f.get("Spine.l", 0.0) + side * 8.0 * env(t, 0.03, 0.1, 0.16, 0.3)
        f.update(arm("L", 6.0 + 30.0 * brake, 40.0 + 30.0 * brake, 0.18 * brake + 0.1))
        f.update(arm("R", 4.0 + 10.0 * brake, 66.0, 0.1))
        f.update(staff(20.0 - 14.0 * brake, -3.0 + side * 10.0 * brake))
        del rx_, rf

    post = into_cycle(body, cyc, phase_out, T, 0.12)
    clip = L.Clip(name, T, [(0.0, BASE)], post=post, lag={"Head": 8.0, "armL": 8.0, "armR": 10.0, "staffA": 7.0},
                  meta={"loop": False, "phase_out": round(phase_out, 4), "exit": round(T * 0.85, 4)})
    clip.traj = traj
    return clip


def turn_clip(name, side):
    """Turning on the spot: the feet step round, each planted foot turning back about the body exactly as the body turns
    (the runtime plays it by the yaw covered: `degrees` a cycle), the head and chest leading into the turn."""
    deg = 90.0
    T = frames(0.8)
    D = 0.56
    A = deg * D * 0.5
    rest = {k: foot_abs(BASE, k) for k in ("L", "R")}

    def post(t, f):
        ph = (t / T) % 1.0
        for k in ("L", "R"):
            p = (ph + (0.0 if (k == "L") == (side > 0) else 0.5)) % 1.0     # the inside foot leads
            if p < D:
                ang = A - 2.0 * A * (p / D)
                up = 0.0
            else:
                u = (p - D) / (1.0 - D)
                m_ = -2.0 * A / D * (1.0 - D)            # leaves and lands turning back as fast as the body turns
                ang = ((2 * u ** 3 - 3 * u * u + 1) * -A + (u ** 3 - 2 * u * u + u) * m_
                       + (-2 * u ** 3 + 3 * u * u) * A + (u ** 3 - u * u) * m_)
                up = 0.055 * s(math.pi * u) ** 1.2
            ang *= side
            X, F = rot2(rest[k][0], rest[k][1], ang)
            pitch = -6.0 * s(math.pi * ((p - D) / (1.0 - D))) if p >= D else 0.0
            set_foot(f, k, X, F, up, pitch, rest[k][4] + ang)
        # round 7: the turn is led from the eyes down: head, shoulders, then the hips ahead of the feet; the weight goes
        # over each planted foot in turn (the pelvis listing off the lifted one), the knees soft
        f["Head.t"] = f.get("Head.t", 0.0) + side * 20.0
        f["Neck.t"] = f.get("Neck.t", 0.0) + side * 8.0
        f["UpperChest.t"] = f.get("UpperChest.t", 0.0) + side * 8.0
        f["Chest.t"] = f.get("Chest.t", 0.0) + side * 5.0
        f["Hips.t"] = f.get("Hips.t", 0.0) + side * 6.0
        f["hips.u"] = f.get("hips.u", 0.0) - 0.022 - 0.01 * c(2 * PI2 * ph)
        f["hips.x"] = f.get("hips.x", 0.0) + 0.024 * c(PI2 * ph) * side
        f["Hips.l"] = f.get("Hips.l", 0.0) + 3.0 * c(PI2 * ph) * side
        f["Spine.l"] = f.get("Spine.l", 0.0) - 2.0 * c(PI2 * (ph - 0.06)) * side
        f["Spine.p"] = f.get("Spine.p", 0.0) + 2.0

    clip = L.Clip(name, T, [(0.0, BASE)], loop=True, post=post, lag={"Head": 5.0, "armL": 5.0, "armR": 6.0},
                  meta={"loop": True, "degrees": deg})
    clip.traj = lambda t: (0.0, 0.0, side * deg * t / T)
    return clip


# ---------------------------------------------------------------------------------------------------------------------
# the air: four loops the runtime weights by vertical speed (sampled on one clock), the take-offs over them, landings
# ---------------------------------------------------------------------------------------------------------------------
def legs(fl, fr):
    """Both feet as (o, f, u, pitch) offsets over the base pose's (its toe-out kept)."""
    return P(footL=(fl[0], fl[1], fl[2], fl[3]), footR=(fr[0], fr[1], fr[2], fr[3]))


def air_pose(kind, k=0.0):
    """kind: rise (legs drawn up, the lantern arm out for balance), apex (gathered, light), fall (legs reaching down for
    the ground, arms up and out), far (a long drop: arms high and wide, legs apart, the chest open). `k` 0..1 a drift."""
    b = BASE
    if kind == "rise":
        return put(b, legs((0.02, 0.12 + 0.03 * k, 0.3, -12), (0.03, -0.2, 0.24, -35)),
                   P(hips=(0, 0.01, 0.0), Spine=(4, 0, 0), Chest=(3, 0, 0), Head=(-3, 0, 0)),
                   arm("L", 30 + 6 * k, 50, 0.22, 0.02), arm("R", 26 + 4 * k, 62, 0.1), staff(16 + 4 * k, -4),
                   {"wristL.p": -10.0})
    if kind == "apex":
        return put(b, legs((0.03, 0.1, 0.34, -10), (0.03, -0.06, 0.3, -24)),
                   P(hips=(0, 0.0, 0.01), Spine=(6, 0, 0), Chest=(4, 0, 0), Head=(-4, 0, 0)),
                   arm("L", 22 + 6 * k, 44, 0.26, 0.04), arm("R", 20 + 4 * k, 64, 0.12), staff(12 + 3 * k, -5),
                   {"wristL.p": -12.0})
    if kind == "fall":
        return put(b, legs((0.03, 0.08, 0.14 + 0.02 * k, 6), (0.03, -0.05, 0.18 + 0.02 * k, -8)),
                   P(hips=(0, -0.01, 0.0), Spine=(-2, 0, 0), Chest=(-3, 0, 0), UpperChest=(-2, 0, 0), Head=(5, 0, 0)),
                   arm("L", 34 + 8 * k, 30, 0.3, 0.06), arm("R", 30 + 6 * k, 56, 0.16), staff(4 + 4 * k, -10),
                   {"wristL.p": -16.0, "LeftShoulder.l": 6.0, "RightShoulder.l": 4.0})
    return put(b, legs((0.09, 0.1 - 0.06 * k, 0.12 + 0.05 * k, 4), (0.09, -0.12 + 0.05 * k, 0.2 - 0.04 * k, -14)),
               P(hips=(0, -0.02, 0.0), Spine=(-5, 0, 0), Chest=(-6, 0, 0), UpperChest=(-4, 0, 0), Head=(10, 0, 0)),
               arm("L", 70 + 12 * k, 22, 0.42, 0.06), arm("R", 64 + 8 * k, 40, 0.3), staff(-12 + 10 * k, -22),
               {"wristL.p": -20.0, "LeftShoulder.l": 12.0, "RightShoulder.l": 10.0})


def air_loop(name, kind, T):
    keys = [(0.0, air_pose(kind, 0.0)), (T * 0.5, air_pose(kind, 1.0))]
    return L.Clip(name, frames(T), keys, loop=True, lag={"Head": 4.0, "armL": 4.5, "armR": 5.0, "staffA": 4.0},
                  meta={"loop": True, "air": True})


def jump_clip(name, run):
    """The take-off (over the air loops, fading over its last 30%): the legs driving off the ground, the arms thrown up,
    then drawn up into the rise. A running take-off drives the left knee up with the right leg trailing."""
    b = BASE
    if run:
        push = put(b, legs((0.02, 0.32, 0.22, -8), (0.03, -0.42, 0.08, -50)),
                   P(hips=(0, 0.04, 0.03), Spine=(7, 0, 0), Chest=(5, 0, 0), Head=(-5, 0, 0), Hips=(4, 0, -6)),
                   arm("L", -28, 60, 0.14), arm("R", 34, 66, 0.08), staff(24, -4))
    else:
        push = put(b, legs((0.03, 0.04, 0.02, -34), (0.03, -0.06, 0.04, -38)),
                   P(hips=(0, 0.02, 0.05), Spine=(-3, 0, 0), Chest=(-4, 0, 0), Head=(4, 0, 0)),
                   arm("L", 52, 40, 0.16), arm("R", 40, 56, 0.08), staff(10, -4))
    rise = air_pose("rise", 0.0)
    T = 0.4
    keys = [(0.0, push), (0.12, mix(push, rise, 0.65), "out"), (T, rise)]
    return L.Clip(name, T, keys, lag={"Head": 6.0, "armL": 7.0, "armR": 8.0, "staffA": 6.0}, meta={"loop": False, "air": True})


def double_jump_clip():
    """The second jump: the knees tucked to the chest, the lantern drawn in, a turn of the shoulders, then opened out."""
    b = BASE
    rise = air_pose("rise", 0.0)
    tuck = put(b, legs((0.04, 0.18, 0.52, -18), (0.04, 0.1, 0.5, -22)),
               P(hips=(0, -0.02, 0.06), Hips=(-14, 0, 0), Spine=(16, 0, 0), Chest=(12, 0, 0), Head=(-10, 0, 0)),
               arm("L", 34, 96, 0.04, 0.04), arm("R", 30, 92, 0.02), staff(6, 8))
    T = 0.5
    keys = [(0.0, rise), (0.1, tuck, "out"), (0.24, mix(tuck, rise, 0.25)), (T, air_pose("apex", 0.3))]
    return L.Clip("double_jump", T, keys, lag={"Head": 7.0, "armL": 8.0, "armR": 8.0, "staffA": 7.0},
                  meta={"loop": False, "air": True})


def land_clip(name, kind):
    """A landing from touchdown: the feet meet the ground where the fall had them, the knees take the weight (light, soft,
    hard: a hand to the ground and the staff planted out to the side), and the body comes up onto the idle's first pose."""
    b = BASE
    touch = put(b, P(hips=(0, 0.0, 0.01), Spine=(-1, 0, 0), Chest=(-2, 0, 0), Head=(3, 0, 0)),
                arm("L", 30, 30, 0.26, 0.04), arm("R", 26, 56, 0.14), staff(5, -9), {"wristL.p": -12.0})
    if kind == "light":
        # round 7: the knees really take it (12 cm), the trunk folding over them, the arms carried on down, and a small
        # rebound past the stand before it settles
        low = put(b, P(hips=(0, 0.03, -0.12), Hips=(9, 0, 0), Spine=(7, 0, 0), Chest=(5, 0, 0), UpperChest=(2, 0, 0),
                       Head=(-7, 0, 0)),
                  arm("L", 20, 40, 0.18), arm("R", 20, 64, 0.1), staff(14, -5))
        over = add(b, P(hips=(0, -0.005, 0.008), Spine=(-1.5, 0, 0), Chest=(-1.0, 0, 0), Head=(1.5, 0, 0)))
        keys = [(0.0, touch), (0.09, low, "out"), (0.2, mix(low, b, 0.55)), (0.32, over), (0.44, b)]
        return L.Clip(name, 0.44, keys, lag={"Head": 7.0, "armL": 7.0, "armR": 8.0, "staffA": 6.0, "hips": 10.0, "Hips": 11.0, "Spine": 12.0},
                      meta={"loop": False, "exit": 0.1})
    if kind == "soft":
        low = put(b, P(hips=(0, 0.07, -0.25), Hips=(17, 0, 0), Spine=(12, 0, 0), Chest=(7, 0, 0), UpperChest=(3, 0, 0),
                       Head=(-15, 0, 0)),
                  arm("L", 28, 44, 0.24), arm("R", 28, 62, 0.14), staff(20, -6))
        over = add(b, P(hips=(0, -0.008, 0.01), Spine=(-2, 0, 0), Chest=(-1.5, 0, 0), Head=(2, 0, 0)))
        keys = [(0.0, touch), (0.12, low, "out"), (0.26, mix(low, b, 0.45)), (0.4, over), (0.56, b)]
        return L.Clip(name, 0.56, keys, lag={"Head": 6.0, "armL": 6.0, "armR": 7.0, "staffA": 5.0, "hips": 9.0, "Hips": 10.0, "Spine": 11.0},
                      meta={"loop": False, "exit": 0.2})
    # hard: down on the right knee, the lantern's knuckles to the ground, the staff's butt planted out to the side
    deep = put(b, P(hips=(0.02, 0.08, -0.42), Hips=(24, 0, 0), Spine=(14, 0, 0), Chest=(8, 0, 0), UpperChest=(4, 0, 0),
                    Neck=(4, 0, 0), Head=(-22, 0, 0)),
               legs((0.0, 0.0, 0.0, 0), (0.03, -0.2, 0.0, -30)),
               arm("L", 40, 20, 0.12), {"handL.rw": 0.85, "handL.o": 0.2, "handL.f": 0.28, "handL.u": 0.12},
               arm("R", 44, 40, 0.2), staff(-22, -30))
    hold = add(deep, P(hips=(0, 0.0, 0.03), Head=(6, 0, 0), Chest=(-2, 0, 0)))
    up = put(b, P(hips=(0, 0.03, -0.12), Hips=(8, 0, 0), Spine=(5, 0, 0), Head=(-4, 0, 0)),
             arm("L", 14, 30, 0.14), arm("R", 14, 62, 0.08), staff(10, -6))
    # the right foot steps back to kneel and forward again to stand: lifted while it travels, planted while it holds
    def with_r(p, f_, u_, p_):
        q = dict(p)
        q.update({"footR.f": f_, "footR.u": u_, "footR.p": p_})
        return q
    back_air = with_r(mix(touch, deep, 0.5), -0.12, 0.09, -15.0)
    fwd_air = with_r(mix(hold, up, 0.5), -0.12, 0.08, -12.0)
    hold2 = with_r(mix(hold, up, 0.2), -0.22, 0.0, -30.0)
    keys = [(0.0, touch), (0.065, back_air), (0.13, deep, "out"), (0.42, hold), (0.5, hold2), (0.6, fwd_air),
            (0.7, up), (0.95, b)]
    return L.Clip(name, 0.95, keys, lag={"Head": 5.0, "armL": 5.5, "armR": 6.0, "staffA": 5.0, "hips": 8.0, "Hips": 9.0, "Spine": 10.0},
                  meta={"loop": False, "exit": 0.48, "butt_ground": True})


def land_run_clip(name, kind):
    """A landing carried into the run: the left foot strikes ahead and takes the weight on a bent knee (deeper the harder),
    the right swings through, and the clip hands over to the run in the left's stance."""
    V = 4.5
    cyc = cycle("run")
    depth = {"light": 0.04, "soft": 0.1, "hard": 0.2}[kind]
    stance = GAIT["run"]["duty"] * cyc.length
    hold = 0.5 * depth                                     # the bent knee holds the stance a little longer
    traj = lambda t: (0.0, V * t, 0.0)                    # noqa: E731
    land = cycle_feet(cyc, 0.0)
    LX, LF, _ = to_world(traj, 0.0, land["L"][0], land["L"][1])
    t_lift = stance + hold
    T = frames(t_lift + 0.08)
    phase_out = (stance + 0.08) / cyc.length
    nxt = cycle_feet(cyc, 0.5)["R"]
    t_next = 0.5 * cyc.length + hold
    NX, NF, _ = to_world(traj, t_next, nxt[0], nxt[1])
    t_back = T + (1.0 - phase_out) * cyc.length
    BX, BF, _ = to_world(traj, t_back, land["L"][0], land["L"][1])
    plants = {"L": [(0.0, t_lift, LX, LF, land["L"][4], "flat"), (t_back, 9.0, BX, BF, land["L"][4], "flat")],
              "R": [(-9.0, -0.05, land["R"][0], land["R"][1], land["R"][4], "flat", 0.16),
                    (t_next, 9.0, NX, NF, nxt[4], "flat")]}
    feet = Feet(traj, plants, lift=0.18, toe=30.0, heel=7.0)

    def body(t, f):
        feet.apply(t, f)
        k = env(t, 0.0, 0.07 + depth * 0.3, 0.1 + depth * 0.5, T)
        f["hips.u"] = f.get("hips.u", 0.0) - depth * k - 0.04
        f["Spine.p"] = f.get("Spine.p", 0.0) + 40.0 * depth * k + 6.0
        f["Chest.p"] = f.get("Chest.p", 0.0) + 30.0 * depth * k + 4.0
        f["Head.p"] = f.get("Head.p", 0.0) - 40.0 * depth * k
        f.update(arm("L", -20.0 + 60.0 * depth * k, 60.0, 0.14 + 0.4 * depth * k))
        f.update(arm("R", 20.0, 70.0, 0.08))
        f.update(staff(24.0 + 40.0 * depth * k, -4.0))

    post = into_cycle(body, cyc, phase_out, T, 0.1)
    clip = L.Clip(name, T, [(0.0, BASE)], post=post, lag={"Head": 7.0, "armL": 7.0, "armR": 9.0, "staffA": 7.0},
                  meta={"loop": False, "phase_out": round(phase_out, 4), "exit": round(T * 0.6, 4)})
    clip.traj = traj
    return clip


# ---------------------------------------------------------------------------------------------------------------------
# the list
# ---------------------------------------------------------------------------------------------------------------------
def clips():
    from . import wanderer_acts as A
    out = [("idle", idle_clip)]
    for kind in ("walk", "jog", "run", "sprint"):
        for suf in ("", "_b", "_l", "_r"):
            out.append((kind + suf, (lambda k=kind, sf=suf: loco(k + sf, k, sf))))
    out += [("air_rise", lambda: air_loop("air_rise", "rise", 0.9)), ("air_apex", lambda: air_loop("air_apex", "apex", 0.9)),
            ("air_fall", lambda: air_loop("air_fall", "fall", 0.9)), ("air_fall_far", lambda: air_loop("air_fall_far", "far", 1.2)),
            ("jump_up", lambda: jump_clip("jump_up", False)), ("jump_run", lambda: jump_clip("jump_run", True)),
            ("double_jump", double_jump_clip)]
    for kind in ("light", "soft", "hard"):
        out.append(("land_" + kind, (lambda k=kind: land_clip("land_" + k, k))))
        out.append(("land_%s_run" % kind, (lambda k=kind: land_run_clip("land_%s_run" % k, k))))
    for nm, th in (("start_f", 0.0), ("start_l", 90.0), ("start_r", -90.0), ("start_b", 180.0)):
        out.append((nm, (lambda n=nm, t=th: start_clip(n, t))))
        if th != 0.0:                                 # locked on: the same push without the turn, into the strafe
            out.append(("l" + nm, (lambda n="l" + nm, t=th: start_clip(n, t, True))))
    # a reversal turns whichever way the facing goes round: start_b turns left, start_b_r right (the runtime picks by the
    # yaw it sees; a mirror turned the wrong way swings both feet round the body)
    out.append(("start_b_r", lambda: start_clip("start_b_r", -180.0)))
    for kind in ("walk", "jog", "run"):
        for ft in ("l", "r"):
            nm = "stop_%s_%s" % (kind, ft)
            out.append((nm, (lambda n=nm, k=kind, f=ft.upper(): stop_clip(n, k, f))))
    out += [("pivot_l", lambda: pivot_clip("pivot_l", 1.0)), ("pivot_r", lambda: pivot_clip("pivot_r", -1.0)),
            ("turn_l", lambda: turn_clip("turn_l", 1.0)), ("turn_r", lambda: turn_clip("turn_r", -1.0))]
    out += A.clips()
    return [(nm, (lambda f=fn: fit_clip(f()))) for nm, fn in out]
