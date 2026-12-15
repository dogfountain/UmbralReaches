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
## The folk's motion-captured set on the reference rig (tools/blender/aaa_folk_clips.py): its own glb, read as Own's is.
const Folk := preload("res://core/enemy/aaa_clip_data_folk.gd")
## The foes' motion-captured clips (tools/blender/aaa_foe_mocap.py): laid over the keyed library's clips of the same archetype
## (a clip named there replaces the keyed one; the rest stay keyed).
const Mocap := preload("res://core/enemy/aaa_clip_data_mocap.gd")
const LIBRARY := "res://art/models/aaa/anim_humanoid.glb"
const SKELETON_UNIQUE := "%GeneralSkeleton"
## The pelvis of the 1.8 m rig the clips were keyed on: a model's stride and pace scale by its own pelvis height over this.
const REFERENCE_HIPS := 0.95

static var _clips := {}            # archetype -> {clip name -> Animation}
static var _keyed := {}            # archetype -> {clip name -> Animation}: the keyed clips the mocap replaced (AaaGrip's `steady`)


static func has(archetype: StringName) -> bool:
	if Own.CLIPS.has(archetype):
		return ResourceLoader.exists(Own.LIBRARY[archetype])
	if Folk.CLIPS.has(archetype):
		return ResourceLoader.exists(Folk.LIBRARY[archetype])
	return Data.CLIPS.has(archetype) and ResourceLoader.exists(LIBRARY)


## The pelvis height of the skeleton an archetype's clips were keyed on (its strides are metres for that body).
static func reference_hips(archetype: StringName) -> float:
	return float(Own.HIPS.get(archetype, Folk.HIPS.get(archetype, REFERENCE_HIPS)))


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
	_read(String(Own.LIBRARY.get(archetype, Folk.LIBRARY.get(archetype, LIBRARY))), archetype, out)
	if _has_mocap(archetype):
		_keyed[archetype] = out.duplicate()
		_read(Mocap.LIBRARY, archetype, out)
	_clips[archetype] = out
	return out


## The archetype's keyed clip where the mocap replaced it, else the clip it plays (null when it has none).
static func keyed(archetype: StringName, clip: StringName) -> Animation:
	var set_ := clips(archetype)
	return (_keyed.get(archetype, set_) as Dictionary).get(clip, set_.get(clip)) as Animation


static func _has_mocap(archetype: StringName) -> bool:
	return Mocap.CLIPS.has(archetype) and not Own.CLIPS.has(archetype) and not Folk.CLIPS.has(archetype) \
			and ResourceLoader.exists(Mocap.LIBRARY)


## The archetype's clips in one library glb into `out` (a clip already there is replaced).
static func _read(path: String, archetype: StringName, out: Dictionary) -> void:
	var ps := load(path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate()
	var ap := inst.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var pre := String(archetype) + "_"
	for full: StringName in ap.get_animation_list():
		if not String(full).begins_with(pre):
			continue
		var nm := StringName(String(full).substr(pre.length()))
		var a := ap.get_animation(full)
		_keep_proportions(a)
		_despike(a)
		a.loop_mode = Animation.LOOP_LINEAR if bool(clip_info(archetype, nm).get(&"loop", false)) else Animation.LOOP_NONE
		out[nm] = a
	inst.free()


## A bone that turns more than SPIKE_DEG between two keys, where the keys either side of that stretch (up to SPIKE_RUN keys)
## are within SPIKE_SPAN of each other, is a glitch in the bake, not motion: those keys are laid on the turn between their
## neighbours. (28 Nov: the wanderer's roll ended with the hips swinging 103, 152 and 83 degrees over three keys while the keys
## either side are 25 degrees apart: a pop of the whole body for two frames as he rose; the review's worst head, hand and orb
## accelerations of any move; a run of them at a clip's very end that never comes back is held at the last good key.) A real fast turn (the roll's own spin: 46 to 58 degrees a key) has its neighbours far apart too.
const SPIKE_DEG := 70.0
const SPIKE_SPAN := 45.0
const SPIKE_RUN := 3


static func _despike(a: Animation) -> int:
	var fixed := 0
	for ti in a.get_track_count():
		if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var n := a.track_get_key_count(ti)
		var k := 1
		while k < n - 1:
			var q0: Quaternion = a.track_get_key_value(ti, k - 1)
			var q1: Quaternion = a.track_get_key_value(ti, k)
			if rad_to_deg(q0.angle_to(q1)) <= SPIKE_DEG:
				k += 1
				continue
			var done := false
			for run in range(1, SPIKE_RUN + 1):
				var e := k + run              # the key after the run
				if e >= n:
					break
				var qe: Quaternion = a.track_get_key_value(ti, e)
				if rad_to_deg(q0.angle_to(qe)) > SPIKE_SPAN:
					continue
				var t0 := a.track_get_key_time(ti, k - 1)
				var te := a.track_get_key_time(ti, e)
				for j in range(k, e):
					var f := (a.track_get_key_time(ti, j) - t0) / maxf(te - t0, 1e-6)
					a.track_set_key_value(ti, j, q0.slerp(qe, f))
					fixed += 1
				k = e
				done = true
				break
			if not done and k >= n - SPIKE_RUN:
				# a broken TAIL (no key after it comes back): the last keys held at the last good one (the roll's last three
				# keys threw the right arm 106 to 169 degrees a key and never returned; the move hands to the run or idle after)
				for j in range(k, n):
					a.track_set_key_value(ti, j, q0)
					fixed += 1
				k = n
			elif not done:
				k += 1
	return fixed


## Only the pelvis' position animates. The library's other bones carry their own rest lengths in position tracks; played
## on a model with long arms or short legs they would put the library's proportions back on it.
static func _keep_proportions(a: Animation) -> void:
	for i in range(a.get_track_count() - 1, -1, -1):
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D and not String(a.track_get_path(i)).ends_with(":Hips"):
			a.remove_track(i)


static func clip_info(archetype: StringName, clip: StringName) -> Dictionary:
	if _has_mocap(archetype) and (Mocap.CLIPS[archetype] as Dictionary).has(clip):
		return Mocap.CLIPS[archetype][clip]
	var d: Dictionary = Own.CLIPS.get(archetype, Folk.CLIPS.get(archetype, Data.CLIPS.get(archetype, {})))
	return d.get(clip, {})
