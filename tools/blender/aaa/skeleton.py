"""UmbralHumanoid: the one skeleton every humanoid of the cast is skinned to and every shared clip is keyed on
(docs/characters/aaa_pipeline.md). Bone names are Godot's SkeletonProfileHumanoid names, so the import's BoneMap
retargets one animation library onto any proportions.

    from aaa import skeleton
    arm = skeleton.build(name="UmbralHumanoid", height=1.8)      # an armature object in the scene, A-pose rest

Run alone it writes art/blender/umbral_humanoid.blend (the reference rig):
    blender -b --python tools/blender/aaa/skeleton.py

Conventions: metres, +Z up, the character faces -Y, feet on the origin, Root at the origin; rest = A-pose (upper arms
45 deg down, palms down), legs straight. Joint positions are proportions of `height` (a 1.8 m adult); characters
reshape the rig with `proportions` (see PROP_DEFAULTS) before skinning, never by renaming or reparenting bones.
Extra bones go after the profile's: "Cloth_<name>_<n>", "Prop_<socket>", tails, horns.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))

# Godot SkeletonProfileHumanoid, in its order (parents before children)
PROFILE = [
    ("Root", None), ("Hips", "Root"), ("Spine", "Hips"), ("Chest", "Spine"), ("UpperChest", "Chest"),
    ("Neck", "UpperChest"), ("Head", "Neck"), ("LeftEye", "Head"), ("RightEye", "Head"), ("Jaw", "Head"),
]
for _s in ("Left", "Right"):
    PROFILE += [(_s + "Shoulder", "UpperChest"), (_s + "UpperArm", _s + "Shoulder"), (_s + "LowerArm", _s + "UpperArm"),
                (_s + "Hand", _s + "LowerArm"),
                (_s + "ThumbMetacarpal", _s + "Hand"), (_s + "ThumbProximal", _s + "ThumbMetacarpal"),
                (_s + "ThumbDistal", _s + "ThumbProximal")]
    for _f in ("Index", "Middle", "Ring", "Little"):
        PROFILE += [(_s + _f + "Proximal", _s + "Hand"), (_s + _f + "Intermediate", _s + _f + "Proximal"),
                    (_s + _f + "Distal", _s + _f + "Intermediate")]
for _s in ("Left", "Right"):
    PROFILE += [(_s + "UpperLeg", "Hips"), (_s + "LowerLeg", _s + "UpperLeg"), (_s + "Foot", _s + "LowerLeg"),
                (_s + "Toes", _s + "Foot")]

# proportions a character may change (multipliers on the 1.8 m adult; hunch is a forward curl of the spine in radians)
PROP_DEFAULTS = {"height": 1.8, "shoulder_w": 1.0, "hip_w": 1.0, "arm_len": 1.0, "leg_len": 1.0, "torso_len": 1.0,
                 "head": 1.0, "hand": 1.0, "hunch": 0.0}


def _joints(p):
    """Head/tail positions (metres, +Z up, facing -Y) for every bone, from proportions `p`."""
    h = p["height"] / 1.8
    tl, ll, al = p["torso_len"], p["leg_len"], p["arm_len"]
    hip_z = 0.95 * h * ll
    J = {}
    J["Root"] = (Vector((0, 0, 0)), Vector((0, 0.15 * h, 0)))
    J["Hips"] = (Vector((0, 0, hip_z)), Vector((0, 0, hip_z + 0.10 * h * tl)))
    # the spine: Spine, Chest, UpperChest, Neck, Head, curled forward (-Y) by `hunch` spread over the chain
    segs = [("Spine", 0.13), ("Chest", 0.13), ("UpperChest", 0.12), ("Neck", 0.09), ("Head", 0.22)]
    at = J["Hips"][1].copy()
    curl = 0.0
    for name, ln in segs:
        k = ln * h * (tl if name not in ("Neck", "Head") else 1.0) * (p["head"] if name == "Head" else 1.0)
        curl += p["hunch"] / 4.0 if name != "Head" else -p["hunch"] / 3.0
        d = Vector((0, -math.sin(curl), math.cos(curl)))
        J[name] = (at.copy(), at + d * k)
        at = at + d * k
    hd0, hd1 = J["Head"]
    up = (hd1 - hd0).normalized()
    eye = hd0 + up * 0.42 * (hd1 - hd0).length
    for s, x in (("Left", 1), ("Right", -1)):
        e = eye + Vector((0.032 * x * h * p["head"], -0.085 * h * p["head"], 0))
        J[s + "Eye"] = (e, e + Vector((0, -0.03 * h, 0)))
    J["Jaw"] = (hd0 + up * 0.12 * (hd1 - hd0).length + Vector((0, -0.01 * h, 0)),
                hd0 + up * 0.05 * (hd1 - hd0).length + Vector((0, -0.09 * h * p["head"], 0)))
    uc0, uc1 = J["UpperChest"]
    sh_w, hp_w = p["shoulder_w"], p["hip_w"]
    a45 = math.radians(45.0)
    for s, x in (("Left", 1), ("Right", -1)):
        c0 = uc1 + Vector((0.02 * x * h, 0, -0.02 * h))
        c1 = uc1 + Vector((0.17 * x * h * sh_w, 0.01 * h, -0.03 * h))
        J[s + "Shoulder"] = (c0, c1)
        down = Vector((x * math.cos(a45), 0, -math.sin(a45)))          # the A-pose: 45 deg below the shoulder line
        ua = c1 + down * 0.29 * h * al
        la = ua + down * 0.26 * h * al
        hd = la + down * 0.09 * h * p["hand"]
        J[s + "UpperArm"] = (c1, ua)
        J[s + "LowerArm"] = (ua, la)
        J[s + "Hand"] = (la, hd)
        # fingers fan from the hand's end, palms down: thumb forward (-Y) and in
        fw = Vector((0, -1, 0))
        for i, f in enumerate(("Index", "Middle", "Ring", "Little")):
            base = la + down * 0.085 * h * p["hand"] + fw * (0.018 - i * 0.012) * h * p["hand"]
            lens = [0.042, 0.026, 0.022] if f != "Little" else [0.032, 0.020, 0.018]
            pt = base
            for seg, ln in zip(("Proximal", "Intermediate", "Distal"), lens):
                nx = pt + down * ln * h * p["hand"]
                J[s + f + seg] = (pt, nx)
                pt = nx
        tb = la + down * 0.02 * h + fw * 0.025 * h * p["hand"]
        pt = tb
        for seg, ln in zip(("Metacarpal", "Proximal", "Distal"), (0.04, 0.032, 0.026)):
            nx = pt + (down * 0.5 + fw).normalized() * ln * h * p["hand"]
            J[s + "Thumb" + seg] = (pt, nx)
            pt = nx
        hip = Vector((0.095 * x * h * hp_w, 0, hip_z - 0.04 * h))
        knee = Vector((0.10 * x * h * hp_w, -0.01 * h, 0.50 * h * ll))
        ankle = Vector((0.10 * x * h * hp_w, 0.02 * h, 0.08 * h))
        ball = Vector((0.10 * x * h * hp_w, -0.12 * h, 0.02 * h))
        toe = Vector((0.10 * x * h * hp_w, -0.20 * h, 0.02 * h))
        J[s + "UpperLeg"] = (hip, knee)
        J[s + "LowerLeg"] = (knee, ankle)
        J[s + "Foot"] = (ankle, ball)
        J[s + "Toes"] = (ball, toe)
    return J


def build(name="UmbralHumanoid", proportions=None, collection=None):
    """An armature object with every profile bone, at the rest A-pose. Returns the object (in edit-free object mode)."""
    p = dict(PROP_DEFAULTS)
    p.update(proportions or {})
    J = _joints(p)
    data = bpy.data.armatures.new(name)
    data.display_type = "OCTAHEDRAL"
    obj = bpy.data.objects.new(name, data)
    (collection or bpy.context.scene.collection).objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = data.edit_bones
    for bone, parent in PROFILE:
        b = eb.new(bone)
        b.head, b.tail = J[bone]
        b.roll = 0.0
        if parent:
            b.parent = eb[parent]
            # connect a bone to its parent where the joint is shared (a clean chain for IK and the springs)
            b.use_connect = (b.head - eb[parent].tail).length < 1e-4
        b.use_deform = bone not in ("Root", "LeftEye", "RightEye")
    # rolls: the limbs' local X points the same way on both sides' mirrored chains (clean mirrored keys)
    bpy.ops.armature.select_all(action="SELECT")
    bpy.ops.armature.calculate_roll(type="GLOBAL_POS_Z")
    bpy.ops.object.mode_set(mode="OBJECT")
    obj["umbral_skeleton"] = "UmbralHumanoid/1"
    obj["umbral_proportions"] = str(p)
    return obj


def add_bone(obj, name, parent, head, tail, deform=True):
    """An extra bone after the profile's ("Prop_<socket>" for a carried prop, "Cloth_<name>_<n>"), parented to a profile
    bone and not connected; the shared library never keys it, so it rides its parent (a prop's mesh is weighted to it).
    Add it AFTER the body is weighted, or the heat weights give it flesh. Returns the bone's name."""
    prev = bpy.context.view_layer.objects.active
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = obj.data.edit_bones
    b = eb.get(name) or eb.new(name)
    b.head, b.tail = Vector(head), Vector(tail)
    b.roll = 0.0
    b.parent = eb[parent]
    b.use_connect = False
    b.use_deform = deform
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.objects.active = prev
    return name


def check(obj):
    """Every profile bone present with its profile parent; prints and returns the problems."""
    bad = []
    bones = obj.data.bones
    for bone, parent in PROFILE:
        if bone not in bones:
            bad.append("missing " + bone)
        elif parent and (bones[bone].parent is None or bones[bone].parent.name != parent):
            bad.append("%s parent %s, want %s" % (bone, bones[bone].parent.name if bones[bone].parent else None, parent))
    for m in bad:
        print("UMBRAL_SKELETON " + m)
    return bad


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    arm = build()
    problems = check(arm)
    out = os.path.join(ROOT, "art", "blender", "umbral_humanoid.blend")
    bpy.ops.wm.save_as_mainfile(filepath=out)
    print("UMBRAL_SKELETON %d bones, %d problems -> %s" % (len(arm.data.bones), len(problems), out))
    sys.exit(1 if problems else 0)
