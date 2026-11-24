"""Boss clips on a boss's own UmbralHumanoid (tools/blender/aaa/anim_lib.py's pose language, keys, follow-through and
leg IK), the props they hold, and the frame-by-frame review of every clip (speed, acceleration, loop seams, foot slide).

    rig = L.Rig(arm)
    M = held(rig, pose, "RightHand")          # place a prop built in the held pose under the hand's rest
    clips = [...]                              # L.Clip(...) per clip
    write(rig, clips)                          # one NLA track a clip (exported as the GLB's animations)
    report = analyse(rig, clip)                # numbers per clip, printed and kept in the doc
"""
import math

import bpy
from mathutils import Matrix, Quaternion, Vector

from aaa import anim_lib as L

P = L.pose
add = L.add
c = math.cos
s = math.sin
PI2 = 2.0 * math.pi


class XRig(L.Rig):
    """anim_lib's humanoid kinematics plus keyed extra bones (Prop_ chains: an anchor on its chain, a censer): channels
    "<Prop_x>.p/.l/.t" are rotations relative to the bone's parent in the armature's axes (pitch forward-down +, roll left +,
    turn left +). Cloth_ bones stay at rest for the springs."""

    def __init__(self, arm, keyed=(), local=()):
        super().__init__(arm)
        self.keyed = [b for b in keyed if b in arm.data.bones]
        self.local = set(local)                      # these turn relative to their parent instead (petals on a horn)

    def evaluate(self, flat):
        """Keyed props are WORLD-steered: "<b>.p/.l/.t" turn the bone from its rest direction in the armature's axes,
        whatever its parent does (an anchor's chain hangs plumb from a moving fist unless a clip swings it)."""
        quats, loc = super().evaluate(flat)
        g = flat.get
        arm = self.arm
        C = {"Root": Matrix.Identity(3)}

        def world(b):
            if b in C:
                return C[b]
            pb = arm.data.bones[b]
            par = world(pb.parent.name) if pb.parent else Matrix.Identity(3)
            q = quats.get(b)
            d = (self.R0[b] @ q.to_matrix() @ self.R0[b].inverted()) if q is not None else Matrix.Identity(3)
            C[b] = par @ d
            return C[b]
        for b in self.keyed:
            p, l_, t = g(b + ".p", 0.0), g(b + ".l", 0.0), g(b + ".t", 0.0)
            want = L.rz(t) @ L.ry(l_) @ L.rx(-p)
            par = arm.data.bones[b].parent
            if b in self.local:
                quats[b] = (self.R0[b].inverted() @ want @ self.R0[b]).to_quaternion()
                C[b] = (world(par.name) if par else Matrix.Identity(3)) @ want
                continue
            pc = world(par.name) if par else Matrix.Identity(3)
            d = pc.inverted() @ want
            quats[b] = (self.R0[b].inverted() @ d @ self.R0[b]).to_quaternion()
            C[b] = want
        return quats, loc

    @property
    def bones(self):
        return L.ORDER[1:] + self.keyed


class Clip(L.Clip):
    """anim_lib's clip, plus STEPS: in a clip that is not locomotion, a foot whose keyed place moves is lifted in an arc
    while it moves (no foot ever slides along the ground between two keys), and planted again where it lands."""

    def bake(self, rig):
        nf = self.nframes
        flats = []
        for f in range(nf + 1):
            t = f / L.FPS
            flat = self.sample(t if not (self.loop and f == nf) else 0.0)
            if self.post:
                self.post(t if f < nf else (0.0 if self.loop else t), flat)
            flats.append(flat)
        if "stride" not in self.meta:
            step_lift(flats, loop=self.loop)
        self._lag(flats)
        self.frames = flats
        self.quats, self.locs = [], []
        for flat in flats:
            q, loc = rig.evaluate(flat)
            self.quats.append(q)
            self.locs.append(loc)
        for b in L.ORDER[1:]:
            for f in range(1, len(self.quats)):
                if self.quats[f][b].dot(self.quats[f - 1][b]) < 0.0:
                    self.quats[f][b] = -self.quats[f][b]
        return self


def step_lift(flats, k=0.09, cap=0.14, loop=False):
    """Lift each foot by how fast its keyed ground place is moving (smoothed over a few frames): a planted foot (still)
    stays down, a foot carried 15 cm in a fifth of a second rises about 6 cm on the way."""
    n = len(flats)
    for ft in ("footL", "footR"):
        o = [f.get(ft + ".o", 0.0) for f in flats]
        fw = [f.get(ft + ".f", 0.0) for f in flats]
        sp = [0.0] * n
        m = n - 1 if loop else n                    # a loop's last frame is its first again
        idx = (lambda j: j % m) if loop else (lambda j: min(max(j, 0), n - 1))
        for i in range(n):
            a, b = idx(i - 1), idx(i + 1)
            sp[i] = math.hypot(o[b] - o[a], fw[b] - fw[a]) * L.FPS / 2.0
        lift = []
        for i in range(n):
            w = [sp[idx(j)] for j in range(i - 3, i + 4)]
            lift.append(min(cap, k * (0.6 * max(w) + 0.4 * sum(w) / len(w))))
        for i, f in enumerate(flats):
            if lift[i] > 1e-4:
                f[ft + ".u"] = f.get(ft + ".u", 0.0) + lift[i]


