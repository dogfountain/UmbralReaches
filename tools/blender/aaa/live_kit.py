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
                 bending=0.08, mass=0.35, tear=1.0, holes=1.0, slit=True, seed=0.0, organic=True, subdiv=0):
    """A skirt/kilt/robe/apron: a flared tube pinned at z_top, draped on the body by Blender's cloth sim (self
    collision), then torn (ragged hem with tatters, worn holes, a slit). tear/holes 0 keep it whole. organic (24 Nov):
    the tears follow a smooth field cut through the faces and are frayed (tear_field), not whole quads deleted;
    subdiv cuts the cloth finer first."""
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
    if organic and (tear > 0 or holes > 0 or slit):
        zs = [v.co.z for v in me.vertices]
        tear_field(o, cloth_field(max(zs), min(zs), 0.0, -0.03, tear, holes, slit, seed), subdiv=subdiv, seed=seed, prefix=prefix)
    elif tear > 0 or holes > 0 or slit:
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
            if m.type in ("SUBSURF", "SOLIDIFY", "DISPLACE"):          # displacement is bake-only detail (detail())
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


EMIT_PASS = ("emit", dict(type="EMIT"), 1, False)


def bake(out_dir, stem, pairs, size, cage=0.012, ray=0.04, emit=False):
    """Selected-to-active CPU bakes of every (source, target G_) pair into one image per pass:
    <out_dir>/<stem>_<pass>.png, then <stem>_orm.png (R AO, G rough, B metal 0). emit: also <stem>_emit.png from the
    sources' emission (ember cracks), which game_material wires as the emission map."""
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
    for pas, kw, samples, data in PASSES + ((EMIT_PASS,) if emit else ()):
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
    emit_png = os.path.join(out_dir, stem + "_emit.png")
    if os.path.exists(emit_png):                                     # a baked emission map (bake(emit=True))
        em = nt.nodes.new("ShaderNodeTexImage")
        em.image = _load(emit_png, False)
        nt.links.new(em.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 1.0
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


def export(path, parts, extra=()):
    """The armature + G_<parts> (+ objects named in `extra`, e.g. a prop renamed to the node name the game looks up),
    skinned, textures embedded (the armature is UmbralHumanoid: aaa_import's retarget)."""
    arm = bpy.data.objects["UmbralHumanoid"]
    for b in arm.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0, 0, 0)
        b.location = (0, 0, 0)
    objs = [arm] + [bpy.data.objects["G_" + p] for p in parts] + [bpy.data.objects[n] for n in extra]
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

# ------------------------------------------- garments, hoods, drapes and props (added for the Spitter family, 24 Nov)
#
#   shell(name, P, keep, disp)     a fitted garment cut from the body's own surface (tunics, sleeves, hoods, aprons, straps,
#                                  slag crusts): keep(C, CN, J) picks the body's faces, disp(P, N, J) moves the vertices
#   reshape(P, fn)                 the body's own forms moved before the high is made (a flattened skull, a dewlap)
#   hood(name, P, ...)             a cowl over the head and neck with a face opening, an overhanging brow and a peak
#   drape(name, P, z_top, z_bot)   cloth simulated from a tent that starts OUTSIDE the body at every height (mantles over the
#                                  shoulders, robes, skirts): no starting intersections, then torn like garment_tube
#   lathe / tube / blob            hard props: a profile turned round an axis (bells, cups, phials), a tapered tube along
#                                  points (staffs, quills, rods, rings), a squashed sphere (charms, glands, the light)
#   detail(obj, kind, strength)    sculpt-level surface detail on a gear part (cloth folds and weave, iron dents, bone grain,
#                                  slag cracks) as a displacement the bake carries into the normal map; game() drops it
#   bind_rigid(parts)              bind()'s rigid half alone (props on Prop_ bones added after the body is weighted)
#   add_prop_bone(...)             a Prop_ bone on the fitted UmbralHumanoid (skeleton.add_bone)


def body_arrays(prefix):
    """The body's vertex positions and normals, (n, 3) each."""
    b = bpy.data.objects[prefix + "_Body"]
    n = len(b.data.vertices)
    P = np.empty(n * 3)
    b.data.vertices.foreach_get("co", P)
    N = np.empty(n * 3)
    b.data.vertices.foreach_get("normal", N)
    return P.reshape(-1, 3), N.reshape(-1, 3)


def along(N, o):
    """Displacement `o` metres (scalar or per vertex) along the normals, (n, 3)."""
    return N * np.broadcast_to(np.asarray(o, dtype=float), (len(N),))[:, None]


