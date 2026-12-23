"""Hero rock for the signature landmarks (the Falling Mountain's cliff and peak, the Moonbridge's arch), on the rock library's look
(30 Nov, the assets audit ART-1: both were a 0.6 m voxel mass crumpled with isotropic noise, collapsed to 16-30k triangles and cut 10x
again by the reduce hook to 1,600-2,900, flat shaded and drawn with the old triplanar shader lifted 1.25-2x: "decimated boxes in a
crumpled skin", a different stone from every boulder beside them).

Now, per landmark (landmark_falling_mountain.py, landmark_moonbridge.py keep their blocks, cuts, walks and calm zones; only the rock's
making changes):
  hero_mass()   the same fused blocks and cuts, the skin shaped as the library's cliffs are: big swells, bedding planes that step the
                faces back in ledges with a lip (period and depth wandering), vertical joints, and only sinking beside the walks
  finish_hero() the HIGH (that skin, subdivided once and given its fine relief: chips, pits, grain) baked to an atlas of its own over the
                LOW (the skin collapsed to the hero budget, 15-25k triangles, smooth shaded: kept from the 10x cut by reduce_lib.KEEP);
                the low unwrapped (smart project, one 2048 atlas), the bake the library's own (tools/blender/rocks/rocks.py: tangent
                normal, AO with the ground, cavity and moss masks, strata tone), packed as <stem>_n.png / <stem>_m.png, so the game
                draws it with rock_baked.gdshader (RockKit.atlas_material) like an outcrop
  far           the low collapsed to ~1,500 triangles, named `<name>__far` (reduce_lib.is_far: never cut again), with a vertex colour
                (FarDetail.far_material draws vertex colour: a far mesh without one would draw white): the rock's grey by its
                facing, darker in the cavities, and an optional pale `thread` (a fall's water) down a line
  collision     hero_collision(): the low collapsed to `ratio`, `<name>-colonly` (the rock's coarse collision, as rock_finish made it)
Frames are rift_lib's: blocks in the game frame, the mesh in Blender's (bl / gm).
"""
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "rocks"))
import bpy
import bmesh
import numpy as np
from mathutils import Vector, noise
import rift_lib as R
import rocks as RK          # the library's bake (its main runs only as a script)

PAD = 6                     # bake margin (px)


def _fbm(p, octaves=3):
    return R.fbm(p, octaves)


def hero_mass(name, blocks, voxel=0.45, cuts=(), disp=1.0, freq=0.09, seed=1, keep=(), calm=None, strata=2.6, strata_amp=0.55,
              joints=0.4, reskin=0.0):
    """The landmark's fused rock, its skin shaped (see the module notes). `strata`: the mean bed thickness (m), `strata_amp` the
    ledge's reach (m); `joints` the vertical joints' depth; `reskin` > 0 remeshes the shaped skin at that voxel (m), where a lip
    pushed past its own back would otherwise leave faces seen from inside. Returns the object (the skin before the fine relief)."""
    t0 = time.time()
    ob = R.blocks_obj(name, blocks)
    rm = ob.modifiers.new("vox", 'REMESH')
    rm.mode = 'VOXEL'
    rm.voxel_size = voxel
    rm.use_smooth_shade = True
    R._apply(ob, rm)
    if cuts:
        cut = R.blocks_obj(name + "_cut", list(cuts))
        bo = ob.modifiers.new("cut", 'BOOLEAN')
        bo.operation = 'DIFFERENCE'
        bo.object = cut
        for solver in ('MANIFOLD', 'EXACT'):
            try:
                bo.solver = solver
                break
            except TypeError:
                continue
        R._apply(ob, bo)
        bpy.data.objects.remove(cut)
        rm = ob.modifiers.new("vox2", 'REMESH')         # the cut's flat faces get the same even skin
        rm.mode = 'VOXEL'
        rm.voxel_size = voxel
        rm.use_smooth_shade = True
        R._apply(ob, rm)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    off = Vector((seed * 13.1, seed * 7.7, seed * 3.3))
    K = R._Keeps(list(keep))
    moves = []
    for v in bm.verts:
        co = v.co
        n = v.normal
        dk = K.dist(co)
        p = co * freq + off
        # the shape: big swells and hollows (never a box's face), then the medium form
        d = _fbm(co * freq * 0.36 + off * 1.7, 2) * disp * 2.6
        d += _fbm(p, 3) * disp * 1.1
        steep = 1.0 - R.smoothstep(0.35, 0.65, abs(n.z))
        if steep > 0.0:
            # bedding: the face steps back bed by bed, each bed's top a lip proud of the bed under it; the beds' thickness and the
            # lip's reach wander, and a bed fades out along the face as real strata do
            per = strata * (0.75 + 0.5 * (_fbm(co * 0.03 + off, 2) * 0.5 + 0.5))
            ph = (co.z + _fbm(co * 0.05 + off * 0.3, 2) * 2.2) / per
            s = ph - math.floor(ph)
            lip = R.smoothstep(0.0, 0.1, s) * (1.0 - 0.8 * s) - 0.45         # a hard band at each bed's foot, receding up it
            here = R.smoothstep(-0.25, 0.35, _fbm(Vector((co.x * 0.05, co.y * 0.05, math.floor(ph) * 0.7)) + off, 2))
            d += lip * strata_amp * 2.0 * here * steep
            # vertical joints every 2-4 m, wandering
            jp = (co.x * 0.7 + co.y * 0.55) * 0.45 + _fbm(co * 0.07 + off, 2) * 2.5
            d -= R.smoothstep(0.86, 0.985, abs(math.sin(jp))) * joints * steep
        d *= 1.0 + 0.6 * R.smoothstep(3.0, 10.0, dk)                   # away from the walks the rock is rougher still
        if dk < K.REACH:
            if n.z > 0.55 and dk < 0.35:
                d = 0.0                                                  # a floor under a walk stays true
            else:
                d = -abs(d) * (0.45 + 0.55 * R.smoothstep(0.0, K.REACH, dk))   # beside a walk the rock only sinks back
        if calm is not None:
            lim = calm(R.gm(co))
            if lim is not None:
                d = max(-lim, min(lim, d))
        moves.append(n * d)
    for v, m in zip(bm.verts, moves):
        v.co += m
    bm.to_mesh(ob.data)
    bm.free()
    if reskin > 0.0:
        rm = ob.modifiers.new("vox3", 'REMESH')
        rm.mode = 'VOXEL'
        rm.voxel_size = reskin
        rm.use_smooth_shade = True
        R._apply(ob, rm)
    for poly in ob.data.polygons:
        poly.use_smooth = True
    print("HERO %s mass: %d verts, %d faces in %.1f s" % (name, len(ob.data.vertices), len(ob.data.polygons), time.time() - t0))
    return ob


