"""The character kit proven on the Wretch (24 Nov, tools/blender/aaa_wretch_live.py + art/blender/aaa_wretch_live.blend):
every humanoid of the cast is built with these steps, one character a spec (tools/blender/aaa_chars/<kind>.py).

  body(spec)            MakeHuman base through MPFB (CC0), shaped by macros + targets; helpers cut, joint landmarks kept
  high(spec)            the body subdivided twice + anatomy/skin displacement (strength from the spec)
  eyes / claws          glowing eyes in the sockets; horn claws on the finger tips
  garment_tube(...)     a skirt/robe/kilt/apron simulated with Blender's cloth sim on the body, then torn
  wraps / rope_belt     cloth strips spiralling the limbs; a twisted rope round the waist
  hard_plate(...)       a bevelled armour plate shell offset from the body over a region (pauldrons, breastplates)
  rig()                 UmbralHumanoid fitted to the body's own MakeHuman joints (tools/blender/aaa/skeleton.py names)
  bind()                heat weights on the body; clothes by weight transfer; rigid parts on their nearest bone
  game(ratios)          decimated game meshes (G_*), tri budget per part
  uv_gear()             one smart-UV atlas over every non-body game mesh
  bake(size, gear)      CPU bakes: body albedo/normal/AO/rough from the high; gear from the full-res parts; ORM packed
  export(path)          materials (+ emissive eyes) and the GLB (armature named UmbralHumanoid for aaa_import's retarget)

Memory (the Mac crashed 24 Nov): run headless under tools/blender/run_guarded.sh, Cycles on the CPU, one stage per
process when a stage is heavy (the bakes), never raise the guard. Every object is named "<P>_<part>" (P = spec PREFIX).

    blender -b --python tools/blender/aaa_char.py -- --kind gaunt --stage all   (see tools/blender/aaa_char.py)
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))

# ---------------------------------------------------------------------------------------------------------------- body


def body(prefix, macro, targets):
    """<prefix>_Body: the shaped MakeHuman body (13k quads), helpers removed, joint landmarks in ["joints"]."""
    from bl_ext.blender_org.mpfb.services.humanservice import HumanService
    from bl_ext.blender_org.mpfb.services.targetservice import TargetService
    from bl_ext.blender_org.mpfb.services.locationservice import LocationService
    md = TargetService.get_default_macro_info_dict()
    md.update(macro)
    h = HumanService.create_human(macro_detail_dict=md)
    h.name = prefix + "_Body"
    tdir = LocationService.get_mpfb_data("targets")
    for k, v in targets.items():
        p = os.path.join(tdir, k + ".target.gz")
        if os.path.exists(p):
            TargetService.load_target(h, p, weight=v)
        else:
            print("AAA_KIT missing target", k)
    TargetService.bake_targets(h)
    me = h.data
    acc = {}
    for v in me.vertices:
        for gr in v.groups:
            nm = h.vertex_groups[gr.group].name
            if nm.startswith("joint-") and gr.weight > 0.5:
                acc.setdefault(nm[6:], []).append(v.co.copy())
    h["joints"] = json.dumps({k: list(sum(L, Vector()) / len(L)) for k, L in acc.items()})
    bodyg = h.vertex_groups["body"].index
    keep = {v.index for v in me.vertices if any(gr.group == bodyg and gr.weight > 0.5 for gr in v.groups)}
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    for m in list(h.modifiers):
        h.modifiers.remove(m)
    h.vertex_groups.clear()
    return h


def joints(prefix):
    return {k: np.array(v) for k, v in json.loads(bpy.data.objects[prefix + "_Body"]["joints"]).items()}


def joints_v(prefix):
    return {k: Vector(v) for k, v in json.loads(bpy.data.objects[prefix + "_Body"]["joints"]).items()}


def _apply_mod(o, mod):
    bpy.context.view_layer.objects.active = o
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def high(prefix, starve=1.0, skin=1.0, extra=None):
    """<prefix>_High: the body subdivided twice with the anatomy (starve: 0 none .. 1 the Wretch) and skin passes;
    `extra(P, N, J) -> D` adds a character's own displacement (scars, growths, brands)."""
    import importlib
    import aaa_wretch_live as W
    importlib.reload(W)
    src = bpy.data.objects[prefix + "_Body"]
    old = bpy.data.objects.get(prefix + "_High")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    hi = src.copy()
    hi.data = src.data.copy()
    hi.name = hi.data.name = prefix + "_High"
    bpy.context.scene.collection.objects.link(hi)
    for m in list(hi.modifiers):
        hi.modifiers.remove(m)
    hi.parent = None
    sub = hi.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 2
    _apply_mod(hi, sub)
    me = hi.data
    n = len(me.vertices)
    J = joints(prefix)
    P = np.empty(n * 3)
    me.vertices.foreach_get("co", P)
    P = P.reshape(-1, 3)
    N = np.empty(n * 3)
    me.vertices.foreach_get("normal", N)
    N = N.reshape(-1, 3)
    D = W.anatomy(P, J) * starve + W.skin(P, J) * skin
    if extra:
        D += extra(P, N, J)
    me.vertices.foreach_set("co", (P + N * D[:, None]).ravel())
    me.update()
    hi.hide_render = False
    return hi