def seg_dist(P, a, b):
    """Distance from each point to the segment a-b and the parameter t along it (numpy)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    t = np.clip(((P - a) @ ab) / max(ab @ ab, 1e-9), 0, 1)
    return np.linalg.norm(P - (a + t[:, None] * ab), axis=1), t


def smoothstep(a, b, x):
    u = np.clip((x - a) / (b - a), 0, 1)
    return u * u * (3 - 2 * u)


def shell(name, prefix, keep, disp, thickness=0.004, smooth=3, kill=None, sub=1, cuts=0):
    """A garment FITTED to the body: the body (its edges cut `cuts` times for narrow straps) keeps the faces whose
    centres keep(C, CN, J) picks, its vertices moved by disp(P, N, J) (n, 3), smoothed, then kill(centre, J) deletes
    faces (tears, openings); thickness by solidify, a subdivision for the bake."""
    J = joints(prefix)
    b = bpy.data.objects[prefix + "_Body"]
    bm = bmesh.new()
    bm.from_mesh(b.data)
    if cuts:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True, smooth=1.0)
    bm.normal_update()
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    P = np.array([v.co[:] for v in bm.verts])
    N = np.array([v.normal[:] for v in bm.verts])
    C = np.array([f.calc_center_median()[:] for f in bm.faces])
    CN = np.array([f.normal[:] for f in bm.faces])
    m = np.asarray(keep(C, CN, J), bool)
    D = np.asarray(disp(P, N, J), float)
    for i, v in enumerate(bm.verts):
        v.co = Vector(P[i] + D[i])
    bmesh.ops.delete(bm, geom=[f for i, f in enumerate(bm.faces) if not m[i]], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    for _ in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    if kill:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if kill(np.array(f.calc_center_median()), J)], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    o = _obj(name, bm)
    orient_out(o, prefix)
    if thickness > 0:
        so = o.modifiers.new("solid", "SOLIDIFY")
        so.thickness = thickness
        so.offset = 1.0
    if sub:
        sb = o.modifiers.new("sub", "SUBSURF")
        sb.levels = 1
        sb.render_levels = sub + 1
    return o


def strap(name, prefix, path, width=0.03, off=0.006, thick=0.004, steps=160, closed=False, bm=None):
    """A strap/belt/band laid ON the body: `path` (rough points near the skin) resampled, each sample snapped to the
    body's nearest surface and lifted `off` along its normal, then swept as a flat band `width` wide and `thick` thick
    (clean edges, unlike a shell cut from the body's faces). Adds to `bm` when given, else returns an object."""
    from mathutils.bvhtree import BVHTree
    b = bpy.data.objects[prefix + "_Body"]
    tree = BVHTree.FromObject(b, bpy.context.evaluated_depsgraph_get())
    pts = [Vector(p) for p in path]
    if closed:
        pts.append(pts[0])
    seglen = [(pts[i + 1] - pts[i]).length for i in range(len(pts) - 1)]
    tot = sum(seglen)
    S, Nn = [], []
    for k in range(steps + 1):
        d = tot * k / steps
        i = 0
        while i < len(seglen) - 1 and d > seglen[i]:
            d -= seglen[i]
            i += 1
        p = pts[i].lerp(pts[i + 1], min(d / max(seglen[i], 1e-9), 1.0))
        loc, nrm, _, _ = tree.find_nearest(p)
        S.append(loc)
        Nn.append(nrm)
    for _ in range(3):                      # snapped samples jitter between faces: smooth the path and its normals
        S = [S[0]] + [(S[i - 1] + S[i] * 2 + S[i + 1]) / 4 for i in range(1, len(S) - 1)] + [S[-1]]
        Nn = [Nn[0]] + [(Nn[i - 1] + Nn[i] * 2 + Nn[i + 1]).normalized() for i in range(1, len(Nn) - 1)] + [Nn[-1]]
    S = [S[i] + Nn[i] * off for i in range(len(S))]
    own = bm is None
    bm = bm or bmesh.new()
    prev = None
    first = None
    n = len(S) - (1 if closed else 0)
    for k in range(n):
        t = (S[min(k + 1, len(S) - 1)] - S[max(k - 1, 0)]).normalized()
        nr = (Nn[k] - t * Nn[k].dot(t)).normalized()
        sd = t.cross(nr).normalized() * (width * 0.5)
        ring = [bm.verts.new(S[k] - sd), bm.verts.new(S[k] + sd), bm.verts.new(S[k] + sd + nr * thick), bm.verts.new(S[k] - sd + nr * thick)]
        if prev:
            for j in range(4):
                bm.faces.new((prev[j], prev[(j + 1) % 4], ring[(j + 1) % 4], ring[j]))
        else:
            first = ring
        prev = ring
    if closed and first:
        for j in range(4):
            bm.faces.new((prev[j], prev[(j + 1) % 4], first[(j + 1) % 4], first[j]))
    if own:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return _obj(name, bm, smooth=False)
    return bm


def body_ring(prefix, z, margin=0.0, xmax=0.25, n=48):
    """Points round the body's section at height z (arms beyond |x| > xmax left out), `margin` outside it."""
    P, _ = body_arrays(prefix)
    Q = P[(np.abs(P[:, 2] - z) < 0.012) & (np.abs(P[:, 0]) < xmax)]
    cx, cy = 0.0, float((Q[:, 1].max() + Q[:, 1].min()) / 2)
    ang = np.arctan2(Q[:, 0] - cx, -(Q[:, 1] - cy)) % (2 * math.pi)
    rad = np.hypot(Q[:, 0] - cx, Q[:, 1] - cy)
    r = np.zeros(n)
    np.maximum.at(r, (ang / (2 * math.pi) * n).astype(int) % n, rad)
    for _ in range(4):
        r = np.where(r > 0, r, np.maximum(np.roll(r, 1), np.roll(r, -1)))
    r = 0.5 * r + 0.25 * (np.roll(r, 1) + np.roll(r, -1))
    return [Vector((cx + (r[k] + margin) * math.sin(2 * math.pi * k / n), cy - (r[k] + margin) * math.cos(2 * math.pi * k / n), z)) for k in range(n)]


def reshape(prefix, fn):
    """Moves the body's vertices by fn(P, N, J) (n, 3) before the high is made: forms MakeHuman's targets cannot give
    (a flattened skull, a dewlap). The joints stay where they were (the rig fits them)."""
    b = bpy.data.objects[prefix + "_Body"]
    P, N = body_arrays(prefix)
    D = np.asarray(fn(P, N, joints(prefix)), float)
    b.data.vertices.foreach_set("co", (P + D).ravel())
    b.data.update()


def ragged(c, edge_z, depth=0.05, seed=0.0, below=True):
    """A torn hem: True when face centre c lies past a noisy line about `depth` from edge_z (below it, or above)."""
    ang = math.atan2(c[0], -c[1])
    cut = edge_z + (-1 if below else 1) * depth * (0.55 + 0.45 * noise.noise(Vector((ang * 3.1, seed, 0)))
                                                   + 0.35 * abs(math.sin(ang * 9.0 + seed)) ** 3)
    tatter = noise.noise(Vector((ang * 11.0, 4.3 + seed, 0))) > 0.32
    return (c[2] < cut if below else c[2] > cut) and not tatter


def hood(name, prefix, depth=0.026, peak=0.05, brow=0.05, opening=(0.064, 0.088), neck_drop=0.06, thickness=0.005, seed=0.0,
         sim=True, loose=0.03, frames=60, symmetric=False):
    """A cowl over the head and neck: off the skull by `depth`, loose and hanging at the back of the head (a bulge at the
    nape and a point drawn back from the crown by `peak`), a brow overhanging the face by `brow` so the face sits in its
    shadow, and an oval face opening (half width, half height) round the eyes and mouth. Its lower edge stops at the
    neck's base, under a mantle (drape). sim: cut `loose` off that shape and simulated as cloth on the head (folds, a
    soft opening); False keeps the fitted shell."""
    def keep(P, N, J):
        return (P[:, 2] > J["neck"][2] - neck_drop) & (np.abs(P[:, 0]) < 0.16)

    def disp(P, N, J):
        eye = (J["l-eye"] + J["r-eye"]) / 2
        top = J["head-2"]
        hc_y = (J["head"][1] + top[1]) / 2
        back = smoothstep(eye[1] + 0.02, hc_y + 0.09, P[:, 1])
        crown = smoothstep(eye[2] - 0.02, top[2], P[:, 2])
        nape = np.exp(-((P[:, 2] - J["head"][2]) / 0.06) ** 2) * back
        D = along(N, depth * (0.65 + 0.35 * back) + 0.035 * nape)
        D[:, 2] -= 0.02 * nape                                       # the loose cloth at the back sags
        pk = np.exp(-(((P[:, 2] - (top[2] - 0.03)) / 0.05) ** 2) - ((P[:, 1] - (hc_y + 0.06)) / 0.06) ** 2 - (P[:, 0] / 0.05) ** 2)
        D[:, 1] += peak * pk                                         # a point drawn back from the crown
        D[:, 2] -= peak * 0.3 * pk
        fr = smoothstep(eye[1] + 0.06, eye[1] - 0.01, P[:, 1]) * smoothstep(eye[2] - 0.005, eye[2] + 0.05, P[:, 2])
        D[:, 1] -= brow * fr
        D[:, 2] -= brow * 0.35 * fr
        low = smoothstep(J["head"][2], J["neck"][2] - neck_drop, P[:, 2])
        D += along(N, 0.028 * low)
        return D

    def kill(c, J):
        eye = (J["l-eye"] + J["r-eye"]) / 2
        fz = eye[2] - 0.035
        return c[1] < eye[1] + 0.03 and (c[0] / opening[0]) ** 2 + ((c[2] - fz) / opening[1]) ** 2 < 1.0

    if not sim:
        return shell(name, prefix, keep, disp, thickness=thickness, smooth=8, kill=kill, cuts=1)
    # cloth: the shell cut loose (`loose` further off the skull) and simulated on the head, held at its lower edge and along
    # the brow, so the crown settles on the skull, the back bunches into folds and the face opening sags soft
    o = shell(name, prefix, keep, lambda P, N, J: disp(P, N, J) + along(N, loose), thickness=0, smooth=8, kill=kill, sub=0, cuts=1)
    J = joints(prefix)
    eye = (J["l-eye"] + J["r-eye"]) / 2
    me = o.data
    pin = o.vertex_groups.new(name="pin")
    low = [v.index for v in me.vertices if v.co.z < J["neck"][2] - neck_drop + 0.03]
    brow = [v.index for v in me.vertices if v.co.y < eye[1] + 0.01 and v.co.z > eye[2] + 0.02]
    pin.add(low, 1.0, "REPLACE")
    pin.add(brow, 0.7, "REPLACE")
    collider(prefix, True)
    cl = o.modifiers.new("cloth", "CLOTH")
    st = cl.settings
    st.quality = 10
    st.mass = 0.2
    st.tension_stiffness = 12
    st.compression_stiffness = 8
    st.bending_stiffness = 0.25
    st.air_damping = 3.0
    st.vertex_group_mass = "pin"
    cl.collision_settings.distance_min = 0.004
    cl.collision_settings.use_self_collision = True
    cl.collision_settings.self_distance_min = 0.003
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = frames
    scn = bpy.context.scene
    for f in range(1, frames + 1):
        scn.frame_set(f)
    _apply_mod(o, cl)
    scn.frame_set(1)
    o.vertex_groups.clear()
    bm = bmesh.new()
    bm.from_mesh(me)
    hc = Vector((J["head"] + J["head-2"]) / 2)
    if symmetric:                               # the settled cowl mirrored from its left half: centred on the face
        bmesh.ops.symmetrize(bm, input=bm.verts[:] + bm.edges[:] + bm.faces[:], direction="X", dist=0.0005)
    flung = [v for v in bm.verts if (v.co - hc).length > 0.3]          # a sim that caught on something throws a few away
    if flung:
        print("AAA_KIT hood dropped %d flung vertices" % len(flung))
        bmesh.ops.delete(bm, geom=flung, context="VERTS")
    for _ in range(2):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    orient_out(o, prefix)
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = thickness
    so.offset = 1.0
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    return o


def bandage(name, prefix, limbs=(("elbow", "hand", 0.3, 0.97, 0.042), ("knee", "ankle", 0.4, 0.96, 0.046)), seed=0.0, sides=("l", "r"),
            angle=17.0, passes=2):
    """Flat cloth strips wound round the limbs the way a bandage is: steep diagonal turns (`angle` degrees off the
    limb's girth), a second pass back the other way over the first so the strips cross, each pass lying on the one
    under it, the strip flat against the limb (wider than it is thick, its edges frayed), the start tucked under and
    a loose end hanging: (from joint, to joint, t0, t1, width)."""
    J = joints_v(prefix)
    P, _ = body_arrays(prefix)
    bm = bmesh.new()
    tan_a = math.tan(math.radians(angle))
    for s in sides:
        for li, (ja, jb, t0, t1, width) in enumerate(limbs):
            a, c = J[s + "-" + ja], J[s + "-" + jb]
            d = (c - a).normalized()
            L = (c - a).length
            side, up = _frame(d)
            for ps in range(passes):
                sgn = 1 if ps % 2 == 0 else -1
                r0 = _limb_r(P, a, c, (t0 + t1) / 2)
                pitch = 2 * math.pi * r0 * tan_a                   # metres along the limb a turn climbs
                span = (t1 - t0) * L
                turns = span / pitch
                steps = max(int(turns * 30), 12)
                ph = noise.noise(Vector((seed, li, ps + (1.0 if s == "l" else 4.0)))) * 3.0 + ps * 1.3
                prev = None
                pts = []
                for i in range(steps + 1):
                    u = i / steps
                    t = (t0 + (t1 - t0) * u) if sgn > 0 else (t1 - (t1 - t0) * u)
                    ang = sgn * 2 * math.pi * turns * u + ph
                    r = _limb_r(P, a, c, t) + 0.003 + 0.0022 * ps + 0.0008 * noise.noise(Vector((u * 25, li, seed + ps)))
                    rad = side * math.cos(ang) + up * math.sin(ang)
                    pts.append((a + d * (t * L) + rad * r, rad))
                for i, (ctr, rad) in enumerate(pts):
                    nxt = pts[min(i + 1, len(pts) - 1)][0]
                    prv = pts[max(i - 1, 0)][0]
                    tan = (nxt - prv).normalized()
                    w = tan.cross(rad).normalized()
                    hw = width * 0.5
                    f1 = 0.0025 * noise.noise(Vector((i * 0.9, li + ps, seed + 3.0)))     # frayed edges
                    f2 = 0.0025 * noise.noise(Vector((i * 0.9, li + ps, seed + 7.0)))
                    ring = [bm.verts.new(ctr - w * (hw + f1)), bm.verts.new(ctr - w * hw * 0.33 + rad * 0.0008),
                            bm.verts.new(ctr + w * hw * 0.33 + rad * 0.0008), bm.verts.new(ctr + w * (hw + f2))]
                    if prev:
                        for k in range(3):
                            bm.faces.new((prev[k], prev[k + 1], ring[k + 1], ring[k]))
                    prev = ring
                if ps == passes - 1:
                    # the loose end: a short tail peeling off the last turn and hanging
                    end, rad = pts[-1]
                    w = (end - pts[-2][0]).normalized().cross(rad).normalized()
                    for k in range(1, 4):
                        q = end + rad * 0.005 * k + Vector((0, 0, -0.018 * k))
                        hw = width * 0.5 * (1 - 0.18 * k)
                        ring = [bm.verts.new(q - w * hw), bm.verts.new(q - w * hw * 0.3), bm.verts.new(q + w * hw * 0.3), bm.verts.new(q + w * hw)]
                        for kk in range(3):
                            bm.faces.new((prev[kk], prev[kk + 1], ring[kk + 1], ring[kk]))
                        prev = ring
    o = _obj(name, bm)
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.0015
    so.offset = 1.0
    return o


# the gaunt's flat bandages (the other AAA branch's kit, worktree-agent-abe4002da5bee4136 cd1e8ea4, ported verbatim so the
# two kits agree when they merge): thin strips lying on the limb, overlapping, frayed tails
def _body_np(prefix):
    b = bpy.data.objects[prefix + "_Body"]
    n = len(b.data.vertices)
    P = np.empty(n * 3)
    b.data.vertices.foreach_get("co", P)
    return P.reshape(-1, 3)


def bandages(name, prefix, limbs, width=0.048, overlap=0.5, layer=0.0003, tails=2, seed=0.0, lift=0.0018):
    """Cloth strips wound round the limbs as bandages, not coils: each pass overlaps the last by `overlap` of its width
    (and lies `layer` further out, so the layers stack), the strip lies flat on the limb, its edges wander, and its end
    hangs loose in `tails` frayed tails. limbs: (from joint, to joint, t0, t1) per limb pair, both sides."""
    J = joints_v(prefix)
    P = _body_np(prefix)
    bm = bmesh.new()
    for s in ("l", "r"):
        for li, (ja, jb, t0, t1) in enumerate(limbs):
            a, c = J[s + "-" + ja], J[s + "-" + jb]
            d = (c - a).normalized()
            L = (c - a).length
            side = d.cross(Vector((0, 0, 1)))
            if side.length < 1e-3:
                side = d.cross(Vector((0, 1, 0)))
            side.normalize()
            up = d.cross(side).normalized()
            pitch = width * (1.0 - overlap)
            turns = max(1.5, (t1 - t0) * L / pitch)
            steps = int(turns * 24)
            prev = None
            sd = seed + li * 3.1 + (0.0 if s == "l" else 7.7)
            for i in range(steps + 1):
                u = i / steps
                t = t0 + (t1 - t0) * u
                ang = 2 * math.pi * turns * u
                r = _limb_r(P, a, c, t) + lift + layer * turns * u + 0.0008 * noise.noise(Vector((u * 30, sd, 0)))
                rad = side * math.cos(ang) + up * math.sin(ang)
                ctr = a + d * (t * L) + rad * r
                w = width * (0.82 + 0.3 * noise.noise(Vector((u * 17.0, sd, 2.0))))
                wv = d * (w * 0.5)
                ring = [bm.verts.new(ctr - wv), bm.verts.new(ctr + wv), bm.verts.new(ctr + wv + rad * 0.0015), bm.verts.new(ctr - wv + rad * 0.0015)]
                if prev:
                    for k in range(4):
                        bm.faces.new((prev[k], prev[(k + 1) % 4], ring[(k + 1) % 4], ring[k]))
                prev = ring
            end = ctr
            for k in range(tails):                    # the loose ends, hanging and frayed
                tw = width * (0.35 - 0.1 * k)
                base = end + d * (tw * (k - 0.5))
                ln = 0.05 + 0.03 * k + 0.02 * noise.noise(Vector((k, sd, 5.0)))
                pr = None
                for j in range(7):
                    f = j / 6
                    pc = base + Vector((0, 0, -ln * f)) + rad * (0.004 + 0.01 * f)
                    ww = tw * (1.0 - 0.75 * f)
                    rg = [bm.verts.new(pc - d * ww * 0.5), bm.verts.new(pc + d * ww * 0.5)]
                    if pr:
                        bm.faces.new((pr[0], pr[1], rg[1], rg[0]))
                    pr = rg
    return _obj(name, bm)


def _limb_r_dir(P, a, b, t, rad):
    """The skin's distance from the limb's axis at `t` in the direction `rad` (the outermost body vertex of that slab
    within ~20 degrees of it); the median girth when none is found."""
    ab = np.array(b - a)
    L = np.linalg.norm(ab)
    d = ab / L
    rel = P - np.array(a)
    s = rel @ d
    sel = np.abs(s - t * L) < 0.012
    radial = rel[sel] - np.outer(s[sel], d)
    r = np.linalg.norm(radial, axis=1)
    ok = (r < 0.09) & (r > 1e-6)
    if not ok.any():
        return 0.04
    radial, r = radial[ok], r[ok]
    cos = (radial @ np.array(rad)) / r
    near = cos > 0.94
    return float(r[near].max()) if near.any() else float(np.median(r))


def bandages_fit(name, prefix, limbs, width=0.04, overlap=0.4, layer=0.0004, tails=2, seed=0.0, lift=0.0015):
    """Bandages that lie ON the skin: the strip wound round the limb as in bandages() (each turn overlapping the last by
    `overlap` of its width, `layer` further out), but every point of both its edges snapped to the body's surface and
    lifted `lift` off it along the skin's normal (smoothed along the strip), so it hugs a shin's flat front and a calf's
    curve alike; one-sided cloth given its thickness by solidify; frayed tails hang from the end."""
    from mathutils.bvhtree import BVHTree
    J = joints_v(prefix)
    P = _body_np(prefix)
    body = bpy.data.objects[prefix + "_Body"]
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())

    def snap(p, off):
        loc, nrm, _, _ = tree.find_nearest(p)
        return (loc, nrm) if loc is not None else (p, Vector((0, 0, 1)))

    bm = bmesh.new()
    for s in ("l", "r"):
        for li, (ja, jb, t0, t1) in enumerate(limbs):
            a, c = J[s + "-" + ja], J[s + "-" + jb]
            d = (c - a).normalized()
            L = (c - a).length
            side, up = _frame(d)
            pitch = width * (1.0 - overlap)
            turns = max(1.5, (t1 - t0) * L / pitch)
            steps = int(turns * 28)
            sd = seed + li * 3.1 + (0.0 if s == "l" else 7.7)
            E = []                                   # per step: [edge0, mid, edge1] (position, normal)
            for i in range(steps + 1):
                u = i / steps
                t = t0 + (t1 - t0) * u
                ang = 2 * math.pi * turns * u
                rad = side * math.cos(ang) + up * math.sin(ang)
                ctr = a + d * (t * L) + rad * _limb_r(P, a, c, t)
                w = width * (0.85 + 0.25 * noise.noise(Vector((u * 17.0, sd, 2.0))))
                E.append([snap(ctr + d * (w * k), 0) for k in (-0.5, 0.0, 0.5)])
            for _ in range(3):                       # smooth the snapped edges along the strip (no faceting)
                E = [E[0]] + [[((E[i - 1][k][0] + E[i][k][0] * 2 + E[i + 1][k][0]) / 4,
                                (E[i - 1][k][1] + E[i][k][1] * 2 + E[i + 1][k][1]).normalized()) for k in range(3)]
                              for i in range(1, len(E) - 1)] + [E[-1]]
            prev = None
            for i, row in enumerate(E):
                off = lift + layer * turns * i / steps
                fray = [0.0015 * noise.noise(Vector((i * 0.8, k, sd))) for k in range(3)]
                ring = [bm.verts.new(p + n * (off + (0.0006 if k == 1 else 0.0)) + d * (fray[k] if k != 1 else 0.0)) for k, (p, n) in enumerate(row)]
                if prev:
                    for k in range(2):
                        bm.faces.new((prev[k], prev[k + 1], ring[k + 1], ring[k]))
                prev = ring
            end = E[-1][1][0]
            nrm = E[-1][1][1]
            for k in range(tails):                   # the loose ends, hanging and frayed
                tw = width * (0.35 - 0.1 * k)
                base = end + d * (tw * (k - 0.5)) + nrm * (lift + layer * turns)
                ln = 0.045 + 0.025 * k + 0.015 * noise.noise(Vector((k, sd, 5.0)))
                pr = None
                for j in range(7):
                    f = j / 6
                    pc = base + Vector((0, 0, -ln * f)) + nrm * (0.003 + 0.008 * f)
                    ww = tw * (1.0 - 0.75 * f)
                    rg = [bm.verts.new(pc - d * ww * 0.5), bm.verts.new(pc + d * ww * 0.5)]
                    if pr:
                        bm.faces.new((pr[0], pr[1], rg[1], rg[0]))
                    pr = rg
    bm.normal_update()
    for f in bm.faces:                               # every face turned out from the skin (the bakes cast along it)
        loc, nrm, _, _ = tree.find_nearest(f.calc_center_median())
        if loc is not None and f.normal.dot(nrm) < 0:
            f.normal_flip()
    o = _obj(name, bm)
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.0015
    so.offset = 1.0
    return o


