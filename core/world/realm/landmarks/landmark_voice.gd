extends Node3D
## A landmark's looping voice with the weather of the ground in it: a distance-attenuated AudioStreamPlayer3D on the outdoor
## bus (muffled indoors with the rest of the beds) whose level and low-pass follow what stands between the listener and it
## (core/audio/occlusion.gd: a hill or a wall between darkens and quiets it; the attenuation itself is eased, so it never steps),
## and which is only running while the listener is within `reach` (a loud fall costs nothing across the map). The Falling
## Mountain's fall is heard to 230 m (fall_water.gd); the arch's wind and the island's lap carry a few tens of metres.
## No class_name: made by landmark_kit.gd (voice()).

const Occlusion := preload("res://core/audio/occlusion.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const LOOK := 0.25                             ## seconds between looks while in reach
const FAR_LOOK := 1.0                          ## and while out of it

var stream: AudioStream
var level_db := -4.0
var unit := 18.0
var reach := 210.0
var cutoff_open := 20500.0
var cutoff_shut := 1500.0

var _p: AudioStreamPlayer3D
var _t := 0.0
var _occ := 0.0                                ## the last look's occlusion (dB), the goal
var _att := 0.0                                ## the attenuation applied (dB), eased toward _occ
var _zero_seen := false                        ## the last look answered 0 after a muffled one (open, or a spent budget)


func _ready() -> void:
	_p = AudioStreamPlayer3D.new()
	_p.name = "Loop"
	_p.stream = stream
	_p.volume_db = level_db
	_p.unit_size = unit
	_p.max_distance = reach
	_p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_p.attenuation_filter_cutoff_hz = cutoff_open
	_p.bus = &"AmbOut" if AudioServer.get_bus_index(&"AmbOut") >= 0 else &"Master"
	_p.autoplay = false
	add_child(_p)
	_t = TickPhase.first(self, LOOK)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_t -= delta
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _t <= 0.0:
		var d := cam.global_position.distance_to(global_position)
		if d > reach * 1.05:
			if _p.playing:
				_p.stop()
			_t = TickPhase.next(_t, FAR_LOOK)                # far off: look again in a second
			return
		_t = TickPhase.next(_t, LOOK)
		if not _p.playing:
			_p.play()
		# (Occlusion.db answers 0 when its per-frame budget is spent as well as when the way is open: a lone 0 after a muffled look
		# is taken only when the next look agrees, so a spent budget never throws the voice wide open for a quarter second)
		var o := Occlusion.db(cam, global_position)
		if o > 0.0 or _occ <= 0.0 or _zero_seen:
			_occ = o
			_zero_seen = false
		else:
			_zero_seen = true
	if not _p.playing:
		return                                          # out of reach (stopped): no level or filter to ease for a silent player
	# the attenuation eases, not a weight on a value that jumped (30 Nov, the assets audit: _occ was replaced every quarter
	# second and multiplied in directly, so a change of occlusion stepped the level by up to its whole depth at once)
	_att = lerpf(_att, _occ, 1.0 - exp(-delta * 2.5))
	_p.volume_db = level_db - _att
	_p.attenuation_filter_cutoff_hz = lerpf(cutoff_open, cutoff_shut, clampf(_att / 6.0, 0.0, 1.0))
