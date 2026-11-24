"""The Hollow One (the Shade, core/enemy/shade.gd), authored in Blender as an AAA creature (Luke, 24 Nov: "improve shade
model to something way better"). Headless stages, one per process, each opening and saving art/blender/aaa_shade.blend:

    tools/blender/run_guarded.sh blender -b --python tools/blender/shade_aaa.py -- --stage forms
    ... --stage cloth | game | bake_head | bake_limbs | bake_cloth | anim | export | review

  forms       the rig (UmbralHumanoid names, no legs; four-jointed fingers; the hood tail and mantle chains come with the
              cloth), arms, mask, jaw, teeth, crown, eyes, hood, hood tail, halo shards: low game meshes with weights and
              their carved highs (shade_forms.py)
  cloth       the robe, the mantle and the stole draped by Blender's cloth sim on a proxy body, torn; their Cloth_ chains
              and weights; the highs
  game        UVs packed per texture set, LOD1/LOD2 (decimated copies), UV2 (hem/tear parameter) on the cloth
  bake_*      CPU Cycles bakes high -> low at 2K: normal, albedo, roughness, AO, emission; ORM packed
  anim        the clips keyed on the rig (shade_clips.py) with velocity/acceleration readouts
  export      art/models/aaa/shade.glb (LOD0-2, rig, clips, halo) + its textures in art/models/aaa/shade/
  review      night turntable and close-ups (Cycles CPU) in shots/aaa/shade/

Memory rule: run each stage under tools/blender/run_guarded.sh; Cycles on the CPU; bakes at 2K.
"""
import importlib
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import shade_forms as F  # noqa: E402

BLEND = os.path.join(ROOT, "art", "blender", "aaa_shade.blend")
TEX = os.path.join(ROOT, "art", "models", "aaa", "shade")
OUT = os.path.join(ROOT, "art", "models", "aaa", "shade.glb")
SHOTS = os.path.join(ROOT, "shots", "aaa", "shade")


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"stage": "forms"}
    for i, x in enumerate(a):
        if x.startswith("--") and i + 1 < len(a):
            o[x[2:]] = a[i + 1]
    return o


def coll(name):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c


# ---------------------------------------------------------------------------------------------------------------- rig


EXTRA_FINGER = ("Tip",)


def bone_list():
    """(bone, parent) in order: the UmbralHumanoid profile without the legs, then the claw bones (Tip) of every
    finger. Cloth chains are added by the cloth stage."""
    from aaa import skeleton
    out = []
    for b, p in skeleton.PROFILE:
        if "Leg" in b or "Foot" in b or "Toes" in b:
            continue
        out.append((b, p))
    for s in ("Left", "Right"):
        for f in F.FINGERS:
            out.append((s + f + "Tip", s + f + "Distal"))
        out.append((s + "ThumbTip", s + "ThumbDistal"))
    return out


def build_rig():
    J = F.joints()
    old = bpy.data.objects.get("UmbralHumanoid")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    data = bpy.data.armatures.new("UmbralHumanoid")
    arm = bpy.data.objects.new("UmbralHumanoid", data)
    coll("SH_Rig").objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    for x in bpy.context.selected_objects:
        x.select_set(False)
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = data.edit_bones
    for b, p in bone_list():
        e = eb.new(b)
        e.head, e.tail = J[b]
        if p:
            e.parent = eb[p]
            e.use_connect = (e.head - eb[p].tail).length < 1e-4
        e.use_deform = b not in ("Root", "LeftEye", "RightEye")
    # rolls: every bone's local Z toward the creature's front (-Y) where it can, so the clips' axes read the same
    for e in eb:
        d = (e.tail - e.head).normalized()
        e.align_roll(Vector((0, -1, 0)) if abs(d.y) < 0.9 else Vector((0, 0, 1)))
    bpy.ops.object.mode_set(mode="OBJECT")
    arm["umbral_skeleton"] = "UmbralHumanoid/1 (shade: no legs, Tip claw bones, Cloth_ chains)"
    arm.show_in_front = True
    return arm


