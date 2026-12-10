"""Motion-captured clips for the folk (villagers, wayfarers, later the foes), retargeted onto UmbralHumanoid.

Source: Quaternius' Universal Animation Library, the free "Standard" set (CC0 1.0), from the author's own page
(https://quaternius.itch.io/universal-animation-library -> "Universal Animation Library[Standard].zip", its
Unreal-Godot/UAL1_Standard.glb). The file is not committed (as the CC0 photo sets are not): pass its path.

    tools/blender/run.sh blender -b --factory-startup -P tools/blender/aaa_folk_clips.py -- --ual PATH/UAL1_Standard.glb [--review DIR]

Writes art/models/aaa/anim_folk.glb (every clip as "folk_<name>", 30 fps, keyed on the folk's own rig:
art/blender/folk_rig.blend from tools/blender/aaa_folk.py, MakeHuman's rest pose, so a folk model and its clips share one
silhouette) and core/enemy/aaa_clip_data_folk.gd (the table core/enemy/aaa_clips.gd reads). Then tools/aaa_import.gd and
an import. --blend PATH also saves the rig with its actions (to pose a model for review).

The retarget is in the character's own space, bone by bone: a bone's turn from the source's reference pose is laid on our
rest pose. The source rests in a T-pose and ours in an A-pose, so the reference is the source's rest turned onto our
rest's limb directions (arms, legs, fingers; the hands by their palm plane too). The pelvis' travel scales by leg length.
"""
import os
import sys
from types import SimpleNamespace

import bpy
from mathutils import Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aaa import anim_lib  # noqa: E402

ARCH = "folk"
GLB = os.path.join(ROOT, "art", "models", "aaa", "anim_folk.glb")
RIG_BLEND = os.path.join(ROOT, "art", "blender", "folk_rig.blend")
DATA = os.path.join(ROOT, "core", "enemy", "aaa_clip_data_folk.gd")
SKIP = ("A_TPose", "Driving_Loop", "Pistol_")          # not motion a night in the Realm has
# the ground each moving loop covers (m/s): the root's travel in the library's own root-motion file (UAL1_Standard_RM.glb)
SPEED = {"walk": 0.97, "walk_formal": 0.97, "jog_fwd": 5.36, "sprint": 8.25, "crouch_fwd": 0.75, "push": 0.30,
         "swim_fwd": 2.18}

# ours <- the library's
MAP = {"Hips": "pelvis", "Spine": "spine_01", "Chest": "spine_02", "UpperChest": "spine_03", "Neck": "neck_01", "Head": "Head"}
for _S, _s in (("Left", "l"), ("Right", "r")):
    MAP.update({_S + "Shoulder": "clavicle_" + _s, _S + "UpperArm": "upperarm_" + _s, _S + "LowerArm": "lowerarm_" + _s,
                _S + "Hand": "hand_" + _s, _S + "UpperLeg": "thigh_" + _s, _S + "LowerLeg": "calf_" + _s,
                _S + "Foot": "foot_" + _s, _S + "Toes": "ball_" + _s,
                _S + "ThumbMetacarpal": "thumb_01_" + _s, _S + "ThumbProximal": "thumb_02_" + _s,
                _S + "ThumbDistal": "thumb_03_" + _s})
    for _F, _f in (("Index", "index"), ("Middle", "middle"), ("Ring", "ring"), ("Little", "pinky")):
        for _P, _n in (("Proximal", "01"), ("Intermediate", "02"), ("Distal", "03")):
            MAP[_S + _F + _P] = "%s_%s_%s" % (_f, _n, _s)
# bones whose rest DIRECTION is a pose (T against A), not a proportion: the reference turns the source onto ours
LIMB = ("UpperArm", "LowerArm", "UpperLeg", "LowerLeg", "Thumb", "Index", "Middle", "Ring", "Little")


def arc(a, b):
    """The shortest turn taking direction a onto b, as a 3x3."""
    return a.normalized().rotation_difference(b.normalized()).to_matrix()


def frame(d, n):
    """An orthonormal frame from a direction and a rough normal."""
    d = d.normalized()
    n = (n - d * n.dot(d)).normalized()
    return Matrix((d, n.cross(d), n)).transposed()


def palm(bones, hand, index, little, middle):
    h = bones[hand].head_local
    d = bones[middle].head_local - h
    return frame(d, (bones[index].head_local - h).cross(bones[little].head_local - h))


def reference(src, arm):
    """Per bone of ours: the source bone's orientation in the pose that has OUR rest's silhouette."""
    sb, tb = src.data.bones, arm.data.bones
    ref = {}
    for ours, theirs in MAP.items():
        s0 = sb[theirs].matrix_local.to_3x3()
        C = Matrix.Identity(3)
        side = "Left" if ours.startswith("Left") else "Right"
        s = "l" if side == "Left" else "r"
        if ours.endswith("Hand"):
            C = (palm(tb, ours, side + "IndexProximal", side + "LittleProximal", side + "MiddleProximal")
                 @ palm(sb, theirs, "index_01_" + s, "pinky_01_" + s, "middle_01_" + s).transposed())
        elif any(k in ours for k in LIMB):
            sk = [c for c in sb[theirs].children]
            tk = [c for c in tb[ours].children if c.name in MAP]
            sd = (sk[0].head_local - sb[theirs].head_local) if sk else (sb[theirs].tail_local - sb[theirs].head_local)
            td = (tk[0].head_local - tb[ours].head_local) if tk else (tb[ours].tail_local - tb[ours].head_local)
            if sd.length > 1e-5 and td.length > 1e-5:
                C = arc(sd, td)
        ref[ours] = C @ s0
    return ref


