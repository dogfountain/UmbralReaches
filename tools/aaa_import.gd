extends SceneTree
## Writes Godot's humanoid retarget into the .import files of the UmbralHumanoid models and the shared animation library
## (art/models/aaa/*.glb), so the one library plays on every humanoid whatever its proportions:
##   godot --headless --path . --script res://tools/aaa_import.gd     (then: godot --headless --path . --import --quit)
## UmbralHumanoid's bones already carry SkeletonProfileHumanoid's names (tools/blender/aaa/skeleton.py), so the BoneMap
## maps each to itself; the importer then normalises every skeleton's rest to the profile and rewrites the clips' keys to
## match. A new character's glb is added here by its path (or by dropping its name in MODELS' directory scan).

const LIBRARY := "res://art/models/aaa/anim_humanoid.glb"
const SKELETON := "UmbralHumanoid/Skeleton3D"


func _init() -> void:
	var paths: Array[String] = [LIBRARY]
	var dir := DirAccess.open("res://art/models/aaa")
	for f in dir.get_files():
		if f.ends_with(".glb") and "res://art/models/aaa/" + f != LIBRARY:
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
	cfg.set_value("params", "_subresources", {"nodes": {"PATH:" + SKELETON: {"retarget/bone_map": _bone_map()}}})
	if library:
		# every bone's track is kept: a clip that left a bone out would leave it where the clip before put it
		cfg.set_value("params", "animation/remove_immutable_tracks", false)
	cfg.save(path)
	print("AAA import: ", path)
