"""Build one AAA boss from its spec (tools/blender/aaa_bosses/<boss>.py) with the cast's kit (tools/blender/aaa/live_kit.py)
and the boss kit (tools/blender/aaa/boss_lib.py, boss_anim.py). One stage a process, under the memory guard:

    AAA_CC0=<folder of CC0 sets> tools/blender/run_guarded.sh blender -b --python tools/blender/aaa_boss.py -- \
        --boss bone_abbot --stage body
    stages: body, <the spec's gear stages>, rig, game, bake_body, bake_gear, anim, export, review   (comma-separated ok)

The work file is <AAA_SCRATCH>/aaa_blend/<boss>.blend (not committed: rebuilt from the scripts); bakes go to --tex
(default <AAA_SCRATCH>/aaa_tex), finished textures to art/models/bosses/<boss>/ (JPEG albedo/ORM/emission, PNG normal) and the GLB to
art/models/bosses/vb_<glb>.glb (geometry, skin, the clips; materials by name only: core/enemy/clip_rig.gd dresses them).
Review renders go to --shots (default a scratch folder), never into the repo.
"""
import importlib
import json
import os
import shutil
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "aaa_bosses"))
from aaa import anim_lib as L  # noqa: E402
from aaa import boss_anim as BA  # noqa: E402
from aaa import boss_lib as B  # noqa: E402
from aaa import live_kit as K  # noqa: E402


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"stage": "body"}
    for i, x in enumerate(a):
        if x.startswith("--") and i + 1 < len(a):
            o[x[2:]] = a[i + 1]
    return o


class Ctx:
    pass


def main():
    o = _args()
    boss = o["boss"]
    spec = importlib.import_module(boss)
    P = spec.PREFIX
    scratch = os.environ.get("AAA_SCRATCH", "/tmp")
    ctx = Ctx()
    ctx.boss, ctx.spec, ctx.P, ctx.B, ctx.K, ctx.L, ctx.BA = boss, spec, P, B, K, L, BA
    ctx.blend = o.get("blend", os.path.join(scratch, "aaa_blend", "%s.blend" % boss))
    os.makedirs(os.path.dirname(ctx.blend), exist_ok=True)
    ctx.tex = o.get("tex", os.path.join(scratch, "aaa_tex", boss))
    ctx.shots = o.get("shots", os.path.join(scratch, "aaa_shots", boss))
    ctx.final = os.path.join(ROOT, "art", "models", "bosses", boss)
    ctx.out = o.get("out", os.path.join(ROOT, "art", "models", "bosses", spec.GLB))
    os.makedirs(ctx.tex, exist_ok=True)
    os.makedirs(ctx.shots, exist_ok=True)
    for st in o["stage"].split(","):
        if st == "body":
            bpy.ops.wm.read_factory_settings(use_empty=True)
            spec.build_body(ctx)
        elif st == "review" and os.path.exists(ctx.blend.replace(".blend", "_export.blend")):
            bpy.ops.wm.open_mainfile(filepath=ctx.blend.replace(".blend", "_export.blend"))
        else:
            bpy.ops.wm.open_mainfile(filepath=ctx.blend)
        fn = getattr(spec, "stage_" + st, None)
        if fn is not None:
            fn(ctx)
            if st == "game":
                orient(ctx)
        elif st == "orient":
            orient(ctx)
        elif st == "mats":                          # the bake sources' materials rebuilt in place from the spec (a palette change)
            spec.mats(B)
        elif st == "rig":
            stage_rig(ctx)
        elif st == "game":
            stage_game(ctx)
        elif st == "bake_body":
            stage_bake(ctx, "body")
        elif st == "bake_gear":
            stage_bake(ctx, "gear")
        elif st.startswith("bake_gear:"):            # bake_gear:<i>/<n>: one batch of the gear parts a process (memory)
            i, n = (int(x) for x in st.split(":")[1].split("/"))
            stage_bake(ctx, "gear", (i, n))
        elif st == "shape_body":
            B.body_shape(bpy.data.objects["G_Body"], P, getattr(spec, "STARVE", 0.0), getattr(spec, "skull", None))
        elif st == "body_uv":
            B.pack_uv([bpy.data.objects["G_Body"]])
        elif st == "reskin":
            stage_reskin(ctx)
        elif st.startswith("finish_"):
            stem = "%s_%s" % (boss, st[7:])
            B.finish_textures(ctx.tex, stem, jpg=True, soften=getattr(spec, "SOFTEN", {}).get(st[7:]))
            publish(ctx, stem)
        elif st == "anim":
            stage_anim(ctx)
        elif st == "measure":
            stage_measure(ctx)
        elif st == "edges":
            stage_edges(ctx)
        elif st == "posecheck":
            stage_posecheck(ctx)
        elif st == "export":
            stage_export(ctx)
        elif st.startswith("look"):
            stage_look(ctx, st)
        elif st != "body":
            raise RuntimeError("unknown stage " + st)
        if st not in ("review", "export", "measure", "posecheck", "edges") and not st.startswith(("look", "bake_gear:")):
            bpy.ops.wm.save_as_mainfile(filepath=ctx.blend)
        print("AAA_BOSS %s %s done" % (boss, st))