FIST = {"Proximal": 72.0, "Intermediate": 88.0, "Distal": 58.0}
THUMB = {"Metacarpal": 18.0, "Proximal": 38.0, "Distal": 42.0}


def fist(prefix, centre, side="Right"):
    """Closes the hand round a carried thing at `centre` and makes that the rest pose (the bones, the body, its high, the
    clothes and claws all keep the closed hand), so the grip is modelled and ClipRig can hold it (pose = rest) while the
    shared clips move the arm. Each finger curls about its own axis, the way that brings its tip toward `centre`."""
    arm = bpy.data.objects["UmbralHumanoid"]
    body = bpy.data.objects[prefix + "_Body"]
    hi = bpy.data.objects[prefix + "_High"]
    centre = Vector(centre)
    # the high rides the body's weights for the moment
    for m in list(hi.modifiers):
        hi.modifiers.remove(m)
    hi.vertex_groups.clear()
    for g in body.vertex_groups:
        hi.vertex_groups.new(name=g.name)
    dt = hi.modifiers.new("wt", "DATA_TRANSFER")
    dt.object = body
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    _apply_mod(hi, dt)
    am = hi.modifiers.new("rig", "ARMATURE")
    am.object = arm
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")

    def tip(chain):
        bpy.context.view_layer.update()
        return arm.matrix_world @ arm.pose.bones[chain[-1]].tail

    for f in ("Index", "Middle", "Ring", "Little", "Thumb"):
        segs = THUMB if f == "Thumb" else FIST
        chain = [side + f + k for k in segs]
        best = None
        for axis in ((0, 2) if f == "Thumb" else (0,)):
            for sgn in (1, -1):
                for b, (k, ang) in zip(chain, segs.items()):
                    pb = arm.pose.bones[b]
                    pb.rotation_mode = "XYZ"
                    e = [0.0, 0.0, 0.0]
                    e[axis] = math.radians(ang) * sgn
                    pb.rotation_euler = e
                dist = (tip(chain) - centre).length
                if best is None or dist < best[0]:
                    best = (dist, axis, sgn)
        _, axis, sgn = best
        for b, (k, ang) in zip(chain, segs.items()):
            e = [0.0, 0.0, 0.0]
            e[axis] = math.radians(ang) * sgn
            arm.pose.bones[b].rotation_euler = e
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    # every mesh the armature moves takes the closed hand as its shape (its other modifiers off while it is read)
    dg = bpy.context.evaluated_depsgraph_get()
    for o in bpy.data.objects:
        if o.type != "MESH" or not any(m.type == "ARMATURE" and m.object == arm for m in o.modifiers):
            continue
        saved = [(m, m.show_viewport) for m in o.modifiers if m.type != "ARMATURE"]
        for m, _ in saved:
            m.show_viewport = False
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        ev = o.evaluated_get(dg)
        co = np.empty(len(ev.data.vertices) * 3)
        ev.data.vertices.foreach_get("co", co)
        for m, v in saved:
            m.show_viewport = v
        if len(co) == len(o.data.vertices) * 3:
            o.data.vertices.foreach_set("co", co)
            o.data.update()
    hi.modifiers.remove(hi.modifiers["rig"])
    hi.vertex_groups.clear()
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.scene["aaa_fist"] = True                 # the body's rest is the closed hand now: gear is rebuilt from the body stage
    print("AAA_KIT fist", side, "closed round", tuple(round(x, 3) for x in centre))


