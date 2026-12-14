"""Motion-captured clips for the foes' two archetypes (shambler, soldier), retargeted onto the UmbralHumanoid library rig.

Source: Quaternius' Universal Animation Library 1 and 2, the free "Standard" sets (CC0 1.0), from the author's own itch
pages (quaternius.itch.io/universal-animation-library and .../universal-animation-library-2: their Unreal-Godot
UAL1_Standard.glb, UAL2_Standard.glb, and the _RM files for the ground speeds). The files are not committed: pass the folder.

    tools/blender/run.sh aaa_foe_mocap.py -- --ual DIR [--only shambler_strike,...]

DIR holds UAL1_Standard.glb, UAL1_Standard_RM.glb, UAL2_Standard.glb, UAL2_Standard_RM.glb.

Writes art/models/aaa/anim_foe_mocap.glb (each clip as "<archetype>_<clip>", 30 fps, on skeleton.build()'s rest: the rig
anim_humanoid.glb is keyed on) and core/enemy/aaa_clip_data_mocap.gd. core/enemy/aaa_clips.gd lays these clips OVER the
keyed library's of the same archetype: a clip named here replaces the keyed one, every other clip (howl, turns, run for
the shambler...) stays the keyed one.

The retarget is tools/blender/aaa_folk_clips.py's (a bone's turn from the source's reference pose laid on our rest).
A blow is cut at its contact (the frame the striking hand moves fastest): `windup` runs from the clip's start to 0.2 s
before it, `windup_hold` sways back and forth over the last frames of that rise, and `strike` starts there, so its contact
falls at 0.2 s (Enemy.STRIKE_AT), as the keyed library's does.
"""
import os
import sys
from types import SimpleNamespace

import bpy
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import aaa_folk_clips as F  # noqa: E402
from aaa import anim_lib, skeleton  # noqa: E402

ROOT = skeleton.ROOT
GLB = os.path.join(ROOT, "art", "models", "aaa", "anim_foe_mocap.glb")
DATA = os.path.join(ROOT, "core", "enemy", "aaa_clip_data_mocap.gd")
FPS = anim_lib.FPS
CONTACT = 0.2               # Enemy.STRIKE_AT: the strike clip's contact
HOLD = 0.3                  # seconds of the rise the held tell sways over

# (archetype, clip): (library, [action, action...] played one after the other, options)
#   loop       a cycle; walk-like loops get their ground speed from the _RM file
#   blow       the clip is a blow: cut into windup, windup_hold and strike at its contact ("r" or "l": the striking hand)
#   mirror     the clip mirrored left for right (the other arm's blow)
# The soldiers keep the keyed library's windup, strike and strike_b (14 Dec): the free sets' blows are sword lunges
# (Sword_Attack, Sword_Regular_A/B) too deep and lithe for the armoured brutes, and the shield arm tipped flat over the
# helm. Heavy weapon and shield blows wait on a heavier source (Mixamo).
SPEC = {
    ("shambler", "idle"): ("UAL2", ["Zombie_Idle_Loop"], {"loop": True}),
    ("shambler", "walk"): ("UAL2", ["Zombie_Walk_Fwd_Loop"], {"loop": True, "speed": True}),
    ("shambler", "strike"): ("UAL2", ["Zombie_Scratch"], {"blow": "r"}),
    ("shambler", "strike_b"): ("UAL2", ["Melee_Hook", "Melee_Hook_Rec"], {"mirror": True, "contact_hand": "l"}),
    ("shambler", "hit_front"): ("UAL1", ["Hit_Chest"], {}),
    ("shambler", "death"): ("UAL1", ["Death01"], {}),
    ("shambler", "death_b"): ("UAL2", ["Hit_Knockback"], {}),
    ("soldier", "idle"): ("UAL1", ["Idle_Loop"], {"loop": True}),
    ("soldier", "walk"): ("UAL1", ["Walk_Loop"], {"loop": True, "speed": True}),
    ("soldier", "run"): ("UAL1", ["Jog_Fwd_Loop"], {"loop": True, "speed": True}),
    ("soldier", "sprint"): ("UAL1", ["Sprint_Loop"], {"loop": True, "speed": True}),
    ("soldier", "hit_front"): ("UAL1", ["Hit_Chest"], {}),
    ("soldier", "death"): ("UAL1", ["Death01"], {}),
    ("soldier", "death_b"): ("UAL2", ["Hit_Knockback"], {}),
    ("soldier", "air"): ("UAL1", ["Jump_Loop"], {"loop": True}),
    ("soldier", "land"): ("UAL1", ["Jump_Land"], {}),
}

