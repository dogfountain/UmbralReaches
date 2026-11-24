"""Smart-ish preview materials for the high-poly bake sources (the colour, roughness and cavity grime the bakes carry
into the game textures). Procedural: noise-driven colour variation, cavity darkening from Cycles AO, per kind.

    assign(obj, "skin" | "cloth" | "rope" | "wrap" | "claw" | "iron" | "bone" | "leather" | "wood", tone=None)
tone overrides the two ramp colours: ((r, g, b), (r, g, b)).
"""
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
    "wet_skin": ((0.09, 0.095, 0.105), (0.25, 0.24, 0.235), 5.0, 0.34, (0.03, (0.35, 0.28, 0.3)), 0.08),
}


def make(kind, tone=None):
    dark, light, scale, rough, cav, sss = KINDS[kind]
    if tone:
        dark, light = tone
    name = "AAA_%s_%d_%d" % (kind, int(dark[0] * 1000), int(light[0] * 1000))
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
    if kind == "forged":
        _forged_extras(nt, b, col)
    if kind == "ivory":
        _ivory_extras(nt, b, col)
    if kind == "wet_skin":
        _mottle(nt, b, col)
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.4, 0.2, 0.15)
        b.inputs["Subsurface Scale"].default_value = 0.01
    return m


def _forged_extras(nt, b, col):
    """Hammered dents (voronoi cells, a few deep dings) as a bump, worn bright steel on the convex edges."""
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = 55.0
    vo.feature = "SMOOTH_F1" if "SMOOTH_F1" in [i.identifier for i in vo.bl_rna.properties["feature"].enum_items] else "F1"
    nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
    dn = nt.nodes.new("ShaderNodeTexNoise")
    dn.inputs["Scale"].default_value = 9.0
    dn.inputs["Detail"].default_value = 4
    nt.links.new(tc.outputs["Object"], dn.inputs["Vector"])
    dg = nt.nodes.new("ShaderNodeMapRange")
    dg.inputs["From Min"].default_value = 0.62
    dg.inputs["From Max"].default_value = 0.75
    dg.inputs["To Min"].default_value = 0.0
    dg.inputs["To Max"].default_value = -1.0
    nt.links.new(dn.outputs["Fac"], dg.inputs["Value"])
    h = nt.nodes.new("ShaderNodeMath")
    h.operation = "ADD"
    nt.links.new(vo.outputs["Distance"], h.inputs[0])
    nt.links.new(dg.outputs["Result"], h.inputs[1])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.8
    bump.inputs["Distance"].default_value = 0.006
    nt.links.new(h.outputs["Value"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.53
    edge.inputs["From Max"].default_value = 0.6
    nt.links.new(geo.outputs["Pointiness"], edge.inputs["Value"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs[7].default_value = (0.42, 0.41, 0.39, 1)
    nt.links.new(edge.outputs["Result"], mix.inputs["Factor"])
    nt.links.new(col, mix.inputs[6])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])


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


def assign(obj, kind, tone=None):
    obj.data.materials.clear()
    obj.data.materials.append(make(kind, tone))
