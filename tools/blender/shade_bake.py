"""The Hollow One's game meshes and bakes (stages of tools/blender/shade_aaa.py):

  game                UVs packed per texture set (head, limb, cloth), UV2 (around, hem) on the cloth, the hood's void,
                      LOD1 (50%) and LOD2 (20%) as decimated copies on the same rig
  bake --set S        CPU Cycles bakes at 2K, high -> low: tangent normal, AO, and a data pass (pointiness, the glow mask
                      and engraving from the highs' `dat` colour; for the cloth its (around, hem) from the lows); then the
                      smart materials below compose albedo (+ tear alpha on the cloth), ORM and emission in numpy:
                      art/models/aaa/shade/shade_<set>_{albedo,normal,orm,emit}.png
"""
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector

import shade_aaa as A
import shade_forms as F
from shade_stages import _attr

SETS = {
    "head": ["Mask", "Jaw", "TeethUp", "TeethLow", "CrownIron", "CrownRivets", "CrownBone"],
    "limb": ["ArmL", "ArmR"] + ["Shard_%d" % i for i in range(F.HALO_N)],
    "cloth": ["Robe", "Mantle", "Stole", "Hood", "Liripipe"] + ["Strip_%d" % i for i in range(6)],
}
SET_MAT = {"head": "SH_HeadSet", "limb": "SH_LimbSet", "cloth": "SH_ClothSet"}
GLOWS = {"Eyes": "SH_EyeGlow", "Void": "SH_Void"}
UV_WEIGHT = {"Mask": 1.9, "Jaw": 1.2, "CrownIron": 1.1, "CrownRivets": 0.5, "Robe": 0.85, "Hood": 1.15, "Stole": 1.2,
             "ArmL": 1.0, "ArmR": 1.0, **{"Strip_%d" % i: 2.6 for i in range(6)}}     # the strips' script needs texels
LODS = (0.5, 0.2)
NO_LOD = ("Shard_", "Eyes", "Void", "CrownRivets", "TeethUp", "TeethLow")
SIZE = 2048

# -------------------------------------------------------------------------------------------------------------- game


def _void():
    """The black inside the hood behind the mask: it swallows light (an unshaded black in game)."""
    bm = bmesh.new()
    r = bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=1.0)
    bmesh.ops.scale(bm, vec=(0.34, 0.36, 0.42), verts=r["verts"])
    bmesh.ops.translate(bm, verts=r["verts"], vec=F.HOOD_C + Vector((0, 0.02, -0.04)))
    old = bpy.data.objects.get("SH_Void")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new("SH_Void")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("SH_Void", me)
    A.coll("SH_Low").objects.link(o)
    A.rigid(o, "Head")
    A.bind(o, bpy.data.objects["UmbralHumanoid"])
    return o


def _sel(objs):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def _pack(objs, margin=0.004):
    for o in objs:
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
            _sel([o])
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=1.1, island_margin=0.01)
            bpy.ops.object.mode_set(mode="OBJECT")
        o.data.uv_layers.active = o.data.uv_layers["UVMap"]
    _sel(objs)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    # texel priority: what is seen up close gets more of the sheet (the mask's face), what hides gets less
    for o in objs:
        if o.name == "SH_Mask" and not o.data.get("back_shrunk"):     # the mask's back (in the hood's void) is never seen
            uv = o.data.uv_layers["UVMap"].data
            back = [li for p in o.data.polygons if p.normal.y > 0.2 for li in p.loop_indices]
            if back:
                c = sum((uv[li].uv for li in back), Vector((0, 0))) / len(back)
                for li in back:
                    uv[li].uv = c + (uv[li].uv - c) * 0.12
                o.data["back_shrunk"] = True
        w = UV_WEIGHT.get(o.name[3:], 1.0)
        if abs(w - 1.0) < 1e-3:
            continue
        uv = o.data.uv_layers["UVMap"].data
        a = np.empty(len(uv) * 2, np.float32)
        uv.foreach_get("uv", a)
        uv.foreach_set("uv", a * w)
    _sel(objs)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")


