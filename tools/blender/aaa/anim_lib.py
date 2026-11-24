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


def rx(d):
    return Matrix.Rotation(math.radians(d), 3, "X")


def ry(d):
    return Matrix.Rotation(math.radians(d), 3, "Y")


def rz(d):
    return Matrix.Rotation(math.radians(d), 3, "Z")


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
        pole = Vector((sx * (0.12 + g(ft + ".k", 0.0)), -1.0, 0.0)).normalized()
        pv = pole - dn * dn.dot(pole)
        pv = pv.normalized() if pv.length > 1e-6 else Vector((0, -1, 0))
        knee = hip + dn * a + pv * h
        ank = hip + dn * dist
        self.clamp = max(self.clamp, (target - ank).length)
        u1 = (knee - hip).normalized()
        u2 = (ank - knee).normalized()
        c_ul = self._frame(u1, pole) @ self._frame(lr["u1"], pole).inverted()
        c_ll = self._frame(u2, pole) @ self._frame(lr["u2"], pole).inverted()
        yaw = g(ft + ".y", 0.0)
        c_ft = rz(yaw) @ rx(-g(ft + ".p", 0.0))
        c_to = rx(-g(ft + ".b", 0.0))
        for b, c, p in ((ul, c_ul, "Hips"), (ll, c_ll, ul), (fo, c_ft, ll), (to, c_to, fo)):
            C[b] = c
            D[b] = C[p].inverted() @ c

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
        quats = {}
        for b in ORDER:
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
        self.frames = flats
        self.quats, self.locs = [], []
        for flat in flats:
            q, loc = rig.evaluate(flat)
            self.quats.append(q)
            self.locs.append(loc)
        # one hemisphere per bone: the curves never take the long way round
        for b in ORDER[1:]:
            for f in range(1, len(self.quats)):
                if self.quats[f][b].dot(self.quats[f - 1][b]) < 0.0:
                    self.quats[f][b] = -self.quats[f][b]
        return self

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
    matter; every bone keyed at least at both ends so nothing keeps a pose left from the clip before."""
    arm = rig.arm
    arm.animation_data_create()
    act = bpy.data.actions.new(clip.name)
    arm.animation_data.action = act
    nf = clip.nframes
    total = 0
    for b in ORDER[1:]:
        pb = arm.pose.bones[b]
        pb.rotation_mode = "QUATERNION"
        series = [tuple(q[b]) for q in clip.quats]
        for f in reduce_keys(series, tol):
            pb.rotation_quaternion = clip.quats[f][b]
            pb.keyframe_insert("rotation_quaternion", frame=1 + f)
            total += 1
    hb = arm.pose.bones["Hips"]
    for f in reduce_keys([tuple(v) for v in clip.locs], tol * 0.7):
        hb.location = clip.locs[f]
        hb.keyframe_insert("location", frame=1 + f)
    for fc in _fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    act.use_fake_user = True
    track = arm.animation_data.nla_tracks.new()
    track.name = clip.name
    strip = track.strips.new(clip.name, 1, act)
    strip.name = clip.name
    arm.animation_data.action = None
    for b in ORDER[1:]:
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
    for b in ORDER[1:]:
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
