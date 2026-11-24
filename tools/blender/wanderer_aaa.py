"""The wanderer, AAA: art/blender/wanderer.blend's garments on a real body, bound to UmbralHumanoid (docs/world_aaa/wanderer.md).

    tools/blender/run_guarded.sh blender -b --python tools/blender/wanderer_aaa.py -- --stage body
    stages (each opens art/blender/aaa_wanderer.blend, does its part, saves): body, fit, garments, rig, weights, game, bake, export, review

body      MakeHuman body (kit), shaped lean and adult, legs shortened to the wanderer's hip height, joints saved
fit       the old garments appended from wanderer.blend, arms re-posed to the A-pose rest, hands and head fitted
Everything is named WA_<part>. The old blend is read, never changed.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "aaa_chars"))
from aaa import live_kit as K  # noqa: E402

P = "WA"
BLEND = os.path.join(ROOT, "art", "blender", "aaa_wanderer.blend")
OLD = os.path.join(ROOT, "art", "blender", "wanderer.blend")
MACRO = {"gender": 0.9, "age": 0.55, "muscle": 0.35, "weight": 0.35, "height": 0.5, "proportions": 0.5}
TARGETS = {
    "neck/measure-neck-circ-decr": 0.3, "chin/chin-prominent-incr": 0.2, "nose/nose-point-down": 0.2,
    "cheek/l-cheek-bones-incr": 0.4, "cheek/r-cheek-bones-incr": 0.4, "forehead/forehead-temple-decr": 0.3,
}
# the wanderer's rest (wanderer.blend, metres): hip, knee, ankle heights; head top under the hood
HIP_Z = 0.80
SHOULDER_Z = 1.43
HEAD_Z = 1.60


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"stage": "body"}
    for i, x in enumerate(a):
        if x.startswith("--") and i + 1 < len(a):
            o[x[2:]] = a[i + 1]
    return o


def _verts(ob):
    n = len(ob.data.vertices)
    A = np.empty(n * 3)
    ob.data.vertices.foreach_get("co", A)
    return A.reshape(-1, 3)


def _set(ob, A):
    ob.data.vertices.foreach_set("co", A.ravel())
    ob.data.update()


def stage_body():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = K.body(P, MACRO, TARGETS)
    A = _verts(body)
    J = {k: np.array(v) for k, v in json.loads(body["joints"]).items()}
    print("WA body height", A[:, 2].max(), "pelvis", J["pelvis"], "knee", J["l-knee"], "ankle", J["l-ankle"], "head", J["head"], "head-2", J["head-2"])
    print("WA body x", A[:, 0].min(), A[:, 0].max(), "y", A[:, 1].min(), A[:, 1].max())
    _squash(body)
    A = _verts(body)
    print("WA fitted height", A[:, 2].max())


def _squash(body):
    """Fit the body to the wanderer's proportions (long coat torso, shorter legs, big hooded head) with a piecewise-linear
    z warp (pelvis -> HIP_Z, shoulders -> SHOULDER_Z, head joint -> HEAD_Z; the head above keeps its size). Mesh and joint
    landmarks move together."""
    J = {k: np.array(v) for k, v in json.loads(body["joints"]).items()}
    A = _verts(body)
    top = float(A[:, 2].max())
    src = [0.0, float(J["pelvis"][2]), float(J["l-shoulder"][2]), float(J["head"][2]), top]
    dst = [0.0, HIP_Z, SHOULDER_Z, HEAD_Z, HEAD_Z + (top - src[3])]

    def warp(z):
        return np.interp(z, src, dst, right=None) + np.where(z > top, z - top, 0.0)

    A[:, 2] = warp(A[:, 2])
    for key in J:
        J[key][2] = float(warp(J[key][2]))
    _set(body, A)
    body["joints"] = json.dumps({k: list(map(float, v)) for k, v in J.items()})


PARTS = {"coat": "Coat", "mantle": "Mantle", "hood": "Hood", "tail": "Tail", "gear": "Gear", "satchel": "Satchel", "staff": "Staff",
         "orb": "Orb", "lantern": "Lantern", "sleeve": "Sleeve", "bell": "Bell", "glove_l": "GloveL", "glove_r": "GloveR",
         "boot": "Boot", "thigh": "Thigh", "shin": "Shin"}
SIDED = {"sleeve", "bell", "boot", "thigh", "shin"}
ROT180 = Matrix.Rotation(math.pi, 4, "Z")     # the old model faces +Y (Godot -Z); the kit's faces -Y


def stage_fit():
    stage_body()
    body = bpy.data.objects[P + "_Body"]
    with bpy.data.libraries.load(OLD, link=False) as (src, dst):
        dst.objects = list(src.objects)
    for o in dst.objects:
        if o:
            bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    old = [o for o in dst.objects if o and o.type == "MESH"]
    for o in old:
        part = o["part"]
        M = ROT180 @ o.matrix_world
        me = o.data.copy()
        me.transform(M)
        name = PARTS[part]
        if part in SIDED:
            cx = float(np.mean([v.co.x for v in me.vertices]))
            name += "L" if cx > 0 else "R"
        ob = bpy.data.objects.new(P + "_" + name, me)
        bpy.context.scene.collection.objects.link(ob)
        if M.determinant() < 0:
            me.flip_normals()
        if "custom_normal" in me.attributes:         # the glTF's custom normals are not rotated with the mesh: recompute
            me.attributes.remove(me.attributes["custom_normal"])
        for pl in me.polygons:
            pl.use_smooth = True
        ob["part"] = part
    for o in dst.objects:
        if o:
            bpy.data.objects.remove(o, do_unlink=True)
    _pose_arms(body)
    _extras(body)
    print("WA fit parts", sorted(o.name for o in bpy.data.objects))


def _align(old_a, old_dir, new_a, new_dir):
    """rigid transform taking old_a -> new_a and the direction old_dir onto new_dir (minimal rotation)"""
    q = Vector(old_dir).normalized().rotation_difference(Vector(new_dir).normalized())
    return Matrix.Translation(new_a) @ q.to_matrix().to_4x4() @ Matrix.Translation(-Vector(old_a))


def _pose_arms(body):
    """Re-pose the hanging sleeves, bells and gloves to the body's A-pose arms (rigid per segment, about the joints)."""
    Jn = {k: Vector(v) for k, v in json.loads(body["joints"]).items()}
    for s, sd, x in (("L", "l", 1.0), ("R", "r", -1.0)):
        sh, el, wr, fi = Jn[sd + "-shoulder"], Jn[sd + "-elbow"], Jn[sd + "-hand"], Jn[sd + "-finger-3-1"]
        for part, a, b in (("Sleeve" + s, sh, el), ("Bell" + s, el, wr), ("Glove" + s, wr, fi)):
            ob = bpy.data.objects[P + "_" + part]
            oldj = {"Sleeve": (x * 0.24, 0.0, 1.415), "Bell": (x * 0.24, 0.0, 1.095), "Glove": (x * 0.24, 0.0, 0.795)}[part[:-1]]
            ob.data.transform(_align(oldj, (0, 0, -1), a, b - a))