def _face_out(o, hood=False, mask=False):
    """Turn a sheet's faces to face out from the body (the game culls back faces of bone and darkens the inside of the
    cloth, the void it wraps, by FRONT_FACING); several sheets are built facing in. The mask: its face must look forward."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.normal_update()
    score = 0.0
    if mask:                    # a closed shell (solidified with its rim): every face out
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
        return
    for f in bm.faces:
        c = f.calc_center_median()
        ax = Vector((F.HOOD_C.x, c.y, F.HOOD_C.z)) if hood else Vector((0.0, 0.05, c.z))
        score += f.normal.dot(c - ax) * f.calc_area()
    if score < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        print("SHADE faces turned out:", o.name)
    bm.free()
    o.data.update()


def _uv2(o, nm):
    """UV2 = (around, hem) for the cloth shader: 0 at the collar .. 1 at the hem (the hood: 0, its tail: along it)."""
    me = o.data
    uv2 = me.uv_layers.get("UV2") or me.uv_layers.new(name="UV2")
    n = len(me.vertices)
    if "gt" in me.attributes:
        gt, ga = _attr(o, "gt"), _attr(o, "ga")
    else:
        gt = np.zeros(n)
        ga = np.zeros(n)
        if nm == "Liripipe":
            P, _ = F.co_nrm(o)
            z = P[:, 2]
            gt = np.clip((z.max() - z) / max(z.max() - z.min(), 1e-3), 0, 1) * 0.95
            ga = (np.arctan2(P[:, 0], P[:, 1]) / (2 * np.pi)) % 1.0
        for nmx, arr in (("ga", ga), ("gt", gt)):
            at = me.attributes.new(nmx, "FLOAT", "POINT")
            at.data.foreach_set("value", np.asarray(arr, np.float32))
    for poly in me.polygons:
        for li, vi in zip(poly.loop_indices, poly.vertices):
            uv2.data[li].uv = (float(ga[vi]), float(gt[vi]))
    me.uv_layers.active = me.uv_layers["UVMap"]


def stage_game(o):
    bpy.ops.wm.open_mainfile(filepath=A.BLEND)
    for nm in list(bpy.data.objects.keys()):
        if "_LOD" in nm:
            bpy.data.objects.remove(bpy.data.objects[nm], do_unlink=True)
    _void()
    for p in SETS["cloth"] + SETS["head"] + SETS["limb"] + ["Eyes", "Void"]:
        for pre in ("SH_", "HI_"):
            if bpy.data.objects.get(pre + p):
                _face_out(bpy.data.objects[pre + p], p == "Hood", p not in SETS["cloth"])
    for st, parts in SETS.items():
        objs = [bpy.data.objects["SH_" + p] for p in parts]
        for ob in objs:
            for m in list(ob.modifiers):
                if m.type == "COLLISION":
                    ob.modifiers.remove(m)
        _pack(objs, 0.003 if st != "cloth" else 0.002)
        if st == "cloth":
            for p, ob in zip(parts, objs):
                _uv2(ob, p)
    tris = {0: 0, 1: 0, 2: 0}
    per = {}
    low = A.coll("SH_Low")
    for ob in list(low.objects):
        if ob.type != "MESH":
            continue
        n0 = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        per[ob.name] = n0
        tris[0] += n0
        if any(k in ob.name for k in NO_LOD):
            tris[1] += n0
            tris[2] += n0
            continue
        for li, ratio in enumerate(LODS, 1):
            c = ob.copy()
            c.data = ob.data.copy()
            c.name = c.data.name = ob.name + "_LOD%d" % li
            low.objects.link(c)
            mods = [(m.name, m.object) for m in c.modifiers if m.type == "ARMATURE"]
            for m in list(c.modifiers):
                c.modifiers.remove(m)
            dec = c.modifiers.new("dec", "DECIMATE")
            dec.ratio = ratio
            dec.use_collapse_triangulate = True
            F.apply_mod(c, dec)
            for nm, ob_ in mods:
                am = c.modifiers.new(nm, "ARMATURE")
                am.object = ob_
            tris[li] += sum(len(p.vertices) - 2 for p in c.data.polygons)
    print("SHADE tris LOD0 %d LOD1 %d LOD2 %d" % (tris[0], tris[1], tris[2]))
    print("SHADE tris per part", sorted(per.items(), key=lambda kv: -kv[1]))
    bpy.data.scenes[0]["shade_tris"] = str(tris)
    bpy.ops.wm.save_as_mainfile(filepath=A.BLEND)

# -------------------------------------------------------------------------------------------------------------- bake


def _img(name, size, data=True, float_=False):
    im = bpy.data.images.get(name)
    if im:
        bpy.data.images.remove(im)
    return bpy.data.images.new(name, size, size, alpha=False, is_data=data, float_buffer=float_)


def _target_mat(name, img):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = img
    nt.nodes.active = tx
    return m


def _emit_mat(name, img=None, color=None, attrs=None, data_high=False):
    """An emission material for data bakes: a flat colour, (attr0, attr1, b) from float attributes, or (pointiness,
    dat.r, dat.g) on a high. With img, the image node the bake writes into is the active node."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs[0])
    if color is not None:
        em.inputs[0].default_value = (*color, 1)
    else:
        comb = nt.nodes.new("ShaderNodeCombineColor")
        nt.links.new(comb.outputs[0], em.inputs[0])
        if attrs:
            for i, nm in enumerate(attrs[:2]):
                at = nt.nodes.new("ShaderNodeAttribute")
                at.attribute_name = nm
                nt.links.new(at.outputs["Fac"], comb.inputs[i])
            comb.inputs[2].default_value = attrs[2]
        elif data_high:
            geo = nt.nodes.new("ShaderNodeNewGeometry")
            nt.links.new(geo.outputs["Pointiness"], comb.inputs[0])
            at = nt.nodes.new("ShaderNodeAttribute")
            at.attribute_name = "dat"
            sep = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(at.outputs["Color"], sep.inputs[0])
            nt.links.new(sep.outputs[0], comb.inputs[1])
            nt.links.new(sep.outputs[1], comb.inputs[2])
    if img is not None:
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = img
        nt.nodes.active = tx
    return m


def _px(im):
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(im.size[1], im.size[0], 4)


def _save(arr, path, srgb=False, alpha=False):
    h, w = arr.shape[:2]
    if arr.shape[2] == 3:
        arr = np.concatenate([arr, np.ones((h, w, 1), np.float32)], axis=2)
    im = bpy.data.images.new("OUT_" + os.path.basename(path), w, h, alpha=alpha, is_data=not srgb)
    if srgb:
        im.colorspace_settings.name = "sRGB"
    im.pixels.foreach_set(np.clip(arr, 0, 1).astype(np.float32).ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)