def bind(o, arm):
    o.parent = arm
    for m in list(o.modifiers):
        if m.type == "ARMATURE":
            o.modifiers.remove(m)
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm


def rigid(o, bone):
    o.vertex_groups.clear()
    g = o.vertex_groups.new(name=bone)
    g.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")


def hood_weights(o, J):
    """The cowl rides the head; its lower edge (the open fall to the shoulders) blends to the neck."""
    P, _ = F.co_nrm(o)
    z = P[:, 2]
    kh = F.smoothstep(4.95, 5.2, z)
    F.groups(o, {"Head": kh, "Neck": 1 - kh})


# --------------------------------------------------------------------------------------------------------- preview mat


def pmat(name, col, rough=0.6, emit=None, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit[0], 1)
        b.inputs["Emission Strength"].default_value = emit[1]
    return m


def setmat(o, m):
    o.data.materials.clear()
    o.data.materials.append(m)


# -------------------------------------------------------------------------------------------------------------- forms


def stage_forms():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    scn.render.fps = 30
    arm = build_rig()
    J = F.joints()
    low = coll("SH_Low")
    high = coll("SH_High")
    for s in ("Left", "Right"):
        a = F.build_arm(J, s, low)
        bind(a, arm)
        h = F.high_from(a, "HI_Arm" + s[0], 2, high)
        F.carve_arm(h, J, s)
    m = F.mask_low(low)
    h = F.high_from(m, "HI_Mask", 3, high)
    F.carve_mask(h)
    rigid(m, "Head")
    bind(m, arm)
    j = F.jaw_low(low)
    rigid(j, "Jaw")
    bind(j, arm)
    h = F.high_from(j, "HI_Jaw", 3, high)
    F.carve_bone(h, 2.0)
    for jaw in (False, True):
        t = F.teeth(low, jaw)
        rigid(t, "Jaw" if jaw else "Head")
        bind(t, arm)
        h = F.high_from(t, "HI_" + t.name[3:], 2, high)
        F.carve_bone(h, 3.0 + jaw, 0.6)
    ci = F.crown_band_low(low)
    h = F.high_from(ci, "HI_CrownIron", 2, high)
    F.carve_iron(h)
    rigid(ci, "Head")
    bind(ci, arm)
    cr = F.crown_rivets(low)
    rigid(cr, "Head")
    bind(cr, arm)
    F.high_from(cr, "HI_CrownRivets", 1, high)
    cb = F.crown_tines_low(low)
    h = F.high_from(cb, "HI_CrownBone", 3, high)
    F.carve_tines(h)
    rigid(cb, "Head")
    bind(cb, arm)
    e = F.eyes(J, low)
    for s, nm in (("Left", "LeftEye"), ("Right", "RightEye")):
        pass
    P, _ = F.co_nrm(e)
    F.groups(e, {"LeftEye": (P[:, 0] > 0).astype(float), "RightEye": (P[:, 0] <= 0).astype(float)})
    bind(e, arm)
    hd = F.hood_low(low)
    hood_weights(hd, J)
    bind(hd, arm)
    h = F.high_from(hd, "HI_Hood", 2, high)
    F.carve_cloth(h, 41.0, 0.6)
    lp, lpath = F.liripipe_low(low)
    bind(lp, arm)
    halo, sh = F.shards(low)
    for o in sh:
        F.high_from(o, "HI_" + o.name[3:], 0, high).parent = None
    preview_materials()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