def _tent(prefix, z_top, z_bot, rings, segs, margin, include_arms=True):
    """Per ring (top to bottom) and angle, a radius outside every body vertex near that height (+ margin), never narrowing
    downward: the start of a drape. Returns (R[rings][segs], cx, cy)."""
    P, _ = body_arrays(prefix)
    sel = (P[:, 2] < z_top + 0.03) & (P[:, 2] > z_bot - 0.05)
    if not include_arms:
        sel &= np.abs(P[:, 0]) < 0.2
    Q = P[sel]
    nk = Q[np.abs(Q[:, 2] - z_top) < 0.015]
    cx, cy = 0.0, (float((nk[:, 1].max() + nk[:, 1].min()) / 2) if len(nk) else 0.0)
    ang = np.arctan2(Q[:, 0] - cx, -(Q[:, 1] - cy)) % (2 * math.pi)
    rad = np.hypot(Q[:, 0] - cx, Q[:, 1] - cy)
    R = np.zeros((rings, segs))
    prev = np.zeros(segs)
    for i in range(rings):
        z = z_top + (z_bot - z_top) * i / (rings - 1)
        band = np.abs(Q[:, 2] - z) < 0.025
        r = np.full(segs, 0.02)
        if band.any():
            k = (ang[band] / (2 * math.pi) * segs).astype(int) % segs
            np.maximum.at(r, k, rad[band])
        for _ in range(3):
            r = np.maximum(r, 0.5 * (np.roll(r, 1) + np.roll(r, -1)))
        r = np.maximum(r + margin, prev)
        R[i] = r
        prev = r
    return R, cx, cy


