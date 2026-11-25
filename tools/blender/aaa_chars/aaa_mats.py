"""Smart-ish preview materials for the high-poly bake sources (the colour, roughness and cavity grime the bakes carry
into the game textures). Procedural: noise-driven colour variation, cavity darkening from Cycles AO, per kind.

    assign(obj, "skin" | "cloth" | "rope" | "wrap" | "claw" | "iron" | "bone" | "leather" | "wood", tone=None)
tone overrides the two ramp colours: ((r, g, b), (r, g, b)).
"""
import os

import bpy

KINDS = {
    # name: (dark, light, noise scale, roughness, cavity (distance, colour), subsurface)
    "skin": ((0.10, 0.105, 0.12), (0.24, 0.23, 0.22), 6.0, 0.5, (0.04, (0.25, 0.2, 0.22)), 0.08),
    "cloth": ((0.12, 0.09, 0.06), (0.30, 0.24, 0.16), 14.0, 0.95, (0.05, (0.3, 0.25, 0.2)), 0.0),
    "rope": ((0.18, 0.13, 0.08), (0.36, 0.28, 0.18), 40.0, 0.9, None, 0.0),
    "wrap": ((0.30, 0.26, 0.20), (0.52, 0.46, 0.36), 25.0, 0.92, (0.02, (0.4, 0.35, 0.3)), 0.0),
    "claw": ((0.05, 0.04, 0.03), (0.18, 0.14, 0.10), 60.0, 0.35, None, 0.0),
    "iron": ((0.10, 0.10, 0.11), (0.32, 0.31, 0.30), 18.0, 0.55, (0.03, (0.35, 0.25, 0.18)), 0.0),
    "bone": ((0.38, 0.34, 0.27), (0.70, 0.64, 0.52), 22.0, 0.7, (0.03, (0.35, 0.3, 0.22)), 0.0),
    "leather": ((0.10, 0.06, 0.04), (0.28, 0.17, 0.10), 30.0, 0.75, (0.03, (0.3, 0.22, 0.16)), 0.0),
    "wood": ((0.12, 0.08, 0.05), (0.30, 0.20, 0.12), 8.0, 0.85, (0.04, (0.3, 0.24, 0.18)), 0.0),
    # forged iron: the iron's breakup plus hammer dents and dings in the surface (a bump the normal bake carries) and
    # bright worn steel on the edges (pointiness), rust in the hollows (forged_extras)
    "forged": ((0.05, 0.05, 0.055), (0.22, 0.21, 0.2), 18.0, 0.62, (0.03, (0.32, 0.2, 0.12)), 0.0),
    # worn cloth: the cloth's breakup with subtle, graded grime (short AO reach, a soft floor: creases and hems a shade
    # darker, never black patches from the body behind it)
    "worn_cloth": ((0.12, 0.09, 0.06), (0.30, 0.24, 0.16), 14.0, 0.95, (0.012, (0.7, 0.64, 0.58)), 0.0),
    # aged ivory bone: warm ivory, cracks, grime in its pores and hollows (ivory_extras)
    "ivory": ((0.36, 0.31, 0.23), (0.66, 0.6, 0.47), 16.0, 0.62, (0.02, (0.45, 0.36, 0.26)), 0.0),
    # the hollowed family's wet grey flesh: livor mottling, a wet sheen (lower roughness)
    "wet_skin": ((0.09, 0.095, 0.105), (0.25, 0.24, 0.235), 5.0, 0.5, (0.03, (0.35, 0.28, 0.3)), 0.08),
}


