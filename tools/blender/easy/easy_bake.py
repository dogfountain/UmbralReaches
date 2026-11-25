"""The easy models' shared bake (25 Nov, round 2): every family's models share one UV atlas and get their OWN baked albedo, tangent normal
and ORM (AO / roughness / metal), written to art/textures/props_w2/<atlas>_{albedo,normal,orm}.png.

  1. The family's parts are built by its script in the tiling keys (w2s_<set>) with metric box UVs, tone and vertex AO (w2_lib).
  2. The HIGH copy is made from them: every volumetric part is subdivided (rounded, a bevel pass for free), displaced by a noise
     (chips, grain, lumps), smooth-shaded, and dressed with the photoscanned CC0 set of its key (ambientCG: Rock058 stone, Planks037A
     timber, Bark014 bark, Metal041A iron, Fabric083 cloth, Plaster001 plaster, Ground037 earth, Fabric030 straw; read locally from
     --cc0, never committed, only the bake is), its colour graded to the game's palette and multiplied by the part's tone.
  3. The LOW copy (the family's own meshes, vertex colours stripped) is joined, smart-UV unwrapped once, and the high is baked onto it.
  4. The low is split back into one mesh a model and exported: a props glb (`<Part>__<atlas>`, the lore kit's contract; the engine
     generates the LODs at import) or a w2 glb (nodes, material w2b_<atlas>, <node>_LOD1 copies).
Godot: WestKit.prop_mat("easy...") dresses a baked set (core/world/realm/west_marches_kit.gd); core/world/props_w2/w2_models.gd mat("w2b_..").
"""
import bmesh
import bpy
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "props_w2"))
from mathutils import Vector, Matrix
import w2_lib as L

CC0 = L.arg("--cc0", "/private/tmp/claude-501/-Users-luke-UmbralReaches/62c6c176-8ed0-4189-bf20-cc282a66d105/scratchpad/cc0")
# key -> (cc0 set, tint, tile metres, normal strength, displace metres)
SETS = {
    "w2s_stone": ("Rock058", (0.75, 0.78, 0.8), 1.0, 1.0, 0.008), "w2s_hewn": ("Rock063", (0.8, 0.8, 0.8), 1.2, 0.8, 0.005),
    "w2s_timber": ("Planks037A", (0.8, 0.68, 0.55), 1.0, 1.0, 0.003), "w2s_oak": ("Planks037A", (0.85, 0.66, 0.46), 1.0, 1.0, 0.003),
    "w2s_bark": ("Bark014", (0.55, 0.46, 0.4), 0.8, 1.2, 0.012), "w2s_iron": ("Metal041A", (0.5, 0.5, 0.52), 0.6, 0.8, 0.002),
    "w2s_cloth": ("Fabric083", (0.85, 0.78, 0.65), 0.6, 0.8, 0.0), "w2s_paper": ("Fabric030", (0.85, 0.8, 0.66), 0.5, 0.6, 0.0),
    "w2s_daub": ("Plaster001", (0.92, 0.88, 0.78), 0.8, 0.8, 0.004), "w2s_earth": ("Ground037", (0.42, 0.38, 0.3), 1.0, 1.0, 0.012),
    "w2s_thatch": ("Fabric030", (0.95, 0.78, 0.4), 0.4, 1.0, 0.006), "w2s_endgrain": (None, (0.7, 0.5, 0.33), 0.5, 0.0, 0.0),
    "w2s_rope": ("Rope001", (0.7, 0.6, 0.45), 0.3, 1.0, 0.0),
}
NOBAKE = ("w2s_lampglass",)
THIN = ("w2s_cloth", "w2s_paper", "w2s_lampglass", "w2s_endgrain")          # no subdivision or displacement on sheets
L.TILE.update({"bark": 0.8, "earth": 1.0, "paper": 0.5, "endgrain": 0.5, "rope": 0.3})
_mats = {}
_cache = {}


def _img(path, colour):
    if path in _cache:
        return _cache[path]
    im = bpy.data.images.load(path)
    if not colour:
        im.colorspace_settings.name = 'Non-Color'
    im.scale(1024, 1024)
    _cache[path] = im
    return im


