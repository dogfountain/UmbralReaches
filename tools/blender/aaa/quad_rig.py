"""A quadruped body plan for the AAA cast (25 Nov; the Thornwarden first): its skeleton, a pose language like
anim_lib's (tools/blender/aaa/anim_lib.py) with four-leg IK, gaits, clip baking, keys and the frame-by-frame review.

Skeleton (metres, +Z up, facing -Y, Root at the origin; bones after "Head" are free to add: Cloth_ chains, Prop_):
    Root > Hips > Spine > Chest > Neck0 > Neck1 > Head > Jaw
    Chest > {L,R}Scapula > {L,R}FUpper (humerus) > {L,R}FLower (radius) > {L,R}FCannon > {L,R}FHoof
    Hips  > {L,R}HThigh (femur) > {L,R}HShin (tibia) > {L,R}HCannon > {L,R}HHoof

A POSE is a flat dict of numbers, deltas from rest:
    "<Bone>.p/.l/.t"    pitch (nose down +), roll (to the left +), turn (to the left +) in degrees, about the armature's axes
                        composed down the chain (Hips Spine Chest Neck0 Neck1 Head Jaw, the scapulae)
    "hips.x/.f/.u"      the pelvis moved left, forward, up (metres)
    "<leg>.o/.f/.u"     leg in FL FR HL HR: the hoof's ground point moved out, forward, up from rest (metres)
    "<leg>.c/.h"        the cannon's and the hoof's pitch in degrees (+: their lower end swings back, the leg folding)
The legs are solved every frame (two-bone IK for upper + lower to the joint above the cannon), so a planted hoof stays
planted however the body moves above it.
"""
import math

import bpy
from mathutils import Matrix, Quaternion, Vector

from aaa import anim_lib as L

LEGS = {"FL": ("LScapula", "LFUpper", "LFLower", "LFCannon", "LFHoof", 1.0, +1.0),
        "FR": ("RScapula", "RFUpper", "RFLower", "RFCannon", "RFHoof", -1.0, +1.0),
        "HL": (None, "LHThigh", "LHShin", "LHCannon", "LHHoof", 1.0, -1.0),
        "HR": (None, "RHThigh", "RHShin", "RHCannon", "RHHoof", -1.0, -1.0)}
SPINE = ("Hips", "Spine", "Chest", "Neck0", "Neck1", "Head", "Jaw", "LScapula", "RScapula")
PARENT = {"Root": None, "Hips": "Root", "Spine": "Hips", "Chest": "Spine", "Neck0": "Chest", "Neck1": "Neck0", "Head": "Neck1",
          "Jaw": "Head", "LScapula": "Chest", "RScapula": "Chest",
          "LFUpper": "LScapula", "LFLower": "LFUpper", "LFCannon": "LFLower", "LFHoof": "LFCannon",
          "RFUpper": "RScapula", "RFLower": "RFUpper", "RFCannon": "RFLower", "RFHoof": "RFCannon",
          "LHThigh": "Hips", "LHShin": "LHThigh", "LHCannon": "LHShin", "LHHoof": "LHCannon",
          "RHThigh": "Hips", "RHShin": "RHThigh", "RHCannon": "RHShin", "RHHoof": "RHCannon"}
ORDER = ["Root", "Hips", "Spine", "Chest", "Neck0", "Neck1", "Head", "Jaw", "LScapula", "RScapula",
         "LFUpper", "LFLower", "LFCannon", "LFHoof", "RFUpper", "RFLower", "RFCannon", "RFHoof",
         "LHThigh", "LHShin", "LHCannon", "LHHoof", "RHThigh", "RHShin", "RHCannon", "RHHoof"]


def rx(d):
    return Matrix.Rotation(math.radians(d), 3, "X")


def ry(d):
    return Matrix.Rotation(math.radians(d), 3, "Y")


def rz(d):
    return Matrix.Rotation(math.radians(d), 3, "Z")