def drape(name, prefix, z_top, z_bottom, margin=0.015, segs=72, rings=32, frames=110, bending=0.1, mass=0.3,
          flare=0.0, tear=1.0, holes=0.6, slit=False, seed=0.0, include_arms=True, pin_top=0.012, front=None, subdiv=1,
          relax=0):
    """Cloth simulated on the body from a tent outside it (_tent): pinned along its top ring, it falls onto the
    shoulders/hips and hangs. flare widens the hem; tear/holes/slit as garment_tube; front (a y offset from the body's
    centre) keeps only the faces in front of it (an apron)."""
    scn = bpy.context.scene
    collider(prefix, True)
    R, cx, cy = _tent(prefix, z_top, z_bottom, rings, segs, margin, include_arms)
    bm = bmesh.new()
    V = []
    for i in range(rings):
        t = i / (rings - 1)
        z = z_top + (z_bottom - z_top) * t
        row = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            r = R[i][k] + flare * t ** 1.3
            row.append(bm.verts.new(Vector((cx + r * math.sin(a), cy - r * math.cos(a), z))))
        V.append(row)
    for i in range(rings - 1):
        for k in range(segs):
            bm.faces.new((V[i][k], V[i][(k + 1) % segs], V[i + 1][(k + 1) % segs], V[i + 1][k]))
    o = _obj(name, bm, smooth=False)
    me = o.data
    pin = o.vertex_groups.new(name="pin")
    pin.add([v.index for v in me.vertices if v.co.z > z_top - pin_top], 1.0, "REPLACE")
    cl = o.modifiers.new("cloth", "CLOTH")
    s = cl.settings
    s.quality = 10
    s.mass = mass
    s.tension_stiffness = 10
    s.compression_stiffness = 6
    s.bending_stiffness = bending
    s.air_damping = 2.0
    s.vertex_group_mass = "pin"
    cl.collision_settings.distance_min = 0.005
    cl.collision_settings.use_self_collision = True
    cl.collision_settings.self_distance_min = 0.003
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = frames
    for f in range(1, frames + 1):
        scn.frame_set(f)
    _apply_mod(o, cl)
    scn.frame_set(1)
    if relax:                                   # soften the settled folds (a crease where the cloth caught on itself reads as a gash)
        bm = bmesh.new()
        bm.from_mesh(me)
        top = max(v.co.z for v in bm.verts) - pin_top
        for _ in range(relax):
            bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if v.co.z < top], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.to_mesh(me)
        bm.free()
    zs = [v.co.z for v in me.vertices]
    tear_field(o, cloth_field(max(zs), min(zs), cx, cy, tear, holes * 0.8, slit, seed, front=front), subdiv=subdiv, seed=seed,
               prefix=prefix)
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