def cc0_material(key):
    if key in _mats:
        return _mats[key]
    folder, tint, tile, nstr, _ = SETS.get(key, SETS["w2s_stone"])
    m = bpy.data.materials.new("hi_" + key)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bs.outputs[0], out.inputs[0])
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = 'RGBA'
    mul.blend_type = 'MULTIPLY'
    mul.inputs[0].default_value = 1.0
    mul2 = nt.nodes.new("ShaderNodeMix")
    mul2.data_type = 'RGBA'
    mul2.blend_type = 'MULTIPLY'
    mul2.inputs[0].default_value = 1.0
    mul2.inputs[7].default_value = tuple(tint) + (1.0,)
    if folder is None:                                      # end grain: procedural growth rings round the log's axis (Y), warped
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs[3].default_value = (14, 14, 14)
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 6.0
        nz.inputs["Distortion"].default_value = 0.4
        wv = nt.nodes.new("ShaderNodeTexWave")
        wv.wave_type = 'RINGS'
        wv.rings_direction = 'Y'
        wv.inputs["Scale"].default_value = 3.0
        wv.inputs["Distortion"].default_value = 3.0
        wv.inputs["Detail"].default_value = 1.0
        nt.links.new(tc.outputs["Object"], mp.inputs[0])
        nt.links.new(mp.outputs[0], wv.inputs[0])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = (0.45, 0.3, 0.18, 1)
        ramp.color_ramp.elements[1].color = (0.95, 0.78, 0.55, 1)
        nt.links.new(wv.outputs[0], ramp.inputs[0])
        nt.links.new(ramp.outputs[0], mul2.inputs[6])
        bs.inputs["Roughness"].default_value = 0.85
    else:
        base = os.path.join(CC0, folder)
        names = os.listdir(base)
        pick = lambda kind: next(os.path.join(base, f) for f in names if ("_" + kind + ".") in f)
        uv = nt.nodes.new("ShaderNodeUVMap")
        alb = nt.nodes.new("ShaderNodeTexImage")
        alb.image = _img(pick("Color"), True)
        ro = nt.nodes.new("ShaderNodeTexImage")
        ro.image = _img(pick("Roughness"), False)
        nm = nt.nodes.new("ShaderNodeTexImage")
        nm.image = _img(pick("NormalGL"), False)
        for t in (alb, ro, nm):
            nt.links.new(uv.outputs[0], t.inputs[0])
        nt.links.new(alb.outputs[0], mul2.inputs[6])
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(ro.outputs[0], sep.inputs[0])
        nt.links.new(sep.outputs[0], bs.inputs["Roughness"])
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs[0].default_value = nstr
        nt.links.new(nm.outputs[0], nmap.inputs[1])
        nt.links.new(nmap.outputs[0], bs.inputs["Normal"])
        if key == "w2s_iron":
            bs.inputs["Metallic"].default_value = 0.6
    nt.links.new(mul2.outputs[2], mul.inputs[6])
    nt.links.new(vc.outputs[0], mul.inputs[7])
    nt.links.new(mul.outputs[2], bs.inputs["Base Color"])
    _mats[key] = m
    return m


def make_high(objs):
    """Subdivided, displaced, smooth, CC0-dressed copies of the volumetric parts (sheets keep their shape)."""
    out = []
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        key = o.data.materials[0].name if o.data.materials else "w2s_stone"
        c = o.copy()
        c.data = o.data.copy()
        bpy.context.scene.collection.objects.link(c)
        if key not in THIN:
            sd = c.modifiers.new("sd", 'SUBSURF')
            sd.levels = 2
            sd.render_levels = 2
            amp = SETS.get(key, SETS["w2s_stone"])[4]
            if amp > 0:
                tx = bpy.data.textures.new("n_" + key, 'CLOUDS')
                tx.noise_scale = 0.045
                tx.noise_depth = 3
                dp = c.modifiers.new("dp", 'DISPLACE')
                dp.texture = tx
                dp.strength = amp * 2.0
                dp.mid_level = 0.5
                dp.texture_coords = 'OBJECT'
                # a second, finer layer: grain and chips
                tx2 = bpy.data.textures.new("n2_" + key, 'CLOUDS')
                tx2.noise_scale = 0.012
                tx2.noise_depth = 2
                d2 = c.modifiers.new("dp2", 'DISPLACE')
                d2.texture = tx2
                d2.strength = amp
                d2.mid_level = 0.5
                d2.texture_coords = 'OBJECT'
        dg.update()
        ev = c.evaluated_get(bpy.context.evaluated_depsgraph_get())
        me = bpy.data.meshes.new_from_object(ev)
        bpy.data.objects.remove(c)
        h = bpy.data.objects.new("hi_" + o.name, me)
        h.matrix_world = o.matrix_world
        bpy.context.scene.collection.objects.link(h)
        for p in me.polygons:
            p.use_smooth = key not in THIN
        me.materials.clear()
        me.materials.append(cc0_material(key))
        if o.location.length > 0:
            pass
        out.append(h)
    return out


def split_faces(obj, lo, hi, name):
    c = obj.copy()
    c.data = obj.data.copy()
    bpy.context.scene.collection.objects.link(c)
    bm = bmesh.new()
    bm.from_mesh(c.data)
    bm.faces.ensure_lookup_table()
    kill = [f for f in bm.faces if not (lo <= f.index < hi)]
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(c.data)
    bm.free()
    c.name = c.data.name = name
    return c