def build(joints, name="UmbralQuad"):
    """The armature from joint positions: joints[bone] = (head, tail) Vectors. Returns the object."""
    arm_d = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, arm_d)
    bpy.context.scene.collection.objects.link(arm)
    arm["aaa_rig"] = 1
    bpy.context.view_layer.objects.active = arm
    for x in bpy.context.selected_objects:
        x.select_set(False)
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_d.edit_bones
    for b in ORDER:
        e = eb.new(b)
        h, t = joints[b]
        e.head = Vector(h)
        e.tail = Vector(t)
        if PARENT[b]:
            e.parent = eb[PARENT[b]]
    for e in eb:
        e.use_connect = False
        e.roll = 0.0
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def pose(**kw):
    out = {}
    for k, v in kw.items():
        if k == "hips":
            for n, x in zip(("hips.x", "hips.f", "hips.u"), v):
                out[n] = float(x)
        elif k in LEGS:
            for n, x in zip(("o", "f", "u", "c", "h"), v):
                out["%s.%s" % (k, n)] = float(x)
        else:
            v = tuple(v) if isinstance(v, (tuple, list)) else (v,)
            for n, x in zip("plt", v):
                out["%s.%s" % (k, n)] = float(x)
    return out


class Rig:
    def __init__(self, arm):
        self.arm = arm
        bones = arm.data.bones
        self.R0 = {b.name: b.matrix_local.to_3x3() for b in bones}
        self.H0 = {b.name: b.head_local.copy() for b in bones}
        self.T0 = {b.name: b.tail_local.copy() for b in bones}
        self.order = [b for b in ORDER if b in bones] + [b.name for b in bones if b.name not in ORDER]
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in bones}
        self.clamp = 0.0

    @staticmethod
    def _frame(u, pole):
        v = pole - u * u.dot(pole)
        if v.length < 1e-6:
            v = Vector((0, 0, 1)).cross(u)
        v.normalize()
        w = u.cross(v)
        return Matrix((u, v, w)).transposed()

    def _leg(self, leg, flat, C, head, D):
        sc, up_b, lo_b, ca_b, ho_b, sx, front = LEGS[leg]
        g = flat.get
        top_parent = sc if sc else "Hips"
        top = head[top_parent] + C[top_parent] @ (self.H0[up_b] - self.H0[top_parent])
        ground0 = self.T0[ho_b]
        G = ground0 + Vector((sx * g(leg + ".o", 0.0), -g(leg + ".f", 0.0), g(leg + ".u", 0.0)))
        hv0 = self.T0[ho_b] - self.H0[ho_b]
        cv0 = self.T0[ca_b] - self.H0[ca_b]
        hv = rx(g(leg + ".h", 0.0)) @ hv0           # + swings the lower end back (+Y)
        cv = rx(g(leg + ".c", 0.0)) @ cv0
        fet = G - hv
        hock = fet - cv
        l1 = (self.T0[up_b] - self.H0[up_b]).length
        l2 = (self.T0[lo_b] - self.H0[lo_b]).length
        d = hock - top
        dist = min(max(d.length, abs(l1 - l2) + 1e-4), (l1 + l2) * 0.9995)
        self.clamp = max(self.clamp, d.length - dist)
        dn = d.normalized()
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
        h = math.sqrt(max(l1 * l1 - a * a, 0.0))
        pole = Vector((0.0, 1.0 if front > 0 else -1.0, 0.0))     # the elbow points back, the stifle forward
        # one side of the line whatever way it points: the pole's own share of it changed sides as a folded leg's line passed
        # level, and the elbow flicked from the ground to over the shoulder in one frame (the Thornwarden's mend, 23 Dec)
        pv = Vector((pole.y, 0.0, 0.0)).cross(dn).normalized()
        knee = top + dn * a + pv * h
        joint = top + dn * dist
        u1 = (knee - top).normalized()
        u2 = (joint - knee).normalized()
        r1 = (self.T0[up_b] - self.H0[up_b]).normalized()
        r2 = (self.T0[lo_b] - self.H0[lo_b]).normalized()
        across = Vector((1.0, 0.0, 0.0))                          # (framed on the pole, a bone that swung past it turned over about itself)
        c_up = self._frame(u1, across) @ self._frame(r1, across).inverted()
        c_lo = self._frame(u2, across) @ self._frame(r2, across).inverted()
        c_ca = self._frame(cv.normalized(), across) @ self._frame(cv0.normalized(), across).inverted()
        c_ho = self._frame(hv.normalized(), across) @ self._frame(hv0.normalized(), across).inverted()
        for b, c, p in ((up_b, c_up, top_parent), (lo_b, c_lo, up_b), (ca_b, c_ca, lo_b), (ho_b, c_ho, ca_b)):
            C[b] = c
            D[b] = C[p].inverted() @ c
            head[b] = head[p] + C[p] @ (self.H0[b] - self.H0[p])

    def evaluate(self, flat):
        g = flat.get
        D = {}
        for b in self.order:
            if b in SPINE or b.startswith("Cloth_") or b.startswith("Prop_"):
                v = (g(b + ".p", 0.0), g(b + ".l", 0.0), g(b + ".t", 0.0))
                if any(v):
                    D[b] = rz(v[2]) @ ry(v[1]) @ rx(v[0])
        thips = Vector((g("hips.x", 0.0), -g("hips.f", 0.0), g("hips.u", 0.0)))
        C = {"Root": Matrix.Identity(3)}
        head = {"Root": self.H0["Root"]}
        legb = {x for t in LEGS.values() for x in t[1:5]}
        for b in self.order[1:]:
            if b in legb:
                continue
            p = self.parent[b]
            if p in legb:
                continue          # extra bones under a leg follow it (solved below)
            head[b] = self.H0[b] + thips if b == "Hips" else head[p] + C[p] @ (self.H0[b] - self.H0[p])
            C[b] = C[p] @ D.get(b, Matrix.Identity(3))
        for leg in LEGS:
            self._leg(leg, flat, C, head, D)
        quats = {}
        for b in self.order:
            if b == "Root":
                continue
            d = D.get(b)
            quats[b] = Quaternion() if d is None else (self.R0[b].inverted() @ d @ self.R0[b]).to_quaternion()
        loc = self.R0["Hips"].inverted() @ thips
        return quats, loc