def _shell(body, keep, offset, thick, name):
    """A garment shell cut from the body's surface: the faces whose vertices all pass keep(co), lifted `offset` along
    the normals and given `thick` (solidified for real)."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(keep(v.co) for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * offset
    ob = K._obj(name, bm)
    so = ob.modifiers.new("solid", "SOLIDIFY")
    so.thickness = thick
    so.offset = 1.0
    K._apply_mod(ob, so)
    return ob


def _extras(body):
    """Tunic over the torso, leather glove shells on the hands (fingers and all), eyes, the staff and lantern put in the hands."""
    Jn = {k: Vector(v) for k, v in json.loads(body["joints"]).items()}
    _shell(body, lambda c: 0.70 < c.z < 1.53 and abs(c.x) < 0.19, 0.012, 0.006, P + "_Tunic")
    for s, sd in (("L", "l"), ("R", "r")):
        wr, fi = Jn[sd + "-hand"], Jn[sd + "-finger-3-1"]
        d = (fi - wr).normalized()
        old = bpy.data.objects.get(P + "_Glove" + s)
        if old:
            bpy.data.objects.remove(old, do_unlink=True)
        _shell(body, lambda c, wr=wr, d=d: (c - wr).dot(d) > -0.012 and ((c - wr) - d * (c - wr).dot(d)).length < 0.13
               and abs(c.x) > 0.3, 0.0035, 0.0028, P + "_Glove" + s)
    K.eyes(P)
    # staff: grip axis through the right hand; orb with it. lantern: bail top at the left hand
    sv = _verts(bpy.data.objects[P + "_Staff"])
    grip = sv[(sv[:, 2] > 0.75) & (sv[:, 2] < 0.85)]
    gx, gy = float(grip[:, 0].mean()), float(grip[:, 1].mean())
    H = (Jn["r-hand"] + Jn["r-finger-3-1"]) / 2
    shift = Vector((H.x - gx, H.y - gy, H.z - 0.795))
    for n in ("Staff", "Orb"):
        bpy.data.objects[P + "_" + n].data.transform(Matrix.Translation(shift))
    lv = _verts(bpy.data.objects[P + "_Lantern"])
    HL = (Jn["l-hand"] + Jn["l-finger-3-1"]) / 2
    top = lv[:, 2].max()
    cx, cy = float(lv[:, 0].mean()), float(lv[:, 1].mean())
    bpy.data.objects[P + "_Lantern"].data.transform(Matrix.Translation((HL.x - cx, HL.y - cy, HL.z - 0.025 - top)))
    body["grip_r"] = list(H)
    body["grip_l"] = list(HL)


# ------------------------------------------------------------------------------------------------------ rig and weights
CLOTH_PARTS = ["Tunic", "Coat", "Mantle", "Hood", "Tail", "SleeveL", "SleeveR", "BellL", "BellR", "Gear", "ThighL", "ThighR",
               "ShinL", "ShinR", "GloveL", "GloveR"]


def _sm(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def _wread(ob):
    names = {g.index: g.name for g in ob.vertex_groups}
    return [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-4} for v in ob.data.vertices]


def _wwrite(ob, W):
    ob.vertex_groups.clear()
    groups = {}
    for i, w in enumerate(W):
        items = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(v for _, v in items) or 1.0
        for k, v in items:
            g = groups.get(k)
            if g is None:
                g = groups[k] = ob.vertex_groups.new(name=k)
            g.add([i], v / tot, "REPLACE")


def _chain_pts(surface, J, fam, k, theta, zs, r_scale=0.92):
    """points of a hanging chain on a surface (verts array) at angle theta (0 = front -Y, + toward +X) and heights zs"""
    pts = []
    for z in zs:
        zq = float(np.clip(z, surface[:, 2].min() + 0.03, surface[:, 2].max() - 0.03))     # below the hem: the hem's radius
        sel = surface[np.abs(surface[:, 2] - zq) < 0.04]
        ang = np.arctan2(sel[:, 0], -(sel[:, 1] - J["cy"]))
        d = np.abs((ang - theta + math.pi) % (2 * math.pi) - math.pi)
        s = sel[d < 0.22]
        if len(s) == 0:
            s = sel[np.argsort(d)[:6]]
        c = s.mean(0)
        pts.append(Vector((J["cx"] + (c[0] - J["cx"]) * r_scale, J["cy"] + (c[1] - J["cy"]) * r_scale, z)))
    return pts


ROBE_Z = [0.78, 0.52, 0.28, 0.06]
CLOAK_Z = [1.42, 1.30, 1.18, 1.06]


def _hat(z, joints):
    """weights of the segments of a chain whose joints are at heights `joints` (descending): hat functions on the segment
    middles; above the first / below the last segment everything is its."""
    n = len(joints) - 1
    mids = [(joints[i] + joints[i + 1]) / 2 for i in range(n)]
    if z >= mids[0]:
        return {0: 1.0}
    if z <= mids[-1]:
        return {n - 1: 1.0}
    for i in range(n - 1):
        if mids[i] >= z >= mids[i + 1]:
            u = (mids[i] - z) / (mids[i] - mids[i + 1])
            return {i: 1 - u, i + 1: u}
    return {n - 1: 1.0}


def stage_rig():
    """UmbralHumanoid on the body's joints, body + garments skinned, Prop_ and Cloth_ bones added, skirt/cloak/sleeve weights."""
    body = bpy.data.objects[P + "_Body"]
    arm = K.rig(P)
    parts = [P + "_" + n for n in CLOTH_PARTS]
    rigid = {P + "_Eyes": K.eye_bone}
    K.bind(P, parts, rigid)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    gr, gl = Vector(body["grip_r"]), Vector(body["grip_l"])
    J = {"cx": 0.0, "cy": -0.01}
    coat_v = _verts(bpy.data.objects[P + "_Coat"])
    mant_v = _verts(bpy.data.objects[P + "_Mantle"])
    chains = {}      # family -> list of (bones, parent)

    def add_chain(fam, k, parent, pts):
        names = []
        prev = eb[parent]
        for i in range(len(pts) - 1):
            b = eb.new("Cloth_%s_%d_%d" % (fam, k, i))
            b.head, b.tail = pts[i], pts[i + 1]
            b.parent = prev
            b.use_connect = i > 0
            b.use_deform = True
            prev = b
            names.append(b.name)
        chains.setdefault(fam, []).append((names, pts))

    def add_bone(name, parent, head, tail):
        b = eb.new(name)
        b.head, b.tail = head, tail
        b.parent = eb[parent]
        b.use_deform = True
        return b

    add_bone("Prop_Staff", "RightHand", gr, gr + Vector((0, 0, 0.3)))
    add_bone("Prop_Orb", "Prop_Staff", Vector((gr.x, gr.y, 2.235 + (gr.z - 0.795))), Vector((gr.x, gr.y, 2.335 + (gr.z - 0.795))))
    lt = gl + Vector((0, 0, -0.025))
    add_bone("Prop_Lantern", "LeftHand", lt, lt + Vector((0, 0, -0.12)))
    ROBE_TH = [math.radians(22.5 + 45 * k) for k in range(8)]
    ROBE_TH = [t if t < math.pi else t - 2 * math.pi for t in ROBE_TH]
    for k, th in enumerate(ROBE_TH):
        add_chain("robe", k, "Hips", _chain_pts(coat_v, J, "robe", k, th, ROBE_Z))
    CLOAK_TH = [math.pi, math.pi - 1.26, -math.pi + 1.26, 0.63, -0.63]
    for k, th in enumerate(CLOAK_TH):
        add_chain("cloak", k, "UpperChest", _chain_pts(mant_v, J, "cloak", k, th, CLOAK_Z, 0.96))
    tv = _verts(bpy.data.objects[P + "_Tail"])
    zt = np.linspace(tv[:, 2].max(), tv[:, 2].min(), 4)
    tp = []
    for z in zt:
        s = tv[np.abs(tv[:, 2] - z) < 0.03]
        tp.append(Vector(s.mean(0)))
    add_chain("hood", 0, "Head", tp)
    Jn = {k: Vector(v) for k, v in json.loads(body["joints"]).items()}
    for s, sd in (("L", "l"), ("R", "r")):
        el, wr = Jn[sd + "-elbow"], Jn[sd + "-hand"]
        d = wr - el
        add_chain("sleeve" + s, 0, s_name(s) + "LowerArm", [el + d * t for t in (0.55, 0.85, 1.12)])
    for k, xs in enumerate((-0.07, 0.07)):
        add_chain("belt", k, "Hips", [Vector((xs, -0.19, 0.93)), Vector((xs, -0.2, 0.83)), Vector((xs, -0.2, 0.73))])
    lv = _verts(bpy.data.objects[P + "_Lantern"])
    add_chain("lantern", 0, "Prop_Lantern", [Vector((lt.x, lt.y, lt.z - 0.02)), Vector((lt.x, lt.y, lv[:, 2].min() + 0.1)), Vector((lt.x, lt.y, lv[:, 2].min()))])
    bpy.ops.object.mode_set(mode="OBJECT")
    # weights ------------------------------------------------------------------------------------------------
    _skirt_weights(coat_v, chains["robe"])
    _cloak_weights(mant_v, chains["cloak"])
    _hood_weights(chains["hood"][0])
    for s in ("L", "R"):
        _sleeve_weights(s, Jn, chains["sleeve" + s][0])
    _belt_weights(chains["belt"])
    _prop_weights(chains["lantern"][0])
    _boot_weights()
    print("WA rig bones", len(arm.data.bones))