def stage_rig(ctx):
    P = ctx.P
    K.rig(P)
    K.bind(P, [], {})                   # heat weights on the body, from the profile's bones only (before the Cloth_/Prop_ ones)
    ctx.spec.rig_extras(ctx)
    ctx.spec.bind(ctx)


def stage_game(ctx):
    spec = ctx.spec
    # UVs on the built parts BEFORE they are decimated (a projection of the decimated triangle soup broke into thousands of
    # specks): each gear part unwrapped on its own clean mesh, then packed together after the copies are made
    for name, (parts, size) in spec.ATLAS.items():
        if name != "body":
            for q in parts:
                B.unwrap(bpy.data.objects[spec.SOURCE.get(q, ctx.P + "_" + q)] if q != "Body" else bpy.data.objects[ctx.P + "_Body"])
    K.game(ctx.P, spec.RATIOS)
    if "Body" in spec.RATIOS and hasattr(spec, "STARVE"):
        B.body_shape(bpy.data.objects["G_Body"], ctx.P, spec.STARVE, getattr(spec, "skull", None))
    if hasattr(spec, "post_game"):
        spec.post_game(ctx)
    atl = spec.ATLAS
    for name, (parts, size) in atl.items():
        if name == "body":
            B.pack_uv([bpy.data.objects["G_" + q] for q in parts])     # MakeHuman's islands, only the visible ones, filling 0..1
            continue
        B.pack_uv([bpy.data.objects["G_" + q] for q in parts])
    orient(ctx)
    tot = {p: B.tris(bpy.data.objects["G_" + p]) for p in spec.RATIOS}
    print("AAA_BOSS game tris", json.dumps(tot), "total", sum(tot.values()))
    bpy.data.scenes[0]["aaa_tris"] = json.dumps(tot)


def orient(ctx):
    """The gear parts' bake sources and game copies wound outward (B.orient_outward), both the same way, before any bake."""
    spec = ctx.spec
    for name, (parts, _) in spec.ATLAS.items():
        if name == "body":
            continue
        for q in parts:
            for nm in (spec.SOURCE.get(q, ctx.P + "_" + q), "G_" + q):
                o = bpy.data.objects.get(nm)
                if o is not None and o.type == "MESH":
                    n = B.orient_outward(o)
                    if n:
                        print("AAA_BOSS orient %s: %d faces turned outward" % (nm, n))


def stage_bake(ctx, which, batch=None):
    spec = ctx.spec
    parts, size = spec.ATLAS[which]
    pairs = [(spec.SOURCE.get(p, ctx.P + "_" + p), "G_" + p) for p in parts]
    resume, final = False, True
    if batch is not None:
        # the parts split into n batches in order (garments first), each baked in its own process into the same images;
        # everything not in this batch is out of the render (and out of Cycles' BVH)
        i, n = batch
        k = (len(pairs) + n - 1) // n
        pairs = pairs[i * k:(i + 1) * k]
        resume, final = i > 0, i == n - 1
        keep = {x for pr in pairs for x in pr}
        for o in bpy.data.objects:
            if o.type == "MESH":
                o.hide_render = o.name not in keep
    stem = "%s_%s" % (ctx.boss, which)
    kw = spec.BAKE.get(which, {}) if hasattr(spec, "BAKE") else {}
    # (a bake killed under memory pressure, 25 Nov) the sources' render subdivision capped at one level: the fine relief is the
    # materials' bump, not more triangles in Cycles' BVH
    for s, _ in pairs:
        for m in bpy.data.objects[s].modifiers:
            if m.type == "SUBSURF":
                m.render_levels = min(m.render_levels, 1)
    B.bake(ctx.tex, stem, pairs, size, resume=resume, final=final, **kw)
    if final:
        B.finish_textures(ctx.tex, stem, jpg=True, soften=getattr(spec, "SOFTEN", {}).get(which))
        publish(ctx, stem)


