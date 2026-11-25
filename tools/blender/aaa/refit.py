"""A clip of the library (keyed on the UmbralHumanoid library rig, anim_lib.Rig) made a model's own: every frame of the
library's pose drives the model's skeleton, and the result is keyed on that skeleton, so the clip plays on the model
without any retarget in the engine (the model's glb and the clip glb share one skeleton and one rest).

    rf = Refit(lib_rig, model_armature, base_flat)
    out = rf.bake(clip)          # clip baked by lib_rig (anim_lib.Clip.bake): out.quats / out.locs / out.world

How each part is driven (docs/world_aaa/wanderer_clips.md, round 4):
- Pelvis, spine, neck, head, jaw, eyes, shoulders: the library's world rotation of each bone from its rest, applied to
  the model's rest (the two rests are both "standing upright": rest to rest is the correspondence). Frame independent: no
  bone's roll convention enters.
- Hands: an anatomical frame per hand from its own joints (wrist to the middle knuckle; the knuckle line, little to
  index), on both skeletons at rest; the model's hand takes the library's hand frame in the world exactly.
- Arms: two-bone IK onto the library's grips in the world (the right fist where the staff bone is, the left fist where the
  library's left grip is), the elbow on the library's side of the shoulder-wrist line; upper arm and forearm framed by
  their bend plane against the model's own rest bend; the forearm takes 60% of the hand's twist (as the library).
- Fingers: each joint's bend at the model's rest is its pose at the library's BASE curl (the model is modelled holding
  the staff and the lantern's bail); the library's curl opens or closes it in proportion.
- Props: Prop_Staff and Prop_Lantern take the library's world rotation (their rests are the same axes on both).
- Legs: the library's feet in the root's frame, their contact points held still in the world wherever the library has
  them on the ground (the clip's own root path: a loop's travel, a start's or pivot's planned path), then the model's
  foot placed so its own heel or ball (whichever the library's foot is rolling on) sits on the library's, and two-bone IK
  from the model's hip with the library's knee side. Horizontal positions are the library's to the millimetre in the
  root's frame: no scaling (one-shots are planned against the Player's real root path; a scaled step would slide).
"""
import math

from mathutils import Matrix, Quaternion, Vector

from . import anim_lib as L

I3 = Matrix.Identity(3)
FPS = L.FPS
FINGERS = ("Thumb", "Index", "Middle", "Ring", "Little")
SEGS = ("Metacarpal", "Proximal", "Intermediate", "Distal")
HEEL_BACK = 0.05            # the heel point: this far behind the ankle, on the ground (anim_review.Rig.points)
CONTACT = {"heel": (0.0, 0.012), "ball": (0.02, 0.012)}     # rest height, and how far over it a point still touches
RAMP = 4                    # frames a hold's correction eases in before a touchdown and out after a lift


def frame(u, pole):
    """Orthonormal frame (columns): along u, toward pole (projected off u), their cross."""
    return L.Rig._frame(u.normalized(), pole)


def rot2(x, f, deg):
    """A (left, forward) vector turned `deg` degrees to the left (wanderer_anim.rot2)."""
    a = math.radians(deg)
    return x * math.cos(a) + f * math.sin(a), -x * math.sin(a) + f * math.cos(a)


class Out:
    """A baked clip on the model: what anim_lib.write_action and anim_review read."""

    def __init__(self, clip):
        self.name = clip.name
        self.length = clip.length
        self.loop = clip.loop
        self.meta = clip.meta
        self.traj = getattr(clip, "traj", None)
        self.quats, self.locs, self.world = [], [], []
        self.stretch = 0.0         # the most a leg was asked to reach, over its length
        self.reach = 0.0           # the farthest a fist fell short of its grip (m)

    @property
    def nframes(self):
        return int(round(self.length * FPS))


