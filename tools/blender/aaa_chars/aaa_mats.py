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
    if kind == "iron":
        b.inputs["Metallic"].default_value = 0.85
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.4, 0.2, 0.15)
        b.inputs["Subsurface Scale"].default_value = 0.01
    return m


def assign(obj, kind, tone=None):
    obj.data.materials.clear()
    obj.data.materials.append(make(kind, tone))