def _fine(ob, seed, calm=None, amp=0.09):
    """The high's fine relief for the bake: one subdivision, then chips, pits and grain (no wider than `amp`), held flat where calm."""
    sd = ob.modifiers.new("sub", 'SUBSURF')
    sd.levels = 1
    sd.render_levels = 1
    sd.subdivision_type = 'SIMPLE'
    R._apply(ob, sd)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    off = Vector((seed * 3.7, seed * 1.3, seed * 9.1))
    moves = []
    for v in bm.verts:
        co = v.co
        d = noise.noise(co * 0.9 + off) * amp + noise.noise(co * 2.7 + off * 2.0) * amp * 0.45
        cr = abs(noise.noise(co * 0.45 + off * 0.5))                    # crack lines: the zero set of a noise, cut in
        d -= (1.0 - R.smoothstep(0.0, 0.035, cr)) * amp * 1.4
        if calm is not None:
            lim = calm(R.gm(co))
            if lim is not None:
                d = max(-lim * 0.5, min(lim * 0.5, d))
        moves.append(v.normal * d)
    for v, m in zip(bm.verts, moves):
        v.co += m
    bm.to_mesh(ob.data)
    bm.free()


def finish_hero(skin, name, style_name, tris, atlas, out_stem, far_tris=1500, seed=5, calm=None, cage=0.35):
    """Make the low, the high, the far, the unwrap and the bake from `skin` (hero_mass). Returns (low, far): the low named
    `<name>__<style_name>` (reduce_lib.KEEP holds it at this budget), the far `<name>_far`. Writes <out_stem>_n.png and _m.png."""
    t0 = time.time()
    scn = bpy.context.scene
    low = skin.copy()
    low.data = skin.data.copy()
    scn.collection.objects.link(low)
    RK.decimate_to(low, tris)
    RK.smooth_shade(low)
    low.name = "%s__%s" % (name, style_name)
    low.data.name = low.name
    while low.data.color_attributes:
        low.data.color_attributes.remove(low.data.color_attributes[0])
    far = low.copy()
    far.data = low.data.copy()
    scn.collection.objects.link(far)
    RK.decimate_to(far, far_tris)
    far.name = name + "__far"
    far.data.name = far.name
    high = skin                                    # the skin becomes the high (its fine relief added)
    high.name = "H_" + name
    _fine(high, seed, calm)
    print("HERO %s: low %d, far %d, high %d triangles (%.1f s)" % (name, RK.tri_count(low), RK.tri_count(far), RK.tri_count(high),
                                                                   time.time() - t0))
    # the unwrap: one atlas, islands at one density
    RK.select_only([low], low)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")
    _bake(high, low, atlas, out_stem, cage)
    bpy.data.objects.remove(high)
    low.data.materials.clear()
    low.data.materials.append(R.make_mat(style_name))      # the set's slot (the game overrides `*__rock*` with the atlas material)
    print("HERO %s finished in %.1f s" % (name, time.time() - t0))
    return low, far