def cloth_field(ztop, zbot, cx, cy, tear=1.0, holes=1.0, slit=False, seed=0.0, front=None):
    """The keep-field of a torn garment (>= 0 keeps): a ragged hem with tongues of tatter hanging lower, a few worn
    holes (none near the top), a slit, and (front: a y offset from the centre) only the part in front."""
    def f(p):
        ang = math.atan2(p.x - cx, -(p.y - cy))
        out = 1.0
        if tear > 0:
            tongue = noise.noise(Vector((ang * 9.0, 3.1 + seed, 0)))
            hem = zbot + tear * (0.07 + 0.05 * noise.noise(Vector((ang * 2.3, seed, 0))) - 0.035 * abs(math.sin(ang * 7.0 + 1.3)) ** 3)
            hem -= tear * 0.06 * min(max((tongue - 0.2) / 0.25, 0.0), 1.0)          # tatters hang in tongues
            hem += 0.008 * noise.noise(Vector((p.x * 60, p.y * 60, p.z * 60 + seed)))   # and the edge is ragged
            out = min(out, (p.z - max(hem, zbot + 0.004)) * 8.0)
        if holes > 0:
            n = noise.noise(Vector((ang * 3.0, p.z * 14.0, 7.7 + seed))) + 0.08 * noise.noise(Vector((p.x * 70, p.y * 70, p.z * 70)))
            h = (0.7 - 0.06 * holes) - n
            top = min(max((ztop - 0.07 - p.z) / 0.04, 0.0), 1.0)
            out = min(out, h + (1.0 - top))
        if slit:
            out = min(out, max(abs(ang + 1.675) - 0.06 + 0.02 * (p.z - zbot) * 4, (p.z - (zbot + 0.22)) * 4))
        if front is not None:
            out = min(out, (cy + front - p.y) * 10.0)
        return out
    return f


