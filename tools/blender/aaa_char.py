"""Build one AAA character from its spec (tools/blender/aaa_chars/<kind>.py) with the kit (tools/blender/aaa/live_kit.py).

    tools/blender/run_guarded.sh blender -b --python tools/blender/aaa_char.py -- --kind wretch --stage body
    ... --stage gear | rig | game | bake | export | review | all       [--out /path/model.glb] [--blend /path/x.blend]

Each stage opens the character's .blend (art/blender/aaa_<kind>.blend), does its part and saves it, so the heavy
stages (bake) run in a process of their own (the memory rule). `all` runs them in one process (light characters only).
Outputs: art/models/aaa/<kind>.glb (unless --out), textures in art/blender/textures/aaa_<kind>/, review strips in
shots/aaa/<kind>/ (turntable_night.png, poses.png).

A spec module defines:
    PREFIX            object name prefix ("WR")
    MACRO, TARGETS    MakeHuman macros and targets (see live_kit.body)
    STARVE, SKIN      anatomy / skin displacement strengths (1.0 = the Wretch)
    extra(P, N, J)    optional extra displacement on the high (numpy), or None
    gear(K, P)        builds the clothes/armour/props with the kit; returns (cloth_parts, rigid_parts) where
                      rigid_parts maps object name -> binder (K.eye_bone, K.finger_tip_bone(P), K.nearest_bone([...]))
    RATIOS            part -> decimate ratio for the game mesh ("Body" plus every gear part)
    DOUBLE            parts drawn two-sided (cloth)
    GLOW              (r, g, b) of the eyes' emission, or None for no glowing eyes
    BODY_TEX, GEAR_TEX  bake sizes (2048 / 1024 for regular foes, 4096 / 2048 for bosses)
    MATERIALS         part -> preview material maker name for the high-poly bake sources (see live_kit_mats)
"""
import importlib
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "aaa_chars"))
from aaa import live_kit as K  # noqa: E402
import aaa_mats as M  # noqa: E402


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"stage": "all"}
    for i, x in enumerate(a):
        if x.startswith("--") and i + 1 < len(a):
            o[x[2:]] = a[i + 1]
    return o


def main():
    o = _args()
    kind = o["kind"]
    spec = importlib.import_module(kind)
    P = spec.PREFIX
    blend = o.get("blend", os.path.join(ROOT, "art", "blender", "aaa_%s.blend" % kind))
    tex = o.get("tex", os.path.join(ROOT, "art", "blender", "textures", "aaa_%s" % kind))
    out = o.get("out", os.path.join(ROOT, "art", "models", "aaa", "%s.glb" % kind))
    shots = os.path.join(ROOT, "shots", "aaa", kind)
    stages = ["body", "gear", "rig", "game", "bake", "export", "review"] if o["stage"] == "all" else o["stage"].split(",")
    for st in stages:
        if st == "body":
            bpy.ops.wm.read_factory_settings(use_empty=True)
            K.body(P, spec.MACRO, spec.TARGETS)
            hi = K.high(P, spec.STARVE, spec.SKIN, getattr(spec, "extra", None))
            M.assign(hi, "skin", getattr(spec, "SKIN_TONE", None))
            bpy.data.objects[P + "_Body"].hide_render = True
        else:
            bpy.ops.wm.open_mainfile(filepath=blend)
        if st == "gear":
            cloth, rigid = spec.gear(K, P)
            bpy.data.scenes[0]["aaa_cloth"] = list(cloth)
            bpy.data.scenes[0]["aaa_rigid"] = list(rigid.keys())
            for part, mk in getattr(spec, "MATERIALS", {}).items():
                ob = bpy.data.objects.get(P + "_" + part)
                if ob:
                    M.assign(ob, mk)
        if st == "rig":
            K.rig(P)
            _, rigid = spec.gear_binders(K, P) if hasattr(spec, "gear_binders") else (None, _default_binders(K, P))
            K.bind(P, list(bpy.data.scenes[0].get("aaa_cloth", [])), rigid)
        if st == "game":
            K.game(P, spec.RATIOS)
            gear_parts = [p for p in spec.RATIOS if p != "Body"]
            K.uv_gear([p for p in gear_parts if p != "Eyes"] + (["Eyes"] if "Eyes" in gear_parts else []))
        if st == "bake":
            K.bake(tex, kind, [(P + "_High", "G_Body")], getattr(spec, "BODY_TEX", 2048))
            gear_parts = [p for p in spec.RATIOS if p not in ("Body", "Eyes")]
            if gear_parts:
                K.bake(tex, kind + "_gear", [(P + "_" + p, "G_" + p) for p in gear_parts], getattr(spec, "GEAR_TEX", 1024),
                       cage=0.008, ray=0.03)
        if st == "export":
            mb = K.game_material(P + "_SkinGame", tex, kind)
            mg = K.game_material(P + "_GearGame", tex, kind + "_gear", double=True)
            for part in spec.RATIOS:
                g = bpy.data.objects["G_" + part]
                g.data.materials.clear()
                if part == "Body":
                    g.data.materials.append(mb)
                elif part == "Eyes":
                    g.data.materials.append(K.glow_material(P + "_EyeGlow", spec.GLOW or (0.2, 0.2, 0.2), 4.0 if spec.GLOW else 0.0))
                else:
                    g.data.materials.append(mg)
            K.export(out, list(spec.RATIOS.keys()))
        if st == "review":
            os.makedirs(shots, exist_ok=True)
            objs = [bpy.data.objects["G_" + p] for p in spec.RATIOS]
            K.turntable(objs, os.path.join(shots, "turntable_night.png"))
        if st != "review":
            bpy.ops.wm.save_as_mainfile(filepath=blend)
        print("AAA_CHAR %s %s done" % (kind, st))


def _default_binders(K, P):
    rigid = {}
    for name in bpy.data.scenes[0].get("aaa_rigid", []):
        if name.endswith("_Eyes"):
            rigid[name] = K.eye_bone
        elif name.endswith("_Claws"):
            rigid[name] = K.finger_tip_bone(P)
    return rigid


if __name__ == "__main__":
    main()
