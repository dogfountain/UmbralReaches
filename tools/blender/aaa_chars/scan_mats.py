"""Photoscanned surface detail for the Spitter family's bake sources (lead direction, 25 Nov): CC0 ambientCG sets (cloth weave,
leather grain, forged iron, rust, rope, skin pores) laid over the preview materials of aaa_mats.py, so the bakes carry real
micro detail instead of clay-smooth surfaces:
  - the set's height map as a bump on the high-poly (Cycles bakes the shading normal, so it lands in the normal map),
  - its colour as a greyscale overlay on the preview colour (the grain and wear, not its hue: our palette stays),
  - its roughness mixed into the preview roughness.
Box-projected in the object's own space (the bake sources have no UVs). The images are read from AAA_SCAN_DIR (a folder of
ambientCG sets: <Set>/<Set>_2K-JPG_<Map>.jpg); they are never committed, only the baked maps are. Without AAA_SCAN_DIR this is
a no-op (the bakes fall back to the procedural detail).

    SCAN = {"Robe": ("Fabric085", 6.0, 0.6), "High": ("Leather008", 14.0, 0.35), ...}   (part: (set, tiles per metre, bump))
"""
import os

import bpy

DIR = os.environ.get("AAA_SCAN_DIR", "")


def _img(set_name, kind, data):
    path = os.path.join(DIR, set_name, "%s_2K-JPG_%s.jpg" % (set_name, kind))
    if not os.path.exists(path):
        return None
    im = bpy.data.images.load(path, check_existing=True)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


def augment(obj, set_name, scale=6.0, bump=0.5, color_mix=0.45, rough_mix=0.5):
    """Lays the set over obj's (first) material, on a copy of it so the other parts sharing the preview keep theirs."""
    if not DIR or not os.path.isdir(os.path.join(DIR, set_name)) or not obj.data.materials:
        return False
    m = obj.data.materials[0].copy()
    m.name = "%s_%s" % (obj.name, set_name)
    obj.data.materials[0] = m
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])

    def tex(kind, data):
        im = _img(set_name, kind, data)
        if im is None:
            return None
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        t.projection = "BOX"
        t.projection_blend = 0.3
        nt.links.new(mp.outputs["Vector"], t.inputs["Vector"])
        return t

    h = tex("Displacement", True)
    if h is not None and bump > 0:
        bn = nt.nodes.new("ShaderNodeBump")
        bn.inputs["Strength"].default_value = bump
        bn.inputs["Distance"].default_value = 0.002
        nt.links.new(h.outputs["Color"], bn.inputs["Height"])
        nt.links.new(bn.outputs["Normal"], b.inputs["Normal"])
    c = tex("Color", False)
    if c is not None and color_mix > 0:
        bw = nt.nodes.new("ShaderNodeRGBToBW")
        nt.links.new(c.outputs["Color"], bw.inputs["Color"])
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "OVERLAY"
        mx.inputs["Factor"].default_value = color_mix
        src = b.inputs["Base Color"].links[0].from_socket if b.inputs["Base Color"].is_linked else None
        if src is not None:
            nt.links.new(src, mx.inputs[6])
        else:
            mx.inputs[6].default_value = b.inputs["Base Color"].default_value
        nt.links.new(bw.outputs["Val"], mx.inputs[7])
        nt.links.new(mx.outputs[2], b.inputs["Base Color"])
    r = tex("Roughness", True)
    if r is not None and rough_mix > 0:
        mr = nt.nodes.new("ShaderNodeMix")
        mr.data_type = "FLOAT"
        mr.inputs["Factor"].default_value = rough_mix
        mr.inputs[2].default_value = b.inputs["Roughness"].default_value
        nt.links.new(r.outputs["Color"], mr.inputs[3])
        nt.links.new(mr.outputs[0], b.inputs["Roughness"])
    return True


def apply(prefix, table):
    """table: part -> (set, tiles per metre, bump[, colour mix]); "High" is the sculpted body."""
    done = []
    for part, spec in table.items():
        ob = bpy.data.objects.get(prefix + "_" + part)
        if ob is None:
            continue
        set_name, scale, bump = spec[:3]
        mix = spec[3] if len(spec) > 3 else 0.45
        if augment(ob, set_name, scale, bump, mix):
            done.append(part)
    print("AAA_SCAN", prefix, "photoscan detail on", done if done else "nothing (AAA_SCAN_DIR unset or sets missing)")
    return done