MIRROR = Matrix.Diagonal((-1.0, 1.0, 1.0))


def load_lib(path):
    """Import one library glb: its armature (the mannequin mesh removed, no NLA) and {action name: action}."""
    before = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=path)
    arm = bpy.context.view_layer.objects.active
    if arm is None or arm.type != "ARMATURE":
        arm = next(o for o in bpy.context.selected_objects if o.type == "ARMATURE")
    for o in [o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm]:
        bpy.data.objects.remove(o)
    for t in list(arm.animation_data.nla_tracks):
        arm.animation_data.nla_tracks.remove(t)
    acts = {}
    for a in set(bpy.data.actions) - before:
        acts[a.name.split(".")[0]] = a
    return arm, acts


def frames_of(src, act):
    n = int(round(act.frame_range[1]))
    return F.sample(src, act, n)


def mirror(src, frames):
    """Left for right: each bone takes its opposite's turn from rest (armature space) reflected through the body's midplane
    (x = 0), laid on its own rest (the two sides' local axes need not mirror each other)."""
    rest = {b.name: b.matrix_local.to_3x3() for b in src.data.bones}
    out = []
    for S, pelvis in frames:
        m = {}
        for n in S:
            o = n[:-2] + ("_r" if n.endswith("_l") else "_l") if n.endswith(("_l", "_r")) else n
            m[n] = MIRROR @ (S[o] @ rest[o].transposed()) @ MIRROR @ rest[n]
        p = pelvis.copy()
        p.x = -p.x
        out.append((m, p))
    return out


def contact_frame(src, act, side):
    """The blow's contact: near the striking hand's fastest frame, the one where it reaches furthest forward (-Y)."""
    sp = hand_speed(src, act, side)
    c = max(range(2, len(sp) - 1), key=lambda i: sp[i])
    scn = bpy.context.scene
    fwd = {}
    for f in range(max(0, c - 2), min(len(sp), c + 3)):
        scn.frame_set(f)
        fwd[f] = (src.matrix_world @ src.pose.bones["hand_" + side].head).y
    return min(fwd, key=fwd.get)


def hand_speed(src, act, side):
    """Per frame, the speed of the striking hand (m/s, armature space)."""
    scn = bpy.context.scene
    ad = src.animation_data
    ad.action = act
    if getattr(act, "slots", None):
        ad.action_slot = act.slots[0]
    n = int(round(act.frame_range[1]))
    pts = []
    for f in range(n + 1):
        scn.frame_set(f)
        pts.append(src.pose.bones["hand_" + side].head.copy())
    return [0.0] + [(pts[i] - pts[i - 1]).length * FPS for i in range(1, len(pts))]