def far_colour(far, base=(0.30, 0.30, 0.34), thread=None, thread_r=2.0):
    """The far silhouette's vertex colour ("Col", per corner): `base` by facing (tops a little paler, overhangs darker), and where
    `thread` = (game point a, game point b) passes within `thread_r` metres, the pale of falling water."""
    me = far.data
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    lay = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    a = b = None
    if thread is not None:
        a, b = Vector(thread[0]), Vector(thread[1])
    for poly in me.polygons:
        nz = poly.normal.z
        k = 0.82 + 0.18 * nz if nz > 0.0 else 0.82 + 0.3 * nz
        for li in poly.loop_indices:
            col = [base[0] * k, base[1] * k, base[2] * k]
            if a is not None:
                v = me.vertices[me.loops[li].vertex_index].co
                g = Vector(R.gm(v))
                ab = b - a
                t = max(0.0, min(1.0, (g - a).dot(ab) / max(ab.length_squared, 1e-6)))
                d = (g - (a + ab * t)).length
                w = 1.0 - R.smoothstep(thread_r * 0.4, thread_r, d)
                col = [col[i] * (1.0 - w) + (0.78, 0.86, 0.9)[i] * w for i in range(3)]
            lay.data[li].color = (col[0], col[1], col[2], 1.0)
    me.color_attributes.active_color = lay
    me.color_attributes.render_color_index = list(me.color_attributes.keys()).index("Col")


def hero_collision(low, name, ratio=0.2):
    """The rock's coarse collision: the low collapsed to `ratio`, `<name>-colonly`, no material and no colour."""
    col = low.copy()
    col.data = low.data.copy()
    col.data.materials.clear()
    bpy.context.scene.collection.objects.link(col)
    dc = col.modifiers.new("col", 'DECIMATE')
    dc.decimate_type = 'COLLAPSE'
    dc.ratio = ratio
    R._apply(col, dc)
    col.name = name + "-colonly"
    col.data.name = col.name
    while col.data.color_attributes:
        col.data.color_attributes.remove(col.data.color_attributes[0])
    for uv in list(col.data.uv_layers):
        col.data.uv_layers.remove(uv)
    return col


def _bake(high, low, size, out_stem, cage):
    """The library's four passes (rocks.py stage_bake) for one high -> low pair, packed as the families' atlases are."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.use_denoising = False
    scn.render.bake.margin = PAD
    lo_z = min(v.co.z for v in low.data.vertices)
    me = bpy.data.meshes.new("BK_ground")
    bmg = bmesh.new()
    bmesh.ops.create_grid(bmg, x_segments=1, y_segments=1, size=160.0)
    bmg.to_mesh(me)
    bmg.free()
    gp = bpy.data.objects.new("BK_ground", me)
    scn.collection.objects.link(gp)
    gp.location.z = lo_z + 3.0                    # the land round the foot (the rock's feet are buried under it)
    for o in bpy.data.objects:
        o.hide_render = True
    mmask, mtone = RK.mask_material(5.0), RK.tone_material(5.0)
    imgs = {p: bpy.data.images.new("hero_%s" % p, size, size, alpha=False, float_buffer=False, is_data=True)
            for p in ("normal", "ao", "mask", "tone")}
    tmat = {p: RK.bake_target(imgs[p]) for p in imgs}
    plain = bpy.data.materials.new("HERO_plain")
    high.hide_render = False
    low.hide_render = False
    keep_mats = list(low.data.materials)
    t0 = time.time()
    for pas, kw, samples in (("normal", dict(type="NORMAL", normal_space="TANGENT"), 1), ("ao", dict(type="AO"), 16),
                             ("mask", dict(type="EMIT"), 1), ("tone", dict(type="EMIT"), 1)):
        gp.hide_render = pas != "ao"
        high.data.materials.clear()
        high.data.materials.append(mmask if pas == "mask" else (mtone if pas == "tone" else plain))
        low.data.materials.clear()
        low.data.materials.append(tmat[pas])
        scn.cycles.samples = samples
        RK.select_only([high, low], low)
        bpy.ops.object.bake(use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=cage * 2.4, margin=PAD,
                            use_clear=True, **kw)
        print("HERO bake %s %.1f s" % (pas, time.time() - t0))
    low.data.materials.clear()
    for m in keep_mats:
        low.data.materials.append(m)
    bpy.data.objects.remove(gp)
    px = {}
    for p, im in imgs.items():
        a = np.empty(size * size * 4, np.float32)
        im.pixels.foreach_get(a)
        px[p] = a.reshape(size, size, 4)
    n = np.zeros((size, size, 4), np.float32)
    n[..., 0:2] = px["normal"][..., 0:2]
    n[..., 2] = px["tone"][..., 0]
    n[..., 3] = 1.0
    m = np.ones((size, size, 4), np.float32)
    m[..., 0] = px["ao"][..., 0]
    m[..., 1] = px["mask"][..., 0]
    m[..., 2] = px["mask"][..., 1]
    os.makedirs(os.path.dirname(out_stem), exist_ok=True)
    for stem, arr in (("_n", n), ("_m", m)):
        im = bpy.data.images.new(os.path.basename(out_stem) + stem, size, size, alpha=False, is_data=True)
        im.alpha_mode = "CHANNEL_PACKED"
        im.pixels.foreach_set(arr.ravel())
        im.filepath_raw = out_stem + stem + ".png"
        im.file_format = "PNG"
        scn.render.image_settings.color_mode = "RGB"
        im.save()
        print("HERO wrote", im.filepath_raw)