def stage_reskin(ctx):
    """`--stage body,reskin`: the body's set baked again from the high onto the SHIPPED model's body, its UVs as the glb has
    them (no cloth, no export: the glb is not touched). The game bodies were reshaped and their islands repacked after the
    body bake (body_shape, body_uv) and the bake was never run again: 78-94% of each body's corners lay on unpainted
    texels, so every boss's face and hands drew black in the game (found 9 Dec in zz/boss_aaa_shots)."""
    from mathutils.bvhtree import BVHTree
    import numpy as np
    for o in [o for o in bpy.data.objects if o.name.startswith("G_")]:
        bpy.data.objects.remove(o, do_unlink=True)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=ctx.out)
    g = bpy.data.objects["G_Body"]
    for m in list(g.modifiers):
        g.modifiers.remove(m)
    M = g.matrix_world.copy()
    g.parent = None
    g.matrix_world = M
    for o in [o for o in bpy.data.objects if o not in before and o != g]:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()
    hi = bpy.data.objects[ctx.spec.SOURCE["Body"]]
    tree = BVHTree.FromObject(hi, bpy.context.evaluated_depsgraph_get())
    d = np.array([tree.find_nearest(g.matrix_world @ v.co)[3] for v in g.data.vertices])
    print("AAA_BOSS reskin: the glb's body off the high, median %.1f mm, 95%% %.1f mm, max %.1f mm (%d vertices)" % (
        float(np.median(d)) * 1e3, float(np.percentile(d, 95)) * 1e3, float(d.max()) * 1e3, len(d)))
    if float(np.percentile(d, 95)) > 0.02:
        raise RuntimeError("the shipped body does not lie on the rebuilt high: not baking")
    stage_bake(ctx, "body")


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=%d
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=%d
roughness/src_normal="%s"
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def publish(ctx, stem):
    """The finished maps into art/models/bosses/<boss>/, each with an .import asking for VRAM compression (BPTC/ASTC) and
    mipmaps (a normal map as a normal map), so the importer never keeps a 4K atlas uncompressed. The ORM's roughness (green)
    is mipped against its own normal map's variance (`roughness/src_normal`): a woven robe's fine normals average flat down
    the mip chain, and without that the cloth glittered in a fine stipple at a distance (the Ascended Warden's robe)."""
    os.makedirs(ctx.final, exist_ok=True)
    for pas in ("albedo", "normal", "orm", "emit"):
        p = B.tex_path(ctx.tex, stem, pas)
        if not p:
            continue
        dst = os.path.join(ctx.final, os.path.basename(p))
        shutil.copy(p, dst)
        if not os.path.exists(dst + ".import"):
            with open(dst + ".import", "w") as fh:
                fh.write(IMPORT % (1 if pas == "normal" else 0, 2 if pas == "orm" else 0,
                                   "res://art/models/bosses/%s/%s_normal.png" % (ctx.boss, stem) if pas == "orm" else ""))


def stage_anim(ctx):
    arm = bpy.data.objects["UmbralHumanoid"]
    rig = ctx.spec.make_rig(ctx, arm) if hasattr(ctx.spec, "make_rig") else L.Rig(arm)
    clips = ctx.spec.clips(ctx, rig)
    rep = []
    for clip in clips:
        rig.clamp = 0.0
        clip.bake(rig)
        if rig.clamp > 0.02:
            print("AAA_BOSS anim %s: ankle out of reach by %.3f m" % (clip.name, rig.clamp))
    BA.write(rig, clips)
    for clip in clips:
        r = BA.analyse(rig, clip, tips=getattr(ctx.spec, "TIPS", ()))
        rep.append(r)
        print("AAA_CLIP " + BA.summary(r))
    with open(os.path.join(ctx.shots, "clips.json"), "w") as fh:
        json.dump(rep, fh, indent=1)
    bpy.data.scenes[0]["aaa_clips"] = json.dumps([(c.name, round(c.length, 3), c.meta) for c in clips])