# ------------------------------------------------------------------------------------------------------------ features


def eyes(prefix, radius=0.0118, sink=0.003):
    J = joints_v(prefix)
    bm = bmesh.new()
    for s in ("l", "r"):
        m = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=radius)
        bmesh.ops.translate(bm, verts=m["verts"], vec=J[s + "-eye"] + Vector((0, sink, 0)))
    return _obj(prefix + "_Eyes", bm)


def claws(prefix, length=0.032, curl=0.011, thumb=0.8):
    J = joints_v(prefix)
    bm = bmesh.new()
    for s in ("l", "r"):
        for f in range(1, 6):
            a, b = J.get("%s-finger-%d-3" % (s, f)), J.get("%s-finger-%d-4" % (s, f))
            if a is None or b is None:
                continue
            d = (b - a).normalized()
            L = length * (thumb if f == 1 else 1.0)
            side = d.cross(Vector((0, 0, 1)))
            if side.length < 1e-4:
                side = d.cross(Vector((0, 1, 0)))
            side.normalize()
            up = side.cross(d).normalized()
            rings, segs = 7, 8
            base = b - d * 0.004
            R = []
            for i in range(rings):
                t = i / (rings - 1)
                r = 0.0042 * (1 - t) ** 0.85 + 0.0003
                ctr = base + d * (L * t) - up * (curl * t * t)
                tang = (d * L - up * (2 * curl * t)).normalized()
                sd = tang.cross(up).normalized()
                u2 = sd.cross(tang).normalized()
                R.append([bm.verts.new(ctr + sd * math.cos(2 * math.pi * k / segs) * r * 1.15 + u2 * math.sin(2 * math.pi * k / segs) * r * 0.85) for k in range(segs)])
            for i in range(rings - 1):
                for k in range(segs):
                    bm.faces.new((R[i][k], R[i][(k + 1) % segs], R[i + 1][(k + 1) % segs], R[i + 1][k]))
            tip = bm.verts.new(base + d * (L * 1.06) - up * curl * 1.1)
            for k in range(segs):
                bm.faces.new((R[-1][k], R[-1][(k + 1) % segs], tip))
    return _obj(prefix + "_Claws", bm)


def _obj(name, bm, smooth=True):
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    for p in me.polygons:
        p.use_smooth = smooth
    return o


