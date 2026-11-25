"""Render review for the rock library: night lineups (clay highs, or the game meshes with the baked atlas and the tileable
surfaces, mirroring core/world/realm/rock_baked.gdshader) and an in-context shot (a patch of dark ground, instances
scattered, a moon and a fire). CPU Cycles, <= 1280 px. Called by rocks.py --stage render."""
import bpy
import bmesh
import json
import math
import os
import random
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.path.join(ROOT, "art", "blender", "rocks")
OUT = os.path.join(ROOT, "art", "models", "rocks")
TEX = os.path.join(ROOT, "art", "textures", "rocks")

# per style: tile, tint (multiplies the tile), moss amount, lichen amount (the game's rock_kit.gd STYLE table mirrors this)
STYLES = {
    "granite": ("granite", (0.92, 0.95, 1.08), 0.25, 0.7),
    "mossy": ("granite", (0.85, 0.9, 0.98), 1.0, 0.9),
    "basalt": ("basalt", (0.9, 0.95, 1.1), 0.12, 0.25),
    "ash": ("ash", (1.0, 0.95, 0.95), 0.0, 0.0),
    "chalk": ("chalk", (1.0, 0.98, 0.95), 0.35, 0.5),
}
MOSS = (0.10, 0.30, 0.07)
LICHEN = (0.28, 0.42, 0.38)


def _img(path, data):
    if not os.path.exists(path):
        return None
    im = bpy.data.images.load(path, check_existing=True)
    im.colorspace_settings.name = "Non-Color" if data else "sRGB"
    return im


def night(scn, fire=True):
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 48
    scn.cycles.use_denoising = True
    scn.view_settings.view_transform = "AgX"
    scn.view_settings.look = "AgX - Medium High Contrast"
    scn.view_settings.exposure = 0.6
    w = scn.world or bpy.data.worlds.new("World")
    scn.world = w
    w.use_nodes = True
    bg = next(nd for nd in w.node_tree.nodes if nd.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.010, 0.014, 0.034, 1)
    bg.inputs[1].default_value = 1.0
    def sun(nm, rot, col, en, ang=0.02):
        L = bpy.data.objects.get(nm)
        if not L:
            L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
            scn.collection.objects.link(L)
        L.rotation_euler = rot
        L.data.color = col
        L.data.energy = en
        L.data.angle = ang
        return L
    sun("RV_Moon", (math.radians(58), 0, math.radians(-35)), (0.62, 0.72, 1.0), 1.1)
    sun("RV_Fill", (math.radians(75), 0, math.radians(150)), (0.35, 0.3, 0.6), 0.18, 0.5)
    if fire:
        L = bpy.data.objects.get("RV_Fire")
        if not L:
            L = bpy.data.objects.new("RV_Fire", bpy.data.lights.new("RV_Fire", "POINT"))
            scn.collection.objects.link(L)
        L.data.color = (1.0, 0.48, 0.16)
        L.data.shadow_soft_size = 0.3
        return L
    return None


def clay():
    m = bpy.data.materials.get("RV_clay") or bpy.data.materials.new("RV_clay")
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (0.32, 0.33, 0.36, 1)
    b.inputs["Roughness"].default_value = 0.8
    return m


