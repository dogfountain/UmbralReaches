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
static var _gaits := {}            # archetype -> [[clip name, ground speed, stride, phase the left foot leads at], ...] by speed
static var _hits := {}             # archetype -> {clip name -> {bone name -> turn}}: hit_turns()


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
		_calm_hold(out)
		_between_gaits(archetype, out)
	_clips[archetype] = out
	return out


## The archetype's keyed clip where the mocap replaced it, else the clip it plays (null when it has none).
static func keyed(archetype: StringName, clip: StringName) -> Animation:
	var set_ := clips(archetype)
	return (_keyed.get(archetype, set_) as Dictionary).get(clip, set_.get(clip)) as Animation


# --- what ClipRig needs of the foes' two sets beyond the clips as baked ----------------------------------------------

## The walk's cycle covers about 1 m/s and the run's 3.5 to 5.5, and a camp foe moves at 2 to 4: played at that pace the walk
## pattered at twice its cadence and still slid, and the run was a slow-motion bound. The gaits between them are made here, once,
## as the set is read: the two cycles mixed at one step phase (the left foot leads in both at the same moment), so each has the
## length of step and the cadence that belong to its speed and the rig plays whichever is nearest at close to its own pace.
const MIXES := {&"stroll": 0.25, &"trot": 0.5, &"jog": 0.75}


## The archetype's gaits, slowest first: [clip, ground speed (m/s of the reference body), stride (m a loop), lead phase].
static func gaits(archetype: StringName) -> Array:
	clips(archetype)
	return _gaits.get(archetype, [])


static func _between_gaits(archetype: StringName, out: Dictionary) -> void:
	var rows: Array = []
	for nm: StringName in [&"walk", &"run", &"sprint"]:
		var info := clip_info(archetype, nm)
		if out.has(nm) and info.has(&"speed"):
			rows.append([nm, float(info[&"speed"]), float(info[&"stride"]), _lead_phase(out[nm])])
	if rows.size() >= 2 and rows[0][0] == &"walk" and rows[1][0] == &"run":
		var w: Array = rows[0]
		var r: Array = rows[1]
		var i := 1
		for nm: StringName in MIXES:
			var k: float = MIXES[nm]
			var a := _mix(out[&"walk"], w[3], out[&"run"], r[3], k)
			var stride := lerpf(w[2], r[2], k)
			out[nm] = a
			rows.insert(i, [nm, stride / a.length, stride, 0.0])
			i += 1
	_gaits[archetype] = rows


## The step phase (0..1 of the loop) at which the left foot is furthest ahead of the right: the first harmonic of the distance
## between the ankles, read off the thighs' and shins' keys (thigh and shin near enough one length; the rig faces +Z).
static func _lead_phase(a: Animation) -> float:
	var hips := track_of(a, "Hips")
	var legs := [track_of(a, "LeftUpperLeg"), track_of(a, "LeftLowerLeg"), track_of(a, "RightUpperLeg"), track_of(a, "RightLowerLeg")]
	if hips < 0 or legs.has(-1):
		return 0.0
	var re := 0.0
	var im := 0.0
	const N := 24
	for k in N:
		var t := a.length * float(k) / N
		var apart := 0.0
		for s in 2:
			var thigh := a.rotation_track_interpolate(legs[s * 2], t)
			var ankle := thigh * (Vector3.UP + a.rotation_track_interpolate(legs[s * 2 + 1], t) * Vector3.UP)    # a bone runs along its own +Y
			apart += (a.rotation_track_interpolate(hips, t) * ankle).z * (1.0 if s == 0 else -1.0)
		re += apart * cos(TAU * float(k) / N)
		im += apart * sin(TAU * float(k) / N)
	return fposmod(atan2(im, re) / TAU, 1.0)


static func track_of(a: Animation, bone: String) -> int:
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(a.track_get_path(t)).ends_with(":" + bone):
			return t
	return -1


