"""wanderer_collar.py: the mantle's collar at his nape on the body, not on the skull (2 Dec, late; PROBLEMS W96, critique "Left":
"in a deep bow a dark slit a finger high at the nape between the hood's hem and the mantle's collar").
What it was: the mantle's back collar (over 1.50 m, behind the neck) was skinned 0.4-0.5 to the Head (and some Jaw), the hood just
above it 0.56-0.65; in a deep bow the skull turns forward about the neck and lifts everything behind it, the collar and the
hood's lower back by different amounts: a finger-high slit opened between them. A collar sits on the shoulders and the neck: the
Head's and the Jaw's share of each mantle vertex behind the neck's middle is handed to the Neck (half) and the UpperChest (half),
eased in over the collar's back (none at its sides). Run on the shipped glb (G_Mantle and its levels, spliced back as the hood
tool does), then tools/blender/aaa/wanderer_hoodfix.py: it seats the hood's back hem on the mantle's own weights again.
    tools/blender/run_guarded.sh blender -b --factory-startup -P tools/blender/aaa/wanderer_collar.py -- [--dry]
Run it ONCE (applied 2 Dec: 28 / 17 / 6 vertices): where the collar eases in (k < 1) a second run would hand on part of what is
left (--dry counts what it would touch: 8 / 5 / 2 after the first run)."""
import os
import sys

import bmesh
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
import glb_splice  # noqa: E402

GLB = os.path.join(ROOT, "art", "models", "aaa", "wanderer.glb")
PARTS = ("G_Mantle", "G_Mantle_LOD1", "G_Mantle_LOD2")
Z0 = 1.48                    # m: the collar from here up
BACK = (-0.03, 0.04)         # its back by Blender y (his front is -y): from nothing here to all of it here and behind
SKULL = ("Head", "Jaw")


def _smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def fix(ob):
    mw = ob.matrix_world
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    dl = bm.verts.layers.deform.verify()
    names = [g.name for g in ob.vertex_groups]
    gi = {n: i for i, n in enumerate(names)}
    for n in ("Neck", "UpperChest"):
        if n not in gi:
            gi[n] = ob.vertex_groups.new(name=n).index
    skull = {gi[n] for n in SKULL if n in gi}
    moved = 0
    for v in bm.verts:
        p = mw @ v.co
        k = _smooth(BACK[0], BACK[1], p.y) * _smooth(Z0, Z0 + 0.03, p.z)
        if k < 0.01:
            continue
        d = v[dl]
        sw = sum(w for g, w in d.items() if g in skull) * k
        if sw < 0.01:
            continue
        for g in list(skull):
            if g in d:
                d[g] = d[g] * (1.0 - k)
        d[gi["Neck"]] = d.get(gi["Neck"], 0.0) + 0.5 * sw
        d[gi["UpperChest"]] = d.get(gi["UpperChest"], 0.0) + 0.5 * sw
        moved += 1
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return moved


def main():
    dry = "--dry" in sys.argv
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=GLB, import_shading='NORMALS', bone_heuristic='TEMPERANCE', disable_bone_shape=True,
                              guess_original_bind_pose=False, import_scene_extras=True, merge_vertices=True)
    obs = {p: bpy.data.objects[p] for p in PARTS if p in bpy.data.objects}
    out = {p: fix(o) for p, o in obs.items()}
    print("COLLAR: mantle vertices behind the neck off the skull:", out)
    changed = [p for p, n in out.items() if n]
    if not changed or dry:
        print("COLLAR: nothing written" + (" (dry)" if dry else ""))
        return
    tmp = os.path.join(os.environ.get("TMPDIR", "/tmp"), "wanderer_collar_%d.glb" % os.getpid())
    arm = next(x for x in bpy.context.scene.objects if x.type == 'ARMATURE')
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for x in [arm] + [obs[p] for p in changed]:
        x.hide_set(False)
        x.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=tmp, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
                              export_materials='EXPORT', export_normals=True, export_texcoords=True, export_tangents=True,
                              export_cameras=False, export_lights=False, export_extras=True, export_skins=True,
                              export_animations=False, export_image_format='AUTO')
    with open(GLB, "rb") as f:
        old = f.read()
    with open(tmp, "rb") as f:
        new = f.read()
    os.remove(tmp)
    glb, report = glb_splice.splice(old, new, only=set(changed))
    for r in report:
        print("COLLAR splice:", r)
    if report:
        raise SystemExit("COLLAR: the splice kept an old mesh (see above); nothing written")
    glb_splice.write_safe(GLB, glb)
    print("COLLAR wrote", GLB, "; spliced", changed)


if __name__ == "__main__":
    main()
