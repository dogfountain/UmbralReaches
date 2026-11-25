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


def ground(prefix):
    """Stands the body on the origin: the soles' lowest vertex to z = 0, the joint landmarks moved with it (a tall or
    short MakeHuman macro leaves the feet off the ground)."""
    h = bpy.data.objects[prefix + "_Body"]
    dz = -min(v.co.z for v in h.data.vertices)
    for v in h.data.vertices:
        v.co.z += dz
    J = json.loads(h["joints"])
    h["joints"] = json.dumps({k: [p[0], p[1], p[2] + dz] for k, p in J.items()})
    h.data.update()
    return dz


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
    `extra(P, N, J) -> D` adds a character's own displacement (scars, growths, brands): D along the normals (n,),
    a move (n, 3) (a skull face: along a normal the eyelids' rims turn the wrong way), or a (D, V) pair."""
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
    V = np.zeros_like(P)
    if extra:
        e = extra(P, N, J)            # along the normals (n,), a move (n, 3), or both as a (D, V) pair
        if isinstance(e, tuple):
            D += e[0]
            V += e[1]
        elif e.ndim == 2:
            V += e
        else:
            D += e
    me.vertices.foreach_set("co", (P + N * D[:, None] + V).ravel())
    me.update()
    skin_regions(hi, P, J)
    hi.hide_render = False
    return hi


def skin_regions(obj, P, J):
    """Writes the point attribute "aaa_region" (0..1) on the high: where skin bunches and is worked (knuckles, brow,
    the neck's folds, elbows, knees, palms), so the skin material's pores and fine wrinkles run stronger there."""
    def g(c, s):
        return np.exp(-(np.linalg.norm(P - np.asarray(c), axis=1) / s) ** 2)
    R = np.zeros(len(P))
    for sd in ("l", "r"):
        for f in range(1, 6):
            for seg in (2, 3):
                k = "%s-finger-%d-%d" % (sd, f, seg)
                if k in J:
                    R += g(J[k], 0.012)
        for k, s_ in ((sd + "-elbow", 0.035), (sd + "-knee", 0.04), (sd + "-hand", 0.04)):
            if k in J:
                R += 0.7 * g(J[k], s_)
    ez = J["l-eye"][2]
    R += g((0.0, J["l-eye"][1] - 0.01, ez + 0.035), 0.035)              # the brow
    R += 0.8 * g(J["neck"], 0.06)
    R = np.clip(R, 0.0, 1.0)
    at = obj.data.color_attributes.get("aaa_region") or obj.data.color_attributes.new("aaa_region", "FLOAT_COLOR", "POINT")
    cols = np.repeat(R[:, None], 4, axis=1)
    cols[:, 3] = 1.0
    at.data.foreach_set("color", cols.astype(np.float32).ravel())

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


def rope_belt(name, prefix, z, strands=2, thick=0.0042, twist=14, slack=0.0):
    a0, b0, cy0 = _waist(prefix, z)
    a0, b0 = a0 + 0.006 + slack, b0 + 0.006 + slack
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


def hard_plate(name, prefix, centre, radius, offset=0.012, thickness=0.006, bevel=0.002, falloff=1.0, keep=None, smooth=0):
    """An armour plate: the body's surface within `radius` of `centre` (a Vector), lifted `offset` along its normals,
    given thickness and a bevelled edge (pauldrons, breastplates, greaves, bone plates). Shape it after with a sculpt
    or by scaling; wear comes from the bake + the iron/bone smart material. `keep(co) -> bool` further limits the
    region (a cuirass without the arms); `smooth` passes take the body's small forms out of the plate first."""
    b = bpy.data.objects[prefix + "_Body"]
    bm = bmesh.new()
    bm.from_mesh(b.data)
    test = keep
    keep = {v for v in bm.verts if (v.co - centre).length < radius and (test is None or test(v.co))}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(v in keep for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    for _ in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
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

# ----------------------------------------------------------------------------- more garments and props (gaunt .. bulwark)


def _body_np(prefix):
    b = bpy.data.objects[prefix + "_Body"]
    n = len(b.data.vertices)
    P = np.empty(n * 3)
    b.data.vertices.foreach_get("co", P)
    return P.reshape(-1, 3)


def section(prefix, z, xmax=0.26, band=0.012):
    """(half-width x, half-depth y, centre y) of the trunk's section at height z; arms (past `xmax`, or split from the
    trunk by a gap) left out. _waist with a wider reach for heavy bodies."""
    P = _body_np(prefix)
    s = P[(np.abs(P[:, 2] - z) < band) & (np.abs(P[:, 0]) < xmax)]
    xs = np.sort(np.abs(s[:, 0]))
    gap = np.nonzero(np.diff(xs) > 0.02)[0]
    xm = xs[gap[0]] if len(gap) else xs[-1]
    t = s[np.abs(s[:, 0]) <= xm + 1e-6]
    return float(xm), float((t[:, 1].max() - t[:, 1].min()) / 2), float((t[:, 1].max() + t[:, 1].min()) / 2)


def _tear_hem(bm, tear, seed, holes=0.0, top=None):
    zs = [v.co.z for v in bm.verts]
    ztop, zbot = (top if top is not None else max(zs)), min(zs)
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        ang = math.atan2(c.x, -c.y)
        hem = zbot + tear * (0.05 + 0.04 * noise.noise(Vector((ang * 2.3, seed, 0))) - 0.03 * abs(math.sin(ang * 7.0 + 1.3)) ** 3)
        tatter = noise.noise(Vector((ang * 9.0, 3.1 + seed, 0))) > 0.35
        if tear > 0 and c.z < hem and not (tatter and c.z > zbot + 0.004):
            kill.append(f)
        elif holes > 0 and c.z < ztop - 0.06 and noise.noise(Vector((ang * 3.0, c.z * 14.0, 7.7 + seed))) > 0.66 - 0.07 * holes:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def hood(name, prefix, drop=0.2, back=0.08, offset=0.014, puff=0.035, flare=0.25, face=(0.062, 0.1), point=0.05,
         folds=0.01, nfold=9, tear=1.0, holes=0.0, smooth=24, arm_cut=0.05, seed=0.0, thickness=0.005, loose=1.0,
         cowl=(1.05, 1.08, 1.1), sim=0, pin_z=0.0, pin_band=None, bending=0.05, pin_face=False, vdrop=0.0):
    """A hood falling into a mantle over the shoulders (pilgrim's cowl, the Gaunt's shroud): the body's own surface from the
    crown down to `drop` below the neck (`back` further down behind; arms cut off past the shoulder), smoothed of the ears
    and face under it, lifted off it (`puff` more over the crown, `flare` metres out per metre below the neck), a point
    fallen back, the face left open (half-width, half-height), hanging folds and a torn hem. `loose` pushes it out to a
    cowl (an ellipsoid round the skull, `cowl` times its half-width, half-depth and height above the eyes, falling straight past the jaw to the shoulders): a deep
    opening the face sits back in. `sim` frames of Blender's cloth sim (the hood pinned above `pin_z` over the neck joint)
    let the mantle settle on the shoulders in real folds before it is torn. Shell from the body, so weight transfer binds
    it to the head, neck and shoulders."""
    J = joints_v(prefix)
    b = bpy.data.objects[prefix + "_Body"]
    neck, hd, hd2 = J["neck"], J["head"], J["head-2"]
    hc = (hd + hd2) / 2
    eye_z = (J["l-eye"].z + J["r-eye"].z) / 2
    sh_x = abs(J["l-shoulder"].x)
    zf = eye_z - 0.04
    bm = bmesh.new()
    bm.from_mesh(b.data)

    def keep(c):
        zc = neck.z - drop - (back if c.y > neck.y else back * max(0.0, 1.0 + (c.y - neck.y) / 0.08))
        if vdrop:                       # longer at the front and back centre than over the arms: a curved, hanging hem
            zc -= vdrop * math.cos(math.atan2(c.x, -(c.y - neck.y))) ** 2
        if c.z < zc:
            return False
        lim = sh_x + arm_cut if c.z > J["l-shoulder"].z - 0.03 else sh_x * 0.92
        if abs(c.x) > lim:
            return False
        if c.y < hd.y - 0.01 and (c.x / face[0]) ** 2 + ((c.z - zf) / face[1]) ** 2 < 1.0:
            return False                                                   # the open face
        if c.y < hd.y and c.z < J["jaw"].z + 0.01 and c.z > neck.z - 0.02 and abs(c.x) < face[0] * 0.9:
            return False                                                   # under the chin: open to the throat
        return True
    keepv = {v for v in bm.verts if keep(v.co)}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(v in keepv for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    # keep the largest piece (stray islands at the armpits)
    seen, best = set(), []
    for v0 in bm.verts:
        if v0 in seen:
            continue
        isl, stack = [], [v0]
        seen.add(v0)
        while stack:
            v = stack.pop()
            isl.append(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w not in seen:
                    seen.add(w)
                    stack.append(w)
        if len(isl) > len(best):
            best = isl
    bv = set(best)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in bv], context="VERTS")
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=40)    # the eyes' and mouth's holes
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    for _ in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    Pb = _body_np(prefix)
    hs = Pb[np.abs(Pb[:, 2] - eye_z) < 0.01]
    top = Pb[:, 2].max()
    ec = Vector((0, float(hs[:, 1].max() + hs[:, 1].min()) / 2 + 0.01, eye_z + 0.01))
    rx = float(np.abs(hs[:, 0]).max()) * cowl[0]
    ry = float(hs[:, 1].max() - hs[:, 1].min()) / 2 * cowl[1]
    rz = (float(top) - ec.z) * cowl[2]
    for v in bm.verts:
        d = v.co - ec
        if v.co.z < neck.z - 0.05 or loose <= 0:
            continue
        q = Vector((d.x / rx, d.y / ry, max(d.z, 0.0) / rz)).length
        if q < 1.0:
            k = loose * min(1.0, (v.co.z - (neck.z - 0.05)) / 0.05)
            if d.z > 0:
                v.co = v.co.lerp(ec + d / q, k)
            else:
                h = Vector((d.x, d.y, 0.0)) / max(q, 1e-3)
                v.co = v.co.lerp(Vector((ec.x + h.x, ec.y + h.y, v.co.z)), k)
    for _ in range(6):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.normal_update()
    pdir = Vector((0, 0.85, 0.5)).normalized()
    for v in bm.verts:
        c = v.co
        r = c - hc
        up = max(0.0, min(1.0, (c.z - zf + 0.02) / 0.12))
        below = max(0.0, neck.z - c.z)
        ang = math.atan2(c.x, -(c.y - neck.y))
        fold = folds * math.sin(ang * nfold + 1.7 * noise.noise(Vector((ang * 1.3, c.z * 6.0, seed)))) * min(1.0, below / max(drop, 0.05))
        pk = point * math.exp(-((r.normalized() - pdir).length / 0.45) ** 2) if r.length > 1e-4 else 0.0
        out = Vector((c.x, (c.y - neck.y) * 0.8, 0.0))
        out = out.normalized() if out.length > 1e-4 else Vector((0, 1, 0))
        v.co = c + v.normal * (offset + puff * up + fold * 0.5 + pk) + out * (flare * below + fold * 0.5)
    for _ in range(3):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    if sim > 0:
        o = _obj(name, bm, smooth=False)
        scn = bpy.context.scene
        collider(prefix, True)
        pin = o.vertex_groups.new(name="pin")
        if pin_band:                    # pinned at the neck only: the hood falls onto the skull, the mantle onto the shoulders
            pv = [v.index for v in o.data.vertices if neck.z + pin_band[0] < v.co.z < neck.z + pin_band[1] and v.co.y > hd.y - 0.03]
            if pin_face:                # the face opening's rim held where it frames the face (the cloth falls behind it)
                bmf = bmesh.new()
                bmf.from_mesh(o.data)
                pv += [v.index for v in bmf.verts if v.is_boundary and v.co.y < hd.y - 0.02 and v.co.z > J["jaw"].z - 0.01]
                bmf.free()
        else:
            pv = [v.index for v in o.data.vertices if v.co.z > neck.z + pin_z]
        pin.add(pv, 1.0, "REPLACE")
        cl = o.modifiers.new("cloth", "CLOTH")
        st = cl.settings
        st.quality = 10
        st.mass = 0.25
        st.tension_stiffness = 10
        st.compression_stiffness = 6
        st.bending_stiffness = bending
        st.air_damping = 3.0
        st.vertex_group_mass = "pin"
        cl.collision_settings.distance_min = 0.004
        cl.collision_settings.use_self_collision = True
        cl.collision_settings.self_distance_min = 0.003
        cl.point_cache.frame_start = 1
        cl.point_cache.frame_end = sim
        for f in range(1, sim + 1):
            scn.frame_set(f)
        _apply_mod(o, cl)
        scn.frame_set(1)
        o.vertex_groups.clear()
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bpy.data.objects.remove(o, do_unlink=True)
    if tear > 0 or holes > 0:
        _tear_hem(bm, tear, seed, holes, top=neck.z)
    o = _obj(name, bm)
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = thickness
    so.offset = 1.0
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    return o


def trunk_profile(prefix, z, xmax=0.26, band=0.01, bins=48):
    """The trunk's outline at height z as a function angle -> surface point (angle 0 = front, -Y; pi/2 = +X): the
    slice's furthest vertex per angle bin, smoothed, arms (split from the trunk by a gap) left out."""
    P = _body_np(prefix)
    s = P[(np.abs(P[:, 2] - z) < band) & (np.abs(P[:, 0]) < xmax)]
    xs = np.sort(np.abs(s[:, 0]))
    gap = np.nonzero(np.diff(xs) > 0.02)[0]
    xm = xs[gap[0]] if len(gap) else xs[-1]
    s = s[np.abs(s[:, 0]) <= xm + 1e-6]
    cy = (s[:, 1].max() + s[:, 1].min()) / 2
    ang = np.arctan2(s[:, 0], -(s[:, 1] - cy))
    rad = np.hypot(s[:, 0], s[:, 1] - cy)
    k = ((ang + np.pi) / (2 * np.pi) * bins).astype(int) % bins
    R = np.zeros(bins)
    np.maximum.at(R, k, rad)
    for _ in range(3):                                   # fill empty bins, then smooth round the ring
        e = R <= 0
        R[e] = np.maximum(np.roll(R, 1), np.roll(R, -1))[e]
    R = (np.roll(R, 1) + 2 * R + np.roll(R, -1)) / 4

    def at(a, slack=0.0):
        f = ((a + math.pi) / (2 * math.pi) * bins) % bins
        i0 = int(f) % bins
        t = f - int(f)
        r = R[i0] * (1 - t) + R[(i0 + 1) % bins] * t + slack
        return Vector((r * math.sin(a), cy - r * math.cos(a), z))
    return at


def torso_band(name, prefix, z0, z1, turns=3.0, width=0.05, slack=0.004, xmax=0.26, seed=0.0, sag=0.012, layer=0.0, soft=False):
    """A cloth band wound round the trunk from z0 up to z1 (burial linen, a binding): a spiral strip on the body's own
    outline (trunk_profile, both edges on the surface at their own height), a little slack, its width ragged."""
    bm = bmesh.new()
    steps = int(turns * 72)
    prev = None
    prof = {}

    def pt(z, a, sl):
        key = round(z / 0.006)
        if key not in prof:
            prof[key] = trunk_profile(prefix, key * 0.006, xmax)
        return prof[key](a, sl)
    for i in range(steps + 1):
        u = i / steps
        a = 2 * math.pi * turns * u
        z = z0 + (z1 - z0) * u - sag * (0.5 + 0.5 * math.cos(a))
        w = width * (0.85 + 0.3 * noise.noise(Vector((u * 23.0, seed, 1.0))))
        sl = slack * (1.0 + 0.6 * noise.noise(Vector((u * 9.0, seed, 0.3)))) + layer * turns * u
        lo, hi = pt(z - w / 2, a, sl), pt(z + w / 2, a, sl)
        out = Vector((math.sin(a), -math.cos(a), 0))
        th = 0.0015 if soft else 0.003
        ring = [bm.verts.new(lo), bm.verts.new(hi), bm.verts.new(hi + out * th), bm.verts.new(lo + out * th)]
        if prev:
            for k in range(4):
                bm.faces.new((prev[k], prev[(k + 1) % 4], ring[(k + 1) % 4], ring[k]))
        prev = ring
    o = _obj(name, bm)
    if soft:                          # wound cloth, not slabs: its edges rolled soft by a subdivision the bake carries
        sb = o.modifiers.new("sub", "SUBSURF")
        sb.levels = 1
        sb.render_levels = 2
    return o


def _box(bm, ctr, size, M=None, taper=0.0):
    """An axis box (centre, (sx, sy, sz)) transformed by matrix M (3x3 rotation Matrix or None); `taper` narrows its top."""
    from mathutils import Matrix
    M = M or Matrix.Identity(3)
    sx, sy, sz = size
    vs = []
    for dz in (-1, 1):
        k = 1.0 - taper if dz > 0 else 1.0
        for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            vs.append(bm.verts.new(Vector(ctr) + M @ Vector((dx * sx * 0.5 * k, dy * sy * 0.5, dz * sz * 0.5))))
    for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        bm.faces.new([vs[i] for i in f])


def _cyl(bm, a, b, r0, r1=None, segs=8):
    a, b = Vector(a), Vector(b)
    r1 = r0 if r1 is None else r1
    d = (b - a).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = d.cross(Vector((1, 0, 0)))
    side.normalize()
    up = side.cross(d)
    rings = []
    for p, r in ((a, r0), (b, r1)):
        rings.append([bm.verts.new(p + (side * math.cos(2 * math.pi * k / segs) + up * math.sin(2 * math.pi * k / segs)) * r) for k in range(segs)])
    for k in range(segs):
        bm.faces.new((rings[0][k], rings[0][(k + 1) % segs], rings[1][(k + 1) % segs], rings[1][k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[1])


def planks(name, w, h, t=0.035, boards=5, gap=0.006, bands=(0.18, 0.5, 0.82), band_w=0.05, rivets=True, curve=0.06,
           chip=0.08, seed=0.0, M=None, at=(0, 0, 0)):
    """A board door (the Bulwark's door-shield, a coffin lid): `boards` planks side by side with gaps and chipped ends,
    bowed `curve` metres, iron bands across with rivets. Local frame: x across, z up, -y the face; then M (3x3) and `at`.
    Two material slots: 0 wood, 1 iron (assign them after). Bevelled by a modifier (the bake source; the game mesh keeps
    the boxes)."""
    from mathutils import Matrix
    M = M or Matrix.Identity(3)
    at = Vector(at)
    bm = bmesh.new()
    bw = (w - gap * (boards - 1)) / boards

    def bow(x):
        return curve * (2.0 * x / w) ** 2
    for i in range(boards):
        x = -w / 2 + bw / 2 + i * (bw + gap)
        top = h / 2 - chip * max(0.0, noise.noise(Vector((i * 1.7, seed, 0.0)))) * 2.0
        bot = -h / 2 + chip * 0.4 * max(0.0, noise.noise(Vector((i * 2.3, seed, 5.0))))
        _box(bm, at + M @ Vector((x, bow(x), (top + bot) / 2)), (bw, t, top - bot), M, taper=0.15 * max(0.0, noise.noise(Vector((i, seed, 9.0)))))
    nw = len(bm.faces)
    for zb in bands:
        z = -h / 2 + zb * h
        segs = 12
        for j in range(segs):
            x0 = -w / 2 - 0.01 + (w + 0.02) * j / segs
            x1 = -w / 2 - 0.01 + (w + 0.02) * (j + 1) / segs
            xm = (x0 + x1) / 2
            ang = math.atan(8.0 * curve * xm / (w * w))
            R = M @ Matrix.Rotation(ang, 3, "Z")
            _box(bm, at + M @ Vector((xm, bow(xm) - t / 2 - 0.004, z)), (x1 - x0 + 0.002, 0.008, band_w), R)
            if rivets and j % 2 == 0:
                _cyl(bm, at + M @ Vector((xm, bow(xm) - t / 2 - 0.008, z)), at + M @ Vector((xm, bow(xm) - t / 2 - 0.016, z)), 0.009, 0.006, 6)
    bm.faces.ensure_lookup_table()
    for k, f in enumerate(bm.faces):
        f.material_index = 0 if k < nw else 1
    o = _obj(name, bm, smooth=False)
    bv = o.modifiers.new("bevel", "BEVEL")
    bv.width = 0.004
    bv.segments = 2
    bv.limit_method = "ANGLE"
    return o


def staff(name, a, b, r=0.016, knots=5, crook=0.0, seed=0.0, segs=8):
    """A knotted wooden staff from a to b (radius r), knots swelling along it, the top bent back into a crook."""
    a, b = Vector(a), Vector(b)
    d = (b - a)
    L = d.length
    d.normalize()
    side = d.cross(Vector((0, 1, 0)))
    if side.length < 1e-3:
        side = d.cross(Vector((1, 0, 0)))
    side.normalize()
    up = side.cross(d)
    bm = bmesh.new()
    n = 40
    rings = []
    for i in range(n + 1):
        t = i / n
        p = a + d * (L * t) + side * (0.012 * noise.noise(Vector((t * 3.0, seed, 0))))
        if crook and t > 0.85:
            u = (t - 0.85) / 0.15
            p += up * crook * u * u - d * crook * 0.5 * u ** 3
        rr = r * (1.0 - 0.25 * t)
        for k in range(knots):
            tk = (k + 0.5) / knots
            rr += r * 0.35 * math.exp(-((t - tk) / 0.02) ** 2)
        rr *= 1.0 + 0.08 * noise.noise(Vector((t * 30.0, seed, 3.0)))
        rings.append([bm.verts.new(p + (side * math.cos(2 * math.pi * k / segs) + up * math.sin(2 * math.pi * k / segs)) * rr) for k in range(segs)])
    for i in range(n):
        for k in range(segs):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return _obj(name, bm)


def skull_disp(P, J, k=1.0):
    """A move (n, 3, metres, numpy) per vertex of P that draws a MakeHuman face back to its skull: deep orbits, the nose
    gone to its cavity, the cheeks fallen under the cheekbones, the temples sunk, the lips gone from a ridge of teeth,
    the brow standing. Moves go straight back into the head (+Y), not along normals (an eyelid's rim faces inward and
    would come forward). k scales it (1 a bare skull, ~0.7 a dried corpse's face)."""
    x, y, z = P.T
    ez, ey, ex = J["l-eye"][2], J["l-eye"][1], abs(J["l-eye"][0])
    hy = J["head"][1]
    front = np.clip((ey + 0.03 - y) / 0.03, 0, 1)
    back = np.zeros(len(P))
    side = np.zeros(len(P))

    def to(depth, w):                  # back to the plane y = ey + depth where w (flattens what stood in front of it)
        return w * np.maximum(0.0, ey + depth - y)
    for s in (1, -1):
        back += to(0.012, np.exp(-(((x - s * ex) / 0.02) ** 2 + ((z - ez) / 0.017) ** 4)))                 # the orbits
        back -= 0.004 * np.exp(-(((x - s * (ex + 0.03)) / 0.014) ** 2 + ((z - (ez - 0.028)) / 0.01) ** 2))  # cheekbones
        back += 0.011 * np.exp(-(((x - s * (ex + 0.018)) / 0.018) ** 2 + ((z - (ez - 0.062)) / 0.018) ** 2))  # cheeks
        side -= s * 0.007 * np.exp(-(np.linalg.norm(P - np.array([s * 0.066, hy - 0.04, ez + 0.025]), axis=1) / 0.022) ** 2)
    back += to(-0.004, np.exp(-((x / 0.014) ** 4 + ((z - (ez - 0.042)) / 0.026) ** 4)))                # the nose, to its cavity
    back += to(-0.03, np.exp(-((x / 0.032) ** 4 + ((z - (ez - 0.078)) / 0.016) ** 2)))                 # the lips, to the teeth
    back -= 0.0035 * np.maximum(np.sin(x * 380.0), 0) ** 0.5 * np.exp(-((z - (ez - 0.074)) / 0.008) ** 2) * (np.abs(x) < 0.028)
    back -= 0.004 * np.exp(-((x / 0.045) ** 2 + ((z - (ez + 0.024)) / 0.01) ** 2))                        # the brow
    V = np.zeros_like(P)
    V[:, 1] = back * front * k
    V[:, 0] = side * k
    return V


def skull(name, prefix, at, scale=0.8, M=None, jaw=True, ears=True):
    """A skull from the body's own head (the anatomy is MakeHuman's): the head cut off at the neck, the ears smoothed
    away, the eye sockets, the nose cavity and the temples sunk, the cheekbones and brow raised, the lips drawn back to
    a ridge of teeth; scaled and moved to `at` (rotated by M). Bone material after."""
    from mathutils import Matrix
    J = joints_v(prefix)
    b = bpy.data.objects[prefix + "_Body"]
    bm = bmesh.new()
    bm.from_mesh(b.data)
    zc = J["neck"].z + 0.035 if jaw else J["jaw"].z + 0.01
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < zc or abs(v.co.x) > 0.11], context="VERTS")
    hc = (J["head"] + J["head-2"]) / 2
    ex = abs(J["l-eye"].x)
    ez = J["l-eye"].z
    ey = J["l-eye"].y
    for _ in range(6):
        ear = [v for v in bm.verts if abs(v.co.x) > 0.055 and abs(v.co.z - (ez - 0.02)) < 0.05 and v.co.y > ey + 0.03 and not v.is_boundary]
        bmesh.ops.smooth_vert(bm, verts=ear, factor=0.9, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.normal_update()
    Jn = {k: np.array(v) for k, v in J.items()}
    Pn = np.array([v.co[:] for v in bm.verts])
    V = skull_disp(Pn, Jn, 1.0)
    for v, d in zip(bm.verts, V):
        v.co = v.co + Vector(d)
    M = M or Matrix.Identity(3)
    for v in bm.verts:
        v.co = Vector(at) + M @ ((v.co - hc) * scale)
    return _obj(name, bm)


def spikes(name, pts, length=0.08, r=0.012, segs=6, curl=0.0):
    """Horn/bone spikes: each (base, direction) a curved cone (crests, spurs)."""
    bm = bmesh.new()
    for base, dr in pts:
        base, dr = Vector(base), Vector(dr).normalized()
        side = dr.cross(Vector((1, 0, 0)))
        if side.length < 1e-3:
            side = dr.cross(Vector((0, 1, 0)))
        side.normalize()
        up = side.cross(dr)
        R = []
        rings = 5
        for i in range(rings):
            t = i / rings
            ctr = base + dr * (length * t) + up * (curl * t * t)
            rr = r * (1 - t) ** 0.9
            R.append([bm.verts.new(ctr + (side * math.cos(2 * math.pi * k / segs) + up * math.sin(2 * math.pi * k / segs)) * rr) for k in range(segs)])
        for i in range(rings - 1):
            for k in range(segs):
                bm.faces.new((R[i][k], R[i][(k + 1) % segs], R[i + 1][(k + 1) % segs], R[i + 1][k]))
        tip = bm.verts.new(base + dr * length + up * curl)
        for k in range(segs):
            bm.faces.new((R[-1][k], R[-1][(k + 1) % segs], tip))
        bm.faces.new(list(reversed(R[0])))
    return _obj(name, bm)


def join(name, objs):
    """Joins objects into one (material slots kept) named `name` (an older object of that name is removed first, or the
    join would be named <name>.001 and the old one found by name)."""
    old = bpy.data.objects.get(name)
    if old is not None and old not in objs:
        bpy.data.objects.remove(old, do_unlink=True)
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    return o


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


def tube(name, paths, segs=8):
    """Tubes along polylines with a radius per point and rounded ends (bone bars, ribs, iliac crests): each path is
    (points, radii) or (points, radii, flatten) where flatten (0..1) squashes it along the normal of the body below it
    (a rib is flatter than round); `flat_dirs` from the points' own curvature."""
    bm = bmesh.new()
    for path in paths:
        pts = [Vector(p) for p in path[0]]
        rr = list(path[1])
        flat = path[2] if len(path) > 2 else 0.0
        fdir = path[3] if len(path) > 3 else None
        rings = []
        n = len(pts)
        for i in range(n):
            tg = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            ref = Vector(fdir[i]) if fdir else Vector((0, 0, 1))
            side = tg.cross(ref)
            if side.length < 1e-4:
                side = tg.cross(Vector((1, 0, 0)))
            side.normalize()
            up = side.cross(tg).normalized()
            rings.append([bm.verts.new(pts[i] + (side * math.cos(2 * math.pi * k / segs) + up * math.sin(2 * math.pi * k / segs) * (1.0 - flat)) * rr[i]) for k in range(segs)])
        for i in range(n - 1):
            for k in range(segs):
                bm.faces.new((rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]))
        for i, sgn in ((0, -1), (n - 1, 1)):              # rounded caps
            tg = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized() * sgn
            tip = bm.verts.new(pts[i] + tg * rr[i] * 0.8)
            ring = rings[i] if sgn > 0 else list(reversed(rings[i]))
            for k in range(segs):
                bm.faces.new((ring[k], ring[(k + 1) % segs], tip))
    o = _obj(name, bm)
    return o


def sleeve(name, prefix, side, reach=0.75, slack=0.012, flare=0.06, sag=0.03, segs=20, tear=0.7, seed=0.0,
           chain=("shoulder", "elbow", "hand"), sim=0, pin=0.35, thickness=0.004):
    """A wide sleeve on one limb (`side` "l"/"r"; `chain` its three joints: an arm, or a leg for trousers), from the top
    joint down to `reach` of the lower segment: rings round the limb's own radius plus `slack`, widening by `flare` to
    the cuff and sagging by `sag` under the limb, a ragged cuff. `sim` frames of cloth sim (the top `pin` of its length
    pinned, the limb a collider) let the cuff fall and hang as a thin hem."""
    J = joints_v(prefix)
    P = _body_np(prefix)
    sh, el, ha = J[side + "-" + chain[0]], J[side + "-" + chain[1]], J[side + "-" + chain[2]]
    bm = bmesh.new()
    path = []
    for i in range(10):
        path.append((sh + (el - sh) * (i / 10), sh, el, i / 10))
    for i in range(int(reach * 12) + 1):
        path.append((el + (ha - el) * (i / 12), el, ha, i / 12))
    R = []
    for j, (c, a, b, t) in enumerate(path):
        f = j / (len(path) - 1)
        d = (b - a).normalized()
        sd = d.cross(Vector((0, 0, 1))).normalized()
        upv = sd.cross(d).normalized()
        r = _limb_r(P, a, b, t) + slack + flare * f ** 1.6
        ring = []
        for k in range(segs):
            ang = 2 * math.pi * k / segs
            rad = sd * math.cos(ang) + upv * math.sin(ang)
            hang = max(0.0, -rad.z) * sag * f                # the slack cloth hangs under the arm
            ring.append(bm.verts.new(c + rad * r + Vector((0, 0, -hang))))
        R.append(ring)
    for i in range(len(R) - 1):
        for k in range(segs):
            bm.faces.new((R[i][k], R[i][(k + 1) % segs], R[i + 1][(k + 1) % segs], R[i + 1][k]))
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        tcuff = (c - ha).length
        if tear > 0 and tcuff < (1.0 - reach) * (ha - el).length + 0.03 * tear * (1 + noise.noise(c * 40 + Vector((seed, 0, 0)))):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    o = _obj(name, bm)
    if sim > 0:
        scn = bpy.context.scene
        collider(prefix, True)
        L = (el - sh).length + (ha - el).length * reach
        pg = o.vertex_groups.new(name="pin")
        pg.add([v.index for v in o.data.vertices if (v.co - sh).length < L * pin], 1.0, "REPLACE")
        cl = o.modifiers.new("cloth", "CLOTH")
        st = cl.settings
        st.quality = 10
        st.mass = 0.2
        st.tension_stiffness = 10
        st.compression_stiffness = 5
        st.bending_stiffness = 0.08
        st.air_damping = 3.0
        st.vertex_group_mass = "pin"
        cl.collision_settings.distance_min = 0.004
        cl.collision_settings.use_self_collision = True
        cl.collision_settings.self_distance_min = 0.003
        cl.point_cache.frame_start = 1
        cl.point_cache.frame_end = sim
        for f in range(1, sim + 1):
            scn.frame_set(f)
        _apply_mod(o, cl)
        scn.frame_set(1)
        o.vertex_groups.clear()
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = thickness
    so.offset = 1.0
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 1
    sb.render_levels = 2
    return o


def rolled_edge(name, plate, r=0.0035, rivet_every=0.045, rivet_r=0.0055, inset=0.014, lift=0.0):
    """A forged plate's rolled rim and its rivets: a tube along every open edge of `plate` (the boundary loops of its
    shell, before its solidify) and a domed rivet every `rivet_every` metres, `inset` in from the rim on the plate's face.
    Returns the new object (join it with the plate's family)."""
    me = plate.data
    bm0 = bmesh.new()
    bm0.from_mesh(me)
    bm0.normal_update()
    edges = [e for e in bm0.edges if e.is_boundary]
    seen = set()
    loops = []
    for e0 in edges:
        if e0 in seen:
            continue
        seen.add(e0)
        chain = [e0.verts[0], e0.verts[1]]
        grow = True
        while grow:
            grow = False
            v = chain[-1]
            for e in v.link_edges:
                if e.is_boundary and e not in seen:
                    seen.add(e)
                    w = e.other_vert(v)
                    if w is chain[0]:
                        break
                    chain.append(w)
                    grow = True
                    break
        if len(chain) > 4:
            loops.append(chain)
    mw = plate.matrix_world
    paths = []
    rivets = []
    for chain in loops:
        pts, last = [], None
        for v in chain + [chain[0]]:                       # a point every ~1.4 cm (the rim is round, not every vertex)
            q = mw @ (v.co + v.normal * (r * 0.6 + lift))
            if last is None or (q - last).length > 0.014 or v is chain[0]:
                pts.append(q)
                last = q
        if len(pts) < 4:
            continue
        paths.append((pts, [r] * len(pts), 0.15))
        ctr = sum((v.co for v in chain), Vector()) / len(chain)
        acc = 0.0
        for i in range(1, len(chain)):
            acc += (chain[i].co - chain[i - 1].co).length
            if acc >= rivet_every:
                acc = 0.0
                v = chain[i]
                inward = (ctr - v.co)
                inward = (inward - v.normal * inward.dot(v.normal)).normalized() if inward.length > 1e-4 else Vector()
                rivets.append((mw @ (v.co + inward * inset + v.normal * (0.001 + lift)), v.normal.copy()))
    bm0.free()
    o = tube(name, paths, segs=5)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for c, nrm in rivets:
        m = bmesh.ops.create_uvsphere(bm, u_segments=6, v_segments=4, radius=rivet_r)
        for v in m["verts"]:
            q = v.co.copy()
            v.co = c + q * 1.0 + nrm * (q.dot(nrm) * -0.45)      # a low dome
    bm.to_mesh(o.data)
    bm.free()
    for p_ in o.data.polygons:
        p_.use_smooth = True
    return o


def relax_edges(name, passes=6, factor=0.6):
    """Rounds a torn garment's open edges (the faces a tear removed leave a staircase): its boundary vertices smoothed
    along the boundary only, so a hem reads as ragged cloth, not pixels."""
    o = bpy.data.objects[name]
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for _ in range(passes):
        new = {}
        for v in bm.verts:
            if not v.is_boundary:
                continue
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2:
                new[v] = v.co.lerp((nb[0].co + nb[1].co) / 2, factor)
        for v, c in new.items():
            v.co = c
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    return o


def blend_to_bone(name, bone, k_top=0.6, k_bottom=0.4):
    """Mixes a bound garment's weights toward one bone (a long robe toward the Hips: it hangs from the waist and the legs
    only push it, so it no longer splits into two trouser legs in a stride); k from its top to its hem."""
    o = bpy.data.objects[name]
    zs = [v.co.z for v in o.data.vertices]
    z0, z1 = min(zs), max(zs)
    g = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
    for v in o.data.vertices:
        t = (v.co.z - z0) / max(z1 - z0, 1e-4)
        k = k_bottom + (k_top - k_bottom) * t
        ws = {o.vertex_groups[e.group].name: e.weight for e in v.groups}
        tot = sum(ws.values()) or 1.0
        for nm, w in ws.items():
            o.vertex_groups[nm].add([v.index], w / tot * (1.0 - k), "REPLACE")
        g.add([v.index], ws.get(bone, 0.0) / tot * (1.0 - k) + k, "REPLACE")
    return o


def smooth_weights(name, factor=0.5, repeat=4):
    """Smooths a bound garment's weights (a long robe between the legs tears where left meets right otherwise)."""
    o = bpy.data.objects[name]
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=factor, repeat=repeat)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")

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