def _swap(lo, mat):
    saved = [s.material for s in lo.material_slots]
    lo.data.materials.clear()
    lo.data.materials.append(mat)
    return saved


def _restore(lo, saved):
    lo.data.materials.clear()
    for m in saved:
        lo.data.materials.append(m)


def _only(objs):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[-1]


def _bake_pass(pairs, img, kind, samples=1, cage=0.02, ray=0.06, src_mats=None):
    """Selected-to-active: each (high, low) pair into one image (cleared on the first)."""
    bpy.context.scene.cycles.samples = samples
    tmat = _target_mat("BKT_" + img.name, img)
    for i, (src, tgt) in enumerate(pairs):
        lo = bpy.data.objects[tgt]
        hi = bpy.data.objects[src]
        saved = _swap(lo, tmat)
        if src_mats is not None:
            _swap(hi, src_mats[i])
        _only([hi, lo])
        kw = dict(type=kind, margin=8, use_clear=(i == 0), use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=ray)
        if kind == "NORMAL":
            kw["normal_space"] = "TANGENT"
        bpy.ops.object.bake(**kw)
        _restore(lo, saved)


def _bake_self(objs, img, mats):
    """Each low bakes its own emission (no rays) into one image."""
    bpy.context.scene.cycles.samples = 1
    for i, (lo, m) in enumerate(zip(objs, mats)):
        saved = _swap(lo, m)
        _only([lo])
        bpy.ops.object.bake(type="EMIT", margin=8, use_clear=(i == 0))
        _restore(lo, saved)


def _pid_of(set_name, nm):
    if set_name == "head":
        return {"Mask": 0, "Jaw": 1, "TeethUp": 2, "TeethLow": 2, "CrownIron": 3, "CrownRivets": 4, "CrownBone": 5}[nm]
    if set_name == "limb":
        if nm.startswith("Shard_"):
            return 1 if bpy.data.objects["SH_" + nm].get("glass", True) else 2
        return 0
    if nm.startswith("Strip"):
        return 5 + int(nm.split("_")[-1])
    return {"Robe": 0, "Mantle": 1, "Stole": 2, "Hood": 3, "Liripipe": 4}[nm]


def _mask_engraving(hi):
    P, N = F.co_nrm(hi)
    u = (P[:, 0] - F.MASK_C.x) / F.MASK_W
    v = np.where(P[:, 2] > F.MASK_C.z, (P[:, 2] - F.MASK_C.z) / F.MASK_T, (P[:, 2] - F.MASK_C.z) / F.MASK_B)
    UVp = np.stack([u, v], axis=1)
    eng = np.zeros(len(P))
    for sx in (-1, 1):
        for off in (-0.05, 0.03):
            pts = [np.array((sx * (0.36 + off), -0.2)), np.array((sx * (0.38 + off * 1.3), -0.45)),
                   np.array((sx * (0.33 + off * 1.6), -0.7)), np.array((sx * (0.3 + off * 2), -0.9))]
            eng = np.maximum(eng, np.exp(-(F._uvdist(UVp, pts) / 0.02) ** 2))
    return eng * (N[:, 1] < 0.1)


def _dat_on_highs(parts):
    """Every high carries `dat`: R the glow mask (cracks), G the engraving (mask) or the distance down the arm."""
    J = F.joints()
    for nm in parts:
        hi = bpy.data.objects.get("HI_" + nm)
        if hi is None:
            continue
        me = hi.data
        n = len(me.vertices)
        C = np.zeros((n, 4), np.float32)
        C[:, 3] = 1
        crack = me.color_attributes.get("crack")
        if crack is not None:
            a = np.empty(n * 4, np.float32)
            crack.data.foreach_get("color", a)
            C[:, 0] = a.reshape(-1, 4)[:, 0]
        if nm == "Mask":
            C[:, 1] = _mask_engraving(hi)
        if nm.startswith("Arm"):
            P, _ = F.co_nrm(hi)
            s = "Left" if nm.endswith("L") else "Right"
            C[:, 1] = np.clip(np.linalg.norm(P - np.array(J[s + "UpperArm"][0]), axis=1) / 3.0, 0, 1)
        cur = me.color_attributes.get("dat") or me.color_attributes.new(name="dat", type="FLOAT_COLOR", domain="POINT")
        cur.data.foreach_set("color", C.ravel())