def fix_hemi(rig, clip):
    for b in getattr(rig, "keyed", []):
        for f in range(1, len(clip.quats)):
            if clip.quats[f][b].dot(clip.quats[f - 1][b]) < 0.0:
                clip.quats[f][b] = -clip.quats[f][b]


def write_action(rig, clip, tol=0.0007):
    """anim_lib.write_action for every bone the rig solves (the profile and its keyed props)."""
    arm = rig.arm
    arm.animation_data_create()
    act = bpy.data.actions.new(clip.name)
    arm.animation_data.action = act
    bones = getattr(rig, "bones", L.ORDER[1:])
    for b in bones:
        pb = arm.pose.bones[b]
        pb.rotation_mode = "QUATERNION"
        series = [tuple(q[b]) for q in clip.quats]
        for f in L.reduce_keys(series, tol):
            pb.rotation_quaternion = clip.quats[f][b]
            pb.keyframe_insert("rotation_quaternion", frame=1 + f)
    hb = arm.pose.bones["Hips"]
    for f in L.reduce_keys([tuple(v) for v in clip.locs], tol * 0.7):
        hb.location = clip.locs[f]
        hb.keyframe_insert("location", frame=1 + f)
    for fc in L._fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    act.use_fake_user = True
    track_ = arm.animation_data.nla_tracks.new()
    track_.name = clip.name
    strip = track_.strips.new(clip.name, 1, act)
    strip.name = clip.name
    arm.animation_data.action = None
    for b in bones:
        arm.pose.bones[b].rotation_quaternion = Quaternion()
    hb.location = Vector((0, 0, 0))


def apply_frame(rig, clip, f):
    arm = rig.arm
    for b in getattr(rig, "bones", L.ORDER[1:]):
        pb = arm.pose.bones[b]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = clip.quats[f][b]
    arm.pose.bones["Hips"].location = clip.locs[f]
    bpy.context.view_layer.update()


