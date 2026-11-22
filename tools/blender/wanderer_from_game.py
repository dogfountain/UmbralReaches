"""Build art/blender/wanderer.blend, the wanderer's Blender source, from the game's own export.

  godot --headless --path . res://tools/wanderer_export.tscn     (writes art/blender/wanderer/)
  blender -b -P tools/blender/wanderer_from_game.py [-- --review <dir>]

An exact copy of the in-game wanderer: every part mesh is the game's generated mesh (wanderer_gen.gd),
unchanged, and is placed where CharacterRig's rest pose puts it, parented to a bone of the same flat
skeleton the game skins to (bones b0..b20, one per gear driver; each bone keeps the driver's rig path).
Parts used twice (sleeve, bell, thigh, shin, boot) are linked duplicates: edit one, both change.
Materials are named for the game's surfaces (cloth, lining, trim, tunic, leather, iron, wood, ...) and
preview the game's shaders with its own textures; the game keeps its shaders, so only the names matter
on the way back (tools/blender/wanderer_to_game.py writes art/models/wanderer_parts.glb).
--review renders front / three-quarter / side / back to <dir> (EEVEE, studio light).
"""
import bpy, json, math, os, re, sys
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "art", "blender", "wanderer")
BLEND = os.path.join(ROOT, "art", "blender", "wanderer.blend")
TEX = os.path.join(SRC, "tex")

# Godot (Y up, -Z forward) -> Blender (Z up, -Y forward... the glTF importer's convention): (x, -z, y)
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

# Mirrors wanderer_body.gd: cloth surfaces [texture, tint, uv scale]; gear [layer texture, tint, uv scale, metallic, emission]
CLOTH = {
    "cloth": ["wool", (1, 1, 1), (2.2, 2.2)],
    "tunic": ["wool", (0.86, 0.78, 0.66), (2.6, 2.6)],
    "lining": ["wool", (0.4, 0.33, 0.27), (3.0, 3.0)],
    "trim": ["trim", (1, 1, 1), (1 / 0.24, 1.0)],
    "tunic_trim": ["trim", (1, 1, 1), (1 / 0.24, 1.0)],
}
GEAR = {
    "leather": ["leather", (1, 1, 1), (5, 5), 0.0, 0.0],
    "grip": ["leather", (0.85, 0.8, 0.75), (6, 14), 0.0, 0.0],
    "sole": ["leather", (0.45, 0.42, 0.42), (6, 6), 0.0, 0.0],
    "cord": ["leather", (1.5, 1.3, 1.05), (2, 8), 0.0, 0.0],
    "iron": ["iron", (1, 1, 1), (4, 4), 0.85, 0.0],
    "wood": ["wood", (1.55, 1.45, 1.4), (1, 1), 0.0, 0.0],
    "pants": ["wool_s", (0.75, 0.72, 0.72), (3, 3), 0.0, 0.0],
    "wrap": ["wool_s", (1.5, 1.2, 0.8), (4, 4), 0.0, 0.0],
    "strap": ["strap", (1, 1, 1), (1, 1), 0.0, 0.0],
    "staff": ["staff", (1.35, 1.28, 1.22), (1, 1), 0.0, 0.0],
    "glass": ["wood", (1.6, 1.25, 0.8), (1, 1), 0.0, 1.0],
}
ALBEDO_GAIN = 1.3  # robe_skin.gdshader


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return {"review": a[a.index("--review") + 1] if "--review" in a else ""}


def godot_rest(r):
    """layout rest [x col, y col, z col, origin] (Godot) -> Blender world matrix."""
    m = Matrix(((r[0], r[3], r[6], r[9]), (r[1], r[4], r[7], r[10]), (r[2], r[5], r[8], r[11]), (0, 0, 0, 1)))
    return C @ m @ C.inverted()


def image(name, color=True):
    path = os.path.join(TEX, name + ".png")
    img = bpy.data.images.get(name + ".png") or bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = "sRGB" if color else "Non-Color"
    img.alpha_mode = "CHANNEL_PACKED"
    return img


