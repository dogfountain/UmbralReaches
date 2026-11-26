extends SceneTree
## Records every flora mesh's bounds from a directory of GLBs into a JSON table (26 Nov, the flora GPU order): the leaf cards were
## trimmed to their alpha hulls (smaller bounds), and tree placement (realm_flora.gd mesh_aabb / _clash) reads those bounds, so the
## layout moved. FloraAssets stamps these recorded footprints onto the meshes it loads (FloraAssets.aabb) and placement reads them.
##   godot --headless --path . --script res://tools/flora_footprints.gd -- <dir of the PRE-trim GLBs> res://art/models/flora/footprints.json
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0]
	var out := {}
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".glb"):
			continue
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(dir.path_join(f), st) != OK:
			push_error("no " + f)
			continue
		var root := doc.generate_scene(st)
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var b := mi.mesh.get_aabb()
			out["%s/%s" % [f.get_basename(), mi.name]] = [b.position.x, b.position.y, b.position.z, b.size.x, b.size.y, b.size.z]
		root.free()
	var fa := FileAccess.open(ProjectSettings.globalize_path(args[1]), FileAccess.WRITE)
	fa.store_string(JSON.stringify(out, "\t", true))
	print("FOOTPRINTS ", out.size())
	quit()