def make(kind, tone=None):
    dark, light, scale, rough, cav, sss = KINDS[kind]
    if tone:
        dark, light = tone
    name = "AAA4_%s_%d_%d" % (kind, int(dark[0] * 1000), int(light[0] * 1000))   # v4: photoscan detail
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = 8
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*dark, 1)
    ramp.color_ramp.elements[1].color = (*light, 1)
    nt.links.new(nz.outputs["Fac"], ramp.inputs["Fac"])
    col = ramp.outputs["Color"]
    if cav:
        ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
        ao.inputs["Distance"].default_value = cav[0]
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        r2 = nt.nodes.new("ShaderNodeValToRGB")
        r2.color_ramp.elements[0].color = (*cav[1], 1)
        r2.color_ramp.elements[1].color = (1, 1, 1, 1)
        nt.links.new(ao.outputs["AO"], r2.inputs["Fac"])
        nt.links.new(col, mix.inputs[6])
        nt.links.new(r2.outputs["Color"], mix.inputs[7])
        col = mix.outputs[2]
    nt.links.new(col, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    if kind in ("iron", "forged"):
        b.inputs["Metallic"].default_value = 0.85
    if kind == "iron":
        _metal_const(nt, b, 0.85)
    if kind == "forged":
        _forged_extras(nt, b, col)
    if kind == "ivory":
        _ivory_extras(nt, b, col)
    if kind == "wet_skin":
        _mottle(nt, b, col)
    if kind in ("skin", "wet_skin"):
        _skin_detail(nt, b, 0.5 if kind == "skin" else 0.2)
    if kind in PHOTO:
        _photo(nt, b, *PHOTO[kind])
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.4, 0.2, 0.15)
        b.inputs["Subsurface Scale"].default_value = 0.01
    return m