## Cycle `a` turned toward cycle `b` by `k`, both read from the moment their left foot leads (`pa`, `pb`), as a loop of its own.
static func _mix(a: Animation, pa: float, b: Animation, pb: float, k: float) -> Animation:
	var m := Animation.new()
	m.length = lerpf(a.length, b.length, k)
	m.loop_mode = Animation.LOOP_LINEAR
	var n := maxi(8, roundi(m.length * 30.0))
	for ta in a.get_track_count():
		var kind := a.track_get_type(ta)
		if kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_POSITION_3D:
			continue
		var tb := b.find_track(a.track_get_path(ta), kind)
		var tm := m.add_track(kind)
		m.track_set_path(tm, a.track_get_path(ta))
		for i in n + 1:
			var ph := float(i % n) / n                    # (the last key is the first again: the loop closes)
			var sa := fposmod(ph + pa, 1.0) * a.length
			var sb := fposmod(ph + pb, 1.0) * b.length
			var at := m.length * float(i) / n
			if kind == Animation.TYPE_ROTATION_3D:
				var q := a.rotation_track_interpolate(ta, sa)
				m.rotation_track_insert_key(tm, at, q if tb < 0 else q.slerp(b.rotation_track_interpolate(tb, sb), k))
			else:
				var p := a.position_track_interpolate(ta, sa)
				m.position_track_insert_key(tm, at, p if tb < 0 else p.lerp(b.position_track_interpolate(tb, sb), k))
	return m


## The mocap's held tell was baked swaying over the whole 0.3 s rise before the blow, and it begins at the LOW end: the raised arm
## fell to the hip and climbed again on every hold, and the blow then left from wherever the sway had it. A held tell only
## breathes at the top: this one sways over the last CALM seconds of the rise itself (a hand moves about 6 cm).
const CALM := 0.015


static func _calm_hold(out: Dictionary) -> void:
	var hold := out.get(&"windup_hold") as Animation
	var rise := out.get(&"windup") as Animation
	if hold == null or rise == null or _apart(hold, 0.0, rise, rise.length) < 0.2:
		return                                                # (a hold that starts at the top is as it should be: the soldiers')
	var m := Animation.new()
	m.length = 0.9
	m.loop_mode = Animation.LOOP_LINEAR
	const KEYS := 12
	for ti in rise.get_track_count():
		var kind := rise.track_get_type(ti)
		if kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_POSITION_3D:
			continue
		var tm := m.add_track(kind)
		m.track_set_path(tm, rise.track_get_path(ti))
		for i in KEYS + 1:
			var from := rise.length - CALM * (0.5 - 0.5 * cos(TAU * float(i % KEYS) / KEYS))
			var at := m.length * float(i) / KEYS
			if kind == Animation.TYPE_ROTATION_3D:
				m.rotation_track_insert_key(tm, at, rise.rotation_track_interpolate(ti, from))
			else:
				m.position_track_insert_key(tm, at, rise.position_track_interpolate(ti, from))
	out[&"windup_hold"] = m


## How far two poses are apart: the sum of the arms' and the trunk's turns between them (rad).
static func _apart(a: Animation, ta: float, b: Animation, tb: float) -> float:
	var sum := 0.0
	for bone: String in ["Spine", "Chest", "RightUpperArm", "RightLowerArm", "LeftUpperArm", "LeftLowerArm"]:
		var x := track_of(a, bone)
		var y := track_of(b, bone)
		if x >= 0 and y >= 0:
			sum += a.rotation_track_interpolate(x, ta).angle_to(b.rotation_track_interpolate(y, tb))
	return sum


## What a blow does to the body above the hips, as one turn a bone: the hit clip's hardest moment over its first pose. ClipRig lays
## it over whatever the legs are doing (a hit played as a clip of the whole body stopped the feet of a foe that was still coming).
const HIT_BONES := ["Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "LeftUpperArm", "LeftLowerArm",
	"RightShoulder", "RightUpperArm", "RightLowerArm"]