def stage_measure(ctx):
    """The game-side offsets the fight needs (a weak point from its socket's joint), in the rig's axes: the glb faces +Z
    and ClipRig turns it by PI, so Blender (x, y, z) from the joint is rig (-x, z, y)."""
    from mathutils import Vector
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for name, (part, bone) in getattr(ctx.spec, "MEASURE", {}).items():
        o = bpy.data.objects[part]
        pts = [o.matrix_world @ v.co for v in o.data.vertices]
        c = sum(pts, Vector()) / len(pts)
        d = c - arm.data.bones[bone].head_local
        print("AAA_MEASURE %s: Vector3(%.3f, %.3f, %.3f) from %s" % (name, -d.x, d.z, d.y, bone))
    zs = [(o.matrix_world @ v.co).z for o in bpy.data.objects if o.name.startswith("G_") for v in o.data.vertices]
    if zs:
        print("AAA_MEASURE height %.3f .. %.3f" % (min(zs), max(zs)))


def stage_edges(ctx):
    """Rest-pose sanity: any edge over 25 cm in a game or source part (a vertex left behind by a transform), per part."""
    for o in bpy.data.objects:
        if o.type != "MESH" or not (o.name.startswith("G_") or o.name.startswith(ctx.P + "_")):
            continue
        me = o.data
        long_ = [(me.vertices[e.vertices[0]].co - me.vertices[e.vertices[1]].co).length for e in me.edges]
        bad = [x for x in long_ if x > 0.25]
        if bad:
            print("AAA_EDGES %s: %d edges over 25 cm (longest %.2f m)" % (o.name, len(bad), max(bad)))
    print("AAA_EDGES checked")


def stage_posecheck(ctx):
    """Every game part posed in a few frames of the clips: the farthest any vertex travels from where its own bones would
    carry it rigidly (a vertex bound to a far bone, or split between two that part, shows as a long stretch)."""
    import numpy as np
    from mathutils import Vector
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    rig = ctx.spec.make_rig(ctx, arm) if hasattr(ctx.spec, "make_rig") else L.Rig(arm)
    cl = {c.name: c for c in ctx.spec.clips(ctx, rig)}
    if arm.animation_data:
        arm.animation_data.use_nla = False
        arm.animation_data.action = None
    deps = bpy.context.evaluated_depsgraph_get()
    for nm, t in (("idle", 0.0), ("strike", 0.14), ("walk", 0.4)):
        if nm not in cl:
            continue
        c = cl[nm]
        c.bake(rig)
        BA.apply_frame(rig, c, min(int(t * 30), c.nframes))
        deps.update()
        for o in bpy.data.objects:
            if not o.name.startswith("G_") or o.type != "MESH":
                continue
            ev = o.evaluated_get(deps)
            me = ev.to_mesh()
            worst = (0.0, -1)
            for e in me.edges:
                a, b = e.vertices
                l1 = (me.vertices[a].co - me.vertices[b].co).length
                l0 = (o.data.vertices[a].co - o.data.vertices[b].co).length
                if l0 > 1e-5 and l1 / l0 > worst[0]:
                    worst = (l1 / l0, a)
            ev.to_mesh_clear()
            if worst[0] > 1.6:
                v = o.data.vertices[worst[1]]
                gs = sorted(((g.weight, o.vertex_groups[g.group].name) for g in v.groups), reverse=True)[:3]
                print("AAA_POSE %s %s: an edge stretched %.1fx at %s, groups %s" % (nm, o.name, worst[0], tuple(round(x, 2) for x in v.co), gs))
    print("AAA_POSE checked")


