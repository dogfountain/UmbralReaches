"""The wanderer, AAA: art/blender/wanderer.blend's garments on a real body, bound to UmbralHumanoid (docs/world_aaa/wanderer.md).

    tools/blender/run_guarded.sh blender -b --python tools/blender/wanderer_aaa.py -- --stage body
    stages (each opens art/blender/aaa_wanderer.blend, does its part, saves): body, fit, garments, rig, weights, game, bake, export, review
    (later: clothfix, skirt, coat: the robe's cut, its sheet below the belt, the coat alone into the shipped glb)

body      MakeHuman body (kit), shaped lean and adult, legs shortened to the wanderer's hip height, joints saved
fit       the old garments appended from wanderer.blend, arms re-posed to the A-pose rest, hands and head fitted
Everything is named WA_<part>. The old blend is read, never changed.
"""
import json
import math
from math import pi as math_pi
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "aaa_chars"))
from aaa import live_kit as K  # noqa: E402

P = "WA"
BLEND = os.path.join(ROOT, "art", "blender", "aaa_wanderer.blend")
OLD = os.path.join(ROOT, "art", "blender", "wanderer.blend")
MACRO = {"gender": 0.92, "age": 0.72, "muscle": 0.35, "weight": 0.35, "height": 0.5, "proportions": 0.5}
TARGETS = {        # a weathered man in his fifties: lined, bagged eyes, a heavy brow, a hooked nose, a firm jaw
    "neck/measure-neck-circ-decr": 0.2, "chin/chin-prominent-incr": 0.3, "chin/chin-bones-incr": 0.25, "nose/nose-hump-incr": 0.45,
    "nose/nose-point-down": 0.3, "cheek/l-cheek-bones-incr": 0.5, "cheek/r-cheek-bones-incr": 0.5,
    "cheek/l-cheek-inner-decr": 0.5, "cheek/r-cheek-inner-decr": 0.5, "forehead/forehead-temple-decr": 0.4,
    "head/head-age-incr": 0.6, "eyes/l-eye-bag-incr": 0.7, "eyes/r-eye-bag-incr": 0.7, "eyes/l-eye-push1-in": 0.35,
    "eyes/r-eye-push1-in": 0.35, "mouth/mouth-angles-down": 0.4, "mouth/mouth-lowerlip-volume-decr": 0.3,
}
# the wanderer's rest (wanderer.blend, metres): hip, knee, ankle heights; head top under the hood
HEIGHT = 1.80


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
    _scale_body(body)
    A = _verts(body)
    print("WA fitted height", A[:, 2].max())


def _scale_body(body):
    """the body at a real adult's height (head about 1/7.5 of it), mesh and joint landmarks together"""
    J = {k: np.array(v) for k, v in json.loads(body["joints"]).items()}
    A = _verts(body)
    k = HEIGHT / float(A[:, 2].max())
    _set(body, A * k)
    body["joints"] = json.dumps({n: list(map(float, v * k)) for n, v in J.items()})


LM = {}


def _lm(body=None):
    """landmarks of the fitted body (metres) the garments, weights and shots are placed by"""
    body = body or bpy.data.objects[P + "_Body"]
    J = json.loads(body["joints"])
    LM.update(hz=J["pelvis"][2], sz=J["l-shoulder"][2], hdz=J["head"][2], ez=J["l-eye"][2], nz=J["neck"][2], kz=J["l-knee"][2], hy=J["head"][1])
    return LM


def gzv(z):
    """old wanderer.blend heights -> this body's: feet and boots stay, the old hip / shoulder / head joint land on the body's own,
    the hood and what is above it ride with the head"""
    z = np.asarray(z, dtype=float)
    mapped = np.interp(z, [-1.0, 0.10, 0.80, 1.43, 1.60], [-1.0, 0.10, LM["hz"], LM["sz"], LM["hdz"]])
    return np.where(z > 1.60, z + (LM["hdz"] - 1.60), mapped)


def gz(z):
    return float(gzv(z))


WARP = {"coat", "mantle", "hood", "tail", "gear", "satchel", "boot", "thigh", "shin"}


PARTS = {"coat": "Coat", "mantle": "Mantle", "hood": "Hood", "tail": "Tail", "gear": "Gear", "satchel": "Satchel", "staff": "Staff",
         "orb": "Orb", "lantern": "Lantern", "sleeve": "Sleeve", "bell": "Bell", "glove_l": "GloveL", "glove_r": "GloveR",
         "boot": "Boot", "thigh": "Thigh", "shin": "Shin"}
SIDED = {"sleeve", "bell", "boot", "thigh", "shin"}
ROT180 = Matrix.Rotation(math.pi, 4, "Z")     # the old model faces +Y (Godot -Z); the kit's faces -Y
# a deeper, larger hood (lead review): scaled about the head so the brim reaches forward and the face sits in its shadow
_HC = Vector((0.0, -0.035, 1.66))
HOOD_M = Matrix.Translation(_HC) @ Matrix.Diagonal((1.08, 1.30, 1.06, 1.0)) @ Matrix.Translation(-_HC)


def stage_fit():
    stage_body()
    body = bpy.data.objects[P + "_Body"]
    _lm(body)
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
        me.transform(HOOD_M @ M if part in ("hood", "tail") else M)
        if part in WARP:
            Z = np.empty(len(me.vertices) * 3)
            me.vertices.foreach_get("co", Z)
            Z = Z.reshape(-1, 3)
            Z[:, 2] = gzv(Z[:, 2])
            me.vertices.foreach_set("co", Z.ravel())
            me.update()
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


def _quilt_d(P, N):
    """quilted tunic relief: puffed diamonds (cell 3.2 cm) between stitched grooves, plus slow folds, in metres along the normal"""
    u = (P[:, 0] + P[:, 2]) * 0.7071 * math.pi / QUILT_CELL
    v = (P[:, 0] - P[:, 2]) * 0.7071 * math.pi / QUILT_CELL
    cell = np.abs(np.sin(u)) * np.abs(np.sin(v))
    D = 0.0020 * cell ** 0.65 - 0.0010
    fold = np.array([noise.noise(Vector(q * 7.0)) for q in P])
    return D + 0.0030 * fold


def _quilt(ob, only_material=None):
    """subdivide (flat, no shrink) the tunic faces of `ob` and push them into the quilt; boundary vertices stay put"""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    idx = None
    if only_material:
        idx = {i for i, sl in enumerate(ob.material_slots) if sl.material and sl.material.name.split(".")[0] in only_material}
    faces = [f for f in bm.faces if idx is None or f.material_index in idx]
    edges = list({e for f in faces for e in f.edges})
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=2, use_grid_fill=True)
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    inside = set()
    for f in bm.faces:
        if idx is None or f.material_index in idx:
            inside.update(f.verts)
    edge_of_region = set()
    if idx is not None:
        for v in inside:
            if any(f.material_index not in idx for f in v.link_faces):
                edge_of_region.add(v)
    verts = [v for v in inside if v not in edge_of_region]
    if verts:
        P = np.array([tuple(v.co) for v in verts])
        N = np.array([tuple(v.normal) for v in verts])
        D = _quilt_d(P, N)
        for v, d, n in zip(verts, D, N):
            v.co += Vector(n) * float(d)
    bm.to_mesh(ob.data)
    bm.free()
    for pl in ob.data.polygons:
        pl.use_smooth = True