def s_name(s):
    return "Left" if s == "L" else "Right"


def _skirt_weights(cv, robe):
    ob = bpy.data.objects[P + "_Coat"]
    W = _wread(ob)
    A = _verts(ob)
    ths = [(math.radians(22.5 + 45 * k) + math.pi) % (2 * math.pi) - math.pi for k in range(8)]
    for i, p in enumerate(A):
        x, y, z = p
        b = _sm((0.88 - z) / 0.08)
        if b <= 0.0:
            continue
        legL = _sm((x + 0.045) / 0.09)
        legshare = _sm((0.80 - z) / 0.16) * (1.0 if y < -0.02 else 0.65)
        up = 1 - _sm((0.44 - z) / 0.14)
        parent = {"Hips": 1 - legshare}
        for side, wv in (("Left", legL), ("Right", 1 - legL)):
            parent[side + "UpperLeg"] = legshare * wv * up
            parent[side + "LowerLeg"] = legshare * wv * (1 - up)
        s = _sm((0.78 - z) / 0.40) * (0.55 + 0.33 * _sm((y + 0.03) / 0.15))     # the front follows the knees more, the train hangs free
        new = {k: v * (1 - s) for k, v in parent.items()}
        ang = math.atan2(x, -(y + 0.01))
        gw = []
        for th in ths:
            d = abs((ang - th + math.pi) % (2 * math.pi) - math.pi)
            gw.append(math.exp(-(d / 0.5) ** 2))
        tot = sum(gw)
        hat = _hat(z, ROBE_Z)
        for k, g in enumerate(gw):
            for sg, hw in hat.items():
                new["Cloth_robe_%d_%d" % (k, sg)] = s * g / tot * hw
        old = W[i]
        mix = {}
        for kk, vv in old.items():
            mix[kk] = mix.get(kk, 0.0) + vv * (1 - b)
        for kk, vv in new.items():
            mix[kk] = mix.get(kk, 0.0) + vv * b
        W[i] = mix
    _wwrite(ob, W)