def sample(src, act, nframes):
    """The source's bones in armature space at every frame: ({bone: 3x3}, pelvis position) per frame."""
    ad = src.animation_data
    ad.action = act
    if getattr(act, "slots", None):
        ad.action_slot = act.slots[0]
    out = []
    scn = bpy.context.scene
    names = set(MAP.values())
    for f in range(nframes + 1):
        scn.frame_set(f)
        out.append(({n: src.pose.bones[n].matrix.to_3x3().normalized() for n in names},
                    src.pose.bones["pelvis"].matrix.translation.copy()))
    return out


def retarget(arm, src, ref, frames, name, order):
    tb = arm.data.bones
    R = {b.name: b.matrix_local.to_3x3() for b in tb}
    hips_m = tb["Hips"].matrix_local
    k = tb["Hips"].head_local.z / src.data.bones["pelvis"].head_local.z
    p0 = src.data.bones["pelvis"].head_local
    quats, locs = [], []
    for S, pelvis in frames:
        A = {"Root": R["Root"]}
        q = {}
        for b in order[1:]:
            p = tb[b].parent.name
            if b in MAP:
                A[b] = S[MAP[b]] @ ref[b].transposed() @ R[b]
            else:
                A[b] = A[p] @ R[p].transposed() @ R[b]          # the jaw and the eyes ride the head
            q[b] = (R[b].transposed() @ R[p] @ A[p].transposed() @ A[b]).to_quaternion()
        P = tb["Hips"].head_local + (pelvis - p0) * k
        quats.append(q)
        locs.append(hips_m.inverted() @ P)
    # a bone's quaternion never flips sign between frames (linear keys would spin the long way round)
    for f in range(1, len(quats)):
        for b in quats[f]:
            if quats[f][b].dot(quats[f - 1][b]) < 0.0:
                quats[f][b].negate()
    return SimpleNamespace(name="%s_%s" % (ARCH, name), nframes=len(quats), quats=quats, locs=locs)


def write_data(path, table, hips):
    def lit(v):
        if isinstance(v, dict):
            return "{" + ", ".join("%s: %s" % (lit(k), lit(x)) for k, x in v.items()) + "}"
        if isinstance(v, str):
            return '&"%s"' % v
        if isinstance(v, bool):
            return "true" if v else "false"
        return "%.4f" % v
    lines = ["extends RefCounted",
             "## Generated by tools/blender/aaa_folk_clips.py: the folk's motion-captured clips (Quaternius' Universal",
             "## Animation Library, CC0) retargeted onto the folk's rig. Read by core/enemy/aaa_clips.gd beside",
             "## aaa_clip_data_own.gd. Per clip: length (s), loop, and for a walk the ground speed it covers (m/s).", "",
             'const LIBRARY := {&"%s": "res://art/models/aaa/anim_folk.glb"}' % ARCH,
             'const HIPS := {&"%s": %.4f}' % (ARCH, hips), "",
             "const CLIPS := {&\"%s\": %s}" % (ARCH, lit(table)), ""]
    with open(path, "w") as fh:
        fh.write("\n".join(lines))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    ual = argv[argv.index("--ual") + 1]
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(RIG_BLEND) as (frm, to):
        to.objects = ["FolkRig"]
    arm = to.objects[0]
    arm.name = "UmbralHumanoid"                            # the node name tools/aaa_import.gd maps the skeleton under
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.scene.render.fps = anim_lib.FPS            # the importer lays keys on this rate: the library is 30 fps
    bpy.ops.import_scene.gltf(filepath=ual)
    src = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o is not arm)
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        bpy.data.objects.remove(o)                         # the library's own mannequin
    for t in list(src.animation_data.nla_tracks):
        src.animation_data.nla_tracks.remove(t)            # one action at a time, nothing blended under it
    acts = sorted((a for a in bpy.data.actions if not a.name.startswith(SKIP)), key=lambda a: a.name)
    ref = reference(src, arm)
    order = [b for b in anim_lib.ORDER if b in arm.data.bones]          # the profile's order: parents first
    rig = SimpleNamespace(arm=arm, order=order)
    table, clips = {}, []
    for act in acts:
        loop = act.name.endswith("_Loop")
        name = act.name[:-5].lower() if loop else act.name.lower()
        if only and name not in only:
            continue
        n = int(round(act.frame_range[1]))
        clip = retarget(arm, src, ref, sample(src, act, n), name, order)
        info = {"loop": loop, "length": n / anim_lib.FPS}
        if name in SPEED:
            info["speed"] = SPEED[name] * arm.data.bones["Hips"].head_local.z / src.data.bones["pelvis"].head_local.z
        table[name] = info
        clips.append(clip)
        print("FOLK %-22s %3d frames" % (name, n))
    src.animation_data.action = None
    keys = sum(anim_lib.write_action(rig, c) for c in clips)
    anim_lib.export_library(arm, GLB)
    write_data(DATA, table, arm.data.bones["Hips"].head_local.z)
    if "--blend" in argv:
        bpy.data.objects.remove(src)
        bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--blend") + 1])
    print("FOLK %d clips, %d keys -> %s" % (len(clips), keys, os.path.relpath(GLB, ROOT)))


if __name__ == "__main__":
    main()