def orient_out(o, prefix):
    """Turns every face of a garment out, away from the body under it (a cloth sim's tent or a shell cut from the skin
    can come out wound inward; drawn one-sided in game, the near side of the cloth then vanished and the far side's
    inside showed through, legs and all)."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromObject(bpy.data.objects[prefix + "_Body"], bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.normal_update()
    flipped = 0
    for f in bm.faces:
        c = f.calc_center_median()
        loc, nrm, _, _ = tree.find_nearest(c)
        if loc is None:
            continue
        out = c - loc
        if out.length < 1e-4 or out.dot(nrm) < 0:
            out = nrm
        if f.normal.dot(out) < 0:
            f.normal_flip()
            flipped += 1
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    return flipped


def tear_field(o, field, subdiv=0, fray=1.0, threads=0.35, seed=0.0, prefix=None):
    """Tears a cloth mesh along the zero contour of field(p) (>= 0 keeps): faces are cut where the field crosses zero
    (not deleted whole, so a hole or a hem has the field's own smooth, ragged outline), then the torn edges are frayed:
    jittered along the cloth, curled a little off it, and some hang loose threads. subdiv cuts the cloth finer first."""
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    if subdiv:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=subdiv, use_grid_fill=True, smooth=0.0)
    bm.verts.ensure_lookup_table()
    F = [field(v.co) for v in bm.verts]
    out = bmesh.new()
    vmap, emap = {}, {}

    def nv(v):
        if v.index not in vmap:
            vmap[v.index] = out.verts.new(v.co)
        return vmap[v.index]

    def cross(a, b):
        key = (min(a.index, b.index), max(a.index, b.index))
        if key not in emap:
            fa, fb = F[a.index], F[b.index]
            emap[key] = out.verts.new(a.co.lerp(b.co, fa / (fa - fb)))
        return emap[key]

    for f in bm.faces:
        vs = list(f.verts)
        fs = [F[v.index] for v in vs]
        if min(fs) >= 0:
            poly = [nv(v) for v in vs]
        elif max(fs) < 0:
            continue
        else:
            poly = []
            for i in range(len(vs)):
                a, b = vs[i], vs[(i + 1) % len(vs)]
                if F[a.index] >= 0:
                    poly.append(nv(a))
                if (F[a.index] >= 0) != (F[b.index] >= 0):
                    poly.append(cross(a, b))
        if len(poly) >= 3 and len(set(poly)) == len(poly):
            try:
                out.faces.new(poly)
            except ValueError:
                pass
    bm.free()
    bmesh.ops.remove_doubles(out, verts=out.verts[:], dist=1e-5)
    bmesh.ops.delete(out, geom=[v for v in out.verts if not v.link_faces], context="VERTS")
    out.normal_update()
    # fray: the torn edge jittered along the cloth and curled off it; loose threads hang from some of it
    edge = [v for v in out.verts if v.is_boundary]
    for v in edge:
        n = v.normal
        j = Vector((noise.noise(v.co * 90 + Vector((seed, 0, 0))), noise.noise(v.co * 90 + Vector((0, seed + 5, 0))),
                    noise.noise(v.co * 90 + Vector((0, 0, seed + 9)))))
        j -= n * j.dot(n)
        v.co += j * 0.004 * fray + n * 0.0025 * fray * noise.noise(v.co * 40 + Vector((seed, 2, 0)))
    if threads > 0:
        k = 0
        for e in [e for e in out.edges if e.is_boundary]:
            k += 1
            if noise.noise(Vector((k * 0.37, seed, 1.7))) < 0.55 - threads:
                continue
            f0 = e.link_faces[0]
            mid = (e.verts[0].co + e.verts[1].co) / 2
            out_dir = (mid - f0.calc_center_median())
            if out_dir.z > -0.3 * out_dir.length:                       # threads hang from the lower edges (hems, holes' bottoms)
                continue
            L = 0.012 + 0.025 * abs(noise.noise(Vector((k * 0.91, seed, 4.2))))
            side = (e.verts[1].co - e.verts[0].co).normalized() * 0.0016
            pts = [mid, mid + Vector((0, 0, -L * 0.5)) + f0.normal * 0.002, mid + Vector((0, 0, -L)) + f0.normal * 0.004]
            prev = None
            for q in pts:
                ring = (out.verts.new(q - side), out.verts.new(q + side))
                if prev:
                    out.faces.new((prev[0], prev[1], ring[1], ring[0]))
                prev = ring
    out.to_mesh(me)
    out.free()
    for p in me.polygons:
        p.use_smooth = True
    if prefix:
        orient_out(o, prefix)
    return o


def _frame(d):
    d = Vector(d).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = d.cross(Vector((0, 1, 0)))
    side.normalize()
    return side, d.cross(side).normalized()


def lathe_bm(bm, prof, base, axis, segs=24, cap=True):
    """Adds to `bm` a profile [(radius, height)] turned round `axis` from `base`; caps both ends."""
    base, axis = Vector(base), Vector(axis).normalized()
    s, u = _frame(axis)
    rings = []
    for r, h in prof:
        c = base + axis * h
        rings.append([bm.verts.new(c + (s * math.cos(2 * math.pi * k / segs) + u * math.sin(2 * math.pi * k / segs)) * max(r, 1e-4))
                      for k in range(segs)])
    for i in range(len(rings) - 1):
        for k in range(segs):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return rings


def lathe(name, prof, base, axis, segs=24, cap=True):
    bm = bmesh.new()
    lathe_bm(bm, prof, base, axis, segs, cap)
    return mesh_obj(name, bm)


def tube_bm(bm, pts, radii, sides=8, cap=True, closed=False):
    """Adds to `bm` a tube through `pts` with a radius per point (or one radius), on rotation-minimising frames."""
    pts = [Vector(p) for p in pts]
    n = len(pts)
    tang = []
    for i in range(n):
        if closed:
            a, b = pts[(i - 1) % n], pts[(i + 1) % n]
        else:
            a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
        tang.append((b - a).normalized())
    s, _ = _frame(tang[0])
    rings = []
    for i in range(n):
        if i:
            s = (s - tang[i] * s.dot(tang[i])).normalized()
        u = tang[i].cross(s).normalized()
        r = radii[i] if hasattr(radii, "__len__") else radii
        rings.append([bm.verts.new(pts[i] + (s * math.cos(2 * math.pi * k / sides) + u * math.sin(2 * math.pi * k / sides)) * r)
                      for k in range(sides)])
    for i in range(n - 1 + (1 if closed else 0)):
        A, B = rings[i], rings[(i + 1) % n]
        for k in range(sides):
            bm.faces.new((A[k], A[(k + 1) % sides], B[(k + 1) % sides], B[k]))
    if cap and not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return rings


def tube(name, pts, radii, sides=8, cap=True, closed=False):
    bm = bmesh.new()
    tube_bm(bm, pts, radii, sides, cap, closed)
    return mesh_obj(name, bm)


def blob_bm(bm, centre, size, segs=12, rings=8, lumpy=0.0, seed=0.0):
    """Adds to `bm` a sphere scaled to `size` (x, y, z half extents), optionally lumpy."""
    m = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    for v in m["verts"]:
        d = v.co.copy()
        k = 1.0 + lumpy * noise.noise(d * 2.5 + Vector((seed, 0, 0)))
        v.co = Vector(centre) + Vector((d.x * size[0], d.y * size[1], d.z * size[2])) * k
    return m


def mesh_obj(name, bm, smooth=True):
    """An object from a bmesh (replacing one of the same name), its faces turned outward (the bakes cast along them)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj(name, bm, smooth)


_DETAIL = {
    # kind: (texture type, noise size, (x, y, z) stretch of the texture space, default strength in metres)
    "cloth": ("CLOUDS", 0.012, (1.0, 1.0, 0.18), 0.004),     # long vertical folds
    "weave": ("CLOUDS", 0.0016, (1.0, 1.0, 1.0), 0.0012),
    "iron": ("VORONOI", 0.018, (1.0, 1.0, 1.0), 0.0016),     # hammer dents
    "bone": ("CLOUDS", 0.006, (1.0, 1.0, 0.35), 0.0015),     # grain
    "slag": ("VORONOI", 0.022, (1.0, 1.0, 1.0), 0.006),      # cracked plates
    "leather": ("CLOUDS", 0.004, (1.0, 1.0, 1.0), 0.0012),
}


def detail(o, kind, strength=None, seed=0):
    """Surface detail on a high part (a bake source) as a displacement after its subdivision: folds, weave, dents,
    grain, cracks. game() drops it, so it lives only in the baked normal map."""
    tt, size, stretch, st = _DETAIL[kind]
    tex = bpy.data.textures.new("%s_%s" % (o.name, kind), tt)
    tex.noise_scale = size
    if tt == "CLOUDS":
        tex.noise_depth = 3
        tex.noise_basis = "BLENDER_ORIGINAL"
    else:
        tex.distance_metric = "DISTANCE"
        tex.color_mode = "INTENSITY"
    emp = bpy.data.objects.new("%s_%s_space" % (o.name, kind), None)
    bpy.context.scene.collection.objects.link(emp)
    emp.scale = stretch
    emp.location = (seed * 0.37, seed * 0.11, 0)
    emp.hide_render = True
    m = o.modifiers.new("detail_" + kind, "DISPLACE")
    m.texture = tex
    m.texture_coords = "OBJECT"
    m.texture_coords_object = emp
    m.strength = st if strength is None else strength
    m.mid_level = 0.5
    return m


def bind_rigid(parts):
    """bind()'s rigid half alone: name -> function(world point) -> bone (props on Prop_ bones added after the body)."""
    arm = bpy.data.objects["UmbralHumanoid"]
    for name, assign in parts.items():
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


def skirt_weights(name, prefix, hips_keep=0.45, side_w=0.12):
    """Rebinds a hanging skirt/robe/kilt/apron so it moves as one piece of cloth instead of being torn between the legs
    (weights taken from the nearest skin split the cloth between the thighs, and a stride or a death sprawl smeared it):
    the hips hold its waist and keep `hips_keep` of its hem; the rest follows the legs, blended across the front and
    back by how far each point lies to either side (`side_w` metres to be all one leg's), upper leg above the knee,
    lower leg below. At most four influences a vertex (Godot's skin)."""
    o = bpy.data.objects[name]
    J = joints(prefix)
    me = o.data
    zs = np.array([v.co.z for v in me.vertices])
    z_top, z_bot = zs.max(), zs.min()
    knee = (J["l-knee"][2] + J["r-knee"][2]) / 2
    o.vertex_groups.clear()
    G = {n: o.vertex_groups.new(name=n) for n in ("Hips", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg")}
    for v in me.vertices:
        h = (z_top - v.co.z) / max(z_top - z_bot, 1e-6)
        hip = 1.0 - (1.0 - hips_keep) * float(smoothstep(0.0, 0.4, h))
        leg = 1.0 - hip
        left = 0.5 + 0.5 * max(-1.0, min(1.0, v.co.x / side_w))          # +X is the character's left
        lower = float(smoothstep(knee + 0.06, knee - 0.06, v.co.z))
        ws = {"Hips": hip}
        for s, f in (("Left", left), ("Right", 1.0 - left)):                # thigh blending into shin across the knee
            ws[s + "UpperLeg"] = leg * f * (1.0 - lower)
            ws[s + "LowerLeg"] = leg * f * lower
        if len([w for w in ws.values() if w > 1e-4]) > 4:                  # keep four: drop the least, renormalised
            ws.pop(min(ws, key=ws.get))
        tot = sum(ws.values())
        for n, w in ws.items():
            if w > 1e-4:
                G[n].add([v.index], w / tot, "REPLACE")
    if not any(m.type == "ARMATURE" for m in o.modifiers):
        am = o.modifiers.new("rig", "ARMATURE")
        am.object = bpy.data.objects["UmbralHumanoid"]


def add_prop_bone(name, parent, head, tail):
    """A Prop_ bone after the profile's on the fitted UmbralHumanoid (skeleton.add_bone)."""
    import importlib
    from aaa import skeleton
    importlib.reload(skeleton)
    return skeleton.add_bone(bpy.data.objects["UmbralHumanoid"], name, parent, head, tail)