def _cloak_weights(mv, cloak):
    ob = bpy.data.objects[P + "_Mantle"]
    W = _wread(ob)
    A = _verts(ob)
    ths = [math.pi, math.pi - 1.26, -math.pi + 1.26, 0.63, -0.63]
    ths = [(t + math.pi) % (2 * math.pi) - math.pi for t in ths]
    for i, p in enumerate(A):
        x, y, z = p
        w = W[i]
        # arms may take only a little of the cape: the rest to the upper chest
        arm = sum(v for k, v in w.items() if "UpperArm" in k or "Shoulder" in k or "LowerArm" in k)
        keep = {k: v for k, v in w.items() if not ("UpperArm" in k or "Shoulder" in k or "LowerArm" in k)}
        keep["UpperChest"] = keep.get("UpperChest", 0.0) + arm * 0.7
        for k in list(w):
            if "UpperArm" in k or "Shoulder" in k:
                keep[k] = w[k] * 0.3
        s = 0.9 * _sm((1.44 - z) / 0.28)
        new = {k: v * (1 - s) for k, v in keep.items()}
        ang = math.atan2(x, -(y + 0.01))
        gw = [math.exp(-(abs((ang - th + math.pi) % (2 * math.pi) - math.pi) / 0.75) ** 2) for th in ths]
        tot = sum(gw) or 1.0
        hat = _hat(z, CLOAK_Z)
        for k, g in enumerate(gw):
            for sg, hw in hat.items():
                new["Cloth_cloak_%d_%d" % (k, sg)] = s * g / tot * hw
        W[i] = new
    _wwrite(ob, W)


def _hood_weights(chain):
    names, pts = chain
    ob = bpy.data.objects[P + "_Tail"]
    A = _verts(ob)
    z0, z1 = pts[0].z, pts[-1].z
    joints = [p.z for p in pts]
    W = []
    for p in A:
        s = _sm((z0 - p[2]) / 0.12)
        w = {"Head": 1 - s}
        for sg, hw in _hat(p[2], joints).items():
            w[names[sg]] = s * hw
        W.append(w)
    _wwrite(ob, W)


def _sleeve_weights(s, Jn, chain):
    names, pts = chain
    sd = "l" if s == "L" else "r"
    el, wr = Jn[sd + "-elbow"], Jn[sd + "-hand"]
    d = wr - el
    L2 = d.dot(d)
    ob = bpy.data.objects[P + "_Bell" + s]
    W = _wread(ob)
    A = _verts(ob)
    for i, p in enumerate(A):
        t = (Vector(p) - el).dot(d) / L2
        sh = 0.92 * _sm((t - 0.5) / 0.45)
        w = {k: v * (1 - sh) for k, v in W[i].items()}
        h = _hat(-t, [-0.55, -0.85, -1.12])
        for sg, hw in h.items():
            w[names[sg]] = sh * hw
        W[i] = w
    _wwrite(ob, W)


def _belt_weights(belts):
    ob = bpy.data.objects[P + "_Gear"]
    W = _wread(ob)
    A = _verts(ob)
    for i, p in enumerate(A):
        for k, (names, pts) in enumerate(belts):
            xs = pts[0].x
            if p[1] < -0.12 and abs(p[0] - xs) < 0.05 and p[2] < 0.935:
                s = _sm((0.935 - p[2]) / 0.06)
                w = {kk: vv * (1 - s) for kk, vv in W[i].items()}
                for sg, hw in _hat(p[2], [0.93, 0.83, 0.73]).items():
                    w[names[sg]] = w.get(names[sg], 0.0) + s * hw
                W[i] = w
                break
    _wwrite(ob, W)


