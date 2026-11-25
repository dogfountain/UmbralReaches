extends Node3D
## A landmark's looping voice with the weather of the ground in it: a distance-attenuated AudioStreamPlayer3D on the outdoor
## bus (muffled indoors with the rest of the beds) whose level and low-pass follow what stands between the listener and it
## (core/audio/occlusion.gd: a hill or a wall between darkens and quiets it, eased so it never steps), and which is only
## running while the listener is within `reach` (a loud fall costs nothing across the map). The Falling Mountain's fall is
## heard from 150 m and more; the arch's wind and the island's lap carry a few tens of metres.
## No class_name: made by landmark_kit.gd (voice()).

const Occlusion := preload("res://core/audio/occlusion.gd")

var stream: AudioStream
var level_db := -4.0
var unit := 18.0
var reach := 210.0
var cutoff_open := 20500.0
var cutoff_shut := 1500.0

var _p: AudioStreamPlayer3D
var _t := 0.0
var _occ := 0.0
var _k := 0.0                                  ## 0 open .. 1 occluded, eased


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
	_t = randf() * 0.3
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_t -= delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	if _t <= 0.0:
		_t = 0.25
		var d := cam.global_position.distance_to(global_position)
		if d > reach * 1.05:
			if _p.playing:
				_p.stop()
			_t = 1.0                                    # far off: look again in a second
			return
		if not _p.playing:
			_p.play()
		_occ = Occlusion.db(cam, global_position)
	if not _p.playing:
		return                                          # out of reach (stopped): no level or filter to ease for a silent player
	var goal := clampf(_occ / 6.0, 0.0, 1.0)
	_k = lerpf(_k, goal, 1.0 - exp(-delta * 2.5))
	_p.volume_db = level_db - _occ * _k
	_p.attenuation_filter_cutoff_hz = lerpf(cutoff_open, cutoff_shut, _k)
