extends Node3D
## Writes the wanderer exactly as the game builds it (wanderer_gen.gd + CharacterRig's rest pose) as the
## source for its Blender file, art/blender/wanderer/:
##   wanderer_gen_parts.glb   one mesh per generated part, in the part's own space, one material per
##                            surface named for it (cloth, lining, trim, leather, iron, ...)
##   wanderer_layout.json     every gear driver the rig skins to: its path, rig-space rest, and the
##                            parts it carries with their robe-wave vector
##   tex/*.png                the procedural textures (wanderer_tex.gd), decompressed
## Run headless:  godot --headless --path . res://tools/wanderer_export.tscn
## Then:          blender -b -P tools/blender/wanderer_from_game.py   (builds art/blender/wanderer.blend)

const WGen := preload("res://core/player/wanderer_gen.gd")
const WTex := preload("res://core/player/wanderer_tex.gd")
const OUT := "res://art/blender/wanderer"
const TEXTURES := ["wool", "trim", "leather", "iron", "wood", "wool_s", "strap", "staff"]


func _ready() -> void:
	Travel._busy = true                    # never write the save
	var dir := ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(dir + "/tex")
	var rig := (load("res://core/player/character_rig.gd") as GDScript).new() as CharacterRig
	rig.name = "Wanderer"
	rig.driven = true
	add_child(rig)
	# The same walk as CharacterRig._bake_body: every node carrying meta "gen_parts" is a bone.
	var drivers := []
	var parts := {}
	for k: String in rig._equipped:
		var root: Node3D = rig._equipped[k]
		if root == null:
			continue
		var nodes: Array[Node] = [root]
		nodes.append_array(root.find_children("*", "Node3D", true, false))
		for n in nodes:
			if not n.has_meta("gen_parts"):
				continue
			var gp_out := []
			for gp: Array in n.get_meta("gen_parts"):
				var wave: Vector4 = gp[1] if gp.size() > 1 else Vector4.ZERO
				gp_out.append({"part": String(gp[0]), "wave": [wave.x, wave.y, wave.z, wave.w]})
				parts[String(gp[0])] = true
			var xf: Transform3D = rig._rel(n as Node3D)
			var b := xf.basis
			drivers.append({
				"bone": "b%d" % drivers.size(),
				"path": String(rig.get_path_to(n)),
				"key": k,
				"rest": [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, xf.origin.x, xf.origin.y, xf.origin.z],
				"parts": gp_out,
			})
	var f := FileAccess.open(dir + "/wanderer_layout.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"drivers": drivers}, "\t"))
	f.close()
	# One mesh per part, freshly built (no cache), its surfaces' materials named for the surface.
	var scene := Node3D.new()
	scene.name = "wanderer_gen_parts"
	var tris := 0
	for part: String in parts:
		var m := WGen.build(part)
		m.resource_name = part
		for s in m.get_surface_count():
			var mat := StandardMaterial3D.new()
			mat.resource_name = m.surface_get_name(s)
			m.surface_set_material(s, mat)
			tris += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var mi := MeshInstance3D.new()
		mi.name = part
		mi.mesh = m
		scene.add_child(mi)
	add_child(scene)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(scene, state)
	if err == OK:
		err = doc.write_to_filesystem(state, dir + "/wanderer_gen_parts.glb")
	# The procedural textures, as PNGs for the Blender materials.
	for t: String in TEXTURES:
		for suf: String in ["", "_n"]:
			var im := (WTex.img(t + suf) as Image).duplicate() as Image
			if im.is_compressed():
				im.decompress()
			im.clear_mipmaps()
			im.save_png(dir + "/tex/%s%s.png" % [t, suf])
	print("WANDERER EXPORT err=%d drivers=%d parts=%d tris=%d -> %s" % [err, drivers.size(), parts.size(), tris, dir])
	get_tree().quit(0 if err == OK else 1)