def _waist(prefix, z):
    """(half-width x, half-depth y, centre y) of the body's section at height z (arms excluded)."""
    b = bpy.data.objects[prefix + "_Body"]
    n = len(b.data.vertices)
    P = np.empty(n * 3)
    b.data.vertices.foreach_get("co", P)
    P = P.reshape(-1, 3)
    s = (np.abs(P[:, 2] - z) < 0.012) & (np.abs(P[:, 0]) < 0.2)
    return float(np.abs(P[s, 0]).max()), float((P[s, 1].max() - P[s, 1].min()) / 2), float((P[s, 1].max() + P[s, 1].min()) / 2)


def collider(prefix, on=True):
    b = bpy.data.objects[prefix + "_Body"]
    has = [m for m in b.modifiers if m.type == "COLLISION"]
    if on and not has:
        b.modifiers.new("collide", "COLLISION")
        b.collision.thickness_outer = 0.006
        b.collision.cloth_friction = 8
    if not on:
        for m in has:
            b.modifiers.remove(m)


def garment_tube(name, prefix, z_top, z_bottom, flare=0.16, cinch=0.995, segs=72, rings=30, frames=130,
                 bending=0.08, mass=0.35, tear=1.0, holes=1.0, slit=True, seed=0.0):
    """A skirt/kilt/robe/apron: a flared tube pinned at z_top, draped on the body by Blender's cloth sim (self
    collision), then torn (ragged hem with tatters, worn holes, a slit). tear/holes 0 keep it whole."""
    scn = bpy.context.scene
    collider(prefix, True)
    a0, b0, cy0 = _waist(prefix, z_top - 0.01)
    a0, b0 = a0 * cinch, b0 * cinch
    bm = bmesh.new()
    R = []
    for i in range(rings):
        t = i / (rings - 1)
        z = z_top + (z_bottom - z_top) * t
        a = a0 + flare * t ** 1.1
        b = b0 + flare * 0.82 * t ** 1.1
        cy = cy0 - 0.015 * t
        R.append([bm.verts.new(Vector((a * math.sin(2 * math.pi * k / segs), cy - b * math.cos(2 * math.pi * k / segs), z))) for k in range(segs)])
    for i in range(rings - 1):
        for k in range(segs):
            bm.faces.new((R[i][k], R[i][(k + 1) % segs], R[i + 1][(k + 1) % segs], R[i + 1][k]))
    o = _obj(name, bm, smooth=False)
    me = o.data
    pin = o.vertex_groups.new(name="pin")
    pin.add([v.index for v in me.vertices if v.co.z > z_top - 0.012], 1.0, "REPLACE")
    cl = o.modifiers.new("cloth", "CLOTH")
    s = cl.settings
    s.quality = 10
    s.mass = mass
    s.tension_stiffness = 8
    s.compression_stiffness = 4
    s.bending_stiffness = bending
    s.air_damping = 2.0
    s.vertex_group_mass = "pin"
    cl.collision_settings.distance_min = 0.004
    cl.collision_settings.use_self_collision = True
    cl.collision_settings.self_distance_min = 0.003
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = frames
    for f in range(1, frames + 1):
        scn.frame_set(f)
    _apply_mod(o, cl)
    scn.frame_set(1)
    if tear > 0 or holes > 0 or slit:
        bm = bmesh.new()
        bm.from_mesh(me)
        zs = [v.co.z for v in bm.verts]
        ztop, zbot = max(zs), min(zs)
        kill = []
        for f in bm.faces:
            c = f.calc_center_median()
            ang = math.atan2(c.x, -(c.y + 0.03))
            hem = zbot + tear * (0.07 + 0.05 * noise.noise(Vector((ang * 2.3, seed, 0))) - 0.035 * abs(math.sin(ang * 7.0 + 1.3)) ** 3)
            tatter = noise.noise(Vector((ang * 9.0, 3.1 + seed, 0))) > 0.35
            if tear > 0 and c.z < hem and not (tatter and c.z > zbot + 0.005):
                kill.append(f)
            elif holes > 0 and c.z < ztop - 0.08 and noise.noise(Vector((ang * 3.0, c.z * 14.0, 7.7 + seed))) > 0.62 - 0.07 * holes:
                kill.append(f)
            elif slit and -1.75 < ang < -1.6 and c.z < zbot + 0.22:
                kill.append(f)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(me)
        bm.free()
    for p in me.polygons:
        p.use_smooth = True
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    o.vertex_groups.clear()
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.004
    so.offset = 1.0
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    return o


