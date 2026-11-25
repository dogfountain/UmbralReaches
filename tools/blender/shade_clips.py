"""The Hollow One's clips, keyed in-house on its rig (tools/blender/shade_aaa.py --stage anim).

A clip is a function of time to a POSE: semantic numbers (degrees, metres) per body part, turned into bone rotations by
`solve`. Every number moves on a smooth curve: key poses are joined by a C1 Catmull-Rom spline in time (periodic for the
loops, so the seam is as smooth as any other frame), and life is added by sines whose periods divide the loop. Every
frame is keyed; `readout` measures the speed and acceleration of the hands, the claws and the head frame by frame and
flags any spike (a pop) or a seam that jumps.

Axes: Blender, the creature faces -Y, +X is its left. Arms are authored for the Left and mirrored for the Right (with
their own phase), fingers curl about each finger's own bend axis (its direction x the palm's normal).

Pose keys (all default 0):
  hips.z hips.y            the body's rise and drift (metres)
  spine.p chest.p up.p neck.p head.p   pitch forward (deg); *.t turn left, *.l lean left
  jaw                      opening (deg)
  L.fwd L.out L.twist      the upper arm swung forward, out from the body, twisted (deg); R.* the right
  L.elbow L.wrist          forearm flexed forward, hand flexed to the palm (deg)
  L.curl L.c0..L.c3        finger curl 0 open .. 1 a closed claw (c_i adds per finger), negative bends back
  L.spread L.thumb         fingers fanned (deg), the thumb's curl 0..1
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

import shade_forms as F

FPS = 30
MIRROR = Matrix.Diagonal((-1.0, 1.0, 1.0))
FWD = Vector((0, -1, 0))


def R(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, Vector(axis).normalized())


# ------------------------------------------------------------------------------------------------------------- solve


class Rig:
    def __init__(self, arm):
        self.arm = arm
        self.M = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}
        self.Mi = {k: v.inverted() for k, v in self.M.items()}
        J = F.joints()
        self.J = J
        self.dirs = {b: (J[b][1] - J[b][0]).normalized() for b in J}
        self.pn = {s: F.palm_normal(J, s) for s in ("Left", "Right")}

    def solve(self, P):
        """POSE -> {bone: delta rotation in rest armature axes}, hips offset."""
        g = lambda k: float(P.get(k, 0.0))  # noqa: E731
        D = {}
        # torso: pitch about +X (forward), turn about +Z (left), lean about +Y (left)
        for b, k in (("Hips", "hips"), ("Spine", "spine"), ("Chest", "chest"), ("UpperChest", "up"), ("Neck", "neck"),
                     ("Head", "head")):
            D[b] = R((0, 0, 1), g(k + ".t")) @ R((0, 1, 0), g(k + ".l")) @ R((1, 0, 0), g(k + ".p"))
        D["Jaw"] = R((1, 0, 0), g("jaw"))
        for s, x in (("Left", "L"), ("Right", "R")):
            mir = s == "Right"
            d1 = self.dirs[s + "UpperArm"]
            # authored as the Left: build on the Left's rest directions and mirror for the Right
            dl1 = self.dirs["LeftUpperArm"]
            fwd_ax = dl1.cross(FWD)
            out_ax = dl1.cross(Vector((1, 0, 0)))
            Dsh = R((1, 0, 0), -0.25 * g(x + ".fwd")) @ R((0, 1, 0), -0.2 * g(x + ".out"))
            Dua = R(dl1, g(x + ".twist")) @ R(out_ax, g(x + ".out")) @ R(fwd_ax, g(x + ".fwd") * 0.85)
            dl2 = self.dirs["LeftLowerArm"]
            Dla = R(dl1.cross(FWD + Vector((0, 0, 0.3))), g(x + ".elbow")) @ R(dl2, 0.4 * g(x + ".twist"))
            dl3 = self.dirs["LeftHand"]
            Dh = R(dl3.cross(self.pn["Left"]), g(x + ".wrist"))
            if mir:
                Dsh, Dua, Dla, Dh = (MIRROR @ m @ MIRROR for m in (Dsh, Dua, Dla, Dh))
            D[s + "Shoulder"], D[s + "UpperArm"], D[s + "LowerArm"], D[s + "Hand"] = Dsh, Dua, Dla, Dh
            pn = self.pn[s]
            for i, f in enumerate(F.FINGERS):
                c = g(x + ".curl") + g(x + ".c%d" % i)
                spread = g(x + ".spread") * (i - 1.5) / 1.5
                for j, b in enumerate(F.finger_bones(s, f)):
                    ax = self.dirs[b].cross(pn)
                    deg = c * (38.0, 48.0, 42.0, 30.0)[j] if c >= 0 else c * (25.0, 15.0, 10.0, 8.0)[j]
                    m = R(ax, deg)
                    if j == 0:
                        m = R(pn, -spread if not mir else spread) @ m
                    D[b] = m
            tc = g(x + ".thumb")
            for j, b in enumerate(F.finger_bones(s, "Thumb")):
                D[b] = R(self.dirs[b].cross(pn), tc * (20.0, 35.0, 35.0, 25.0)[j])
        hips = Vector((0.0, g("hips.y"), g("hips.z")))
        return D, hips

    def apply(self, P):
        D, hips = self.solve(P)
        pbs = self.arm.pose.bones
        for b in pbs:
            b.rotation_mode = "QUATERNION"
            m = D.get(b.name)
            if m is None:
                b.rotation_quaternion = (1, 0, 0, 0)
            else:
                b.rotation_quaternion = (self.Mi[b.name] @ m @ self.M[b.name]).to_quaternion()
            b.location = (0, 0, 0)
        pbs["Hips"].location = self.Mi["Hips"] @ hips

# ------------------------------------------------------------------------------------------------------------ curves


def _cr(p0, p1, p2, p3, u):
    return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u ** 3)


def spline(keys, t, loop_len=None):
    """keys: [(time, value)] sorted. Catmull-Rom through the values (uneven times handled by local reparam);
    periodic when loop_len is given (the first key at 0 repeats at loop_len); clamped (flat) ends otherwise."""
    ts = [k[0] for k in keys]
    vs = [k[1] for k in keys]
    if loop_len is not None:
        t = t % loop_len
        T = ts + [loop_len]
        V = vs + [vs[0]]
        n = len(T)
        i = max(j for j in range(n - 1) if T[j] <= t)
        u = (t - T[i]) / (T[i + 1] - T[i])
        p0 = V[i - 1] if i > 0 else vs[-1]
        p3 = V[i + 2] if i + 2 < n else V[1]
        return _cr(p0, V[i], V[i + 1], p3, u)
    if t <= ts[0]:
        return vs[0]
    if t >= ts[-1]:
        return vs[-1]
    i = max(j for j in range(len(ts) - 1) if ts[j] <= t)
    u = (t - ts[i]) / (ts[i + 1] - ts[i])
    p0 = vs[i - 1] if i > 0 else vs[i]
    p3 = vs[i + 2] if i + 2 < len(vs) else vs[i + 1]
    if i == 0:
        p0 = 2 * vs[0] - vs[1] if False else vs[0]
    return _cr(p0, vs[i], vs[i + 1], p3, u)


def ease(a, b, t0, t1, t):
    """smootherstep from a to b over [t0, t1] (zero speed and acceleration at both ends)."""
    x = min(max((t - t0) / (t1 - t0), 0.0), 1.0)
    return a + (b - a) * x * x * x * (x * (6 * x - 15) + 10)


def poses_spline(keys, t, loop_len=None):
    """keys: [(time, POSE dict)]; every number on its own spline (missing numbers are 0)."""
    names = set()
    for _, p in keys:
        names |= set(p)
    return {k: spline([(tk, p.get(k, 0.0)) for tk, p in keys], t, loop_len) for k in names}


def add(a, b, k=1.0):
    out = dict(a)
    for n, v in b.items():
        out[n] = out.get(n, 0.0) + v * k
    return out


def blend(a, b, w):
    names = set(a) | set(b)
    return {n: a.get(n, 0.0) * (1 - w) + b.get(n, 0.0) * w for n in names}

# ------------------------------------------------------------------------------------------------------------- poses


def arms(fwd, out, elbow, wrist, curl, spread=0.0, twist=0.0, thumb=None, side="LR"):
    p = {}
    for x in side:
        p.update({x + ".fwd": fwd, x + ".out": out, x + ".elbow": elbow, x + ".wrist": wrist, x + ".curl": curl,
                  x + ".spread": spread, x + ".twist": twist, x + ".thumb": curl * 0.8 if thumb is None else thumb})
    return p


HANG = {**arms(16, 4, 28, 18, 0.62, 2, -6), "spine.p": 4, "chest.p": 5, "up.p": 4, "neck.p": 6, "head.p": -8}
GLIDE = {**arms(-22, 16, 18, -18, 0.42, 6, -10), "spine.p": 12, "chest.p": 10, "up.p": 7, "neck.p": 10, "head.p": -22}
REACH = {**arms(72, 9, 24, -16, -0.12, 16, 8, thumb=-0.1), "spine.p": 9, "chest.p": 9, "up.p": 6, "neck.p": 16,
         "head.p": -14, "jaw": 7}


def _life(t, period, amp=1.0, ph=0.0):
    """Hover life: periodic over `period`, every term an integer harmonic."""
    w = 2 * math.pi / period
    p = {
        "hips.z": amp * (0.11 * math.sin(w * t + ph) + 0.025 * math.sin(2 * w * t + 0.7 + ph)),
        "hips.y": amp * 0.04 * math.sin(w * t + 1.9 + ph),
        "spine.p": amp * 2.0 * math.sin(w * t + 0.8 + ph), "chest.p": amp * 2.5 * math.sin(w * t + 1.2 + ph),
        "up.l": amp * 1.6 * math.sin(w * t + 2.4), "neck.t": amp * 4.0 * math.sin(w * t + 0.3),
        "head.t": amp * 5.0 * math.sin(w * t + 0.9), "head.l": amp * 3.0 * math.sin(2 * w * t + 1.7),
        "head.p": amp * 2.5 * math.sin(2 * w * t + 0.4), "jaw": amp * (1.5 + 1.5 * math.sin(w * t + 2.2)),
    }
    for x, sp in (("L", 0.0), ("R", 2.1)):
        p[x + ".fwd"] = amp * 4.0 * math.sin(w * t + sp + 0.5)
        p[x + ".out"] = amp * 2.5 * math.sin(w * t + sp + 1.4)
        p[x + ".elbow"] = amp * 6.0 * math.sin(w * t + sp + 1.0)
        p[x + ".wrist"] = amp * 7.0 * math.sin(w * t + sp + 1.6)
        p[x + ".twist"] = amp * 4.0 * math.sin(w * t + sp + 2.0)
        for i in range(4):     # the fingers ripple, one after another, like a spider testing a thread
            p[x + ".c%d" % i] = amp * 0.12 * math.sin(2 * w * t + sp + i * 0.8)
        p[x + ".spread"] = amp * 3.0 * math.sin(w * t + sp + 2.6)
    return p

# ------------------------------------------------------------------------------------------------------------- clips


class Clip:
    def __init__(self, name, seconds, fn, loop=False, note=""):
        self.name, self.seconds, self.fn, self.loop, self.note = name, seconds, fn, loop, note

    @property
    def frames(self):
        return int(round(self.seconds * FPS))

    def pose(self, f):
        return self.fn(f / FPS)


def idle(t):
    return add(HANG, _life(t, 4.0))


def chase(t):
    w = 2 * math.pi / 2.0
    p = add(GLIDE, _life(t, 2.0, 0.6, 0.4))
    for x, sp in (("L", 0.0), ("R", math.pi)):
        p[x + ".fwd"] += 7.0 * math.sin(w * t + sp)          # the arms trail and stroke slowly, opposite
        p[x + ".elbow"] += 6.0 * math.sin(w * t + sp + 0.9)
        p[x + ".wrist"] += 10.0 * math.sin(w * t + sp + 1.6)
        for i in range(4):
            p[x + ".c%d" % i] = p.get(x + ".c%d" % i, 0.0) + 0.1 * math.sin(w * t + sp + 2.2 + i * 0.6)
    p["hips.z"] += 0.06 * math.sin(2 * w * t)
    return p


def reach(t):
    w = 2 * math.pi / 2.0
    p = add(REACH, _life(t, 2.0, 0.35, 1.0))
    for x, sp in (("L", 0.0), ("R", 1.3)):
        # grasping at air: the fingers fold and unfold one after another, the arms strain forward
        for i in range(4):
            p[x + ".c%d" % i] = 0.22 * (0.5 + 0.5 * math.sin(w * t + sp + i * 0.9))
        p[x + ".fwd"] += 5.0 * math.sin(w * t + sp + 0.4)
        p[x + ".spread"] += 6.0 * math.sin(w * t + sp + 2.0)
        p[x + ".elbow"] += 6.0 * math.sin(w * t + sp + 1.2)
    p["jaw"] += 4.0 * (0.5 + 0.5 * math.sin(w * t + 0.3))
    return p


def take(t):
    a = REACH
    wide = {**arms(58, 38, 34, -26, -0.28, 26, 14, thumb=-0.2), "spine.p": 4, "chest.p": 4, "up.p": 2,
            "neck.p": 8, "head.p": -10, "jaw": 18, "hips.z": 0.12}
    seize = {**arms(86, -10, 40, 22, 1.05, -8, -10, thumb=1.0), "spine.p": 16, "chest.p": 14, "up.p": 10,
             "neck.p": 26, "head.p": -18, "jaw": 32, "hips.z": -0.18, "hips.y": -0.35}
    pull = {**arms(62, -6, 86, 26, 1.1, -10, -14, thumb=1.0), "spine.p": 6, "chest.p": 6, "up.p": 6,
            "neck.p": 14, "head.p": -10, "jaw": 24, "hips.z": 0.05, "hips.y": -0.1}
    return poses_spline([(0.0, a), (0.3, wide), (0.52, seize), (0.78, seize), (1.2, pull)], t)


def recoil(t):
    """Flinching from light: the forearms come up over the mask and it rears back (eased in over 0.7 s, held, eased back
    out by 1.8 s to the idle's first pose). Smootherstep segments: no velocity or acceleration step at any key (the faster
    spline version reached 37 m/s at the claws in game)."""
    i0 = idle(0.0)
    flinch = {**arms(60, 22, 96, 26, -0.25, 20, 18, thumb=-0.2), "spine.p": -8, "chest.p": -9, "up.p": -5,
              "neck.p": -7, "head.p": -20, "head.t": 22, "neck.t": 10, "jaw": 18, "hips.z": 0.28, "hips.y": 0.32}
    if t < 0.7:
        return blend(i0, flinch, ease(0.0, 1.0, 0.0, 0.7, t))
    if t < 1.0:
        return dict(flinch)
    return blend(flinch, i0, ease(0.0, 1.0, 1.0, 1.8, t))


def unmake(t):
    i0 = idle(0.0)
    torn = {**arms(34, 78, -8, -30, -0.45, 34, 30, thumb=-0.4), "spine.p": -14, "chest.p": -16, "up.p": -10,
            "neck.p": -14, "head.p": -32, "jaw": 36, "hips.z": 0.45, "hips.y": 0.2}
    rent = {**arms(48, 96, -14, -36, -0.55, 40, 40, thumb=-0.5), "spine.p": -20, "chest.p": -22, "up.p": -14,
            "neck.p": -18, "head.p": -40, "head.l": 8, "jaw": 42, "hips.z": 0.9, "hips.y": 0.3}
    # one smootherstep from the hover to the rent pose, the torn pose swelled in as a bump (C2-smooth: a middle key kinked)
    x = ease(0.0, 1.0, 0.0, 1.4, t)
    p = blend(i0, rent, x)
    mid = blend(i0, rent, 0.5)
    bump = math.sin(math.pi * min(max(t / 1.4, 0.0), 1.0)) ** 2 * 0.8
    for k in set(torn) | set(mid):
        p[k] = p.get(k, 0.0) + (torn.get(k, 0.0) - mid.get(k, 0.0)) * bump
    return p


def emerge(t):
    folded = {**arms(46, -26, 122, 40, 1.0, -6, -16, thumb=1.0), "spine.p": 26, "chest.p": 22, "up.p": 16,
              "neck.p": 24, "head.p": 18, "jaw": 0, "hips.z": -0.75, "hips.y": 0.1}
    i0 = idle(0.0)
    rise = blend(folded, i0, 0.55)
    rise["jaw"] = 14.0
    rise["up.p"] = -4.0
    return poses_spline([(0.0, folded), (0.55, rise), (1.3, i0)], t)


CLIPS = [
    Clip("idle", 4.0, idle, True, "hovering drift: the slow bob, the breath, the fingers rippling"),
    Clip("chase", 2.0, chase, True, "the glide: leaned in, head level, arms trailing and stroking"),
    Clip("reach", 2.0, reach, True, "arms raised to the wanderer, fingers unfolding and grasping (blended by distance)"),
    Clip("take", 1.2, take, False, "the seize: arms open wide, snap shut, the jaw drops, it pulls in"),
    Clip("recoil", 1.8, recoil, False, "flinching from light: rears back, forearms over the mask, settles to idle"),
    Clip("unmake", 1.4, unmake, False, "torn apart in light: arms flung wide, head thrown back, rising, shuddering"),
    Clip("emerge", 1.3, emerge, False, "born: unfolds from a curled knot of limbs into the hover"),
]

# ------------------------------------------------------------------------------------------------------------ keying


def key_clip(rig, clip):
    arm = rig.arm
    arm.animation_data_create()
    act = bpy.data.actions.new(clip.name)
    arm.animation_data.action = act
    for f in range(clip.frames + 1):
        rig.apply(clip.pose(f))
        for b in arm.pose.bones:
            if b.name.startswith("Cloth_"):
                continue
            b.keyframe_insert("rotation_quaternion", frame=f)
            if b.name == "Hips":
                b.keyframe_insert("location", frame=f)
    act.use_fake_user = True
    track = arm.animation_data.nla_tracks.new()
    track.name = clip.name
    st = track.strips.new(clip.name, 0, act)
    st.name = clip.name
    arm.animation_data.action = None
    return act


WATCH = ["LeftIndexTip", "LeftMiddleTip", "LeftLittleTip", "LeftThumbTip", "LeftHand", "RightMiddleTip", "RightHand",
         "Head", "Jaw"]


def readout(rig, clip):
    """Positions of the watched points every frame (tails, armature space) -> per-frame speed (m/s) and acceleration
    (m/s^2); returns a summary and the frames where the acceleration jumps (a spike over 3.5x its neighbours' median
    and over 6 m/s^2), and, for loops, the seam's position and speed mismatch."""
    arm = rig.arm
    n = clip.frames
    frames = list(range(n + 1))
    if clip.loop:
        frames = list(range(-2, n + 3))          # across the seam
    pos = {w: [] for w in WATCH}
    for f in frames:
        rig.apply(clip.pose(f))
        bpy.context.view_layer.update()
        for w in WATCH:
            pos[w].append(np.array(arm.pose.bones[w].tail))
    dt = 1.0 / FPS
    rep = {}
    worst = []
    for w in WATCH:
        P = np.array(pos[w])
        V = np.diff(P, axis=0) / dt
        A = np.diff(V, axis=0) / dt
        sp = np.linalg.norm(V, axis=1)
        ac = np.linalg.norm(A, axis=1)
        med = np.array([np.median(ac[max(0, i - 4):i + 5]) for i in range(len(ac))])
        spikes = [frames[i + 1] for i in range(len(ac)) if ac[i] > 6.0 and ac[i] > 3.5 * max(med[i], 0.5)]
        rep[w] = (float(sp.max()), float(ac.max()), spikes)
        worst += spikes
    seam = None
    if clip.loop:
        a = clip.pose(0)
        b = clip.pose(n)
        seam = max(abs(a.get(k, 0.0) - b.get(k, 0.0)) for k in set(a) | set(b))
    return rep, sorted(set(worst)), seam
