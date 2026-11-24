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
    MATERIALS         part -> preview material maker name for the high-poly bake sources (see aaa_mats), or
                      (name, tone) with tone ((r, g, b) dark, (r, g, b) light)
Optional (added for the Spitter family, 24 Nov):
    GLOW_PARTS        part -> ((r, g, b), strength): unbaked emissive parts (a staff's light, glands, molten slag) that keep
                      the kit's glow material, like the eyes
    BODY_EMIT, GEAR_EMIT  bake an emission map from the sources' emission (ember cracks) into <stem>_emit.png
    SKIN_KIND         the body's preview material ("skin", or "skin_wet" for glistening flesh)
    shape(P, N, J)    the body's own forms moved before the high is made (K.reshape), (n, 3) metres
    rig_extra(K, P)   after the body is weighted: Prop_ bones (K.add_prop_bone) and the props bound to them (K.bind_rigid)
    REVIEW_NO_SHADOW  parts that cast no shadow in the rest-pose turntable (a staff the clips hold upright lies level at rest
                      and its shadow fell across the robe as a dark streak)
    NODE_NAMES        part -> the node name the game looks the part up by (tollman.gd's "Bell"): G_<part> is exported
                      under that name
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
            if hasattr(spec, "shape"):
                K.reshape(P, spec.shape)
            hi = K.high(P, spec.STARVE, spec.SKIN, getattr(spec, "extra", None))
            M.assign(hi, getattr(spec, "SKIN_KIND", "skin"), getattr(spec, "SKIN_TONE", None))
            bpy.data.objects[P + "_Body"].hide_render = True
        else:
            bpy.ops.wm.open_mainfile(filepath=blend)
        if st == "gear":
            if bpy.data.scenes[0].get("aaa_fist"):
                raise RuntimeError("the hand was closed round its prop by an earlier rig stage: rebuild from --stage body")
            cloth, rigid = spec.gear(K, P)
            bpy.data.scenes[0]["aaa_cloth"] = list(cloth)
            bpy.data.scenes[0]["aaa_rigid"] = list(rigid.keys())
            for part, mk in getattr(spec, "MATERIALS", {}).items():
                ob = bpy.data.objects.get(P + "_" + part)
                if ob:
                    if isinstance(mk, tuple):
                        M.assign(ob, *mk)
                    else:
                        M.assign(ob, mk)
            if hasattr(spec, "SCAN"):                     # photoscanned detail over the previews (aaa_chars/scan_mats.py)
                import scan_mats
                scan_mats.apply(P, spec.SCAN)
        if st == "rig":
            K.rig(P)
            _, rigid = spec.gear_binders(K, P) if hasattr(spec, "gear_binders") else (None, _default_binders(K, P))
            K.bind(P, list(bpy.data.scenes[0].get("aaa_cloth", [])), rigid)
            if hasattr(spec, "rig_extra"):
                spec.rig_extra(K, P)
        if st == "game":
            K.game(P, spec.RATIOS)
            glow = getattr(spec, "GLOW_PARTS", {})
            gear_parts = [p for p in spec.RATIOS if p != "Body" and p not in glow]
            K.uv_gear([p for p in gear_parts if p != "Eyes"] + (["Eyes"] if "Eyes" in gear_parts else []))
        if st == "bake":
            # each bake renders only what it bakes: the other meshes are left out of Cycles' scene (half the memory: on
            # 24 Nov the guard killed the robed kinds' bakes under memory pressure with every part in the scene)
            meshes = [o for o in bpy.data.objects if o.type == "MESH"]
            was = {o.name: o.hide_render for o in meshes}
            gear_parts = [p for p in spec.RATIOS if p not in ("Body", "Eyes") and p not in getattr(spec, "GLOW_PARTS", {})]
            body_set = {P + "_High", "G_Body"}
            for o in meshes:
                o.hide_render = o.name not in body_set
            K.bake(tex, kind, [(P + "_High", "G_Body")], getattr(spec, "BODY_TEX", 2048), emit=getattr(spec, "BODY_EMIT", False))
            if gear_parts:
                gear_set = {P + "_" + p for p in gear_parts} | {"G_" + p for p in gear_parts}
                for o in meshes:
                    o.hide_render = o.name not in gear_set
                K.bake(tex, kind + "_gear", [(P + "_" + p, "G_" + p) for p in gear_parts], getattr(spec, "GEAR_TEX", 1024),
                       cage=0.008, ray=0.03, emit=getattr(spec, "GEAR_EMIT", False))
            for o in meshes:
                o.hide_render = was[o.name]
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
                elif part in getattr(spec, "GLOW_PARTS", {}):
                    col, strength = spec.GLOW_PARTS[part]
                    g.data.materials.append(K.glow_material(P + "_" + part + "Glow", col, strength))
                else:
                    g.data.materials.append(mg)
            names = getattr(spec, "NODE_NAMES", {})
            for part, nm in names.items():
                bpy.data.objects["G_" + part].name = nm
            K.export(out, [p for p in spec.RATIOS if p not in names], extra=list(names.values()))
            for part, nm in names.items():
                bpy.data.objects[nm].name = "G_" + part
        if st == "review":
            os.makedirs(shots, exist_ok=True)
            objs = [bpy.data.objects["G_" + p] for p in spec.RATIOS]
            for p in getattr(spec, "REVIEW_NO_SHADOW", ()):
                for nm in ("G_" + p, P + "_" + p):                     # a prop held out level at rest would shade the clothes
                    if nm in bpy.data.objects:
                        bpy.data.objects[nm].visible_shadow = False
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
