extends RefCounted
## The shared animation library (tools/blender/aaa_anim.py -> art/models/aaa/anim_humanoid.glb) as clips any UmbralHumanoid
## model can play. The library and every UmbralHumanoid glb import with a BoneMap to SkeletonProfileHumanoid
## (tools/aaa_import.gd writes it into their .import files), so the importer normalises their rests and rewrites the keys:
## one clip plays on a model of any proportions, and its tracks reach the model's skeleton by the unique name
## "%GeneralSkeleton".
##
## ClipRig (core/enemy/clip_rig.gd) asks for a body's clips by archetype ("shambler", "soldier"): they come back under
## their plain names (idle, walk, run, windup, ...), the same ones the bosses' own models carry.
## No class_name (project rule): const AaaClips := preload("res://core/enemy/aaa_clips.gd")

const Data := preload("res://core/enemy/aaa_clip_data.gd")
## Archetypes baked on one model's own skeleton (tools/blender/aaa_wanderer_clips.py): each has its own glb and pelvis.
const Own := preload("res://core/enemy/aaa_clip_data_own.gd")
const LIBRARY := "res://art/models/aaa/anim_humanoid.glb"
const SKELETON_UNIQUE := "%GeneralSkeleton"
## The pelvis of the 1.8 m rig the clips were keyed on: a model's stride and pace scale by its own pelvis height over this.
const REFERENCE_HIPS := 0.95

static var _clips := {}            # archetype -> {clip name -> Animation}


static func has(archetype: StringName) -> bool:
	if Own.CLIPS.has(archetype):
		return ResourceLoader.exists(Own.LIBRARY[archetype])
	return Data.CLIPS.has(archetype) and ResourceLoader.exists(LIBRARY)


## The pelvis height of the skeleton an archetype's clips were keyed on (its strides are metres for that body).
static func reference_hips(archetype: StringName) -> float:
	return float(Own.HIPS.get(archetype, REFERENCE_HIPS))


## The model's own playback: an AnimationPlayer under `model`, holding the archetype's clips under their plain names.
static func install(model: Node, archetype: StringName) -> AnimationPlayer:
	var ap := AnimationPlayer.new()
	ap.name = "AaaAnim"
	model.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	var lib := AnimationLibrary.new()
	var set_ := clips(archetype)
	for nm: StringName in set_:
		lib.add_animation(nm, set_[nm])
	ap.add_animation_library(&"", lib)
	return ap


static func clips(archetype: StringName) -> Dictionary:
	if _clips.has(archetype):
		return _clips[archetype]
	var out := {}
	var ps := load(String(Own.LIBRARY.get(archetype, LIBRARY))) as PackedScene
	if ps != null:
		var inst := ps.instantiate()
		var ap := inst.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var pre := String(archetype) + "_"
		for full: StringName in ap.get_animation_list():
			if not String(full).begins_with(pre):
				continue
			var nm := StringName(String(full).substr(pre.length()))
			var a := ap.get_animation(full)
			_keep_proportions(a)
			a.loop_mode = Animation.LOOP_LINEAR if bool(clip_info(archetype, nm).get(&"loop", false)) else Animation.LOOP_NONE
			out[nm] = a
		inst.free()
	_clips[archetype] = out
	return out


## Only the pelvis' position animates. The library's other bones carry their own rest lengths in position tracks; played
## on a model with long arms or short legs they would put the library's proportions back on it.
static func _keep_proportions(a: Animation) -> void:
	for i in range(a.get_track_count() - 1, -1, -1):
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D and not String(a.track_get_path(i)).ends_with(":Hips"):
			a.remove_track(i)


static func clip_info(archetype: StringName, clip: StringName) -> Dictionary:
	var d: Dictionary = Own.CLIPS.get(archetype, Data.CLIPS.get(archetype, {}))
	return d.get(clip, {})