def stage_bake(o):
    set_name = o.get("set", "head")
    bpy.ops.wm.open_mainfile(filepath=A.BLEND)
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.use_denoising = False
    scn.render.bake.margin_type = "EXTEND"
    parts = SETS[set_name]
    arm = bpy.data.objects["UmbralHumanoid"]
    arm.data.pose_position = "REST"     # the lows are skinned: bake them where the (unposed) highs are, whatever the clips say
    for c in bpy.data.collections:
        c.hide_render = c.name == "SH_Proxy"
    for ob in bpy.data.objects:
        if ob.type != "MESH":
            continue
        ob.hide_set(False)
        is_hi = ob.name.startswith("HI_")
        mine = ob.name[3:] in parts and ob.name.startswith("SH_")
        ob.hide_render = not ((is_hi or ob.name.startswith("SH_")) and ob.name[3:] in parts)    # this set only: a local AO
        mine = mine or is_hi and ob.name[3:] in parts
        for k in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_shadow", "visible_transmission", "visible_volume_scatter"):
            setattr(ob, k, True)        # (turning a target's rays off makes Cycles' selected-to-active bake miss everything)
    _dat_on_highs(parts)
    pairs = [(("HI_" + nm) if bpy.data.objects.get("HI_" + nm) else ("SH_" + nm), "SH_" + nm) for nm in parts]
    for src, tgt in pairs:
        if src == tgt:
            raise SystemExit("no high for " + tgt)
    os.makedirs(A.TEX, exist_ok=True)
    cage, ray = (0.03, 0.08) if set_name == "cloth" else (0.015, 0.04)
    nrm = _img("BK_%s_normal" % set_name, SIZE)
    _bake_pass(pairs, nrm, "NORMAL", 1, cage, ray)
    NB = _px(nrm)
    ao = _img("BK_%s_ao" % set_name, SIZE)
    _bake_pass(pairs, ao, "AO", 24, cage, ray)
    AO = _px(ao)[..., 0]
    dat = _img("BK_%s_dat" % set_name, SIZE, float_=True)
    lows = [bpy.data.objects[t] for _, t in pairs]
    if set_name == "cloth":
        _bake_self(lows, dat, [_emit_mat("BKD_c%d" % i, dat, attrs=("ga", "gt", 0.0)) for i in range(len(lows))])
    else:
        _bake_pass(pairs, dat, "EMIT", 1, cage, ray, src_mats=[_emit_mat("BKD_h%d" % i, data_high=True) for i in range(len(pairs))])
    D = _px(dat)
    pidimg = _img("BK_%s_pid" % set_name, SIZE)
    _bake_self(lows, pidimg, [_emit_mat("BKP_%d" % i, pidimg, color=((_pid_of(set_name, nm) + 0.5) / 32.0, 0, 0))
                              for i, nm in enumerate(parts)])
    pid = np.floor(_px(pidimg)[..., 0] * 32.0).astype(int)
    dbg = o.get("debug")
    if dbg:        # the raw passes, to judge a bake that came out wrong
        _save(np.stack([AO] * 3, -1), os.path.join(dbg, "shade_%s_ao.png" % set_name))
        _save(D[..., :3], os.path.join(dbg, "shade_%s_dat.png" % set_name))
        _save(np.stack([pid / 16.0] * 3, -1), os.path.join(dbg, "shade_%s_pid.png" % set_name))
        print("SHADE dbg AO mean %.3f dat mean %s pid set %s" % (float(AO.mean()), D[..., :3].reshape(-1, 3).mean(0).round(3), sorted(set(pid.ravel().tolist()))[:12]))
    if set_name == "cloth":
        alb, orm = cloth_material(D, AO, pid)
        alb[..., :3], NB = scan_cloth(alb[..., :3], NB, D, pid)
        _save(alb, os.path.join(A.TEX, "shade_cloth_albedo.png"), srgb=True, alpha=True)
        _save(orm, os.path.join(A.TEX, "shade_cloth_orm.png"))
    else:
        alb, orm, emi = (head_material if set_name == "head" else limb_material)(D, AO, pid)
        alb, NB = scan_hard(set_name, alb, NB, pid)
        _save(alb, os.path.join(A.TEX, "shade_%s_albedo.png" % set_name), srgb=True)
        _save(orm, os.path.join(A.TEX, "shade_%s_orm.png" % set_name))
        _save(emi, os.path.join(A.TEX, "shade_%s_emit.png" % set_name), srgb=True)
    _save(NB, os.path.join(A.TEX, "shade_%s_normal.png" % set_name))
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            for k in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_shadow", "visible_transmission", "visible_volume_scatter"):
                setattr(ob, k, True)
    arm.data.pose_position = "POSE"
    bpy.ops.wm.save_as_mainfile(filepath=A.BLEND)
    print("SHADE baked", set_name)

# ------------------------------------------------------------------- CC0 scans (ambientCG via the lead; Poly Haven in the repo)
# art/blender/textures/SOURCES.txt: caban (wool), rough_linen, brown_leather, beige_wall_001 (CC0, Poly Haven, 4 Nov). Their
# luminance breaks up the smart materials' colour and their normals are blended (UDN) into the baked normals, tiled in metres
# on the cloth and in UV on the hard parts. Only the baked results ship.

SCANS = os.path.join(A.ROOT, "art", "blender", "textures")
# ambientCG CC0 sets (Luke approved the download; the lead fetched them; they stay outside the repo): SHADE_CC0 or the session's
# scratch folder. Without them the bake falls back to the repo's Poly Haven scans (FALLBACK).
CC0 = os.environ.get("SHADE_CC0", "/private/tmp/claude-501/-Users-luke-UmbralReaches/62c6c176-8ed0-4189-bf20-cc282a66d105/scratchpad/cc0")
FALLBACK = {"acg:Fabric085": "caban", "acg:Fabric083": "caban", "acg:Fabric030": "rough_linen", "acg:Fabric019": "rough_linen",
            "acg:Leather008": "brown_leather", "acg:Plaster001": "beige_wall_001", "acg:Metal055A": None}
_SCAN_CACHE = {}


