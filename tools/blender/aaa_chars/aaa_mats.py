"""Smart-ish preview materials for the high-poly bake sources (the colour, roughness and cavity grime the bakes carry
into the game textures). Procedural: noise-driven colour variation, cavity darkening from Cycles AO, per kind.

    assign(obj, "skin" | "cloth" | "rope" | "wrap" | "claw" | "iron" | "bone" | "leather" | "wood" | "robe" | "slag", tone=None)
tone overrides the two ramp colours: ((r, g, b), (r, g, b)). "slag" glows in its cracks (EMBER, or glow=) for an
emission bake (aaa_char's BODY_EMIT / GEAR_EMIT).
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
    # added for the Spitter family (24 Nov): heavy wool for robes and hoods, and slag crust (with its cracks lit)
    "robe": ((0.05, 0.05, 0.045), (0.16, 0.15, 0.12), 4.0, 0.97, (0.02, (0.72, 0.68, 0.64)), 0.0),
    "skin_wet": ((0.10, 0.105, 0.12), (0.24, 0.23, 0.22), 6.0, 0.4, (0.03, (0.45, 0.42, 0.4)), 0.15),
    "slag": ((0.02, 0.018, 0.017), (0.075, 0.062, 0.055), 12.0, 0.7, (0.03, (0.3, 0.25, 0.22)), 0.0),
}
EMBER = (1.0, 0.36, 0.06)


def make(kind, tone=None, glow=None):
    dark, light, scale, rough, cav, sss = KINDS[kind]
    if tone:
        dark, light = tone
    name = "AAA_%s_%d_%d_%d" % (kind, int(dark[0] * 1000), int(light[0] * 1000), int(dark[2] * 1000 + light[1] * 100))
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
    nz.inputs["Detail"].default_value = 3 if kind == "robe" else 8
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
    if kind == "iron":
        b.inputs["Metallic"].default_value = 0.85
    if kind == "slag":
        # the cracks between cooled plates: a Voronoi edge band, lit (an emission bake carries it into the game)
        vo = nt.nodes.new("ShaderNodeTexVoronoi")
        vo.feature = "DISTANCE_TO_EDGE"
        vo.inputs["Scale"].default_value = 42.0
        vo.inputs["Randomness"].default_value = 1.0
        wn = nt.nodes.new("ShaderNodeTexNoise")              # the cracks wander, not a tiled net
        wn.inputs["Scale"].default_value = 30.0
        nt.links.new(tc.outputs["Object"], wn.inputs["Vector"])
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "VECTOR"
        mx.inputs["Factor"].default_value = 0.12
        nt.links.new(tc.outputs["Object"], mx.inputs[4])
        nt.links.new(wn.outputs["Color"], mx.inputs[5])
        nt.links.new(mx.outputs[1], vo.inputs["Vector"])
        cr = nt.nodes.new("ShaderNodeValToRGB")
        cr.color_ramp.elements[0].position = 0.0
        cr.color_ramp.elements[0].color = (*(glow or EMBER), 1)
        cr.color_ramp.elements[1].position = 0.035
        cr.color_ramp.elements[1].color = (0, 0, 0, 1)
        nt.links.new(vo.outputs["Distance"], cr.inputs["Fac"])
        hot = nt.nodes.new("ShaderNodeTexNoise")             # only some of the cracks are still hot
        hot.inputs["Scale"].default_value = 5.0
        nt.links.new(tc.outputs["Object"], hot.inputs["Vector"])
        hr = nt.nodes.new("ShaderNodeValToRGB")
        hr.color_ramp.elements[0].position = 0.42
        hr.color_ramp.elements[1].position = 0.62
        nt.links.new(hot.outputs["Fac"], hr.inputs["Fac"])
        em = nt.nodes.new("ShaderNodeMix")
        em.data_type = "RGBA"
        em.blend_type = "MULTIPLY"
        em.inputs["Factor"].default_value = 1.0
        nt.links.new(cr.outputs["Color"], em.inputs[6])
        nt.links.new(hr.outputs["Color"], em.inputs[7])
        b.inputs["Emission Strength"].default_value = 1.0
        nt.links.new(em.outputs[2], b.inputs["Emission Color"])
    if kind == "robe":
        # wool: a faint weave over the soft colour variation (no stains)
        wv = nt.nodes.new("ShaderNodeTexWave")
        wv.inputs["Scale"].default_value = 260.0
        wv.inputs["Distortion"].default_value = 2.0
        nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
        wm = nt.nodes.new("ShaderNodeMix")
        wm.data_type = "RGBA"
        wm.blend_type = "MULTIPLY"
        wm.inputs["Factor"].default_value = 0.12
        nt.links.new(col, wm.inputs[6])
        nt.links.new(wv.outputs["Color"], wm.inputs[7])
        nt.links.new(wm.outputs[2], b.inputs["Base Color"])
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.4, 0.2, 0.15)
        b.inputs["Subsurface Scale"].default_value = 0.01
    return m


def assign(obj, kind, tone=None, glow=None):
    obj.data.materials.clear()
    obj.data.materials.append(make(kind, tone, glow))