def preview_material(name):
    """A node material named for a game surface, previewing the game's look with its textures."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (600, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled"); bsdf.location = (300, 0)
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    if name == "orb":
        bsdf.inputs["Base Color"].default_value = (0.3, 0.18, 0.9, 1)
        bsdf.inputs["Emission Color"].default_value = (0.31, 0.19, 1.0, 1)
        bsdf.inputs["Emission Strength"].default_value = 4.0
        return m
    if name in CLOTH:
        tex, tint, uvs = CLOTH[name]
        metal, emis, gain = 0.0, 0.0, ALBEDO_GAIN
    else:
        tex, tint, uvs, metal, emis = GEAR.get(name, GEAR["leather"])
        gain = 1.0
    uv = nt.nodes.new("ShaderNodeUVMap"); uv.location = (-900, 0)
    mp = nt.nodes.new("ShaderNodeMapping"); mp.location = (-700, 0)
    mp.inputs["Scale"].default_value = (uvs[0], uvs[1], 1)
    nt.links.new(uv.outputs[0], mp.inputs[0])
    alb = nt.nodes.new("ShaderNodeTexImage"); alb.location = (-450, 150)
    alb.image = image(tex)
    nt.links.new(mp.outputs[0], alb.inputs[0])
    mul = nt.nodes.new("ShaderNodeMix"); mul.location = (0, 200)
    mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    mul.inputs[7].default_value = (tint[0] * gain, tint[1] * gain, tint[2] * gain, 1)
    nt.links.new(alb.outputs["Color"], mul.inputs[6])
    nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = metal
    if tex == "trim":
        # robe_skin.gdshader: the band is roughness 0.72 and its alpha is the glyph glow mask
        bsdf.inputs["Roughness"].default_value = 0.72
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.6, 0.24, 1)
        nt.links.new(alb.outputs["Alpha"], bsdf.inputs["Emission Strength"])
    elif tex == "staff":
        # wanderer_gear.gdshader: alpha is roughness, and under 0.1 inside the carved runes, which glow
        nt.links.new(alb.outputs["Alpha"], bsdf.inputs["Roughness"])
        rune = nt.nodes.new("ShaderNodeMath"); rune.location = (0, -450)
        rune.operation = "LESS_THAN"; rune.inputs[1].default_value = 0.1
        nt.links.new(alb.outputs["Alpha"], rune.inputs[0])
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.58, 0.24, 1)
        nt.links.new(rune.outputs[0], bsdf.inputs["Emission Strength"])
    elif tex == "wool":
        # robe_skin.gdshader: roughness = 0.9 * mix(0.75, 1.08, alpha)
        r = nt.nodes.new("ShaderNodeMapRange"); r.location = (0, -450)
        r.inputs["To Min"].default_value = 0.675; r.inputs["To Max"].default_value = 0.972
        nt.links.new(alb.outputs["Alpha"], r.inputs["Value"])
        nt.links.new(r.outputs[0], bsdf.inputs["Roughness"])
    else:
        nt.links.new(alb.outputs["Alpha"], bsdf.inputs["Roughness"])     # packed roughness
    nrm_img = nt.nodes.new("ShaderNodeTexImage"); nrm_img.location = (-450, -200)
    nrm_img.image = image(tex + "_n", color=False)
    nt.links.new(mp.outputs[0], nrm_img.inputs[0])
    nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.location = (0, -200)
    nt.links.new(nrm_img.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs[0], bsdf.inputs["Normal"])
    if emis > 0:
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.6, 0.26, 1)
        bsdf.inputs["Emission Strength"].default_value = 1.15
    return m


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    layout = json.load(open(os.path.join(SRC, "wanderer_layout.json")))
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, "wanderer_gen_parts.glb"))
    meshes = {}
    for ob in list(bpy.context.scene.objects):
        if ob.type == "MESH":
            ob.data.name = ob.name.split(".")[0]
            meshes[ob.data.name] = ob.data
    for ob in list(bpy.context.scene.objects):
        bpy.data.objects.remove(ob)
    # one shared material per surface name (the glb carries one per part per surface)
    mats = {}
    for me in meshes.values():
        for i, m in enumerate(me.materials):
            base = re.sub(r"\d+$", "", m.name.split(".")[0])   # Godot's exporter numbers repeats: cloth2, trim3
            if base not in mats:
                mats[base] = preview_material(base)
            me.materials[i] = mats[base]
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)

    col = bpy.data.collections.new("Wanderer")
    bpy.context.scene.collection.children.link(col)
    arm = bpy.data.armatures.new("WandererRig")
    rig = bpy.data.objects.new("WandererRig", arm)
    col.objects.link(rig)
    rig.show_in_front = True
    arm.display_type = "STICK"
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for d in layout["drivers"]:
        eb = arm.edit_bones.new(d["bone"])
        eb.head = (0, 0, 0); eb.tail = (0, 0.06, 0)
        eb.matrix = godot_rest(d["rest"])
        eb.length = 0.06
    bpy.ops.object.mode_set(mode="OBJECT")
    for d in layout["drivers"]:
        b = arm.bones[d["bone"]]
        b["path"] = d["path"]
        for p in d["parts"]:
            ob = bpy.data.objects.new(p["part"] + "." + d["bone"], meshes[p["part"]])
            ob["part"] = p["part"]
            ob["wave"] = p["wave"]
            col.objects.link(ob)
            ob.parent = rig
            ob.parent_type = "BONE"
            ob.parent_bone = d["bone"]
            bpy.context.view_layer.update()
            ob.matrix_world = godot_rest(d["rest"])
    rig["source"] = "tools/wanderer_export.gd -> tools/blender/wanderer_from_game.py"
    tris = sum(sum(len(p.vertices) - 2 for p in me.polygons) for me in meshes.values())
    bpy.ops.wm.save_as_mainfile(filepath=BLEND, compress=True)
    print("WANDERER BLEND %s: %d parts, %d bones, %d unique tris" % (BLEND, len(meshes), len(layout["drivers"]), tris))


def review(out):
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 900, 1100
    sc.render.film_transparent = False
    w = bpy.data.worlds.new("Studio"); sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.3, 0.31, 0.34, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = 1.3        # the game's cloth also adds emissive rim and rune-vein light
    # zz/move_char_shot.gd's studio: a key from the front left, a dim fill from behind, the lantern lit
    for nm, frm, e in (("Key", (-2.0, 3.0, 3.0), 4.0), ("Fill", (2.5, -2.0, 1.5), 1.2), ("Rim", (1.5, -1.0, 2.5), 1.5)):
        ld = bpy.data.lights.new(nm, "SUN"); ld.energy = e
        lo = bpy.data.objects.new(nm, ld)
        lo.rotation_euler = (-Vector(frm)).to_track_quat("-Z", "Y").to_euler()   # shines from `frm` toward the origin
        sc.collection.objects.link(lo)
    lan = [o for o in sc.objects if o.get("part") == "lantern"]
    if lan:
        bb = [lan[0].matrix_world @ Vector(c) for c in lan[0].bound_box]
        ld = bpy.data.lights.new("LanternLight", "POINT"); ld.energy = 25; ld.color = (1.0, 0.62, 0.3)
        ld.shadow_soft_size = 0.05
        lo = bpy.data.objects.new("LanternLight", ld); lo.location = sum(bb, Vector()) / 8
        sc.collection.objects.link(lo)
    bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, -1.0))
    fl = bpy.context.active_object
    fm = bpy.data.materials.new("floor"); fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.2, 0.22, 1)
    fl.data.materials.append(fm)
    # the rig root sits at the pelvis; put the floor under the boots' lowest point
    zs = [(o.matrix_world @ Vector(c)).z for o in sc.objects if o.type == "MESH" and "part" in o for c in o.bound_box]
    fl.location.z = min(zs)
    mid = (max(zs) + min(zs)) * 0.5
    cd = bpy.data.cameras.new("Cam"); cd.lens = 55
    cam = bpy.data.objects.new("Cam", cd); sc.collection.objects.link(cam); sc.camera = cam
    # the wanderer faces +Y in Blender (Godot -Z); same views as zz/move_char_shot.gd
    for name, pos in (("front", (0, 3.9, 0.05)), ("q34", (-2.6, 2.8, 0.25)), ("side", (-3.9, 0, 0.05)), ("back", (1.4, -3.6, 0.35))):
        cam.location = Vector((pos[0], pos[1], mid + pos[2]))
        d = Vector((0, 0, mid)) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out, "blend_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    print("WANDERER REVIEW ->", out)


if __name__ == "__main__":
    a = args()
    build()
    if a["review"]:
        review(a["review"])