static func hit_turns(archetype: StringName, clip: StringName) -> Dictionary:
	if not _hits.has(archetype):
		_hits[archetype] = {}
	var had: Dictionary = _hits[archetype]
	if had.has(clip):
		return had[clip]
	var out := {}
	var a := clips(archetype).get(clip) as Animation
	if a != null:
		var top := 0.0
		var most := 0.0
		for k in range(1, 25):
			var e := _apart(a, a.length * float(k) / 24.0, a, 0.0)
			if e > most:
				most = e
				top = a.length * float(k) / 24.0
		var hips := track_of(a, "Hips")
		for bone: String in HIT_BONES:
			var t := track_of(a, bone)
			if t < 0:
				continue
			var q0 := a.rotation_track_interpolate(t, 0.0)
			var q1 := a.rotation_track_interpolate(t, top)
			if bone == "Spine" and hips >= 0:           # the pelvis stays with the legs: what it turned, the spine turns
				q0 = a.rotation_track_interpolate(hips, 0.0) * q0
				q1 = a.rotation_track_interpolate(hips, top) * q1
			out[bone] = q0.inverse() * q1
	had[clip] = out
	return out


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
		if a.loop_mode == Animation.LOOP_LINEAR:
			_close_loop(a)
		out[nm] = a
	inst.free()


## A bone that turns more than SPIKE_DEG between two keys, where the keys either side of that stretch (up to SPIKE_RUN keys)
## are within SPIKE_SPAN of each other, is a glitch in the bake, not motion: those keys are laid on the turn between their
## neighbours. (28 Nov: the wanderer's roll ended with the hips swinging 103, 152 and 83 degrees over three keys while the keys
## either side are 25 degrees apart: a pop of the whole body for two frames as he rose; the review's worst head, hand and orb
## accelerations of any move; a run of them at a clip's very end that never comes back is held at the last good key.) A real fast turn (the roll's own spin: 46 to 58 degrees a key) has its neighbours far apart too.
## A blow's back-swing is fast as well and does come back: the staff's third blow and its heavy raise the upper arm 71 to 100
## degrees a key and had their whole overhead wind-up flattened to chest height. No keyed swing passes FLIP_DEG in one key; every
## glitch has at least one step that does, so a stretch without one is left as it was keyed.
const SPIKE_DEG := 70.0
const FLIP_DEG := 105.0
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
				if rad_to_deg(q0.angle_to(qe)) > SPIKE_SPAN or _top_step(a, ti, k, e) < FLIP_DEG:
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
			if not done and k >= n - SPIKE_RUN and _top_step(a, ti, k, n - 1) >= FLIP_DEG:
				# a broken TAIL (no key after it comes back): the last keys held at the last good one (the roll's last three
				# keys threw the right arm 106 to 169 degrees a key and never returned; the move hands to the run or idle after)
				for j in range(k, n):
					a.track_set_key_value(ti, j, q0)
					fixed += 1
				k = n
			elif not done:
				k += 1
	return fixed


## A few loops were baked with their first key off by itself (the staff hand 5 degrees in the drawn Lance's hold and the crouched
## slide, where the last key and the second are 1 apart): the hand ticked once a loop. The first key takes the last one's turn.
static func _close_loop(a: Animation) -> void:
	for ti in a.get_track_count():
		var n := a.track_get_key_count(ti)
		if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D or n < 4:
			continue
		var last: Quaternion = a.track_get_key_value(ti, n - 1)
		var seam := rad_to_deg(last.angle_to(a.track_get_key_value(ti, 0)))
		if seam > 2.0 and rad_to_deg(last.angle_to(a.track_get_key_value(ti, 1))) < seam * 0.6:
			a.track_set_key_value(ti, 0, last)


## The largest turn from one key to the next among keys k - 1 .. e of a track (degrees).
static func _top_step(a: Animation, ti: int, k: int, e: int) -> float:
	var top := 0.0
	for j in range(k, e + 1):
		top = maxf(top, rad_to_deg((a.track_get_key_value(ti, j - 1) as Quaternion).angle_to(a.track_get_key_value(ti, j))))
	return top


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