def game_material(fam, style):
    """The game look in Cycles: tileable surface box-projected in object space, the family atlas (normal + tone,
    AO + cavity + moss) on UV0, moss by the macro mask and the up-facing, lichen colonies, AO."""
    nm = "RV_%s_%s" % (fam, style)
    m = bpy.data.materials.get(nm)
    if m:
        return m
    tile, tint, moss_amt, lich_amt = STYLES[style]
    m = bpy.data.materials.new(nm)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bs.outputs[0], out.inputs[0])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    uv = nt.nodes.new("ShaderNodeUVMap")
    def tex(path, data, coords, box=True, scale=1.0):
        im = _img(path, data)
        if im is None:
            return None
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        if box:
            t.projection = "BOX"
            t.projection_blend = 0.3
            vm = nt.nodes.new("ShaderNodeVectorMath")
            vm.operation = "SCALE"
            vm.inputs["Scale"].default_value = scale
            nt.links.new(coords, vm.inputs[0])
            nt.links.new(vm.outputs[0], t.inputs[0])
        else:
            nt.links.new(coords, t.inputs[0])
        return t
    def mix(a, b, f, mode="MIX"):
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = mode
        for i, (sock, x) in enumerate(((mx.inputs[0], f), (mx.inputs[6], a), (mx.inputs[7], b))):
            if isinstance(x, (int, float)):
                sock.default_value = x
            elif isinstance(x, tuple):
                sock.default_value = (*x, 1.0)
            else:
                nt.links.new(x, sock)
        return mx.outputs[2]
    def mth(op, a, b=None):
        x = nt.nodes.new("ShaderNodeMath")
        x.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                x.inputs[i].default_value = v
            else:
                nt.links.new(v, x.inputs[i])
        return x.outputs[0]
    an = tex(os.path.join(OUT, fam + "_n.png"), True, uv.outputs[0], box=False)
    am = tex(os.path.join(OUT, fam + "_m.png"), True, uv.outputs[0], box=False)
    ta = tex(os.path.join(TEX, "rk_%s_albedo.png" % tile), False, tc.outputs["Object"], scale=0.45)
    td = tex(os.path.join(TEX, "rk_%s_detail.png" % tile), True, tc.outputs["Object"], scale=0.45)
    tm = tex(os.path.join(TEX, "rk_moss_albedo.png"), False, tc.outputs["Object"], scale=0.9)
    col = ta.outputs["Color"] if ta else (0.3, 0.31, 0.34)
    col = mix(col, tint, 1.0, "MULTIPLY")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sepn = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Normal"], sepn.inputs[0])
    if an and am:
        sn = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(an.outputs["Color"], sn.inputs[0])
        smk = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(am.outputs["Color"], smk.inputs[0])
        ao, cav = smk.outputs[0], smk.outputs[1]
        mossm = smk.outputs[2]
        tone = sn.outputs[2]
        col = mix(col, mth("MULTIPLY", tone, 1.05), 1.0, "MULTIPLY")
        # cavity: grime in the cracks, worn pale arrises
        col = mix(col, mth("ADD", mth("MULTIPLY", cav, 0.7), 0.6), 1.0, "MULTIPLY")
        # lichen: world patches, as the game draws them (procedural; the bake carries none)
        ln = nt.nodes.new("ShaderNodeTexNoise")
        ln.inputs["Scale"].default_value = 2.3
        ln.inputs["Detail"].default_value = 3.0
        nt.links.new(tc.outputs["Object"], ln.inputs["Vector"])
        lich = mth("MULTIPLY", mth("MULTIPLY", mth("SUBTRACT", mth("MULTIPLY", ln.outputs["Fac"], 12.5), 7.6), 1.0),
                   lich_amt)
        lich = mth("MINIMUM", mth("MAXIMUM", lich, 0.0), 0.85)
        col = mix(col, LICHEN, lich)
        up = mth("ADD", sepn.outputs["Z"], -0.35)
        mf = mth("MAXIMUM", mth("MULTIPLY", mossm, moss_amt), mth("MULTIPLY", mth("MULTIPLY", up, 1.6), moss_amt * 0.5))
        mf = mth("MINIMUM", mf, 1.0)
        mcol = tm.outputs["Color"] if tm else MOSS
        col = mix(col, mcol, mf)
        col = mix(col, mth("ADD", mth("MULTIPLY", ao, 0.75), 0.25), 1.0, "MULTIPLY")
        # normal: RG -> rebuild Z
        cx = nt.nodes.new("ShaderNodeCombineXYZ")
        r2 = mth("SUBTRACT", mth("MULTIPLY", sn.outputs[0], 2.0), 1.0)
        g2 = mth("SUBTRACT", mth("MULTIPLY", sn.outputs[1], 2.0), 1.0)
        z = mth("SQRT", mth("MAXIMUM", mth("SUBTRACT", 1.0, mth("ADD", mth("MULTIPLY", r2, r2), mth("MULTIPLY", g2, g2))), 0.0))
        nt.links.new(sn.outputs[0], cx.inputs[0])
        nt.links.new(sn.outputs[1], cx.inputs[1])
        nt.links.new(mth("ADD", mth("MULTIPLY", z, 0.5), 0.5), cx.inputs[2])
        nm_ = nt.nodes.new("ShaderNodeNormalMap")
        nm_.uv_map = "UVMap"
        nt.links.new(cx.outputs[0], nm_.inputs["Color"])
        nrm = nm_.outputs["Normal"]
        if td:
            bump = nt.nodes.new("ShaderNodeBump")
            bump.inputs["Strength"].default_value = 0.35
            bump.inputs["Distance"].default_value = 0.004
            nt.links.new(td.outputs["Alpha"], bump.inputs["Height"])
            nt.links.new(nrm, bump.inputs["Normal"])
            nrm = bump.outputs["Normal"]
        nt.links.new(nrm, bs.inputs["Normal"])
        rough = mth("ADD", 0.72, mth("MULTIPLY", mf, 0.15))
        nt.links.new(rough, bs.inputs["Roughness"])
    nt.links.new(col, bs.inputs["Base Color"])
    if style == "ash" and am:
        # live cracks: the deepest cavities glow, banked
        glow = mth("MULTIPLY", mth("POWER", mth("SUBTRACT", 1.0, mth("MINIMUM", mth("MULTIPLY", cav, 2.2), 1.0)), 3.0), 0.6)
        nt.links.new(glow, bs.inputs["Emission Strength"])
        bs.inputs["Emission Color"].default_value = (0.78, 0.17, 0.035, 1)
    return m