def stage_look(ctx, st):
    """A quick look at the high sources as built (their bake materials, rest pose): catches a sim gone wrong early."""
    P = ctx.P
    objs = []
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        keep = o.name.startswith(P + "_") and o.name != P + "_Body"
        o.hide_render = not keep
        if keep:
            objs.append(o)
    B.night_rig(key=2.4, rim=2.0, fill=0.5)
    views = [(0.3, -1, 0.1), (1, 0.1, 0.05), (0.3, 1, 0.15)]
    B.render_views(objs, os.path.join(ctx.shots, "%s.png" % st), views, res=(420, 640), samples=24)
    if hasattr(ctx.spec, "HEAD_Z"):
        from mathutils import Vector
        B.render_views(objs, os.path.join(ctx.shots, "%s_head.png" % st),
                       [((0.25, -1, 0.1), Vector((0, -0.03, ctx.spec.HEAD_Z)), 0.9), ((1, 0.2, 0.2), Vector((0, 0, ctx.spec.HEAD_Z - 0.2)), 1.1)],
                       res=(560, 560), samples=32)


def thicken_game(spec):
    """Cloth game meshes get their thickness after the bake (a solidified sheet would bake both shells into one UV island):
    the inner shell shares the outer's texels."""
    for part, t in getattr(spec, "THICK", {}).items():
        gobj = bpy.data.objects["G_" + part]
        if gobj.get("thick"):
            continue
        so = gobj.modifiers.new("solid", "SOLIDIFY")
        so.thickness = t
        so.offset = 1.0
        so.use_even_offset = False      # (even offset on a torn hem's needle-thin tatters threw spikes a metre long)
        so.use_rim = True
        K._apply_mod(gobj, so)
        gobj["thick"] = 1


def cull_legs(ctx):
    """(25 Nov: a stepping leg came through the robe's front in Godot, springs on or off: the robe hangs from its cloth
    chains and does not follow a thigh) the game body's legs under a long robe are never seen at rest, so they go:
    between the ankle and the pelvis every body face whose outward ray meets the robe within 1.2 m is deleted (a ray
    out through a worn hole meets the robe's far side: a leg kept for a hole to show still came through the robe in
    motion, 28 to 68 vertices of the Anchoress's at 45 cm). Runs on the game meshes, after the bakes (the body's
    UVs are untouched)."""
    spec = ctx.spec
    if not hasattr(spec, "LEG_COVERS"):
        return
    J = ctx.K.joints_v(ctx.P)
    z0 = max(J["l-ankle"].z, J["r-ankle"].z) + 0.03
    z1 = J["pelvis"].z

    def keep(Pp):
        return (Pp[:, 2] < z0) | (Pp[:, 2] > z1)
    gb = bpy.data.objects["G_Body"]
    B.cull_hidden(gb, [bpy.data.objects["G_" + n] for n in spec.LEG_COVERS], reach=1.2, keep=keep)
    # the scraps the cull leaves in the band (a few faces whose corners missed the robe): they floated beside the hem in
    # Godot once the robe swung off them
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(gb.data)
    seen, kill = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        isl, stack = [f], [f]
        seen.add(f.index)
        while stack:
            x = stack.pop()
            for e in x.edges:
                for y in e.link_faces:
                    if y.index not in seen:
                        seen.add(y.index)
                        isl.append(y)
                        stack.append(y)
        zc = sum(g.calc_center_median().z for g in isl) / len(isl)
        if len(isl) < 40 and z0 - 0.05 < zc < z1:
            kill += isl
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(gb.data)
    bm.free()
    print("AAA_BOSS leg scraps dropped: %d faces" % len(kill))


def stage_export(ctx):
    spec = ctx.spec
    cull_legs(ctx)
    thicken_game(spec)
    for name, (parts, _) in spec.ATLAS.items():
        m = bpy.data.materials.get("%s_%s" % (ctx.boss, name)) or bpy.data.materials.new("%s_%s" % (ctx.boss, name))
        for p in parts:
            gobj = bpy.data.objects["G_" + p]
            gobj.data.materials.clear()
            gobj.data.materials.append(m)
    # one mesh a texture set (two draw calls and their shadows, not twenty): the parts joined, still skinned
    names = []
    for name, (parts, _) in spec.ATLAS.items():
        objs = [bpy.data.objects["G_" + p] for p in parts]
        if len(objs) > 1:
            B.join(objs, "G_" + name.capitalize())
            names.append(name.capitalize())
        else:
            names.append(parts[0])
    B.export(ctx.out, names, anims=True)
    bpy.ops.wm.save_as_mainfile(filepath=ctx.blend.replace(".blend", "_export.blend"))


if __name__ == "__main__":
    main()