def bake(out_dir, stem, pairs, size, cage=0.012, ray=0.04, ao_samples=None):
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
        scn.cycles.samples = ao_samples if (ao_samples and pas == "ao") else samples   # fewer: a shorter bake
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
    me = _bake_metal(out_dir, stem, pairs, size, cage, ray)
    if me is not None:
        o[2::4] = me[0::4]
    im = bpy.data.images.new("BK_" + stem + "_orm", size, size, alpha=False, is_data=True)
    im.pixels.foreach_set(o)
    im.filepath_raw = os.path.join(out_dir, stem + "_orm.png")
    im.file_format = "PNG"
    im.save()


def _bake_metal(out_dir, stem, pairs, size, cage, ray):
    """The metallic mask: each source material's AAA_METAL node (aaa_mats: forged steel ~0.9, rust lower, worn edges up to
    1; iron 0.85) wired to its emission for one EMIT bake, everything else black, then unwired. None when no source
    carries metal (the ORM's blue stays 0)."""
    mats = {m for src, _ in pairs for m in bpy.data.objects[src].data.materials if m}
    if not any(m.node_tree and m.node_tree.nodes.get("AAA_METAL") for m in mats):
        return None
    scn = bpy.context.scene
    saved = []
    for m in mats:
        nt = m.node_tree
        b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b is None:
            continue
        saved.append((m, b, tuple(b.inputs["Emission Color"].default_value), b.inputs["Emission Strength"].default_value))
        node = nt.nodes.get("AAA_METAL")
        b.inputs["Emission Strength"].default_value = 1.0
        if node is not None:
            nt.links.new(node.outputs[0], b.inputs["Emission Color"])
        else:
            b.inputs["Emission Color"].default_value = (0, 0, 0, 1)
    im = bpy.data.images.get("BK_" + stem + "_metal")
    if im:
        bpy.data.images.remove(im)
    im = bpy.data.images.new("BK_" + stem + "_metal", size, size, alpha=False, is_data=True)
    mat = _bake_target("BKM_" + stem + "_metal", im)
    scn.cycles.samples = 1
    for i, (src, tgt) in enumerate(pairs):
        go = bpy.data.objects[tgt]
        go.data.materials.clear()
        go.data.materials.append(mat)
        for x in bpy.context.selected_objects:
            x.select_set(False)
        bpy.data.objects[src].select_set(True)
        go.select_set(True)
        bpy.context.view_layer.objects.active = go
        bpy.ops.object.bake(type="EMIT", use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=ray, margin=8,
                            use_clear=(i == 0))
    path = os.path.join(out_dir, "%s_metal.png" % stem)
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    for m, b, col, st in saved:
        for lk in list(b.inputs["Emission Color"].links):
            m.node_tree.links.remove(lk)
        b.inputs["Emission Color"].default_value = col
        b.inputs["Emission Strength"].default_value = st
    return _px(path)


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