def scan(name):
    """(luminance normalised to mean 1, tangent normal in -1..1) of a scanned set, 2K; "acg:<Set>" is an ambientCG set."""
    if name in _SCAN_CACHE:
        return _SCAN_CACHE[name]
    if name.startswith("acg:"):
        st = name[4:]
        col = os.path.join(CC0, st, "%s_2K-JPG_Color.jpg" % st)
        nor = os.path.join(CC0, st, "%s_2K-JPG_NormalGL.jpg" % st)
        if not (os.path.exists(col) and os.path.exists(nor)):
            fb = FALLBACK.get(name)
            print("SHADE scan %s missing, fallback %s" % (name, fb))
            _SCAN_CACHE[name] = scan(fb) if fb else None
            return _SCAN_CACHE[name]
    else:
        diff = "albedo" if name == "brown_leather" else "diff"
        col = os.path.join(SCANS, "%s_%s_2k.jpg" % (name, diff))
        nor = os.path.join(SCANS, "%s_nor_gl_2k.jpg" % name)
    im = bpy.data.images.load(col)
    c = _px(im)
    lum = c[..., 0] * 0.3 + c[..., 1] * 0.59 + c[..., 2] * 0.11
    lum = lum / max(float(lum.mean()), 1e-4)
    im2 = bpy.data.images.load(nor)
    im2.colorspace_settings.name = "Non-Color"
    n = _px(im2)[..., :3] * 2.0 - 1.0
    _SCAN_CACHE[name] = (lum.astype(np.float32), n.astype(np.float32))
    return _SCAN_CACHE[name]


def _tile(arr, u, v):
    h, w = arr.shape[:2]
    iu = (np.floor(u * w).astype(np.int64)) % w
    iv = (np.floor(v * h).astype(np.int64)) % h
    return arr[iv, iu]


def _udn(NB, nd, sel, k):
    """Blend a detail normal (-1..1) into the baked tangent normal (0..1 encoded) where `sel`, by strength k."""
    nb = NB[..., :3] * 2.0 - 1.0
    x = nb[..., 0] + np.where(sel, nd[..., 0] * k, 0.0)
    y = nb[..., 1] + np.where(sel, nd[..., 1] * k, 0.0)
    z = nb[..., 2]
    ln = np.sqrt(x * x + y * y + z * z) + 1e-6
    out = NB.copy()
    out[..., 0] = (x / ln) * 0.5 + 0.5
    out[..., 1] = (y / ln) * 0.5 + 0.5
    out[..., 2] = (z / ln) * 0.5 + 0.5
    return out


def scan_hard(set_name, alb, NB, pid):
    x, y = _grid()
    if set_name == "head":
        # bone (no bone scan exists): the plaster's pits and patina, the skin-leather's micro pores, under the carved cracks
        bone = (pid == 0) | (pid == 1) | (pid == 2) | (pid == 5)
        lum, nd = scan("acg:Plaster001")
        l = _tile(lum, x * 5.0, y * 5.0)
        alb = np.where(bone[..., None], alb * (0.72 + 0.28 * np.clip(l, 0.4, 1.6))[..., None], alb)
        NB = _udn(NB, _tile(nd, x * 5.0, y * 5.0), bone, 0.3)
        lum2, nd2 = scan("acg:Leather008")
        NB = _udn(NB, _tile(nd2, x * 14.0, y * 14.0), bone, 0.2)
        iron = (pid == 3) | (pid == 4)
        sc = scan("acg:Metal055A")
        if sc is not None:                              # forged iron: hammer marks and pits
            lum3, nd3 = sc
            l3 = _tile(lum3, x * 4.0, y * 4.0)
            alb = np.where(iron[..., None], alb * (0.6 + 0.4 * np.clip(l3, 0.3, 1.8))[..., None], alb)
            NB = _udn(NB, _tile(nd3, x * 4.0, y * 4.0), iron, 0.6)
    else:                                               # skin: pores and creases
        lum, nd = scan("acg:Leather008")
        skin = pid == 0
        l = _tile(lum, x * 17.0, y * 17.0)                  # fine pores, not a tiled grid (x9 read as scales)
        alb = np.where(skin[..., None], alb * (0.88 + 0.12 * np.clip(l, 0.4, 1.6))[..., None], alb)
        NB = _udn(NB, _tile(nd, x * 17.0, y * 17.0), skin, 0.3)
    return alb, NB


def scan_cloth(alb, NB, D, pid):
    """Wool (caban) on the robe, the mantle, the hood and its tail; linen on the stole and the strips; tiled in metres."""
    out = alb.copy()
    ga, gt = D[..., 0], D[..., 1]
    for p in range(0, 12):
        sel = pid == p
        if not sel.any():
            continue
        circ, length = (CLOTH[p][7], CLOTH[p][8]) if p in CLOTH else (0.1, 1.6)
        name, size, k = {0: ("acg:Fabric085", 0.45, 0.6), 1: ("acg:Fabric083", 0.5, 0.65), 2: ("acg:Fabric019", 0.35, 0.5),
                         3: ("acg:Fabric085", 0.4, 0.55), 4: ("acg:Fabric085", 0.4, 0.55)}.get(p, ("acg:Fabric030", 0.25, 0.45))
        lum, nd = scan(name)
        u = ga * circ / size
        v = gt * length / size
        l = _tile(lum, u, v)
        out = np.where(sel[..., None], out * (0.7 + 0.3 * np.clip(l, 0.4, 1.6))[..., None], out)
        NB = _udn(NB, _tile(nd, u, v), sel, k)
    return out, NB


# ---------------------------------------------------------------------------------------------- smart materials (numpy)


