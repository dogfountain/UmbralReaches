"""The animation library's machinery: poses, splines, leg IK, follow-through, clean keys, NLA and GLB, for UmbralHumanoid
(tools/blender/aaa/skeleton.py). The clips themselves are tools/blender/aaa_anim.py.

A POSE is a flat dict of numbers, the rest pose being all zeros (the A-pose):

    "<Bone>.p/.l/.t/.r"   pitch, lean, twist (degrees) and roll about the bone's own axis, as DELTAS from rest, composed
                          relative to the parent's frame in the character's axes (so a bone never depends on roll
                          conventions). Up bones (Hips Spine Chest UpperChest Neck Head): p forward bend, l lean to the
                          character's left, t turn left. Hanging bones (UpperArm LowerArm Hand): p swing forward, l out
                          from the body, t turn out. Shoulder: p forward, l up. Jaw: p open. Left and Right take the same
                          signs (the Right is the mirror), so a symmetric pose repeats its numbers.
    "hips.x/.f/.u"        the pelvis' translation: to the left, forward, up (metres at 1.8 m)
    "footL.o/.f/.u/.p"    the ankle's offset from its rest place: out from the body, forward, up (metres), and the foot's
    "footR..."            pitch in degrees (toes up positive); "footL.y" yaw, "footL.k" the knee's outward bias,
                          "footL.b" the toes' own pitch in the world (0: flat on the ground, so a lifted heel bends them)
    "handL/handR"         finger curl 0 (open) to 1 (fist)

IK arms (opt-in, "arms.ik" = 1: the wanderer; the FK arm channels above are then not read):
    "armL.o/.f/.u"        the grip (between the wrist and the middle knuckle) from the shoulder joint, in the upper chest's
    "armR.o/.f/.u"        frame: out from the body, forward, up (metres); two-bone IK places the elbow
    "armL.e", "armR.e"    the elbow swung about the shoulder-to-grip line (degrees, + outward) from its default (back, out, down)
    "staffA.p", "staffA.y" where the staff in the right fist points, in the root's frame: tilted from upright toward the front
                          (degrees; 90 = level ahead, 180 = straight down) along a heading turned to the left by y; the fist
                          closes on it (its index side up the staff) and the forearm takes a share of the turn
    "handL.rw", "handL.o/.f/.u"   (and R) the grip on a point in the root's frame instead (out from the middle, forward,
                          up from the ground), blended in by .rw: a hand on a ledge, the ground, a knee
    "wristL.p/.r"         the left wrist: flexed toward the palm, rolled (thumb out) (degrees)
    "grab.w", "grab.s"    the left hand on the staff: weight 0..1 and where, metres along it from the right grip (- toward the
                          butt), the fist closing round it
Prop rigs (add_prop_bones: Prop_Staff / Prop_Orb / Prop_Lantern after the profile's bones): the staff sits in the right fist
along its grip axis (STAFF_GRIP); the lantern hangs from the left grip, swinging by "lant.x", "lant.y" (the bob's offset
over its chain), which the bake's pendulum fills. Legs: "footL.ky" yaws the knee's pole with the foot, "footL.ty" turns the
toes with it. All of these are opt-in: a pose without the channels solves exactly as before.

The legs are solved by two-bone IK from the ankle offsets every frame, so a foot planted at one place stays there while the
pelvis moves, whatever the body does above.

Everything is authored for the 1.8 m reference rig and plays on any proportions through Godot's humanoid retarget.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from aaa import skeleton  # noqa: E402

FPS = 30
PARENT = dict(skeleton.PROFILE)
ORDER = [b for b, _ in skeleton.PROFILE]
UP_BONES = ("Hips", "Spine", "Chest", "UpperChest", "Neck", "Head")
HANG_BONES = ("UpperArm", "LowerArm", "Hand")
LEG_BONES = ("UpperLeg", "LowerLeg", "Foot", "Toes")
MIRROR = Matrix.Diagonal((-1.0, 1.0, 1.0))
CURL = {"Proximal": 72.0, "Intermediate": 85.0, "Distal": 55.0}     # degrees at a full fist
THUMB_CURL = {"Metacarpal": 20.0, "Proximal": 40.0, "Distal": 45.0}
PROP_BONES = (("Prop_Staff", "RightHand"), ("Prop_Orb", "Prop_Staff"), ("Prop_Lantern", "LeftHand"))
STAFF_ORB = 1.44            # the orb's height over the grip on the wanderer's staff (tools/blender/wanderer_aaa.py)
STAFF_BUTT = 0.66           # the butt's depth under the grip (core/player/wanderer_gen.gd: the shaft runs -0.66 .. 1.15)
LANTERN_DROP = 0.025        # the lantern's bail under the left grip
LANTERN_CHAIN = 0.2         # bail to the lantern's weight: the pendulum's length


def add_prop_bones(arm):
    """The wanderer's prop bones after the profile's, placed as tools/blender/wanderer_aaa.py places them on his model:
    Prop_Staff at the right grip (between the wrist and the middle finger's base) pointing up (the staff stands upright in
    the rest A-pose), Prop_Orb STAFF_ORB up it, Prop_Lantern hanging from the left grip. Clips key them as rotations only
    (the import keeps each model's own grip offset), so the staff and lantern move as the library says on any model."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones

    def grip(s):
        return (eb[s + "Hand"].head + eb[s + "MiddleProximal"].head) * 0.5

    gr, gl = grip("Right"), grip("Left")
    places = {"Prop_Staff": (gr, gr + Vector((0, 0, 0.3))),
              "Prop_Orb": (gr + Vector((0, 0, STAFF_ORB)), gr + Vector((0, 0, STAFF_ORB + 0.1))),
              "Prop_Lantern": (gl + Vector((0, 0, -LANTERN_DROP)), gl + Vector((0, 0, -LANTERN_DROP - 0.12)))}
    for name, parent in PROP_BONES:
        b = eb.new(name)
        b.head, b.tail = places[name]
        b.roll = 0.0
        b.parent = eb[parent]
        b.use_deform = True
    bpy.ops.object.mode_set(mode="OBJECT")


def rx(d):
    return Matrix.Rotation(math.radians(d), 3, "X")


def ry(d):
    return Matrix.Rotation(math.radians(d), 3, "Y")


def rz(d):
    return Matrix.Rotation(math.radians(d), 3, "Z")


STAFF_GRIP = rx(90.0)       # the staff in the fist: its upright rest axis turned onto the hand's index side (forward at rest)


def side_of(name):
    return "Left" if name.startswith("Left") else ("Right" if name.startswith("Right") else "")


def base_of(name):
    s = side_of(name)
    return name[len(s):] if s else name


def pose(**kw):
    """A pose from keywords: Bone=(p, l, t, r), hips=(x, f, u), footL=(o, f, u, p), handL=curl; unnamed channels stay 0."""
    out = {}
    for k, v in kw.items():
        if k == "hips":
            for n, x in zip(("hips.x", "hips.f", "hips.u"), v):
                out[n] = float(x)
        elif k in ("footL", "footR"):
            for n, x in zip(("o", "f", "u", "p", "y", "k", "b"), v):
                out["%s.%s" % (k, n)] = float(x)
        elif k in ("handL", "handR"):
            out[k] = float(v)
        else:
            v = tuple(v) if isinstance(v, (tuple, list)) else (v,)
            for n, x in zip("pltr", v):
                out["%s.%s" % (k, n)] = float(x)
    return out


def add(*poses):
    """The sum of poses (deltas on one another)."""
    out = {}
    for p in poses:
        for k, v in p.items():
            out[k] = out.get(k, 0.0) + v
    return out


def scale(p, k):
    return {n: v * k for n, v in p.items()}


def mirror_pose(p):
    """Left and Right swapped, the lateral signs flipped: the same move on the other side (a left foot's step as a right)."""
    out = {}
    for k, v in p.items():
        if k.startswith("Left"):
            out["Right" + k[4:]] = v
        elif k.startswith("Right"):
            out["Left" + k[5:]] = v
        elif k.startswith("foot") and k[4] in "LR":
            out[("footR" if k[4] == "L" else "footL") + k[5:]] = v
        elif k.startswith("hand") and k[4] in "LR":
            out[("handR" if k[4] == "L" else "handL")] = v
        elif k.startswith("hips.x"):
            out[k] = -v
        elif k.split(".")[0] in UP_BONES and k.endswith((".l", ".t")):
            out[k] = -v
        else:
            out[k] = v
    return out


class Rig:
    """The kinematics of one UmbralHumanoid armature object: poses in, bone quaternions and the pelvis' location out."""

    def __init__(self, arm):
        self.arm = arm
        bones = arm.data.bones
        self.R0 = {b.name: b.matrix_local.to_3x3() for b in bones}
        self.H0 = {b.name: b.head_local.copy() for b in bones}
        self.T0 = {b.name: b.tail_local.copy() for b in bones}
        self._leg_rest = {}
        for s in ("Left", "Right"):
            self._leg_rest[s] = {
                "l1": (self.T0[s + "UpperLeg"] - self.H0[s + "UpperLeg"]).length,
                "l2": (self.T0[s + "LowerLeg"] - self.H0[s + "LowerLeg"]).length,
                "u1": (self.T0[s + "UpperLeg"] - self.H0[s + "UpperLeg"]).normalized(),
                "u2": (self.T0[s + "LowerLeg"] - self.H0[s + "LowerLeg"]).normalized(),
            }
        self.ankle0 = {s: self.T0[s + "LowerLeg"].copy() for s in ("Left", "Right")}
        self.hips0 = self.H0["Hips"].copy()
        self.clamp = 0.0          # the farthest an ankle target was out of the leg's reach in any pose solved (metres)
        self.props = [b for b, _ in PROP_BONES if b in bones]
        self.order = ORDER + self.props
        self.parent = dict(PARENT)
        self.parent.update({b: p for b, p in PROP_BONES})
        if self.props:
            self.grip0 = {s: (self.H0[s + "Hand"] + self.H0[s + "MiddleProximal"]) * 0.5 for s in ("Left", "Right")}
            self.arm_len = {s: ((self.H0[s + "LowerArm"] - self.H0[s + "UpperArm"]).length,
                                (self.H0[s + "Hand"] - self.H0[s + "LowerArm"]).length) for s in ("Left", "Right")}
        self.last = None          # the last evaluate's world joints (C, head) for the bake's pendulum and the checks

    # -- per-bone rotation from the semantic channels -------------------------------------------------------------
    def _semantic(self, b, p, l, t, r):
        kind = base_of(b)
        if kind in UP_BONES:
            d = rz(t) @ ry(l) @ rx(p)
        elif kind in HANG_BONES:
            d = rz(t) @ ry(-l) @ rx(-p)
        elif kind == "Shoulder":
            d = rz(-p) @ ry(-l)
        elif kind == "Jaw":
            d = rx(p)
        else:
            d = Matrix.Identity(3)
        mir = side_of(b) == "Right"
        if r:
            axis = self.R0[b] @ Vector((0, 1, 0))
            if mir:
                axis = MIRROR @ axis
            d = d @ Matrix.Rotation(math.radians(r), 3, axis)
        return MIRROR @ d @ MIRROR if mir else d

    def _finger(self, b, curl):
        """A finger bone curled toward the palm (inward and down from the hand's own direction)."""
        s = side_of(b)
        x = 1.0 if s == "Left" else -1.0
        hand = s + "Hand"
        dv = (self.T0[hand] - self.H0[hand]).normalized()
        nv = Vector((-x * math.sin(math.radians(45)), 0.0, -math.cos(math.radians(45))))
        axis = dv.cross(nv).normalized()
        seg = base_of(b)
        for k, ang in (CURL if "Thumb" not in seg else THUMB_CURL).items():
            if seg.endswith(k):
                return Matrix.Rotation(math.radians(ang * curl), 3, axis)
        return Matrix.Identity(3)

    # -- legs -------------------------------------------------------------------------------------------------------
    @staticmethod
    def _frame(u, pole):
        v = pole - u * u.dot(pole)
        if v.length < 1e-6:
            v = Vector((0, 0, 1)).cross(u)
            if v.length < 1e-6:                      # a bone straight up or down along its pole: any side will do
                v = Vector((1, 0, 0)).cross(u)
        v.normalize()
        w = u.cross(v)
        return Matrix((u, v, w)).transposed()

    def _solve_leg(self, s, flat, C, head, D):
        sx = 1.0 if s == "Left" else -1.0
        ft = "foot" + s[0]
        g = flat.get
        ul, ll, fo, to = s + "UpperLeg", s + "LowerLeg", s + "Foot", s + "Toes"
        hip = head["Hips"] + C["Hips"] @ (self.H0[ul] - self.H0["Hips"])
        target = self.ankle0[s] + Vector((sx * g(ft + ".o", 0.0), -g(ft + ".f", 0.0), g(ft + ".u", 0.0)))
        lr = self._leg_rest[s]
        l1, l2 = lr["l1"], lr["l2"]
        d = target - hip
        dist = min(max(d.length, abs(l1 - l2) + 1e-4), (l1 + l2) * 0.9995)
        dn = d.normalized()
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
        h = math.sqrt(max(l1 * l1 - a * a, 0.0))
        pole0 = pole = Vector((sx * (0.12 + g(ft + ".k", 0.0)), -1.0, 0.0)).normalized()
        ky = g(ft + ".ky", 0.0)
        if ky:
            pole = rz(g(ft + ".y", 0.0) * ky) @ pole
        pv = pole - dn * dn.dot(pole)
        pv = pv.normalized() if pv.length > 1e-6 else Vector((0, -1, 0))
        knee = hip + dn * a + pv * h
        ank = hip + dn * dist
        self.clamp = max(self.clamp, (target - ank).length)
        u1 = (knee - hip).normalized()
        u2 = (ank - knee).normalized()
        c_ul = self._frame(u1, pole) @ self._frame(lr["u1"], pole0).inverted()
        c_ll = self._frame(u2, pole) @ self._frame(lr["u2"], pole0).inverted()
        yaw = g(ft + ".y", 0.0)
        c_ft = rz(yaw) @ rx(-g(ft + ".p", 0.0))
        c_to = rx(-g(ft + ".b", 0.0))
        if g(ft + ".ty", 0.0):
            c_to = rz(yaw * g(ft + ".ty", 0.0)) @ c_to          # the toes turn with the foot (opt-in)
        for b, c, p in ((ul, c_ul, "Hips"), (ll, c_ll, ul), (fo, c_ft, ll), (to, c_to, fo)):
            C[b] = c
            D[b] = C[p].inverted() @ c

    # -- the props and the hands on them ------------------------------------------------------------------------------
    def fk(self, D, thips):
        """World deltas C and heads of every bone (props too) from the local deltas D."""
        I3 = Matrix.Identity(3)
        C = {"Root": I3}
        head = {"Root": self.H0["Root"]}
        for b in self.order[1:]:
            p = self.parent[b]
            if b == "Hips":
                head[b] = self.H0[b] + thips
            else:
                head[b] = head[p] + C[p] @ (self.H0[b] - self.H0[p])
            C[b] = C[p] @ D.get(b, I3)
        return C, head

    @staticmethod
    def _turn(a, b):
        """The shortest rotation taking direction a to direction b (3x3)."""
        return a.normalized().rotation_difference(b.normalized()).to_matrix()

    @staticmethod
    def _part(m, w):
        """A rotation matrix taken `w` of the way from identity."""
        if w >= 0.9999:
            return m
        return Quaternion().slerp(m.to_quaternion(), max(w, 0.0)).to_matrix()

    def staff_dir(self, C):
        return C["RightHand"] @ STAFF_GRIP @ Vector((0, 0, 1))

    # rest frames of the arm chains: the bend's reference is "back" (an A-posed elbow flexing forward points back)
    ARM_POLE0 = Vector((0.0, 1.0, 0.0))

    def _ik2(self, sh, target, l1, l2, pole):
        """Two-bone solve: (elbow, wrist reached, bend direction) for a shoulder, a target and a pole direction."""
        d = target - sh
        dist = min(max(d.length, abs(l1 - l2) + 1e-4), (l1 + l2) * 0.998)
        dn = d.normalized()
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
        h = math.sqrt(max(l1 * l1 - a * a, 0.0))
        pv = pole - dn * dn.dot(pole)
        pv = pv.normalized() if pv.length > 1e-6 else Vector((0, 1, 0))
        elbow = sh + dn * a + pv * h
        wr = sh + dn * dist
        self.reach = max(getattr(self, "reach", 0.0), (target - wr).length)
        return elbow, wr, pv

    def _arm_chain(self, s, sh, elbow, wr, pv):
        """World deltas of the upper arm and forearm that put them on shoulder-elbow-wrist, bent toward pv."""
        ua, la = s + "UpperArm", s + "LowerArm"
        u10 = (self.T0[ua] - self.H0[ua]).normalized()
        u20 = (self.T0[la] - self.H0[la]).normalized()
        p0 = self.ARM_POLE0
        c_ua = self._frame((elbow - sh).normalized(), pv) @ self._frame(u10, p0).inverted()
        c_la = self._frame((wr - elbow).normalized(), pv) @ self._frame(u20, p0).inverted()
        return c_ua, c_la

    def _hand_rest(self, s):
        """The hand's rest frame: along the bone, the index side (forward at rest), and their cross."""
        h = s + "Hand"
        e1 = (self.T0[h] - self.H0[h]).normalized()
        e2 = Vector((0.0, -1.0, 0.0))
        e2 = (e2 - e1 * e1.dot(e2)).normalized()
        return Matrix((e1, e2, e1.cross(e2))).transposed()

    @staticmethod
    def _twist_share(c_parent, c_child, axis, k):
        """Move `k` of the child's turn about `axis` (relative to its parent) into the parent: a forearm pronating with
        the fist, so the wrist only bends. Returns the new parent's world delta."""
        rel = (c_child @ c_parent.inverted()).to_quaternion()
        v = Vector((rel.x, rel.y, rel.z))
        p = axis * v.dot(axis)
        tw = Quaternion((rel.w, p.x, p.y, p.z))
        if tw.magnitude < 1e-8:
            return c_parent
        tw.normalize()
        return Quaternion().slerp(tw, k).to_matrix() @ c_parent

    def _arms(self, flat, D, thips):
        """IK arms: the right fist at its grip target closed on the staff (aimed by staffA), the left at its own target
        (or on the staff, by grab.w), elbows by their poles; D edited in place."""
        g = flat.get
        C, head = self.fk(D, thips)
        cc = C["UpperChest"]
        for s, k, sx in (("Right", "R", -1.0), ("Left", "L", 1.0)):
            sh = head[s + "UpperArm"]
            l1, l2 = self.arm_len[s]
            grip = sh + cc @ Vector((sx * g("arm%s.o" % k, 0.0), -g("arm%s.f" % k, 0.0), g("arm%s.u" % k, -0.5)))
            rw = g("hand%s.rw" % k, 0.0)
            if rw > 1e-4:                                   # a hand on something in the world (a ledge, the ground, a knee)
                at = Vector((sx * g("hand%s.o" % k, 0.0), -g("hand%s.f" % k, 0.0), g("hand%s.u" % k, 0.0)))
                grip = grip.lerp(at, min(rw, 1.0))
            pole = cc @ Vector((sx * 0.35, 0.6, -0.7))
            sd = None
            if s == "Right":
                sd = rz(g("staffA.y", 0.0)) @ rx(g("staffA.p", 0.0)) @ Vector((0, 0, 1))
            else:
                gw = g("grab.w", 0.0)
                if gw > 1e-4:
                    sdr = self.staff_dir(C)
                    gr = head["RightHand"] + C["RightHand"] @ (self.grip0["Right"] - self.H0["RightHand"])
                    on = gr + sdr * g("grab.s", -0.3)
                    grip = grip.lerp(on, min(gw, 1.0))
                    sd = sdr
            e = g("arm%s.e" % k, 0.0)
            off = self.grip0[s] - self.H0[s + "Hand"]
            wrist = grip - (grip - sh).normalized() * off.length
            hand_rest = self._hand_rest(s)
            c_h = None
            for _ in range(3):
                dn = (wrist - sh).normalized()
                pl = Matrix.Rotation(math.radians(e * sx), 3, dn) @ pole if e else pole
                elbow, wr, pv = self._ik2(sh, wrist, l1, l2, pl)
                c_ua, c_la = self._arm_chain(s, sh, elbow, wr, pv)
                fa = (wr - elbow).normalized()
                if sd is not None:
                    # the fist on the staff: the index side up the staff, the hand as near the forearm's line as it allows
                    sdd = sd
                    if s == "Left" and (c_la @ hand_rest.col[1]).dot(sd) < 0.0:
                        sdd = -sd                                   # the nearer end: thumb toward the butt or the orb
                    e1 = fa - sdd * fa.dot(sdd)
                    if e1.length < 0.2:                             # the forearm along the staff: keep the default turn
                        e1 = e1 + (c_la @ hand_rest.col[0]) * 0.2
                    e1.normalize()
                    e1 = (e1 - sdd * e1.dot(sdd)).normalized()
                    new = Matrix((e1, sdd, e1.cross(sdd))).transposed()
                    c_h = new @ hand_rest.inverted()
                    if s == "Left":
                        free = (c_la @ self._wrist(s, g)).to_quaternion()
                        c_h = free.slerp(c_h.to_quaternion(), min(gw, 1.0)).to_matrix()
                else:
                    c_h = c_la @ self._wrist(s, g)
                wrist = grip - c_h @ off
            c_la = self._twist_share(c_la, c_h, fa, 0.6)
            D[s + "UpperArm"] = C[s + "Shoulder"].inverted() @ c_ua
            D[s + "LowerArm"] = c_ua.inverted() @ c_la
            D[s + "Hand"] = c_la.inverted() @ c_h
            C, head = self.fk(D, thips)

    def _wrist(self, s, g):
        """The free wrist's own turn (rest axes): flexed toward the palm by wrist?.p, rolled by wrist?.r."""
        k = s[0]
        p, r = g("wrist%s.p" % k, 0.0), g("wrist%s.r" % k, 0.0)
        if not p and not r:
            return Matrix.Identity(3)
        h = s + "Hand"
        d0 = (self.T0[h] - self.H0[h]).normalized()
        ax = d0.cross(Vector((0, 0, -1))).normalized()
        sx = 1.0 if s == "Left" else -1.0
        return Matrix.Rotation(math.radians(r * sx), 3, d0) @ Matrix.Rotation(math.radians(p), 3, ax)

    def _props(self, flat, D, thips):
        """The staff aimed (the right fist turned onto it), the left hand on it, the lantern hanging: D edited in place."""
        g = flat.get
        if g("arms.ik", 0.0) > 0.5:
            self._arms(flat, D, thips)
        C, head = self.fk(D, thips)
        if "Prop_Staff" in self.props:
            D["Prop_Staff"] = STAFF_GRIP
        if "Prop_Lantern" in self.props:
            lx, ly = g("lant.x", 0.0), g("lant.y", 0.0)
            hang = Vector((lx, ly, -math.sqrt(max(1.0 - lx * lx - ly * ly, 0.05))))
            c_l = self._turn(Vector((0, 0, -1)), hang)
            D["Prop_Lantern"] = C["LeftHand"].inverted() @ c_l
        return D

    def points(self):
        """World points of the last evaluated pose (root space, metres): pelvis, head, the feet's heel, ball and toe tip, the
        grips, and the staff's orb and butt when the rig has them."""
        C, head = self.last
        out = {"hips": head["Hips"].copy(), "head": head["Head"].copy()}
        for s, k in (("Left", "L"), ("Right", "R")):
            fo, to = s + "Foot", s + "Toes"
            heel0 = Vector((self.H0[fo].x, self.H0[fo].y + 0.05, 0.0))
            out["heel" + k] = head[fo] + C[fo] @ (heel0 - self.H0[fo])
            out["ball" + k] = head[to].copy()
            out["toe" + k] = head[to] + C[to] @ (self.T0[to] - self.H0[to])
            out["ankle" + k] = head[fo].copy()
            out["knee" + k] = head[s + "LowerLeg"].copy()
            out["hand" + k] = head[s + "Hand"] + C[s + "Hand"] @ (self.T0[s + "Hand"] - self.H0[s + "Hand"]) * 0.5
        if "Prop_Staff" in self.props:
            g = head["Prop_Staff"]
            d = self.staff_dir(C)
            out["orb"] = g + d * STAFF_ORB
            out["butt"] = g - d * STAFF_BUTT
        if "Prop_Lantern" in self.props:
            out["lantern"] = head["Prop_Lantern"] + C["Prop_Lantern"] @ Vector((0, 0, -LANTERN_CHAIN))
        return out

    # -- the whole body ---------------------------------------------------------------------------------------------
    def evaluate(self, flat):
        """(quats, hips_loc): the pose-bone quaternion of every bone and the Hips' location, from a flat pose."""
        g = flat.get
        D = {}
        for b in ORDER:
            kind = base_of(b)
            if kind in UP_BONES or kind in HANG_BONES or kind in ("Shoulder", "Jaw"):
                v = (g(b + ".p", 0.0), g(b + ".l", 0.0), g(b + ".t", 0.0), g(b + ".r", 0.0))
                if any(v):
                    D[b] = self._semantic(b, *v)
            elif ("Proximal" in kind or "Intermediate" in kind or "Distal" in kind or "Metacarpal" in kind) and side_of(b):
                c = g("hand" + side_of(b)[0], 0.0)
                if c:
                    D[b] = self._finger(b, c)
        thips = Vector((g("hips.x", 0.0), -g("hips.f", 0.0), g("hips.u", 0.0)))
        C = {"Root": Matrix.Identity(3)}
        head = {"Root": self.H0["Root"]}
        for b in ORDER[1:]:
            if base_of(b) in LEG_BONES:
                continue
            p = PARENT[b]
            if b == "Hips":
                head[b] = self.H0[b] + thips
            else:
                head[b] = head[p] + C[p] @ (self.H0[b] - self.H0[p])
            C[b] = C[p] @ D.get(b, Matrix.Identity(3))
        for s in ("Left", "Right"):
            self._solve_leg(s, flat, C, head, D)
        if self.props:
            self._props(flat, D, thips)
        self.last = self.fk(D, thips)
        quats = {}
        for b in self.order:
            if b == "Root":
                continue
            d = D.get(b)
            if d is None:
                quats[b] = Quaternion()
                continue
            basis = self.R0[b].inverted() @ d @ self.R0[b]
            quats[b] = basis.to_quaternion()
        loc = self.R0["Hips"].inverted() @ thips
        return quats, loc


# ------------------------------------------------------------------------------------------------------------------
# time: keys, splines, follow-through
# ------------------------------------------------------------------------------------------------------------------
def _warp(u, mode):
    if mode == "in":                    # accelerates into the key: a blow
        return u * u * (1.0 + 0.6 * (1.0 - u))
    if mode == "snap":
        return u * u * u
    if mode == "out":                   # arrives and settles
        return 1.0 - (1.0 - u) ** 2
    if mode == "lin":
        return u
    return u * u * (3.0 - 2.0 * u)      # "ease": smoothstep between two keys


class Clip:
    """A clip in time: keys [(t, pose, ease)] splined per channel (Catmull-Rom, tangents scaled by `tension`), a loop
    wraps; `post(t, flat)` adds procedural channels (the gait's feet); `lag` {bone: Hz} makes a bone follow through."""

    def __init__(self, name, length, keys, loop=False, post=None, lag=None, tension=0.85, meta=None):
        self.name = name
        self.length = max(2, round(float(length) * FPS)) / float(FPS)        # whole frames: a loop closes exactly
        self.keys = sorted(keys, key=lambda k: k[0])
        self.loop = loop
        self.post = post
        self.lag = lag or {}
        self.tension = tension
        self.meta = dict(meta or {})
        self.frames = []          # the sampled flat poses
        self.quats = []           # [{bone: Quaternion}]
        self.locs = []            # [Vector]
        names = set()
        for _, p, *_ in self.keys:
            names |= set(p)
        self._names = sorted(names)

    @property
    def nframes(self):
        return int(round(self.length * FPS))

    def _extended(self):
        ks = list(self.keys)
        if not self.loop:
            return ks
        L = self.length
        pre = [(ks[-1][0] - L,) + tuple(ks[-1][1:])]
        post = [(ks[0][0] + L,) + tuple(ks[0][1:])]
        if len(ks) > 1:
            post.append((ks[1][0] + L,) + tuple(ks[1][1:]))
        return pre + ks + post

    def sample(self, t):
        ex = getattr(self, "_ext", None)
        if ex is None:
            ex = self._ext = self._extended()
        if self.loop:
            t = t % self.length
        n = len(ex)
        i = 0
        while i + 1 < n and ex[i + 1][0] <= t:
            i += 1
        if i + 1 >= n:
            return dict(ex[i][1])
        j = i + 1
        t0, t1 = ex[i][0], ex[j][0]
        seg = t1 - t0
        u = 0.0 if seg <= 1e-9 else min(max((t - t0) / seg, 0.0), 1.0)
        mode = ex[j][2] if len(ex[j]) > 2 else None
        has_p, has_n = i > 0, j + 1 < n
        out = {}
        for name in self._names:
            y0 = ex[i][1].get(name, 0.0)
            y1 = ex[j][1].get(name, 0.0)
            if mode == "hold":
                out[name] = y0
                continue
            if mode is not None:
                out[name] = y0 + (y1 - y0) * _warp(u, mode)
                continue
            m0 = self.tension * (y1 - ex[i - 1][1].get(name, 0.0)) / max(t1 - ex[i - 1][0], 1e-6) if has_p else 0.0
            m1 = self.tension * (ex[j + 1][1].get(name, 0.0) - y0) / max(ex[j + 1][0] - t0, 1e-6) if has_n else 0.0
            u2, u3 = u * u, u * u * u
            out[name] = ((2 * u3 - 3 * u2 + 1) * y0 + (u3 - 2 * u2 + u) * seg * m0
                         + (-2 * u3 + 3 * u2) * y1 + (u3 - u2) * seg * m1)
        return out

    def bake(self, rig):
        """Sample every frame, add the procedural channels, run the follow-through, solve the rig."""
        nf = self.nframes
        flats = []
        for f in range(nf + 1):
            t = f / FPS
            flat = self.sample(t if not (self.loop and f == nf) else 0.0)
            if self.post:
                self.post(t if f < nf else (0.0 if self.loop else t), flat)
            flats.append(flat)
        self._lag(flats)
        if "Prop_Lantern" in rig.props and self.meta.get("pendulum", True):
            self._pendulum(rig, flats)
        self.frames = flats
        self.quats, self.locs, self.world = [], [], []
        for flat in flats:
            q, loc = rig.evaluate(flat)
            self.quats.append(q)
            self.locs.append(loc)
            self.world.append(rig.points())
        # one hemisphere per bone: the curves never take the long way round
        for b in rig.order[1:]:
            for f in range(1, len(self.quats)):
                if self.quats[f][b].dot(self.quats[f - 1][b]) < 0.0:
                    self.quats[f][b] = -self.quats[f][b]
        return self

    def _pendulum(self, rig, flats):
        """The lantern swings on its bail: a damped pendulum driven by the left grip's acceleration (periodic in a loop)."""
        P = []
        for flat in flats:
            rig.evaluate(flat)
            C, head = rig.last
            P.append(head["LeftHand"] + C["LeftHand"] @ (rig.grip0["Left"] - rig.H0["LeftHand"]))
        n = len(P) - 1
        dt = 1.0 / FPS
        acc = []
        for i in range(n + 1):
            if self.loop:
                a, b = P[(i - 1) % n], P[(i + 1) % n]
            else:
                a, b = P[max(i - 1, 0)], P[min(i + 1, n)]
            acc.append((a + b - 2.0 * P[i]) / (dt * dt))
        w0 = math.sqrt(9.81 / LANTERN_CHAIN)
        z = 0.3                      # the bail is held in a fist: a swing that settles, not a free pendulum
        acc = [a * 0.45 for a in acc]
        dx = dy = vx = vy = 0.0
        out = [(0.0, 0.0)] * (n + 1)
        passes = 7 if self.loop else 1
        for ps in range(passes):
            for i in range(n if self.loop else n + 1):
                ax, ay = acc[i].x, acc[i].y
                for _ in range(8):
                    h = dt / 8.0
                    vx += (-w0 * w0 * dx - 2.0 * z * w0 * vx - ax) * h
                    vy += (-w0 * w0 * dy - 2.0 * z * w0 * vy - ay) * h
                    dx += vx * h
                    dy += vy * h
                out[i] = (dx, dy)
        if self.loop:
            out[n] = out[0]
        for i, f in enumerate(flats):
            x, y = out[i][0] / LANTERN_CHAIN, out[i][1] / LANTERN_CHAIN
            k = math.hypot(x, y)
            if k > 1e-6:                             # a soft limit (no kink where it would pass ~35 degrees)
                q = 0.6 * math.tanh(k / 0.6) / k
                x, y = x * q, y * q
            f["lant.x"] = x
            f["lant.y"] = y

    def _lag(self, flats):
        """Second-order follow-through on a bone's channels (critically-near-damped spring toward the authored value):
        the head trails the chest, a hand trails the forearm, and the spring overshoots a little where the body stops."""
        if not self.lag:
            return
        nf = len(flats) - 1
        dt = 1.0 / FPS
        names = sorted({k for f in flats for k in f})
        for bone, hz in self.lag.items():
            w = 2.0 * math.pi * hz
            z = 0.62
            for name in names:
                if not name.startswith(bone + ".") and name != bone:
                    continue
                src = [f.get(name, 0.0) for f in flats]
                passes = 3 if self.loop else 1
                x, v = src[0], 0.0
                outv = list(src)
                for ps in range(passes):
                    for i in range(nf + 1 if ps == passes - 1 else nf):
                        tgt = src[i]
                        for _ in range(4):
                            h = dt / 4.0
                            v += (w * w * (tgt - x) - 2.0 * z * w * v) * h
                            x += v * h
                        if ps == passes - 1:
                            outv[i] = x
                if self.loop:
                    outv[nf] = outv[0]
                for i, f in enumerate(flats):
                    f[name] = outv[i]


# ------------------------------------------------------------------------------------------------------------------
# keys into Blender
# ------------------------------------------------------------------------------------------------------------------
def reduce_keys(vecs, tol):
    """Indices to keep so linear interpolation between them stays within `tol` of every frame (Ramer-Douglas-Peucker)."""
    n = len(vecs)
    keep = {0, n - 1}
    stack = [(0, n - 1)]
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        worst, wi = 0.0, -1
        for i in range(a + 1, b):
            u = (i - a) / (b - a)
            dev = max(abs(vecs[i][k] - (vecs[a][k] * (1 - u) + vecs[b][k] * u)) for k in range(len(vecs[i])))
            if dev > worst:
                worst, wi = dev, i
        if worst > tol:
            keep.add(wi)
            stack += [(a, wi), (wi, b)]
    return sorted(keep)


def _fcurves(act):
    out = []
    try:
        for layer in act.layers:
            for strip in layer.strips:
                for cb in strip.channelbags:
                    out.extend(cb.fcurves)
    except AttributeError:
        out = list(act.fcurves)
    return out


def write_action(rig, clip, tol=0.0007):
    """The clip as an action on the armature, pushed onto its own NLA track. Linear keys, reduced to the frames that
    matter; every bone keyed at least at both ends so nothing keeps a pose left from the clip before. Keyed from frame 0:
    the glTF exporter writes a key's time as frame / fps, and a clip keyed from frame 1 started at 1/30 s, which the engine
    padded with a copy of its first pose (every clip one frame late, every loop stalled a frame at its seam)."""
    arm = rig.arm
    arm.animation_data_create()
    act = bpy.data.actions.new(clip.name)
    arm.animation_data.action = act
    nf = clip.nframes
    total = 0
    for b in rig.order[1:]:
        pb = arm.pose.bones[b]
        pb.rotation_mode = "QUATERNION"
        series = [tuple(q[b]) for q in clip.quats]
        for f in reduce_keys(series, tol):
            pb.rotation_quaternion = clip.quats[f][b]
            pb.keyframe_insert("rotation_quaternion", frame=f)
            total += 1
    hb = arm.pose.bones["Hips"]
    for f in reduce_keys([tuple(v) for v in clip.locs], tol * 0.7):
        hb.location = clip.locs[f]
        hb.keyframe_insert("location", frame=f)
    for fc in _fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    act.use_fake_user = True
    track = arm.animation_data.nla_tracks.new()
    track.name = clip.name
    strip = track.strips.new(clip.name, 0, act)
    strip.name = clip.name
    arm.animation_data.action = None
    for b in rig.order[1:]:
        arm.pose.bones[b].rotation_quaternion = Quaternion()
    hb.location = Vector((0, 0, 0))
    return total


def export_library(arm, path):
    """The armature alone with its NLA tracks as one animation-only GLB."""
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
                              export_frame_step=1, export_optimize_animation_size=False, export_skins=True,
                              export_def_bones=False, export_apply=False)