class Clip(L.Clip):
    """anim_lib's clip (keys, splines, follow-through) baked on the quadruped rig."""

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
        for b in rig.order[1:]:
            for f in range(1, len(self.quats)):
                if self.quats[f][b].dot(self.quats[f - 1][b]) < 0.0:
                    self.quats[f][b] = -self.quats[f][b]
        return self


def step_lift(flats, k=0.09, cap=0.14, loop=False):
    """(25 Nov: the strike, the rites and the landing moved a hoof's keyed place along the ground, 0.2-1.3 m/s of slide)
    a hoof whose keyed place moves is lifted by how fast it moves (smoothed over a few frames) and set down where it
    lands: a planted hoof (still) stays down. boss_anim.step_lift for the four legs."""
    n = len(flats)
    m = n - 1 if loop else n                    # a loop's last frame is its first again
    idx = (lambda j: j % m) if loop else (lambda j: min(max(j, 0), n - 1))
    for leg in LEGS:
        o = [f.get(leg + ".o", 0.0) for f in flats]
        fw = [f.get(leg + ".f", 0.0) for f in flats]
        sp = [0.0] * n
        for i in range(n):
            a, b = idx(i - 1), idx(i + 1)
            sp[i] = math.hypot(o[b] - o[a], fw[b] - fw[a]) * L.FPS / 2.0
        for i, f in enumerate(flats):
            w = [sp[idx(j)] for j in range(i - 3, i + 4)]
            lift = min(cap, k * (0.6 * max(w) + 0.4 * sum(w) / len(w)))
            if lift > 1e-4:
                f[leg + ".u"] = f.get(leg + ".u", 0.0) + lift