def vnoise(x, y, seed=0.0):
    xi = np.floor(x)
    yi = np.floor(y)
    fx = x - xi
    fy = y - yi
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)

    def h(a, b):
        return (np.sin(a * 127.1 + b * 311.7 + seed * 74.7) * 43758.5453) % 1.0
    return (h(xi, yi) * (1 - fx) + h(xi + 1, yi) * fx) * (1 - fy) + (h(xi, yi + 1) * (1 - fx) + h(xi + 1, yi + 1) * fx) * fy


def fbm(x, y, seed=0.0, octaves=4):
    s = 0.0
    a = 1.0
    f = 1.0
    tot = 0.0
    for i in range(octaves):
        s = s + a * vnoise(x * f, y * f, seed + i * 3.1)
        tot += a
        a *= 0.5
        f *= 2.03
    return s / tot


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mixc(a, b, t):
    t = np.asarray(t, np.float32)[..., None]
    return np.asarray(a, np.float32) * (1 - t) + np.asarray(b, np.float32) * t


def _grid(n=SIZE):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32) / n
    return x, y


def head_material(D, AO, pid):
    """Bone (the mask, the jaw, the teeth, the crown's tines) and blackened iron (the band, its rivets)."""
    x, y = _grid()
    curv = D[..., 0]
    glow = D[..., 1]
    eng = D[..., 2]
    ao = np.clip(AO, 0, 1)
    cav = sm(0.5, 0.3, curv)
    edge = sm(0.52, 0.6, curv)
    n1 = fbm(x * 60, y * 60, 1.0)
    n2 = fbm(x * 220, y * 220, 2.0, 3)
    streak = fbm(x * 300, y * 30, 3.0, 3)
    alb = mixc((0.6, 0.52, 0.39), (0.37, 0.27, 0.16), np.clip(0.45 * n1 + 0.4 * streak - 0.05, 0, 1))
    cav = np.where(pid == 5, cav * 0.35, cav)                                           # the tines' rings: grain, not grooves
    alb = mixc(alb, (0.06, 0.04, 0.035), np.clip(cav * 0.9 + (1 - ao) * 0.95, 0, 1))
    alb = mixc(alb, (0.78, 0.72, 0.62), edge * 0.45)                                   # worn edges polished pale
    alb = mixc(alb, (0.2, 0.02, 0.03), np.clip(eng * 1.3, 0, 1) * 0.85)                # oxblood pigment in the tear-lines
    alb = mixc(alb, (0.03, 0.015, 0.04), np.clip(glow * 1.5, 0, 1) * 0.85)             # the cracks dark under their glow
    alb = alb * (0.88 + 0.24 * n2)[..., None]
    rough = 0.62 - 0.2 * edge + 0.14 * cav + 0.1 * (n2 - 0.5)
    metal = np.zeros_like(rough)
    iron = (pid == 3) | (pid == 4)
    ia = mixc((0.035, 0.032, 0.03), (0.32, 0.31, 0.3), edge * 0.85)
    ia = mixc(ia, (0.16, 0.055, 0.02), np.clip(cav * 1.2 + (1 - ao) * 0.6 + (n1 - 0.5), 0, 1) * 0.7)
    alb = np.where(iron[..., None], ia, alb)
    rough = np.where(iron, 0.5 - 0.22 * edge + 0.3 * cav, rough)
    metal = np.where(iron, np.clip(0.92 - cav * 0.9, 0, 1), metal)
    alb = np.where((pid == 2)[..., None], alb * np.array((1.0, 0.9, 0.72)), alb)       # teeth yellowed
    alb = np.where((pid == 5)[..., None], alb * np.array((0.84, 0.77, 0.68)), alb)     # the crown's bone older
    emi = np.clip(glow * 1.4, 0, 1)[..., None] * np.ones(3, np.float32)
    orm = np.stack([ao, np.clip(rough, 0.05, 1), metal], axis=-1)
    return alb, orm, emi


def limb_material(D, AO, pid):
    """Desiccated grey-violet skin blackening down the fingers to the claws; the halo's dark glass with violet light inside
    and its bone splinters with glowing veins."""
    x, y = _grid()
    curv = D[..., 0]
    nail = np.clip(D[..., 1], 0, 1)
    along = D[..., 2]
    ao = np.clip(AO, 0, 1)
    cav = sm(0.5, 0.3, curv)
    edge = sm(0.52, 0.6, curv)
    n1 = fbm(x * 40, y * 40, 5.0)
    n2 = fbm(x * 160, y * 160, 6.0, 3)
    skin = mixc((0.27, 0.22, 0.24), (0.17, 0.11, 0.17), np.clip(n1 * 1.4 - 0.3, 0, 1))
    skin = mixc(skin, (0.3, 0.28, 0.28), np.clip(n2 - 0.55, 0, 1) * 1.6)
    skin = mixc(skin, (0.03, 0.02, 0.03), np.clip((1 - ao) * 1.1 + cav * 0.6, 0, 1))
    skin = mixc(skin, (0.42, 0.38, 0.36), edge * 0.55)                       # knuckles and bone ridges catch the light
    black = sm(0.86, 0.97, along) * 0.75                 # only the finger ends darken, as if dipped in the void
    alb = mixc(skin, (0.03, 0.02, 0.03), black)
    alb = mixc(alb, (0.06, 0.04, 0.035), sm(0.25, 0.6, nail))   # horn nails, dark and glossy
    rough = 0.62 - 0.25 * black - 0.15 * edge + 0.1 * (n2 - 0.5) - 0.35 * sm(0.25, 0.6, nail)
    metal = np.zeros_like(rough)
    emi = np.zeros_like(alb)
    glass = pid == 1
    alb = np.where(glass[..., None], np.array((0.012, 0.008, 0.018), np.float32), alb)
    rough = np.where(glass, 0.08 + 0.08 * n2, rough)
    gl = 0.35 + 0.65 * sm(0.35, 0.75, fbm(x * 9, y * 9, 9.0, 3))
    emi = np.where(glass[..., None], (gl * (1 - edge * 0.6))[..., None] * np.ones(3, np.float32), emi)
    bshard = pid == 2
    balb = mixc((0.56, 0.48, 0.36), (0.08, 0.05, 0.04), np.clip(cav + (1 - ao), 0, 1))
    alb = np.where(bshard[..., None], balb, alb)
    rough = np.where(bshard, 0.6, rough)
    vein = np.clip(1 - np.abs(fbm(x * 50, y * 50, 11.0) - 0.5) * 18, 0, 1)
    emi = np.where(bshard[..., None], (vein * 0.7)[..., None] * np.ones(3, np.float32), emi)
    orm = np.stack([ao, np.clip(rough, 0.05, 1), metal], axis=-1)
    return alb, orm, emi