def _forged_extras(nt, b, col):
    """Forged plate: fine peening (small hammer facets, not rock), a few shallow dents, worn bright steel on the convex
    edges (pointiness), rust in the recesses (short AO, broken by noise); its metallic mask on a node named AAA_METAL
    (the kit bakes it into the ORM's blue: steel 0.9, edges brighter, rust low)."""
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = 230.0
    vo.feature = "SMOOTH_F1" if "SMOOTH_F1" in [i.identifier for i in vo.bl_rna.properties["feature"].enum_items] else "F1"
    nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
    dn = nt.nodes.new("ShaderNodeTexNoise")
    dn.inputs["Scale"].default_value = 7.0
    dn.inputs["Detail"].default_value = 3
    nt.links.new(tc.outputs["Object"], dn.inputs["Vector"])
    h = nt.nodes.new("ShaderNodeMath")
    h.operation = "MULTIPLY_ADD"
    nt.links.new(dn.outputs["Fac"], h.inputs[0])
    h.inputs[1].default_value = 3.0
    nt.links.new(vo.outputs["Distance"], h.inputs[2])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.22
    bump.inputs["Distance"].default_value = 0.0012
    nt.links.new(h.outputs["Value"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.52
    edge.inputs["From Max"].default_value = 0.58
    nt.links.new(geo.outputs["Pointiness"], edge.inputs["Value"])
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.02
    rn = nt.nodes.new("ShaderNodeTexNoise")
    rn.inputs["Scale"].default_value = 18.0
    rn.inputs["Detail"].default_value = 6
    nt.links.new(tc.outputs["Object"], rn.inputs["Vector"])
    inv = nt.nodes.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    nt.links.new(ao.outputs["AO"], inv.inputs[1])
    rmul = nt.nodes.new("ShaderNodeMath")
    rmul.operation = "MULTIPLY"
    nt.links.new(inv.outputs["Value"], rmul.inputs[0])
    nt.links.new(rn.outputs["Fac"], rmul.inputs[1])
    rust = nt.nodes.new("ShaderNodeMapRange")
    rust.inputs["From Min"].default_value = 0.12
    rust.inputs["From Max"].default_value = 0.3
    nt.links.new(rmul.outputs["Value"], rust.inputs["Value"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs[7].default_value = (0.42, 0.41, 0.39, 1)
    nt.links.new(edge.outputs["Result"], mix.inputs["Factor"])
    nt.links.new(col, mix.inputs[6])
    mr = nt.nodes.new("ShaderNodeMix")
    mr.data_type = "RGBA"
    mr.inputs[7].default_value = (0.16, 0.07, 0.03, 1)
    nt.links.new(rust.outputs["Result"], mr.inputs["Factor"])
    nt.links.new(mix.outputs[2], mr.inputs[6])
    nt.links.new(mr.outputs[2], b.inputs["Base Color"])
    rg = nt.nodes.new("ShaderNodeMapRange")                  # rough where rusted, polished where worn
    rg.inputs["To Min"].default_value = 0.45
    rg.inputs["To Max"].default_value = 0.85
    nt.links.new(rust.outputs["Result"], rg.inputs["Value"])
    nt.links.new(rg.outputs["Result"], b.inputs["Roughness"])
    met = nt.nodes.new("ShaderNodeMath")                     # 0.9 steel, rust down to ~0.35, worn edges up to 1
    met.operation = "MULTIPLY_ADD"
    nt.links.new(rust.outputs["Result"], met.inputs[0])
    met.inputs[1].default_value = -0.55
    met.inputs[2].default_value = 0.9
    met2 = nt.nodes.new("ShaderNodeMath")
    met2.operation = "MULTIPLY_ADD"
    met2.use_clamp = True
    nt.links.new(edge.outputs["Result"], met2.inputs[0])
    met2.inputs[1].default_value = 0.1
    nt.links.new(met.outputs["Value"], met2.inputs[2])
    met2.name = met2.label = "AAA_METAL"
    nt.links.new(met2.outputs["Value"], b.inputs["Metallic"])


def _metal_const(nt, b, v):
    n = nt.nodes.new("ShaderNodeValue")
    n.outputs[0].default_value = v
    n.name = n.label = "AAA_METAL"
    nt.links.new(n.outputs[0], b.inputs["Metallic"])


def _skin_detail(nt, b, mottle=0.5):
    """Skin that holds up at 2 m: pores (fine voronoi) and fine wrinkles (a distorted wave) as a bump whose strength
    follows the body's "aaa_region" attribute (live_kit.high writes it: knuckles, brow, neck, elbows, knees more);
    roughness broken up; the albedo mottled, veins faint and blue-dark, creases a little darker."""
    src = b.inputs["Base Color"].links[0].from_socket if b.inputs["Base Color"].links else None
    tc = nt.nodes.new("ShaderNodeTexCoord")
    reg = nt.nodes.new("ShaderNodeAttribute")
    reg.attribute_name = "aaa_region"
    st = nt.nodes.new("ShaderNodeMath")
    st.operation = "MULTIPLY_ADD"
    nt.links.new(reg.outputs["Fac"], st.inputs[0])
    st.inputs[1].default_value = 0.55
    st.inputs[2].default_value = 0.22
    po = nt.nodes.new("ShaderNodeTexVoronoi")
    po.inputs["Scale"].default_value = 420.0
    nt.links.new(tc.outputs["Object"], po.inputs["Vector"])
    wv = nt.nodes.new("ShaderNodeTexWave")
    wv.inputs["Scale"].default_value = 70.0
    wv.inputs["Distortion"].default_value = 9.0
    wv.inputs["Detail"].default_value = 3.0
    nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
    hh = nt.nodes.new("ShaderNodeMath")
    hh.operation = "MULTIPLY_ADD"
    nt.links.new(wv.outputs["Fac"], hh.inputs[0])
    hh.inputs[1].default_value = 0.6
    nt.links.new(po.outputs["Distance"], hh.inputs[2])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Distance"].default_value = 0.0008
    nt.links.new(st.outputs["Value"], bump.inputs["Strength"])
    nt.links.new(hh.outputs["Value"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    rn = nt.nodes.new("ShaderNodeTexNoise")
    rn.inputs["Scale"].default_value = 35.0
    nt.links.new(tc.outputs["Object"], rn.inputs["Vector"])
    rr = nt.nodes.new("ShaderNodeMapRange")
    rr.inputs["To Min"].default_value = b.inputs["Roughness"].default_value - 0.1
    rr.inputs["To Max"].default_value = b.inputs["Roughness"].default_value + 0.14
    nt.links.new(rn.outputs["Fac"], rr.inputs["Value"])
    nt.links.new(rr.outputs["Result"], b.inputs["Roughness"])
    if src is None:
        return
    vn = nt.nodes.new("ShaderNodeTexNoise")                 # veins: thin ridges of a stretched noise
    vn.inputs["Scale"].default_value = 9.0
    vn.inputs["Detail"].default_value = 5
    nt.links.new(tc.outputs["Object"], vn.inputs["Vector"])
    vr = nt.nodes.new("ShaderNodeMapRange")
    vr.inputs["From Min"].default_value = 0.47
    vr.inputs["From Max"].default_value = 0.5
    vr2 = nt.nodes.new("ShaderNodeMapRange")
    vr2.inputs["From Min"].default_value = 0.53
    vr2.inputs["From Max"].default_value = 0.5
    nt.links.new(vn.outputs["Fac"], vr.inputs["Value"])
    nt.links.new(vn.outputs["Fac"], vr2.inputs["Value"])
    vm = nt.nodes.new("ShaderNodeMath")
    vm.operation = "MINIMUM"
    nt.links.new(vr.outputs["Result"], vm.inputs[0])
    nt.links.new(vr2.outputs["Result"], vm.inputs[1])
    vs = nt.nodes.new("ShaderNodeMath")
    vs.operation = "MULTIPLY"
    vs.inputs[1].default_value = 0.35
    nt.links.new(vm.outputs["Value"], vs.inputs[0])
    mv = nt.nodes.new("ShaderNodeMix")
    mv.data_type = "RGBA"
    mv.inputs[7].default_value = (0.05, 0.06, 0.1, 1)
    nt.links.new(vs.outputs["Value"], mv.inputs["Factor"])
    nt.links.new(src, mv.inputs[6])
    out = mv.outputs[2]
    if mottle > 0:
        mn = nt.nodes.new("ShaderNodeTexNoise")
        mn.inputs["Scale"].default_value = 4.0
        nt.links.new(tc.outputs["Object"], mn.inputs["Vector"])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.35
        ramp.color_ramp.elements[0].color = (1.0 + 0.08 * mottle, 0.94, 1.0 + 0.1 * mottle, 1)
        ramp.color_ramp.elements[1].position = 0.65
        ramp.color_ramp.elements[1].color = (0.94, 1.0 + 0.04 * mottle, 0.93, 1)
        nt.links.new(mn.outputs["Fac"], ramp.inputs["Fac"])
        mm = nt.nodes.new("ShaderNodeMix")
        mm.data_type = "RGBA"
        mm.blend_type = "MULTIPLY"
        mm.inputs["Factor"].default_value = 1.0
        nt.links.new(out, mm.inputs[6])
        nt.links.new(ramp.outputs["Color"], mm.inputs[7])
        out = mm.outputs[2]
    nt.links.new(out, b.inputs["Base Color"])


def _ivory_extras(nt, b, col):
    """Hairline cracks (voronoi edges) and grime in the pores (fine dark speckle) over the ivory; the cracks dent the
    surface a little for the normal bake."""
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.feature = "DISTANCE_TO_EDGE"
    vo.inputs["Scale"].default_value = 26.0
    nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
    cr = nt.nodes.new("ShaderNodeMapRange")
    cr.inputs["From Min"].default_value = 0.0
    cr.inputs["From Max"].default_value = 0.025
    nt.links.new(vo.outputs["Distance"], cr.inputs["Value"])
    pz = nt.nodes.new("ShaderNodeTexNoise")
    pz.inputs["Scale"].default_value = 140.0
    nt.links.new(tc.outputs["Object"], pz.inputs["Vector"])
    pr = nt.nodes.new("ShaderNodeMapRange")
    pr.inputs["From Min"].default_value = 0.62
    pr.inputs["From Max"].default_value = 0.5
    nt.links.new(pz.outputs["Fac"], pr.inputs["Value"])
    m1 = nt.nodes.new("ShaderNodeMath")
    m1.operation = "MULTIPLY"
    nt.links.new(cr.outputs["Result"], m1.inputs[0])
    nt.links.new(pr.outputs["Result"], m1.inputs[1])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs[6].default_value = (0.12, 0.09, 0.06, 1)
    nt.links.new(m1.outputs["Value"], mix.inputs["Factor"])
    nt.links.new(col, mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.4
    bump.inputs["Distance"].default_value = 0.002
    nt.links.new(cr.outputs["Result"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])


def _mottle(nt, b, col):
    """Livor mottling: large soft patches tinted bruise-violet and bile-green over the grey."""
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 3.0
    nz.inputs["Detail"].default_value = 3
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = (1.05, 0.92, 1.1, 1)
    ramp.color_ramp.elements[1].position = 0.65
    ramp.color_ramp.elements[1].color = (0.92, 1.0, 0.9, 1)
    nt.links.new(nz.outputs["Fac"], ramp.inputs["Fac"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    nt.links.new(col, mix.inputs[6])
    nt.links.new(ramp.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])


# Photoscanned detail (CC0 sets from ambientCG, read from a local folder, never committed: only the bakes are): each kind's
# set box-projected in object space at `scale` tiles a metre, its height a bump on top of ours, its colour's luminance
# breaking up our palette (k), its roughness mixed in. Without the folder the procedural materials stand alone.
CC0 = os.environ.get("AAA_CC0", "/private/tmp/claude-501/-Users-luke-UmbralReaches/62c6c176-8ed0-4189-bf20-cc282a66d105/scratchpad/cc0")
PHOTO = {
    # kind: (set, tiles per metre, bump strength, colour breakup, roughness mix)
    "cloth": ("Fabric083", 5.0, 0.45, 0.55, 0.5),
    "worn_cloth": ("Fabric083", 5.0, 0.45, 0.55, 0.5),
    "wrap": ("Fabric030", 7.0, 0.4, 0.5, 0.5),
    "rope": ("Rope001", 9.0, 0.5, 0.5, 0.5),
    "leather": ("Leather037", 6.0, 0.4, 0.5, 0.5),
    "forged": ("Metal041A", 3.0, 0.22, 0.45, 0.4),
    "iron": ("Metal055A", 3.0, 0.22, 0.45, 0.4),
    "wood": ("Planks037A", 1.6, 0.5, 0.6, 0.5),
    "skin": ("Leather008", 13.0, 0.18, 0.0, 0.25),
    "wet_skin": ("Leather008", 13.0, 0.18, 0.0, 0.25),
    "ivory": ("Plaster001", 8.0, 0.25, 0.3, 0.3),
}


def _img(path, data):
    im = bpy.data.images.load(path, check_existing=True)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


def _photo(nt, b, setname, scale, bump_k, col_k, rough_k):
    d = os.path.join(CC0, setname)
    if not os.path.isdir(d):
        return
    files = {f.split("_")[-1].split(".")[0]: os.path.join(d, f) for f in os.listdir(d) if f.endswith(".jpg") and "2K" in f}
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])

    def tex(key, data):
        if key not in files:
            return None
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = _img(files[key], data)
        t.projection = "BOX"
        t.projection_blend = 0.3
        nt.links.new(mp.outputs["Vector"], t.inputs["Vector"])
        return t
    h = tex("Displacement", True)
    if h is not None and bump_k > 0:
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = bump_k
        bp.inputs["Distance"].default_value = 0.0015
        nt.links.new(h.outputs["Color"], bp.inputs["Height"])
        if b.inputs["Normal"].links:
            nt.links.new(b.inputs["Normal"].links[0].from_socket, bp.inputs["Normal"])
        nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    c = tex("Color", False)
    if c is not None and col_k > 0 and b.inputs["Base Color"].links:
        src = b.inputs["Base Color"].links[0].from_socket
        bw = nt.nodes.new("ShaderNodeRGBToBW")
        nt.links.new(c.outputs["Color"], bw.inputs["Color"])
        k = nt.nodes.new("ShaderNodeMath")                 # luminance about its mean (~0.4) as a multiplier
        k.operation = "MULTIPLY"
        k.inputs[1].default_value = 2.4
        nt.links.new(bw.outputs["Val"], k.inputs[0])
        km = nt.nodes.new("ShaderNodeMix")
        km.data_type = "FLOAT"
        km.inputs["Factor"].default_value = col_k
        km.inputs[2].default_value = 1.0
        nt.links.new(k.outputs["Value"], km.inputs[3])
        mm = nt.nodes.new("ShaderNodeMix")
        mm.data_type = "RGBA"
        mm.blend_type = "MULTIPLY"
        mm.inputs["Factor"].default_value = 1.0
        nt.links.new(src, mm.inputs[6])
        cc = nt.nodes.new("ShaderNodeCombineColor")
        for i in range(3):
            nt.links.new(km.outputs[0], cc.inputs[i])
        nt.links.new(cc.outputs["Color"], mm.inputs[7])
        nt.links.new(mm.outputs[2], b.inputs["Base Color"])
    r = tex("Roughness", True)
    if r is not None and rough_k > 0:
        rm = nt.nodes.new("ShaderNodeMix")
        rm.data_type = "FLOAT"
        rm.inputs["Factor"].default_value = rough_k
        if b.inputs["Roughness"].links:
            nt.links.new(b.inputs["Roughness"].links[0].from_socket, rm.inputs[2])
        else:
            rm.inputs[2].default_value = b.inputs["Roughness"].default_value
        nt.links.new(r.outputs["Color"], rm.inputs[3])
        nt.links.new(rm.outputs[0], b.inputs["Roughness"])


def assign(obj, kind, tone=None):
    obj.data.materials.clear()
    obj.data.materials.append(make(kind, tone))