def ground_speed(rm, act_name):
    """Metres a second the pelvis covers over the loop in the root-motion file, along the ground."""
    src, acts = rm
    act = acts[act_name]
    fr = frames_of(src, act)
    d = fr[-1][1] - fr[0][1]
    d.z = 0.0
    return d.length / (len(fr) - 1) * FPS             # in the source armature's units (k_hips turns them into ours)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    ual = argv[argv.index("--ual") + 1]
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    scn.render.fps = FPS
    arm = skeleton.build()
    anim_lib.add_prop_bones(arm)
    libs = {k: load_lib(os.path.join(ual, k + "_Standard.glb")) for k in ("UAL1", "UAL2")}
    rms = {k: load_lib(os.path.join(ual, k + "_Standard_RM.glb")) for k in ("UAL1", "UAL2")}
    refs = {k: F.reference(v[0], arm) for k, v in libs.items()}
    order = [b for b in anim_lib.ORDER if b in arm.data.bones]
    order += [b.name for b in arm.data.bones if b.name not in order]           # the prop bones ride their hands
    rig = SimpleNamespace(arm=arm, order=order)
    table, clips = {}, []
    k_hips = arm.data.bones["Hips"].head_local.z / libs["UAL1"][0].data.bones["pelvis"].head_local.z

    def emit(arch, name, frames, src, ref, info):
        nm = "%s_%s" % (arch, name)
        if only and nm not in only and "%s_%s" % (arch, name.split("_")[0]) not in only:
            return
        c = F.retarget(arm, src, ref, frames, name, order)
        c.name = nm
        clips.append(c)
        info["length"] = round((len(frames) - 1) / float(FPS), 4)
        table.setdefault(arch, {})[name] = info
        print("MOCAP %-22s %3d frames %s" % (nm, len(frames), {k: v for k, v in info.items() if k != "length"}))

    for (arch, name), (lib, acts, o) in SPEC.items():
        src, A = libs[lib]
        ref = refs[lib]
        fr = []
        for i, a in enumerate(acts):
            f = frames_of(src, A[a])
            fr += f if i == 0 else f[1:]
        if o.get("mirror"):
            fr = mirror(src, fr)
        if o.get("loop"):
            info = {"loop": True}
            if o.get("speed"):
                v = ground_speed(rms[lib], acts[0]) * k_hips
                cyc = (len(fr) - 1) / float(FPS)
                info.update({"speed": round(v, 4), "cycle": round(cyc, 4), "stride": round(v * cyc, 4)})
            emit(arch, name, fr, src, ref, info)
            continue
        hand = o.get("blow") or o.get("contact_hand")
        if not hand:
            emit(arch, name, fr, src, ref, {"loop": False})
            continue
        c = contact_frame(src, A[acts[0]], "l" if (hand == "l") != bool(o.get("mirror")) else "r")
        cut = c - int(round(CONTACT * FPS))
        if o.get("blow"):
            if cut < 4:
                raise SystemExit("MOCAP %s_%s: contact at frame %d leaves no rise for the windup" % (arch, name, c))
            emit(arch, "windup", fr[:cut + 1], src, ref, {"loop": False})
            h = max(2, int(round(HOLD * FPS)))
            seg = fr[max(0, cut - h):cut + 1]
            emit(arch, "windup_hold", seg + seg[-2:0:-1] + [seg[0]], src, ref, {"loop": True})
            emit(arch, name, fr[cut:], src, ref, {"loop": False, "contact": CONTACT})
        else:
            st = fr[max(0, cut):] if cut >= 0 else [fr[0]] * (-cut) + fr
            emit(arch, name, st, src, ref, {"loop": False, "contact": CONTACT})

    for v in list(libs.values()) + list(rms.values()):
        v[0].animation_data.action = None
        bpy.data.objects.remove(v[0])
    keys = sum(anim_lib.write_action(rig, c) for c in clips)
    anim_lib.export_library(arm, GLB)
    write_data(DATA, table)
    if "--blend" in argv:
        bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--blend") + 1])
    print("MOCAP %d clips, %d keys -> %s" % (len(clips), keys, os.path.relpath(GLB, ROOT)))


def write_data(path, table):
    def lit(v):
        if isinstance(v, dict):
            return "{" + ", ".join("%s: %s" % (lit(k), lit(x)) for k, x in v.items()) + "}"
        if isinstance(v, str):
            return '&"%s"' % v
        if isinstance(v, bool):
            return "true" if v else "false"
        return "%.4f" % v
    lines = ["extends RefCounted",
             "## Generated by tools/blender/aaa_foe_mocap.py: the foes' motion-captured clips (Quaternius' Universal",
             "## Animation Library 1 and 2, CC0) on the library rig. core/enemy/aaa_clips.gd lays them over the keyed",
             "## library's clips of the same archetype. Per clip: length (s), loop, a walk's speed/stride, a blow's contact.", "",
             'const LIBRARY := "res://art/models/aaa/anim_foe_mocap.glb"', "",
             "const CLIPS := %s" % lit(table), ""]
    with open(path, "w") as fh:
        fh.write("\n".join(lines))


if __name__ == "__main__":
    main()