def frame(scn, objs, view=(0.12, -1.0, 0.38), lens=50, pad=1.1, res=1280, aspect=0.5625):
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    pts = [Vector((p.x, p.y, max(p.z, 0.0))) for p in pts]          # the buried skirt is not framed
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (lo + hi) / 2
    rad = (hi - lo).length * 0.5 * pad
    cam = bpy.data.objects.get("RV_Cam") or bpy.data.objects.new("RV_Cam", bpy.data.cameras.new("RV_Cam"))
    if cam.name not in scn.collection.objects:
        scn.collection.objects.link(cam)
    scn.camera = cam
    cam.data.lens = lens
    hfov = 2 * math.atan(18.0 / lens)
    dist = rad / math.tan(hfov / 2) * 1.0
    d = Vector(view).normalized()
    cam.location = ctr + d * dist
    cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
    scn.render.resolution_x = res
    scn.render.resolution_y = int(res * aspect)
    cam.data.clip_end = 500
    return ctr, dist


def ground(scn, size, z=0.0):
    me = bpy.data.meshes.new("RV_ground")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=size)
    bm.to_mesh(me)
    bm.free()
    g = bpy.data.objects.new("RV_ground", me)
    scn.collection.objects.link(g)
    g.location.z = z
    m = bpy.data.materials.new("RV_ground")
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.6
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (0.018, 0.03, 0.016, 1)
    ramp.color_ramp.elements[1].color = (0.05, 0.035, 0.02, 1)
    nt.links.new(nz.outputs["Fac"], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.95
    me.materials.append(m)
    return g


def stage_render(fam, out_dir, res, only):
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=os.path.join(SRC, fam + ".blend"))
    scn = bpy.context.scene
    meta = json.load(open(os.path.join(SRC, fam + "_build.json")))
    names = [n for n in meta if not only or n in only]
    for o in bpy.data.objects:
        o.hide_render = True
    styles = {"stones": ["granite", "mossy", "ash"], "boulders": ["granite", "mossy", "ash"], "slabs": ["granite", "mossy"],
              "cliffs": ["granite", "mossy"], "basalt": ["basalt"], "cairns": ["granite", "mossy"]}[fam]
    fire = night(scn)
    gap = {"stones": 0.35, "boulders": 0.9, "slabs": 0.8, "cliffs": 1.5, "basalt": 1.0, "cairns": 0.5}[fam]
    # 1 clay lineup of the highs, 2 the game meshes (LOD0) per style, 3 LOD0/1/2 of two variants, 4 in context
    def lineup(prefix, mat, row_y=0.0):
        objs = []
        x = 0.0
        for vn in names:
            o = bpy.data.objects[prefix + vn]
            o.hide_render = False
            w = meta[vn]["ext"][0]
            o.location = (x + w * 0.5, row_y, 0)
            x += w + gap
            o.data.materials.clear()
            o.data.materials.append(mat)
            objs.append(o)
        for o in objs:
            o.location.x -= x * 0.5
        return objs
    g = ground(scn, 400)
    shots = []
    objs = lineup("H_", clay())
    ctr, dist = frame(scn, objs, res=res)
    fire.location = ctr + Vector((-dist * 0.25, -dist * 0.35, dist * 0.05))
    fire.data.energy = 30 * dist * dist / 10
    scn.render.filepath = os.path.join(out_dir, "%s_1_clay.png" % fam)
    bpy.ops.render.render(write_still=True)
    shots.append(scn.render.filepath)
    for o in objs:
        o.hide_render = True
    if "--clay" in __import__("sys").argv:
        print("ROCKS renders", shots)
        return
    for st in styles:
        objs = lineup("L0_", game_material(fam, st))
        ctr, dist = frame(scn, objs, res=res)
        scn.render.filepath = os.path.join(out_dir, "%s_2_game_%s.png" % (fam, st))
        bpy.ops.render.render(write_still=True)
        shots.append(scn.render.filepath)
        for o in objs:
            o.hide_render = True
    # close-up of the first two variants (full size: the bake and the tiles together)
    for vn in names[:2]:
        o = bpy.data.objects["L0_" + vn]
        o.hide_render = False
        o.location = (0, 0, 0)
        o.data.materials.clear()
        o.data.materials.append(game_material(fam, styles[0]))
        ctr, dist = frame(scn, [o], view=(0.7, -1.0, 0.35), res=res, pad=0.9)
        fire.location = ctr + Vector((-dist * 0.5, -dist * 0.4, dist * 0.1))
        fire.data.energy = 20 * dist * dist
        scn.render.filepath = os.path.join(out_dir, "%s_3_close_%s.png" % (fam, vn))
        bpy.ops.render.render(write_still=True)
        shots.append(scn.render.filepath)
        o.hide_render = True
    print("ROCKS renders", shots)