def _limb_r(P, a, b, t):
    ab = np.array(b - a)
    L = np.linalg.norm(ab)
    d = ab / L
    rel = P - np.array(a)
    s = rel @ d
    sel = np.abs(s - t * L) < 0.01
    r = np.linalg.norm(rel[sel] - np.outer(s[sel], d), axis=1)
    r = r[r < 0.09]
    return float(np.median(r)) if len(r) else 0.04


def wraps(name, prefix, limbs=(("elbow", "hand", 0.35, 0.95, 5.5, 0.016), ("knee", "ankle", 0.45, 0.95, 4.5, 0.02))):
    """Cloth strips spiralling the limbs: (from joint, to joint, t0, t1, turns, width) per limb pair, both sides."""
    J = joints_v(prefix)
    b = bpy.data.objects[prefix + "_Body"]
    n = len(b.data.vertices)
    P = np.empty(n * 3)
    b.data.vertices.foreach_get("co", P)
    P = P.reshape(-1, 3)
    bm = bmesh.new()
    for s in ("l", "r"):
        for (ja, jb, t0, t1, turns, width) in limbs:
            a, c = J[s + "-" + ja], J[s + "-" + jb]
            d = (c - a).normalized()
            L = (c - a).length
            side = d.cross(Vector((0, 0, 1)))
            if side.length < 1e-3:
                side = d.cross(Vector((0, 1, 0)))
            side.normalize()
            up = d.cross(side).normalized()
            steps = int(turns * 28)
            prev = None
            for i in range(steps + 1):
                u = i / steps
                t = t0 + (t1 - t0) * u
                ang = 2 * math.pi * turns * u
                r = _limb_r(P, a, c, t) + 0.0045 + 0.0015 * noise.noise(Vector((u * 20, 1.0 if s == "l" else 5.0, 0)))
                rad = side * math.cos(ang) + up * math.sin(ang)
                ctr = a + d * (t * L) + rad * r
                w = d * (width * 0.5)
                ring = [bm.verts.new(ctr - w), bm.verts.new(ctr + w), bm.verts.new(ctr + w + rad * 0.003), bm.verts.new(ctr - w + rad * 0.003)]
                if prev:
                    for k in range(4):
                        bm.faces.new((prev[k], prev[(k + 1) % 4], ring[(k + 1) % 4], ring[k]))
                prev = ring
    return _obj(name, bm)


def rope_belt(name, prefix, z, strands=2, thick=0.0042, twist=14):
    a0, b0, cy0 = _waist(prefix, z)
    a0, b0 = a0 + 0.006, b0 + 0.006
    bm = bmesh.new()
    for strand in range(strands):
        prev = None
        segs = 140
        for i in range(segs + 1):
            a = 2 * math.pi * i / segs
            tw = a * twist + strand * 2 * math.pi / strands
            out = Vector((math.sin(a), -math.cos(a), 0))
            c = Vector((a0 * math.sin(a), cy0 - b0 * math.cos(a), z)) + Vector((0, 0, thick * math.sin(tw))) + out * thick * 0.7 * math.cos(tw)
            ring = [bm.verts.new(c + (out * math.cos(2 * math.pi * k / 6) + Vector((0, 0, 1)) * math.sin(2 * math.pi * k / 6)) * thick) for k in range(6)]
            if prev:
                for k in range(6):
                    bm.faces.new((prev[k], prev[(k + 1) % 6], ring[(k + 1) % 6], ring[k]))
            prev = ring
    return _obj(name, bm)