def _prop_weights(lantern):
    names, pts = lantern
    ob = bpy.data.objects[P + "_Lantern"]
    A = _verts(ob)
    top = A[:, 2].max()
    W = []
    for p in A:
        if p[2] > top - 0.045:
            W.append({"Prop_Lantern": 1.0})
        elif p[2] < pts[2].z + 0.05:
            W.append({names[1]: 1.0})
        else:
            W.append({names[0]: 1.0})
    _wwrite(ob, W)
    for nm, bone in (("Staff", "Prop_Staff"), ("Orb", "Prop_Orb")):
        o = bpy.data.objects[P + "_" + nm]
        _bind_single(o, bone)
    o = bpy.data.objects[P + "_Satchel"]
    _bind_single(o, "Hips")


def _bind_single(o, bone):
    arm = bpy.data.objects["UmbralHumanoid"]
    o.vertex_groups.clear()
    g = o.vertex_groups.new(name=bone)
    g.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
    for m in list(o.modifiers):
        if m.type == "ARMATURE":
            o.modifiers.remove(m)
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


def _boot_weights():
    arm = bpy.data.objects["UmbralHumanoid"]
    for s in ("L", "R"):
        o = bpy.data.objects[P + "_Boot" + s]
        A = _verts(o)
        W = []
        for p in A:
            u = _sm((p[2] - 0.12) / 0.07)
            W.append({s_name(s) + "Foot": 1 - u, s_name(s) + "LowerLeg": u})
        _wwrite(o, W)
        for m in list(o.modifiers):
            if m.type == "ARMATURE":
                o.modifiers.remove(m)
        am = o.modifiers.new("rig", "ARMATURE")
        am.object = arm
        o.parent = arm


def _rot(pb, axis, deg):
    """rotate a pose bone about a WORLD axis through its head (armature at the origin), on top of its current pose"""
    ax = {"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}[axis]
    h = pb.head.copy()
    R = Matrix.Translation(h) @ Matrix.Rotation(math.radians(deg), 4, ax) @ Matrix.Translation(-h)
    pb.matrix = R @ pb.matrix
    bpy.context.view_layer.update()


def set_pose(pose):
    arm = bpy.data.objects["UmbralHumanoid"]
    for b in arm.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0, 0, 0)
        b.location = (0, 0, 0)
    bpy.context.view_layer.update()
    for bn, axis, deg in pose:
        _rot(arm.pose.bones[bn], axis, deg)


def stage_pose():
    """Range-of-motion renders: the armature posed (POSES) and the garments deformed, front and side per pose, stacked."""
    os.makedirs(os.path.join(ROOT, "shots", "aaa", "wanderer"), exist_ok=True)
    rows = []
    for name, pose in POSES.items():
        set_pose(pose)
        K.look_setup = _look
        game = any(o.name.startswith("G_") for o in bpy.data.objects)
        for o in bpy.data.objects:
            if o.type == "MESH":
                o.hide_render = game != o.name.startswith("G_")
        objs = [o for o in bpy.data.objects if o.type == "MESH" and not o.hide_render]
        out = os.path.join(ROOT, "shots", "aaa", "wanderer", "p_%s.png" % name)
        K.turntable(objs, out, views=((0.45, -1, 0.15), (1, 0.15, 0.1), (-0.5, 1, 0.15)), res=420, dist=3.6)
        rows.append(out)
    set_pose([])
    ims = []
    for r in rows:
        im = bpy.data.images.load(r)
        A = np.empty(im.size[0] * im.size[1] * 4, np.float32)
        im.pixels.foreach_get(A)
        ims.append(A.reshape(im.size[1], im.size[0], 4))
    big = np.concatenate(ims[::-1], axis=0)
    im = bpy.data.images.new("stack", big.shape[1], big.shape[0], alpha=False)
    im.pixels.foreach_set(big.ravel())
    im.filepath_raw = os.path.join(ROOT, "shots", "aaa", "wanderer", "poses.png")
    im.file_format = "PNG"
    im.save()
    for r in rows:
        os.remove(r)


POSES = {
    "stride": [("LeftUpperLeg", "x", -45), ("LeftLowerLeg", "x", 25), ("RightUpperLeg", "x", 30), ("RightLowerLeg", "x", 40),
               ("Spine", "x", 10), ("LeftUpperArm", "x", 30), ("RightUpperArm", "x", -35)],
    "lunge": [("LeftUpperLeg", "x", -60), ("LeftLowerLeg", "x", 75), ("RightUpperLeg", "x", 30), ("RightLowerLeg", "x", 25),
              ("Spine", "x", 18), ("Chest", "x", 10)],
    "crouch": [("LeftUpperLeg", "x", -95), ("RightUpperLeg", "x", -95), ("LeftLowerLeg", "x", 115), ("RightLowerLeg", "x", 115),
               ("Spine", "x", 25), ("Chest", "x", 10), ("Head", "x", -20)],
    "cast": [("RightUpperArm", "y", 120), ("LeftUpperArm", "y", -120), ("Chest", "x", -12), ("Head", "x", -15)],
    "reach": [("RightUpperArm", "x", -85), ("LeftUpperArm", "x", -85), ("Spine", "x", 12), ("Head", "z", 25)],
    "twist": [("Spine", "z", 25), ("Chest", "z", 25), ("Head", "z", 30), ("LeftUpperLeg", "x", -25), ("RightUpperLeg", "x", 20)],
}


# ------------------------------------------------------------------------------------------------------------- materials
TEX = os.path.join(ROOT, "art", "blender", "wanderer", "tex")
# soft goods: part -> (material key, tint). The game's old surface names stay the slot names; each part gets its own palette copy.
CLOTH_TINT = {
    "Coat": (0.36, 0.085, 0.04), "SleeveL": (0.36, 0.085, 0.04), "SleeveR": (0.36, 0.085, 0.04), "BellL": (0.30, 0.07, 0.035),
    "BellR": (0.30, 0.07, 0.035), "Mantle": (0.16, 0.05, 0.055), "Hood": (0.13, 0.045, 0.05), "Tail": (0.13, 0.045, 0.05),
}


