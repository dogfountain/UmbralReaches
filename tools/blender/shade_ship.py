"""The Hollow One's clips, export and render review (stages of tools/blender/shade_aaa.py):

  anim      the clips of shade_clips.py keyed every frame on the rig, one NLA track each; a speed/acceleration readout per
            clip (hands, claws, head, jaw) with any spike frame and the loops' seam
  export    art/models/aaa/shade.glb: the rig (UmbralHumanoid names, Tip claws, Cloth_ chains), LOD0-2 meshes with named
            placeholder materials (core/enemy/shade.gd puts the baked sets on them), the halo and its shards, the clips
  review    night renders (Cycles CPU) with the baked textures: a six-angle turntable, close-ups of the mask and crown, a
            hand, the back; the reach and unmake poses; per-clip contact sheets. shots/aaa/shade/
"""
import math
import os

import bpy
import numpy as np
from mathutils import Vector

import shade_aaa as A
import shade_clips as C
import shade_forms as F
from shade_bake import GLOWS, SET_MAT, SETS, _px

# -------------------------------------------------------------------------------------------------------------- anim


def stage_anim(o):
    bpy.ops.wm.open_mainfile(filepath=A.BLEND)
    bpy.context.scene.render.fps = C.FPS
    arm = bpy.data.objects["UmbralHumanoid"]
    if arm.animation_data:
        for tr in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(tr)
        arm.animation_data.action = None
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    rig = C.Rig(arm)
    report = []
    reads = [C.readout(rig, clip) for clip in C.CLIPS]       # before any track exists (a track would drive the pose)
    for clip, (rep, spikes, seam) in zip(C.CLIPS, reads):
        C.key_clip(rig, clip)
        line = "%-7s %4.1fs %s spikes:%s seam:%s | " % (clip.name, clip.seconds, "loop" if clip.loop else "once",
                                                       spikes or "none", "%.4f" % seam if seam is not None else "-")
        line += " ".join("%s v%.1f a%.0f" % (k.replace("Left", "L").replace("Right", "R"), v[0], v[1]) for k, v in rep.items())
        report.append(line)
        print("SHADE_CLIP " + line)
    for b in arm.pose.bones:
        b.rotation_quaternion = (1, 0, 0, 0)
        b.location = (0, 0, 0)
    bpy.data.scenes[0]["shade_clips"] = "\n".join(report)
    bpy.ops.wm.save_as_mainfile(filepath=A.BLEND)

# ------------------------------------------------------------------------------------------------------------ export


def _placeholder(name, col):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1)
    return m


def _set_of(nm):
    base = nm[3:].split("_LOD")[0]
    for st, parts in SETS.items():
        if base in parts:
            return st
    return None