# ------------------------------------------------------------------------------------------------------------------
# review: the clips on a mannequin, as contact sheets
# ------------------------------------------------------------------------------------------------------------------
def apply_frame(rig, clip, f):
    arm = rig.arm
    for b in rig.order[1:]:
        pb = arm.pose.bones[b]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = clip.quats[f][b]
    arm.pose.bones["Hips"].location = clip.locs[f]
    bpy.context.view_layer.update()


def render_strip(rig, clip, out_path, frames, view="side", size=(220, 330), cam_dist=7.0):
    """Frames of the clip across one PNG (Workbench, orthographic). view: side (from the character's left), front, three."""
    import numpy as np
    if rig.arm.animation_data:
        rig.arm.animation_data.use_nla = False          # the strips are posed by hand: the NLA would blend every clip in
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    scn.render.resolution_x, scn.render.resolution_y = size
    scn.render.film_transparent = False
    scn.display.shading.light = "STUDIO"
    scn.display.shading.color_type = "MATERIAL"
    scn.display.shading.show_shadows = False
    scn.display.shading.background_type = "VIEWPORT"
    scn.display.shading.background_color = (0.2, 0.22, 0.25)
    scn.render.image_settings.file_format = "PNG"
    cam = scn.camera
    if cam is None:
        cd = bpy.data.cameras.new("cam")
        cam = bpy.data.objects.new("cam", cd)
        scn.collection.objects.link(cam)
        scn.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.4
    ang = {"side": (90, 0, 90), "front": (90, 0, 0), "three": (90, 0, 35)}[view]
    if view == "three":
        cam.location = (math.sin(math.radians(35)) * -cam_dist * -1, -math.cos(math.radians(35)) * cam_dist, 1.0)
        cam.location = (cam_dist * math.sin(math.radians(35)), -cam_dist * math.cos(math.radians(35)), 1.0)
        cam.rotation_euler = (math.radians(90), 0, math.radians(35))
    elif view == "side":
        cam.location = (cam_dist, 0, 1.0)
        cam.rotation_euler = (math.radians(90), 0, math.radians(90))
    else:
        cam.location = (0, -cam_dist, 1.0)
        cam.rotation_euler = (math.radians(90), 0, 0)
    tiles = []
    tmp = out_path + ".tile.png"
    for f in frames:
        apply_frame(rig, clip, f)
        scn.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp, check_existing=False)
        w, h = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
        tiles.append(px)
        bpy.data.images.remove(img)
    os.remove(tmp)
    strip = np.concatenate(tiles, axis=1)
    h, w = strip.shape[:2]
    out = bpy.data.images.new("strip", w, h, alpha=True)
    out.pixels = strip.reshape(-1).tolist()
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)


def write_gd_data(path, data):
    """core/enemy/aaa_clip_data.gd: what the Godot side needs to know about the clips (a script, so it is always packed)."""
    def lit(v):
        if isinstance(v, dict):
            return "{" + ", ".join("%s: %s" % (lit(k), lit(x)) for k, x in v.items()) + "}"
        if isinstance(v, str):
            return '&"%s"' % v if v.replace("_", "").isalnum() else json.dumps(v)
        if isinstance(v, bool):
            return "true" if v else "false"
        if isinstance(v, float):
            return "%.4f" % v
        return str(v)
    lines = ["extends RefCounted", "## Generated by tools/blender/aaa_anim.py: the shared animation library's clip table.",
             "## Per archetype and clip: length (s), loop, and for locomotion the ground speed (m/s of the 1.8 m rig) the",
             "## clip covers, and for blows the time of contact.", "", "const REFERENCE_HIPS := %.4f" % (0.95), "",
             "const CLIPS := " + lit(data), ""]
    with open(path, "w") as fh:
        fh.write("\n".join(lines))