class Refit:
    def __init__(self, lib, arm, base_flat):
        self.lib = lib
        self.arm = arm
        self.order = list(lib.order)
        self.parent = dict(lib.parent)
        bw = arm.data.bones
        missing = [b for b in self.order if b not in bw]
        if missing:
            raise ValueError("the model lacks %s" % missing)
        self.R0 = {b: bw[b].matrix_local.to_3x3() for b in self.order}
        self.H0 = {b: bw[b].head_local.copy() for b in self.order}
        self.T0 = {b: bw[b].tail_local.copy() for b in self.order}
        self.props = [b for b in lib.props]
        # the library's BASE (the idle's first pose): the curls the model's rest hands correspond to
        lib.evaluate(base_flat)
        self.base_curl = {"L": base_flat.get("handL", 0.0), "R": base_flat.get("handR", 0.0)}
        # rest legs: lengths, the knee's side of the hip-ankle line, the foot's points
        self.leg = {}
        for s in ("Left", "Right"):
            ul, ll, fo, to = s + "UpperLeg", s + "LowerLeg", s + "Foot", s + "Toes"
            hip, knee, ank = self.H0[ul], self.H0[ll], self.H0[fo]
            line = (ank - hip).normalized()
            kp = (knee - hip) - line * (knee - hip).dot(line)
            pole0 = kp.normalized() if kp.length > 1e-3 else Vector((0, -1, 0))
            heel = Vector((ank.x, ank.y + HEEL_BACK, 0.0))
            self.leg[s] = {"l1": (knee - hip).length, "l2": (ank - knee).length, "pole0": pole0,
                           "u1": (knee - hip).normalized(), "u2": (ank - knee).normalized(),
                           "heel": heel - ank, "ball": self.H0[to] - ank}
        lb = lib.H0
        self.lib_foot = {}
        for s in ("Left", "Right"):
            fo, to = s + "Foot", s + "Toes"
            ank = lb[fo]
            self.lib_foot[s] = {"heel": Vector((ank.x, ank.y + HEEL_BACK, 0.0)) - ank, "ball": lb[to] - ank}
        # rest arms: lengths and the elbow's bend side (the model is modelled with bent elbows)
        self.arm_rest = {}
        for s in ("Left", "Right"):
            ua, la, h = s + "UpperArm", s + "LowerArm", s + "Hand"
            sh, el, wr = self.H0[ua], self.H0[la], self.H0[h]
            line = (wr - sh).normalized()
            ep = (el - sh) - line * (el - sh).dot(line)
            self.arm_rest[s] = {"l1": (el - sh).length, "l2": (wr - el).length,
                                "pole0": ep.normalized() if ep.length > 1e-3 else Vector((0, 1, 0)),
                                "u1": (el - sh).normalized(), "u2": (wr - el).normalized()}
        # anatomical hand frames at rest (from the joints, not the bones' rolls)
        self.K_hand = {}
        self.grip_off = {}
        for s in ("Left", "Right"):
            a_l = self._hand_frame(lib.H0, s)
            a_w = self._hand_frame(self.H0, s)
            self.K_hand[s] = a_l @ a_w.transposed()       # C_model = C_lib @ K: the model's hand frame = the library's
            self.grip_off[s] = (self.H0[s + "Hand"] + self.H0[s + "MiddleProximal"]) * 0.5 - self.H0[s + "Hand"]
        self.staff_off = self.H0["Prop_Staff"] - self.H0["RightHand"] if "Prop_Staff" in self.props else None
        if self.staff_off is not None:
            self.staff_axis = (self.T0["Prop_Staff"] - self.H0["Prop_Staff"]).normalized()
            self.butt_len = self.H0["Prop_Staff"].z / max(self.staff_axis.z, 0.3)     # his staff's foot is on the ground at rest
        self._phi = 0.0
        self._lift = 0.0
        self._sd = Vector((0, 0, 1))
        self._staff_err = Vector()
        # finger joints: the model's rest bend of each, about its own axis (parent direction to its direction)
        self.bend = {}
        for s in ("Left", "Right"):
            for fg in FINGERS:
                for sg in SEGS:
                    b = s + fg + sg
                    if b not in self.R0:
                        continue
                    p = self.parent[b]
                    dp = (self.T0[p] - self.H0[p]).normalized()
                    if p == s + "Hand":
                        dp = (self.H0[s + "MiddleProximal"] - self.H0[s + "Hand"]).normalized()
                    db = (self.T0[b] - self.H0[b]).normalized()
                    ax = dp.cross(db)
                    ang = math.asin(min(ax.length, 1.0))
                    if dp.dot(db) < 0.0:
                        ang = math.pi - ang
                    self.bend[b] = (ax.normalized() if ax.length > 1e-6 else Vector((1, 0, 0)), ang)
        self.report = {}

    @staticmethod
    def _hand_frame(H, s):
        d = (H[s + "MiddleProximal"] - H[s + "Hand"]).normalized()
        across = H[s + "IndexProximal"] - H[s + "LittleProximal"]
        return frame(d, across)

    # -- the library's pose of a frame, in the world of its root -------------------------------------------------------
    def lib_fk(self, q, loc):
        lib = self.lib
        C = {"Root": I3}
        head = {"Root": lib.H0["Root"].copy()}
        for b in lib.order[1:]:
            p = lib.parent[b]
            R = lib.R0[b]
            D = R @ q[b].to_matrix() @ R.transposed()
            if b == "Hips":
                head[b] = lib.H0[b] + lib.R0["Hips"] @ Vector(loc)
            else:
                head[b] = head[p] + C[p] @ (lib.H0[b] - lib.H0[p])
            C[b] = C[p] @ D
        return C, head

    # -- the clip's root in the world ------------------------------------------------------------------------------------
    @staticmethod
    def _root(clip, t):
        """(x, y, yaw degrees) of the root in Blender's ground plane at clip time t (unwrapped for a loop)."""
        traj = getattr(clip, "traj", None)
        if traj is not None:
            X, F, yaw = traj(t)
            return X, -F, yaw
        if clip.loop:
            tv = clip.meta.get("travel", (0.0, 0.0))
            sp = clip.meta.get("speed", 0.0)
            return tv[0] * sp * t, tv[1] * sp * t, 0.0
        return 0.0, 0.0, 0.0

    def to_world(self, clip, t, p):
        x, y, yaw = self._root(clip, t)
        lx, lf = rot2(p.x, -p.y, yaw)
        return Vector((x + lx, y - lf, p.z))

    def to_root(self, clip, t, w):
        x, y, yaw = self._root(clip, t)
        lx, lf = rot2(w.x - x, -(w.y - y), -yaw)
        return Vector((lx, -lf, w.z))

    # -- holds: a point on the ground stays where it is --------------------------------------------------------------------
    def hold(self, clip, pts, kind):
        """pts: the root-space positions of one foot point per frame (n+1 for a loop, its last = its first). Returns them
        with every stretch on the ground held still in the world (its middle place), eased in and out over RAMP frames."""
        n = len(pts)
        loop = clip.loop
        m = n - 1 if loop else n
        rest, tol = CONTACT[kind]
        down = [pts[i].z <= rest + tol for i in range(m)]
        if not any(down):
            return pts
        if loop and all(down):
            return pts
        # runs of contact (a loop's runs may wrap round its end: unroll from the start of a gap)
        if loop:
            s0 = next(i for i in range(m) if not down[i] and down[i - 1]) if not all(down) else 0
            idx = [(s0 + k) % m for k in range(m)]
            tim = [(s0 + k) / FPS for k in range(m)]
        else:
            idx = list(range(m))
            tim = [i / FPS for i in range(m)]
        W = [self.to_world(clip, tim[k], pts[idx[k]]) for k in range(m)]
        runs = []
        k = 0
        while k < m:
            if down[idx[k]]:
                a = k
                while k + 1 < m and down[idx[k + 1]]:
                    k += 1
                runs.append((a, k))
            k += 1
        corr = [None] * m
        for a, b in runs:
            if b - a < 1:
                continue
            cx = sum(W[j].x for j in range(a, b + 1)) / (b - a + 1)
            cy = sum(W[j].y for j in range(a, b + 1)) / (b - a + 1)
            for j in range(a, b + 1):
                corr[j] = Vector((cx - W[j].x, cy - W[j].y, 0.0))
        held = [j for j in range(m) if corr[j] is not None]
        if not held:
            return pts
        # the gaps: ease from the run before to the run after (a loop's first gap follows its last run)
        out_c = [Vector() for _ in range(m)]
        for j in range(m):
            if corr[j] is not None:
                out_c[j] = corr[j]
                continue
            pa = j - 1
            while pa >= 0 and corr[pa] is None:
                pa -= 1
            nb = j + 1
            while nb < m and corr[nb] is None:
                nb += 1
            ca = corr[pa] if pa >= 0 else None
            cb = corr[nb] if nb < m else None
            if loop:
                if pa < 0:
                    pa = held[-1] - m
                    ca = corr[held[-1]]
                if nb >= m:
                    nb = held[0] + m
                    cb = corr[held[0]]
            gap = nb - pa
            v = Vector()
            if ca is not None and cb is not None and gap <= 2 * RAMP:
                u = (j - pa) / float(gap)
                v = ca.lerp(cb, u * u * (3 - 2 * u))
            else:
                if ca is not None and j - pa < RAMP:
                    u = (j - pa) / float(RAMP)
                    v = v + ca * (1.0 - u * u * (3 - 2 * u))
                if cb is not None and nb - j < RAMP:
                    u = (nb - j) / float(RAMP)
                    v = v + cb * (1.0 - u * u * (3 - 2 * u))
            out_c[j] = v
        res = list(pts)
        for k in range(m):
            w = W[k] + out_c[k]
            res[idx[k]] = self.to_root(clip, tim[k], w)
        if loop:
            res[m] = res[0].copy()
        return res

    # -- one frame -----------------------------------------------------------------------------------------------------
    def solve(self, Cl, hl, flat, feet, out):
        """The model's world deltas C and heads from the library's (Cl, hl), its flat pose and the held foot points."""
        C = {"Root": I3}
        head = {"Root": self.H0["Root"].copy()}
        thips = hl["Hips"] - self.lib.H0["Hips"]
        # trunk, head, shoulders, jaw, eyes: rest to rest
        for b in self.order[1:]:
            kind = L.base_of(b)
            if kind in L.LEG_BONES or kind in L.HANG_BONES or b.startswith("Prop_") or (L.side_of(b) and any(
                    f in kind for f in FINGERS)):
                continue
            p = self.parent[b]
            head[b] = self.H0[b] + thips if b == "Hips" else head[p] + C[p] @ (self.H0[b] - self.H0[p])
            C[b] = Cl[b]
        # legs
        for s in ("Left", "Right"):
            self._leg(s, Cl, hl, C, head, feet[s], out)
        # arms, hands, fingers, props
        for s in ("Right", "Left"):
            self._arm(s, Cl, hl, C, head, flat, out)
        for b in self.props:
            p = self.parent[b]
            head[b] = head[p] + C[p] @ (self.H0[b] - self.H0[p])
            C[b] = C[p] if b in ("Prop_Orb", "Prop_Staff") else Cl[b]
        return C, head

    def _leg(self, s, Cl, hl, C, head, ft, out):
        ul, ll, fo, to = s + "UpperLeg", s + "LowerLeg", s + "Foot", s + "Toes"
        lr = self.leg[s]
        hip = head["Hips"] + C["Hips"] @ (self.H0[ul] - self.H0["Hips"])
        Cf = Cl[fo]
        target = ft["ankle"]
        # the knee: the library's side of its hip-ankle line
        hip_l, knee_l, ank_l = hl[ul], hl[ll], hl[fo]
        dl = (ank_l - hip_l).normalized()
        pv = (knee_l - hip_l) - dl * (knee_l - hip_l).dot(dl)
        if pv.length < 1e-4:
            pv = Cl[ul] @ self.lib_pole0(s)
        pole = pv.normalized()
        l1, l2 = lr["l1"], lr["l2"]
        d = target - hip
        out.stretch = max(out.stretch, d.length / (l1 + l2))
        dist = min(max(d.length, abs(l1 - l2) + 1e-4), (l1 + l2) * 0.9995)
        dn = d.normalized()
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
        h = math.sqrt(max(l1 * l1 - a * a, 0.0))
        pvp = pole - dn * dn.dot(pole)
        pvp = pvp.normalized() if pvp.length > 1e-6 else Vector((0, -1, 0))
        knee = hip + dn * a + pvp * h
        ank = hip + dn * dist
        C[ul] = frame((knee - hip), pvp) @ frame(lr["u1"], lr["pole0"]).transposed()
        C[ll] = frame((ank - knee), pvp) @ frame(lr["u2"], lr["pole0"]).transposed()
        C[fo] = Cf
        C[to] = Cl[to]
        head[ul] = hip
        head[ll] = knee
        head[fo] = ank
        head[to] = ank + Cf @ (self.H0[to] - self.H0[fo])

    def lib_pole0(self, s):
        lb = self.lib
        hip, knee, ank = lb.H0[s + "UpperLeg"], lb.H0[s + "LowerLeg"], lb.H0[s + "Foot"]
        line = (ank - hip).normalized()
        kp = (knee - hip) - line * (knee - hip).dot(line)
        return kp.normalized()

    def _arm(self, s, Cl, hl, C, head, flat, out):
        ua, la, h = s + "UpperArm", s + "LowerArm", s + "Hand"
        ar = self.arm_rest[s]
        sh = head[s + "Shoulder"] + C[s + "Shoulder"] @ (self.H0[ua] - self.H0[s + "Shoulder"])
        lib = self.lib
        # the elbow on the library's side of its shoulder-wrist line
        sh_l, el_l, wr_l = hl[ua], hl[la], hl[h]
        dl = (wr_l - sh_l).normalized()
        pv = (el_l - sh_l) - dl * (el_l - sh_l).dot(dl)
        if pv.length < 1e-3:
            pv = C["UpperChest"] @ Vector(((-0.35 if s == "Right" else 0.35), 0.6, -0.7))
        l1, l2 = ar["l1"], ar["l2"]
        sd = self._sd
        staff = s == "Right" and self.staff_off is not None
        if staff:
            # the fist keeps its own (modelled) hold on the staff, turned round the staff's line so the wrist stays as it
            # is at rest against the forearm; the staff where the library holds it, slid up through the fist where its
            # longer foot would go into the ground
            grip = hl["Prop_Staff"] + sd * self._lift
            Cs = Cl["Prop_Staff"]
            Ch = Cs
        else:
            gw = min(max(flat.get("grab.w", 0.0), 0.0), 1.0)
            # on the staff: where the staff really is (slid up through the right fist, and wherever that fist fell short)
            grip = hl[h] + Cl[h] @ (lib.grip0[s] - lib.H0[h]) + (sd * self._lift + self._staff_err) * gw
            Ch = Cl[h] @ self.K_hand[s]
        for _ in range(4 if staff else 1):
            if staff:
                Ch = Matrix.Rotation(self._phi, 3, sd) @ Cs
                wrist = grip - Ch @ self.staff_off
            else:
                wrist = grip - Ch @ self.grip_off[s]
            d = wrist - sh
            dist = min(max(d.length, abs(l1 - l2) + 1e-4), (l1 + l2) * 0.999)
            dn = d.normalized()
            a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
            hh = math.sqrt(max(l1 * l1 - a * a, 0.0))
            pvp = pv - dn * dn.dot(pv)
            pvp = pvp.normalized() if pvp.length > 1e-6 else Vector((0, 1, 0))
            elbow = sh + dn * a + pvp * hh
            wr = sh + dn * dist
            if staff:
                fa = (wr - elbow).normalized()
                want = Ch @ ar["u2"]
                fp = fa - sd * fa.dot(sd)
                wp = want - sd * want.dot(sd)
                if fp.length > 0.2 and wp.length > 0.2:
                    fp.normalize()
                    wp.normalize()
                    self._phi += math.atan2(wp.cross(fp).dot(sd), wp.dot(fp))
        out.reach = max(out.reach, (wrist - wr).length)
        if staff:
            self._staff_err = wr - wrist                  # the staff goes where the fist could reach
        c_ua = frame(elbow - sh, pvp) @ frame(ar["u1"], ar["pole0"]).transposed()
        c_la = frame(wr - elbow, pvp) @ frame(ar["u2"], ar["pole0"]).transposed()
        c_la = L.Rig._twist_share(c_la, Ch, (wr - elbow).normalized(), 0.6)
        C[ua], C[la], C[h] = c_ua, c_la, Ch
        head[ua], head[la], head[h] = sh, elbow, wr
        # fingers: the model's rest bend scaled by the library's curl over its BASE curl
        k = s[0]
        cb = self.base_curl[k]
        c = flat.get("hand" + k, 0.0)
        r = c / cb if cb > 1e-3 else 1.0
        for fg in FINGERS:
            for sg in SEGS:
                b = s + fg + sg
                if b not in self.R0:
                    continue
                p = self.parent[b]
                ax, ang = self.bend[b]
                if fg == "Thumb":
                    # the thumb's rest angle to the hand is mostly its spread, not a curl: the library's curl change only
                    dd = math.radians(L.THUMB_CURL.get(sg, 0.0)) * (c - cb)
                    dd = max(dd, -ang)
                else:
                    dd = ang * (r - 1.0)                # the rest bend scaled: an open hand is straight, never bent back
                # a rotation about the joint's rest axis (rest world), carried by the parent's delta
                C[b] = C[p] @ Matrix.Rotation(dd, 3, ax)
                head[b] = head[p] + C[p] @ (self.H0[b] - self.H0[p])

    def ankles(self, clip, s, heel, ball, Cf):
        """The model's ankle per frame (root space) for the library's foot points (held) and foot rotations: in the air the
        model's heel or ball (whichever the library's foot is rolling on) is put on the library's; on the ground its own
        heel, then its own ball, never moves in the world (its foot is a little shorter or longer than the library's, so
        matching both of the library's points would slide it); the difference eases out over the swing."""
        lr = self.leg[s]
        n = len(heel)
        loop = clip.loop
        m = n - 1 if loop else n

        def base(i):
            e = heel[i].z - (ball[i].z - CONTACT["ball"][0])
            w = min(max(0.5 + e / 0.02, 0.0), 1.0)
            return heel[i].lerp(ball[i], w) - Cf[i] @ lr["heel"].lerp(lr["ball"], w)
        B = [base(i) for i in range(n)]
        dh = [heel[i].z <= sum(CONTACT["heel"]) for i in range(m)]
        db = [ball[i].z <= sum(CONTACT["ball"]) for i in range(m)]
        down = [dh[i] or db[i] for i in range(m)]
        if clip.meta.get("air") or not any(down) or (loop and all(down)):
            return B
        if loop:
            s0 = next(i for i in range(m) if not down[i] and down[i - 1])
            idx = [(s0 + k) % m for k in range(m)]
            tim = [(s0 + k) / FPS for k in range(m)]
        else:
            idx = list(range(m))
            tim = [i / FPS for i in range(m)]
        corr = [None] * m
        piv = None              # "heel" or "ball": the model's point that holds, and where (world)
        at = None
        prev = None             # the last frame's (ankle in the root's frame, time, foot rotation)
        for k in range(m):
            i = idx[k]
            if not down[i]:
                piv = None
                continue
            # the library's foot rolls on its ball when its heel is the higher (over their rest heights), on its heel when
            # its ball is: the model's foot turns about the same point
            e = heel[i].z - (ball[i].z - CONTACT["ball"][0])
            if piv is None:                                   # a touchdown: onto the library's point
                piv = "heel" if dh[i] and (e <= 0.0 or not db[i]) else "ball"
                at = self.to_world(clip, tim[k], heel[i] if piv == "heel" else ball[i])
            elif ((piv == "heel" and db[i] and (e > 0.002 or not dh[i]))
                  or (piv == "ball" and dh[i] and (e < -0.002 or not db[i]))):
                other = "ball" if piv == "heel" else "heel"   # rolling onto the other: hold it where it is now
                at = self.to_world(clip, prev[1], prev[0] + prev[2] @ lr[other])
                piv = other
            ank_r = self.to_root(clip, tim[k], at) - Cf[i] @ lr[piv]
            corr[k] = self.to_world(clip, tim[k], ank_r) - self.to_world(clip, tim[k], B[i])
            prev = (ank_r, tim[k], Cf[i])
        held = [k for k in range(m) if corr[k] is not None]
        out_c = [Vector() for _ in range(m)]
        for k in range(m):
            if corr[k] is not None:
                out_c[k] = corr[k]
                continue
            pa = k - 1
            while pa >= 0 and corr[pa] is None:
                pa -= 1
            nb = k + 1
            while nb < m and corr[nb] is None:
                nb += 1
            ca = corr[pa] if pa >= 0 else None
            if loop and pa < 0:
                pa, ca = held[-1] - m, corr[held[-1]]
            v = Vector()
            if ca is not None:
                gap = (nb - pa) if (nb < m or loop) else 2 * RAMP
                span = max(min(RAMP, gap // 2), 1)
                if k - pa < span:
                    u = (k - pa) / float(span)
                    v = ca * (1.0 - u * u * (3 - 2 * u))
            out_c[k] = v
        res = list(B)
        for k in range(m):
            i = idx[k]
            res[i] = self.to_root(clip, tim[k], self.to_world(clip, tim[k], B[i]) + out_c[k])
        if loop:
            res[m] = res[0].copy()
        return res

    def staff_lift(self, clip, lib_pose):
        """Metres the staff slides up through the right fist each frame so its foot (longer under the grip than the
        library's) clears the ground (or just touches it where the library plants it): the need per frame, dilated and
        blurred (periodic in a loop), as anim_lib's pelvis fit."""
        n = len(lib_pose)
        if self.staff_off is None:
            return [0.0] * n
        margin = 0.0 if clip.meta.get("butt_ground") else 0.03
        need = []
        for Cl, hl in lib_pose:
            sd = Cl["Prop_Staff"] @ self.staff_axis
            if sd.z < 0.35:                               # held level or pointed down: its foot is nowhere near the ground
                need.append(0.0)
                continue
            bz = hl["Prop_Staff"].z - sd.z * self.butt_len
            need.append(max(margin - bz, 0.0) / sd.z)
        if max(need) < 1e-4:
            return need
        loop = clip.loop
        m = n - 1 if loop else n

        def at(arr, i):
            return arr[i % m] if loop else arr[min(max(i, 0), n - 1)]
        w, sig, rad = 4, 2.0, 6
        dil = [max(at(need, i + j) for j in range(-w, w + 1)) for i in range(n)]
        ker = [math.exp(-0.5 * (j / sig) ** 2) for j in range(-rad, rad + 1)]
        ks = sum(ker)
        out = [max(sum(at(dil, i + j) * ker[j + rad] for j in range(-rad, rad + 1)) / ks, need[i]) for i in range(n)]
        if loop:
            out[n - 1] = out[0]
        return out

    # -- a whole clip --------------------------------------------------------------------------------------------------
    def bake(self, clip):
        out = Out(clip)
        n = len(clip.quats)
        lib_pose = [self.lib_fk(clip.quats[f], clip.locs[f]) for f in range(n)]
        # the library's foot points, held still where they are on the ground
        feet = {}
        for s, k in (("Left", "L"), ("Right", "R")):
            heel, ball = [], []
            for f in range(n):
                Cl, hl = lib_pose[f]
                ank = hl[s + "Foot"]
                heel.append(ank + Cl[s + "Foot"] @ self.lib_foot[s]["heel"])
                ball.append(ank + Cl[s + "Foot"] @ self.lib_foot[s]["ball"])
            if not clip.meta.get("air"):
                heel = self.hold(clip, heel, "heel")
                ball = self.hold(clip, ball, "ball")
            feet[s] = self.ankles(clip, s, heel, ball, [p[0][s + "Foot"] for p in lib_pose])
        lifts = self.staff_lift(clip, lib_pose)
        self._phi = 0.0
        for f in range(n):
            Cl, hl = lib_pose[f]
            self._lift = lifts[f]
            self._sd = (Cl["Prop_Staff"] @ self.staff_axis) if self.staff_off is not None else Vector((0, 0, 1))
            ft = {s: {"ankle": feet[s][f]} for s in ("Left", "Right")}
            C, head = self.solve(Cl, hl, clip.frames[f] if f < len(clip.frames) else clip.frames[-1], ft, out)
            q = {}
            for b in self.order[1:]:
                p = self.parent[b]
                D = C[p].transposed() @ C[b]
                R = self.R0[b]
                q[b] = (R.transposed() @ D @ R).to_quaternion()
            out.quats.append(q)
            out.locs.append(self.R0["Hips"].transposed() @ (head["Hips"] - self.H0["Hips"]))
            out.world.append(self.points(C, head))
        for b in self.order[1:]:
            for f in range(1, n):
                if out.quats[f][b].dot(out.quats[f - 1][b]) < 0.0:
                    out.quats[f][b] = -out.quats[f][b]
        return out

    def points(self, C, head):
        """The model's points for anim_review.measure (root space): pelvis, head, heel/ball/toe/ankle/knee, hands, orb,
        butt, lantern."""
        out = {"hips": head["Hips"].copy(), "head": head["Head"].copy()}
        for s, k in (("Left", "L"), ("Right", "R")):
            fo, to = s + "Foot", s + "Toes"
            out["heel" + k] = head[fo] + C[fo] @ self.leg[s]["heel"]
            out["ball" + k] = head[to].copy()
            out["toe" + k] = head[to] + C[to] @ (self.T0[to] - self.H0[to])
            out["ankle" + k] = head[fo].copy()
            out["knee" + k] = head[s + "LowerLeg"].copy()
            out["hand" + k] = head[s + "Hand"] + C[s + "Hand"] @ self.grip_off[s]
        if "Prop_Orb" in head:
            out["orb"] = head["Prop_Orb"].copy()
            d = C["Prop_Staff"] @ (self.T0["Prop_Staff"] - self.H0["Prop_Staff"]).normalized()
            out["butt"] = head["Prop_Staff"] - d * self.butt_len
        if "Prop_Lantern" in head:
            out["lantern"] = head["Prop_Lantern"] + C["Prop_Lantern"] @ Vector((0, 0, -L.LANTERN_CHAIN))
        return out