def preview_materials():
    bone = pmat("PV_Bone", (0.62, 0.55, 0.45), 0.55)
    iron = pmat("PV_Iron", (0.04, 0.035, 0.035), 0.45, metal=0.9)
    skin = pmat("PV_Skin", (0.2, 0.16, 0.18), 0.6)
    cloth = pmat("PV_Cloth", (0.05, 0.02, 0.05), 0.9)
    eye = pmat("PV_Eye", (0.1, 0.1, 0.1), 0.5, emit=((0.55, 0.85, 1.0), 25.0))
    glass = pmat("PV_Glass", (0.01, 0.008, 0.015), 0.15, emit=((0.5, 0.2, 1.0), 0.6))
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        n = o.name
        if "Arm" in n:
            setmat(o, skin)
        elif "Mask" in n or "Jaw" in n or "Teeth" in n or "CrownBone" in n:
            setmat(o, bone)
        elif "Iron" in n or "Rivets" in n:
            setmat(o, iron)
        elif "Eyes" in n:
            setmat(o, eye)
        elif "Shard" in n:
            setmat(o, glass if o.get("glass", True) else bone)
        else:
            setmat(o, cloth)


# ------------------------------------------------------------------------------------------------------------- render


def look(night=True, sky=(0.008, 0.011, 0.022)):
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 40
    scn.cycles.use_denoising = True
    scn.view_settings.view_transform = "AgX"
    w = scn.world or bpy.data.worlds.new("World")
    scn.world = w
    w.use_nodes = True
    bg = next(nd for nd in w.node_tree.nodes if nd.type == "BACKGROUND")
    bg.inputs[0].default_value = (*sky, 1)
    bg.inputs[1].default_value = 1.0
    for nm, rot, col, en in (("RV_Moon", (0.85, 0.1, -0.7), (0.55, 0.65, 1.0), 1.1),
                             ("RV_Rim", (1.25, 0.0, 2.6), (1.0, 0.5, 0.22), 2.2),
                             ("RV_Fill", (1.0, 0.0, 0.9), (0.4, 0.3, 0.9), 0.25)):
        L = bpy.data.objects.get(nm)
        if not L:
            L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
            scn.collection.objects.link(L)
        L.rotation_euler = rot
        L.data.color = col
        L.data.energy = en


def shoot(path, target, direction, dist, res=(640, 800), lens=50, hide=()):
    scn = bpy.context.scene
    cam = bpy.data.objects.get("RV_Cam") or bpy.data.objects.new("RV_Cam", bpy.data.cameras.new("RV_Cam"))
    if cam.name not in scn.collection.objects:
        scn.collection.objects.link(cam)
    scn.camera = cam
    cam.data.lens = lens
    cam.data.clip_start = 0.05
    scn.render.resolution_x, scn.render.resolution_y = res
    d = Vector(direction).normalized()
    cam.location = Vector(target) + d * dist
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scn.render.filepath = path
    bpy.ops.render.render(write_still=True)


def stage_preview(which="low"):
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    look()
    show = "SH_Low" if which == "low" else "SH_High"
    for c in bpy.data.collections:
        hide = c.name in ("SH_Low", "SH_High", "SH_Proxy") and c.name != show
        c.hide_render = hide
    os.makedirs(SHOTS, exist_ok=True)
    tag = which
    shoot(os.path.join(SHOTS, "pv_%s_front.png" % tag), (0, -0.3, 4.3), (0.25, -1, 0.12), 9.5)
    shoot(os.path.join(SHOTS, "pv_%s_side.png" % tag), (0, -0.3, 4.3), (1, -0.15, 0.1), 9.5)
    shoot(os.path.join(SHOTS, "pv_%s_head.png" % tag), (0, -0.6, 5.4), (0.35, -1, 0.15), 2.6, res=(800, 800))
    shoot(os.path.join(SHOTS, "pv_%s_hand.png" % tag), tuple(F.joints()["LeftHand"][1]), (0.6, -1, 0.3), 1.6, res=(800, 800))


def main():
    o = _args()
    st = o["stage"]
    if st == "forms":
        stage_forms()
    elif st == "preview":
        stage_preview(o.get("which", "low"))
    else:
        for name in ("shade_stages", "shade_bake", "shade_ship"):
            mod = importlib.import_module(name)
            if hasattr(mod, "stage_" + st):
                getattr(mod, "stage_" + st)(o)
                break
        else:
            raise SystemExit("no stage " + st)
    print("SHADE_AAA %s done" % st)


if __name__ == "__main__":
    main()
