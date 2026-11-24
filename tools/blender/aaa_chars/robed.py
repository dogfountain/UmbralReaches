"""Shared dress for the hooded kinds of the Spitter family (chanter, tollman, quiller's shroud) and the props they hold:
a robe draped from the waist, a fitted tunic with bell sleeves, a hood with a mantle simulated over the shoulders, and
where a fist closes (the shared clips curl the right hand round a carried thing; at rest the hand is open, palm down,
so a carried shaft runs along the thumb, forward, and stands up when the soldier clips raise the forearm)."""
import math

import bpy
import numpy as np
from mathutils import Vector, noise


def J(P):
    import json
    return {k: np.array(v) for k, v in json.loads(bpy.data.objects[P + "_Body"]["joints"]).items()}


def Jv(P):
    return {k: Vector(v) for k, v in J(P).items()}


def grip(P, side="r", down=0.024):
    """The centre of the closed fist at rest: over the knuckles, a little under the open palm."""
    j = Jv(P)
    wrist, knuck, elbow = j[side + "-hand"], j[side + "-finger-3-2"], j[side + "-elbow"]
    a = (knuck - elbow).normalized()
    n = a.cross(Vector((0, 1, 0))) if side == "r" else Vector((0, 1, 0)).cross(a)
    return wrist.lerp(knuck, 0.72) + n.normalized() * down


def arm_s(C, Jd, side):
    """Distance from the arm of `side` and the position along it (0 shoulder, 1 elbow, 2 wrist) for points C."""
    from aaa import live_kit as K
    d1, t1 = K.seg_dist(C, Jd[side + "-shoulder"], Jd[side + "-elbow"])
    d2, t2 = K.seg_dist(C, Jd[side + "-elbow"], Jd[side + "-hand"])
    return np.minimum(d1, d2), np.where(d1 < d2, t1, 1 + t2)


def upper(K, P, name, flare=0.05, droop=0.045, off=0.011, sleeve_end=1.9, collar=-0.03, seed=0.0, tear=True):
    """A tunic fitted over the torso from the hips to the neck, with bell sleeves that widen and droop to the wrist."""
    def side_of(C, Jd):
        dl, sl = arm_s(C, Jd, "l")
        dr, sr = arm_s(C, Jd, "r")
        d = np.minimum(dl, dr)
        s = np.where(dl < dr, sl, sr)
        sx = np.abs(Jd["l-shoulder"][0])
        arm = (d < 0.08) & (np.abs(C[:, 0]) > sx - 0.03)
        return arm, s

    def keep(C, CN, Jd):
        arm, s = side_of(C, Jd)
        torso = (~arm) & (C[:, 2] > Jd["pelvis"][2] - 0.1) & (C[:, 2] < Jd["neck"][2] + collar) & (np.abs(C[:, 0]) < 0.26)
        return torso | (arm & (s < sleeve_end))

    def disp(Pv, N, Jd):
        arm, s = side_of(Pv, Jd)
        w = K.smoothstep(1.15, sleeve_end, s) * arm
        D = K.along(N, off + flare * w)
        D[:, 2] -= droop * w * w
        return D

    def field(p):
        # the sleeve's end torn ragged (cut along a smooth field and frayed by the kit, not whole faces dropped)
        c = np.array(p[:])
        arm, s = side_of(c[None, :], Jd)
        if not (tear and arm[0] and s[0] > sleeve_end - 0.25):
            return 1.0
        n = noise.noise(Vector((c[0] * 22, c[1] * 22, c[2] * 22 + seed))) + 0.15 * noise.noise(Vector((c[0] * 80, c[1] * 80, c[2] * 80)))
        return 0.22 + 1.5 * (sleeve_end - s[0]) - n

    o = K.shell(name, P, keep, disp, thickness=0, smooth=3, sub=0, cuts=1)
    Jd = K.joints(P)
    K.tear_field(o, field, seed=seed, threads=0.25)
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.004
    so.offset = 1.0
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    K.detail(o, "cloth", seed=seed)
    return o


def robe_set(K, P, robe_bottom=0.02, mantle_drop=0.2, seed=0.0, hood=True, hood_kw=None, robe_flare=0.12, tear=0.7,
             robe_relax=0, robe_bending=0.1):
    """Robe from the waist to the ankles, tunic with sleeves, hood, mantle; returns the cloth parts' names."""
    j = J(P)
    waist = j["pelvis"][2] + 0.07
    K.drape(P + "_Robe", P, waist, j["l-ankle"][2] + robe_bottom, margin=0.02, include_arms=False, flare=robe_flare,
            tear=tear, holes=0.35, seed=seed, rings=36, frames=120, relax=robe_relax, bending=robe_bending)
    K.detail(bpy.data.objects[P + "_Robe"], "cloth", seed=seed + 1)
    upper(K, P, P + "_Tunic", seed=seed)
    out = [P + "_Robe", P + "_Tunic"]
    if hood:
        K.hood(P + "_Hood", P, seed=seed, **(hood_kw or {}))
        K.detail(bpy.data.objects[P + "_Hood"], "cloth", 0.0025, seed=seed + 2)
        out.append(P + "_Hood")
    K.drape(P + "_Mantle", P, j["neck"][2] - 0.015, j["l-clavicle"][2] - mantle_drop, margin=0.014, include_arms=True,
            flare=0.04, tear=0.9, holes=0.5, seed=seed + 3, rings=24, segs=64, frames=100, bending=0.2)
    K.detail(bpy.data.objects[P + "_Mantle"], "cloth", seed=seed + 4)
    out.append(P + "_Mantle")
    return out, waist