def _img(name):
    return bpy.data.images.load(os.path.join(TEX, name), check_existing=True)


def wool_material(name, tint, scale=2.2, dirt=1.0, weave=1.0, mottle=1.0, noise_scale=2.6, ao_dist=0.06, rough=0.88):
    """Preview/bake material for woollens: the old wool weave, a designed tint, slow mottling, hem grime and fold darkening."""
    m = bpy.data.materials.get(name)
    if m:
        bpy.data.materials.remove(m)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N = nt.nodes.new
    out = N("ShaderNodeOutputMaterial")
    bsdf = N("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    uv = N("ShaderNodeUVMap")
    mp = N("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (scale, scale, 1)
    nt.links.new(uv.outputs[0], mp.inputs["Vector"])
    wi = N("ShaderNodeTexImage")
    wi.image = _img("wool.png")
    nt.links.new(mp.outputs[0], wi.inputs["Vector"])
    bw = N("ShaderNodeRGBToBW")
    nt.links.new(wi.outputs["Color"], bw.inputs[0])
    wr = N("ShaderNodeMapRange")
    wr.inputs["From Min"].default_value = 0.02
    wr.inputs["From Max"].default_value = 0.22
    wr.inputs["To Min"].default_value = 1.0 - 0.45 * weave
    wr.inputs["To Max"].default_value = 1.0 + 0.45 * weave
    nt.links.new(bw.outputs[0], wr.inputs["Value"])
    tc = N("ShaderNodeTexCoord")
    nz = N("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = noise_scale
    nz.inputs["Detail"].default_value = 6
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    nr = N("ShaderNodeMapRange")
    nr.inputs["To Min"].default_value = 1.0 - 0.28 * mottle
    nr.inputs["To Max"].default_value = 1.0 + 0.22 * mottle
    nt.links.new(nz.outputs["Fac"], nr.inputs["Value"])
    sep = N("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    hem = N("ShaderNodeMapRange")                       # grime: dark near the ground, spattered
    hem.inputs["From Min"].default_value = 0.05
    hem.inputs["From Max"].default_value = 0.55
    hem.inputs["To Min"].default_value = 1.0 - 0.6 * dirt
    hem.inputs["To Max"].default_value = 1.0
    nt.links.new(sep.outputs["Z"], hem.inputs["Value"])
    ao = N("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = ao_dist
    ar = N("ShaderNodeMapRange")
    ar.inputs["To Min"].default_value = 0.5
    ar.inputs["To Max"].default_value = 1.0
    nt.links.new(ao.outputs["AO"], ar.inputs["Value"])
    cur = None
    for f in (wr, nr, hem, ar):
        mx = N("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs["Factor"].default_value = 1.0
        if cur is None:
            mx.inputs[6].default_value = (*tint, 1)
        else:
            nt.links.new(cur, mx.inputs[6])
        nt.links.new(f.outputs[0], mx.inputs[7])
        cur = mx.outputs[2]
    nt.links.new(cur, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bump = N("ShaderNodeBump")                         # not a normal map: the old glTF UVs have degenerate tangents (black shading)
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.004
    nt.links.new(bw.outputs[0], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def skin_material():
    """weathered travelling skin: a warm base, fine uneven tone, darker in creases and sockets (the AO)"""
    return wool_material("WM_Skin", (0.50, 0.31, 0.24), scale=1.0, dirt=0.0, weave=0.0, mottle=0.35, noise_scale=38.0, ao_dist=0.025, rough=0.55)


def stage_mats():
    """Per-part palette on the soft goods; hard goods keep the old surfaces (their images are the game's own)."""
    base = {"cloth": ("cloth", 1.0), "lining": ("lining", 1.0), "tunic": ("tunic", 1.0), "pants": ("pants", 0.6), "wrap": ("wrap", 0.6)}
    for part in ("Coat", "SleeveL", "SleeveR", "BellL", "BellR", "Mantle", "Hood", "Tail", "Tunic", "ThighL", "ThighR", "ShinL", "ShinR"):
        ob = bpy.data.objects[P + "_" + part]
        tint = CLOTH_TINT.get(part)
        for i, slot in enumerate(ob.material_slots):
            key = slot.material.name.split(".")[0] if slot.material else None
            if key in ("cloth", "lining", "tunic", "pants", "wrap") or key is None:
                if key == "lining":
                    t = (0.075, 0.04, 0.04)
                elif key == "tunic" or part == "Tunic":
                    t = (0.52, 0.40, 0.26)
                elif key == "pants":
                    t = (0.09, 0.075, 0.07)
                elif key == "wrap":
                    t = (0.28, 0.21, 0.13)
                else:
                    t = tint or (0.3, 0.09, 0.045)
                ob.material_slots[i].material = wool_material("WM_%s_%s" % (part, key or "cloth"), t, scale=2.2 if key != "wrap" else 4.0)
        if not ob.material_slots:
            ob.data.materials.append(wool_material("WM_%s" % part, tint or (0.5, 0.4, 0.26)))
    # hard goods: the old surfaces, brightened (the game's shader lifted them; the bake must carry the final colour)
    gain = {"leather": 2.4, "sole": 2.0, "grip": 2.6, "cord": 1.8, "strap": 2.2, "wood": 2.6, "staff": 2.8, "iron": 2.4}
    for nm, g in gain.items():
        for m in bpy.data.materials:
            if m.name.split(".")[0] == nm and m.node_tree:
                for n in m.node_tree.nodes:
                    if n.type == "MIX" and not n.inputs[7].is_linked and n.inputs[6].is_linked:
                        c = n.inputs[7].default_value
                        n.inputs[7].default_value = (c[0] * g, c[1] * g, c[2] * g, 1)
    for m in bpy.data.materials:                       # the old tangent-space normal maps shade black on the glTF UVs: the bakes carry the relief
        if m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED" and n.inputs["Normal"].is_linked and n.inputs["Normal"].links[0].from_node.type == "NORMAL_MAP":
                    m.node_tree.links.remove(n.inputs["Normal"].links[0])
    for s in ("L", "R"):
        gv = bpy.data.objects[P + "_Glove" + s]
        gv.data.materials.clear()
        gv.data.materials.append(bpy.data.materials["leather"])
    skin = bpy.data.objects[P + "_Body"]
    import aaa_mats as M
    skin.data.materials.clear()
    skin.data.materials.append(skin_material())
    gl = bpy.data.objects[P + "_Eyes"]
    gl.data.materials.clear()
    em = bpy.data.materials.new("WA_EyePrev")
    em.use_nodes = True
    next(n for n in em.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.05, 0.035, 0.03, 1)
    gl.data.materials.append(em)
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = False


# ------------------------------------------------------------------------------------------------- game meshes, bakes, export
TEXD = os.path.join(ROOT, "art", "blender", "textures", "aaa_wanderer")
OUTGLB = os.path.join(ROOT, "art", "models", "aaa", "wanderer.glb")
CLOTH_G = ["Coat", "Mantle", "Hood", "Tail", "SleeveL", "SleeveR", "BellL", "BellR", "Tunic", "ThighL", "ThighR", "ShinL", "ShinR"]
GEAR_G = ["BootL", "BootR", "Gear", "Satchel", "GloveL", "GloveR", "Staff", "OrbRings", "LanternFrame"]
BUDGET = {"Coat": 12000, "Mantle": 4500, "Hood": 5500, "Tail": 400, "SleeveL": 1500, "SleeveR": 1500, "BellL": 2200, "BellR": 2200,
          "Tunic": 2200, "ThighL": 600, "ThighR": 600, "ShinL": 600, "ShinR": 600, "BootL": 2400, "BootR": 2400, "Gear": 3000,
          "Satchel": 1000, "GloveL": 3000, "GloveR": 3000, "Staff": 5500, "OrbRings": 1200, "LanternFrame": 1100, "OrbCore": 700,
          "LanternGlass": 450, "Eyes": 500, "BodyHead": 7000}


def _tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def _split_material(src, keep_names, name):
    """a copy of object src keeping only the faces whose material is in keep_names (weights and rig copied)"""
    o = src.copy()
    o.data = src.data.copy()
    o.name = o.data.name = name
    bpy.context.scene.collection.objects.link(o)
    idx = {i for i, s in enumerate(o.material_slots) if s.material and s.material.name.split(".")[0] in keep_names}
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index not in idx], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    return o


def stage_game():
    """The pieces split by surface, the head cut from the body, game meshes decimated to budget, UVs (cloth and gear atlases)."""
    for n in ("OrbCore", "OrbRings", "LanternGlass", "LanternFrame", "BodyHead"):
        old = bpy.data.objects.get(P + "_" + n)
        if old:
            bpy.data.objects.remove(old, do_unlink=True)
    for n in ("Orb", "Lantern"):
        s = bpy.data.objects[P + "_" + n]
        if n == "Orb":
            _split_material(s, {"orb"}, P + "_OrbCore")
            _split_material(s, {"iron"}, P + "_OrbRings")
        else:
            _split_material(s, {"glass"}, P + "_LanternGlass")
            _split_material(s, {"iron", "leather", "cord", "strap", "wood"}, P + "_LanternFrame")
        s.hide_render = True
    # head: the body above the collar, MakeHuman UVs stretched over the whole sheet
    body = bpy.data.objects[P + "_Body"]
    head = body.copy()
    head.data = body.data.copy()
    head.name = head.data.name = P + "_BodyHead"
    bpy.context.scene.collection.objects.link(head)
    bm = bmesh.new()
    bm.from_mesh(head.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if min(v.co.z for v in f.verts) < 1.46], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    uvl = bm.loops.layers.uv.active
    if uvl is not None:
        us = [l[uvl].uv for f in bm.faces for l in f.loops]
        x0, x1 = min(u.x for u in us), max(u.x for u in us)
        y0, y1 = min(u.y for u in us), max(u.y for u in us)
        sc = min(0.97 / (x1 - x0), 0.97 / (y1 - y0))
        for f in bm.faces:
            for l in f.loops:
                u = l[uvl].uv
                u.x = 0.015 + (u.x - x0) * sc
                u.y = 0.015 + (u.y - y0) * sc
    else:
        print("WA game: the body has no UVs")
    bm.to_mesh(head.data)
    bm.free()
    body.hide_render = True
    ratios = {}
    for part in ["BodyHead"] + CLOTH_G + GEAR_G + ["OrbCore", "LanternGlass", "Eyes"]:
        t = _tris(bpy.data.objects[P + "_" + part])
        ratios[part] = min(1.0, BUDGET[part] / max(t, 1))
        print("WA tris %-13s %6d -> %6d" % (part, t, min(t, BUDGET[part])))
    K.game(P, ratios)
    _uv(CLOTH_G, 1.50, 0.5)
    _uv(GEAR_G, 1.35, 0.3)
    _uv(["OrbCore", "LanternGlass", "Eyes"], 1.2, 0.0)
    for part in ["BodyHead"]:
        g = bpy.data.objects["G_" + part]
        print("WA head uv layers", [u.name for u in g.data.uv_layers])
    print("WA total game tris", sum(_tris(bpy.data.objects["G_" + p]) for p in ratios))


def _uv(parts, angle, area_weight):
    """one smart-UV atlas over the game meshes of `parts`; a wide angle limit keeps the cloth in big islands (few seams)"""
    objs = [bpy.data.objects["G_" + p] for p in parts]
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.select_set(True)
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=angle, island_margin=0.003, area_weight=area_weight, scale_to_bounds=False)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def _emit_pass():
    if not any(p[0] == "emit" for p in K.PASSES):
        K.PASSES = tuple(K.PASSES) + (("emit", dict(type="EMIT"), 1, False),)


def stage_bake():
    """CPU bakes (the memory rule): skin from a displaced head, cloth and gear atlases from the full-resolution parts."""
    _emit_pass()
    os.makedirs(TEXD, exist_ok=True)
    only = _args().get("only", "skin,cloth,gear").split(",")
    if "skin" in only:
        hi = K.high(P, 0.0, 0.7)
        import aaa_mats as M
        hi.data.materials.clear()
        hi.data.materials.append(skin_material())
        K.bake(TEXD, "skin", [(P + "_High", "G_BodyHead")], 2048)
    if "cloth" in only:
        K.bake(TEXD, "cloth", [(P + "_" + p, "G_" + p) for p in CLOTH_G], 2048, cage=0.012, ray=0.05)
    if "gear" in only:
        K.bake(TEXD, "gear", [(P + "_" + p, "G_" + p) for p in GEAR_G], 2048, cage=0.008, ray=0.03)


def _game_mat(name, stem, double, emit=True):
    m = K.game_material(name, TEXD, stem, double=double)
    if emit:
        nt = m.node_tree
        b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = K._load(os.path.join(TEXD, stem + "_emit.png"), False)
        nt.links.new(t.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 1.0
    return m


def stage_export():
    """Materials on the game meshes and the glb (armature UmbralHumanoid, Cloth_ and Prop_ bones)."""
    skin = _game_mat("WA_Skin", "skin", False, emit=False)
    cloth = _game_mat("WA_Cloth", "cloth", True)
    gear = _game_mat("WA_Gear", "gear", True)
    glass = K.glow_material("WA_Glass", (1.0, 0.6, 0.26), 2.5)
    orb = K.glow_material("WA_Orb", (0.31, 0.19, 1.0), 4.0)
    eye = bpy.data.materials.new("WA_Eye")
    eye.use_nodes = True
    next(n for n in eye.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.04, 0.03, 0.025, 1)
    next(n for n in eye.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Roughness"].default_value = 0.15
    mats = {"BodyHead": skin, "OrbCore": orb, "LanternGlass": glass, "Eyes": eye}
    parts = ["BodyHead"] + CLOTH_G + GEAR_G + ["OrbCore", "LanternGlass", "Eyes"]
    for p in parts:
        g = bpy.data.objects["G_" + p]
        g.data.materials.clear()
        g.data.materials.append(mats.get(p) or (cloth if p in CLOTH_G else gear))
        g.hide_render = False
    os.makedirs(os.path.dirname(OUTGLB), exist_ok=True)
    K.export(OUTGLB, parts)


def stage_fixlantern():
    """the lantern's game meshes skinned (their weights are Prop_Lantern / Cloth_lantern): armature modifier and parent"""
    arm = bpy.data.objects["UmbralHumanoid"]
    for n in ("G_LanternFrame", "G_LanternGlass"):
        o = bpy.data.objects[n]
        for m in list(o.modifiers):
            if m.type == "ARMATURE":
                o.modifiers.remove(m)
        am = o.modifiers.new("rig", "ARMATURE")
        am.object = arm
        o.parent = arm
        print("WA fixlantern", n, [g.name for g in o.vertex_groups])


def stage_gamereview():
    """The game meshes (G_*) in a turntable: what the glb carries."""
    K.look_setup = _look
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = not o.name.startswith("G_")
    objs = [o for o in bpy.data.objects if o.type == "MESH" and not o.hide_render]
    K.turntable(objs, os.path.join(ROOT, "shots", "aaa", "wanderer", "game.png"), res=520, dist=3.6)


def _look(night=True):
    """Review light: a cold moon key, a warm rim, a warm fill low in front (the lantern's side), dark sky."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 40
    scn.cycles.use_denoising = True
    w = scn.world or bpy.data.worlds.new("World")
    scn.world = w
    w.use_nodes = True
    bg = next(nd for nd in w.node_tree.nodes if nd.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.02, 0.03, 0.055, 1)
    for nm, rot, col, en in (("RV_Moon", (0.9, 0, -0.6), (0.6, 0.72, 1.0), 3.2), ("RV_Rim", (1.2, 0, 2.5), (1.0, 0.6, 0.3), 3.0),
                             ("RV_Fill", (1.3, 0, 0.5), (1.0, 0.7, 0.45), 1.4)):
        L = bpy.data.objects.get(nm)
        if not L:
            L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
            scn.collection.objects.link(L)
        L.rotation_euler = rot
        L.data.color = col
        L.data.energy = en


def stage_review(name="review"):
    K.look_setup = _look
    objs = [o for o in bpy.data.objects if o.type == "MESH" and not o.hide_render]
    os.makedirs(os.path.join(ROOT, "shots", "aaa", "wanderer"), exist_ok=True)
    K.turntable(objs, os.path.join(ROOT, "shots", "aaa", "wanderer", name + ".png"), res=520, dist=3.6)


def main():
    o = _args()
    stages = o["stage"].split(",")
    if stages[0] not in ("body", "fit"):
        bpy.ops.wm.open_mainfile(filepath=BLEND)
    for st in stages:
        globals()["stage_" + st]()
        if st not in ("review", "body", "pose"):
            bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("WANDERER_AAA done")


if __name__ == "__main__":
    main()