def smooth01(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def lerp_pose(a, b, k):
    return add(a, L.scale(add(b, L.scale(a, -1.0)), k))


def pose_mats(rig, flat):
    """Armature-space matrices of every bone in a flat pose (Blender's own FK, extra bones included)."""
    q, loc = rig.evaluate(flat)
    arm = rig.arm
    for b in L.ORDER[1:]:
        pb = arm.pose.bones[b]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = q[b]
    arm.pose.bones["Hips"].location = loc
    bpy.context.view_layer.update()
    out = {pb.name: pb.matrix.copy() for pb in arm.pose.bones}
    for b in L.ORDER[1:]:
        arm.pose.bones[b].rotation_quaternion = (1, 0, 0, 0)
    arm.pose.bones["Hips"].location = (0, 0, 0)
    bpy.context.view_layer.update()
    return out


def held(rig, flat, bone):
    """The matrix taking geometry modelled where it is held in pose `flat` (armature space) to where it rests under
    `bone`, so that skinned rigidly to the bone it lands back in the hand whenever the pose is struck."""
    Pm = pose_mats(rig, flat)[bone]
    Rm = rig.arm.data.bones[bone].matrix_local
    return Rm @ Pm.inverted()


# ------------------------------------------------------------------------------------------------------------- gait
def foot_path(ph, G, left):
    """(forward, up, pitch) of one ankle at cycle phase `ph` (in place: the stance foot travels back at the ground speed)."""
    D, Lg = G["duty"], G["L"]
    a = Lg * D * 0.5
    lift = G["lift"]
    toe, heel = G["toe"], G["heel"]
    if ph < D:
        u = ph / D
        fwd = a - 2.0 * a * u
        up = 0.0
        pitch = 0.0
        if u < 0.14:
            pitch = heel * (1.0 - u / 0.14) ** 1.5
            up = 0.07 * s(math.radians(pitch))
        elif u > 0.6:
            k = (u - 0.6) / 0.4
            pitch = -toe * k ** 1.5
            up = 0.12 * s(math.radians(-pitch))
            fwd += 0.12 * (1.0 - c(math.radians(-pitch)))
        return fwd, up, pitch
    u = (ph - D) / (1.0 - D)
    m = -Lg * (1.0 - D) * 0.55
    h00, h10, h01, h11 = 2 * u ** 3 - 3 * u * u + 1, u ** 3 - 2 * u * u + u, -2 * u ** 3 + 3 * u * u, u ** 3 - u * u
    fwd = h00 * (-a) + h10 * m + h01 * a + h11 * m
    up = lift * s(math.pi * u ** 0.78) + 0.12 * s(math.radians(toe)) * max(0.0, 1.0 - u / 0.2)
    pitch = -toe * max(0.0, 1.0 - u / 0.4) + heel * smooth01((u - 0.5) / 0.5)
    return fwd, up, pitch


def gait_post(G, arms=True, extra=None):
    """The gait's procedural channels on top of the authored base: pelvis bob, sway, roll and twist, the spine's counter
    twist, the head steadied, arm swing (unless `arms` is False: a held prop or a raised claw keeps its pose) and the feet."""
    D, T = G["duty"], G["T"]
    bph = D * 0.5

    def post(t, f):
        ph = (t / T) % 1.0
        c1 = c(PI2 * ph)
        cs = c(PI2 * (ph - D * 0.5))
        bounce = -G["bounce"] * 0.5 * (1.0 - c(2 * PI2 * (ph - bph)))
        f["hips.u"] = f.get("hips.u", 0.0) - G["drop"] + bounce
        f["hips.x"] = f.get("hips.x", 0.0) + G["sway"] * cs
        f["Hips.t"] = f.get("Hips.t", 0.0) - G["pt"] * c1
        f["Hips.l"] = f.get("Hips.l", 0.0) + G["roll"] * cs
        f["Spine.t"] = f.get("Spine.t", 0.0) + G["ct"] * 0.35 * c1
        f["Chest.t"] = f.get("Chest.t", 0.0) + G["ct"] * 0.45 * c1
        f["UpperChest.t"] = f.get("UpperChest.t", 0.0) + G["ct"] * 0.35 * c1
        f["Chest.l"] = f.get("Chest.l", 0.0) - 0.7 * G["roll"] * cs
        f["Head.t"] = f.get("Head.t", 0.0) - 0.6 * G["ct"] * c1
        f["Head.l"] = f.get("Head.l", 0.0) - 0.8 * G["roll"] * cs
        f["Head.p"] = f.get("Head.p", 0.0) + 1.2 * s(PI2 * 2 * (ph - bph))
        f["Chest.p"] = f.get("Chest.p", 0.0) + 0.8 * s(PI2 * 2 * ph)
        if arms:
            sw = G["sw"]
            arm_l = c(PI2 * (ph - 0.02))
            for sd, sign in (("Left", -1.0), ("Right", 1.0)):
                if G.get("hold_" + sd):
                    continue
                ac = sign * arm_l
                f[sd + "UpperArm.p"] = f.get(sd + "UpperArm.p", 0.0) + sw * ac
                f[sd + "LowerArm.p"] = f.get(sd + "LowerArm.p", 0.0) + G["ek"] * (0.55 + 0.45 * ac)
        for left in (True, False):
            sd = "L" if left else "R"
            fw, up, pc = foot_path((ph if left else ph + 0.5) % 1.0, G, left)
            key = "foot" + sd
            f[key + ".f"] = f.get(key + ".f", 0.0) + fw
            f[key + ".u"] = f.get(key + ".u", 0.0) + up
            f[key + ".p"] = f.get(key + ".p", 0.0) + pc
        if extra:
            extra(t, ph, f)
    return post


def loco(name, base, G, lag=None, arms=True, extra=None):
    G = dict(G)
    G["T"] = round(G["T"] * L.FPS) / float(L.FPS)
    lag = lag or {"Head": 6.0, "Neck": 8.0, "LeftLowerArm": 8.0, "RightLowerArm": 8.0, "LeftHand": 7.0, "RightHand": 7.0}
    meta = {"loop": True, "stride": G["L"], "cycle": G["T"], "speed": G["L"] / G["T"]}
    return Clip(name, G["T"], [(0.0, base)], loop=True, post=gait_post(G, arms, extra), lag=lag, meta=meta)


def breathe(t, f, rate=0.25, k=1.0):
    """A slow breath on top of any clip: the chest rises, the shoulders lift, the head settles."""
    b = s(PI2 * rate * t)
    f["UpperChest.p"] = f.get("UpperChest.p", 0.0) - 1.6 * k * b
    f["Chest.p"] = f.get("Chest.p", 0.0) - 0.8 * k * b
    f["LeftShoulder.l"] = f.get("LeftShoulder.l", 0.0) + 1.2 * k * b
    f["RightShoulder.l"] = f.get("RightShoulder.l", 0.0) + 1.2 * k * b
    f["Head.p"] = f.get("Head.p", 0.0) + 0.6 * k * b


# -------------------------------------------------------------------------------------------------------- writing
def write(rig, clips):
    scn = bpy.context.scene
    scn.render.fps = L.FPS
    scn.render.fps_base = 1.0
    arm = rig.arm
    if arm.animation_data:
        for t in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(t)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    total = 0
    for clip in clips:
        fix_hemi(rig, clip)
        write_action(rig, clip)
        total += 1
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    return total


# -------------------------------------------------------------------------------------------------------- review
WATCH = ("Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot", "LeftToes", "RightToes")


def track(rig, clip, bones=WATCH, tips=()):
    """World-space (armature space) positions per frame of the bones' heads, and of tips [(bone, local offset)]."""
    arm = rig.arm
    out = {b: [] for b in bones}
    for b, _ in tips:
        out[b + "+tip"] = []
    for f in range(clip.nframes + 1):
        apply_frame(rig, clip, f)
        for b in bones:
            out[b].append(arm.pose.bones[b].head.copy())
        for b, off in tips:
            pb = arm.pose.bones[b]
            out[b + "+tip"].append(pb.matrix @ Vector(off))
    for b in getattr(rig, "bones", L.ORDER[1:]):
        arm.pose.bones[b].rotation_quaternion = (1, 0, 0, 0)
    arm.pose.bones["Hips"].location = (0, 0, 0)
    return out


def analyse(rig, clip, ground=None, tips=(), contact_h=0.012):
    """Per clip, from the solved skeleton every frame (30 fps): peak speed and acceleration of each watched point (m/s,
    m/s^2, body units); JERK, the frame-to-frame change of acceleration (m/s^3): a pop or a snap is a spike of it, so the
    report gives its peak outside the clip's contact frames (a blow's impact is meant to be sharp) with the bone and the
    second; the loop seam (position mismatch last to first frame); and foot slide while planted (a foot within 1.2 cm of
    its lowest and still: its horizontal speed against what the in-place gait asks, 0 for a standing clip)."""
    dt = 1.0 / L.FPS
    tr = track(rig, clip, tips=tips)
    rep = {"clip": clip.name, "len": round(clip.length, 3)}
    speed = clip.meta.get("speed", 0.0)
    cts = clip.meta.get("contact", [])
    cts = cts if isinstance(cts, list) else [cts]
    near_contact = lambda i: any(abs(i * dt - c) <= 3.5 * dt for c in cts)
    worst = (0.0, "", 0.0)
    for b, pts in tr.items():
        n = len(pts)
        ext = ([pts[-2]] + pts + [pts[1]]) if clip.loop else ([pts[0]] + pts + [pts[-1]])
        v = [(ext[i + 2] - ext[i]) / (2 * dt) for i in range(n)]
        a = [(ext[i + 2] - 2 * ext[i + 1] + ext[i]) / (dt * dt) for i in range(n)]
        jerk = [((a[i + 1] - a[i]).length / dt, i) for i in range(n - 1)]
        free = [j for j in jerk if not near_contact(j[1]) and j[1] > 1 and j[1] < n - 3]
        jm = max(free) if free else (0.0, 0)
        rep[b] = {"vmax": round(max(x.length for x in v), 2), "amax": round(max(x.length for x in a), 1), "jerk": round(jm[0])}
        if jm[0] > worst[0]:
            worst = (jm[0], b, jm[1] * dt)
        if clip.loop:
            rep[b]["seam"] = round((pts[-1] - pts[0]).length, 4)
    rep["jerk"] = round(worst[0])
    rep["jerk_at"] = "%s %.2fs" % (worst[1], worst[2])
    slide = 0.0
    for foot in ("LeftFoot", "RightFoot"):
        pts = tr[foot]
        floor = min(p.z for p in pts)
        for i in range(1, len(pts) - 1):
            if all(pts[j].z - floor < contact_h and abs(pts[j + 1].z - pts[j - 1].z) / (2 * dt) < 0.05 for j in (i,)):
                vh = Vector(((pts[i + 1].x - pts[i - 1].x) / (2 * dt), (pts[i + 1].y - pts[i - 1].y) / (2 * dt)))
                slide = max(slide, (vh - Vector((0.0, speed))).length)
    rep["slide"] = round(slide, 3)
    return rep


def summary(rep):
    keys = [k for k in rep if isinstance(rep[k], dict)]
    vmax = max(rep[k]["vmax"] for k in keys)
    amax = max(rep[k]["amax"] for k in keys)
    seam = max((rep[k].get("seam", 0.0) for k in keys), default=0.0)
    return "%-14s len %5.2f  vmax %5.2f m/s  amax %6.1f m/s2  jerk %6d m/s3 (%s)  seam %.4f  slide %.3f" % (
        rep["clip"], rep["len"], vmax, amax, rep["jerk"], rep["jerk_at"], seam, rep["slide"])