def _extras(body):
    """Tunic over the torso, leather glove shells on the hands (fingers and all), eyes, the staff and lantern put in the hands."""
    Jn = {k: Vector(v) for k, v in json.loads(body["joints"]).items()}
    _lm(body)
    tun = _shell(body, lambda c: LM["hz"] - 0.10 < c.z < LM["sz"] + 0.06 and abs(c.x) < 0.20, 0.012, 0.006, P + "_Tunic")
    _quilt(tun)
    hair = _shell(body, lambda c: c.z > LM["ez"] + 0.055 or (c.y > LM["hy"] - 0.02 and c.z > LM["ez"] - 0.055) or (c.z > LM["ez"] + 0.025 and abs(c.x) > 0.064), 0.0045, 0.003, P + "_Hair")
    _quilt(bpy.data.objects[P + "_Coat"], only_material={"tunic"})
    for s, sd in (("L", "l"), ("R", "r")):
        wr, fi = Jn[sd + "-hand"], Jn[sd + "-finger-3-1"]
        d = (fi - wr).normalized()
        old = bpy.data.objects.get(P + "_Glove" + s)
        if old:
            bpy.data.objects.remove(old, do_unlink=True)
        _shell(body, lambda c, wr=wr, d=d: (c - wr).dot(d) > -0.012 and ((c - wr) - d * (c - wr).dot(d)).length < 0.13
               and abs(c.x) > 0.3, 0.0035, 0.0028, P + "_Glove" + s)
    K.eyes(P, radius=0.0128, sink=-0.0018)
    # two small glints on the eyes' fronts (emissive in the game: they catch the lantern under the hood at night)
    bm = bmesh.new()
    for sd, sx in (("l", 1.0), ("r", -1.0)):
        c = Jn[sd + "-eye"] + Vector((0, -0.0018, 0)) + Vector((0.28 * sx, -1.0, 0.38)).normalized() * 0.0122
        r = bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=0.0017)
        bmesh.ops.translate(bm, verts=r["verts"], vec=c)
    K._obj(P + "_Glints", bm)
    bm = bmesh.new()                                     # irises: small dark discs on the eyes' fronts
    for sd, sx in (("l", 1.0), ("r", -1.0)):
        c = Jn[sd + "-eye"] + Vector((0, -0.0018 - 0.0112, 0))
        r = bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=0.0056)
        bmesh.ops.scale(bm, verts=r["verts"], vec=(1.0, 0.28, 1.0))
        bmesh.ops.translate(bm, verts=r["verts"], vec=c)
    K._obj(P + "_Irises", bm)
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
CLOTH_PARTS = ["Hair", "Tunic", "Coat", "Mantle", "Hood", "Tail", "SleeveL", "SleeveR", "BellL", "BellR", "Gear", "ThighL", "ThighR",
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
    global ROBE_Z, CLOAK_Z
    _lm(body)
    ROBE_Z = [LM["hz"] - 0.02, LM["hz"] - 0.30, LM["hz"] - 0.58, 0.06]
    CLOAK_Z = [LM["sz"] + 0.04, LM["sz"] - 0.08, LM["sz"] - 0.20, LM["sz"] - 0.30]
    arm = K.rig(P)
    parts = [P + "_" + n for n in CLOTH_PARTS]
    rigid = {P + "_Eyes": K.eye_bone, P + "_Irises": K.eye_bone, P + "_Glints": K.eye_bone}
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
        add_chain("robe", k, "Hips", _chain_pts(coat_v, J, "robe", k, th, ROBE_Z, 1.28))
    CLOAK_TH = [math.pi, math.pi - 1.26, -math.pi + 1.26, 0.63, -0.63]
    for k, th in enumerate(CLOAK_TH):
        add_chain("cloak", k, "UpperChest", _chain_pts(mant_v, J, "cloak", k, th, CLOAK_Z, 1.22))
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
    for k, xs in enumerate((-0.075, 0.075)):
        add_chain("belt", k, "Hips", [Vector((xs, -0.19, gz(0.93))), Vector((xs, -0.2, gz(0.83))), Vector((xs, -0.2, gz(0.73)))])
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
        b = _sm((LM["hz"] + 0.08 - z) / 0.08)
        if b <= 0.0:
            continue
        legL = _sm((x + 0.045) / 0.09)
        legshare = _sm((LM["hz"] - z) / 0.16) * (1.0 if y < -0.02 else 0.65)
        up = 1 - _sm((LM["kz"] - z) / 0.14)
        parent = {"Hips": 1 - legshare}
        for side, wv in (("Left", legL), ("Right", 1 - legL)):
            parent[side + "UpperLeg"] = legshare * wv * up
            parent[side + "LowerLeg"] = legshare * wv * (1 - up) * 0.35      # the shins lift the hem little: no shins on show in the air
        s = _sm((LM["hz"] - 0.02 - z) / 0.40) * (0.74 + 0.20 * _sm((y + 0.03) / 0.15))     # the front follows the knees a little, the train hangs free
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
        s = 0.9 * _sm((LM["sz"] + 0.01 - z) / 0.28)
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
            if p[1] < -0.12 and abs(p[0] - xs) < 0.05 and p[2] < gz(0.935):
                s = _sm((gz(0.935) - p[2]) / 0.06)
                w = {kk: vv * (1 - s) for kk, vv in W[i].items()}
                for sg, hw in _hat(p[2], [gz(0.93), gz(0.83), gz(0.73)]).items():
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


# ------------------------------------------------------------------------------------------------------------------ grip
FINGERS = ("Index", "Middle", "Ring", "Little")


def _rot_about(pb, axis, deg):
    """rotate a pose bone about a world axis (3-vector) through its head, on top of its current pose"""
    h = pb.head.copy()
    R = Matrix.Translation(h) @ Matrix.Rotation(math.radians(deg), 4, Vector(axis).normalized()) @ Matrix.Translation(-h)
    pb.matrix = R @ pb.matrix
    bpy.context.view_layer.update()


def _hand_state(arm, side):
    pb = arm.pose.bones
    lat = pb[side + "IndexProximal"].head - pb[side + "LittleProximal"].head
    d = (pb[side + "MiddleProximal"].tail - pb[side + "MiddleProximal"].head).normalized()
    n = lat.cross(d).normalized()
    if n.z > 0:
        n = -n                                           # the rest hand is palm down
    return d, n


def _grip_pose(arm, side, twist):
    """a loose fist: the wrist twisted (twist: +1 palm toward the body's centre line, 0 none), every finger curled about the
    hinge across the palm. Returns (hinge axis, centroid of the curled fingers = the staff's or the bail's axis point)."""
    pb = arm.pose.bones
    if twist:                                              # cock the wrist so the fingers point level: the hinge across the palm goes vertical
        lat = (pb[side + "IndexProximal"].head - pb[side + "LittleProximal"].head).normalized()
        d0 = (pb[side + "MiddleProximal"].tail - pb[side + "MiddleProximal"].head).normalized()
        ph = math.degrees(math.asin(min(abs(d0.z), 0.95)))
        best = None
        for sg in (1.0, -1.0):
            d1 = Matrix.Rotation(math.radians(sg * ph), 3, lat) @ d0
            if best is None or abs(d1.z) < best[0]:
                best = (abs(d1.z), sg)
        _rot_about(pb[side + "Hand"], lat, best[1] * ph)
    d, n = _hand_state(arm, side)
    if twist:
        a = (pb[side + "Hand"].head - pb[side + "LowerArm"].head).normalized()
        medial = Vector((-1.0 if side == "Left" else 1.0, 0, 0))
        best = None
        for ang in range(-180, 181, 15):                      # the most upright hinge with the palm turned toward the body
            R = Matrix.Rotation(math.radians(ang), 3, a)
            nn = R @ n
            if nn.dot(medial) < 0.15:
                continue
            kk = d.cross(nn).normalized()
            score = abs(kk.z)
            if best is None or score > best[0]:
                best = (score, float(ang), nn)
        _rot_about(pb[side + "Hand"], a, best[1])
        n = best[2]
    k = d.cross(n).normalized()
    curls = {"Proximal": 68.0, "Intermediate": 82.0, "Distal": 52.0}

    def run(sign):
        for f in FINGERS:
            for seg, deg in curls.items():
                _rot_about(pb[side + f + seg], k, sign * deg)
        for seg, deg in (("Metacarpal", 14.0), ("Proximal", 32.0), ("Distal", 26.0)):
            _rot_about(pb[side + "Thumb" + seg], k, sign * deg)
    run(1.0)
    tips = Vector((0, 0, 0))
    for f in FINGERS:
        tips += pb[side + f + "Distal"].tail
    tips /= 4
    if (tips - pb[side + "Hand"].head).dot(n) < 0.0:          # curled away from the palm: undo and curl the other way
        for f in FINGERS:
            for seg in curls:
                pb[side + f + seg].matrix = pb[side + f + seg].bone.matrix_local.copy()
        for seg in ("Metacarpal", "Proximal", "Distal"):
            pb[side + "Thumb" + seg].matrix = pb[side + "Thumb" + seg].bone.matrix_local.copy()
        bpy.context.view_layer.update()
        run(-1.0)
    pts = []
    for f in FINGERS:
        for seg in curls:
            pts.append(pb[side + f + seg].head.copy())
        pts.append(pb[side + f + "Distal"].tail.copy())
    c = sum(pts, Vector()) / len(pts)
    return k, c


def stage_grip():
    """Hands that hold: the right hand twisted round the staff (palm toward the body), the left hooked over the lantern's bail;
    the pose is baked into the rest (meshes deformed, armature rest = pose), then the staff, orb and lantern are set in the fists
    and their Prop_ / Cloth_lantern bones refitted."""
    arm = bpy.data.objects["UmbralHumanoid"]
    body = bpy.data.objects[P + "_Body"]
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    for b in arm.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0, 0, 0)
        b.location = (0, 0, 0)
    bpy.context.view_layer.update()
    kR, cR = _grip_pose(arm, "Right", True)
    kL, cL = _grip_pose(arm, "Left", False)
    bpy.ops.object.mode_set(mode="OBJECT")
    skip = {P + "_Staff", P + "_Orb", P + "_Lantern", P + "_Satchel"}
    skinned = [o for o in bpy.data.objects if o.type == "MESH" and o.name not in skip and any(m.type == "ARMATURE" for m in o.modifiers)]
    for o in skinned:
        for m in [m for m in o.modifiers if m.type == "ARMATURE"]:
            K._apply_mod(o, m)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in skinned:
        am = o.modifiers.new("rig", "ARMATURE")
        am.object = arm
        o.parent = arm
    # the staff along the right fist's hinge, the lantern's bail along the left's
    kR = Vector((0, 0, 1))                                    # planted upright beside him, its foot on the ground
    gr = Vector(body["grip_r"])
    sv = _verts(bpy.data.objects[P + "_Staff"])
    Ms = Matrix.Translation((cR.x - gr.x, cR.y - gr.y, -float(sv[:, 2].min()) + 0.004))
    for n in ("Staff", "Orb"):
        bpy.data.objects[P + "_" + n].data.transform(Ms)
    lan = bpy.data.objects[P + "_Lantern"]
    lv = _verts(lan)
    top = lv[:, 2].max()
    bail = lv[lv[:, 2] > top - 0.045]
    cov = np.cov((bail[:, :2] - bail[:, :2].mean(0)).T)
    w, vec = np.linalg.eigh(cov)
    major = vec[:, 1]
    ang = -math.atan2(major[1], major[0])            # to the x axis (the left hinge runs along x)
    ctr = Vector((float(lv[:, 0].mean()), float(lv[:, 1].mean()), 0.0))
    R2 = Matrix.Translation(ctr) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Translation(-ctr)
    lan.data.transform(Matrix.Translation((cL.x - ctr.x, cL.y - ctr.y, cL.z - top + 0.004)) @ R2)
    body["grip_r2"] = list(cR)
    body["grip_l2"] = list(cL)
    # bones back onto the props
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    ov = _verts(bpy.data.objects[P + "_Orb"])
    oc = Vector(ov.mean(0))
    eb["Prop_Staff"].head, eb["Prop_Staff"].tail = cR, cR + kR * 0.3
    eb["Prop_Orb"].head, eb["Prop_Orb"].tail = oc, oc + kR * 0.1
    lv = _verts(lan)
    lt = Vector((float(lv[:, 0].mean()), float(lv[:, 1].mean()), float(lv[:, 2].max())))
    eb["Prop_Lantern"].head, eb["Prop_Lantern"].tail = lt, lt + Vector((0, 0, -0.12))
    zlow = float(lv[:, 2].min())
    p0, p1, p2 = lt + Vector((0, 0, -0.02)), Vector((lt.x, lt.y, zlow + 0.10)), Vector((lt.x, lt.y, zlow))
    eb["Cloth_lantern_0_0"].head, eb["Cloth_lantern_0_0"].tail = p0, p1
    eb["Cloth_lantern_0_1"].head, eb["Cloth_lantern_0_1"].tail = p1, p2
    bpy.ops.object.mode_set(mode="OBJECT")
    print("WA grip: staff axis", tuple(round(x, 2) for x in kR), "right fist", tuple(round(x, 3) for x in cR), "left fist", tuple(round(x, 3) for x in cL))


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
CLOTH_TINT = {          # deep oxblood: a step less red and less bright than pass 4 (warm lantern light made it orange), a touch of blue in the shadow
    "Coat": (0.115, 0.017, 0.027), "SleeveL": (0.115, 0.017, 0.027), "SleeveR": (0.115, 0.017, 0.027), "BellL": (0.095, 0.014, 0.024),
    "BellR": (0.095, 0.014, 0.024), "Mantle": (0.065, 0.016, 0.030), "Hood": (0.070, 0.012, 0.020), "Tail": (0.070, 0.012, 0.020),
}
TUNIC_TINT = (0.014, 0.05, 0.044)            # a dark teal-green under the oxblood robe
LINING_TINT = (0.035, 0.009, 0.012)
QUILT_CELL = 0.022                           # finer quilting (m)