def bake_atlas(models, atlas, size=2048, samples=14, offsets=None):
    """models: {name: [part objects (finish() output, w2s_* materials)]} -> {name: low object (atlas UVs, material w2b_<atlas>)};
    parts of a NOBAKE key come back apart as {name + '|' + key: object}."""
    L.vertex_ao([o for objs in models.values() for o in objs], samples=20, dist=0.25)
    keep, free = {}, {}
    for name, objs in models.items():
        keep[name] = [o for o in objs if (o.data.materials[0].name if o.data.materials else "") not in NOBAKE]
        free[name] = [o for o in objs if o not in keep[name]]
    highs = make_high([o for objs in keep.values() for o in objs])
    # the low: the model's parts, one object a model (bakeable parts only), all joined for one unwrap
    lows, counts = [], []
    for name, objs in keep.items():
        cs = []
        for o in objs:
            c = o.copy()
            c.data = o.data.copy()
            c.data.materials.clear()
            bpy.context.scene.collection.objects.link(c)
            cs.append(c)
        bpy.ops.object.select_all(action='DESELECT')
        for c in cs:
            c.select_set(True)
        bpy.context.view_layer.objects.active = cs[0]
        if len(cs) > 1:
            bpy.ops.object.join()
        j = bpy.context.view_layer.objects.active
        j.name = j.data.name = "low_" + name
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        lows.append((name, j))
    bpy.ops.object.select_all(action='DESELECT')
    for _, j in lows:
        j.select_set(True)
        counts.append(len(j.data.polygons))
    bpy.context.view_layer.objects.active = lows[0][1]
    bpy.ops.object.join()
    low = bpy.context.view_layer.objects.active
    low.name = "atlas_low"
    while low.data.color_attributes:
        low.data.color_attributes.remove(low.data.color_attributes[0])
    for uv in list(low.data.uv_layers):
        low.data.uv_layers.remove(uv)
    low.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.object.mode_set(mode='OBJECT')
    # the high copies sit at the same place as the low (everything was built in place)
    L.bake_set(low, highs, atlas, size=size, samples=samples, cage=0.03)
    # the selected-to-active AO pass comes back black (the vertex AO is in the albedo): the ORM's AO channel is set to 1
    import numpy as np
    op = os.path.join(L.TEX, atlas + "_orm.png")
    oi = bpy.data.images.load(op)
    oi.colorspace_settings.name = 'Non-Color'
    oa = np.array(oi.pixels[:], dtype=np.float32).reshape(oi.size[1], oi.size[0], 4)
    oa[..., 0] = 1.0
    oi.pixels[:] = oa.ravel()
    oi.filepath_raw = op
    oi.file_format = 'PNG'
    oi.save()
    res, i0 = {}, 0
    for (name, _), n in zip(lows, counts):
        res[name] = split_faces(low, i0, i0 + n, name)
        if offsets and name in offsets:
            res[name].data.transform(Matrix.Translation(-Vector(offsets[name])))
        i0 += n
    for name, objs in free.items():
        for o in objs:
            o.location = (0, 0, 0)
            res[name + "|" + o.name.rpartition("__")[2]] = o
    for h in highs:
        bpy.data.objects.remove(h)
    bpy.data.objects.remove(low)
    return res


PROPS = os.path.join(L.ROOT, "art", "models", "props")


def export_props(res, atlas, extras=None, label=None):
    """One props glb a model: the baked mesh `Part__<atlas>` (and any NOBAKE part `Part__<its set>`) at the origin, plus `extras[name]`
    (collision hulls). The engine generates the LODs when the glb is imported."""
    tot = 0
    for name, obj in list(res.items()):
        if "|" in name:
            continue
        objs = [obj]
        obj.name = obj.data.name = name + "__" + atlas
        obj.location = (0, 0, 0)
        for k, o in res.items():
            if k.startswith(name + "|"):
                o.name = o.data.name = name + "__" + k.split("|")[1].replace("w2s_", "")
                objs.append(o)
        objs += (extras or {}).get(name, [])
        n = L.export(objs, os.path.join(PROPS, name + ".glb"), name, fix=False)
        print("MODEL", name, L.tris(obj), "tris")
        tot += L.tris(obj)
    return tot


def rock(P, key, c, size, yaw=0.0, tilt=0.0, seed=0, flat=0.0, subdiv=2):
    """A fieldstone: an icosphere (80 faces at subdiv 2) squashed to `size`, each vertex pushed by noise so no two read alike,
    its underside flattened to sit on the ground (flat 0..1)."""
    bm = P.of(key)
    res = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=0.5, matrix=Matrix.Translation(Vector(c)) @ L.rot(yaw, tilt, tilt * 0.6).to_4x4()
                                     @ Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
    cv = Vector(c)
    for v in res["verts"]:
        d = v.co - cv
        n = L.fbm(d * (2.5 / max(0.05, max(size))) + Vector((seed, seed * 1.3, seed * 0.7)), 3)
        v.co = cv + d * (1.0 + 0.32 * n)
        floor = cv.z - size[2] * 0.15
        if flat > 0 and v.co.z < floor:
            v.co.z = floor + (v.co.z - floor) * (1.0 - flat)
    return res["verts"]