# part: (base, alt, embroidery band in hem units or None, tails, tail_from, hem, holes, metres around, metres long)
CLOTH = {
    0: ((0.08, 0.012, 0.022), (0.05, 0.008, 0.018), (0.6, 0.665), 0, 0.0, 0.92, 0.45, 6.5, 3.5),      # robe: oxblood
    1: ((0.026, 0.013, 0.036), (0.042, 0.018, 0.054), (0.66, 0.71), 9, 0.6, 0.96, 0.8, 7.8, 4.3),     # mantle: aubergine
    2: ((0.016, 0.026, 0.065), (0.012, 0.017, 0.045), (0.4, 0.74), 14, 0.76, 0.98, 0.0, 6.8, 0.9),   # stole: sapphire
    3: ((0.02, 0.011, 0.028), (0.03, 0.014, 0.038), None, 0, 0.0, 2.0, 0.12, 3.4, 1.2),               # hood
    4: ((0.022, 0.011, 0.03), (0.035, 0.016, 0.045), None, 0, 0.0, 0.97, 0.0, 0.5, 3.2),              # its tail
}


_GLYPHS = None


def _glyphs():
    """A small runic alphabet: each glyph 2-4 strokes on a 3x4 lattice, a stem in most (seeded, so it is the same script on
    every bake)."""
    global _GLYPHS
    if _GLYPHS is not None:
        return _GLYPHS
    rng = np.random.default_rng(SEED_GLYPHS)
    pts = [(x, y) for x in (0.0, 0.5, 1.0) for y in (0.0, 0.33, 0.67, 1.0)]
    out = []
    for g in range(18):
        strokes = []
        if rng.random() < 0.8:
            sx = (0.0, 0.5, 1.0)[int(rng.integers(0, 3))]
            strokes.append(((sx, 0.0), (sx, 1.0)))
        for _ in range(int(rng.integers(1, 4))):
            a = pts[int(rng.integers(0, len(pts)))]
            b = pts[int(rng.integers(0, len(pts)))]
            if a != b:
                strokes.append((a, b))
        out.append(strokes)
    _GLYPHS = out
    return out


SEED_GLYPHS = 1313


def _script(a_, Y, p):
    """Ink 0..1 of a column of runes down a strip: `a_` across (0..1), Y metres down it."""
    cell_h = 0.085
    row = np.floor(Y / cell_h)
    gy = (Y / cell_h - row) / 0.78                      # the glyph's height, a gap below it
    gx = (a_ - 0.2) / 0.6
    gl = _glyphs()
    gid = (np.abs(np.sin(row * 12.9898 + p * 78.233) * 43758.5453) % 1.0 * len(gl)).astype(int) % len(gl)
    ink = np.zeros(len(a_), np.float32)
    inside = (gy <= 1.0) & (gx >= -0.1) & (gx <= 1.1)
    P2 = np.stack([gx, gy * 1.3], axis=1)
    for g, strokes in enumerate(gl):
        m = inside & (gid == g)
        if not m.any():
            continue
        q = P2[m]
        d = np.full(len(q), 1e9)
        for (ax, ay), (bx, by) in strokes:
            a = np.array((ax, ay * 1.3))
            b = np.array((bx, by * 1.3))
            ab = b - a
            tt = np.clip(((q - a) @ ab) / max(float(ab @ ab), 1e-9), 0, 1)
            d = np.minimum(d, np.linalg.norm(q - (a + tt[:, None] * ab), axis=1))
        ink[m] = np.clip(1.0 - (d - 0.07) / 0.05, 0, 1)
    return ink