def hard_plate(name, prefix, centre, radius, offset=0.012, thickness=0.006, bevel=0.002, falloff=1.0):
    """An armour plate: the body's surface within `radius` of `centre` (a Vector), lifted `offset` along its normals,
    given thickness and a bevelled edge (pauldrons, breastplates, greaves, bone plates). Shape it after with a sculpt
    or by scaling; wear comes from the bake + the iron/bone smart material."""
    b = bpy.data.objects[prefix + "_Body"]
    bm = bmesh.new()
    bm.from_mesh(b.data)
    keep = {v for v in bm.verts if (v.co - centre).length < radius}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(v in keep for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * offset * (1.0 - falloff * 0.3 * ((v.co - centre).length / radius) ** 2)
    o = _obj(name, bm)
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = thickness
    so.offset = 1.0
    bv = o.modifiers.new("bevel", "BEVEL")
    bv.width = bevel
    bv.segments = 2
    bv.limit_method = "ANGLE"
    return o

# ------------------------------------------------------------------------------------------------------------ the rig


def rig(prefix):
    """UmbralHumanoid fitted to the body's MakeHuman joints (spine: pelvis, spine-4, spine-2, spine-1, neck, head, head-2)."""
    import importlib
    from aaa import skeleton
    importlib.reload(skeleton)
    J = joints_v(prefix)
    old = bpy.data.objects.get("UmbralHumanoid")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    arm = skeleton.build(name="UmbralHumanoid")
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for bb in eb:
        bb.use_connect = False

    def put(bn, h, t):
        eb[bn].head = h
        eb[bn].tail = t
    put("Hips", J["pelvis"], J["spine-4"])
    put("Spine", J["spine-4"], J["spine-2"])
    put("Chest", J["spine-2"], J["spine-1"])
    put("UpperChest", J["spine-1"], J["neck"])
    put("Neck", J["neck"], J["head"])
    put("Head", J["head"], J["head-2"])
    put("Jaw", J["head"] + Vector((0, -0.02, -0.03)), J["jaw"] + Vector((0, -0.035, -0.02)))
    for s, sd in (("Left", "l"), ("Right", "r")):
        put(s + "Eye", J[sd + "-eye"], J[sd + "-eye"] + Vector((0, -0.03, 0)))
        put(s + "Shoulder", J[sd + "-clavicle"], J[sd + "-shoulder"])
        put(s + "UpperArm", J[sd + "-shoulder"], J[sd + "-elbow"])
        put(s + "LowerArm", J[sd + "-elbow"], J[sd + "-hand"])
        put(s + "Hand", J[sd + "-hand"], J[sd + "-finger-3-1"])
        put(s + "ThumbMetacarpal", J[sd + "-finger-1-1"], J[sd + "-finger-1-2"])
        put(s + "ThumbProximal", J[sd + "-finger-1-2"], J[sd + "-finger-1-3"])
        put(s + "ThumbDistal", J[sd + "-finger-1-3"], J[sd + "-finger-1-4"])
        for f, nm in ((2, "Index"), (3, "Middle"), (4, "Ring"), (5, "Little")):
            a, b, c = J["%s-finger-%d-2" % (sd, f)], J["%s-finger-%d-3" % (sd, f)], J["%s-finger-%d-4" % (sd, f)]
            put(s + nm + "Proximal", a, b)
            put(s + nm + "Intermediate", b, c)
            put(s + nm + "Distal", c, c + (c - b) * 0.8)
        put(s + "UpperLeg", J[sd + "-upper-leg"], J[sd + "-knee"])
        put(s + "LowerLeg", J[sd + "-knee"], J[sd + "-ankle"])
        put(s + "Foot", J[sd + "-ankle"], J[sd + "-foot-1"])
        put(s + "Toes", J[sd + "-foot-1"], J[sd + "-foot-2"])
    for bb in eb:
        if bb.parent:
            bb.use_connect = (bb.head - bb.parent.tail).length < 1e-4
    bpy.ops.armature.select_all(action="SELECT")
    bpy.ops.armature.calculate_roll(type="GLOBAL_POS_Z")
    bpy.ops.object.mode_set(mode="OBJECT")
    bad = skeleton.check(arm)
    if bad:
        raise RuntimeError("UmbralHumanoid fit: %s" % bad)
    return arm


def bind(prefix, cloth_parts=(), rigid_parts=None):
    """Heat weights on <prefix>_Body; cloth parts take the body's weights (nearest surface); rigid parts (name ->
    function(world point) -> bone) ride one bone per vertex (eyes, claws, plates)."""
    arm = bpy.data.objects["UmbralHumanoid"]
    body_o = bpy.data.objects[prefix + "_Body"]
    collider(prefix, False)
    for m in list(body_o.modifiers):
        if m.type == "ARMATURE":
            body_o.modifiers.remove(m)
    body_o.vertex_groups.clear()
    body_o.parent = None
    for x in bpy.context.selected_objects:
        x.select_set(False)
    body_o.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    for name in cloth_parts:
        o = bpy.data.objects[name]
        for m in list(o.modifiers):
            if m.type in ("ARMATURE", "DATA_TRANSFER"):
                o.modifiers.remove(m)
        o.vertex_groups.clear()
        for g in body_o.vertex_groups:
            o.vertex_groups.new(name=g.name)
        dt = o.modifiers.new("wt", "DATA_TRANSFER")
        dt.object = body_o
        dt.use_vert_data = True
        dt.data_types_verts = {"VGROUP_WEIGHTS"}
        dt.vert_mapping = "POLYINTERP_NEAREST"
        dt.layers_vgroup_select_src = "ALL"
        dt.layers_vgroup_select_dst = "NAME"
        _apply_mod(o, dt)
        am = o.modifiers.new("rig", "ARMATURE")
        am.object = arm
        o.parent = arm
    for name, assign in (rigid_parts or {}).items():
        o = bpy.data.objects[name]
        for m in list(o.modifiers):
            if m.type == "ARMATURE":
                o.modifiers.remove(m)
        o.vertex_groups.clear()
        for v in o.data.vertices:
            bn = assign(o.matrix_world @ v.co)
            g = o.vertex_groups.get(bn) or o.vertex_groups.new(name=bn)
            g.add([v.index], 1.0, "REPLACE")
        am = o.modifiers.new("rig", "ARMATURE")
        am.object = arm
        o.parent = arm


def eye_bone(p):
    return "LeftEye" if p.x > 0 else "RightEye"


def finger_tip_bone(prefix):
    J = joints_v(prefix)
    tips = []
    for s, sd in (("Left", "l"), ("Right", "r")):
        tips.append((J[sd + "-finger-1-4"], s + "ThumbDistal"))
        for f, nm in ((2, "Index"), (3, "Middle"), (4, "Ring"), (5, "Little")):
            tips.append((J["%s-finger-%d-4" % (sd, f)], s + nm + "Distal"))
    return lambda p: min(tips, key=lambda t: (t[0] - p).length)[1]


def nearest_bone(names):
    """rigid binder: each vertex to the nearest of these bones' heads (for plates on one limb, horns on the head)"""
    arm = bpy.data.objects["UmbralHumanoid"]
    heads = [(arm.data.bones[n].head_local, n) for n in names]
    return lambda p: min(heads, key=lambda h: (h[0] - p).length)[1]

# ------------------------------------------------------------------------------------------------- game mesh and bakes


def game(prefix, ratios):
    """G_<part> copies decimated to budget (ratios: part -> ratio), subdivision/solidify dropped, still skinned."""
    coll = bpy.data.collections.get(prefix + "_Game") or bpy.data.collections.new(prefix + "_Game")
    if coll.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(coll)
    for o in list(coll.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    out = {}
    for part, ratio in ratios.items():
        s = bpy.data.objects[prefix + "_" + part]
        g = s.copy()
        g.data = s.data.copy()
        g.name = g.data.name = "G_" + part
        coll.objects.link(g)
        g.hide_render = False
        for m in list(g.modifiers):
            if m.type in ("SUBSURF", "SOLIDIFY"):
                g.modifiers.remove(m)
        if ratio < 0.999:
            dec = g.modifiers.new("dec", "DECIMATE")
            dec.ratio = ratio
            dec.use_collapse_triangulate = True
            _apply_mod(g, dec)
        g.data.validate()
        bm = bmesh.new()
        bm.from_mesh(g.data)
        bmesh.ops.dissolve_degenerate(bm, dist=1e-6, edges=bm.edges)
        bm.to_mesh(g.data)
        bm.free()
        out[g.name] = sum(len(p.vertices) - 2 for p in g.data.polygons)
    print("AAA_KIT game tris", out, "total", sum(out.values()))
    return out


def uv_gear(parts):
    objs = [bpy.data.objects["G_" + p] for p in parts]
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.select_set(True)
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def _bake_target(name, img):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.nodes.active = tex
    tex.select = True
    return m


PASSES = (("normal", dict(type="NORMAL", normal_space="TANGENT"), 1, True),
          ("albedo", dict(type="DIFFUSE", pass_filter={"COLOR"}), 1, False),
          ("ao", dict(type="AO"), 32, True),
          ("rough", dict(type="ROUGHNESS"), 1, True))


def bake(out_dir, stem, pairs, size, cage=0.012, ray=0.04):
    """Selected-to-active CPU bakes of every (source, target G_) pair into one image per pass:
    <out_dir>/<stem>_<pass>.png, then <stem>_orm.png (R AO, G rough, B metal 0)."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.use_denoising = False
    os.makedirs(out_dir, exist_ok=True)
    for src, tgt in pairs:
        for nm in (src, tgt):
            o = bpy.data.objects[nm]
            o.hide_set(False)
            o.hide_render = False
    for pas, kw, samples, data in PASSES:
        im = bpy.data.images.get("BK_" + stem + "_" + pas)
        if im:
            bpy.data.images.remove(im)
        im = bpy.data.images.new("BK_" + stem + "_" + pas, size, size, alpha=False, is_data=data)
        mat = _bake_target("BKM_" + stem + "_" + pas, im)
        scn.cycles.samples = samples
        for i, (src, tgt) in enumerate(pairs):
            go = bpy.data.objects[tgt]
            go.data.materials.clear()
            go.data.materials.append(mat)
            for x in bpy.context.selected_objects:
                x.select_set(False)
            bpy.data.objects[src].select_set(True)
            go.select_set(True)
            bpy.context.view_layer.objects.active = go
            bpy.ops.object.bake(use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=ray, margin=8,
                                use_clear=(i == 0), **kw)
        im.filepath_raw = os.path.join(out_dir, "%s_%s.png" % (stem, pas))
        im.file_format = "PNG"
        im.save()
    ao = _px(os.path.join(out_dir, stem + "_ao.png"))
    ro = _px(os.path.join(out_dir, stem + "_rough.png"))
    o = np.zeros_like(ao)
    o[0::4] = ao[0::4]
    o[1::4] = ro[0::4]
    o[3::4] = 1.0
    im = bpy.data.images.new("BK_" + stem + "_orm", size, size, alpha=False, is_data=True)
    im.pixels.foreach_set(o)
    im.filepath_raw = os.path.join(out_dir, stem + "_orm.png")
    im.file_format = "PNG"
    im.save()


def _px(path):
    im = bpy.data.images.load(path, check_existing=False)
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a


def _load(path, data):
    im = bpy.data.images.load(path, check_existing=False)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


def game_material(name, out_dir, stem, double=False):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    alb = nt.nodes.new("ShaderNodeTexImage")
    alb.image = _load(os.path.join(out_dir, stem + "_albedo.png"), False)
    nt.links.new(alb.outputs["Color"], b.inputs["Base Color"])
    nrm = nt.nodes.new("ShaderNodeTexImage")
    nrm.image = _load(os.path.join(out_dir, stem + "_normal.png"), True)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    om = nt.nodes.new("ShaderNodeTexImage")
    om.image = _load(os.path.join(out_dir, stem + "_orm.png"), True)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(om.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    g = bpy.data.node_groups.get("glTF Material Output")
    if g is None:
        g = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        g.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gn = nt.nodes.new("ShaderNodeGroup")
    gn.node_tree = g
    nt.links.new(sep.outputs["Red"], gn.inputs["Occlusion"])
    m.use_backface_culling = not double
    return m


def glow_material(name, color=(1.0, 0.42, 0.1), strength=4.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (color[0] * 0.08, color[1] * 0.08, color[2] * 0.08, 1)
    b.inputs["Emission Color"].default_value = (*color, 1)
    b.inputs["Emission Strength"].default_value = strength
    return m


def export(path, parts):
    """The armature + G_<parts>, skinned, textures embedded (the armature is UmbralHumanoid: aaa_import's retarget)."""
    arm = bpy.data.objects["UmbralHumanoid"]
    for b in arm.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0, 0, 0)
        b.location = (0, 0, 0)
    objs = [arm] + [bpy.data.objects["G_" + p] for p in parts]
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_skins=True,
                              export_animations=False, export_morph=False, export_apply=False, export_yup=True,
                              export_tangents=True)
    print("AAA_KIT exported", path, os.path.getsize(path) // 1024, "KB")


def look_setup(night=True):
    """Night review lighting (moon key, warm rim, dark sky) and a CPU Cycles engine for renders."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 48
    scn.cycles.use_denoising = True
    w = scn.world or bpy.data.worlds.new("World")
    scn.world = w
    w.use_nodes = True
    bg = next(nd for nd in w.node_tree.nodes if nd.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.012, 0.016, 0.03, 1) if night else (0.25, 0.27, 0.3, 1)
    for nm, rot, col, en in (("RV_Moon", (0.9, 0, -0.6), (0.6, 0.7, 1.0), 1.3), ("RV_Rim", (1.2, 0, 2.5), (1.0, 0.55, 0.25), 1.6)):
        L = bpy.data.objects.get(nm)
        if not L:
            L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
            scn.collection.objects.link(L)
        L.rotation_euler = rot
        L.data.color = col
        L.data.energy = en


def turntable(objs, out_png, views=((0.35, -1, 0.15), (1, 0.2, 0.1), (-0.8, 1, 0.15), (0, -1, 0.05)), res=640, dist=3.2):
    """Renders the objects from each view direction into one strip PNG (CPU Cycles, 48 samples)."""
    scn = bpy.context.scene
    look_setup(True)
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi_ = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (lo + hi_) / 2
    cam = bpy.data.objects.get("RV_Cam") or bpy.data.objects.new("RV_Cam", bpy.data.cameras.new("RV_Cam"))
    if cam.name not in scn.collection.objects:
        scn.collection.objects.link(cam)
    scn.camera = cam
    cam.data.lens = 50
    scn.render.resolution_x = res
    scn.render.resolution_y = int(res * 1.25)
    tiles = []
    for i, v in enumerate(views):
        d = Vector(v).normalized()
        cam.location = ctr + d * dist
        cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
        p = out_png.replace(".png", "_%d.png" % i)
        scn.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tiles.append(p)
    # stitch side by side
    ims = [_px(p).reshape(scn.render.resolution_y, res, 4) for p in tiles]
    strip = np.concatenate(ims, axis=1)
    im = bpy.data.images.new("RV_strip", strip.shape[1], strip.shape[0], alpha=False)
    im.pixels.foreach_set(strip.ravel())
    im.filepath_raw = out_png
    im.file_format = "PNG"
    im.save()
    for p in tiles:
        os.remove(p)
    return out_png