def write_action(rig, clip, tol=0.0007):
    arm = rig.arm
    arm.animation_data_create()
    act = bpy.data.actions.new(clip.name)
    arm.animation_data.action = act
    for b in rig.order[1:]:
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
    track = arm.animation_data.nla_tracks.new()
    track.name = clip.name
    strip = track.strips.new(clip.name, 1, act)
    strip.name = clip.name
    arm.animation_data.action = None
    for b in rig.order[1:]:
        arm.pose.bones[b].rotation_quaternion = Quaternion()
    hb.location = Vector((0, 0, 0))


def apply_frame(rig, clip, f):
    arm = rig.arm
    for b in rig.order[1:]:
        pb = arm.pose.bones[b]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = clip.quats[f][b]
    arm.pose.bones["Hips"].location = clip.locs[f]
    bpy.context.view_layer.update()


def write(rig, clips):
    scn = bpy.context.scene
    scn.render.fps = L.FPS
    arm = rig.arm
    if arm.animation_data:
        for t in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(t)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for c in clips:
        write_action(rig, c)


# ---------------------------------------------------------------------------------------------------------- gaits
def gait_post(G, extra=None):
    """Four legs on their own phases (G["ph"] = {leg: phase offset}), each hoof's stance running back at the ground speed
    (L / T): the clip stays in place and the hooves never skate. The spine flexes and the head steadies."""
    T, Lg, duty = G["T"], G["L"], G["duty"]

    def hoof(ph, lift):
        a = Lg * duty * 0.5
        if ph < duty:
            u = ph / duty
            return a - 2 * a * u, 0.0, -10.0 * max(0.0, (u - 0.7) / 0.3) ** 1.5, 0.0
        u = (ph - duty) / (1 - duty)
        m = -Lg * (1 - duty) * 0.55
        h00, h10, h01, h11 = 2 * u ** 3 - 3 * u * u + 1, u ** 3 - 2 * u * u + u, -2 * u ** 3 + 3 * u * u, u ** 3 - u * u
        fwd = h00 * (-a) + h10 * m + h01 * a + h11 * m
        up = lift * math.sin(math.pi * u ** 0.85)
        fold = math.sin(math.pi * min(u / 0.7, 1.0))
        return fwd, up, G["fold_c"] * fold, G["fold_h"] * fold

    def post(t, f):
        ph0 = (t / T) % 1.0
        for leg, off in G["ph"].items():
            ph = (ph0 + off) % 1.0
            fw, up, cp, hp = hoof(ph, G["lift_f"] if leg[0] == "F" else G["lift_h"])
            f[leg + ".f"] = f.get(leg + ".f", 0.0) + fw
            f[leg + ".u"] = f.get(leg + ".u", 0.0) + up
            f[leg + ".c"] = f.get(leg + ".c", 0.0) + cp * (1.0 if leg[0] == "F" else -0.6)
            f[leg + ".h"] = f.get(leg + ".h", 0.0) + hp
        w = 2 * math.pi * ph0
        f["hips.u"] = f.get("hips.u", 0.0) + G["bob"] * math.cos(2 * w + G.get("bob_ph", 0.0))
        f["hips.x"] = f.get("hips.x", 0.0) + G["sway"] * math.sin(w)
        f["Hips.l"] = f.get("Hips.l", 0.0) + G["roll"] * math.sin(w)
        f["Hips.t"] = f.get("Hips.t", 0.0) + G["yaw"] * math.sin(w)
        f["Chest.t"] = f.get("Chest.t", 0.0) - G["yaw"] * 1.4 * math.sin(w + 0.4)
        f["Chest.l"] = f.get("Chest.l", 0.0) - G["roll"] * math.sin(w + math.pi * 0.5)
        f["Spine.p"] = f.get("Spine.p", 0.0) + G["flex"] * math.sin(w * G.get("flex_n", 2) + G.get("flex_ph", 0.0))
        f["Neck0.p"] = f.get("Neck0.p", 0.0) - G["nod"] * math.cos(2 * w + 0.6)
        f["Head.p"] = f.get("Head.p", 0.0) + G["nod"] * 0.8 * math.cos(2 * w + 0.9)
        f["Head.t"] = f.get("Head.t", 0.0) + G["yaw"] * 1.2 * math.sin(w + 0.4)
        if extra:
            extra(t, ph0, f)
    return post