def cloth_material(D, AO, pid):
    """Ceremonial cloth rotting from the hem: jewel-dark bases (aubergine mantle, oxblood robe, sapphire stole), a
    tarnished gold-thread lattice band and edge bands, mould and grime toward the hem, AO in the folds; the tears
    (a ragged hem, tails, moth holes) in the alpha. The prayer strips are pale linen with dark glyphs."""
    ga = D[..., 0]
    gt = D[..., 1]
    ao = np.clip(AO, 0, 1)
    h, w = ga.shape
    alb = np.zeros((h, w, 3), np.float32)
    alpha = np.zeros((h, w), np.float32)
    rough = np.full((h, w), 0.92, np.float32)
    metal = np.zeros((h, w), np.float32)
    for p in range(0, 12):
        sel = pid == p
        if not sel.any():
            continue
        t = gt[sel]
        a_ = ga[sel]
        if p >= 5:      # a prayer strip: aged pale linen, a column of hand-written runes in oxblood ink, frayed end
            L = 1.6
            Y = t * L
            n = fbm(a_ * 3.0, Y * 8.0, 20.0 + p)
            base = mixc((0.5, 0.45, 0.35), (0.3, 0.25, 0.17), np.clip(n * 1.3 - 0.35 + t * 0.5, 0, 1))
            ink = _script(a_, Y, p) * (Y > 0.06) * (t < 0.78)
            base = mixc(base, (0.07, 0.015, 0.02), ink * 0.9)
            alb[sel] = base * (0.55 + 0.45 * np.sqrt(ao[sel, None]))
            alpha[sel] = (t < 0.9 + 0.08 * fbm(a_ * 9.0, Y * 2.0, 21.0)).astype(np.float32)
            rough[sel] = 0.95 - 0.45 * ink
            metal[sel] = 0.35 * ink                       # the ink dried with a sheen: it catches the halo's violet
            continue
        base, alt, band, tails, tail_from, hem, holes, circ, length = CLOTH[p]
        X = a_ * circ
        Y = t * length
        n1 = fbm(X * 1.5, Y * 1.5, 40.0 + p)
        n2 = fbm(X * 6, Y * 6, 41.0 + p, 3)
        weave = 0.5 + 0.5 * np.sin(X * 2 * np.pi / 0.012) * np.sin(Y * 2 * np.pi / 0.012)
        c = mixc(base, alt, np.clip(n1 * 1.5 - 0.25, 0, 1))
        c = c * (0.82 + 0.3 * n2 + 0.06 * weave)[..., None]
        r = 0.9 + 0.06 * n2
        mt = np.zeros_like(r)
        if band is not None:
            b0, b1 = band
            inb = sm(b0 - 0.004, b0 + 0.004, t) * (1 - sm(b1 - 0.004, b1 + 0.004, t))
            u = (X / 0.2) % 1.0
            v = (t - b0) / max(b1 - b0, 1e-3)
            loz = np.clip(1 - (np.abs(u - 0.5) * 2 + np.abs(v - 0.5) * 2), 0, 1)
            lattice = (np.abs(loz - 0.35) < 0.07) | (loz > 0.78)
            rules = (np.abs(v - 0.07) < 0.025) | (np.abs(v - 0.93) < 0.025)
            pat = (lattice | rules).astype(np.float32) * inb
            pat *= np.clip(fbm(X * 4, Y * 4, 42.0 + p) * 1.8 - 0.35, 0, 1)            # threads lost in places
            c = mixc(c, np.array((0.36, 0.22, 0.065), np.float32) * (0.7 + 0.5 * n2)[..., None], pat * 0.95)
            r = r * (1 - pat) + 0.42 * pat
            mt = 0.55 * pat
        if p == 1:      # the mantle's front edges: a narrow band of the same thread
            e = np.minimum(a_, 1 - a_) * circ
            fe = (e < 0.13) & (e > 0.02) & (t > 0.1)
            ue = (Y / 0.16) % 1.0
            pe = (fe & ((np.abs(ue - 0.5) < 0.12) | (e < 0.035) | (e > 0.115))).astype(np.float32)
            c = mixc(c, np.array((0.32, 0.2, 0.06), np.float32) * (0.7 + 0.5 * n2)[..., None], pe * 0.9)
            r = np.where(pe > 0, 0.45, r)
            mt = np.where(pe > 0, 0.5, mt)
        rot = sm(0.5, 1.0, t)
        c = c * (1 - 0.6 * rot)[..., None]
        mould = np.clip(fbm(X * 0.8, Y * 0.8, 43.0 + p) * 2.2 - 1.2, 0, 1) * (0.3 + rot)
        c = mixc(c, (0.02, 0.05, 0.042), np.clip(mould, 0, 0.8))
        c = c * (0.3 + 0.7 * ao[sel, None] ** 1.3)
        m1 = fbm(X * 1.2, Y * 0.6, 44.0 + p)
        m2 = fbm(X * 7.0, Y * 3.0, 45.0 + p, 3)
        keep = t < hem + 0.06 * (m1 - 0.5) + 0.03 * (m2 - 0.5)
        if tails:
            ph = (a_ * tails + 0.25 * (m1 - 0.5)) % 1.0
            cut = tail_from + 0.12 * (m2 - 0.5) + 0.06 * np.sin(a_ * 37.0)
            width = 0.1 + 0.1 * np.clip((t - cut) / np.maximum(1 - cut, 1e-3), 0, 1)
            keep &= ~((t > cut) & (np.abs(ph - 0.5) > 0.5 - width * 0.5))
        if holes > 0:
            hn = fbm(X * 1.6, Y * 1.6, 46.0 + p, 3)
            keep &= ~((hn > 0.74 - 0.05 * holes) & (t > 0.2) & (t < hem - 0.05))
        alb[sel] = c
        alpha[sel] = keep.astype(np.float32)
        rough[sel] = np.clip(r, 0.3, 1)
        metal[sel] = mt
    return np.concatenate([alb, alpha[..., None]], axis=-1), np.stack([ao, rough, metal], axis=-1)