def stage_export(o):
    bpy.ops.wm.open_mainfile(filepath=A.BLEND)
    arm = bpy.data.objects["UmbralHumanoid"]
    mats = {st: _placeholder(SET_MAT[st], c) for st, c in (("head", (0.6, 0.52, 0.4)), ("limb", (0.2, 0.15, 0.18)),
                                                           ("cloth", (0.03, 0.015, 0.04)))}
    mats["Eyes"] = _placeholder(GLOWS["Eyes"], (0.6, 0.9, 1.0))
    mats["Void"] = _placeholder(GLOWS["Void"], (0.0, 0.0, 0.0))
    objs = [arm]
    for ob in A.coll("SH_Low").objects:
        if ob.type == "EMPTY":
            objs.append(ob)
            continue
        if ob.type != "MESH":
            continue
        st = _set_of(ob.name)
        key = ob.name[3:].split("_LOD")[0]
        m = mats.get(st) or mats.get(key)
        if m is None:
            continue
        ob.data.materials.clear()
        ob.data.materials.append(m)
        objs.append(ob)
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"
        b.rotation_quaternion = (1, 0, 0, 0)
        b.location = (0, 0, 0)
    if arm.animation_data:
        arm.animation_data.action = None
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for ob in objs:
        ob.hide_set(False)
        ob.hide_viewport = False
        ob.select_set(True)
    bpy.context.view_layer.objects.active = arm
    os.makedirs(os.path.dirname(A.OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=A.OUT, export_format="GLB", use_selection=True, export_yup=True, export_skins=True,
                              export_def_bones=False, export_morph=False, export_apply=False, export_tangents=True,
                              export_texcoords=True, export_normals=True, export_materials="EXPORT",
                              export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
                              export_frame_step=1, export_optimize_animation_size=False, export_reset_pose_bones=True,
                              export_extras=False, export_attributes=False)
    print("SHADE exported %s %d KB, %d objects" % (A.OUT, os.path.getsize(A.OUT) // 1024, len(objs)))
    bpy.ops.wm.save_as_mainfile(filepath=A.BLEND)

# ------------------------------------------------------------------------------------------------------------ review


def _tex(path, data):
    im = bpy.data.images.load(path, check_existing=True)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


def _review_mat(st):
    """The baked set as a Principled material (cloth: alpha from the albedo, both sides; its smoke hem is the game's)."""
    m = bpy.data.materials.get("RV_" + st) or bpy.data.materials.new("RV_" + st)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    p = lambda k: os.path.join(A.TEX, "shade_%s_%s.png" % (st, k))  # noqa: E731
    alb = nt.nodes.new("ShaderNodeTexImage")
    alb.image = _tex(p("albedo"), False)
    nt.links.new(alb.outputs["Color"], b.inputs["Base Color"])
    if st == "cloth":
        nt.links.new(alb.outputs["Alpha"], b.inputs["Alpha"])
    nrm = nt.nodes.new("ShaderNodeTexImage")
    nrm.image = _tex(p("normal"), True)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    orm = nt.nodes.new("ShaderNodeTexImage")
    orm.image = _tex(p("orm"), True)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(orm.outputs["Color"], sep.inputs[0])
    nt.links.new(sep.outputs[1], b.inputs["Roughness"])
    nt.links.new(sep.outputs[2], b.inputs["Metallic"])
    if st != "cloth":
        em = nt.nodes.new("ShaderNodeTexImage")
        em.image = _tex(p("emit"), False)
        nt.links.new(em.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 4.0
        mul = nt.nodes.new("ShaderNodeMix")
        mul.data_type = "RGBA"
        mul.blend_type = "MULTIPLY"
        mul.inputs["Factor"].default_value = 1.0
        nt.links.new(em.outputs["Color"], mul.inputs["A"])
        mul.inputs["B"].default_value = (0.62, 0.3, 1.0, 1)
        nt.links.new(mul.outputs["Result"], b.inputs["Emission Color"])
    return m


def _eye_mat():
    m = bpy.data.materials.get("RV_eye") or bpy.data.materials.new("RV_eye")
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = (0.62, 0.9, 1.0, 1)
    em.inputs[1].default_value = 30.0
    nt.links.new(em.outputs[0], out.inputs[0])
    return m


def _void_mat():
    m = bpy.data.materials.get("RV_void") or bpy.data.materials.new("RV_void")
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = (0, 0, 0, 1)
    nt.links.new(em.outputs[0], out.inputs[0])
    return m


def _review_scene(lod=0):
    mats = {st: _review_mat(st) for st in SETS}
    for ob in bpy.data.objects:
        if ob.type != "MESH":
            continue
        ob.hide_render = True
        if not ob.name.startswith("SH_"):
            continue
        is_lod = "_LOD" in ob.name
        want = ob.name.endswith("_LOD%d" % lod) if lod else not is_lod
        if not want and not any(k in ob.name for k in ("Shard_", "Eyes", "Void", "CrownRivets", "TeethUp", "TeethLow")):
            continue
        if is_lod and lod == 0:
            continue
        st = _set_of(ob.name)
        key = ob.name[3:].split("_LOD")[0]
        m = mats.get(st) if st else (_eye_mat() if key == "Eyes" else _void_mat())
        ob.data.materials.clear()
        ob.data.materials.append(m)
        ob.hide_render = False
    for c in bpy.data.collections:
        c.hide_render = c.name in ("SH_High", "SH_Proxy")
    A.look()
    scn = bpy.context.scene
    scn.cycles.samples = 64
    # the halo's light inside the shards, the eyes' cold light (as in game)
    for nm, loc, col, en, rad in (("RV_HaloLight", F.HALO_C, (0.62, 0.3, 1.0), 60.0, 0.3),
                                  ("RV_EyeLight", Vector((0, -1.4, 5.1)), (0.62, 0.9, 1.0), 9.0, 0.05)):
        L = bpy.data.objects.get(nm)
        if not L:
            L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "POINT"))
            scn.collection.objects.link(L)
        L.location = loc
        L.data.color = col
        L.data.energy = en
        L.data.shadow_soft_size = rad


def _pose(clip_name, t):
    arm = bpy.data.objects["UmbralHumanoid"]
    rig = C.Rig(arm)
    clip = next(c for c in C.CLIPS if c.name == clip_name)
    rig.apply(clip.fn(t))
    bpy.context.view_layer.update()


def _stitch(paths, out):
    ims = [_px(bpy.data.images.load(p, check_existing=False)) for p in paths]
    strip = np.concatenate(ims, axis=1)
    im = bpy.data.images.new("RV_strip", strip.shape[1], strip.shape[0], alpha=False)
    im.pixels.foreach_set(strip.ravel())
    im.filepath_raw = out
    im.file_format = "PNG"
    im.save()
    for p in paths:
        os.remove(p)


def stage_review(o):
    bpy.ops.wm.open_mainfile(filepath=A.BLEND)
    arm = bpy.data.objects["UmbralHumanoid"]
    if arm.animation_data:          # the poses are set directly: the clips' tracks must not drive the bones
        arm.animation_data.action = None
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
    lod = int(o.get("lod", "0"))
    SH = o.get("shots", A.SHOTS)                    # --shots <dir>: renders for review outside the repo
    _review_scene(lod)
    os.makedirs(SH, exist_ok=True)
    which = o.get("which", "all")
    ctr = Vector((0, 0.1, 3.4))
    _pose("idle", 0.0)
    if which in ("all", "turntable"):
        tiles = []
        for i in range(6):
            a = math.radians(-20 + 60 * i)
            d = (math.sin(a), -math.cos(a), 0.12)
            p = os.path.join(SH, "_tt%d.png" % i)
            A.shoot(p, ctr, d, 12.5, res=(420, 640), lens=50)
            tiles.append(p)
        _stitch(tiles, os.path.join(SH, "turntable_night%s.png" % ("" if lod == 0 else "_lod%d" % lod)))
    if which in ("all", "close"):
        pb = arm.pose.bones
        head = arm.matrix_world @ pb["Head"].head
        # the mask from below and in front, as the wanderer sees it (the Shade hovers 3.4 m over her)
        A.shoot(os.path.join(SH, "close_mask.png"), head + Vector((0, -0.35, 0.1)), (0.25, -1, -0.35), 2.4, res=(1024, 1024))
        A.shoot(os.path.join(SH, "close_crown.png"), head + Vector((0, -0.2, 0.55)), (0.45, -1, 0.35), 2.8, res=(1024, 1024))
        hand = arm.matrix_world @ pb["LeftHand"].tail
        # a soft moonlit fill from the camera's side (the close-up only): the hand's knuckles, tendons and nails read
        fill = bpy.data.objects.new("RV_HandFill", bpy.data.lights.new("RV_HandFill", "POINT"))
        bpy.context.scene.collection.objects.link(fill)
        fill.location = hand + Vector((0.8, -1.0, 0.4)).normalized() * 1.4
        fill.data.energy = 14.0
        fill.data.color = (0.7, 0.78, 1.0)
        fill.data.shadow_soft_size = 0.4
        A.shoot(os.path.join(SH, "close_hand.png"), hand + Vector((0, -0.1, -0.25)), (0.8, -1, 0.1), 1.8, res=(1024, 1024))
        A.shoot(os.path.join(SH, "close_back.png"), (0, 0.4, 3.0), (0.3, 1, 0.15), 6.5, res=(1024, 1024))
    if which in ("all", "poses"):
        tiles = []
        for clip, t in (("reach", 0.5), ("take", 0.5), ("recoil", 0.25), ("unmake", 0.9), ("emerge", 0.1), ("chase", 0.5)):
            _pose(clip, t)
            p = os.path.join(SH, "_pose_%s.png" % clip)
            A.shoot(p, ctr + Vector((0, -0.4, 0.5)), (0.75, -1, 0.15), 12.0, res=(420, 640))
            tiles.append(p)
        _stitch(tiles, os.path.join(SH, "poses.png"))
    if which in ("clips",):
        for clip in C.CLIPS:
            tiles = []
            for k in range(6):
                t = clip.seconds * k / 6.0
                _pose(clip.name, t)
                p = os.path.join(SH, "_c%d.png" % k)
                bpy.context.scene.cycles.samples = 16
                A.shoot(p, ctr + Vector((0, -0.4, 0.5)), (1, -0.6, 0.1), 12.0, res=(300, 460))
                tiles.append(p)
            _stitch(tiles, os.path.join(SH, "clip_%s.png" % clip.name))