def loco(name, base, G, lag=None, extra=None):
    G = dict(G)
    G["T"] = round(G["T"] * L.FPS) / float(L.FPS)
    meta = {"loop": True, "stride": G["L"], "cycle": G["T"], "speed": G["L"] / G["T"]}
    return Clip(name, G["T"], [(0.0, base)], loop=True, post=gait_post(G, extra), lag=lag or {"Head": 5.0, "Neck1": 6.0},
                meta=meta)


# ---------------------------------------------------------------------------------------------------------- review
HOOVES = ("LFHoof", "RFHoof", "LHHoof", "RHHoof")


def analyse(rig, clip, extra=("Head", "Hips", "Chest", "Jaw"), contact_h=0.03):
    """As boss_anim.analyse, for the four hooves (their tails, the ground points) and the body."""
    dt = 1.0 / L.FPS
    arm = rig.arm
    tr = {b: [] for b in HOOVES + tuple(extra)}
    for f in range(clip.nframes + 1):
        apply_frame(rig, clip, f)
        for b in tr:
            pb = arm.pose.bones[b]
            tr[b].append((pb.tail if b in HOOVES else pb.head).copy())
    for b in rig.order[1:]:
        arm.pose.bones[b].rotation_quaternion = (1, 0, 0, 0)
    arm.pose.bones["Hips"].location = (0, 0, 0)
    rep = {"clip": clip.name, "len": round(clip.length, 3)}
    cts = clip.meta.get("contact", [])
    cts = cts if isinstance(cts, list) else [cts]
    worst = (0.0, "", 0.0)
    for b, pts in tr.items():
        n = len(pts)
        ext = ([pts[-2]] + pts + [pts[1]]) if clip.loop else ([pts[0]] + pts + [pts[-1]])
        v = [(ext[i + 2] - ext[i]) / (2 * dt) for i in range(n)]
        a = [(ext[i + 2] - 2 * ext[i + 1] + ext[i]) / (dt * dt) for i in range(n)]
        jerk = [((a[i + 1] - a[i]).length / dt, i) for i in range(n - 1)
                if 1 < i < n - 3 and not any(abs(i * dt - c) <= 3.5 * dt for c in cts)]
        jm = max(jerk) if jerk else (0.0, 0)
        rep[b] = {"vmax": round(max(x.length for x in v), 2), "amax": round(max(x.length for x in a), 1), "jerk": round(jm[0])}
        if jm[0] > worst[0]:
            worst = (jm[0], b, jm[1] * dt)
        if clip.loop:
            rep[b]["seam"] = round((pts[-1] - pts[0]).length, 4)
    rep["jerk"] = round(worst[0])
    rep["jerk_at"] = "%s %.2fs" % (worst[1], worst[2])
    speed = clip.meta.get("speed", 0.0)
    slide = 0.0
    for b in HOOVES:
        pts = tr[b]
        floor = min(p.z for p in pts)
        for i in range(1, len(pts) - 1):
            if all(pts[j].z - floor < contact_h for j in (i - 1, i, i + 1)):
                vh = Vector(((pts[i + 1].x - pts[i - 1].x) / (2 * dt), (pts[i + 1].y - pts[i - 1].y) / (2 * dt)))
                slide = max(slide, (vh - Vector((0.0, speed))).length)
    rep["slide"] = round(slide, 3)
    return rep
