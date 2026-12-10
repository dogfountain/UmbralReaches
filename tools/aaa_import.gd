extends SceneTree
## Writes Godot's humanoid retarget into the .import files of the UmbralHumanoid models and the shared animation library
## (art/models/aaa/*.glb), so the one library plays on every humanoid whatever its proportions:
##   godot --headless --path . --script res://tools/aaa_import.gd [-- --only=a,b]     (then: godot --headless --path . --import --quit)
## UmbralHumanoid's bones already carry SkeletonProfileHumanoid's names (tools/blender/aaa/skeleton.py), so the BoneMap
## maps each to itself; the importer then normalises every skeleton's rest to the profile and rewrites the clips' keys to
## match. A new character's glb is added here by its path (or by dropping its name in MODELS' directory scan).

const LIBRARY := "res://art/models/aaa/anim_humanoid.glb"
const SKELETON := "UmbralHumanoid/Skeleton3D"
## Thin hard parts that the importer's mesh LODs collapse (at a far threshold the claws came loose as dark specks over the
## fingers and a staff flattened into a plank, 10 Dec critique): no LODs for these (a few hundred triangles each).
const NO_LODS := ["G_Claws", "G_Staff", "G_Cage", "G_Spade", "G_Spade.001"]
const OWN_LODS := ["wanderer", "shade"]                  # (these carry LOD meshes of their own: their import is left as it was)


func _init() -> void:
	var only := PackedStringArray()                         # (-- --only=chanter,husk: just those models' imports, not the library's)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",", false)
	var paths: Array[String] = []
	if only.is_empty():
		paths.append(LIBRARY)
	var dir := DirAccess.open("res://art/models/aaa")
	for f in dir.get_files():
		if (f.ends_with(".glb") or f.ends_with(".gltf")) and "res://art/models/aaa/" + f != LIBRARY:      # (.gltf: the folk, their pictures shared in folk_tex/)
			if only.is_empty() or f.get_basename() in only:
				paths.append("res://art/models/aaa/" + f)
	for p in paths:
		_write(p, p == LIBRARY or p.get_file().begins_with("anim_"))      # anim_*.glb: a model's own clip set
	quit()


func _bone_map() -> BoneMap:
	var bm := BoneMap.new()
	var prof := SkeletonProfileHumanoid.new()
	bm.profile = prof
	for i in prof.bone_size:
		var n := prof.get_bone_name(i)
		bm.set_skeleton_bone_name(n, n)
	return bm


func _write(glb: String, library: bool) -> void:
	var cfg := ConfigFile.new()
	var path := glb + ".import"
	if cfg.load(path) != OK:
		push_error("no .import yet for %s: run --import once first" % glb)
		return
	var meshes := {}
	if not glb.get_file().get_basename() in OWN_LODS:
		for m in NO_LODS:
			meshes[m] = {"generate/lods": 2}                # (2: disable)
	var sub := {"nodes": {"PATH:" + SKELETON: {"retarget/bone_map": _bone_map()}}}
	if not meshes.is_empty():
		sub["meshes"] = meshes
	cfg.set_value("params", "_subresources", sub)
	if library:
		# every bone's track is kept: a clip that left a bone out would leave it where the clip before put it
		cfg.set_value("params", "animation/remove_immutable_tracks", false)
	cfg.save(path)
	print("AAA import: ", path)