def export(path, parts, names=None):
    """The armature + G_<parts>, skinned, textures embedded (the armature is UmbralHumanoid: aaa_import's retarget).
    `names` (part -> object name) for parts already renamed to the node name the game looks up."""
    arm = bpy.data.objects["UmbralHumanoid"]
    for b in arm.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0, 0, 0)
        b.location = (0, 0, 0)
    objs = [arm] + [bpy.data.objects[(names or {}).get(p, "G_" + p)] for p in parts]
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


def pose(spec):
    """Poses UmbralHumanoid for a review render: the first frame of a library clip (art/blender/aaa_anim.blend) and fists
    closed by `curl` radians per finger joint ({"Left": r, "Right": r}). The skinned game meshes follow."""
    from mathutils import Matrix
    arm = bpy.data.objects["UmbralHumanoid"]
    if spec.get("action"):
        lib = os.path.join(ROOT, "art", "blender", "aaa_anim.blend")
        with bpy.data.libraries.load(lib) as (src, dst):
            dst.actions = [spec["action"]]
        act = dst.actions[0]
        f0 = act.frame_range[0]
        fcs = list(getattr(act, "fcurves", []) or [])
        if not fcs:                                    # layered actions (Blender 4.4+): the slot's channelbag
            for layer in act.layers:
                for strip in layer.strips:
                    cb = strip.channelbag(act.slots[0])
                    if cb:
                        fcs += list(cb.fcurves)
        for pb in arm.pose.bones:                      # the library keys quaternions (the export left Euler mode set)
            pb.rotation_mode = "QUATERNION"
        for fc in fcs:                                 # written straight into the pose (a background frame_set does not)
            try:
                prop = arm.path_resolve(fc.data_path, False)
                owner, attr = fc.data_path.rsplit(".", 1)
                tgt = arm.path_resolve(owner)
                vals = getattr(tgt, attr)
                if hasattr(vals, "__len__"):
                    vals[fc.array_index] = fc.evaluate(f0)
                    setattr(tgt, attr, vals)
                else:
                    setattr(tgt, attr, fc.evaluate(f0))
            except (ValueError, AttributeError):
                pass
    for side, r in spec.get("curl", {}).items():
        for f in ("Index", "Middle", "Ring", "Little"):
            for seg in ("Proximal", "Intermediate", "Distal"):
                pb = arm.pose.bones.get(side + f + seg)
                if pb:
                    from mathutils import Quaternion
                    if pb.rotation_mode != "QUATERNION":
                        pb.rotation_mode = "QUATERNION"
                    pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion((1, 0, 0), r)
    bpy.context.view_layer.update()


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