def _img(name):
    return bpy.data.images.load(os.path.join(TEX, name), check_existing=True)


# free CC0 photoscan (ambientCG Fabric030, a fine linen) used for the micro weave of the woollens; kept OUTSIDE the repo (only the bakes are
# committed). WANDERER_EXT_TEX points at the folder holding f030/Fabric030_1K-JPG_Color.jpg; without it the old procedural wool.png is used.
def _ext_img(rel):
    for base in (os.environ.get("WANDERER_EXT_TEX", ""), "/tmp/wanderer_ext_tex"):
        path = os.path.join(base, rel)
        if base and os.path.exists(path):
            return bpy.data.images.load(path, check_existing=True)
    return None


def wool_material(name, tint, scale=2.2, dirt=1.0, weave=0.0, mottle=0.3, noise_scale=2.6, ao_dist=0.06, rough=0.88, quilt=False, fade=False):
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
    ext = _ext_img("f030/Fabric030_1K-JPG_Color.jpg")
    wi.image = ext or _img("wool.png")
    nt.links.new(mp.outputs[0], wi.inputs["Vector"])
    bw = N("ShaderNodeRGBToBW")
    nt.links.new(wi.outputs["Color"], bw.inputs[0])
    wr = N("ShaderNodeMapRange")
    wr.inputs["From Min"].default_value = 0.02 if ext is None else 0.035
    wr.inputs["From Max"].default_value = 0.22 if ext is None else 0.10
    wr.inputs["To Min"].default_value = 1.0 - 0.45 * weave
    wr.inputs["To Max"].default_value = 1.0 + 0.45 * weave
    nt.links.new(bw.outputs[0], wr.inputs["Value"])
    tc = N("ShaderNodeTexCoord")
    nz = N("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = noise_scale
    nz.inputs["Detail"].default_value = 6
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    nr = N("ShaderNodeMapRange")
    nr.inputs["To Min"].default_value = 1.0 - 0.18 * mottle
    nr.inputs["To Max"].default_value = 1.0 + 0.14 * mottle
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
    ar.inputs["To Min"].default_value = 0.36
    ar.inputs["To Max"].default_value = 1.0
    nt.links.new(ao.outputs["AO"], ar.inputs["Value"])
    facs = [wr.outputs[0], nr.outputs[0], hem.outputs[0], ar.outputs[0]]
    if fade:
        fn = N("ShaderNodeTexNoise")
        fn.inputs["Scale"].default_value = 3.2
        fn.inputs["Detail"].default_value = 5
        nt.links.new(tc.outputs["Object"], fn.inputs["Vector"])
        fm = N("ShaderNodeMapRange")                       # >1 lightens: sun-faded, worn patches on the shoulders and sleeves
        fm.inputs["From Min"].default_value = 0.52
        fm.inputs["From Max"].default_value = 0.78
        fm.inputs["To Min"].default_value = 1.0
        fm.inputs["To Max"].default_value = 1.55
        nt.links.new(fn.outputs["Fac"], fm.inputs["Value"])
        facs.append(fm.outputs[0])
    if quilt:                                           # stitched diamonds (cell 3.2 cm): dark thread in the grooves, puffed cells lit
        def math(op, a, b=None, val=None):
            nd = N("ShaderNodeMath")
            nd.operation = op
            nt.links.new(a, nd.inputs[0])
            if b is not None:
                nt.links.new(b, nd.inputs[1])
            elif val is not None:
                nd.inputs[1].default_value = val
            return nd.outputs[0]
        k = 0.7071 * math_pi / QUILT_CELL
        u = math("SINE", math("MULTIPLY", math("ADD", sep.outputs["X"], sep.outputs["Z"]), None, k))
        v = math("SINE", math("MULTIPLY", math("SUBTRACT", sep.outputs["X"], sep.outputs["Z"]), None, k))
        cell = math("MULTIPLY", math("ABSOLUTE", u), math("ABSOLUTE", v))
        st = N("ShaderNodeMapRange")
        st.inputs["From Min"].default_value = 0.0
        st.inputs["From Max"].default_value = 0.10
        st.inputs["To Min"].default_value = 0.72
        st.inputs["To Max"].default_value = 1.0
        nt.links.new(cell, st.inputs["Value"])
        pf = N("ShaderNodeMapRange")
        pf.inputs["To Min"].default_value = 0.88
        pf.inputs["To Max"].default_value = 1.08
        nt.links.new(cell, pf.inputs["Value"])
        facs += [st.outputs[0], pf.outputs[0]]
    cur = None
    for f in facs:
        mx = N("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs["Factor"].default_value = 1.0
        if cur is None:
            mx.inputs[6].default_value = (*tint, 1)
        else:
            nt.links.new(cur, mx.inputs[6])
        nt.links.new(f, mx.inputs[7])
        cur = mx.outputs[2]
    nt.links.new(cur, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bump = N("ShaderNodeBump")                         # not a normal map: the old glTF UVs have degenerate tangents (black shading)
    bump.inputs["Strength"].default_value = 0.0
    bump.inputs["Distance"].default_value = 0.004
    nt.links.new(bw.outputs[0], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def _g2(d, sig):
    return np.exp(-(d / sig) ** 2)


def _seg2(P, a, b):
    """distance in the (x, z) plane from points to the segment a-b (3-vectors, y ignored)"""
    p = P[:, [0, 2]]
    a2, b2 = np.array([a[0], a[2]]), np.array([b[0], b[2]])
    ab = b2 - a2
    t = np.clip(((p - a2) @ ab) / (ab @ ab), 0.0, 1.0)
    return np.linalg.norm(p - (a2 + np.outer(t, ab)), axis=1)


# face landmarks the relief, the skin material and the glints share (metres, the fitted body): derived from the joints
def face_marks(J):
    eye = np.array(J["l-eye"])
    mouth = np.array(J["mouth"])
    return {"eye": eye, "mouth": mouth, "brow": eye + np.array([0.0, 0.0, 0.026]),
            "scar_brow": ((eye[0] + 0.022, 0, eye[2] + 0.034), (eye[0] - 0.008, 0, eye[2] + 0.012)),
            "scar_cheek": ((-eye[0] - 0.034, 0, eye[2] - 0.030), (-eye[0] - 0.012, 0, eye[2] - 0.062))}


def _face_extra(P, N, J):
    """the weathered face in relief: brow ridges, lid folds, eye bags, forehead lines, crow's feet, nasolabial folds, two scars"""
    F = face_marks(J)
    e = F["eye"]
    m = F["mouth"]
    front = (N[:, 1] < -0.25) & (P[:, 1] < J["head"][1] - 0.05) & (P[:, 2] > J["neck"][2])
    D = np.zeros(len(P))
    for sx in (1.0, -1.0):
        ex = e[0] * sx
        dx = np.abs(P[:, 0] - ex)
        dz = P[:, 2] - e[2]
        D += 0.0017 * _g2(dx / 0.034, 1.0) * _g2((dz - 0.026) / 0.0075, 1.0)                    # brow ridge
        D -= 0.0011 * _g2(dx / 0.022, 1.0) * _g2((dz - 0.0125) / 0.0035, 1.0)                  # upper lid fold
        D += 0.0009 * _g2(dx / 0.02, 1.0) * _g2((dz + 0.016) / 0.005, 1.0)                     # eye bag
        D -= 0.0007 * _g2(dx / 0.02, 1.0) * _g2((dz + 0.030) / 0.0025, 1.0)                    # its lower crease
        for k in range(3):                                                                      # crow's feet
            ang = math.radians(-18 + 18 * k)
            tip = np.array([ex + sx * 0.034, 0, e[2] + 0.002])
            far = tip + np.array([sx * 0.026 * math.cos(ang), 0, 0.026 * math.sin(ang)])
            D -= 0.0006 * _g2(_seg2(P, tip, far), 0.0016)
        # nasolabial fold: from the nose wing to the mouth corner
        D -= 0.0014 * _g2(_seg2(P, np.array([sx * 0.018, 0, m[2] + 0.034]), np.array([sx * 0.036, 0, m[2] - 0.002])), 0.0035)
    for k in range(4):                                                                          # forehead lines
        zl = e[2] + 0.052 + 0.0095 * k
        D -= 0.0008 * _g2((P[:, 2] - zl) / 0.0022, 1.0) * _g2(P[:, 0] / 0.05, 1.0)
    D -= 0.0009 * _g2((P[:, 2] - (e[2] + 0.038)) / 0.0025, 1.0) * _g2(P[:, 0] / 0.006, 1.0)  # the frown line
    s1, s2 = F["scar_brow"]
    D += 0.0007 * _g2(_seg2(P, np.array(s1), np.array(s2)), 0.0016)
    s3, s4 = F["scar_cheek"]
    D -= 0.0006 * _g2(_seg2(P, np.array(s3), np.array(s4)), 0.0014)
    return D * front


def _ellipse(nt, tc, center, radii, soft=0.35, rot_y=0.0):
    """a 0..1 mask (1 inside) of an ellipsoid at `center` with `radii`, rotated about Y by rot_y, in object space"""
    N = nt.nodes.new
    sub = N("ShaderNodeVectorMath")
    sub.operation = "SUBTRACT"
    sub.inputs[1].default_value = tuple(float(x) for x in center)
    nt.links.new(tc.outputs["Object"], sub.inputs[0])
    cur = sub.outputs[0]
    if rot_y:
        rot = N("ShaderNodeVectorRotate")
        rot.rotation_type = "AXIS_ANGLE"
        rot.inputs["Axis"].default_value = (0, 1, 0)
        rot.inputs["Angle"].default_value = float(rot_y)
        nt.links.new(cur, rot.inputs["Vector"])
        cur = rot.outputs[0]
    dv = N("ShaderNodeVectorMath")
    dv.operation = "DIVIDE"
    dv.inputs[1].default_value = tuple(float(x) for x in radii)
    nt.links.new(cur, dv.inputs[0])
    ln = N("ShaderNodeVectorMath")
    ln.operation = "LENGTH"
    nt.links.new(dv.outputs[0], ln.inputs[0])
    mr = N("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = 1.0 - soft
    mr.inputs["From Max"].default_value = 1.0
    mr.inputs["To Min"].default_value = 1.0
    mr.inputs["To Max"].default_value = 0.0
    mr.clamp = True
    nt.links.new(ln.outputs["Value"], mr.inputs["Value"])
    return mr.outputs[0]


def _mix_to(nt, base, color, mask, strength=1.0):
    N = nt.nodes.new
    mx = N("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.inputs["Factor"].default_value = 1.0
    nt.links.new(base, mx.inputs[6])
    if isinstance(color, tuple):
        mx.inputs[7].default_value = (*color, 1.0)
    else:
        nt.links.new(color, mx.inputs[7])
    if strength != 1.0:
        mm = N("ShaderNodeMath")
        mm.operation = "MULTIPLY"
        mm.inputs[1].default_value = strength
        nt.links.new(mask, mm.inputs[0])
        mask = mm.outputs[0]
    nt.links.new(mask, mx.inputs["Factor"])
    return mx.outputs[2]


def skin_material(J=None):
    """weathered travelling skin: warm base with fine uneven tone, ruddy cheeks and nose, brows, a grey-flecked short beard and
    moustache, lips, two scars, darker in creases and sockets (the AO). Masks are object-space ellipsoids on the face landmarks."""
    m = wool_material("WM_Skin", (0.44, 0.27, 0.20), scale=1.0, dirt=0.0, weave=0.0, mottle=0.30, noise_scale=38.0, ao_dist=0.03, rough=0.55)
    if J is None:
        return m
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    base = bsdf.inputs["Base Color"].links[0].from_socket
    tc = nt.nodes.new("ShaderNodeTexCoord")
    F = face_marks(J)
    e, mo = F["eye"], F["mouth"]
    cur = base
    for sx in (1.0, -1.0):
        cur = _mix_to(nt, cur, (0.62, 0.30, 0.24), _ellipse(nt, tc, (sx * 0.05, -0.12, e[2] - 0.035), (0.032, 0.05, 0.026), 0.9), 0.55)   # ruddy cheek
    cur = _mix_to(nt, cur, (0.66, 0.30, 0.24), _ellipse(nt, tc, (0, -0.16, e[2] - 0.045), (0.016, 0.03, 0.014), 0.8), 0.5)               # nose
    cur = _mix_to(nt, cur, (0.38, 0.17, 0.15), _ellipse(nt, tc, (0, -0.15, mo[2]), (0.026, 0.05, 0.0048), 0.6), 0.85)                       # lips
    # stubble and a short beard: fine dots by high-frequency noise inside the beard zone, brown with grey flecks
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 330.0
    nz.inputs["Detail"].default_value = 2.0
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    dots = nt.nodes.new("ShaderNodeMapRange")
    dots.inputs["From Min"].default_value = 0.36
    dots.inputs["From Max"].default_value = 0.47
    nt.links.new(nz.outputs["Fac"], dots.inputs["Value"])
    fl = nt.nodes.new("ShaderNodeTexNoise")
    fl.inputs["Scale"].default_value = 90.0
    fl.inputs["Detail"].default_value = 3.0
    nt.links.new(tc.outputs["Object"], fl.inputs["Vector"])
    flr = nt.nodes.new("ShaderNodeValToRGB")
    flr.color_ramp.elements[0].position = 0.55
    flr.color_ramp.elements[0].color = (0.085, 0.07, 0.065, 1)
    flr.color_ramp.elements[1].position = 0.70
    flr.color_ramp.elements[1].color = (0.30, 0.285, 0.27, 1)
    nt.links.new(fl.outputs["Fac"], flr.inputs["Fac"])
    zone = None
    parts = [_ellipse(nt, tc, (0, -0.13, mo[2] - 0.045), (0.075, 0.07, 0.062), 0.55),                      # chin and jaw
             _ellipse(nt, tc, (0, -0.15, mo[2] + 0.014), (0.036, 0.04, 0.011), 0.5),                        # moustache
             _ellipse(nt, tc, (0.07, -0.08, mo[2] + 0.02), (0.02, 0.05, 0.05), 0.6),                        # sideburns
             _ellipse(nt, tc, (-0.07, -0.08, mo[2] + 0.02), (0.02, 0.05, 0.05), 0.6)]
    for pm in parts:
        if zone is None:
            zone = pm
        else:
            mx = nt.nodes.new("ShaderNodeMath")
            mx.operation = "MAXIMUM"
            nt.links.new(zone, mx.inputs[0])
            nt.links.new(pm, mx.inputs[1])
            zone = mx.outputs[0]
    prod = nt.nodes.new("ShaderNodeMath")
    prod.operation = "MULTIPLY"
    nt.links.new(zone, prod.inputs[0])
    nt.links.new(dots.outputs[0], prod.inputs[1])
    cur = _mix_to(nt, cur, flr.outputs["Color"], prod.outputs[0], 0.8)
    # brows: dark with grey, thick at the inner end
    for sx in (1.0, -1.0):
        cur = _mix_to(nt, cur, flr.outputs["Color"], _ellipse(nt, tc, (sx * e[0], -0.155, e[2] + 0.027), (0.034, 0.05, 0.0075), 0.6, rot_y=sx * 0.12), 0.95)
    # scars: pale
    s1, s2 = F["scar_brow"]
    s3, s4 = F["scar_cheek"]
    for a, b in ((s1, s2), (s3, s4)):
        c = ((a[0] + b[0]) / 2, -0.15, (a[2] + b[2]) / 2)
        L = math.hypot(a[0] - b[0], a[2] - b[2])
        ang = math.atan2(b[2] - a[2], b[0] - a[0])
        cur = _mix_to(nt, cur, (0.74, 0.55, 0.5), _ellipse(nt, tc, c, (L / 2, 0.05, 0.0016), 0.5, rot_y=ang), 0.8)
    nt.links.new(cur, bsdf.inputs["Base Color"])
    return m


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
                    t = LINING_TINT
                elif key == "tunic" or part == "Tunic":
                    t = TUNIC_TINT
                elif key == "pants":
                    t = (0.09, 0.075, 0.07)
                elif key == "wrap":
                    t = (0.28, 0.21, 0.13)
                else:
                    t = tint or (0.3, 0.09, 0.045)
                ob.material_slots[i].material = wool_material("WM_%s_%s" % (part, key or "cloth"), t, scale=2.2 if key != "wrap" else 4.0,
                                                              rough=0.97 if part in ("Hood", "Tail", "Mantle") else 0.9,
                                                              quilt=(key == "tunic" or part == "Tunic"), dirt=1.6,
                                                              fade=(key not in ("lining", "tunic", "pants", "wrap") and part != "Tunic"))
        if not ob.material_slots:
            ob.data.materials.append(wool_material("WM_%s" % part, TUNIC_TINT if part == "Tunic" else (tint or (0.5, 0.4, 0.26)),
                                                   quilt=(part == "Tunic"), dirt=1.6))
    # hard goods: the old surfaces, brightened (the game's shader lifted them; the bake must carry the final colour)
    gain = {"leather": 2.4, "sole": 2.0, "grip": 2.6, "cord": 1.8, "strap": 2.2, "wood": 2.6, "staff": 2.8, "iron": 2.4}
    for nm, g in gain.items():
        for m in bpy.data.materials:
            if m.name.split(".")[0] == nm and m.node_tree:
                for n in m.node_tree.nodes:
                    if n.type == "MIX" and not n.inputs[7].is_linked and n.inputs[6].is_linked:
                        c = n.inputs[7].default_value
                        n.inputs[7].default_value = (c[0] * g, c[1] * g, c[2] * g, 1)
    for nm in ("trim", "tunic_trim"):
        for m in bpy.data.materials:
            if m.name.split(".")[0] == nm and m.node_tree:
                for n in m.node_tree.nodes:
                    if n.type == "MIX" and not n.inputs[7].is_linked and n.inputs[6].is_linked:
                        n.inputs[7].default_value = (0.50, 0.40, 0.24, 1)          # aged, darker brass
                    if n.type == "BSDF_PRINCIPLED" and n.inputs["Emission Strength"].is_linked:
                        src = n.inputs["Emission Strength"].links[0].from_socket
                        mm = m.node_tree.nodes.new("ShaderNodeMath")
                        mm.operation = "MULTIPLY"
                        mm.inputs[1].default_value = 0.55
                        m.node_tree.links.new(src, mm.inputs[0])
                        m.node_tree.links.new(mm.outputs[0], n.inputs["Emission Strength"])
    for nm in ("trim", "tunic_trim"):
        for m in bpy.data.materials:
            if m.name.split(".")[0] == nm and m.node_tree:
                nt = m.node_tree
                bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
                img = next((n for n in nt.nodes if n.type == "TEX_IMAGE" and n.image and n.image.name.startswith("trim")
                            and not n.image.name.startswith("trim_n")), None)
                if img is not None and not bsdf.inputs["Roughness"].is_linked:
                    bw = nt.nodes.new("ShaderNodeRGBToBW")
                    nt.links.new(img.outputs["Color"], bw.inputs[0])
                    mr = nt.nodes.new("ShaderNodeMapRange")
                    mr.inputs["From Min"].default_value = 0.25
                    mr.inputs["From Max"].default_value = 0.85
                    mr.inputs["To Min"].default_value = 1.0
                    mr.inputs["To Max"].default_value = 0.48
                    nt.links.new(bw.outputs[0], mr.inputs["Value"])
                    nt.links.new(mr.outputs[0], bsdf.inputs["Roughness"])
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
    skin.data.materials.append(skin_material(json.loads(skin["joints"])))
    hh = bpy.data.objects[P + "_Hair"]
    hh.data.materials.clear()
    hh.data.materials.append(wool_material("WM_Hair", (0.085, 0.07, 0.062), scale=1.0, dirt=0.0, weave=0.0, mottle=2.2, noise_scale=170.0, ao_dist=0.02, rough=0.6))
    gg = bpy.data.objects[P + "_Glints"]
    gg.data.materials.clear()
    gm = bpy.data.materials.new("WA_GlintPrev")
    gm.use_nodes = True
    gb = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    gb.inputs["Emission Color"].default_value = (1.0, 0.82, 0.55, 1)
    gb.inputs["Emission Strength"].default_value = 6.0
    gg.data.materials.append(gm)
    gl = bpy.data.objects[P + "_Eyes"]
    gl.data.materials.clear()
    em = bpy.data.materials.new("WA_EyePrev")
    em.use_nodes = True
    next(n for n in em.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.42, 0.37, 0.30, 1)
    gl.data.materials.append(em)
    ir = bpy.data.objects[P + "_Irises"]
    ir.data.materials.clear()
    im_ = bpy.data.materials.new("WA_IrisPrev")
    im_.use_nodes = True
    next(n for n in im_.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.035, 0.022, 0.015, 1)
    ir.data.materials.append(im_)
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = False


# ------------------------------------------------------------------------------------------------- game meshes, bakes, export
TEXD = os.path.join(ROOT, "art", "blender", "textures", "aaa_wanderer")
OUTGLB = os.path.join(ROOT, "art", "models", "aaa", "wanderer.glb")
CLOTH_G = ["Coat", "Mantle", "Hood", "Tail", "SleeveL", "SleeveR", "BellL", "BellR", "Tunic", "ThighL", "ThighR", "ShinL", "ShinR"]
GEAR_G = ["BootL", "BootR", "Gear", "Satchel", "GloveL", "GloveR", "Staff", "OrbRings", "LanternFrame", "Hair"]
BUDGET = {"Coat": 12000, "Mantle": 4500, "Hood": 5500, "Tail": 400, "SleeveL": 1500, "SleeveR": 1500, "BellL": 2200, "BellR": 2200,
          "Tunic": 2200, "ThighL": 600, "ThighR": 600, "ShinL": 600, "ShinR": 600, "BootL": 2400, "BootR": 2400, "Gear": 3000,
          "Satchel": 1000, "GloveL": 3000, "GloveR": 3000, "Staff": 5500, "OrbRings": 1200, "LanternFrame": 1100, "OrbCore": 700,
          "LanternGlass": 450, "Eyes": 500, "Irises": 200, "Glints": 200, "Hair": 2200, "BodyHead": 7000}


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
    _lm(body)
    head = body.copy()
    head.data = body.data.copy()
    head.name = head.data.name = P + "_BodyHead"
    bpy.context.scene.collection.objects.link(head)
    bm = bmesh.new()
    bm.from_mesh(head.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if min(v.co.z for v in f.verts) < LM["nz"] - 0.057], context="FACES")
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
    for part in ["BodyHead"] + CLOTH_G + GEAR_G + ["OrbCore", "LanternGlass", "Eyes", "Irises", "Glints"]:
        t = _tris(bpy.data.objects[P + "_" + part])
        ratios[part] = min(1.0, BUDGET[part] / max(t, 1))
        print("WA tris %-13s %6d -> %6d" % (part, t, min(t, BUDGET[part])))
    K.game(P, ratios)
    _uv(CLOTH_G, 1.50, 1.0)
    for part in CLOTH_G:
        me = bpy.data.objects["G_" + part].data
        lv = np.empty(len(me.loops), np.int32)
        me.loops.foreach_get("vertex_index", lv)
        V = _verts(bpy.data.objects["G_" + part])[lv]
        uv2 = me.uv_layers.new(name="UV2")
        u = np.stack([(V[:, 0] + 0.6 * V[:, 1]) / WEAVE_TILE, V[:, 2] / WEAVE_TILE], axis=1)
        uv2.data.foreach_set("uv", u.ravel())
        me.uv_layers.active_index = 0
        me.uv_layers[0].active_render = True
    _uv(GEAR_G, 1.35, 1.0)
    _uv(["OrbCore", "LanternGlass", "Eyes", "Irises", "Glints"], 1.2, 0.0)
    for part in ["BodyHead"]:
        g = bpy.data.objects["G_" + part]
        print("WA head uv layers", [u.name for u in g.data.uv_layers])
    print("WA total game tris", sum(_tris(bpy.data.objects["G_" + p]) for p in ratios))


UV_MARGIN = 0.0008                   # island margin (fraction of the sheet): 0.003 packed the cloth atlas at 35% coverage, this one at 63% (the bake's own 8 px dilation fills the gaps)
WEAVE_TILE = 0.30                    # metres per tile of the detail weave (the game tiles wanderer_weave.png at this size)


def stage_weave():
    """the tiled weave detail for the game, derived from the CC0 linen (ambientCG Fabric030): a mid-grey luminance tile (multiply) and its normal"""
    os.makedirs(os.path.join(ROOT, "art", "models", "aaa"), exist_ok=True)
    for src, dst, grey in (("f030/Fabric030_1K-JPG_Color.jpg", "wanderer_weave.png", True), ("f030/Fabric030_1K-JPG_NormalGL.jpg", "wanderer_weave_n.png", False)):
        im = _ext_img(src)
        if im is None:
            raise SystemExit("WANDERER_EXT_TEX is not set (the ambientCG folder)")
        im.scale(512, 512)
        A = np.empty(512 * 512 * 4, np.float32)
        im.pixels.foreach_get(A)
        A = A.reshape(-1, 4)
        if grey:
            lum = A[:, :3].mean(1)
            lum = np.clip(0.94 + (lum - lum.mean()) * 1.1, 0.80, 1.0)          # neutral-ish: mean 0.94, a quiet thread contrast (it read as a sponge at 1.5 m)
            A[:, 0] = A[:, 1] = A[:, 2] = lum
        else:
            A[:, :3] = 0.5 + (A[:, :3] - 0.5) * 0.4                            # a gentle detail normal
        out = bpy.data.images.new("wv_" + dst, 512, 512, alpha=False, is_data=not grey)
        out.pixels.foreach_set(A.ravel())
        out.filepath_raw = os.path.join(ROOT, "art", "models", "aaa", dst)
        out.file_format = "PNG"
        out.save()
    print("WA weave tiles written")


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
    bpy.ops.uv.smart_project(angle_limit=angle, island_margin=UV_MARGIN, area_weight=area_weight, scale_to_bounds=False)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=UV_MARGIN, rotate=True)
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
        hi = K.high(P, 0.0, 0.8, _face_extra)
        hi.data.materials.clear()
        hi.data.materials.append(skin_material(K.joints(P) and {k: list(v) for k, v in K.joints(P).items()}))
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


LOD_PARTS = ["Coat", "Mantle", "Hood", "Tunic", "BellL", "BellR", "SleeveL", "SleeveR", "BootL", "BootR", "GloveL", "GloveR", "Gear", "Staff",
             "BodyHead", "Hair", "LanternFrame", "OrbRings"]
LOD_RATIOS = {"LOD1": 0.5, "LOD2": 0.25}
# the coat's own levels (Luke, 26 Nov): its full detail ships (the reduction keeps it: reduce_lib.KEEP) and its far levels are
# what the 4.5x cut left it near (LOD1 ~ the old reduced LOD0, LOD2 half of it); each level gets the coat's own clean-up
LOD_RATIOS_PART = {"Coat": {"LOD1": 0.25, "LOD2": 0.125}}


def stage_lods(parts=None):
    """G_<part>_LOD1 (50% of the triangles) and _LOD2 (25%): decimated copies, same weights, UVs and materials; the game shows them by distance
    (WandererLook sets their visibility ranges and the cloth chains' level of detail). The coat: its own ratios, and its layers cleaned
    again on each level (wanderer_clothfix.clean_layers: the decimation moves the cloth's and the lining's facets apart differently).
    The coat's sheet below the belt (stage skirt) is never decimated: it is cut off each level and every 2nd / 4th column and row
    of the full sheet hung under it again (wanderer_skirt.lod): a level's hem stays level, its bands straight on their texels."""
    from aaa import wanderer_clothfix as CF
    from aaa import wanderer_skirt as SKT
    from aaa import wanderer_sleeves as SLV
    out = {}
    for part in parts or LOD_PARTS:
        base = bpy.data.objects["G_" + part]
        if part.startswith("Bell") and SLV.built(part):       # (the rebuilt bell sleeves bring their own levels: rings thinned)
            continue
        if part.startswith("Sleeve") and int(base.get("clothfix_sleeve_end", 0)) > 0 and bpy.data.objects.get("G_%s_LOD1" % part):
            continue                                          # (the upper sleeves' levels are cut with them: wanderer_sleeves.trim_upper)
        for tag, ratio in LOD_RATIOS_PART.get(part, LOD_RATIOS).items():
            nm = "G_%s_%s" % (part, tag)
            old = bpy.data.objects.get(nm)
            if old:
                bpy.data.objects.remove(old, do_unlink=True)
            g = base.copy()
            g.data = base.data.copy()
            g.name = g.data.name = nm
            for c in base.users_collection:
                c.objects.link(g)
            g.hide_render = True
            sheet = part == "Coat" and SKT.is_built(base)
            if sheet:
                SKT.lod_strip(g)
            for m in list(g.modifiers):
                if m.type == "DECIMATE":
                    g.modifiers.remove(m)
            dec = g.modifiers.new("dec", "DECIMATE")
            dec.ratio = ratio
            dec.use_collapse_triangulate = True
            K._apply_mod(g, dec)
            if part == "Coat":
                CF.clean_layers(g, force=True)
            if sheet:
                SKT.lod(g, base, tag)
            out[nm] = _tris(g)
    print("WA lods", out)


def _prop_rolls():
    """the Prop_ bones' roll to 0, as the clip library has them: the clips key ABSOLUTE local rotations, so a roll offset of the staff bone (it was
    55 deg after the grip stage re-aimed the bone) swings the staff in a rotated plane. Roll moves no mesh: the bones' rest matrices are what the
    glb's inverse binds are computed from."""
    arm = bpy.data.objects["UmbralHumanoid"]
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n in ("Prop_Staff", "Prop_Orb", "Prop_Lantern"):
        arm.data.edit_bones[n].roll = 0.0
    # the toes rest 2 cm above the ground, as the library rig's do (skeleton.py): the clips' foot planting is then consistent (this model's were 0.9 cm)
    for side in ("Left", "Right"):
        eb = arm.data.edit_bones
        eb[side + "Foot"].tail.z = 0.02
        eb[side + "Toes"].head.z = 0.02
        eb[side + "Toes"].tail.z = 0.02
    bpy.ops.object.mode_set(mode="OBJECT")


def stage_export():
    """Materials on the game meshes and the glb (armature UmbralHumanoid, Cloth_ and Prop_ bones)."""
    _prop_rolls()
    skin = _game_mat("WA_Skin", "skin", False, emit=False)
    cloth = _game_mat("WA_Cloth", "cloth", True)
    gear = _game_mat("WA_Gear", "gear", True)
    glass = K.glow_material("WA_Glass", (1.0, 0.6, 0.26), 2.5)
    orb = K.glow_material("WA_Orb", (0.31, 0.19, 1.0), 4.0)
    eye = bpy.data.materials.new("WA_Eye")
    eye.use_nodes = True
    next(n for n in eye.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.42, 0.37, 0.30, 1)
    next(n for n in eye.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Roughness"].default_value = 0.2
    glint = K.glow_material("WA_Glint", (1.0, 0.82, 0.55), 6.0)
    iris = bpy.data.materials.new("WA_Iris")
    iris.use_nodes = True
    ib = next(n for n in iris.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    ib.inputs["Base Color"].default_value = (0.035, 0.022, 0.015, 1)
    ib.inputs["Roughness"].default_value = 0.08
    stage_lods()
    mats = {"BodyHead": skin, "OrbCore": orb, "LanternGlass": glass, "Eyes": eye, "Irises": iris, "Glints": glint}
    parts = ["BodyHead"] + CLOTH_G + GEAR_G + ["OrbCore", "LanternGlass", "Eyes", "Irises", "Glints"]
    parts += ["%s_%s" % (p, t) for p in LOD_PARTS for t in LOD_RATIOS]
    for p in parts:
        g = bpy.data.objects["G_" + p]
        g.data.materials.clear()
        g.data.materials.append(mats.get(p.split("_LOD")[0]) or (cloth if p.split("_LOD")[0] in CLOTH_G else gear))
        g.hide_render = False
    os.makedirs(os.path.dirname(OUTGLB), exist_ok=True)
    K.export(OUTGLB, parts)


def stage_coat():
    """the coat alone into the shipped glb (round 13, Luke: the full-detail coat back): G_Coat and its own levels (and the tunic that
    clothfix trims to it) exported with the rig and spliced into art/models/aaa/wanderer.glb (tools/blender/glb_splice.py), so every
    other mesh stays as the 4.5x reduction left it. The reduction keeps the coat (reduce_lib.KEEP). Run after clothfix and skirt:
    tools/blender/run_guarded.sh blender -b --python tools/blender/wanderer_aaa.py -- --stage clothfix,skirt,coat
    The cloth atlas maps in the glb are replaced by the files where they differ (the skirt's new texels: wanderer_skirt.stamp).
    Then tools/blender/aaa/wanderer_hoodfix.py, as after every export (this stage leaves the hood as the glb has it)."""
    import tempfile
    import glb_splice
    from aaa import wanderer_skirt as SKT
    for im in bpy.data.images:                        # (the blend's atlases pointed into a deleted worktree: relative to the blend)
        if "/art/blender/textures/" in im.filepath:
            im.filepath = "//textures/" + im.filepath.split("/art/blender/textures/")[1]
    _prop_rolls()
    stage_lods(["Coat", "Tunic"])                     # (the tunic: what clothfix trims of it follows the coat)
    cloth = _game_mat("WA_Cloth", "cloth", True)
    names = ["%s%s" % (p, t) for p in ("Coat", "Tunic") for t in [""] + ["_" + x for x in LOD_RATIOS_PART.get(p, LOD_RATIOS)]]
    for p in names:
        g = bpy.data.objects["G_" + p]
        g.data.materials.clear()
        g.data.materials.append(cloth)
        g.hide_render = False
    tmp = os.path.join(tempfile.gettempdir(), "wanderer_coat_%d.glb" % os.getpid())
    K.export(tmp, names)
    with open(OUTGLB, "rb") as f:
        old = f.read()
    with open(tmp, "rb") as f:
        new = f.read()
    # the splice keeps the shipped skin (its inverse binds): the new coat's must be the same, joint by joint
    jo, bo = glb_splice.parse(old)
    jn, bn = glb_splice.parse(new)

    def binds(j, b):
        sk = j["skins"][0]
        m = glb_splice.acc_values(j, b, sk["inverseBindMatrices"])
        return {j["nodes"][ni]["name"]: m[k * 16:k * 16 + 16] for k, ni in enumerate(sk["joints"])}
    b_old, b_new = binds(jo, bo), binds(jn, bn)
    worst = max(max(abs(x - y) for x, y in zip(b_old[k], v)) for k, v in b_new.items() if k in b_old)
    print("WA coat: inverse binds differ by at most %.2e" % worst)
    if worst > 1e-3:
        raise SystemExit("WA coat: the rig's binds differ from the shipped glb's")
    # (the box test at 0.5 m: stage skirt takes the tunic's faces under the belt away, 0.36 m of its box)
    glb, report = glb_splice.splice(old, new, only={"G_" + p for p in names}, skinned_tol=0.5)
    os.remove(tmp)
    for r in report:
        print("WA coat splice:", r)
    if report:
        raise SystemExit("WA coat: the splice kept the old coat (see above)")
    glb, maps = SKT.glb_images(glb)
    with open(OUTGLB, "wb") as f:
        f.write(glb)
    print("WA coat spliced", {p: _tris(bpy.data.objects["G_" + p]) for p in names}, "cloth maps replaced:", maps or "none")


def stage_clothfix():
    """the robe made to hold up in motion: the back fuller, the front split closed over the thighs, the legs' weights off the
    coat, smoothed weights, the mantle's collar under the hood's rim (tools/blender/aaa/wanderer_clothfix.py); then export"""
    from aaa import wanderer_clothfix as CF
    CF.run()


def stage_skirt():
    """the coat below the belt rebuilt (Luke, 2 Dec): one sheet with a wrap-over front, a level hem, a straight gold band round the
    hem and one down the centre front on new texels (tools/blender/aaa/wanderer_skirt.py); after clothfix, before coat or export"""
    from aaa import wanderer_skirt as SKT
    SKT.run()


def stage_gloves():
    """the gloves rebuilt with forearms and the staff's grip brought under the fist (Luke, 2 Dec; tools/blender/aaa/wanderer_gloves.py),
    their levels made, and they alone exported and spliced into the shipped glb as stage coat does it. Run WITHOUT the reduction
    hook (run_guarded.sh blender -b --python ..., not run.sh): the gloves and the staff ship as built (reduce_lib.KEEP)."""
    import tempfile
    import glb_splice
    from aaa import wanderer_gloves as GL
    for im in bpy.data.images:
        if "/art/blender/textures/" in im.filepath:
            im.filepath = "//textures/" + im.filepath.split("/art/blender/textures/")[1]
    _prop_rolls()
    GL.run()
    stage_lods(["GloveL", "GloveR", "Staff", "Gear"])
    gear = _game_mat("WA_Gear", "gear", True)
    names = ["%s%s" % (p, t) for p in ("GloveL", "GloveR", "Staff", "Gear") for t in ("", "_LOD1", "_LOD2")]
    for p in names:
        g = bpy.data.objects["G_" + p]
        g.data.materials.clear()
        g.data.materials.append(gear)
        g.hide_render = False
    tmp = os.path.join(tempfile.gettempdir(), "wanderer_gloves_%d.glb" % os.getpid())
    K.export(tmp, names)
    with open(OUTGLB, "rb") as f:
        old = f.read()
    with open(tmp, "rb") as f:
        new = f.read()
    os.remove(tmp)
    # (the box test at 0.5 m: a glove now reaches 0.17 m up the forearm)
    glb, report = glb_splice.splice(old, new, only={"G_" + p for p in names}, skinned_tol=0.5)
    for r in report:
        print("WA gloves splice:", r)
    if report:
        raise SystemExit("WA gloves: the splice kept the old meshes (see above)")
    with open(OUTGLB, "wb") as f:
        f.write(glb)
    print("WA gloves spliced", {p: _tris(bpy.data.objects["G_" + p]) for p in names})


def stage_belt():
    """the belt's band: its rims on its own leather texels, the thighs out of its weights (tools/blender/aaa/wanderer_belt.py); the
    gear's levels made again from it and G_Gear alone spliced into the shipped glb, as stage gloves does it. Run WITHOUT the
    reduction hook."""
    import tempfile
    import glb_splice
    from aaa import wanderer_belt as BT
    for im in bpy.data.images:
        if "/art/blender/textures/" in im.filepath:
            im.filepath = "//textures/" + im.filepath.split("/art/blender/textures/")[1]
    _prop_rolls()
    BT.run()
    BT.coat_lining()                  # (2 Dec, late: the coat's lining under the band, spliced with the gear)
    stage_lods(["Gear"])
    gear = _game_mat("WA_Gear", "gear", True)
    cloth = _game_mat("WA_Cloth", "cloth", True)
    names = ["Gear%s" % t for t in ("", "_LOD1", "_LOD2")] + ["Coat%s" % t for t in ("", "_LOD1", "_LOD2")]
    for p in names:
        g = bpy.data.objects["G_" + p]
        g.data.materials.clear()
        g.data.materials.append(cloth if p.startswith("Coat") else gear)
        g.hide_render = False
    tmp = os.path.join(tempfile.gettempdir(), "wanderer_belt_%d.glb" % os.getpid())
    K.export(tmp, names)
    with open(OUTGLB, "rb") as f:
        old = f.read()
    with open(tmp, "rb") as f:
        new = f.read()
    os.remove(tmp)
    glb, report = glb_splice.splice(old, new, only={"G_" + p for p in names}, skinned_tol=0.5)
    for r in report:
        print("WA belt splice:", r)
    if report:
        raise SystemExit("WA belt: the splice kept the old meshes (see above)")
    with open(OUTGLB, "wb") as f:
        f.write(glb)
    print("WA belt spliced", {p: _tris(bpy.data.objects["G_" + p]) for p in names})


def stage_legs():
    """his legs under the robe made new (tools/blender/aaa/wanderer_legs.py: trousers and puttee wraps on the old legs' line, weighted,
    on their own clean texels), exported alone and spliced into the shipped glb as stage belt does it. Run WITHOUT the reduction
    hook: the legs ship as built (reduce_lib.KEEP)."""
    import tempfile
    import glb_splice
    from aaa import wanderer_legs as LG
    for im in bpy.data.images:
        if "/art/blender/textures/" in im.filepath:
            im.filepath = "//textures/" + im.filepath.split("/art/blender/textures/")[1]
    _prop_rolls()
    LG.run()
    cloth = _game_mat("WA_Cloth", "cloth", True)
    names = [p for p in ("ThighL", "ThighR", "ShinL", "ShinR")]
    for p in names:
        g = bpy.data.objects["G_" + p]
        g.data.materials.clear()
        g.data.materials.append(cloth)
        g.hide_render = False
    tmp = os.path.join(tempfile.gettempdir(), "wanderer_legs_%d.glb" % os.getpid())
    K.export(tmp, names)
    with open(OUTGLB, "rb") as f:
        old = f.read()
    with open(tmp, "rb") as f:
        new = f.read()
    os.remove(tmp)
    glb, report = glb_splice.splice(old, new, only={"G_" + p for p in names}, skinned_tol=0.5)
    for r in report:
        print("WA legs splice:", r)
    if report:
        raise SystemExit("WA legs: the splice kept the old meshes (see above)")
    with open(OUTGLB, "wb") as f:
        f.write(glb)
    print("WA legs spliced", {p: _tris(bpy.data.objects["G_" + p]) for p in names})


def stage_sleeves():
    """the bell sleeves rebuilt from the elbow down: straight ends, a straight band at the end on the skirt's texels, no lining; the
    upper sleeves made new from the shoulder (one tube round the arm, its cap inside the coat's shoulder) and the bells' weights
    set round the arm (tools/blender/aaa/wanderer_sleeves.py: its own levels of detail), exported alone and spliced into the
    shipped glb as stage coat does it. Run WITHOUT the reduction hook, after stage skirt (its tiles must be in the atlas)."""
    import tempfile
    import glb_splice
    from aaa import wanderer_sleeves as SL
    for im in bpy.data.images:
        if "/art/blender/textures/" in im.filepath:
            im.filepath = "//textures/" + im.filepath.split("/art/blender/textures/")[1]
    _prop_rolls()
    SL.run()
    cloth = _game_mat("WA_Cloth", "cloth", True)
    names = ["%s%s" % (p, t) for p in ("BellL", "BellR", "SleeveL", "SleeveR") for t in ("", "_LOD1", "_LOD2")]
    for p in names:
        g = bpy.data.objects["G_" + p]
        g.data.materials.clear()
        g.data.materials.append(cloth)
        g.hide_render = False
    tmp = os.path.join(tempfile.gettempdir(), "wanderer_sleeves_%d.glb" % os.getpid())
    K.export(tmp, names)
    with open(OUTGLB, "rb") as f:
        old = f.read()
    with open(tmp, "rb") as f:
        new = f.read()
    os.remove(tmp)
    glb, report = glb_splice.splice(old, new, only={"G_" + p for p in names}, skinned_tol=0.5)
    for r in report:
        print("WA sleeves splice:", r)
    if report:
        raise SystemExit("WA sleeves: the splice kept the old meshes (see above)")
    with open(OUTGLB, "wb") as f:
        f.write(glb)
    print("WA sleeves spliced", {p: _tris(bpy.data.objects["G_" + p]) for p in names})


def stage_recolor():
    """re-tint the soft goods of a finished blend (CLOTH_TINT, TUNIC_TINT) without touching geometry or UVs; then bake cloth again"""
    for part in ("Coat", "SleeveL", "SleeveR", "BellL", "BellR", "Mantle", "Hood", "Tail"):
        ob = bpy.data.objects[P + "_" + part]
        for i, sl in enumerate(ob.material_slots):
            if sl.material and sl.material.name.startswith("WM_%s_cloth" % part):
                sl.material = wool_material("WM2_%s_cloth_%d" % (part, i), CLOTH_TINT[part])
    for part in ("Tunic", "Coat"):
        ob = bpy.data.objects[P + "_" + part]
        for i, sl in enumerate(ob.material_slots):
            if part == "Coat" and not (sl.material and sl.material.name.startswith("WM_Coat_tunic")):
                continue
            ob.material_slots[i].material = wool_material("WM2_%s_tunic_%d" % (part, i), TUNIC_TINT, quilt=True, dirt=1.3)
        if part == "Tunic" and not ob.material_slots:
            ob.data.materials.append(wool_material("WM2_Tunic", TUNIC_TINT, quilt=True, dirt=1.3))
    print("WA recolor done")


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


def _stitch(paths, out, rows=None):
    ims = []
    for r in paths:
        im = bpy.data.images.load(r)
        A = np.empty(im.size[0] * im.size[1] * 4, np.float32)
        im.pixels.foreach_get(A)
        ims.append(A.reshape(im.size[1], im.size[0], 4))
    cols = rows or len(ims)
    lines = []
    for i in range(0, len(ims), cols):
        lines.append(np.concatenate(ims[i:i + cols], axis=1))
    big = np.concatenate(lines[::-1], axis=0)
    im = bpy.data.images.new("stitch", big.shape[1], big.shape[0], alpha=False)
    im.pixels.foreach_set(big.ravel())
    im.filepath_raw = out
    im.file_format = "PNG"
    im.save()
    for r in paths:
        os.remove(r)


def stage_closeups(name="closeups"):
    """the face, the right hand with the staff and the left hand with the lantern, three views each, full size"""
    K.look_setup = _look
    os.makedirs(os.path.join(ROOT, "shots", "aaa", "wanderer"), exist_ok=True)
    game = any(o.name.startswith("G_") for o in bpy.data.objects)
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = game != o.name.startswith("G_")
    body = bpy.data.objects[P + "_Body"]
    scn = bpy.context.scene
    _look()
    cam = bpy.data.objects.get("RV_Cam") or bpy.data.objects.new("RV_Cam", bpy.data.cameras.new("RV_Cam"))
    if cam.name not in scn.collection.objects:
        scn.collection.objects.link(cam)
    scn.camera = cam
    cam.data.lens = 85
    scn.render.resolution_x = scn.render.resolution_y = 560
    _lm(body)
    shots = [((0.0, -0.09, LM["ez"] + 0.03), 0.85, ((0.25, -1, 0.12), (0.9, -1, 0.15), (-0.9, -1, 0.15))),
             (tuple(body["grip_r2"]), 0.55, ((0.2, -1, 0.3), (-1, -0.2, 0.3), (0.3, 0.2, 1.0))),
             (tuple(body["grip_l2"]), 0.55, ((-0.2, -1, 0.3), (1, -0.2, 0.3), (0.0, 0.2, 1.0)))]
    out = []
    for i, (ctr, dist, dirs) in enumerate(shots):
        for j, d in enumerate(dirs):
            v = Vector(d).normalized()
            cam.location = Vector(ctr) + v * dist
            cam.rotation_euler = (Vector(ctr) - cam.location).to_track_quat("-Z", "Y").to_euler()
            p = os.path.join(ROOT, "shots", "aaa", "wanderer", "cu_%d_%d.png" % (i, j))
            scn.render.filepath = p
            bpy.ops.render.render(write_still=True)
            out.append(p)
    _stitch(out, os.path.join(ROOT, "shots", "aaa", "wanderer", name + ".png"), rows=3)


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
